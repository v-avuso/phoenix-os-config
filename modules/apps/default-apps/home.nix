{ config, ... }:

let
  browser = "${config.phoenix.firefox.appId}.desktop";
in
{
  xdg.configFile."mimeapps.list".force = true;

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = [ browser ];
      "text/xml" = [ browser ];
      "application/xhtml+xml" = [ browser ];

      "x-scheme-handler/http" = [ browser ];
      "x-scheme-handler/https" = [ browser ];
    };
  };
}
