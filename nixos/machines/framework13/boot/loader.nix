# Boot loader — systemd-boot on the EFI system partition (/boot).
{ pkgs, ... }:
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Short countdown: with `default @saved` the menu normally just continues into
  # the last-used OS, so it doesn't need to sit for 10s. Press any key during
  # the countdown to stop it and pick the other OS. Bump back up if 3s feels
  # too quick to catch.
  boot.loader.timeout = 3;
  # Keep the boot menu short. Without this every rebuild adds a systemd-boot
  # entry and the auto-detected "Windows Boot Manager" entry gets buried
  # hundreds of rows down. Older generations are pruned automatically.
  boot.loader.systemd-boot.configurationLimit = 5;

  # Default to the last-booted entry (systemd-boot's "savedefault"): on each
  # boot the entry that actually boots is saved to an EFI variable, so a reboot
  # continues into whatever OS was used last (Windows or NixOS) when the menu
  # times out. The builder rewrites loader.conf with `default <generation>` on
  # every rebuild, so re-apply @saved after it runs.
  boot.loader.systemd-boot.extraInstallCommands = ''
    ${pkgs.gnused}/bin/sed -i 's/^default .*/default @saved/' /boot/loader/loader.conf
  '';
}
