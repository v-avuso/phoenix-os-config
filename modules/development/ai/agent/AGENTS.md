# Agent containment and deployment

Keep containment, deployment, and recovery usable with independently scoped
authority. See the [module README](README.md) for active integrations and
[authorization guidance](authorization/AGENTS.md) for the broker adapter.

## Review authority and checkpoints

- Changes to the security-review fingerprint require an explicit handover authorized
  by the security administrator (the operator), not by the reviewer. Prepare the
  implementation, checks and a report explaining why the change is warranted,
  alternatives, exact policy/source/closure bindings and remaining validation.
  Put **Authorization: security-policy handover** in Open tasks and wait for the
  operator to read and authorize it. Implementation permission is not handover
  permission: do not start authentication, deploy, or seed trust before that
  separate authorization. Present the report for local operator review. Activation
  needs separate authorization even when local merge is authorized. Pursue warranted
  architecture changes through the [policy handover procedure](policy-transitions.md).
- Keep security authority and exact execution-tool identities versioned separately.
  For reviewed stable updates, prove exact tool roles with the installed recipe
  and publisher-verified Nixpkgs. Candidate Nix and overlays cannot supply proof.
  Require an approved predecessor and a root-issued exact successor checkpoint;
  test publication through activation recheck and reject stale pending decisions. See
  [identity and receipt boundaries](policy-transitions.md).
- Deployment security review is optional; its reusable option defaults OFF. Keep all review
  authority, prompts, cache and override UI behind `securityReview.enable`.
  Authenticated deployment, immutable source/closure binding and rollback are
  independent safeguards; disabling AI must not grant unattended root access.
  Explicit trust-active seeding needs fresh native authentication, only the actual
  runtime source/closure and a final locked recheck; it is never per-generation
  automatic approval. See [security review usage](security-review.md).
- The active reviewer (`securityReview.adapter`, exactly one) is Claude Code
  `claude -p` on the operator's subscription login; Codex is a dormant backend
  behind the same contract. Keep backend-specific code to invocation, login file
  and marker in `deploy-review.py`. Each uses a deliberately pinned binary;
  routine updates must never replace the reviewer executable. Never use `--bare` or pass API-key variables:
  both bill API credits. Keep tools/MCP/settings off and keep the hard caps
  (turns, estimated budget, timeout, 256 KiB input) so a malfunction cannot
  drain usage. Policy: trust routine Nixpkgs bumps; deny new packages and
  non-vetted sources as "Operator approval needed" for the Polkit override.
  The optional web lookup for flagged names stays advisory text on a denial:
  never give it the diff or let its output influence approval.
- Converge reviews in one round. The policy prompt should make a denial list
  every blocking issue, not the first one. Before asking the operator for a
  handover, override or trust seeding, preview the verdict: run the exact
  `review-policy.md` prompt over the exact diff in an unprivileged,
  non-authoritative `claude -p` call, then fix every objection. Write the needed
  acceptance criteria into `review-policy.md` (for example: official vendor
  binaries pinned by publisher checksum are acceptable) through its own
  handover before submitting the change that relies on them. Policy text is
  security authority, so every edit to it is a handover.
- Handover routes: **A**, the reviewed administrator transition in
  [policy transitions](policy-transitions.md), where the installed reviewer must
  approve; **B**, operator vouching: human `phoenix-switch --trust-active`
  (one sudo authentication, then a terminal y/N on the shown commit and files;
  separate `phoenix-review-trust-active` asks Polkit again) (plus `phoenix-review-login` and
  `phoenix-deploy-bootstrap` when reviewer auth changes). B is human authority,
  not review. Offer B only after A is denied on a point the operator accepts,
  and record the route used in `security-review.md`.
