# dconf — GNOME-style desktop settings.
#
# Declares dark mode and the :close button layout. Nautilus (Files) and GTK
# file-chooser settings are kept declarative too, but they are pulled from the
# live dconf database into ./nautilus.dconf and ./gtk*-file-chooser.dconf before
# every rebuild (`nautilus-pull`), then loaded back by the activation below from
# the freshly-pulled repo files (so changes made in Files itself survive the
# live->repo round-trip, like the JSON/TOML app configs). Nautilus window
# geometry is intentionally left live-only (not tracked).
{ constants, pkgs, lib, ... }:
let
  repoDir = "${constants.nixConfigDir}/users/${constants.user.name}/theme";
in
{
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      "color-scheme" = "prefer-dark";
      "cursor-theme" = "Yaru";
      "font-name" = "Roboto 11";
      "icon-theme" = "Tela-circle-dark";
    };

    "org/gnome/desktop/wm/preferences" = {
      "button-layout" = lib.mkForce ":close";
    };
  };

  home.activation = {
    nautilus-dconf = lib.hm.dag.entryAfter [ "writeBoundary" "dconfSettings" "settingsPull" ] ''
      if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
        $DRY_RUN_CMD ${pkgs.dconf}/bin/dconf load /org/gnome/nautilus/ < ${repoDir}/nautilus.dconf
      else
        $DRY_RUN_CMD ${pkgs.dbus}/bin/dbus-run-session -- ${pkgs.dconf}/bin/dconf load /org/gnome/nautilus/ < ${repoDir}/nautilus.dconf
      fi
    '';
    gtk3-file-chooser-dconf = lib.hm.dag.entryAfter [ "writeBoundary" "dconfSettings" "settingsPull" ] ''
      if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
        $DRY_RUN_CMD ${pkgs.dconf}/bin/dconf load /org/gtk/settings/file-chooser/ < ${repoDir}/gtk3-file-chooser.dconf
      else
        $DRY_RUN_CMD ${pkgs.dbus}/bin/dbus-run-session -- ${pkgs.dconf}/bin/dconf load /org/gtk/settings/file-chooser/ < ${repoDir}/gtk3-file-chooser.dconf
      fi
    '';
    gtk4-file-chooser-dconf = lib.hm.dag.entryAfter [ "writeBoundary" "dconfSettings" "settingsPull" ] ''
      if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
        $DRY_RUN_CMD ${pkgs.dconf}/bin/dconf load /org/gtk/gtk4/settings/file-chooser/ < ${repoDir}/gtk4-file-chooser.dconf
      else
        $DRY_RUN_CMD ${pkgs.dbus}/bin/dbus-run-session -- ${pkgs.dconf}/bin/dconf load /org/gtk/gtk4/settings/file-chooser/ < ${repoDir}/gtk4-file-chooser.dconf
      fi
    '';
  };
}
