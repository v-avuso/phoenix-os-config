# Refactoring: status and going live

Temporary. Delete this file with the last step.

**Live since 2026-12-22, 20:40**, permanent and checked on the running desktop: monitors,
sound, network and all services. Not yet checked: a restart with login. The goal, layout and
rules are in the [architecture](ARCHITECTURE.md). Step 3 below is still open.

## Proof that nothing changes

The systems before and after were built and compared file by file, ignoring store hashes. 4,778 of 4,788 packages are the same. The rest:

| What differs | Why |
| --- | --- |
| Agent folder, WoW toolkit, letter templates | Documentation, `checks` files and test paths only |
| Firefox configuration | Three comments name the new folders |
| Codex desktop | Loads the same script from its own store path instead of the whole repository |
| System activation, udev rules, tmpfiles | Same lines in another order |
| User activation | The same five settings files, restored in one step instead of three |
| Repository copy and top-level system | Contain the above |

## Going live

1. **Done: source limit 8 MiB** (`327ae3a`), confirmed by the operator. Policy fingerprint
   `d1c97e47…` → `0cb9009d…`.
2. **Done: the refactoring** (`8f9ecec`), same fingerprint. The AI review refused it only for
   its size; the operator confirmed it.
3. **The name `metal-4tb`,** after one successful nightly update. The deployment policy and
   `commands/phoenix-target` still know the computer under its old name and by its disk ID.
   Replace that by the host name and a check of the disks the new system declares, before
   every activation. This changes the policy again and needs `phoenix-switch --trust-active`
   by a person. Afterwards remove the `metal-4tb` output, and let other computers use the
   `phoenix-*` commands.

## Going back

The boot menu alone is not enough: `main` still contains the new version, and the next
update at 21:00 can prepare it again for the following start.

1. BEFORE and AFTER are `327ae3a` and `8f9ecec` for the refactoring, `4db6387` and `327ae3a`
   for the limit. Take out the refactoring first.
2. Start the previous generation from the boot menu.
3. Pause the updates: `sudo systemctl stop phoenix-updates.timer`. This lasts until the
   next start, so repeat it after a reboot until step 4 is done.
4. Take the step out of `main` and deploy the result in the normal way:

   ```sh
   git revert --no-commit BEFORE..AFTER && git commit
   ```

5. Start the timer again: `sudo systemctl start phoenix-updates.timer`.

## Follow-up

Two modules still depend on another without an option, and the checks miss it: the sandboxed
Codex app on the normal Codex module, and Secure Boot on the cleanup module.

## Kept working

- `codex/nixos-26.11-graphics-trial` is untouched. Replaying it with
  `git cherry-pick -m 2 c630204` places five of its six files by itself; its NVIDIA block now
  belongs in `hosts/phoenix/graphics.nix`. The result evaluates and its checks pass.
- Secure Boot and TPM unlocking (prepared, keys not yet enrolled) build to the same files as before.
