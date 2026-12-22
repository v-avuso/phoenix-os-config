# Claude Desktop

Anthropic's official Linux beta, packaged by the
[danielbodart flake](https://github.com/danielbodart/claude-desktop). Nightly updates leave
it alone. To update, check the new package against Anthropic's signed apt index and change
revision and lock together. Each release also fixes the Claude Code version it runs.

- **Browser:** Claude narrows the launch PATH, so the launcher names Firefox by its full path.
- **Sign-in:** kept in the GNOME login keyring; unlock it when asked.
- **Code:** the app downloads a generic Linux program, which the launcher gives an ELF
  interpreter in a private mount namespace. Sessions read `AGENTS.md` natively, but not next
  to a `CLAUDE.md`, so the repository has none. Deploying from them:
  [local agent sessions](../../modules/development/ai/agent/authorization/README.md#local-agent-sessions).
- **Cowork:** runs a virtual machine; needs the `kvm` group and about 25 GB.
- **Missing in the Linux beta:** Computer Use and dictation. See
  [Anthropic's requirements](https://code.claude.com/docs/en/desktop-linux).
