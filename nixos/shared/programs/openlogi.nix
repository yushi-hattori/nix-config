# openlogi — local-first Logitech device manager (Options+ alternative).
#
# nixpkgs ships both the `openlogi` package and a `programs.openlogi` module.
# The module installs OpenLogi and its udev rules (write access to /dev/uinput,
# /dev/hidraw*, and the Logitech /dev/input/event* node). The background agent
# (openlogi-agent.service) is started per-user from home-manager — see
# users/yhattori/services/openlogi.nix. OpenLogi handles all device controls;
# JuhRadial MX only hosts the radial menu on the Haptic Sense Panel.
{ ... }:
{
  programs.openlogi.enable = true;
}
