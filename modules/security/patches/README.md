# Local patches

- [pam-u2f-polkit-retries.patch](pam-u2f-polkit-retries.patch)
  lets Polkit keep waiting after authenticator action timeouts and offer
  the FIDO2 PIN after three biometric misses, before password fallback.
  [The security module](../default.nix) limits the
  override to Polkit. Provenance is `bb5852c`. Remove when the installed stack
  can provide that Polkit-only behavior through supported configuration.
  Check the [PAM fixture](../tests/pam-desktop-conditional.nix)
  and the retry, PIN, password and Cancel paths in a real Polkit prompt.
