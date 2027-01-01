# Boot loader — plain systemd-boot on the EFI system partition (/boot).
#
# No Lanzaboote / Secure Boot on the media PC: the flake only imports the
# Lanzaboote NixOS module for hosts with `lanzaboote = true;` in constants.nix.
# Boot with the standard nixpkgs kernel (no Framework patches/workarounds).
{ ... }:
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 3;
  boot.loader.systemd-boot.configurationLimit = 5;
}
