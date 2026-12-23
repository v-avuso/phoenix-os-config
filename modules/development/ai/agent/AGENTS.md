# Agent containment and deployment

Overview: [README](README.md). Requesting a deployment: [authorization](authorization/README.md)
and the short [broker rules](authorization/AGENTS.md). Before changing one part, read its
document: [review](security-review.md), [policy handover](policy-transitions.md),
[identity](identity.md), [reservations](reservations.md), [disruption](disruption.md),
[shutdown](shutdown/README.md), [history](history-layout.md), [GUI](gui-diagnostics.md),
[trials](tests/README.md).

## Before you ask the operator

- **Security policy:** a change to anything in the policy fingerprint
  (`policy_digest` in `security-review.py`, including `review-policy.md`) needs a handover the
  operator authorizes. Prepare the implementation, its checks and a report: why, alternatives,
  exact policy, source and closure, open validation. Put **Authorization: security-policy
  handover** in the open tasks and wait. Permission to implement or merge is not permission to
  hand over, to authenticate, to deploy or to seed trust.
- **Preview the verdict:** run the exact `review-policy.md` over the exact difference in an
  unprivileged `claude -p` call and fix every objection first. If acceptance criteria are
  missing, change the policy in its own handover before the change that needs them.
- **Trust is not a tool:** never seed it to unblock an update; that erases the outstanding
  review. Never treat the activated source as approved.

## When a deployment is denied

1. **Report** every reason. Do not retry unchanged, and do not open a dialog by yourself.
2. **Discuss** the reasons and the fix with the operator.
3. **Isolate** the denied part in its own small commit, so the rest passes normally. Deploy
   that part to get its own nonce.
4. **Override** only after the operator said explicitly that it is approved on purpose:
   `phoenix-authorize --task TASK --reason PURPOSE -- phoenix-security-override NONCE`. One
   critical dialog appears; closing it uses up the nonce, and a new one needs a new approval.

A policy change first goes through the [administrator transition](policy-transitions.md), where
the installed reviewer must approve. Without a nonce, for example after changes to the
reviewer's login, only the operator can vouch: give them one native command,
`phoenix-switch --trust-active`, and check the result from the system state. Shells of Claude
Desktop have `no_new_privs`, so `sudo` and `pkexec` fail there. Once a dialog is open, wait for
it; no extra questions.

For a handover ask the coordinator to pause merges to `main` first. Rebase, submit, ask for the
approval and merge in one `&&` chain: the approval binds the exact source, and until the merge
every other deployment from `main` is refused.

## Deploying from a checkout

- The client freezes the chosen checkout with its uncommitted and new files. A clean commit is
  not needed, and later edits change nothing. Reasons and branch names are context, never
  authority. Never put a secret in a reason.
- `--branch NAME` must match exactly one existing worktree, `--worktree PATH` a registered one.
  Neither creates a checkout. Put them before other rebuild options. Plain builds see only
  files known to Git; never use `path:.` instead.
- Use `test` during development and `switch` after the merge.
- The controller handles one deployment at a time. A second client ends with `timed out` and
  changes nothing: wait for the first, then repeat.
- Sandboxed clients can deploy only from mounted workspaces. With the review off they get
  directions for the host; keep authentication outside the containment.
- New commits, also of documentation, make `main` differ from the approved source, and the
  updater waits for the next deployment. Do not commit a receipt just to match again.

## Changing the review or the controller

- Everything about the review stays behind `securityReview.enable`. Turning it off must leave
  authentication, exact binding and rollback, and never give an agent root.
- The reviewer is a pinned binary on the operator's subscription. Never pass `--bare` or an API
  key; both cost API credits. Keep tools, MCP and settings off, and all limits on. Routine
  updates must not replace it. Backends differ only in call, login file and marker.
- The web lookup for flagged names stays advice on a denial. It never sees the difference and
  never influences approval.
- It reviews security in the frozen difference, not code quality or distributor packages.
  Routine Nixpkgs updates are trusted; new packages and sources need the operator.
- Origin is proven by fetching, not by the store. Take `.drv` files only from the
  controller's own evaluation, and keep the proof [before the review](security-review.md#where-content-comes-from).
- Policy and exact tool versions are versioned separately. The installed recipe and
  publisher-verified Nixpkgs prove a tool update, never the candidate itself. Publish a
  successor approval only from an approved predecessor.
- Context comes from the closest approved state with the same policy and target, on any branch,
  not from the latest one. A merge of approved changes is a new state.
- A client shows a filtered summary of a denial before it explains the override. Native error
  output stays private. Reading an old explanation changes nothing and is bound to the caller.
- polkitd 128 crashes on `unix-session` subjects, so pass the user manager's process. Try new
  `CheckAuthorization` shapes as the user with flags 0 before root does.
- Test controller, worker, adapter and checkpoint together in `tests/agent-deployment.py`, with
  a denial through the real socket client, and with the review on for sandbox clients. Before a
  paid trial, run the offline case as the real reviewer user. Keep locks of tests in their own
  temporary folder.
- Package helper files one by one and pass their store paths in the configuration; a store
  script has no neighbours. Their bytes belong to the fingerprint; unrelated moves must not
  change it.
- Failures keep a bounded, typed reason all the way to the updater. Bound the kept output of a
  build, not the build. Transport limits (`transport.json`) are separate from AI limits.

## Activation and rollback

- The activation lock belongs to the process that activates, not to the controller. A passed
  file descriptor does not bind a systemd service. Keep the fixed lock when resource names or
  the reservation option change.
- For a rollback timer compare `NextElapseUSecMonotonic` with `time.monotonic_ns()`.
  `/proc/uptime` also counts suspend.
- `nix-store --query --roots` can delete stale root links. For a read-only check look at the
  known links directly.

## OpenShell

- Caller, operator and sandbox can be different users. Test them as different UIDs, and derive
  service user and roles from one account. Membership in a socket's group grants no execution.
- Network policy names the executable that really runs. Fix a changed wrapper there, never with
  a wider path pattern.
- Keep saved logins. Find the failing stage and compare the running instance with the installed
  revision before you ask for a sign-in. Never log tokens, account data or raw errors of a login.
- Replacing a sandbox takes the setup lock and the exclusive instance lock. Test with real
  competing processes. History and GUI locks are separate and must not block Native.
- OpenShell 0.1.2 collects standard input until its end, so give a command without input
  `</dev/null`. Redirect every descriptor of background jobs in a VM test.
- Pass the gateway configuration as a store path; it rejects symlinks.

## History and desktop adapters

- Missing project in the sandbox: compare its folder with the declared workspaces and the import
  marker before changing access. Import only new, eligible ones and keep the user's removals.
- Share the desktop's data as a folder, because it replaces files, and hold one GUI lock across
  both variants first. The history lock is shared and does not protect that data.
- Adapters look for meaning (events, action keys), not for generated names, and leave the
  original code intact. Unknown permission logic must stop the build, never be guessed.
- Permission changes: check every place that saves a preference and what a resumed chat really
  sends. The current chat's restriction beats a saved preference. `Approve for me` is
  `guardian-approvals`, not `auto`. Then check the return to Native.
- `inspect_layout` checks the history without a handoff. It proves neither stopped writers nor
  intact databases.

## New optional controls

- They stay off until the real workflow was accepted: for shutdown the GUI, for reservations
  two competing agents with a crash, for identity the whole chain with saved login.
- A failure of the test setup is not a defect of the product. Evaluate the generated VM script
  under the chosen options first, and watch from outside the part you stop.
