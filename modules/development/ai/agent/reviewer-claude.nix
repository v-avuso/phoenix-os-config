{ stdenvNoCC, fetchurl, zstd, autoPatchelfHook, makeShellWrapper }:

# Deliberate control-plane pin: the reviewer receives protected OAuth
# credentials and deployment diffs, so routine Nixpkgs updates must not
# replace it. Update version and hash only in a reviewed change (a new
# security-policy handover), never through routine updates. The everyday
# Claude Code CLI is independent of this pin.
stdenvNoCC.mkDerivation rec {
  pname = "claude-code-reviewer";
  version = "2.1.331";
  src = fetchurl {
    # Official release binary; hash from the publisher manifest (linux-x64).
    url = "https://downloads.claude.ai/claude-code-releases/${version}/linux-x64/claude.zst";
    sha256 = "1466fdce6621ff0b69ae75faf43a35c9d2ff6a19523c42aa66a6858f566fcf62";
  };
  dontUnpack = true;
  dontBuild = true;
  dontStrip = true; # otherwise the embedded runtime runs instead of the CLI
  nativeBuildInputs = [ zstd autoPatchelfHook makeShellWrapper ];
  installPhase = ''
    mkdir -p "$out/bin"
    unzstd -q "$src" -o "$out/bin/claude"
    chmod 755 "$out/bin/claude"
    wrapProgram "$out/bin/claude" \
      --set DISABLE_AUTOUPDATER 1 \
      --set DISABLE_INSTALLATION_CHECKS 1 \
      --set CLAUDE_CODE_CERT_STORE system
  '';
  meta = {
    description = "Pinned Claude Code CLI for protected deployment review";
    homepage = "https://github.com/anthropics/claude-code";
    mainProgram = "claude";
    platforms = [ "x86_64-linux" ];
  };
}
