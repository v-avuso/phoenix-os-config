# Local patches

- [psysonic-safe-output.patch](psysonic-safe-output.patch) filters
  ALSA's discard-only null PCM and recovers a missing saved device after
  the system default opens. [The music module](../default.nix)
  applies it to Psysonic 1.55.0 at `bd6c320`. Provenance is `14c0285`.
  Remove when the unpatched candidate passes the
  [output regression cases](../tests/psysonic-output.py)
  with concurrent settings preserved and audible playback confirmed.
