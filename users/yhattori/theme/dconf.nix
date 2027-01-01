# dconf — GNOME-style desktop settings.
#
# Declares dark mode and the :close button layout. Nautilus (Files) and GTK
# file-chooser settings are kept declarative too, but they are pulled from the
# live dconf database into ./nautilus.dconf and ./gtk*-file-chooser.dconf before
# every rebuild (`nautilus-pull`), then loaded back by the activation below from
# the freshly-pulled repo files (so changes made in Files itself survive the
# live->repo round-trip, like the JSON/TOML app configs). Nautilus window
# geometry is intentionally left live-only (not tracked).
{
  constants,
  pkgs,
  lib,
  ...
}:
let
  settings = import ../lib/settings.nix { inherit constants lib; };
  nautilusDconf = settings.path "nautilus" "theme/nautilus.dconf";
  gtk3FileChooserDconf = settings.path "nautilus" "theme/gtk3-file-chooser.dconf";
  gtk4FileChooserDconf = settings.path "nautilus" "theme/gtk4-file-chooser.dconf";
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
        $DRY_RUN_CMD ${pkgs.dconf}/bin/dconf load /org/gnome/nautilus/ < ${nautilusDconf}
      else
        $DRY_RUN_CMD ${pkgs.dbus}/bin/dbus-run-session -- ${pkgs.dconf}/bin/dconf load /org/gnome/nautilus/ < ${nautilusDconf}
      fi
    '';
    gtk3-file-chooser-dconf =
      lib.hm.dag.entryAfter [ "writeBoundary" "dconfSettings" "settingsPull" ]
        ''
          if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
            $DRY_RUN_CMD ${pkgs.dconf}/bin/dconf load /org/gtk/settings/file-chooser/ < ${gtk3FileChooserDconf}
          else
            $DRY_RUN_CMD ${pkgs.dbus}/bin/dbus-run-session -- ${pkgs.dconf}/bin/dconf load /org/gtk/settings/file-chooser/ < ${gtk3FileChooserDconf}
          fi
        '';
    gtk4-file-chooser-dconf =
      lib.hm.dag.entryAfter [ "writeBoundary" "dconfSettings" "settingsPull" ]
        ''
          if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
            $DRY_RUN_CMD ${pkgs.dconf}/bin/dconf load /org/gtk/gtk4/settings/file-chooser/ < ${gtk4FileChooserDconf}
          else
            $DRY_RUN_CMD ${pkgs.dbus}/bin/dbus-run-session -- ${pkgs.dconf}/bin/dconf load /org/gtk/gtk4/settings/file-chooser/ < ${gtk4FileChooserDconf}
          fi
        '';
  };
}
