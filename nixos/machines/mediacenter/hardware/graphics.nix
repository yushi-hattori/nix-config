# NVIDIA GTX 1080 Ti (Pascal / GP104) + VA-API decode + NVENC/NVDEC.
#
# Pascal is no longer supported by the newest proprietary driver branches, so
# explicitly use the legacy_580 branch (the last branch with Pascal support).
# The open kernel modules require Turing+; Pascal must use the proprietary
# modules (`hardware.nvidia.open = false`).
#
# Video acceleration:
#   - NVENC/NVDEC are available to VLC/MPV/OBS/Handbrake and (later) Jellyfin/
#     Plex via the driver (H.264 + HEVC; Pascal has no AV1 hardware codec).
#   - hardware.nvidia.videoAcceleration adds nvidia-vaapi-driver, which maps
#     VA-API onto NVDEC for Firefox/Zen and some VA-API consumers. Note:
#     Chromium/Electron do not support nvidia-vaapi-driver; Firefox needs its
#     VA-API prefs (and MOZ_DISABLE_RDD_SANDBOX=1 here for the sandbox).
{ config, pkgs, ... }:
{
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true; # Steam / 32-bit games
  };

  hardware.nvidia = {
    modesetting.enable = true;
    videoAcceleration = true; # adds nvidia-vaapi-driver
    open = false;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
  };

  # `hardware.nvidia` only adds these to boot.kernelModules when
  # services.xserver.enable is true. This host is Wayland-only (niri uses
  # xwayland-satellite, no Xorg), so load the proprietary modules explicitly;
  # otherwise there is no /dev/dri render node and niri fails with
  # Error::NoDevice(DrmNode).
  boot.kernelModules = [ "nvidia" "nvidia_modeset" "nvidia_drm" ];

  boot.kernelParams = [
    "nvidia-drm.modeset=1"
    "nvidia-drm.fbdev=1"
  ];

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "nvidia";
    NVD_BACKEND = "direct";
    MOZ_DISABLE_RDD_SANDBOX = "1";
  };

  programs.gamemode.enable = true;

  environment.systemPackages = with pkgs; [
    nvtop
    libva-utils
    vulkan-tools
    mesa-demos
    clinfo
    mangohud
    gamemode
  ];
}
