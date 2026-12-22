{ pkgs, ... }:

{
  # Personal font availability; individual applications choose their own fonts.
  # The locked package supplies Geist Sans and Mono, including weight/italic faces.
  fonts.packages = [ pkgs.geist-font ];
}
