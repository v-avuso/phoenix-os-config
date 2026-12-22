# Desktop apps

## Claude Desktop

The Phoenix metal hosts package Anthropic's official x86-64 Linux beta using
the [danielbodart flake](https://github.com/danielbodart/claude-desktop).
Update the reviewed revision and lock together after checking the new package
against Anthropic's signed apt index. Nightly updates leave this pin alone. Each
app release also fixes the Claude Code version its sessions run.
Phoenix uses its existing Nix cache policy.

Launch **Claude** in Hyprland and sign in with a Claude account or organization
SSO. Google sign-in opens the existing Firefox install using its absolute
package path, since Claude restricts its launch PATH. The `claude://` callback
returns to the app. If prompted, unlock the GNOME
login keyring to persist sign-in. Code and Cowork require an eligible plan.
Choose a project folder for local Code. The launcher inherits the user's Git
and shell tools and supplies the downloaded Linux Code binary with an ELF
interpreter in a private mount namespace. Chromium retains its own sandbox.

Local Code sessions (v2.1.277 and later) read `AGENTS.md` natively; the
repository keeps no `CLAUDE.md`, which would suppress that.
For deployment and automatic diagnostics from Code, see
[local agent sessions](../development/ai/agent/authorization/README.md#local-agent-sessions).

Cowork uses the package's headless QEMU, OVMF, and Anthropic's bundled
virtiofsd. Log out and back in once to pick up `kvm` membership. Keep about
25 GB free for the workspace. The Linux beta omits Computer Use and dictation.
See [Anthropic's Linux requirements](https://code.claude.com/docs/en/desktop-linux).

## Gaming

The [games module](games/README.md) enables Steam and owns game-specific
compatibility configuration.

## Typst document publishing

The [documents module](documents/typst/README.md) installs Typst and makes
Phoenix's Omd2Typst-compatible template adapters available under
`~/.local/share/phoenix/typst/templates`. Omd2Typst itself remains managed per
Obsidian vault.

## Desktop media viewers

`media-viewers.nix` owns the Home Manager viewer settings and video, audio,
and image MIME defaults. Thunar uses the packaged `mpv.desktop` and
`swayimg.desktop` entries. Browser, directory, and other defaults retain their
existing owners.

mpv opens local video and audio in its built-in pseudo-GUI, with controls that
appear on mouse movement and hide automatically. Embedded album artwork takes
priority when available. The entire playlist repeats indefinitely, including a
single file; neighboring files are not automatically added. Psysonic remains the Navidrome library client; its
pinned version cannot open arbitrary local audio paths. Gwenview remains
available through Open With for image editing/conversion.

swayimg starts without an information overlay (`i` toggles it). Opening one image
also loads adjacent images in the same directory, sorted alphabetically.

| Input | Viewer action |
| --- | --- |
| Left / Right | Previous / next image |
| Wheel up / down | Zoom in / out around the pointer |
| Ctrl + wheel | Pan vertically |
| Alt + wheel | Pan horizontally |
| Shift + wheel | Previous / next image |
| Down | Pan vertically |
| Up / F11 / F | Toggle fullscreen |
| Left mouse drag | Pan |
| Backspace | Restore optimal zoom and centered position |

After authorized activation, double-click a JPEG or JXL in Thunar and check
adjacent-image navigation, pointer-centered zoom, modified-wheel panning,
fullscreen, drag, and Backspace reset. Check MP4/WebM playback and OPUS/MP3
playback with and without embedded artwork in mpv.
