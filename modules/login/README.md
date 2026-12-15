# Login

Low-friction desktop login for the Hyprland host (metal). The Plasma VM keeps SDDM.

## Intentions

- Log in with a YubiKey Bio fingerprint and fall back to the password, with the
  last user preselected.
- After login, Secret Service apps (ChatGPT, Claude desktop, browsers) find the
  keyring already unlocked: no second password.
- Accepted trade-off: an unlocked keyring is readable by anything running as
  the user, the same as after a manual unlock. Per-app isolation is out of scope.

## Greeter

greetd + ReGreet under cage, on one output (`-m last`). greetd's PAM service
uses the `login` substack, so the shared `pam_u2f` rule (`sufficient`,
`userverification=1`) runs as soon as the user is selected. ReGreet shows the
"touch the device" cue. An absent key or rejected fingerprint falls through to
the Unix password. ReGreet remembers the last user and session in
`/var/lib/regreet`.

SDDM was replaced because it collects the password before PAM starts, which
made the key touch redundant. The DankMaterialShell/Quickshell greeters were
the prettier alternative, but each is a second shell runtime to maintain.

## Keyring unlock

`pam_gnome_keyring` can only unlock with a typed password, which a Bio login
never provides. Instead:

1. `phoenix-keyring-enroll` (run once) checks the entered keyring password,
   then seals it with `systemd-creds --user --with-key=host+tpm2 --tpm2-pcrs=`
   to `~/.local/state/phoenix/keyring.cred`.
2. The `phoenix-keyring-unlock` user service runs at `graphical-session.target`.
   It decrypts the credential and pipes it to `keyring-unlock.py`, which calls
   GNOME Keyring's `UnlockWithMasterPassword` over a plain Secret Service
   session for every locked collection. `gnome-keyring-daemon --unlock` cannot
   unlock an already running daemon.

Only this user on this machine (host key plus TPM) can decrypt the credential.
A copied file is useless elsewhere. No PCR binding, because Secure Boot
enrollment changes PCR 7. The password goes through stdin pipes only, never
argv, environment, logs, or plaintext files. A collection with a different
password stays locked; tick its "unlock whenever I'm logged in" option once.
After changing the keyring password, run the enrollment again.

## Recovery

- Bad greeter start: pick the previous generation in the boot menu, or log in
  on a TTY with the password.
- Remove `~/.local/state/phoenix/keyring.cred` to return to manual unlock.
