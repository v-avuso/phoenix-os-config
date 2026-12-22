// Export every open tab as Markdown for Obsidian:
//   # Tabs <YYYYMMDD-HHMM>  ->  ## Pinned  ->  ## <group> per tab group  ->  ## Ungrouped
// Each tab is "- [Title](URL)". Windows are read in order; groups keep their
// tab-strip order. Private windows are skipped unless the add-on runs there.

const NO_GROUP = -1;

export async function collectTabs(browser) {
  const tabs = await browser.tabs.query({});
  const groups = browser.tabGroups ? await browser.tabGroups.query({}) : [];
  return { tabs, groups };
}

const pad = n => String(n).padStart(2, "0");
// Local time as YYYYMMDD-HHMM.
const stamp = date =>
  `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}-${pad(date.getHours())}${pad(date.getMinutes())}`;

export const exportFileName = date => `tabs-${stamp(date)}.md`;

const oneLine = text => text.replace(/\s+/g, " ").trim();
// Link text: escape what would end the link, or start a code span or HTML tag
// that swallows it.
const escapeTitle = title => oneLine(title).replace(/[\\[\]`<]/g, "\\$&");
// Link target: encode what would end the URL early.
const escapeUrl = url => url.replace(/[\s()<>]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase().padStart(2, "0"));
const line = tab => `- [${escapeTitle(tab.title || tab.url)}](${escapeUrl(tab.url)})`;

export function tabsToMarkdown(tabs, groups, date) {
  const ordered = [...tabs].sort((a, b) => a.windowId - b.windowId || a.index - b.index);
  const sections = [["Pinned", ordered.filter(tab => tab.pinned)]];
  const loose = ordered.filter(tab => !tab.pinned);
  const byId = new Map(groups.map(group => [group.id, group]));
  const grouped = new Map();
  for (const tab of loose) {
    const id = tab.groupId ?? NO_GROUP;
    if (id !== NO_GROUP) {
      grouped.set(id, [...(grouped.get(id) ?? []), tab]);
    }
  }
  for (const [id, members] of grouped) {
    sections.push([oneLine(byId.get(id)?.title ?? "") || "Unnamed group", members]);
  }
  sections.push(["Ungrouped", loose.filter(tab => (tab.groupId ?? NO_GROUP) === NO_GROUP)]);

  const out = [`# Tabs ${stamp(date)}`];
  for (const [name, members] of sections) {
    if (members.length) {
      out.push("", `## ${name}`, "", ...members.map(line));
    }
  }
  return out.join("\n") + "\n";
}
