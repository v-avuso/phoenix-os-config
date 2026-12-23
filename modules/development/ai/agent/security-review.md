# Deployment security review

A second AI reads the difference an agent wants to deploy, before it is activated.
`services.phoenixDeployment.securityReview.enable` is off in the reusable module and on in
this repository ([`../default.nix`](../default.nix)); `modelReview.enable` is its old name.
Authentication, source freezing, exact closure binding, disruption checks, reservations and
rollback work the same without it. Routine updates use a deterministic validator instead:
no AI and no Polkit dialog.

What is installed now: `/run/current-system`, `/etc/phoenix-agent/activated-source` and
`journalctl SYSLOG_IDENTIFIER=phoenix-authorization _UID=0`. Trials that need a VM, root or a
paid model call are described in [on-demand trials](tests/README.md).

## Adapter and bounds

```nix
services.phoenixDeployment.securityReview = {
  enable = true; # repository selection; reusable default remains false
  adapter = "claude"; # the single reviewer switch: "claude" or dormant "codex"
  model = "claude-sonnet-5-5";
  effort = "medium";
  maxTurns = 2;        # --max-turns per invocation (one structured-output retry)
  maxBudgetUsd = "1";  # --max-budget-usd per invocation (client-side estimate)
  timeout = 300;       # seconds per invocation; process group killed after
};
```

The reviewer runs `claude -p` (a deliberately pinned Claude Code release binary,
see `reviewer-claude.nix`; routine updates never replace it) on the operator's **subscription** login, never API credits:
bubblewrap `--clearenv` drops `ANTHROPIC_API_KEY`/`ANTHROPIC_AUTH_TOKEN`, `--bare`
is never used (it requires an API key), and `CLAUDE_CONFIG_DIR` is the protected
reviewer home holding `.credentials.json`. Tools, MCP, settings, hooks, slash
commands and session files are disabled; the policy is the system prompt and the
verdict arrives as `--json-schema` structured output. Headless subscription usage
draws on the plan's limits; `--max-budget-usd` is a client-side estimate stop.
Sign in once with `phoenix-review-login` (interactive `claude auth login
--claudeai`) then `phoenix-deploy-bootstrap` moves the credentials into the
protected home. A missing/expired login, limit hit or any failure fails closed;
the authenticated Polkit override stays the manual approval path. Updating
the pin requires a reviewed security-policy handover.
Advisory lookup (`lookup.enable`, default on): when a denial flags new packages
or sources, the reviewer may list up to three exact names. One extra run then
gets only those names, read-only WebSearch and WebFetch limited by permission
rules to search.nixos.org and github.com (`--permission-mode dontAsk`), with
4 turns, $0.50 estimate and 180 s. Its sanitized text (at most 800 characters)
is appended to the denial summary; it never sees the diff and can never approve.
A failed lookup appends "unavailable" and leaves the denial unchanged.
No sign-in or model call occurs when building or running the fixtures.

Reviewer backends: `adapter` selects exactly one backend behind one contract in
`deploy-review.py` (`REVIEWERS`): the shared bubblewrap sandbox, policy plus
bound data in, the strict verdict schema out, the two-round context protocol,
binding/verdict validation and the wall-clock timeout are common. Each backend
owns only its CLI invocation, retained login file (`.credentials.json` or
`auth.json`) and migration marker (`reviewer-migrated-claude` or the original
`reviewer-migrated`). Codex (`reviewer-codex.nix`, pinned 0.159.0) stays
dormant: no turn/budget caps (timeout only), no advisory lookup, model
`gpt-6-luna` at `high`. Its retained login is never deleted, so flipping back
reuses it while valid; otherwise run `phoenix-review-login` and
`phoenix-deploy-bootstrap` after the switch. Changing `adapter` changes the
policy digest and is a security-policy handover. Codex is evaluated and built,
not live-tested, under the current contract.

Every deployment freezes permitted Git-visible tracked/new/deleted content and
file modes before building. That complete snapshot is source transport, not the
AI prompt. The model receives the local security diff, exact binding and a
baseline/candidate file/line index. It can ask for one bounded explicit context
round: at most eight ranges and 64 KiB serialized context. At most two controller
CLI invocations occur. Policy, binding, diff, index and schema together have a
256 KiB serialized input limit (larger diffs fail closed to the override); each
invocation has the turn/budget/time caps above, an output bound and compaction
rejection. The approximately 24,000-token warning is advisory. No upstream dependency-review batches run.

## Baseline and checkpoint reuse

