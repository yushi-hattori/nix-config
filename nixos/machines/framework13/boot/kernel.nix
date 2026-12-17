{ config, pkgs, inputs, constants, ... }:
let
  # TEMP: pin the kernel to the last known-good snapshot (7.1.2). nixpkgs'
  # current linuxPackages_latest is 7.2.11, which kernel-panics ~1 min after boot
  # on this machine. We still want a recent kernel for the Strix Point iGPU
  # amdgpu driver (the default LTS breaks DMS/quickshell rendering), so instead of
  # dropping to LTS we source linuxPackages_latest (= 7.1.2) from the pinned
  # nixpkgs-kernel input. The rest of the system stays on the bumped nixpkgs.
  # Revert (back to `pkgs.linuxPackages_latest`) once 7.2.x boots cleanly.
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
    # NOTE: the RDNA 3.5/4 MES firmware bug (ring gfx timeout + "MES failed to
    # respond to msg=RESET" -> GPU reset that kills the desktop; see
    # community.frame.work/t/71364) was mitigated by disabling browser HW accel
    # in users/yhattori/apps/zen-browser.nix. `amdgpu.mes=0` also stops it but
    # regresses GPU perf (noticeable lag in Bambu Studio), so it was reverted.
    # Revisit once a fixed kernel/firmware ships.
    # Bambu Studio's libbambu_networking.so does a misaligned lock (unaligned
    # atomic) that fires split-lock (bus-lock) traps by the thousand. Disable
    # split-lock detection entirely so the kernel neither traps nor logs them —
    # the 10ms mitigation sleep alone wasn't enough (issues #8003/#8605). This
    # drops a DoS-mitigation for the whole system, but on a personal laptop the
    # Bambu Studio fix matters more. Remove once Bambu Lab fixes the alignment.
    "split_lock_detect=off"
  ];

  # Backport of the upstream amdgpu ISM dc_lock deadlock fix (CVE-2026-68364).
  # The pinned nixpkgs-kernel input gives linuxPackages_latest = 7.1.2, which
  # sits inside the 7.1.0-7.1.5 window where amdgpu_dm_ism_disable() holds
  # dc_lock while waiting on ISM delayed work that also takes dc_lock -> ABBA
  # deadlock that hard-freezes the machine on s2idle (the journal stops dead at
  # "PM: suspend entry (s2idle)" with no resume, no panic, recovery only by cold
  # restart). Triggers especially when video was playing at suspend time.
  # Fixed upstream in stable 7.1.6 / mainline 7.2-rc1; we vendor the single
  # stable backport commit (95776812e6b8) so the rest of the pinned lock stays
  # frozen. TODO: drop this once the pinned kernel is >= 7.1.6 (e.g. after a
  # flake update).
  boot.kernelPatches = [
    {
      name = "amdgpu-ism-dc-lock-deadlock-fix";
      patch = ./patches/amdgpu-ism-dc-lock-deadlock-fix.patch;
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
