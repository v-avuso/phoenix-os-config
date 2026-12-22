// node home/firefox/own-addons/phoenix-toolkit/tests/tab-export.mjs
import assert from "node:assert/strict";
import { tabsToMarkdown, exportFileName } from "../tools/tab-export.js";

const tab = (windowId, index, title, url, extra = {}) => ({ windowId, index, title, url, groupId: -1, pinned: false, ...extra });
const tabs = [
  tab(2, 0, "Second window", "https://b.example/"),
  tab(1, 3, "Loose [draft]", "https://a.example/x (1)"),
  tab(1, 0, "Mail", "https://mail.example/", { pinned: true }),
  tab(1, 2, "`Wiki` <b>\n page", "https://wiki.example/", { groupId: 7 }),
  tab(1, 1, "Docs", "https://docs.example/", { groupId: 7 }),
  tab(2, 1, "", "about:blank", { groupId: 9 }),
];
const groups = [{ id: 7, title: "Research" }, { id: 9, title: "" }];
const date = new Date(2026, 11, 21, 16, 8);

assert.equal(tabsToMarkdown(tabs, groups, date), `# Tabs 20261221-1608

## Pinned

- [Mail](https://mail.example/)

## Research

- [Docs](https://docs.example/)
- [\\\`Wiki\\\` \\<b> page](https://wiki.example/)

## Unnamed group

- [about:blank](about:blank)

## Ungrouped

- [Loose \\[draft\\]](https://a.example/x%20%281%29)
- [Second window](https://b.example/)
`);
assert.equal(tabsToMarkdown([], [], date), "# Tabs 20261221-1608\n");
assert.equal(exportFileName(date), "tabs-20261221-1608.md");
console.log("tab-export ok");
