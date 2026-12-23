# How Phoenix Letter is built

## How it is organized

- `template/` is the Typst package. It knows nothing about Obsidian;
  [its rationale](../template/DOCU.md) records design, measurements and credits.
- `adapters/omd2typst/` is the only copy of the converter adapter.
- `lib.typ` and `typst.toml` at the top are links into `template/`, so the repository
  works as a package folder.

Private defaults stay in the vault. Inline/file frontmatter templates are insertion
sources rather than background export defaults; note values remain explicit.
Unknown keys are excluded by an allowlist, though intermediate generated `.typ`
files can contain them. These are converter semantics, not template styling.

The adapter reconstructs numbered address lines as text before list
realization. A show-rule-only replacement previously left invalid PDF list tags.
It normalizes the shallowest Markdown heading depth to H1 using semantic show-set
rules, preserves relative hierarchy and rejects skipped levels in strict UA export.
It queries source depth rather than the changing rendered level to avoid convergence
loops. These conversion responsibilities stay outside the reusable template.

## Integration checks

Run `python3 tests/run.py /path/to/omd-to-typst/main.js` from the top folder with
Typst, Node, Poppler, pypdf and veraPDF available. The component runner owns disposable fixtures and an aggregation-to-canonical
adapter link. Never run its lower-level reload fixture against a live vault or
repository adapter: it deliberately edits its disposable copy.

The installed plugin's real WASM conversion/export is exercised with filesystem
Obsidian doubles. It checks same-folder export, source reload, metadata filtering,
address normalization, layout, regular/bold font subsets and links. Strict UA-1
compilation plus veraPDF report checks must pass; the structural checker verifies
German language/title, H1/H2, expected reading sequence, artifacts, wrapped link
quadrilaterals and decoded metadata exclusion. A deliberately skipped heading level
must fail. Core standalone/pagination fixtures remain in `template/tests/`.

Runtime needs the separately installed Obsidian/Omd2Typst plugin and the standalone
template dependencies. Node/Poppler/pypdf/veraPDF/Java are development-test tools,
not ordinary export requirements.
The previous full cached suite took about 5.2 seconds; initial Java downloads are
separate costs. This is not a performance guarantee. Live Electron discovery,
screen-reader usability and all future content-dependent cases are not established
by the doubles or machine checks. See the template's [rationale](../template/DOCU.md)
for visual QA history, accessibility limits and upstream attribution.
