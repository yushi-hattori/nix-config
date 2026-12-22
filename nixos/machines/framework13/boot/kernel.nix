{ config, pkgs, inputs, constants, ... }:
let
  # Kernel comes from the nixpkgs-kernel input (see flake.nix), kept separate so
  # it can be pinned/reverted independently of the main nixpkgs. We're testing
  # the newest kernel (7.3.x) for the s2idle suspend hang + the old 7.2.x boot
  # panic; last known-good was 7.1.2. Revert to that rev if this panics.
  kernelPkgs = import inputs.nixpkgs-kernel {
    system = constants.system;
    config.allowUnfree = true;
  };
in
{
  boot.kernelPackages = kernelPkgs.linuxPackages_latest;

  # Virtual camera (for OBS) — disabled: v4l2loopback 0.15.4 in current nixpkgs
  # installs a conflicting modules.builtin.alias.bin. Re-enable once fixed.
  # boot.kernelModules = [ "v4l2loopback" ];
  # boot.extraModulePackages = with config.boot.kernelPackages; [ v4l2loopback ];

  # Kernel parameters to fix s2idle suspend freezes on Framework 13 AMD + WD NVMe
  boot.kernelParams = [
    "nvme_core.default_ps_max_latency_us=0" # Fix WD_BLACK SN7100 DRAM-less NVMe APST suspend hang
    "pm_debug_messages" # Extra suspend/resume logging to diagnose future s2idle hangs
    # Detect (but don't panic on) CPU lockups during the silent s2idle hangs that have
    # required hard resets. Log-only: without the *_panic sysctls, nmi_watchdog just
    # prints a stack trace on a stuck CPU, so this can't itself cause an unwanted reboot.
    "nmi_watchdog=1"
    # Disable the amdgpu MES (Micro Engine Scheduler) firmware: on RDNA 3.5/4
    # (gfx1150 iGPU + gfx1201 eGPU) it intermittently wedges and won't respond,
    # causing every failure mode we've hit: ring gfx timeout + "MES failed to
    # respond to msg=RESET" (browser/compute), "MES failed to respond to
    # msg=SET_HW_RSRC" on s2idle resume, and ring sdma1 timeout + GPU reset loop.
    # mes=0 falls back to the legacy scheduler, avoiding the buggy firmware. Cost
    # is ~zero for graphics (Apple ships RDNA4 with MES off by default); only heavy
    # compute (ROCm) loses queue parallelism. See community.frame.work/t/71364.
    # Remove once AMD ships fixed MES firmware.
    "amdgpu.mes=0"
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

  # GFX12.1 (RX 9070 XT, gfx1201) XNACK-replay crash fix — backported from
  # stable 7.3.10 onto 7.3.9 (nixos-unstable is still frozen at 7.3.9).
  # Root cause of the recurring "ring gfx/sdma timeout -> MES failed to respond
  # to msg=RESET/REMOVE_QUEUE -> GPU reset" crash: XNACK (retry-on-page-fault)
  # lets the GPU infinitely replay a faulting instruction, and on RDNA4 it
  # "cannot be properly supported", so a recoverable fault stalls the CP and
  # wedges the whole GPU. mes=0 can't stop it — the reset path still touches MES.
  # Fix = disable XNACK retry entirely on GFX12.1. Three stable backports, in
  # dependency order:
  #   1. retire rb settings from gfx v12.1.0      (188edb8a6243)
  #   2. disable XNACK replay for all VMIDs (A0)  (acef787228d7) — adds the
  #      gfx_v12_1_get_sh_mem_config() helper
  #   3. Disable XNACK retry on GFX12.1           (f16f5f0ca1d5) — the fix
  # Drop once nixos-unstable ships a >= 7.3.10 kernel.
  boot.kernelPatches = [
    {
      name = "amdgpu-gfx12.1-retire-rb";
      patch = ./patches/xnack-8ab9e65d8713.patch;
    }
    {
      name = "amdgpu-gfx12.1-xnack-replay-a0";
      patch = ./patches/xnack-fa76b4104aa7.patch;
    }
    {
      name = "amdgpu-gfx12.1-disable-xnack-retry";
      patch = ./patches/xnack-83a6cd7017cd.patch;
    }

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
