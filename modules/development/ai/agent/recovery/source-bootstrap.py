"""On-demand exact-source recovery; native authentication, protected review, no overrides.

The packaged descriptor fixes all inputs. This is never installed as an automatic
grant. Only an operator-approved immutable executable may enter this root path.
"""
import fcntl
import importlib.util
import json
import os
from pathlib import Path
import pwd
import secrets
import shlex
import stat
import sys
import tempfile
import unicodedata


def immutable(path):
    resolved = Path(path).resolve(strict=True)
    info = resolved.stat()
    if (not str(resolved).startswith('/nix/store/') or not stat.S_ISREG(info.st_mode)
            or info.st_uid != 0 or info.st_mode & 0o022):
        raise ValueError('immutable-input-required')
    return resolved


def load(path):
    spec = importlib.util.spec_from_file_location('source_bootstrap_controller', immutable(path))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def service_binding(closure, config_path, config):
    unit = immutable(Path(closure) / 'etc/systemd/system/phoenix-deploy.service')
    argv = shlex.split(next(line.split('=', 1)[1] for line in unit.read_text().splitlines() if line.startswith('ExecStart=')))
    if argv != [config['python'], '-I', config['controller'], config_path, 'serve']:
        raise ValueError('recovery-controller-config-binding-mismatch')



def installed_candidate_policy(descriptor, old, new):
    # Explicit one-time v1 -> v2 bridge: installed code authenticates the exact
    # legacy candidate identity before review; successor code checks v2 only
    # after that bound review. Never accept an arbitrary choice of algorithms.
    if 'candidateLegacyPolicy' in descriptor:
        if (old.get('securityIdentityVersion', 1) != 1 or new.get('securityIdentityVersion') != 2
                or descriptor.get('identityMigration') != 'authority-v1-to-v2'):
            raise ValueError('unsupported-identity-migration')
        return descriptor['candidateLegacyPolicy']
    if old.get('securityIdentityVersion', 1) != new.get('securityIdentityVersion', 1):
        raise ValueError('explicit-identity-migration-required')
    return descriptor['candidatePolicy']

def handover_action(descriptor):
    action = descriptor.get('action', 'switch')
    if action not in ('switch', 'boot'):
        raise ValueError('unsupported-handover-action')
    return action

