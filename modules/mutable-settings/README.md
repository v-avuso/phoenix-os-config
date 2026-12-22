# Mutable settings

Declare an application's JSON settings in Nix and still change them in the app.

Home Manager normally links settings read-only, so an app cannot save its own
preferences. Here every declared file stays writable. A rebuild restores the
declared content; a reboot keeps whatever you tried out in the app.

```nix
phoenix.mutableSettings.files."VSCodium/User/settings.json".source = ./settings.json;
```

| Option of a file | Default | Meaning |
| --- | --- | --- |
| `source` | required | Declared JSON file |
| `target` | the name | Path below `~/.config` |
| `type` | `object` | Expected top-level value, or `array` |
| `reassert` | read-only | Command restoring the file, for example before a service starts |

The declared content is also linked to `~/.local/share/<name>.nix-baseline`, which
makes your experiments easy to compare.

- `home.nix` holds the options and the Home Manager activation.
- `default.nix` restores the files on NixOS `switch` and `test`, and keeps them at boot.
- `writer.py` replaces a file atomically, refuses paths owned by someone else and
  leaves files alone whose content already matches.
