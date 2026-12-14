# Firefox windows carry a persistent invisible identity in their titles, and
# hypr-persist saves it so restore returns each window to its own workspace.
# This module owns the coupling; Firefox and hypr-persist expose plain options.
{
  phoenix.firefox.autoConfigFiles = [ ./window-identity.js ];

  # Matches the title preface written by window-identity.js: U+2063, a binary
  # number in U+200B/U+200C, U+2063.
  phoenix.hyprPersist.identity.firefox = "^\\x{2063}[\\x{200b}\\x{200c}]+\\x{2063}";
}
