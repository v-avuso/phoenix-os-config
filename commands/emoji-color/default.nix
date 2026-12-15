{ pkgs }:

let
  python = pkgs.python3.withPackages (ps: [ ps.pillow ]);
  font = "${pkgs.noto-fonts-color-emoji}/share/fonts/noto/NotoColorEmoji.ttf";
in
pkgs.runCommand "emoji-color" { meta.mainProgram = "emoji-color"; } ''
  install -Dm755 ${./emoji-color} $out/bin/emoji-color
  substituteInPlace $out/bin/emoji-color \
    --replace-fail '#!/usr/bin/env python3' '#!${python}/bin/python3' \
    --replace-fail '@emojiFont@' '${font}'
  ln -s emoji-color $out/bin/emoji-hue
  ln -s emoji-color $out/bin/theme-color
  ${python}/bin/python3 ${./test.py} $out/bin/emoji-color ${font}
''
