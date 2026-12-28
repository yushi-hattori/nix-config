# eGPU — Razer Core X V2 (USB4/Thunderbolt) with a Radeon RX 9070 XT.
#
# Thunderbolt/USB4 device authorization is handled by bolt, already enabled in
# firmware.nix (services.hardware.bolt). The first time the enclosure is plugged
# in, authorize it once (bolt remembers it across reboots):
#
#   boltctl list                  # find the enclosure's UUID
#   boltctl authorize <uuid>
#
# On some USB4 hosts the enclosure enumerates natively and never shows up in
# bolt; in that case no authorization is needed — just check:
#
#   lspci | grep -i vga            # expect the 9070 XT to appear
#   amdgpu_top                     # should list both GPUs
#
# Unlike NVIDIA eGPUs, an AMD card needs no proprietary driver, no initramfs
# tricks, and no out-of-tree modules: the in-kernel amdgpu driver binds it on
# hotplug and Mesa/RADV picks it up automatically. The softdep below just makes
# the thunderbolt driver initialise before amdgpu probes, which the Arch wiki
# recommends when the eGPU shares a driver with the internal GPU (both are
# amdgpu here).
#
# Optional tweaks (only if you actually hit the problem — the defaults work for
# most AMD/USB4 setups, and this machine's suspend/resume is already carefully
# tuned, so these are intentionally left OFF):
#
#   # If the eGPU negotiates PCIe gen 1.1 and underperforms:
#   # options amdgpu pcie_gen_cap=0x40000   # force gen 3 (0x20000=gen2, 0x40000=gen3, 0x80000=gen4)
#
#   # Hotplug BAR sizing (Arch wiki) — only if the GPU fails to enumerate on
#   # hotplug; can rename network interfaces, so avoid unless needed:
#   # boot.kernelParams = [ "pcie_ports=native" "pci=assign-busses,hpbussize=0x33,realloc,hpmmiosize=128M,hpmmioprefsize=16G" ];
{ lib, pkgs, ... }:
let
  # Detect an eGPU that failed to come back after s2idle. This runs as a
  # systemd-sleep post hook (root, while user.slice is still frozen) so the
  # quarantine marker is written before niri gets a chance to render on the
  # dead GPU and abort. dmesg is read directly (not journald) to avoid any
  # journal flush race on resume.
  niriEgpuResumeHook = pkgs.writeShellScript "niri-egpu-resume-hook" ''
    set -u
    export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep pkgs.gawk pkgs.util-linux ]}:$PATH"

    state=/run/niri-egpu
    marker="$state/unhealthy"
    mkdir -p "$state" 2>/dev/null || exit 0

    egpu_bdfs() {
      local devfile dir
      for devfile in /sys/bus/pci/devices/*/device; do
        [ -r "$devfile" ] || continue
        dir="$(dirname "$devfile")"
        [ "$(cat "$dir/vendor" 2>/dev/null)" = "0x1002" ] || continue
        [ "$(cat "$devfile" 2>/dev/null)" = "0x7550" ] || continue
        basename "$dir"
      done
    }

    case "''${1:-}" in
      pre)
        # Remember which eGPU(s) were attached across suspend and the current
        # monotonic uptime. CLOCK_MONOTONIC pauses during sleep, so resume-time
        # dmesg lines have timestamps at or just after this value.
        egpu_bdfs > "$state/suspend-bdfs" 2>/dev/null || : > "$state/suspend-bdfs"
        cut -d. -f1 /proc/uptime > "$state/suspend-uptime" 2>/dev/null || true
        ;;

      post)
        bdfs="$(cat "$state/suspend-bdfs" 2>/dev/null || true)"
        pre="$(cat "$state/suspend-uptime" 2>/dev/null || true)"
        rm -f "$state/suspend-bdfs" "$state/suspend-uptime" 2>/dev/null || true

        # No eGPU was attached before suspend (mobile/iGPU-only use).
        [ -n "$bdfs" ] || exit 0
        [ -n "$pre" ] || pre=0

        bdf_re="$(printf '%s\n' "$bdfs" | paste -sd'|' -)"
        pat='Wait for DMUB auto-load failed|DMCUB error|IB test failed on|ib ring test failed|ring [^ ]+ test failed|Ring [^ ]+ reset failed|ring [^ ]+ timeout|MES.*failed to respond|GPU reset begin|device lost from bus|failed to suspend display audio|SMU: No response|resume of IP block .* failed|REG_WAIT timeout'

        if dmesg 2>/dev/null \
          | gawk -v since="$pre" '
              match($0, /^\[[[:space:]]*[0-9]+(\.[0-9]+)?\]/) {
                ts = substr($0, 2, RLENGTH - 2)
                gsub(/[[:space:]]/, "", ts)
                if (ts + 0 >= since - 1) print
              }
            ' \
          | grep -Eq "amdgpu ($bdf_re): .*($pat)"; then
          boot_id="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
          tmp="$state/.unhealthy.$$"
          printf 'reason=resume-failure\nbdf=%s\nboot_id=%s\ntime=%s\n' \
            "$bdfs" "$boot_id" "$(date +%s)" > "$tmp" 2>/dev/null \
            && mv -f "$tmp" "$marker" 2>/dev/null \
            || rm -f "$tmp" 2>/dev/null
          echo "niri-egpu-resume: eGPU resume failure detected; quarantined: $bdfs"
        fi
        ;;
    esac
    exit 0
  '';
in
{
  boot.extraModprobeConfig = ''
    # Load thunderbolt before amdgpu so an eGPU present at boot probes in order.
    softdep amdgpu pre: thunderbolt
  '';

  # Shared runtime state for the eGPU resume quarantine (cleared on reboot).
  # Group-writable so the user-side niri-render-gpu helper can manage it too.
  systemd.tmpfiles.rules = [
    "d /run/niri-egpu 0775 root users -"
  ];

  # Run before user.slice is thawed, so niri's relaunch loop sees the marker
  # before it can start another session on the wedged eGPU.
  environment.etc."systemd/system-sleep/50-niri-egpu-resume".source = niriEgpuResumeHook;

  # Disable runtime power management for the eGPU (Navi 48, device 0x7550) so it
  # never enters D3cold over USB4 — a known source of GPU hangs and USB4 link
  # drops when the card idles or the display modesets (e.g. closing/reopening a
  # fullscreen game). Per-device (not the global `amdgpu.runpm=0`), so the iGPU
  # keeps its power saving on battery.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1002", ATTR{device}=="0x7550", ATTR{power/control}="on"
    # Clear the quarantine only after amdgpu has successfully probed/bound the
    # eGPU (a replug/power-cycle), not on a bare add/remove during a failed
    # resume. No bind event means the GPU is still unusable.
    ACTION=="bind", SUBSYSTEM=="pci", DRIVER=="amdgpu", ATTR{vendor}=="0x1002", ATTR{device}=="0x7550", RUN+="${pkgs.coreutils}/bin/rm -f /run/niri-egpu/unhealthy"
    ACTION=="remove", SUBSYSTEM=="pci", ATTR{vendor}=="0x1002", ATTR{device}=="0x7550", RUN+="${pkgs.coreutils}/bin/rm -f /run/niri-egpu/suspend-bdfs /run/niri-egpu/suspend-uptime"
  '';
}
