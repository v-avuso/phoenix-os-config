{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  addons = inputs.firefox-addons.packages.${pkgs.stdenv.hostPlatform.system};
  edition = config.phoenix.firefox.edition;

  # Own add-ons: unsigned WebExtensions from this repository. They load only on
  # an edition that honors xpinstall.signatures.required (not release).
  buildOwnAddon = pkgs.callPackage ./own-addons/build.nix { };
  ownAddons = map buildOwnAddon config.phoenix.firefox.ownAddons;

  # Aloud is absent from the locked Firefox add-on set.
  aloud = inputs.firefox-addons.lib.${pkgs.stdenv.hostPlatform.system}.buildFirefoxXpiAddon {
    pname = "aloud";
    version = "1.0.4";
    addonId = "aloud@souj.dev";
    url = "https://addons.mozilla.org/firefox/downloads/file/5243082/aloud_natural_text_to_speech-1.0.4.xpi";
    sha256 = "e75672a2f1b1a7729af801ac2723b2f743fcf97a85248d16def9e4dd2dc9b0da";
    meta = {
      description = "Local neural text-to-speech for Firefox";
      homepage = "https://github.com/smailoujaoura/aloud";
      license = lib.licenses.gpl3Plus;
    };
  };

  alUrlShortener = "https://raw.githubusercontent.com/DandelionSprout/adfilt/master/LegitimateURLShortener.txt";

  trustedOrigins = [
    "https://chatgpt.com"
    "https://web.whatsapp.com"
  ];

  uboUserFilters = builtins.readFile ./ublock-filters.txt;

  uboSettings = {
    selectedFilterLists = [
      "user-filters"

      # uBO defaults / core lists
      "ublock-filters"
      "ublock-badware"
      "ublock-privacy"
      "ublock-unbreak"
      "ublock-quick-fixes"
      "easylist"
      "easyprivacy"
      "urlhaus-1"
      "plowe-0"

      # URL tracking cleanup without ClearURLs extension
      "adguard-spyware-url"
      alUrlShortener
    ];

    userFilters = uboUserFilters;
    externalLists = alUrlShortener;
  };

  searchDefaults = {
    force = true;
    default = "ddg";
    privateDefault = "ddg";
  };

  # Home Manager writes extension settings to local storage; keep Dark Reader
  # off its separate sync settings store so these declarations take effect.
  darkReaderSettings = {
    enabled = true;
    enabledByDefault = false;
    enabledFor = [ ];
    disabledFor = [ ];
    syncSettings = false;
  };

  # Keep this small. Every extension adds privileged code + fingerprint surface.
  hardenedExtensions = with addons; [
    aloud
    ublock-origin
    keepassxc-browser
    leechblock-ng
    darkreader
    sponsorblock
    remove-youtube-s-suggestions
    unpaywall
    consent-o-matic
  ]
  ++ ownAddons;

  compatExtensions = hardenedExtensions;

  aloudWebGpuSettings = {
    "dom.webgpu.enabled" = lib.mkForce true;
    "dom.webgpu.workers.enabled" = lib.mkForce true;
  };

  # Every profile extension, as add-on ID -> its Nix store XPI. The policy below
  # blocks all other IDs and addon-integrity.js rejects other files under these
  # IDs. See README.md#add-on-trust.
  allowedAddons = lib.listToAttrs (
    map (package: lib.nameValuePair package.addonId
      "${package}/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}/${package.addonId}.xpi")
      (lib.unique (hardenedExtensions ++ compatExtensions))
  );

  addonIntegrity = pkgs.replaceVars ./addon-integrity.js {
    expected = builtins.toJSON allowedAddons;
  };

  # Keep site-specific styles in separate files, then combine them for Firefox.
  userContentCss = builtins.concatStringsSep "\n" (
    map builtins.readFile [
      ./the-decoder.css
      ./chatgpt.css
    ]
  );

  safeBrowsingSettings = {
    "browser.safebrowsing.malware.enabled" = lib.mkForce true;
    "browser.safebrowsing.phishing.enabled" = lib.mkForce true;
    "browser.safebrowsing.blockedURIs.enabled" = lib.mkForce true;
    "browser.safebrowsing.downloads.enabled" = lib.mkForce true;
    "browser.safebrowsing.downloads.remote.enabled" = lib.mkForce true;
  };

  noSaveSettings = {
    "signon.rememberSignons" = false;
    "signon.autofillForms" = false;
    "browser.formfill.enable" = false;
    "extensions.formautofill.addresses.enabled" = false;
    "extensions.formautofill.creditCards.enabled" = false;
  };

  noOnboardingSettings = {
    "browser.aboutwelcome.enabled" = false;
    "browser.startup.homepage_override.mstone" = "ignore";
    "browser.startup.homepage_override_url" = "";
    "startup.homepage_welcome_url" = "";
    "startup.homepage_welcome_url.additional" = "";
    "trailhead.firstrun.didSeeAboutWelcome" = true;

    "browser.newtabpage.activity-stream.asrouter.userprefs.cfr.addons" = false;
    "browser.newtabpage.activity-stream.asrouter.userprefs.cfr.features" = false;
    "browser.messaging-system.whatsNewPanel.enabled" = false;
  };

  sessionRestoreSettings = {
    "browser.startup.page" = lib.mkForce 3;
    "privacy.clearOnShutdown_v2.browsingHistoryAndDownloads" = lib.mkForce false;
  };

  autoEnableExtensionSettings = {
    # Avoid HM-installed extensions starting disabled in fresh profiles.
    "extensions.autoDisableScopes" = 0;
  };

  appearanceSettings = {
    # Use Firefox's built-in dark theme for the browser UI.
    "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
  };

  # Own black theme (own-addons/phoenix-black). A colored theme also turns off
  # Developer Edition's Nova toolbar gradient. The extension-free clean
  # profile keeps the built-in dark theme.
  ownThemeSettings = {
    "extensions.activeThemeID" = "phoenix-black@phoenix.local";
  };

  userContentSettings = {
    # Required for userContent.css / userChrome.css customizations.
    "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
  };

  ephemeralSettings = {
    # Clear local browsing state on shutdown.
    "privacy.sanitize.sanitizeOnShutdown" = true;
    "privacy.clearOnShutdown.cache" = true;
    "privacy.clearOnShutdown.cookies" = true;
    "privacy.clearOnShutdown.history" = true;
    "privacy.clearOnShutdown.sessions" = true;

    # Keep site permission exceptions; change to true if you want brutal reset.
    "privacy.clearOnShutdown.siteSettings" = false;
  };

  compatRelaxations = {
    # Main breakage reducers.
    "privacy.resistFingerprinting" = lib.mkForce false;
    "privacy.resistFingerprinting.letterboxing" = lib.mkForce false;
    "webgl.disabled" = lib.mkForce false;

    # DRM / Widevine.
    "media.eme.enabled" = lib.mkForce true;
    "media.gmp-widevinecdm.enabled" = lib.mkForce true;
  };

  commonSettings = {
    # Save downloads to the system Downloads directory without a location prompt.
    "browser.download.folderList" = lib.mkForce 1;
    "browser.download.useDownloadDir" = lib.mkForce true;
    "browser.download.always_ask_before_handling_new_types" = lib.mkForce false;
    "middlemouse.paste" = false;
    "browser.tabs.opentabfor.middleclick" = true;
    "sidebar.revamp" = true;
    "sidebar.verticalTabs" = true;
  }
  // autoEnableExtensionSettings
  // appearanceSettings
  // safeBrowsingSettings
  // noSaveSettings
  // noOnboardingSettings;

  mkArkenfoxProfile =
    {
      id,
      name,
      path ? name,
      isDefault ? false,
      extensions ? hardenedExtensions,
      settings ? { },
    }:
    {
      inherit id isDefault name path;
      search = searchDefaults;

      arkenfox = {
        enable = true;
        enableAllSections = true;
      };

      settings = commonSettings // userContentSettings // ownThemeSettings // settings;

      userContent = userContentCss;

      extensions = {
        force = true;
        packages = extensions;

        settings = {
          "addon@darkreader.org".settings = darkReaderSettings;
          # LeechBlock's time ranges are blocking windows; keep 18:00–19:00 open.
          "leechblockng@proginosko.com".settings = {
            numSets = "1";
            clockTimeFormat = "2";
            matchSubdomains = true;
            sites1 = "instagram.com x.com tagesschau.de";
            blockRE1 = "^(https?|file):\\/+([\\w:]+@)?(([^/]*\\.)?instagram\\.com|([^/]*\\.)?x\\.com|([^/]*\\.)?tagesschau\\.de)";
            times1 = "0000-1800,1900-2400";
            days1 = [
              true
              true
              true
              true
              true
              true
              true
            ];
          };
        };
      };
    };

  mkCleanEphemeralProfile =
    {
      id,
      name,
      settings ? { },
    }:
    {
      inherit id name;
      path = name;
      search = searchDefaults;

      # No Arkenfox, no extensions: near-stock Firefox fallback.
      settings = commonSettings // ephemeralSettings // settings;
    };

in
{
  options.phoenix.firefox.edition = lib.mkOption {
    type = lib.types.enum [ "release" "devedition" ];
    default = "devedition";
    description = ''
      Firefox build. Developer Edition honors the locked unsigned-add-on
      setting, so own add-ons load; release Firefox requires Mozilla signatures
      and skips them. Both are prebuilt in nixpkgs and use the same profiles.
    '';
  };

  options.phoenix.firefox.appId = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default = if edition == "devedition" then "firefox-devedition" else "firefox";
    description = "Desktop file name and Wayland app ID of the selected edition.";
  };

  options.phoenix.firefox.ownAddons = lib.mkOption {
    type = lib.types.listOf lib.types.path;
    default = [ ];
    description = ''
      WebExtension source directories (each with manifest.json and a
      browser_specific_settings.gecko.id) installed in the hardened and compat
      profiles. See own-addons/README.md.
    '';
  };

  options.phoenix.firefox.autoConfigFiles = lib.mkOption {
    type = lib.types.listOf lib.types.path;
    default = [ ];
    description = ''
      Privileged autoconfig fragments appended to mozilla.cfg. They run for
      every profile, so keep them small and reviewed. The NixOS package
      selection in modules/services/updates applies them to the wrapper.
    '';
  };

  config.phoenix.firefox.autoConfigFiles = [ addonIntegrity ./active-theme.js ];
  config.phoenix.firefox.ownAddons = [
    ./own-addons/phoenix-black
    ./own-addons/phoenix-toolkit
  ];

  # Keep `firefox` working for scripts and saved sessions on Developer Edition.
  config.home.packages = lib.optional (edition == "devedition") (
    pkgs.writeShellScriptBin "firefox" ''
      exec ${lib.getExe config.programs.firefox.finalPackage} "$@"
    ''
  );

  config.programs.firefox = {
    enable = true;
    configPath = ".mozilla/firefox";

    policies = {
      Handlers.mimeTypes."application/rss+xml" = {
        action = "saveToDisk";
        ask = false;
      };
      OfferToSaveLogins = false;
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
      OverrideFirstRunPage = "";
      OverridePostUpdatePage = "";

      # TODO: migrate to ClearOnShutdown.Exceptions when targeting Firefox 158 or newer.
      SanitizeOnShutdown = {
        Cache = true;
        Cookies = true;
        Downloads = false;
        FormData = true;
        History = false;
        Sessions = false;
        SiteSettings = false;
        OfflineApps = false;
        Locked = false;
        Exceptions = [
          # AI / productivity
          "https://chatgpt.com"
          "https://todoist.com"

          # Google / video
          "https://google.com"
          "https://youtube.com"

          # Social media
          "https://instagram.com"
          "https://x.com"

          # Messaging
          "https://web.whatsapp.com"
          "https://discord.com"

          # Email
          "https://proton.me"
        ];
      };

      Permissions.Microphone.Allow = trustedOrigins;

      # Retain the existing cookie permission allowlist independently of shutdown clearing.
      Cookies.Allow = trustedOrigins;

      # Root-owned allowlist: every add-on not declared here is blocked and
      # removed, whatever its signature.
      ExtensionSettings = lib.mapAttrs (_: _: { installation_mode = "allowed"; }) allowedAddons // {
        "*" = {
          installation_mode = "blocked";
          blocked_install_message = "Phoenix installs add-ons declaratively.";
        };
      } // lib.mapAttrs (_: area: { installation_mode = "allowed"; default_area = area; }) {
        "aloud@souj.dev" = "menupanel";
        "keepassxc-browser@keepassxc.org" = "navbar";
        "uBlock0@raymondhill.net" = "navbar";
        "addon@darkreader.org" = "menupanel";
        "sponsorBlocker@ajay.app" = "menupanel";
        "{21f1ba12-47e1-4a9b-ad4e-3a0260bbeb26}" = "menupanel";
        "{f209234a-76f0-4735-9920-eb62507a54cd}" = "menupanel";
        "gdpr@cavi.au.dk" = "menupanel";
        "phoenix-toolkit@phoenix.local" = "menupanel";
      };

      # uBO reads this managed setting on startup and imports it as a backup-shaped config.
      # More reliable for declarative My filters than profile extension local storage.
      "3rdparty".Extensions."uBlock0@raymondhill.net" = {
        adminSettings = builtins.toJSON uboSettings;
      };
    };

    arkenfox = {
      enable = true;
      version = "master";
    };

    profiles = {
      hardened = mkArkenfoxProfile {
        id = 0;
        # Developer Edition opens the profile with this name, or creates one.
        name = if edition == "devedition" then "dev-edition-default" else "hardened";
        path = "hardened";
        isDefault = true;
        settings =
          sessionRestoreSettings
          // aloudWebGpuSettings
          // {
            "browser.sessionstore.max_windows_undo" = 10;
          };
      };

      compat = mkArkenfoxProfile {
        id = 1;
        name = "compat";
        extensions = compatExtensions;
        settings = compatRelaxations // ephemeralSettings // sessionRestoreSettings // aloudWebGpuSettings;
      };

      clean = mkCleanEphemeralProfile {
        id = 2;
        name = "clean";
      };
    };
  };
}
