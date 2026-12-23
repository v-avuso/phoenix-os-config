# Phoenix Letter maintenance

- `template/` owns the standalone package; `adapters/omd2typst/` owns conversion.
  Keep the public `@local/phoenix-letter:0.1.0` import and `phoenix-letter` adapter
  identifier stable during structural changes. Retain outer `lib.typ`/`typst.toml`
  compatibility links while old deployed package links remain in use; see the
  [layout](docs/TECHNICAL.md#how-it-is-organized).
- Read [template/DOCU.md](template/DOCU.md) before consequential template/design
  changes and update its affected rationale, alternatives and tradeoffs. Integration
  decisions belong in [docs/TECHNICAL.md](docs/TECHNICAL.md), not the standalone design history.
- Use Letter Pro’s composable helpers for wrapper-owned styles and metadata.
  Its simple preset disables hyphenation and assumes a sender author; verify
  rejected missing sender fields as well as actual German PDF line endings.
- Require sender name/address and recipient instead of silently omitting letter
  identity. Check the top-right sender block separately from the return row;
  one occurrence of the sender name does not prove both are present.
- Use flat sender keys. Numbered address lines can become enum items;
  verify compact spacing with the actual converter. Normalize address content
  before list realization: replacing an enum in a show rule can leave invalid PDF
  list tags. Use source heading depth for normalization; querying a level changed
  by the same rule can prevent layout convergence.
- Match reference typography against its actual exporter and the intended viewer's
  font mapping; Poppler substitution does not establish Obsidian glyphs. Measure
  line, heading and information-row baselines separately, not just one paragraph gap.
- Check the return-address row separately from recipient/window containment.
  Keep the top return row, reserved postal area and DIN B recipient start distinct;
  changing return-rule padding must not shift the recipient into the postal area.
- Use this component's [test runner](tests/run.py) with the installed Omd2Typst
  plugin; it covers standalone and converter behavior using disposable sources.
  The lower-level reload fixture deliberately edits its adapter: never point it
  at a live vault or repository adapter. See [integration checks](docs/TECHNICAL.md#integration-checks)
  and [template checks](template/README.md#validation) for commands and limits.
- **No outside code:** never take over a pull request, commit or patch from others, not even
  a good fix. Commercial licences are planned, so every line must be V's own. Use the
  description and write the fix yourself. Only code in a report whose
  [form](.github/ISSUE_TEMPLATE/report.yml) has the terms ticked may be used, no later comments.
- **New dependency, font or copied snippet:** check that its licence allows selling, then
  list it in [THIRD-PARTY.md](THIRD-PARTY.md). No copyleft (GPL, AGPL) and no
  "noncommercial" parts. Omd2Typst and Letterhead are AGPL: use them, never copy from them.
- `LICENSE.md` is the official text of PolyForm Noncommercial 1.0.0. Never edit it.
- Examples are friendly and invented, here and in commit messages. No real letters,
  addresses or legal cases.
- After a visible change, render the README picture again:
  `typst compile --ppi 110 docs/example.typ docs/example.png`.
