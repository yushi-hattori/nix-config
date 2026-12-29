# Beeper Desktop — universal chat client (Google Messages/RCS via the
# open-source mautrix/gmessages bridge). App is unfree; allowed via flake.
#
# Vendored from nixpkgs master's beeper package (4.3.462) instead of the
# pinned nixpkgs (4.3.352), because 4.3.352 predates the new Google Messages
# BotGuard login step and cannot complete Google sign-in.
{ pkgs, ... }:
{
  home.packages = [
    (pkgs.callPackage ./beeper/package.nix { })
  ];
}
