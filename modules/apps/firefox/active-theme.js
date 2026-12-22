// Phoenix active theme. See modules/apps/firefox/README.md.
// Firefox ignores extensions.activeThemeID for an already-initialized profile,
// so enable the theme that Home Manager names there once add-ons are up.
// Runs as privileged autoconfig.
Services.obs.addObserver(async () => {
  try {
    const id = Services.prefs.getStringPref("extensions.activeThemeID", "");
    const { AddonManager } = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs");
    const theme = id && await AddonManager.getAddonByID(id);
    if (theme && theme.type === "theme" && !theme.isActive) {
      await theme.enable();
    }
  } catch (error) {
    Services.console.logStringMessage(`Phoenix active theme: ${error}`);
  }
}, "final-ui-startup");
