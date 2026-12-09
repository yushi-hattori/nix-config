#!/usr/bin/env bash
# Detect which GPU niri is rendering the desktop on, by reading niri's primary
# DRM render node and mapping its PCI device id:
#   0x150e = Radeon 890M (iGPU)
#   0x7550 = RX 9070/9070 XT (eGPU)
set -uo pipefail

render_node="$(journalctl --user -b -u niri --no-pager 2>/dev/null \
  | grep -o 'using as the render node: "/dev/dri/renderD[0-9]*"' \
  | tail -1 | grep -o 'renderD[0-9]*' || true)"

if [ -z "$render_node" ]; then
  echo "unknown"
  exit 0
fi

dev="$(cat "/sys/class/drm/$render_node/device/device" 2>/dev/null || true)"

case "$dev" in
  0x150e) echo "iGPU" ;;
  0x7550) echo "eGPU" ;;
  *) echo "unknown" ;;
esac
