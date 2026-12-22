# Phoenix Letter

Write German formal letters in [Typst](https://typst.app) or Markdown and get a clean,
accessible PDF that fits a DIN 5008-B window envelope.

- **Correct layout:** address window, information block, fold marks and page numbers.
- **Good typography:** justified text, German hyphenation, no lonely lines at page breaks.
- **Accessible:** passes the PDF/UA-1 checks of Typst and veraPDF.
- **Strict where it matters:** a missing sender or recipient stops with a clear message
  instead of producing a wrong letter.
- **From Obsidian too:** an adapter turns a note into a letter.

**Status:** in daily use, and still changing. Developed inside
[Phoenix](https://github.com/v-avuso/phoenix-os-config); report issues and suggest
changes there.

## Installation

Requires Typst 0.14 and the font Liberation Sans. Typst downloads the one dependency,
[Letter Pro](https://github.com/Sematre/typst-letter-pro), by itself.

Put this repository into Typst's folder for local packages (on Linux; see Typst's
[package folders](https://github.com/typst/packages#local-packages) for other systems):

```sh
~/.local/share/typst/packages/local/phoenix-letter/0.1.0
```

## A letter

```typst
#import "@local/phoenix-letter:0.1.0": phoenix-letter
#show: phoenix-letter.with(
  sender: (name: "Erika Beispiel", address: "Musterstraße 12, 12345 Musterstadt"),
  recipient: [Stadtverwaltung Musterstadt\ Rathausstraße 1\ 12345 Musterstadt],
  subject: "Stellungnahme",
  date: "19.10.2026",
)
Sehr geehrte Damen und Herren,

= Ausgangslage
Hier steht der Brieftext.

Mit freundlichen Grüßen
```

`typst compile letter.typ` creates the PDF; the closing name is added for you. All
parameters are in the [template documentation](template/README.md).

## From Obsidian

The Obsidian plugin Omd2Typst exports
notes with a Typst template. Put `adapters/omd2typst/phoenix-letter.typ` into your vault,
register it in the plugin and choose **Export as PDF with template… → phoenix-letter**.

### Fields of a note

Use these exact **flat** YAML keys. Omd2Typst 0.9.0 flattens nested YAML mappings,
so `sender: {name: ...}` is not supported. Replace all placeholders privately:

```yaml
---
subject: "Anregungen zur Parkgestaltung"
date: "19.10.2026"
reference: "PG … …/…"
language: de
sender_name: "Vorname Nachname"
sender_address: "Straße Hausnummer, PLZ Ort"
sender_extra: "Optionale Telefonnummer oder E-Mail"
recipient: |
  Stadtverwaltung Ort
  Straße Hausnummer
  PLZ Ort
---
```

Omd2Typst’s inline frontmatter editor defines an **insertion template**, not
export-time defaults. Run **Omd2Typst: Insert frontmatter** in an existing note
to merge missing keys from it, preserving existing values. Keep the flat keys
above, not `sender.name`. This applies to both inline and Markdown-file
insertion sources; neither supplies export-time fallback metadata. The plugin’s separate default-language setting does
not supply sender fields; repeating `language: de` is harmless.

ISO dates, German numeric dates and written German month names are rendered as
`DD.MM.YYYY`; custom date text is preserved. `sender_extra`, `reference` and
`date` may be omitted; no date is invented.
Nonblank `sender_name`, `sender_address` and a nonempty `recipient` are required.
Missing required identity/address fields stop compilation with a descriptive error;
there are no public personal defaults. `recipient`
uses YAML literal multiline syntax. `subject` also supplies the PDF title and
`sender_name` supplies the author. `signature` controls only the closing name, never PDF authorship. Only these listed keys reach
the wrapper. Unrelated metadata such as `chatgpt_chat` stays out of rendered text
and PDF metadata, though the plugin can include it in intermediate `.typ` source.
`title`, cover and TOC metadata are deliberately unused by this letter adapter.
Keep the greeting and closing as plain Markdown paragraphs. The closing name is
generated from `sender_name` with signing space. Omit `signature` or use `signature: ""`
for that default; use `signature: "Other name"` to override or `signature: " "` to
suppress it. An existing plain body paragraph exactly matching `sender_name` is
removed to avoid duplication; inline mentions remain unchanged.

Language defaults to German (`de`); `en` is accepted for English body hyphenation,
while the requested footer/reference labels remain German.

## How it is organized

- `template/` is the Typst package. It knows nothing about Obsidian;
  [its rationale](template/DOCU.md) records design, measurements and credits.
- `adapters/omd2typst/` is the only copy of the converter adapter.
- `lib.typ` and `typst.toml` at the top are links into `template/`, so the repository
  works as a package folder.

Private defaults stay in the vault. Inline/file frontmatter templates are insertion
sources rather than background export defaults; note values remain explicit.
Unknown keys are excluded by an allowlist, though intermediate generated `.typ`
files can contain them. These are converter semantics, not template styling.

The adapter reconstructs numbered chamber-address items as text before list
realization. A show-rule-only replacement previously left invalid PDF list tags.
It normalizes the shallowest Markdown heading depth to H1 using semantic show-set
rules, preserves relative hierarchy and rejects skipped levels in strict UA export.
It queries source depth rather than the changing rendered level to avoid convergence
loops. These conversion responsibilities stay outside the reusable template.

## Integration checks

Run `python3 tests/run.py /path/to/omd-to-typst/main.js` from this directory with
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
by the doubles or machine checks. See the template's [rationale](template/DOCU.md)
for visual QA history, accessibility limits and upstream attribution.

## Future scope

[VISION.md](VISION.md) collects ideas for a standalone application.
