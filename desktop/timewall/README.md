# Timewall

A wallpaper that follows the time of day, from one HEIC file.

- **Your image stays yours:** the HEIC is read while running and never enters Git or
  the Nix store. If it is missing or broken, the wallpaper is black; put it back and
  restart the service.
- **Theme:** the session starts in dark mode, whatever the picture's colors are.
  Change it in Caelestia at any time; the choice lasts until the next login.

`phoenix.timewall.caelestia` is the command that sets wallpaper and theme.
