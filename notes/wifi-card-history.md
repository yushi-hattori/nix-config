# Framework 13 (AMD AI 300) Wi-Fi card history

Three cards have been through this box, each failing a different way on Linux.
Final state (2026-12-01): back on the **MediaTek MT7925** — stable with
`disable_aspm=1`, throughput random but ~387 Mbps when healthy. Reboot-and-test
notes are in `nixos/machines/framework13/boot/kernel.nix`.

## The three cards

| Card | Driver | Failure on this box | Outcome |
|------|--------|--------------------|---------|
| MediaTek MT7925 (RZ717) — shipped | `mt7925e` | Random throughput collapse: negotiates a full link (5 GHz / 648 Mbit/s) but intermittently delivers 7–45 Mbit/s, occasionally 400. Firmware wedges into a degraded state until Wi-Fi is toggled/reloaded. Also a boot "driver own failed" wedge. | **Current (2026-12-01) — stable with `disable_aspm=1`, ~387 Mbps when healthy** |
| Intel AX210 | `iwlwifi` | `s2idle` resume crash: `0x5a5a5a5a` / `ADVANCED_SYSASSERT` on wake (AC *and* battery), sometimes hard-freezes the system, needs force shutdown. Also triggered an AMD data-fabric sync-flood (`0x08000800`) reboot loop at boot init. | Reverted away from (2026-12-01) |
| Qualcomm QCNCM865 | `ath12k` | Boot-time AMD data-fabric sync flood (reset `0x08000800`) that reboot-loops the machine. | Reverted away from |

## Resolution

The AX210's resume deadlock was an `iwlwifi` regression (removal of
`STATUS_SUSPENDED`) fixed in two layers, both already present here:

- **Driver** — the revert landed in stable kernels ~Jan 2026; this box is on 7.1.2.
- **Firmware** — `iwlwifi-ty-a0-gf-a0-89.ucode` rev `df9556fc`/`123cf747`+;
  `linux-firmware-20260916` ships `89.d2579d43.0`.

Reinstalled 2026-11-24: connects on **6 GHz, 160 MHz, 2×2** (~2161 Mbit/s
down) and delivers **~453 Mbit/s** (6 parallel streams) vs the phone's ~400.
Short suspend/resume cycles come back clean.

## Residual issue: Wi-Fi slot PCIe link fails on USB-C-power wake (2026-11-25)

A separate, platform-level issue remains: after a long suspend the AX210 can
come back stuck in D3cold — PCI reads return `0x5a5a5a5a`, `iwlwifi` logs
`Failed to start RT ucode: -110` — and Wi-Fi never reconnects until a reboot.

This is a **Framework/AMD EC bug**, not a card or driver issue, and it hits any
card in the slot (the root port `0000:02.3` fails to retrain the link on
resume). Official tracker:
https://github.com/FrameworkComputer/SoftwareFirmwareIssueTracker/issues/283

- **Trigger**: suspend on **USB-C power**, then wake by keyboard/power/lid
  (~50% failure). RTC-timer wakes and battery wakes are unaffected.
- **2026-11-30**: also reproduced **on battery** — clean resume (338 ms), then the
  card crashed ~90 s later. So the trigger is broader than USB-C power.
- **Ruled out**: `d3cold_allowed=0` (also reported to *break* wakes on this
  board), `pcie_aspm=off`, `pcie_port_pm=off`, PCI remove/rescan. Only a reboot
  recovers the card.
- **Status**: no fix as of BIOS 04.02 (latest, 2026-06-09). The `STATUS_SUSPENDED`
  driver fix stopped the old whole-system *freeze*; this one can still freeze the
  system (the `iwl_fw_dbg_collect_sync` deadlock) or just leave Wi-Fi dead.
- **Experiment (2026-11-30)**: `options iwlwifi enable_ini=0` in
  `kernel.nix` — disables firmware debug collection, hoping to turn the hard
  freeze into "Wi-Fi dead but system alive". Unverified.
- **Practical mitigation**: unplug USB-C before suspending, or accept the
  occasional reboot. Watch for a future BIOS update (skip 4.03 beta — no rollback,
  and it broke the `00:02.3` root port for non-shipping cards).

## Key numbers (same spot, same AP)

| | MT7925 | AX210 |
|---|---|---|
| Link (down) | 648 Mbit/s (5 GHz) | 2161 Mbit/s (6 GHz) |
| Real throughput | 7–45 (sometimes 400) | ~453 steady |

## References

- AX210 resume deadlock: https://community.frame.work/t/intel-ax210-wifi-system-hang-on-resume-from-standby/79977
- AX210 D3cold after s2idle: https://community.frame.work/t/ax210-does-not-recover-from-s2idle-on-fw13-ai-7-350/83113
- MT7925 issues: https://community.frame.work/t/issues-with-mediatek-mt7925-rz717-wi-fi-card/75815
- RZ717 → QCNCM865 swap: https://community.frame.work/t/replaced-the-rz717-for-qcncm865-10x-speed-upgrade-linux-highly-recommend-it/78181
- `STATUS_SUSPENDED` revert: https://lists.openwall.net/linux-kernel/2026/01/25/546