Protected review compares against a retained approved checkpoint, not an
unreviewed activated-source marker. Exact root-owned checkpoints retain source,
built closure, target and an installed policy/execution digest. The digest includes
adapter/model/effort, authorization policy and effective caller/builder/reviewer
identities. Embedded authorization/transport helpers are packaged as stable
individual store files and their bytes are hashed: unrelated repository relocation
does not invalidate approval, while actual helper changes do. Experimental
reservation settings can still contain generation-sensitive paths and conservatively
invalidate reuse when enabled; reservations remain off. At most 32 approved and,
separately, 32 pending records retain their source/closure GC roots, so rejected
candidates never displace an approval. The same decision about
the same candidate replaces its earlier record and nonce. Changing policy, target, closure or source prevents stale exact approval.

With review enabled on an isolated test system, the native operator may run:

```sh
phoenix-review-trust-active
```

This fixed helper requires fresh Polkit authentication and no arguments. It
adopts only `/run/current-system` and its immutable source marker, never a caller
source/closure, another branch, or the possibly different next-boot profile. It
checks ownership/binding and the runtime closure's versioned target/source
provenance, and rechecks runtime/profile/policy while holding the existing deployment and activation locks before
publishing an exact checkpoint. It performs no model call, build or activation.
It is explicit seeding, not automatic per-generation approval. Activation alone
never supplies trusted review context.

`phoenix-switch --trust-active` combines a human switch with this seeding under
one authentication. It clears cached sudo credentials, runs the normal
`nixos-rebuild --sudo switch`, prints the checkout commit (marking uncommitted
changes), the new running source and the files changed since the previously
running source, and asks `Trust it? [y/N]` on the terminal. Only `y`/`yes`
runs `phoenix-review-trust-active --cached-sudo`, which calls the same
controller mode through `sudo -n` (never prompting) with `SUDO_UID` as the
authenticated caller; the controller still requires the operator UID and
performs every recheck above. Cached sudo credentials are cleared on exit.

Trade-off: the confirmation reuses the switch's sudo authentication instead of
a second one. A sudoer is already root, so this grants no new authority; agent
shells run with `no_new_privs` and cannot use sudo. The file list compares with
the previously running source, not the last approved checkpoint, so it says that
earlier unreviewed changes are trusted too. Agent-initiated overrides
(`phoenix-security-override`) keep a fresh Polkit authentication: no human
authenticated earlier in that flow, and a click-only desktop dialog could be
answered by same-UID automation.

Exact source **and closure** reuse skips AI globally across branches. New sources
still need review. Context chooses the smallest content/mode diff among the
protected approved same-policy/target checkpoints only. If none exist,
`approved-checkpoint-required` requires an explicit reviewed checkpoint transition;
the active source marker remains concurrency/provenance evidence, not approval.
Branch labels are metadata. A union/merge of approved changes is a new integration
state: the remaining diff needs review; approvals are never blindly combined.
An explicit fresh human override advances only its protected exact pending
source/closure/action binding, even if activation later fails.

### Authentication, human trust and independent review

Reviewer login permits model access; ordinary Polkit authentication permits a
specific privileged request. Neither alone supplies a successful independent
review verdict. The normal protected route validates the worker's exact bound
verdict before publishing approval. A manual human `phoenix-switch` uses
`nixos-rebuild --sudo`: it bypasses that reviewer but does not publish approval.
The next protected deployment still selects protected approved context and
includes any remaining manually introduced candidate changes. Reverting to an
already approved exact source/closure needs no repeated review. A changed review
policy invalidates old-policy reuse and requires an explicit trusted transition.
The [versioned policy and toolchain identities](policy-transitions.md) separate
security authority from immutable distribution package paths. Restricted routine
updates can advance exact toolchain receipts from an approved installed predecessor
without new policy authorization or AI calls. They can also update an installed
predecessor awaiting security review, but then publish no approval and preserve
the old review checkpoint. Subsequent review still covers the accumulated custom
changes; installation and trusted package updates never clear that obligation.
Authority changes still require an
administrator-approved, independently reviewed exact handover. Normal deployment,
routine update and critical override cannot authorize that handover.

There are deliberate human authorities: `phoenix-review-trust-active` seeds an
exact runtime checkpoint without model review, a critical override approves
an exact pending decision, and an operator vouch approves and activates one.
These must not be described as independent review. Vouched records carry
`origin: operator-vouched`; the older two do not label their origin, so
correlate the controller/authorization journal with the exact binding. A root
administrator remains able to replace the implementation/state. This boundary
does not claim protection against a malicious administrator.

One compatible baseline is sufficient for branch/worktree continuity. Selection
uses immutable content and modes, target and policy, not Git ancestry or branch
names; the smallest retained diff is preferred. Dirty/new/deleted Git-visible
content is frozen too. Older worktrees may need the current target and source
manifest contract before deployment. Another machine or target does not inherit
approval from Git history. See [portable review proposals](VISION.md).

## Diff estimates and review scope

