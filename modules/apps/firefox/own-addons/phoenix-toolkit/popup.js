// Popup: one section per tool. Tools live in tools/ as plain modules.
import { collectTabs, tabsToMarkdown, exportFileName } from "./tools/tab-export.js";

const status = document.getElementById("status");
const report = text => { status.textContent = text; };

async function markdown() {
  const { tabs, groups } = await collectTabs(browser);
  return { text: tabsToMarkdown(tabs, groups, new Date()), count: tabs.length };
}

document.getElementById("tabs-copy").addEventListener("click", async () => {
  try {
    const { text, count } = await markdown();
    await navigator.clipboard.writeText(text);
    report(`Copied ${count} tabs.`);
  } catch (error) {
    report(`Copy failed: ${error.message}`);
  }
});

document.getElementById("tabs-save").addEventListener("click", async () => {
  try {
    const { text, count } = await markdown();
    const url = URL.createObjectURL(new Blob([text], { type: "text/markdown" }));
    await browser.downloads.download({ url, filename: exportFileName(new Date()), saveAs: false });
    report(`Saved ${count} tabs to Downloads.`);
  } catch (error) {
    report(`Save failed: ${error.message}`);
  }
});
