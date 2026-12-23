// Phoenix add-on integrity. See modules/apps/firefox/README.md#add-on-trust.
// Signature checks are off so own add-ons can load; the root-owned policy
// allowlist and this check replace them. Before the add-on manager starts,
// every allowlisted add-on in the profile must resolve to its Nix store file;
// anything else under that ID, and anything staged for install, moves to
// <profile>/phoenix-addon-quarantine. Unsigned add-ons load only after the
// check succeeds; on any error Firefox keeps requiring Mozilla signatures.
// Runs as privileged autoconfig.
let phoenixAddonsChecked = false;
// Profile (1) and read-only application (4) scopes only; ~/.mozilla/extensions
// and system scopes stay off.
lockPref("extensions.enabledScopes", 5);
// Nix pins add-on versions; an update would replace the store link.
lockPref("extensions.update.enabled", false);
lockPref("extensions.update.autoUpdateDefault", false);
// Remote debugging can install temporary add-ons into a running browser.
lockPref("devtools.debugger.remote-enabled", false);
// Automation mode would let user preferences replace the root-owned policy.
lockPref("security.turn_off_all_security_so_that_viruses_can_take_over_this_computer", false);
try {
  (() => {
    const EXPECTED = @expected@;
    const report = message => Services.console.logStringMessage(`Phoenix add-on integrity: ${message}`);
    const profile = Services.dirsvc.get("ProfD", Components.interfaces.nsIFile);
    const child = (parent, name) => {
      const file = parent.clone();
      file.append(name);
      return file;
    };
    const present = file => {
      try {
        return file.exists() || file.isSymlink();
      } catch {
        return false;
      }
    };
    const realPath = file => {
      const copy = file.clone();
      copy.normalize();
      return copy.path;
    };
    let quarantine = null;
    let moved = 0;
    const isolate = (file, why) => {
      if (!quarantine) {
        quarantine = child(profile, "phoenix-addon-quarantine");
        if (!quarantine.exists()) {
          quarantine.create(Components.interfaces.nsIFile.DIRECTORY_TYPE, 0o700);
        }
      }
      const leaf = file.leafName;
      const name = `${Date.now()}-${++moved}-${leaf}`;
      file.moveTo(quarantine, name);
      report(`quarantined ${leaf} (${why}) as ${name}`);
    };

    const extensions = child(profile, "extensions");
    if (extensions.exists()) {
      const staged = child(extensions, "staged");
      if (staged.exists()) {
        for (const entry of [...staged.directoryEntries]) {
          isolate(entry, "staged install");
        }
      }
      for (const [id, storePath] of Object.entries(EXPECTED)) {
        // An unpacked directory or proxy file named after the ID.
        const unpacked = child(extensions, id);
        if (present(unpacked)) {
          isolate(unpacked, "not the Nix package");
        }
        const xpi = child(extensions, `${id}.xpi`);
        if (!present(xpi)) {
          continue;
        }
        const expected = Components.classes["@mozilla.org/file/local;1"]
          .createInstance(Components.interfaces.nsIFile);
        expected.initWithPath(storePath);
        let ok = false;
        try {
          ok = realPath(xpi) === realPath(expected);
        } catch {}
        if (!ok) {
          isolate(xpi, "not the Nix package");
        }
      }
    }
    // The startup cache records add-on paths; drop it so Firefox rescans the
    // checked directory instead of trusting a user-writable path list.
    const startupCache = child(profile, "addonStartup.json.lz4");
    if (startupCache.exists()) {
      startupCache.remove(false);
    }
    // Every Nix store file has the same timestamp, so Firefox would keep running
    // an updated add-on with its old manifest. An outdated schema number makes it
    // read all manifests again; it then restores the number itself.
    Services.prefs.setIntPref("extensions.databaseSchema", 0);
    phoenixAddonsChecked = true;
  })();
} catch (error) {
  Services.console.logStringMessage(`Phoenix add-on integrity failed; signatures stay required: ${error}`);
}
lockPref("xpinstall.signatures.required", !phoenixAddonsChecked);
