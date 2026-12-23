# Firefox

## Intentions

Keep the hardened and compatibility profiles reproducible and retain the clean
profile as an extension-free fallback. Aloud adds local reading and MP3 export
through the existing profile extension packages.

All three profiles save downloads to the system Downloads folder without a
location prompt and save unfamiliar file types by default. RSS downloads use
the managed Save File action.

## Aloud

In Aloud **Settings → Voice**, download **Phonon** once per profile. A fresh
install uses **Zoey** (American English). If you already chose another voice,
use the English voice board to assign a Phonon voice. The Phonon model is
licensed for non-commercial use and runs on the CPU.

Download **Kokoro** separately to keep it available as an alternative. In
**Settings → Advanced**, keep **Use WebGPU acceleration when available** enabled
and check whether Aloud detects a GPU. The Nix configuration enables Firefox
WebGPU for pages and workers in both Aloud profiles. Aloud automatically
selects full-precision Kokoro on a supported GPU and quantized Kokoro on CPU.
Voice selections and downloaded models are managed by Aloud in each profile.

To check the workflow after setup, preview Zoey from the voice list. On a
regular web page, select a paragraph and choose **Read selection aloud** from
the context menu. Switch tabs and check that playback continues. With the page
still open and the network disconnected, use **Save as MP3 → Make the MP3 →
Save file** in the reading bar and play the saved file.

Keep Firefox's **Work Offline** mode off for this check. It can block Aloud's
packaged model manifest even when the voice model is already on disk.

## Add-on trust

Firefox runs as **Developer Edition** (`phoenix.firefox.edition`), which honors
the unsigned-add-on setting, so [own add-ons](own-addons/README.md) load
without Mozilla signing. Mozilla signing never stopped a planted add-on:
anyone can sign one with a free account, and Home Manager's
`extensions.autoDisableScopes = 0` enables whatever lands in a profile. These
root-owned layers replace it:

- **Allowlist policy:** `ExtensionSettings."*"` is blocked; only add-on IDs
  in the profile extension packages are allowed.
- **[`addon-integrity.js`](addon-integrity.js)** (autoconfig, runs before the
  add-on manager): each allowlisted add-on in a profile must resolve to its
  Nix store XPI. Other files under that ID and staged installs move to
  `<profile>/phoenix-addon-quarantine`, and the path cache is dropped so
  Firefox rescans. It also makes Firefox read every manifest again, because
  store files share one timestamp and updates would otherwise go unnoticed. Only after a clean check is
  `xpinstall.signatures.required` locked off; on error signatures stay
  required. It also locks add-on updates (Nix pins versions), extension
  scopes, remote debugging and automation mode (which could replace the
  policy) off.
- **Deployment:** changing an add-on means a commit and an authorized Phoenix
  deployment with its security review.

Malware running as the user can still bypass any browser setting, for example
by starting its own browser on the profile or reading cookies. These layers stop
planted and swapped add-ons; they are not a sandbox.

Developer Edition is a beta. Its default profile is named
`dev-edition-default` (the `hardened` directory), and a `firefox` launcher
keeps scripts and saved sessions working. To return to release, set
`phoenix.firefox.edition = "release"`; release then opens the newer profiles
with `MOZ_ALLOW_DOWNGRADE` and skips own add-ons. Holds and sources in
`config/updates.json` apply to the selected edition, but a hold's
`resumeAtVersion` compares release versions.

The hardened and compat profiles use the own **Phoenix Black** theme
([`own-addons/phoenix-black`](own-addons/phoenix-black/manifest.json)); a
colored theme also removes Developer Edition's Nova toolbar gradient.
Firefox ignores `extensions.activeThemeID` for an existing profile, so
[`active-theme.js`](active-theme.js) enables the theme named there at startup;
theme choices made in Firefox revert on restart.

Test: `modules/apps/firefox/tests/addon-trust.sh` (needs `zip` and `unzip`).
