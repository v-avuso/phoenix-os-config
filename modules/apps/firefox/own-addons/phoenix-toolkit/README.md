# Phoenix Firefox Toolkit

## Intentions

One own add-on that collects small personal browser tools, so a new tool is a
module and a popup section rather than a new add-on, ID and allowlist entry.

## Tools

- **Tabs to Markdown** ([`tools/tab-export.js`](tools/tab-export.js)): copies
  or saves (to Downloads, `tabs-YYYYMMDD-HHMM.md`) every open tab for Obsidian:
  `# Tabs YYYYMMDD-HHMM`, then
  `## Pinned`, one `## <group>` per tab group, `## Ungrouped`; each tab is
  `- [Title](URL)` with `[ ]` escaped in titles.

## Add a tool

Add a module under `tools/`, a section and handler in `popup.html` and
`popup.js`, any new permission in `manifest.json`, and bump `version`. Keep
tool logic pure where possible and test it under `tests/` (excluded from the
package):

```bash
node home/firefox/own-addons/phoenix-toolkit/tests/tab-export.mjs
```

See [own add-ons](../README.md) for deployment and the development loop.
