{
  config,
  lib,
  inputs,
  ...
}:
{
  imports = [
    inputs.hardware.nixosModules.common-cpu-amd
    inputs.hardware.nixosModules.common-pc-ssd
  ];

  # Ryzen 7 desktop CPU — amd_pstate / microcode come from common-cpu-amd and
  # the generated hardware-configuration.nix. KVM for VMs.
  boot.kernelModules = [ "kvm-amd" ];
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
