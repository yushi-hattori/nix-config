# juhradial-mx — radial menu + Logitech MX device manager for Linux.
#
# The upstream NixOS module installs the package, its udev rules, the
# juhradialmx-daemon user service (HID++/evdev/D-Bus) and ensures the `input`
# group exists. The radial-menu overlay is launched per-user from home-manager
# (users/yhattori/services/juhradial-mx.nix); on niri it renders through
# gtk4-layer-shell, so it gets proper layer-shell placement.
#
# Use our patched package (overlays/juhradial-mx.nix): the daemon only owns the
# Haptic Sense Panel for the radial menu and leaves the gesture button and
# thumbwheel reporting to OpenLogi.
{ inputs, pkgs, ... }:
{
  imports = [ inputs.juhradial-mx.nixosModules.default ];

  services.juhradial-mx = {
    enable = true;
    package = pkgs.juhradial-mx-patched;
  };

  # JuhRadial otherwise grabs the mouse evdev node exclusively and forwards it
  # through a virtual mouse, which blocks OpenLogi's OS input hook (it needs
  # /dev/input/event* exclusively). Our radial menu arrives over HID++ from the
  # Haptic Sense Panel, so the evdev grab is not needed.
  systemd.user.services.juhradialmx-daemon.serviceConfig.Environment = [
    "JUHRADIAL_NO_GRAB=1"
  ];
}
