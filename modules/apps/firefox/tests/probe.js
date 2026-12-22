// Test-only autoconfig probe: after startup, print every add-on's ID, active
// state and signed state, then quit.
Services.obs.addObserver(() => {
  const { setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");
  const { AddonManager } = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs");
  setTimeout(async () => {
    for (const addon of await AddonManager.getAllAddons()) {
      if (addon.isBuiltin || addon.isSystem) continue;
      dump(`PHOENIX-PROBE ${addon.id} active=${addon.isActive} signed=${addon.signedState}\n`);
    }
    for (const message of Services.console.getMessageArray() ?? []) {
      if (message.message?.startsWith("Phoenix add-on integrity")) dump(`PHOENIX-LOG ${message.message}\n`);
    }
    dump(`PHOENIX-PROBE signatures=${Services.prefs.getBoolPref("xpinstall.signatures.required")}\n`);
    Services.startup.quit(Ci.nsIAppStartup.eAttemptQuit);
  }, 4000);
}, "sessionstore-windows-restored");