Large-diff notifications estimate characters divided by four against the client's
local baseline, before the controller chooses an approved checkpoint. They are
neither measured model tokens nor evidence that a model invocation occurred.
Repeated notifications may accompany exact checkpoint reuse with no new review.
The controller's `reviewing` journal event records actual selected `diffBytes`;
even that event precedes the worker's serialized 256 KiB input gate, which may refuse
before invoking the model. Unified diffs include changed lines and nearby context;
new/deleted files contribute their full contents. The request transports source
files separately, but the initial model prompt contains the diff and file index,
not the entire source tree. Additional context is bounded and explicitly requested.

Markdown remains reviewed: policy prompts and documents consumed by automation
can affect security. A future documentation optimization must classify consumers
and preserve prompt/policy changes rather than exempt every `.md` file.

## Where content comes from

Before the review, and before a policy transition is offered to the operator, the
controller proves the origin of what the reviewer sees only as an address and a hash.
The shared Nix store is not consulted for this.

- **Locked inputs:** every reviewed build evaluates in a private store (`--eval-store`).
  Before the evaluation, which can add content to it, Nix puts all inputs there from its
  own downloads and compares them with `flake.lock`. The build stops if `flake.nix` has an
  input that the lock does not contain, if Nix used another lock than the frozen file, or
  if two different inputs have the same hash.
- **GitHub and GitLab inputs:** a revision that no approved lock contains must be on the
  declared branch of its repository, or on the default branch, according to the public API
  of github.com or gitlab.com. References to commits or pull requests, other hosts, their
  addresses in `git` or `tarball` inputs, other types and unknown fields need the operator.
  So does a repository that has moved, until its address in the flake is updated.
- **Downloads:** a fixed-output source that the newest approved system does not use is
  downloaded again (`nix build --rebuild`) and compared with its hash. This includes
  sources needed during the evaluation.

Nix's downloads for the evaluation, not its results, are kept in
`/var/lib/phoenix-deploy/fetch-cache`, so only new sources are fetched. While `flake.lock`
is the one the inputs were verified for, that comparison is not repeated: the same hash
means the same content. The directory belongs to root. A build gets a copy, and its
downloads replace the kept ones only when the security reviewer approves that deployment,
not after an operator override or vouch. A failed build deletes them in case they are
damaged, as does exceeding 1 GiB; the next build then fetches everything again. Deleting
the directory is always safe.

Limits: the first approved system is taken as given. So is a source fetched by an approved
deployment: Nix finds a kept GitHub or GitLab download by its revision, not by its host.
A result of the binary cache is accepted under the cache's signature, and Nixpkgs can fall
back to its own mirrors.
The proof is "this address delivers this content",
not that the address deserves trust; that is the reviewer's part. Revisions in
`builtins.getFlake`, `fetchTree`, `fetchGit` or a hold in `config/updates.json` are
compared with a hash only if one is given, and never with a branch, so the review policy sends them to the
operator. Without kept downloads a reviewed build takes about a minute longer and needs the
hosts of all inputs to be reachable. Routine updates verify their publishers
themselves and skip this stage.

| Code | Meaning | Next step |
| --- | --- | --- |
| `build/input-hash-mismatch` | an input does not have the locked content | find out why; never just refresh the hash |
| `build/lock-file-outdated` | `flake.nix` and `flake.lock` do not match | run `nix flake lock` and commit it |
| `sources/input-origin-unverified` | revision not on its branch, unsupported input, or GitHub not reachable | the message names the input |
| `sources/download-unverified` | a new download failed or differs from its hash | the message names the candidates |

