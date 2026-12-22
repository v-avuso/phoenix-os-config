# Thunar

The file manager with previews, image conversion, archives and live theme changes.

- **Create Archive** opens Engrampa with `.7z` as default. A password turns on
  AES-256 encryption; "Encrypt the file list" also hides the file names.
- **Create ZIP** and **Convert image** never overwrite a file. Conversion to JXL is
  lossless and keeps the original.
- **Theme:** Caelestia writes the colors, and a running window follows them. A
  broken theme file keeps the last good colors. Removing rules can need a restart.
- **Settings:** preferences and custom actions come from Nix. Bookmarks, history and
  sessions belong to Thunar.

`default.nix` installs Thunar with its plugins and [one patch](patches/README.md);
`home.nix` holds preferences and actions.
