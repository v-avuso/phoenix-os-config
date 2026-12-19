{
  lib,
  appimageTools,
  fetchurl,
}:
let
  pname = "epic-games-launcher";
  version = "0.139.0";
  # The unversioned installer link on launcher.epicgames.com redirects here.
  src = fetchurl {
    url = "https://content-download-egs.distro.on.epicgames.com/Builds/EGLv2/${version}%2Bg4a988bb/Linux/EpicGamesLauncher-x86_64.AppImage";
    hash = "sha256-eHcryG8aTHtQbHEnKHfMn03povXDGllctU33U+fRe1M=";
  };
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  # The launcher downloads GE-Proton itself (SHA-512 checked) and runs Windows
  # games with it directly, without Steam's runtime. Provide Proton's script
  # interpreter and the 32-bit libraries Wine expects inside the FHS env.
  multiArch = true;
  extraPkgs = pkgs: [ pkgs.python3 ];

  extraInstallCommands = ''
    install -Dm444 ${contents}/usr/share/applications/epic-games-launcher.desktop \
      $out/share/applications/epic-games-launcher.desktop
    substituteInPlace $out/share/applications/epic-games-launcher.desktop \
      --replace-fail 'Exec=EpicGamesLauncher' 'Exec=${pname}'
    cp -r ${contents}/usr/share/icons $out/share/icons
  '';

  meta = {
    description = "Epic Games Launcher (official Linux preview)";
    homepage = "https://launcher.epicgames.com/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
