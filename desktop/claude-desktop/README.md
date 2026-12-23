# Claude Desktop

Anthropic's official Linux beta, packaged by the
[danielbodart flake](https://github.com/danielbodart/claude-desktop). Each release also
fixes the Claude Code version it runs.

- **Browser:** Claude narrows the launch PATH, so the launcher names Firefox by its full path.
- **Sign-in:** kept in the GNOME login keyring; unlock it when asked.
- **Code:** the app downloads a generic Linux program, which the launcher gives an ELF
  interpreter in a private mount namespace. Sessions read `AGENTS.md` natively, but not next
  to a `CLAUDE.md`, so the repository has none. Deploying from them:
  [local agent sessions](../../modules/development/ai/agent/authorization/README.md#local-agent-sessions).
- **Cowork:** runs a virtual machine; needs the `kvm` group and about 25 GB.
- **Missing in the Linux beta:** Computer Use and dictation. See
  [Anthropic's requirements](https://code.claude.com/docs/en/desktop-linux).

## Updates

After every nightly system update, `claude-desktop-update` looks for a newer version:

1. **Signature:** version and hash come only from Anthropic's package index, signed by the
   key that is pinned with the packaging.
2. **Build:** with the packaging of `flake.lock`, so packaging code never changes unseen.
3. **Start test:** the build must open its window on an invisible screen with an empty home.

The new version starts at the next launch; a running app is never touched. If a step fails,
the current version stays and a notice appears, once per version and again after a week.
Signing in, Code and Cowork are not tested, which is what the way back is for.

**A new version is broken?** Close Claude and run

```sh
phoenix-claude-rollback
```

It needs neither Claude, a password nor the network. The version before starts again, and
updates skip the broken one until something newer appears. `--undo` returns to it. Only one
version is kept. Data stays as the newer version left it.

This is separate from the [system update](../../modules/services/updates/README.md): the app
runs without system rights, so going back needs no rebuild and no deployment, and a failure
here blocks nothing there. The price is that Git does not record the running version:
`readlink /var/lib/claude-desktop/current` shows it. The version in `flake.lock` is the
starting point and the reserve if that folder is empty. Cowork's file sharing helper comes
from there too.

**Changing the packaging** (when new versions stop building or starting): review the
upstream difference, then change revision and lock together. Of 34 versions between
September and December 2026 none needed it.
