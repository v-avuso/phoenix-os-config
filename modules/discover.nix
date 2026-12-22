# A folder is a module: default.nix is its system half, home.nix its user half.
# Lists every folder in `directory` that has the given half, in name order.
half: directory:
builtins.filter builtins.pathExists (
  map (name: directory + "/${name}/${half}") (builtins.attrNames (builtins.readDir directory))
)
