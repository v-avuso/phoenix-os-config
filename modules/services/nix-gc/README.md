# Generation retention and store cleanup

## Intentions

- Recovery matters more than disk space: many deployments happen without a
  reboot, so recent generations may contain drivers that never went through a
  boot. A generation that is known to boot must always remain.
- One rule serves the weekly timer, `phoenix-gc` and the boot menu.

## Retention rule

[`generations.py`](generations.py) keeps the union of:

- every system generation created in the last 14 days;
- the newest 10, whatever their age;
- the booted system, the current profile, and the last 5 known-booted systems.

Everything else is deleted before the upstream `nix-gc` service collects
unreachable store paths, every Sunday at 22:30 Europe/Berlin, after the nightly update. `phoenix-gc` starts
the same service. Preview without deleting: `python3 generations.py prune --dry-run`.

The timer is persistent: changing its time can start a cleanup during the switch itself,
which probably removes build inputs the deployment still needs. Build the system as the user
first, then deploy again.

**Known-booted** means the desktop session of a boot lasted ten minutes.
`phoenix-record-boot` then records `/run/booted-system` in
`/var/lib/phoenix-generations/booted`. Switching without a reboot records nothing
new. Boots before this module was installed are unknown, except the running one.

## Boot menu

The boot partition is 1 GiB and one kernel and initrd pair takes 45 MB. Generations
share identical pairs (27 shared one in December 2026), but the worst case is one
pair each, so the menu stays at 20 entries. The
[Lanzaboote hook](../../../hosts/phoenix/secure-boot.nix) reserves entries for
the pinned generations and fills the rest with the newest. Older kept generations
stay selectable with `nix-env -p /nix/var/nix/profiles/system --switch-generation N`
followed by `/run/current-system/bin/switch-to-configuration boot`, which adds it to the
menu as the current profile. systemd-boot targets without Lanzaboote do not get this limit.

The weekly run also deletes `loader/entries/nixos-*.conf` files whose kernel file no longer
exists. They were left by the plain systemd-boot used before Lanzaboote, which never cleans
that folder. Entries with a kernel, and entries of other systems, stay.

## Storage notification

After each cleanup, `phoenix-storage-check` notifies the desktop when the store is
still above 500 GiB or less than 1 TiB is free. In December 2026, 27 generations
used 78 GiB and one busy week left 1 TiB of garbage. The numbers are always logged:
`journalctl -u phoenix-storage-check`. Without a desktop session only the log remains.

## Alternatives

`nix-env --delete-generations 14d` has no minimum count, and `nh clean`
(`--keep`, `--keep-since`) does not know which generations booted earlier. Lanzaboote
v1.2.0 can only take the newest N entries.

## Checks

`tests/test_generations.py` covers selection on sample data; `tests/runtime.nix` runs
the units and `phoenix-gc` in a disposable VM.
