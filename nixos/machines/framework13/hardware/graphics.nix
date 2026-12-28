# AMD graphics + compute — Framework 13 (Radeon 890M iGPU) + Razer Core X V2 eGPU (RX 9070 XT).
#
# Both GPUs are RDNA and driven by the in-kernel `amdgpu` driver + Mesa
# (RADV/RadeonSI), so no proprietary driver is needed. The eGPU is just another
# amdgpu device once the Thunderbolt/USB4 enclosure is authorized (see egpu.nix).
#
# nixpkgs' ROCm (clr 7.2.x) builds code objects for both targets by default
# (see rocm-modules/clr gpuTargets), so neither needs an override:
#   - gfx1150 — Radeon 890M (Strix Point iGPU)
#   - gfx1201 — RX 9070 / 9070 XT (RDNA4)
# The old `HSA_OVERRIDE_GFX_VERSION = "11.0.2"` was a hack from before gfx1150 was
# officially supported. Left set globally it would now force the 9070 XT onto
# RDNA3 gfx1102 code objects (a different ISA generation) and break ROCm/HIP/OpenCL
# on the eGPU, so it's been removed.
{ pkgs, ... }:
{
  # ROCm paths some tooling expects under /opt.
  systemd.tmpfiles.rules = [
    "L+ /opt/rocm/hip - - - - ${pkgs.rocmPackages.clr}"
    "d /opt/amdgpu 0755 root root -"
    "d /opt/amdgpu/share 0755 root root -"
    "d /opt/amdgpu/share/libdrm 0755 root root -"
    "L+ /opt/amdgpu/share/libdrm/amdgpu.ids - - - - ${pkgs.libdrm}/share/libdrm/amdgpu.ids"
  ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      rocmPackages.clr.icd      # OpenCL ICD (gfx1150 + gfx1201)
      rocmPackages.clr          # HIP runtime
      rocmPackages.rocm-runtime
      rocmPackages.rocminfo
      rocmPackages.rocm-smi
      libva                     # VA-API (VCN5 video decode/encode on RDNA4)
    ];
  };

  # Allow LACT to overclock/undervolt/set fan curves/power caps on the 9070 XT
  # (sets amdgpu.ppfeaturemask accordingly).
  hardware.amdgpu.overdrive.enable = true;
  # OverDrive + default feature set minus PCIe DPM (bit 0x4):
  # 0xfffd7fff is NixOS's OverDrive default (GFXOFF off, STUTTER off, GFX_DCS
  # on). Clear PP_PCIE_DPM_MASK (0x4) because PCIe link-speed switching over
  # Thunderbolt retrains/drops the link on RDNA4 eGPUs (device lost from bus /
  # DMUB/IB resume failures). Keep GFXOFF off: enabling it (0xfff7ffff, the
  # OcuLink s2idle fix from NixOS#564601) immediately wedged this TB eGPU at
  # boot with DisallowGfxOff(41)/fence/SDMA timeouts.
  hardware.amdgpu.overdrive.ppfeaturemask = "0xfffd7ffb";

  # LACT — AMD/Intel/NVIDIA GPU control daemon + GUI. Replaces CoreCtrl. The
  # daemon (lactd) is started here; the `lact` GUI is added to systemPackages by
  # the module. The default config grants access to the `wheel` group (this user
  # is in wheel), so no extra settings are needed.
  services.lact.enable = true;

  # Feral GameMode — per-game CPU/GPU governor + niceness tuning daemon.
  programs.gamemode.enable = true;

  environment.systemPackages = with pkgs; [
    # Control + monitoring
    amdgpu_top    # real-time GPU/VRAM/clocks/power TUI (like nvidia-smi)
    nvtopPackages.amd # per-process GPU + VRAM usage (AMD backend)
    radeontop     # lightweight GPU activity meter

    # Diagnostics (verify the eGPU enumerates and has acceleration)
    clinfo        # OpenCL platforms/devices
    vulkan-tools  # vulkaninfo
    mesa-demos    # glxinfo, eglinfo (OpenGL info)
    libva-utils   # vainfo (VA-API)

    # Gaming
    mangohud      # FPS/GPU overlay (Steam launch option: mangohud %command%)
    gamemode      # gamemoderun wrapper
  ];
}
