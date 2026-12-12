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

render_node_path="$(journalctl --user -b -u niri --no-pager 2>/dev/null \
  | grep -o 'using as the render node: "/dev/dri/[^"]*"' \
  | tail -1 | sed 's#.*"\(/dev/dri/[^"]*\)".*#\1#' || true)"

if [ -z "$render_node_path" ]; then
  echo "unknown"
  exit 0
fi

# Resolve to the real render node (the by-path symlink niri may log resolves to
# renderDXXX), then map its PCI device id.
render_node="$(basename "$(readlink -f "$render_node_path" 2>/dev/null || echo "$render_node_path")")"

dev="$(cat "/sys/class/drm/$render_node/device/device" 2>/dev/null || true)"

case "$dev" in
  0x150e) echo "iGPU"; niri msg output "eDP-1" on  >/dev/null 2>&1 ;;
  0x7550) echo "eGPU"; niri msg output "eDP-1" off >/dev/null 2>&1 ;;
  *) echo "unknown" ;;
esac
