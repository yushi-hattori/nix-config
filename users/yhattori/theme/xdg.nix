# xdg — XDG user directories + default app associations.
#
# Creates/uses the standard ~/Documents, ~/Downloads, ~/Pictures, ~/Videos etc.
# and exports them to the session, plus pins default apps for links (zen),
# images (loupe), PDFs (zathura) and video (vlc).
#
# Default apps live in ./mimeapps.list: `mimeapps-pull` copies the live
# ~/.config/mimeapps.list into the repo before every rebuild, and the
# activation below installs it as a real writable file from the freshly-pulled
# repo copy (with the deprecated ~/.local/share/applications/mimeapps.list
# symlinked to it). We deliberately don't use xdg.mimeApps here because it
# generates a read-only store symlink, which would make changing default apps
# in Files / "Open With" fail or get lost.
{
  constants,
  pkgs,
  lib,
  ...
}:
let
  settings = import ../lib/settings.nix { inherit constants lib; };
  mimeappsList = settings.path "mimeapps" "theme/mimeapps.list";
in
{
  xdg = {
    enable = true;
    userDirs = {
      enable = true;
      createDirectories = true;
      setSessionVariables = true;
    };
  };

  home.activation.mimeapps-list = lib.hm.dag.entryAfter [ "writeBoundary" "settingsPull" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      "${mimeappsList}" \
      "$HOME/.config/mimeapps.list"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -d "$HOME/.local/share/applications"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/ln -sfn "$HOME/.config/mimeapps.list" "$HOME/.local/share/applications/mimeapps.list"
  '';
}
