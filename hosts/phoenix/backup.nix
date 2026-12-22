{ config, user, ... }:

let
  home = user.homeDirectory;
  shared = config.services.phoenixBackup.defaults.excludes;
in
{
  services.phoenixBackup = {
    enable = true;
    phone.enable = true;
    groups = {
      personal = {
        sources = map (path: "${home}/${path}") [
          "Documents"
          "sync/knowledge"
          "sync/scans"
          "sync/personal"
        ];
        optionalSources = [ "${home}/backups/old-personal-backups" ];
        verificationDirectory = "${home}/Documents";
        overrides.excludes = shared ++ [
          "${home}/sync/personal/_temp"
          "${home}/sync/personal/_backups"
          "**/.obsidian/cache"
        ];
      };
      code = {
        sources = [ "${home}/repos/code" ];
        optionalSources = [
          "${home}/.codex/worktrees/agent-baseline-release/phoenix-os-config"
          "/tmp/phoenix-kando-26.11"
        ];
        verificationDirectory = "${home}/repos/code/phoenix-os-config/config";
        overrides.gitIgnore = true;
        overrides.inclusionRules = [
          "!.codex/"
          "!.codex/**"
          "!lorecanopy/.local/"
          "lorecanopy/.local/*"
          "!lorecanopy/.local/threadwaymark.git/"
          "!lorecanopy/.local/threadwaymark.git/**"
          "!.obsidian/"
          "!.obsidian/**"
          "!.vscode/"
          "!.vscode/**"
          "!tests/"
          "!tests/**"
          "!data/"
          "!data/**"
          "!backups/"
          "!backups/**"
          "!reference.xlsx"
        ];
        overrides.excludes = shared ++ [
          "node_modules"
          "__pycache__"
          ".astro"
          ".lighthouseci"
          ".pnpm-store"
          ".uv-cache"
          "playwright-report"
          "test-results"
          "${home}/repos/code/freelance-website/dist"
          "${home}/repos/code/planning-nutrition/dist"
          "${home}/repos/code/planning-nutrition/dist-server"
          "**/phoenix-os-config/result-migration"
        ];
      };
      firefox-session = {
        sources = [ "${home}/.mozilla/firefox/hardened/sessionstore-backups" ];
        optionalSources = [ "${home}/.mozilla/firefox/hardened/sessionstore.jsonlz4" ];
        verificationDirectory = "${home}/.mozilla/firefox/hardened/sessionstore-backups";
      };
    };
  };
}
