# Placeholder hardware-configuration.nix for mediacenter.
#
# Replace this file with the output of `nixos-generate-config --root /mnt` on
# the media PC during install (disk UUIDs, CPU details, initrd modules). The
# values below are only a starting point so the flake evaluates before install.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "ahci"
    "xhci_pci"
    "usb_storage"
    "sd_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

  fileSystems."/" = {
    device = "/dev/disk/by-uuid/REPLACE-ROOT-UUID";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/REPLACE-BOOT-UUID";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  swapDevices = [ ];

  networking.useDHCP = lib.mkDefault true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # Refuse to switch to a configuration still pointing at the placeholder
  # UUIDs above (would produce an unbootable/unmountable system).
  assertions = [
    {
      assertion =
        config.fileSystems."/".device != "/dev/disk/by-uuid/REPLACE-ROOT-UUID"
        && config.fileSystems."/boot".device != "/dev/disk/by-uuid/REPLACE-BOOT-UUID";
      message = ''
        mediacenter/hardware-configuration.nix still has placeholder disk UUIDs.
        Replace it with the output of `nixos-generate-config --root /mnt` on the media PC.
      '';
    }
  ];
}
