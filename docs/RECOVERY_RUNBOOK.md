# Recovery runbook

Phoenix restores the system. Documents, passwords, keys and app data come from your
[backups](../modules/services/backup/README.md); they are not in this repository.

## The system does not start or misbehaves

1. Choose an older generation in the boot menu. It changes the system only, not
   your files.
2. Log in, on a text console if necessary (Ctrl+Alt+F3), and read what failed:
   `systemctl --failed`, then `journalctl -b -u NAME`.
3. Correct the configuration, run `phoenix-build`, then `phoenix-switch`.

- **The disk asks for its passphrase again:** the firmware or its keys changed. Type
  the passphrase, then follow [Secure Boot recovery](../hosts/phoenix/secure-boot.md#recovery).
- **An app fails after going back:** it may already have converted its data. Restore
  that app's data from a backup, or go forward to a corrected configuration.

## New disk or new computer

1. Start the NixOS installer. Partition the disks and mount them below `/mnt`.
   This is the step that can destroy data: check the disk twice.
2. Clone this repository onto the new disk, not into the installer's memory, and enter its
   folder. All further commands run in this shell. Check the name, paths and Git identity in
   `config/user.nix`.

   ```sh
   nix-shell -p git jq
   sudo git clone URL /mnt/home/USER/repos/code/phoenix-os-config
   sudo chown -R 1000:100 /mnt/home/USER
   cd /mnt/home/USER/repos/code/phoenix-os-config
   ```

3. Describe the computer:

   ```sh
   commands/phoenix-new-host NAME --root /mnt
   ```

4. Read `hosts/NAME/`. Remove file systems that were mounted by accident, such as USB
   sticks. Add what the computer needs: device fixes, encryption, and for NVIDIA the
   graphics driver, which is never set up automatically.
   [`hosts/phoenix/`](../hosts/phoenix/default.nix) is a complete example.
5. Commit the folder, then install. The installer does not know your Git name yet:

   ```sh
   git config user.name "NAME"
   git config user.email "ADDRESS"
   git add hosts/NAME config/user.nix
   git commit -m "feat(hosts): add NAME"
   sudo nixos-install --root /mnt --flake .#NAME
   ```

6. Set your password, or you cannot log in: `sudo nixos-enter --root /mnt -c 'passwd USER'`.
7. Reboot. Later changes go live with `sudo nixos-rebuild switch --flake .#NAME`; agents
   and the `phoenix-*` commands cannot deploy on a new computer yet.

Only the disk or a monitor changed? Run the command with another name, compare the new
folder with the existing one, and take over what differs.

## The old disk is not a fallback while online

The previous 1 TB disk can still hold an installation from October 2026. It has the
**same Syncthing identity** and an outdated index: started online, it can spread old files
and deletions to all devices.

- Prefer a live USB to read its files.
- If you must start it: unplug the network, press **e** in its boot menu, and add
  `systemd.mask=syncthing.service systemd.mask=syncthing-init.service systemd.mask=phoenix-updates.service systemd.mask=phoenix-updates.timer systemd.mask=NetworkManager.service`.
  Check that all five are inactive before you connect anything.

## Restore private data

- SSH and signing keys, tokens and the password database: from the place where you keep
  them encrypted. They never belong in Git or a chat.
- Syncthing: restore its identity or pair the devices again, then let it finish before
  you delete anything. Synchronization is not a backup.
- YubiKey: create the [local mapping](../modules/security/YUBIKEY_PAM.md) again.
- Repositories: clone them. Skip caches.

## Done when

- Login works with the fingerprint and with the password, on all monitors.
- The fans follow the [cooling policy](../hardware/fan-control/README.md), and the
  firmware takes over when it stops.
- `systemctl --failed` is empty and ClamAV has its database.
- Git, synchronization and one restored document work.
- An older generation still starts.
