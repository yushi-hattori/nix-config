# qt — Qt app theming.
#
# Point Qt apps at qtengine (overlays/qtengine.nix) so they follow DMS's
# *dynamic* Material 3 palette — teal accent, surface tones, etc. — instead of
# the static GTK theme. qtengine reads ~/.config/qtengine/config.json, pointing
# it at DMS's matugen-generated KColorScheme (DankMatugen.colors), so Qt apps
# re-theme live with wallpaper/theme changes. Installed for both Qt6 (`out`)
# and Qt5 (`qt5`) so older apps like VLC are covered too.
#
# config.json is written as a real (writable) file via home.activation — not a
# home-manager symlink — because qtengine rewrites it at runtime (pretty-printed
# JSON). A symlink would get replaced by that write and trip home-manager's
# backup/collision check on the next rebuild. Same pattern as DMS's settings.json
# (desktop/dms.nix). DMS's matugen skips the qtengine sync on the stock/custom
# theme path; the colorScheme path never changes — DMS regenerates the .colors
# file in place — so a fixed path always tracks the live theme.
#
# Note: this themes the palette/fonts/icons/dialogs. Apps that set their own
# palette (VLC with `qt-dark-palette=1`) keep their own colours; it mainly
# helps other Qt apps (OBS, etc.) match DMS. It does NOT affect window title
# bars — those are Qt's hardcoded-light CSD or, for X11 apps, xwayland-satellite
# (see overlays/xwayland-satellite-dark.nix).
{ pkgs, config, lib, ... }:
let
  colorScheme = "${config.home.homeDirectory}/.local/share/color-schemes/DankMatugen.colors";
  qtengineConfig = builtins.toJSON {
    theme = {
      inherit colorScheme;
      iconTheme = "Tela-circle-dark";
    };
  };
in
{
  qt = {
    enable = true;
    platformTheme = {
      name = "qtengine";
      package = [ pkgs.qtengine pkgs.qtengine.qt5 ];
    };
  };

  home.activation.qtengine-config = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      ${pkgs.writeText "qtengine-config.json" qtengineConfig} \
      "$HOME/.config/qtengine/config.json"
  '';
}
