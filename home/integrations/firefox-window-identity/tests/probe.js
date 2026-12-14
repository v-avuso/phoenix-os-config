
// Test-only autoconfig probe: report window identities, optionally open one
// more window, then quit cleanly so the session (and identities) are saved.
Services.obs.addObserver(() => {
  const { setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");
  const report = label => {
    const ids = [];
    for (const win of Services.wm.getEnumerator("navigator:browser")) {
      const preface = win.document.documentElement.getAttribute("titlepreface") ?? "";
      ids.push(
        [...preface].map(c => ({ "⁣": "|", "​": "0", "‌": "1" })[c] ?? "?").join("")
      );
    }
    dump(`PHOENIX-PROBE ${label} ${JSON.stringify(ids)}\n`);
  };
  setTimeout(() => {
    report("start");
    const extra = Services.prefs.getIntPref("phoenix.test.open", 0);
    for (let i = 0; i < extra; i++) {
      Services.wm.getMostRecentWindow("navigator:browser").OpenBrowserWindow();
    }
    setTimeout(() => {
      report("end");
      Services.startup.quit(Ci.nsIAppStartup.eAttemptQuit);
    }, 3000);
  }, 3000);
}, "sessionstore-windows-restored");
