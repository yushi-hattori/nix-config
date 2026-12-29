# apps-folder — ~/apps with one launchable link per installed GUI app.
#
# Rebuilt on every home-manager activation by scanning the live XDG
# application dirs (user overrides, Nix profile, system, Flatpak exports),
# so it tracks all installed desktop entries without duplicating the package
# list here. User-level desktop entries shadow lower-priority ones by desktop
# ID; NoDisplay/Hidden entries are skipped. Simple apps become symlinks to
# their executable; entries needing args/Flatpak/terminal get a generated
# wrapper under ~/.local/share/apps-folder. See ./apps-folder.py.
{ pkgs, lib, ... }:
{
  home.activation.appsFolder = lib.hm.dag.entryAfter [ "writeBoundary" "installPackages" "linkGeneration" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/env GIO=${pkgs.glib}/bin/gio ${pkgs.python3}/bin/python3 ${./apps-folder.py}
  '';
}