- Denial flow (review, handover or transition denial with a pending nonce):
  1. **Report**: give the operator every reason from the denial; never
     auto-prompt or retry unchanged.
  2. **Discuss** the reasons and the fix with the operator.
  3. **Isolate**: prefer moving only the denied part into its own small commit
     (split, amend or revert) so the rest passes review normally; then deploy
     the isolated candidate to get its own nonce.
  4. **Override** only after the operator explicitly says it is approved on
     purpose: run `phoenix-authorize --task TASK --reason PURPOSE -- phoenix-security-override NONCE`
     yourself. The root controller shows one CRITICAL Polkit dialog listing
     the changed files; approval activates that exact candidate with no
     further review and records an operator-vouched checkpoint. A dismissal
     consumes the nonce; do not retry without a new explicit approval.
  This replaces route B. The controller passes polkit a `unix-process`
  subject (the operator's user manager): polkitd 128 crashes on
  `unix-session` subjects; probe new CheckAuthorization shapes without
  interaction (flags 0) as the user before a root call. Claude Desktop shells run with `no_new_privs`, so
  sudo/pkexec human-route commands still fail there; for states without a
  nonce give the operator one native command line and verify from system state.
- Review the frozen repository diff for security, not code quality or distributor
  package contents. Request only relevant bounded context; never automatically
  send the entire repository or create dependency-review batches. Define cost
  limits and exercise the actual controller workflow before enabling on a live host.
- Freeze Git-visible working-tree changes before builds, including new files and
  deletions. A clean commit is not an activation prerequisite. Ignore branch names
  as authority; only root-owned exact source/closure/policy checkpoints authorize reuse.
- An activated source marker is provenance, not review approval. Never select it
  as trusted diff context without a matching protected checkpoint; after native
  recovery or policy changes, require an explicit independently reviewed transition.
- After a manual fallback deployment, preserve outstanding review obligations.
  Routine publisher updates may use the installed source without approving it;
  publish successor approval only from an approved exact predecessor. Do not seed
  trust merely to unblock updates: that would clear the accumulated review diff.
- Explicit active-baseline trust must validate immutable provenance selected from
  the actual running closure; reproducing a store flake can require IFD or lose
  Git metadata. Keep provenance as identity evidence, with fresh operator trust
  supplying approval; missing old-generation provenance must fail closed.
- When changing the review boundary, exercise controller → worker → adapter →
  checkpoint together in `tests/agent-deployment.py`, not only mocked worker
  envelopes. Keep fixture ownership/store/build/model/activation stubs explicit;
  passing fixtures do not establish retained-auth or live OS acceptance. Run the
  packaged offline fixture as the actual protected UID before model use; keep
  request-parent locks inside its owned temporary tree, not shared `/tmp`. Check
  incremental context against the smallest content/mode diff among independently
  approved same-policy/target checkpoints across branches, not an assumed latest
  approval. A merged/combined new source still requires residual integration review.
- Exercise review-ON sandbox client configuration through real source freezing and
  submission when changing client advisories; native/review-OFF fixtures can miss
  absent host-only metadata. Optional estimates must not block root submission or
  replace the protected controller's defining review and binding checks.
- For model-denied deployments, disclose a bounded, control-filtered advisory
  summary to the requesting client before override guidance. Keep arbitrary native
  stderr and other failure payloads private; test denial through the socket client
  as well as the formatter so transport does not silently erase the explanation.
  Retained-explanation reads must remain caller-bound, advisory and mutation-free;
  never journal their summaries or require a deployment replay to inspect a denial.

## Workspace access and deployment coordination

- Configure agent-visible project directories through `phoenix.agent.workspaces`;
  OpenShell filesystem policy and mounts enforce that boundary. Keep personal home
  data outside those mounts. Broker caller authorization is a separate boundary;
  workspace access does not grant privileged operations. For linked worktrees,
  retain mounted common Git metadata and test the actual selector/client route
  plus sibling-profile isolation; do not substitute the human rebuild route or
  widen Git trust globally to make a fixture pass.
- Agents requesting deployment must provide the task, intended action and reason,
  plus the source worktree. Prefer `test` during development and `switch` after
  integration into main. Reasons and branch labels are context, never authority.
- Freeze the selected worktree before review/build and activate only the resulting
  approved immutable source/closure. Include permitted uncommitted changes; later
  edits must not alter a reviewed deployment. Reviewer Git branches are unnecessary.

### Source selection

- `phoenix-build --branch NAME` (also dry-build/test/switch/boot) or
  `phoenix-rebuild --worktree /absolute/path --print build` selects an existing
  worktree of the configured repository without switching the user's checkout.
  Put dispatcher selectors before forwarded nixos-rebuild options. Keep the
  configured `repoDirectory` / `PHOENIX_REPO_ROOT` default when no selector is given.
- `--branch NAME` must match exactly one existing local-branch worktree;
  unknown, unmounted and ambiguous branches fail. `--worktree PATH` must name a
  registered worktree of the configured repository. No checkout is created.
  Dirty tracked content is included; ordinary Git-flake builds omit untracked
  files until staged. Never use `path:.` to work around this.
- The authenticated immutable deployment client takes
  `phoenix-deploy-review --worktree /absolute/path --target metal --action test --reason "authorized task purpose"`
  (or `--branch NAME`). Its existing snapshot includes permitted Git-visible dirty/new
  content. Human `phoenix-test`/`phoenix-switch`/`phoenix-boot` retain terminal
  `nixos-rebuild --sudo`, selectors and rebuild-option forwarding, with no required
  reason. Agents must use `phoenix-authorize --task TASK --reason "authorized task purpose" -- phoenix-test ...`
  (`ai-broker` is its compatible alias). The fixed mapping calls the authenticated
  immutable client directly, accepts only bounded selectors/reservations, and
  never falls back to human sudo. Reasons are
  context, not identity or privilege. Broker review/reservations do not constrain
  native administrator sudo; shared-UID instructions are not identity enforcement.
- OpenShell's explicit broker uses the sandbox deployment client and existing
  deployment socket. Sources must be in configured mounted workspaces; repository
  defaults include the narrow `~/.codex/worktrees` root, not the full profile.
  Explicit operator workspace lists replace those defaults. Verify the selected
  list before assuming managed-root access. With security review disabled, use
  native host Polkit. The sandbox client rejects the request with host guidance.
  Keep authentication outside containment. Identity/reservation live acceptance
  remains separate.
- Agents use `ai-broker --reason "authorized diagnostic purpose" -- phoenix-admin OPERATION ...`;
  the legacy `phoenix-admin --reason ...` interface remains compatible and requires
  a bounded nonempty reason without control characters. The broker verifies it
  before dispatch through the installed [authorization policy](authorization/README.md).
  Root authorization audits retain validated nonsecret reason metadata. Never include
  secrets in reasons.

## Activation guards and rollback

- Once an authorized Polkit request has started, let its native dialog collect
  authentication and await the result. Do not add redundant availability or
  confirmation questions; surface expiry or failure when it occurs.
  For cancellation acceptance, establish explicit readiness and identify the
  particular critical dialog before issuing it; do not interleave approval dialogs
  with different cancel instructions that depend only on chat labels.
- [Disruption guarding](disruption.md) is default off. Its protection applies to
  concrete immutable artifacts of active units. Query/layout uncertainty requires
  a fresh exact operator exception. Keep security approval independent and repeat
  inspection inside the actual helper under its existing activation guard.
- Check the selected clock before guarding a systemd rollback timer. For the
  non-waking timer used here, compare `NextElapseUSecMonotonic` with
  `time.monotonic_ns()`, not `/proc/uptime` (which includes suspend). Verify the
  clock and armed deadline before a privileged trial.

### Testing reservations

- Keep [testing reservations](reservations.md) opt-in. The isolated systemd and
  broker recorder trials cover service lifetime and peer admission. Complete real
  Polkit and activation acceptance in isolation before enabling it on the host.
- Put mutation/rollback gate ownership inside the actual transient activation helper;
  a controller flock or FD passed to systemd-run cannot bind the service lifetime.
  Exercise controller death and operation-child timeout before claiming exclusion.
- Preserve the fixed actual-service activation guard across resource mapping changes
  and reservation ON/OFF transitions. Resource-specific locks alone can split across
  generations; the first installation from an unguarded version needs quiescence.
- Integrate a host-wide broker-owned testing reservation spanning activation and runtime
  validation, not just the deployment command. Agents acquire it before testing,
  report completion and release it afterward. Competing test/switch/boot/rollback
  operations must respect the same reservation; builds without activation may proceed.
- Bind reservations to authenticated callers and individual task/session tokens,
  not branch names or shared UID alone. Include bounded expiry/renewal and explicit
  operator recovery for crashes; expiry must not automatically switch or roll back
  the live system. Reject stale owners and changed activation baselines.
- Keep reservation coordination separate from AI security judgment. Reviewer failure
  requires explicit authenticated human approval, never unattended fallback. An
  approved request still requires disruption checks and a valid reservation.
- Before enabling, test two competing agents, completion/release, owner loss/expiry,
  stale requests, human recovery and edits after snapshot creation. Keep experimental
  controls disabled on the daily-driver system until their actual workflow is verified.

## Packaging and routine updates

- Nix may package Python entry points as individual store files. Pass helper paths
  explicitly in immutable config and test an isolated entry point; do not assume
  sibling files exist in its store directory. For checkpoint fingerprints, package
  embedded helpers and policy files individually. Use path interpolation in
  generated JSON and launcher scripts to retain their Nix store references
  across unrelated source edits. Test relocation and actual file changes;
  retain helper-byte hashing rather than normalizing away changed authority.
- For strictly read-only Nix audits, inspect known GC-root links directly.
  Nix 2.34.9 `nix-store --query --roots` can remove stale registration links while
  enumerating roots; a query is not necessarily free of metadata writes.
- Before declaring final integration/updater readiness, synchronize intended tracked
  content with the activated/staged approved source: new documentation commits also
  change that boundary. Report the final binding in the journal/operator handoff;
  do not start a new tracked receipt edit merely to refresh its own source hash.
  Routine runner/controller checks must select the same exact installed source;
  exercise different active and next-boot configurations, since test leaves boot unchanged.
- Keep source/JSON transport capacity in `transport.json` separate from AI context
  and cost budgets. Package its immutable path explicitly for standalone Python
  entry points; verify updater, client and controller agree before deployment.
- For routine builds, bound retained diagnostics rather than total compiler/download
  stderr. Stream output separately from authority audit records, retain the actual
  failure stage/tail, and test a real failing subprocess through the socket path;
  static generic errors otherwise erase the evidence needed to repair updates.
  Policy failures must retain a bounded typed reason and check/input identity through
  the socket, controller journal and updater result; do not relay arbitrary exception text.

## OpenShell identity and lifecycle

- Keep operator authentication/migration ownership separate from broker caller UID.
  When changing agent identity, test distinct UIDs: operator-owned retained auth
  and critical override must remain operator authority; pending requests retain
  their original configured client owner. Prove mapped launch paths before
  restricting broker callers. Use explicit pipes/DEVNULL for noninteractive
  guest probes and test PTY behavior separately, so inherited driver terminals do
  not confound admission tests. Emit bounded nonsecret synthetic failure state
  before assertions in VM build logs; failed-build artifacts may be inaccessible.
- When service and contained client identities differ, derive narrowly named
  operation roles and the service user from one declarative account owner; do not
  derive policy by inspecting a service whose ExecStart packages that policy. Test
  combined NixOS evaluation and kernel-peer admission
  through the actual controller/validator. Socket group membership or metadata
  admission must not widen diagnostic or ordinary deployment execution rights.
- For exact OpenShell binary admission, authorize the kernel executable after
  package wrappers exec, not the public launcher. Keep provider and network policy
  identities centralized and verify `/proc/<pid>/exe` against the packaged launcher
  at build time; never repair wrapper mismatches with broader path globs.
- Keep [protected identity](identity.md) off until isolated acceptance covers the
  distinct-UID launcher → OpenShell → broker route, retained model auth, GUI/TTY,
  and workspace/history.
  Its first mode requires the existing active history handoff; never copy whole
  profiles or adopt operator Podman storage to repair identity access. Re-audit
  globally enabled user services/sockets when changing protected-manager composition;
  its children must retain the same home masking and storage environment.
- Retained gateway cutover requires an explicit offline/quiescent boundary;
  descriptor-relative relocation/chown cannot revoke open FDs or historical copies.
  Cross-filesystem cutover uses only the pinned DB/KEK layout through fixed cp,
  protected staging, exact streaming verification and atomic publication; retain
  original source and never generalize this to profile/container reconciliation.
- Pass generated gateway configuration directly by immutable store path. OpenShell
  0.1.2 preflight rejects symlinks (including NixOS `/etc` links); preserve that
  strict check rather than copying configuration or skipping preflight.
- OpenShell 0.1.2 nonterminal gRPC exec buffers stdin until EOF. Give probes
  requiring no input explicit DEVNULL/`</dev/null`; otherwise a blocked probe
  does not establish readiness or authentication failure. Fully redirect all
  descriptors of background capture groups so they cannot retain driver pipes.
- Preserve retained authentication. Diagnose readiness and typed failure stages
  before asking for sign-in; compare the recorded instance to the installed
  launcher revision before attributing an old startup failure to current auth.
  Never log tokens, account responses or raw auth stderr.
- Sandbox revision replacement must hold the setup lock and a separate exclusive
  instance-use lock before stopping an old instance; retain shared use locks for
  supported CLI/app-server transport lifetimes. History/GUI locks have different
  ownership and must not block Native fallback. Test real competing processes,
  not only setup calls. First adoption requires explicit operator quiescence:
  older launchers and manual OpenShell clients do not participate in this lock.

## Shared history and desktop adapters

- For missing desktop projects, compare typed native/local metadata with declared
  workspace eligibility and the import marker before changing access. Import only
  newly seen eligible metadata under the GUI lifetime lock; preserve sandbox-owned
  edits/removals and let the pinned desktop own its app-server migration.
- Before a cold [history handoff](history-layout.md), run `inspect_layout` on actual
  supported paths for bounded config and layout checks. Check writer quiescence
  and database integrity separately. Keep the non-symlink history rules. Only
  allow exact upstream coordination files as auxiliary inputs and keep copied
  database payloads out of those inputs.
- When sharing desktop metadata, mount its directory for atomic replacements and
  hold one host GUI lifetime lock across both reviewed entry points before exposing
  it. History's shared lifecycle lock permits concurrent clients and cannot protect
  whole-map GUI writers. Keep native fallback independent; test private worker
  parent mounts and exact CLI history read/resume without treating them as live GUI
  or model-turn acceptance.
- For bundled GUI adapters, prefer upstream semantic events and unique action keys
  over generated minifier names. Check old and updated bundles and preserve handler
  bodies to avoid unnecessary failures from harmless build-symbol changes. Keep
  unrecognized permission/reconciliation logic fail-closed rather than guessing.
  Verify current-thread argument bindings too: generated locals can change roles
  even when a resolver's body is unchanged.
- When isolating shared desktop preferences, trace the actual persisted-atom
  setters as well as picker reads/defaults. Permission selection and preferred-mode
  keys can be separate shared writers; guard pinned owners and resumed-thread
  reconciliation. Test restricted/unknown current profiles against saved host-wide
  modes; current chat policy must outrank stale preferences. Characterize the pinned
  resume branch's preserved profile and outgoing override fields too: an undefined
  resolver result alone does not prove that fallback preserves restrictions.
  Characterize the mode decoder through outgoing permissions: Approve for me is guardian-approvals,
  not auto. Verify Native return.
  For minifier-only updates, bind generated caller identifiers consistently across
  the reviewed reconciliation expressions instead of adding release-specific names;
  retain literal operators/properties and mutation/ambiguity rejection checks.

## Shutdown and isolated verification

- New containment/shutdown behavior stays opt-in until active workload cleanup,
  final log delivery and real GUI/model workflows pass isolated acceptance.
- Before expanding shutdown repairs, check the [pinned contracts](shutdown-acceptance.md).
  Administrative exit-report skipping prevents hangs, and the gateway log tail
  is memory-only. Validate supported delivery semantics
  before treating a negative probe or post-restart absence as a new defect. Trace
  parsed CLI defaults through the entrypoint into helpers: pinned 0.1.2 keeps
  sandboxes by default; ephemeral cleanup requires `--no-keep`. Operational
  lifecycle bindings must use the effective installed config after shared-history
  policy/mount selection, not the raw base inputs, or restoration can reject its own instance.
- Validate the generated NixOS test script under the selected options before a VM;
  parsing Nix and Python sources separately misses interpolation/quoting failures.
  Before temporary host activation, validate exact CLI input limits and selective
  metadata queries read-only against the installed interface; container/image
  template fields can differ. Harness input/query failures are not product defects
  and must not drive live configuration changes. Fault-injection assertions need
  an observer independent of the killed component.
- For shutdown log markers, check each sink’s filter first: console WARN can omit
  INFO accepted by push. Prove ordinary delivery with actual RPC acknowledgement
  and a live gateway receipt, not console INFO, tail EOF or a post-restart memory tail.
