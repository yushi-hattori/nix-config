#!/usr/bin/env bash
# monitor_action — generic slot-based focus/move across active outputs.
#
# Used on hosts without the framework13 laptop+dual-Dell monitor layout: sorts
# active outputs left-to-right (then top-to-bottom) by niri logical position and
# addresses slot 1..N dynamically.
set -euo pipefail

ACTION="${1:-}"
SLOT="${2:-}"

[ -n "$ACTION" ] && [ -n "$SLOT" ] || exit 0

outputs="$(
  niri msg --json outputs 2>/dev/null | jq -r '
    to_entries
    | map(select(.value.logical != null))
    | sort_by((.value.logical.x // 0), (.value.logical.y // 0))
    | .[].key
  ' 2>/dev/null || true
)"

TARGET="$(printf '%s\n' "$outputs" | sed -n "${SLOT}p")"
[ -n "$TARGET" ] || exit 0

if [ "$ACTION" = "focus" ]; then
  niri msg action focus-monitor "$TARGET"
elif [ "$ACTION" = "move" ]; then
  niri msg action move-column-to-monitor "$TARGET"
  niri msg action reset-window-height
fi
