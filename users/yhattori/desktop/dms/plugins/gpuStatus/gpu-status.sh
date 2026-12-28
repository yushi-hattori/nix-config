#!/usr/bin/env bash
# Detect which GPU niri is rendering the desktop on, by reading niri's primary
# DRM render node and mapping its PCI device id:
#   0x150e = Radeon 890M (iGPU)
#   0x7550 = RX 9070/9070 XT (eGPU)
#
# Also toggles the laptop's internal panel (eDP-1): off when rendering on the
# eGPU (docked on external monitors), on when rendering on the iGPU. Idempotent,
# so running this repeatedly is harmless.
set -uo pipefail

niri_pid="$(timeout 3 systemctl --user show -p MainPID --value niri.service 2>/dev/null || true)"
if [ -n "$niri_pid" ] && [ "$niri_pid" != "0" ]; then
  render_node_path="$(timeout 5 journalctl --user -b -u niri _PID="$niri_pid" --no-pager 2>/dev/null \
    | grep -o 'using as the render node: "/dev/dri/[^"]*"' \
    | tail -1 | sed 's#.*"\(/dev/dri/[^"]*\)".*#\1#')"
else
  render_node_path=""
fi

if [ -z "$render_node_path" ]; then
  echo "unknown"
  exit 0
fi

# Resolve to the real render node (the by-path symlink niri may log resolves to
# renderDXXX), then map its PCI device id from sysfs.
resolved="$(readlink -f "$render_node_path" 2>/dev/null || true)"
node="$(basename "${resolved:-$render_node_path}")"
dev="$(cat "/sys/class/drm/$node/device/device" 2>/dev/null || true)"

if [ -z "$dev" ]; then
  # The render node niri started on is gone (e.g. eGPU hot-unplugged). Fall back
  # to the iGPU so the internal panel gets re-enabled, but only if the iGPU
  # render node actually exists. The hotplug watcher then relaunches niri on the
  # iGPU so it can render there again.
  if grep -ql '0x150e' /sys/class/drm/renderD*/device/device 2>/dev/null; then
    dev="0x150e"
  else
    echo "unknown"
    exit 0
  fi
fi

case "$dev" in
  0x150e)
    echo "iGPU"
    timeout 3 niri msg output "eDP-1" on >/dev/null 2>&1
    ;;
  0x7550)
    echo "eGPU"
    # Only turn off the internal panel if an external display is actually
    # active; otherwise an eGPU-attached session with no external monitor would
    # have no display at all.
    outputs="$(timeout 3 niri msg outputs 2>/dev/null || true)"
    if printf '%s\n' "$outputs" | awk '
      /^Output "/ {
        name = $0
        sub(/^Output "[^"]*" \(/, "", name)
        sub(/\).*/, "", name)
        ext = (name !~ /^eDP-/ && name !~ /^Writeback-/)
      }
      ext && /Current mode:/ { found = 1 }
      END { exit !found }
    '; then
      timeout 3 niri msg output "eDP-1" off >/dev/null 2>&1
    else
      timeout 3 niri msg output "eDP-1" on >/dev/null 2>&1
    fi
    ;;
  *) echo "unknown" ;;
esac
