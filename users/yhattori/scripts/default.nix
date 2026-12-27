# scripts — custom bin scripts.
#
# Sources ./bin into ~/.local/bin (on PATH). Individual scripts:
#   fif, fkill, git-reset, ocr, cd-to-project, pull-all, screen-recorder,
#   update-t3code-nightly, settings-pull, home-manager, nixos-rebuild.
{ constants, lib, pkgs, ... }:
{
  home.file = {
    ".local/bin" = {
      recursive = true;
      source = ./bin;
    };
  };

  # Re-pull live app settings at activation time too (the home-manager /
  # nixos-rebuild wrappers pull before starting the build, but a build takes a
  # few seconds; pulling again here keeps UI changes made during the build
  # from being clobbered by the activation steps that follow).
  home.activation.settingsPull = lib.hm.dag.entryAfter [ "writeBoundary" "installPackages" ] ''
    $DRY_RUN_CMD "${constants.nixConfigDir}/users/${constants.user.name}/scripts/bin/settings-pull"
  '';

  # screen-recorder needs wf-recorder (+ slurp, installed system-wide).
  home.packages = [ pkgs.wf-recorder ];
}
