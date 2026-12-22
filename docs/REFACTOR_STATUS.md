# Refactoring: status and going live

Temporary. Delete this file with the last step.

Branch `refactor/architecture`. Nothing is merged, deployed or pushed. The goal, layout
and rules are in the [architecture](ARCHITECTURE.md).

## Proof that nothing changes

Both complete systems were built and compared file by file, ignoring store hashes. `main`
reproduces the running system exactly. 4,778 of 4,788 packages are the same. The rest:

| What differs | Why |
| --- | --- |
| Agent folder, WoW toolkit, letter templates | Documentation, `checks` files and test paths only |
| Firefox configuration | Three comments name the new folders |
| Codex desktop | Loads the same script from its own store path instead of the whole repository |
| System activation, udev rules, tmpfiles | Same lines in another order |
| User activation | The same five settings files, restored in one step instead of three |
| Repository copy and top-level system | Contain the above |

The policy and toolchain fingerprints equal the installed ones. To check again, build
`nixosConfigurations.metal-4tb` from both branches.

## Going live

Merge and deploy each step in one sitting; the nightly update runs at 21:00.

1. **Source limit 8 MiB**, branch `fix/deployment-source-limit`. Changes the policy
   fingerprint, so it needs an authorized security-policy handover: deploy, then confirm the
   pending request with `phoenix-security-override`. The request must show the fingerprints
   `d1c97e47…` → `0cb9009d…`.
2. **This branch.** Rebase onto `main` (only `docs/AGENT_SANDBOX.md` and the updates
   README conflict: keep this branch's text and write 8 MiB; tried, all checks pass), compare fingerprints with the installed ones, and
   deploy with `phoenix-test`. The difference is larger than the reviewer accepts, so it
   ends in one authorized override. Check the desktop, then `phoenix-switch`.
3. **The name `metal-4tb`,** after one successful nightly update. The deployment policy and
   `commands/phoenix-target` still know the computer under its old name and by its disk ID.
   Replace that by the host name and a check of the disks the new system declares, before
   every activation. This changes the policy again and needs `phoenix-switch --trust-active`
   by a person. Afterwards remove the `metal-4tb` output, and let other computers use the
   `phoenix-*` commands.

## Going back

The boot menu alone is not enough: `main` still contains the new version, and the next
update at 21:00 can prepare it again for the following start.

1. Before each merge, note `git rev-parse main` as BEFORE. After it, note the new one as
   AFTER.
2. If something is wrong, start the previous generation from the boot menu.
3. Pause the updates: `sudo systemctl stop phoenix-updates.timer`. This lasts until the
   next start, so repeat it after a reboot until step 4 is done.
4. Take the step out of `main` and deploy the result in the normal way:

   ```sh
   git revert --no-commit BEFORE..AFTER && git commit
   ```

5. Start the timer again: `sudo systemctl start phoenix-updates.timer`.

## Kept working

- `codex/nixos-26.11-graphics-trial` is untouched. Replaying it with
  `git cherry-pick -m 2 c630204` places five of its six files by itself; its NVIDIA block now
  belongs in `hosts/phoenix/graphics.nix`. The result evaluates and its checks pass.
- Secure Boot and TPM unlocking (prepared, keys not yet enrolled) build to the same files as before.
