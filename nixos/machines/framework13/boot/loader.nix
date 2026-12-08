# Boot loader — systemd-boot on the EFI system partition (/boot).
#
# NOTE: with Secure Boot enabled (see secureboot.nix) Lanzaboote replaces the
# systemd-boot module — `boot.loader.systemd-boot.enable` is force-disabled there.
# This file still supplies the shared settings Lanzaboote inherits (timeout,
# configurationLimit).
{ ... }:
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Short countdown before continuing into the default (latest NixOS) entry.
  # Press any key during the countdown to stop the menu and pick another entry
  # (e.g. Windows). Bump back up if 3s feels too quick to catch.
  boot.loader.timeout = 3;
  # Keep the boot menu short. Without this every rebuild adds a systemd-boot
  # entry and the auto-detected "Windows Boot Manager" entry gets buried
  # hundreds of rows down. Older generations are pruned automatically.
  boot.loader.systemd-boot.configurationLimit = 5;
}
