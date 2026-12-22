# Shared chats

Native and Sandbox show the same chats, projects and pins.

**Never run `codex-history-enable --apply` again, and never restore the original Native
databases.** They are out of date since the handover and would replace newer chats.

- Open **ChatGPT Community (Sandboxed)**. If the other variant is running, choose Keep
  current, or Close and switch. Let running work finish first.
- Sandbox chats use **Custom (config.toml)**; OpenShell is their boundary. **Approve for me**
  needs a nested sandbox that cannot start there.
- **ChatGPT Community (Native)** is the way in for repairs. It uses **Approve for me**.
- Browser profiles and permission preferences stay separate. No new sign-in is needed.
- Missing chats, changed pins or unexpected permissions: stop and report them.
- `codex-desktop-sandboxed` in a terminal stays in the foreground until the window closes.
- `Operation not permitted` at the broker socket comes from Codex's own command sandbox, see
  [the supported route](authorization/README.md#native-codex-command-sandbox). It needs no
  sign-in and no trust change.
- Work in other checkouts: `/home/v/.codex/worktrees` is available inside the sandbox.

A new installation needs the [cold handoff](history-layout.md#explicit-cold-handoff) once.
