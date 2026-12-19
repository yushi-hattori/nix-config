# flatpak — declarative flatpaks.
#
# Manages Flatpak apps via nix-flatpak. Currently: Zoom and Bambu Studio
# (both only ship as flatpak) plus SolidCraft, which upstream ships as a
# flatpak from its own repo (not Flathub). `uninstallUnmanaged` removes any
# flatpak not declared here, keeping the list authoritative.
{ config, inputs, pkgs, ... }:
{
  imports = [ inputs.nix-flatpak.homeManagerModules.nix-flatpak ];

  services.flatpak = {
    enable = true;
    remotes = [
      { name = "flathub"; location = "https://dl.flathub.org/repo/flathub.flatpakrepo"; }
      { name = "solidcraft"; location = "https://docs.solidcraft.io/flatpak/solidcraft.flatpakrepo"; }
    ];
    packages = [
      "us.zoom.Zoom"
      "com.bambulab.BambuStudio"
      "com.orcaslicer.OrcaSlicer"
      { appId = "io.tangencylabs.solidcraft"; origin = "solidcraft"; }
    ];
    uninstallUnmanaged = true;
    # Keep flatpaks current. A stale Bambu Studio (pinned at 2.5.0.66) was the
    # cause of the UI lag — 2.4/2.5 have a known lag regression fixed in later
    # releases. Auto-update (weekly systemd timer) keeps them from going stale.
    update.auto.enable = true;
  };

  home.packages = [ pkgs.flatpak ];

  xdg.systemDirs.data = [
    "/var/lib/flatpak/exports/share"
    "${config.home.homeDirectory}/.local/share/flatpak/exports/share"
  ];
}