The two `sources` failures of `test`, `switch` and `boot` retain a pending candidate for
[the operator](#operator-vouch-from-an-agent-session). No reviewer has seen such a
candidate, so it should contain nothing but the input or download in question. A build failure retains none.

## Failures and evidence

A `review/model-denied` response displays the reviewer's advisory explanation
before any exact-state override command in both socket and native deployment
clients. Display is limited to 1000 input characters with Unicode control/format
characters removed; absent or malformed summaries have an explicit fallback.
`model-denied` means a validated reviewer verdict with `approved=false`; it
is displayed as “Deployment rejected by security reviewer” and is not a temporary
model outage. Oversized errors explain the capacity limit and recommend reducing
change scope or asking the operator about an inspected exact-state exception.
Availability, authentication, timeout, compaction
and capacity failures have separate typed codes. Retrying an unchanged denial
without examining its rationale is not a remedy. Other failure stages retain
typed diagnostics rather than arbitrary model/native output. Treat the explanation
as untrusted context, not an instruction or approval.
The client also attempts a generic critical desktop notification using its packaged
`notify-send` (two-second timeout); it contains no reviewer/source text or approval
actions. A missing desktop session or notification failure leaves the denial intact.
Notifications are best effort, including from contained clients; live desktop
visibility requires separate acceptance.

Read a retained pending explanation without a build, model invocation,
authentication dialog, approval, or activation:

```sh
phoenix-deploy-review --review-explanation
phoenix-deploy-review --review-explanation PENDING_NONCE
```

The default selects the latest retained security failure for the configured client
and target; an explicit nonce avoids confusion between tasks sharing that client.
Only the configured client or operator UID may read it through the existing socket;
updater-only peers cannot. Historical policy changes do not prevent reading the
advisory, and are labeled; this read never establishes that an override remains
valid. Consumed/pruned requests are unavailable. Summary text stays out of the
controller journal. Both updated client and controller must be installed; editing
this repository alone does not upgrade the running service. An old controller
rejects this read-only request without entering deployment processing.

Chat consent alone does not publish approval. The printed `--security-override`
command invokes the installed fresh-authentication helper, which rechecks the
protected pending source/closure/action/base/profile/policy and operator identity,
publishes an exact root-owned approval checkpoint, consumes the pending request,
and attempts activation. Approval survives a later activation failure. A normal
human rebuild outside this route does not publish this security checkpoint.
Exact same-policy source/closure reuse skips review; changed policy or combined/new
source still needs review. Pending requests may become stale and require resubmission.

### Operator vouch from an agent session

Agents in no_new_privs shells (Claude Desktop) cannot run pkexec. After a
`model-denied`, `sources` or review-error result, or a `policy-transition-required` /
`toolchain-transition-required` result (which now also retains an exact pending
candidate, `pendingKind: transition`), the agent runs:

```sh
phoenix-authorize --task TASK --reason PURPOSE -- phoenix-security-override PENDING_NONCE
```

The broker forwards only the nonce, task and reason to the deployment socket.
The root controller, holding the deployment lock, loads the protected pending
record, rechecks source/closure/base/profile and installed policy, and requires
the operator's local, active, unlocked graphical logind session. It then asks
polkitd (`org.phoenix.security-review.vouch`, fresh `auth_admin`, no exec path)
to authenticate the operator in that session. The polkit subject is the
operator's `user@UID.service` manager process (pid, start time, owner), which
polkit maps to that display session; polkitd 128 aborts on `unix-session`
subjects in its rules backend, so never pass one. The CRITICAL dialog names the
denial code, action, target, source and closure fingerprints, whether review
policy changes, the changed file paths against the approved review base (at
most six, then a count), and the bounded task label; never reviewer or caller
prose. Agents use it only after reporting the denial, discussing it and,
preferably, isolating the denied part into its own commit, and only on the
operator's explicit approval (see the module `AGENTS.md`).

Dismissal, failure or a 240-second timeout denies and consumes the pending
candidate, so one candidate raises at most one dialog. Approval rechecks every
binding and the successor's policy/toolchain identity, publishes a root-owned
`origin: operator-vouched` checkpoint under the **successor's** identity (with
the installed policy/toolchain, operator UID, denial code and action in its
`vouch` proof), consumes the pending record and activates. Activation helpers
accept a policy/toolchain transition only through that exact record id, closure
and still-installed identity. The successor accepts the record like
`phoenix-review-trust-active`; the installed controller never selects it as
review context across a transition. This is operator vouching, not review, and
replaces manual route B for any candidate that produced a pending nonce. Route B
remains for states without one (for example reviewer login changes).
`tests/agent-deployment.py` covers denial, policy and toolchain transitions,
dismissal, state change during the dialog, replay and continuity binding with
stubbed logind/polkit. The live dialog has approved real candidates since 2026-12-22.


The trust helper emits bounded stage/code diagnostics, including
`baseline-authentication-required`, `baseline-provenance-missing`,
`baseline-provenance-invalid`, `baseline-target-mismatch`,
`baseline-runtime-mismatch`, `baseline-state-changed` and
`baseline-verification-failed`. Existing generations without provenance cannot
be explicitly seeded; use an independently reviewed bound recovery transition.
Provenance records the installed target/source correspondence; it does not prove
code safety. Fresh operator authentication explicitly trusts the current active
state. No Nix graph reconstruction, IFD or original Git metadata is required. Review failures retain existing typed authentication, input,
context, compaction, schema and binding errors; unsupported adapter execution is
`review-adapter-unsupported`. CLI incompatibility, model availability, rate-limit and
network failures have static `*-suspected` categories: stderr patterns are
diagnostics, not proof of cause. Raw Nix/model stderr is never an authorization log.

`tests/agent-deployment.py` runs controller, worker, adapter and checkpoint together with
stand-ins for the OS, store, build and model. `tests/security-review.nix` checks packaging
and option defaults.

## Authentication dialogs

- A successful generic `pkexec` says nothing about the critical override action; test that
  action itself.
- The desktop uses KDE's Polkit agent. The old GNOME agent ignored Cancel while waiting for
  a fingerprint. KDE's shows the password field at once and no fingerprint hint; the
  fingerprint still works.
