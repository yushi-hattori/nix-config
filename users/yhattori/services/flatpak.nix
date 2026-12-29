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

  # Flathub's OrcaSlicer desktop entry uses `@@u %U @@`, which passes a
  # `file:///run/user/1000/doc/...` URI that Orca treats as a relative path and
  # fails to load ("does not contain any geometry data"). Use `%f` so portal
  # and file-manager opens hand it a plain path instead.
  home.file.".local/share/applications/com.orcaslicer.OrcaSlicer.desktop".text = ''
    [Desktop Entry]
    Name=OrcaSlicer
    GenericName=3D Printing Software
    Icon=com.orcaslicer.OrcaSlicer
    Exec=flatpak run --branch=stable --arch=x86_64 --command=entrypoint --file-forwarding com.orcaslicer.OrcaSlicer @@ %f @@
    Terminal=false
    Type=Application
    MimeType=model/stl;model/3mf;application/vnd.ms-3mfdocument;application/prs.wavefront-obj;application/x-amf;x-scheme-handler/orcaslicer;model/step;
    Categories=Graphics;3DGraphics;Engineering;
    Keywords=3D;Printing;Slicer;slice;3D;printer;convert;gcode;stl;obj;amf;SLA
    StartupNotify=false
    StartupWMClass=orca-slicer
    X-Flatpak=com.orcaslicer.OrcaSlicer
  '';

  xdg.systemDirs.data = [
    "/var/lib/flatpak/exports/share"
    "${config.home.homeDirectory}/.local/share/flatpak/exports/share"
  ];
}
