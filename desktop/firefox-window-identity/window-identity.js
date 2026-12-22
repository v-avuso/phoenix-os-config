
// Phoenix Firefox window identity. See home/integrations/firefox-window-identity.
// Gives every browser window a persistent number stored with Firefox's own
// session and prefixes it to the window title as invisible characters, so the
// compositor's session restore can return each window to its own workspace.
// Runs as privileged autoconfig: release Firefox loads only signed extensions.
try {
  (() => {
    const KEY = "phoenix-window-id";
    // U+2063 brackets a binary number written with U+200B (0) and U+200C (1).
    const EDGE = "\u2063";
    const BITS = ["\u200b", "\u200c"];
    const encode = id => EDGE + id.toString(2).replace(/[01]/g, bit => BITS[bit]) + EDGE;
    let SessionStore = null;
    const report = error => Components.utils.reportError?.(error) ?? console.error(error);

    const browserWindows = () => {
      const windows = [];
      for (const win of Services.wm.getEnumerator("navigator:browser")) {
        if (!win.closed && win.gBrowser) {
          windows.push(win);
        }
      }
      return windows;
    };

    // null: SessionStore does not track the window (yet); 0: no identity.
    const storedId = win => {
      let value;
      try {
        value = SessionStore.getCustomWindowValue(win, KEY);
      } catch {
        return null;
      }
      const id = Number.parseInt(value, 10);
      return Number.isSafeInteger(id) && id > 0 ? id : 0;
    };

    const show = (win, id) => {
      win.document.documentElement.setAttribute("titlepreface", encode(id));
      win.gBrowser.updateTitlebar();
    };

    // Keep identities unique: a window reopened from history can carry an
    // identity that a live window already uses. Earlier windows keep theirs.
    const assignAll = () => {
      const used = new Set();
      const unassigned = [];
      for (const win of browserWindows()) {
        const id = storedId(win);
        if (id === null) {
          continue;
        }
        if (id && !used.has(id)) {
          used.add(id);
          show(win, id);
        } else {
          unassigned.push(win);
        }
      }
      for (const win of unassigned) {
        let id = 1;
        while (used.has(id)) {
          id++;
        }
        used.add(id);
        SessionStore.setCustomWindowValue(win, KEY, String(id));
        show(win, id);
      }
    };

    const guarded = () => {
      try {
        assignAll();
      } catch (error) {
        report(error);
      }
    };

    // Assign only after startup restore so restored windows keep their
    // identity instead of racing a fresh one. Later windows and windows
    // reopened from history are handled as they appear.
    const startup = {
      observe() {
        Services.obs.removeObserver(startup, "sessionstore-windows-restored");
        ({ SessionStore } = ChromeUtils.importESModule(
          "moz-src:///browser/components/sessionstore/SessionStore.sys.mjs"
        ));
        guarded();
        Services.obs.addObserver(guarded, "browser-delayed-startup-finished");
        Services.obs.addObserver(guarded, "sessionstore-single-window-restored");
      },
    };
    Services.obs.addObserver(startup, "sessionstore-windows-restored");
  })();
} catch (error) {
  Components.utils.reportError?.(error);
}
