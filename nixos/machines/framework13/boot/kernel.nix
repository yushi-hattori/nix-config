{ config, pkgs, inputs, constants, ... }:
let
  # Kernel comes from the nixpkgs-kernel input (see flake.nix), kept separate so
  # it can be pinned/reverted independently of the main nixpkgs. We're testing
  # 7.3.11 (the newest 7.3.x patch set: XNACK + MES RS64 bitmap + dGPU suspend
  # guard) for the eGPU MES/reset hang + s2idle; last known-good was 7.1.2.
  # Revert to that rev if this panics.
  kernelPkgs = import inputs.nixpkgs-kernel {
    system = constants.system;
    config.allowUnfree = true;
  };
in
{
  boot.kernelPackages = kernelPkgs.linuxPackages_7_3;

  # Virtual camera (for OBS) — disabled: v4l2loopback 0.15.4 in current nixpkgs
  # installs a conflicting modules.builtin.alias.bin. Re-enable once fixed.
  # boot.kernelModules = [ "v4l2loopback" ];
  # boot.extraModulePackages = with config.boot.kernelPackages; [ v4l2loopback ];

  # Kernel parameters to fix s2idle suspend freezes on Framework 13 AMD + WD NVMe
  boot.kernelParams = [
    "nvme_core.default_ps_max_latency_us=0" # Fix WD_BLACK SN7100 DRAM-less NVMe APST suspend hang
    # NOTE: amdgpu.mes=0 was removed — the mes module parameter was retired in
    # Linux 7.1 (commit d8e4e77c4d5f) and MES is mandatory on gfx11+. On 7.3.9
    # it was simply ignored ("unknown parameter 'mes'"). See
    # community.frame.work/t/71364 and NixOS/nixpkgs#564601.
    # Bambu Studio's libbambu_networking.so does a misaligned lock (unaligned
    # atomic) that fires split-lock (bus-lock) traps by the thousand. Disable
    # split-lock detection entirely so the kernel neither traps nor logs them —
    # the 10ms mitigation sleep alone wasn't enough (issues #8003/#8605). This
    # drops a DoS-mitigation for the whole system, but on a personal laptop the
    # Bambu Studio fix matters more. Remove once Bambu Lab fixes the alignment.
    "split_lock_detect=off"
  ];

  # amdgpu ISM dc_lock deadlock fix (CVE-2026-68364) is upstream in the current
  # kernel (>= 7.1.6), so the old backport patch is no longer needed.

  # The GFX12.1 XNACK-replay fix is upstream in 7.3.10 (so 7.3.11 has it), and
  # 7.3.10 also carries the MES RS64 context-slot-bitmap-across-reinit fix. We
  # only keep the custom DMUB patch below, which is unchanged from 7.3.9.
  boot.kernelPatches = [
    # DMCUB/DMUB resume-after-D3cold fix — the eGPU's display firmware never
    # comes back after s2idle. A dGPU in s2idle is treated as S3 (in_s3=true),
    # so the DMCUB firmware + mailbox state are lost during D3cold suspend. But
    # dm_dmub_hw_resume() relies only on dmub_srv_is_hw_init(), whose DCN 4.0.1
    # probe reads still-power-gated registers (there is no is_hw_powered_up for
    # DCN 4.0.1), spuriously reports the firmware as alive, and skips the full
    # dm_dmub_hw_init() reload. The dead DMCUB then times out on every later
    # command -> "DMCUB error" / "submit_channel_request timeout" / sdma1 reset.
    # Fix: force a full dm_dmub_hw_init() when in_s3 is set. No upstream fix
    # exists yet (verified against mainline). Drop if one lands.
    {
      name = "amdgpu-dmub-d3cold-resume-fix";
      patch = ./patches/amdgpu-dmub-d3cold-resume-fix.patch;
    }

    # Surprise eGPU hot-unplug leaves the compositor on a black screen:
    # the GPU is gone so page-flip/vblank IRQs never fire, and the pending
    # drm_crtc_commit hw_done/flip_done completions are never signalled.
    # drm_atomic_helper_shutdown() + drm_crtc_commit_wait() teardown then
    # block 10s per CRTC, so niri can't restart. Complete the pending
    # commits when the PCI device is disconnected so teardown returns fast.
    {
      name = "amdgpu-surprise-removal-complete-flips";
      patch = ./patches/amdgpu-surprise-removal-complete-flips.patch;
    }
  ];


  # MT7925 (RZ717) power-management workaround — DORMANT while the Intel AX210
  # is installed (mt7925e never loads, so this is a no-op). The MT7925 wedges in
  # a low-power PCIe state across suspend/resume: on wake it either faults the
  # AMD data fabric (sync flood reset, reason 0x08000800) or is left unresponsive
  # so the next probe fails ("mt7925e: driver own failed", error -5) until a full
  # power-off. Disabling the card's ASPM keeps it out of the L1.2 state that
  # leaves it stuck. Keep this in case the MT7925 is ever reinstalled. See
  # notes/wifi-card-history.md and https://community.frame.work/t/83690
  boot.extraModprobeConfig = ''
    options mt7925e disable_aspm=1
    # AX210 (iwlwifi) EXPERIMENTAL — test whether disabling the firmware debug
    # collection stops the resume crash from hard-freezing the system. On the
    # D3cold failure (0x5a5a5a5a) the driver calls iwl_fw_dbg_collect_sync to dump
    # debug data while holding the wiphy mutex, which deadlocks everything. With
    # enable_ini=0 the INI debug TLV is off, so it may fail fast instead — turning
    # a hard freeze into "Wi-Fi dead but system alive". Doesn't fix the underlying
    # root-port bug. See notes/wifi-card-history.md.
    options iwlwifi enable_ini=0
  '';

  # AX210 (iwlwifi) s2idle resume failure — NOT fixable with d3cold_allowed=0.
  # After a long suspend (especially while on USB-C power) the Wi-Fi slot's PCIe
  # link can fail to retrain on resume: PCI reads return 0x5a5a5a5a, iwlwifi
  # logs "Failed to start RT ucode: -110", and only a reboot recovers. This is a
  # Framework/AMD EC bug (root port 0000:02.3 fails to retrain), not a card or
  # driver issue, and it hits any card in the slot. Ruled-out workarounds:
  # d3cold_allowed=0 (also reported to BREAK wakes on this board), pcie_aspm=off,
  # pcie_port_pm=off, PCI remove/rescan. RTC-timer wakes and battery wakes are
  # unaffected — only USB-C power + a manual wake fails (~50%). No fix as of BIOS
  # 04.02 (latest, 2026-06-09). See notes/wifi-card-history.md and
  # https://github.com/FrameworkComputer/SoftwareFirmwareIssueTracker/issues/283

  # Safety net for a marginal WiFi card. A bad card/slot contact can make the
  # driver fault during probe and trigger an AMD data-fabric sync flood that
  # resets the machine in a loop ~5s into boot (reset reason 0x08000800), with no
  # way back into the OS. This specialisation adds a systemd-boot entry
  # ("... (no-wifi)") that blacklists every in-tree WiFi driver this box has
  # used — mt7925e (RZ717/MT7925), ath12k (QCNCM865) and iwlwifi (the current
  # AX210) — so if the normal entry is looping we can still boot and
  # reseat/replace the card. Normal boots are unaffected and keep WiFi. Note:
  # this only helps because the fault is triggered by the driver probing the
  # card — a fault during PCIe enumeration itself can't be prevented from
  # software.
  # DISABLED for now: the "(no-wifi)" boot entries clutter the menu. Re-enable
  # by uncommenting the block below if a marginal WiFi card starts reset-looping
  # the machine ~5s into boot again (see the safety-net rationale above).
  /*
  specialisation.no-wifi.configuration = {
    system.nixos.tags = [ "no-wifi" ];
    boot.blacklistedKernelModules = [
      "mt7925e" "mt7925_common" "mt792x_lib" "mt76_connac_lib" "mt76"
      "ath12k_wifi7" "ath12k"
      "iwlmvm" "iwlwifi"
    ];
    boot.extraModprobeConfig = ''
      install mt7925e /bin/false
      install mt7925_common /bin/false
      install mt792x_lib /bin/false
      install mt76_connac_lib /bin/false
      install mt76 /bin/false
      install ath12k_wifi7 /bin/false
      install ath12k /bin/false
      install iwlmvm /bin/false
      install iwlwifi /bin/false
    '';
  };
  */
}
