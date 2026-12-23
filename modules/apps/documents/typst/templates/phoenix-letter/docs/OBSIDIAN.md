# Letters from Obsidian

The plugin Omd2Typst exports notes with a Typst template.

1. Install Phoenix Letter as described in the [README](../README.md#-getting-started).
2. Put `adapters/omd2typst/phoenix-letter.typ` into your vault and register it in the plugin.
3. Give a note the fields below and choose **Export as PDF with template… → phoenix-letter**.

## Fields of a note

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