def inspect(descriptor):
    handover_action(descriptor)
    old = json.loads(immutable(descriptor['installedConfig']).read_text())
    new = json.loads(immutable(descriptor['candidateConfig']).read_text())
    new['configPath'] = descriptor['candidateConfig']
    old['configPath'] = descriptor['installedConfig']
    predecessor = json.loads(immutable(descriptor.get('predecessorConfig', descriptor['installedConfig'])).read_text())
    for key in ('modelReviewEnabled', 'target', 'operatorUid', 'clientUid', 'reviewerUser', 'builderUser',
                'reviewHome', 'work', 'securityReviewState', 'activationLock',
                'reservations', 'disruptionGuard', 'commands'):
        if old.get(key) != new.get(key):
            raise ValueError('recovery-cannot-change-authority-or-review-identity')
    if not old['modelReviewEnabled']:
        raise ValueError('enabled-security-review-required')
    if old.get('reservations'):
        raise ValueError('recovery-reservation-support-required')
    if json.loads(immutable(old['authorizationPolicy']).read_text()) != json.loads(immutable(new['authorizationPolicy']).read_text()):
        raise ValueError('recovery-cannot-change-authorization-policy')
    for prefix in ('approved', 'candidate'):
        if str((Path(descriptor[prefix + 'Closure']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != descriptor[prefix + 'Source']:
            raise ValueError('closure-source-binding-mismatch')
    service_binding(descriptor['candidateClosure'], descriptor['candidateConfig'], new)
    service_binding(descriptor['approvedClosure'], descriptor.get('predecessorConfig', descriptor['installedConfig']), predecessor)
    # Until the exact verdict passes, execute only the installed controller and
    # its fingerprint implementation; candidate modules are data, not code.
    deploy = load(old['controller'])
    security = deploy.load_security(old)
    for prefix in ('approved', 'candidate'):
        deploy.store_path(descriptor[prefix + 'Source'], 'source')
        deploy.store_path(descriptor[prefix + 'Closure'], 'closure')
    if (security.policy_digest(old) != descriptor['installedPolicy'] or
            security.policy_digest(new) != installed_candidate_policy(descriptor, old, new)):
        raise ValueError('recovery-policy-binding-mismatch')
    if security.policy_digest(predecessor) != descriptor.get('predecessorPolicy', descriptor['installedPolicy']):
        raise ValueError('recovery-predecessor-policy-binding-mismatch')
    return old, new, deploy, security


def recheck(descriptor, old, new, deploy, security):
    for path, key in [('/run/current-system', 'runtime'), ('/nix/var/nix/profiles/system', 'profile'),
                      (old['baseline'], 'baseline')]:
        if str(Path(path).resolve(strict=True)) != descriptor[key]:
            raise ValueError('recovery-active-state-changed')
    service_binding(descriptor['runtime'], descriptor['installedConfig'], old)
    if (security.policy_digest(old) != descriptor['installedPolicy'] or
            security.policy_digest(new) != installed_candidate_policy(descriptor, old, new)):
        raise ValueError('recovery-policy-binding-mismatch')
    deploy.activation_executable(descriptor['candidateClosure'])


def approved_baseline(descriptor, old, security):
    match = any(record.get('policy') == descriptor.get('predecessorPolicy', descriptor['installedPolicy']) and
                record.get('target') == old['target'] and
                record.get('source') == descriptor['approvedSource'] and
                record.get('closure') == descriptor['approvedClosure']
                for _, record in security.records(old, 'approved'))
    if not match:
        raise ValueError('previous-protected-approval-required')
    # This helper is not an override for a retained denial of the exact candidate.
    if any(record.get('source') == descriptor['candidateSource'] and record.get('code') == 'model-denied'
           for _, record in security.records(old, 'pending')):
        raise ValueError('retained-denial-requires-separate-resolution')


def verify_completion(descriptor, new, deploy, security, review):
    boot = handover_action(descriptor) == 'boot'
    for path, expected in [('/run/current-system', descriptor['runtime'] if boot else descriptor['candidateClosure']),
                           ('/nix/var/nix/profiles/system', descriptor['candidateClosure']),
                           (new['baseline'], descriptor['baseline'] if boot else descriptor['candidateSource'])]:
        if str(Path(path).resolve(strict=True)) != expected:
            raise ValueError('recovery-installed-binding-mismatch')
    if not any(record.get('policy') == descriptor['candidatePolicy'] and
               record.get('target') == new['target'] and
               record.get('source') == descriptor['candidateSource'] and
               record.get('closure') == descriptor['candidateClosure']
               for _, record in security.records(new, 'approved')):
        raise ValueError('recovery-checkpoint-publication-missing')
    # Verify the receipt with the successor's own selector, then ensure history
    # was not silently relabelled.
    exact, _, _ = security.choose_checkpoint(new, new['target'], descriptor['candidateSource'],
        descriptor['candidateClosure'], 'transition-completion', descriptor['candidateSource'],
        review.baseline_files(Path(descriptor['candidateSource'])), review, deploy.store_path)
    if not exact:
        raise ValueError('recovery-transition-receipt-not-accepted')
    # An old-policy source is not silently approved under the new policy.
    exact, _, _ = security.choose_checkpoint(new, new['target'], descriptor['approvedSource'],
        descriptor['approvedClosure'], 'recovery-enforcement-check', descriptor['candidateSource'],
        review.baseline_files(Path(descriptor['approvedSource'])), review, deploy.store_path)
    if exact:
        raise ValueError('recovery-unreviewed-source-reused')


def recover(descriptor, old, new, deploy, security, uid):
    if os.geteuid() != 0 or uid != old['operatorUid']:
        raise ValueError('native-operator-authentication-required')
    # Review replacement code with the already installed trusted reviewer.
    review = deploy.load_review(old)
    lock = Path(old['work']).parent / 'deployment.lock'
    with lock.open('a') as stream:
        fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
        with deploy.activation_guard(new):
            recheck(descriptor, old, new, deploy, security)
            approved_baseline(descriptor, old, security)
        files = review.baseline_files(Path(descriptor['candidateSource']))
        baseline = review.baseline_files(Path(descriptor['approvedSource']))
        binding = dict(source=descriptor['candidateSource'], closure=descriptor['candidateClosure'],
                       base=descriptor['baseline'], profile=descriptor['profile'],
                       profileSource=str((Path(descriptor['profile']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)),
                       reviewBase=descriptor['approvedSource'], oldPolicy=descriptor.get('predecessorPolicy', descriptor['installedPolicy']),
                       newPolicy=descriptor['candidatePolicy'], target=new['target'], action=handover_action(descriptor),
                       reason='Security administrator authorized exact review-policy handover with independent security review',
                       commit=descriptor['commit'], nonce=secrets.token_hex(32))
        payload = dict(binding=binding, files=files, baseline=baseline,
                       diff=review.source_diff(baseline, files,
                            review.source_modes(Path(descriptor['approvedSource']), baseline),
                            review.source_modes(Path(descriptor['candidateSource']), files)))
        # The existing adapter enforces its two-call/context limits. No retries,
        # credential copying, caller verdicts or automatic human override.
        with tempfile.TemporaryDirectory(prefix='source-recovery-', dir=new['work']) as directory:
            temporary = Path(directory)
            for field in ('candidateSource', 'candidateClosure'):
                review.run([old['nixStore'], '--add-root', str(temporary / field), '--indirect', '--realise', descriptor[field]])
            account = pwd.getpwnam(old['reviewerUser'])
            temporary.chmod(0o755)
            review_work = temporary / 'review'
            review_work.mkdir(mode=0o700)
            os.chown(review_work, account.pw_uid, account.pw_gid)
            output = deploy.as_user(old, old['reviewerUser'],
                [old['python'], '-I', old['controller'], old['configPath'], 'worker', str(review_work)],
                review.run, data=json.dumps(payload).encode(), timeout=1400,
                env={'HOME': old['reviewHome'], 'PATH': '/nonexistent'})
            verdict = json.loads(output)
            if not isinstance(verdict, dict) or set(verdict) != {'status', 'verdict'} or verdict['status'] != 'verdict':
                raise ValueError('protected-review-failed')
            try:
                review.validate_verdict(verdict['verdict'], binding)
            except review.ReviewDenied as denied:
                # Retain the bounded, control-filtered advisory summary so the
                # operator can act on the denial (also readable later with
                # phoenix-deploy-review --review-explanation). Never authority.
                summary = denied.verdict.get('summary') if isinstance(denied.verdict, dict) else None
                summary = ''.join(c for c in summary[:1000] if not unicodedata.category(c).startswith('C')) \
                    if isinstance(summary, str) else ''
                security.pending(old, binding, uid, 'reviewed-source-recovery', 'model-denied',
                                 summary or 'Protected security review denied source recovery.', review.run)
                print('Reviewer explanation (advisory): ' + (summary or 'none provided'), file=sys.stderr)
                raise ValueError('model-denied') from None
            successor = load(new['controller'])
            successor_security = successor.load_security(new)
            if successor_security.policy_digest(new) != descriptor['candidatePolicy']:
                raise ValueError('unsupported-successor-fingerprint-scheme')
            # The old-policy checkpoint supplies context only. Publish new-policy
            # authority only after a fresh exact bound verdict and locked recheck.
            with deploy.activation_guard(new):
                recheck(descriptor, old, new, deploy, security)
                approved_baseline(descriptor, old, security)
                successor_security.approve_transition(new, binding, 'administrator-policy-transition', review.run,
                    predecessor_policy=descriptor.get('predecessorPolicy', descriptor['installedPolicy']),
                    predecessor_source=descriptor['approvedSource'], predecessor_closure=descriptor['approvedClosure'],
                    uid=uid, verify_source=deploy.store_path)
            result = successor.activate_bound(new, binding, temporary, review, {}, uid, os.getpid())
            verify_completion(descriptor, new, successor, successor_security, review)
            return dict(result, checkpointPublished=True, previousCheckpointVerified=True,
                        installedBindingsVerified=True, unapprovedSourceRequiresReview=True, policyHandover=True, administratorUid=uid,
                        predecessorPolicy=descriptor.get('predecessorPolicy', descriptor['installedPolicy']),
                        successorPolicy=descriptor['candidatePolicy'])


def main(descriptor_path, dry_run=False):
    descriptor = json.loads(immutable(descriptor_path).read_text())
    old, new, deploy, security = inspect(descriptor)
    recheck(descriptor, old, new, deploy, security)
    if dry_run:
        print(json.dumps(dict(ok=True, activation=False, protectedCheckpointUnchecked=True,
                             source=descriptor['candidateSource'], closure=descriptor['candidateClosure'])))
        return
    uid = int(os.environ.get('PKEXEC_UID', '-1'))
    result = recover(descriptor, old, new, deploy, security, uid)
    print(json.dumps(result))


if __name__ == '__main__':
    try:
        if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and sys.argv[2] != '--inspect'):
            raise ValueError('fixed-arguments-required')
        main(sys.argv[1], len(sys.argv) == 3)
    except Exception as error:
        # No raw worker/model stderr or source data in the operator receipt.
        code = str(error) if isinstance(error, ValueError) and str(error).replace('-', '').isalpha() else 'source-recovery-failed'
        print(json.dumps(dict(ok=False, code=code)))
        raise SystemExit(1)
