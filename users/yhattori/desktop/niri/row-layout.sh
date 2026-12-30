#!/usr/bin/env bash
# row-layout — side-by-side 50/50 layouts for the two main-monitor workspaces:
#   default: T3 Code | Zen Browser
#   gaming:  Steam   | Spotify
# Invoked through the `default` and `gaming` commands.
set -euo pipefail

LAYOUT="${1:-}"
shift || true

case "$LAYOUT" in
  default)
    WORKSPACE="default"
    APP_IDS=(com.t3tools.T3Code zen-twilight)
    APP_COMMANDS=("t3code-desktop" "zen-twilight")
    ;;
  gaming)
    WORKSPACE="gaming"
    APP_IDS=(steam Spotify)
    APP_COMMANDS=("steam" "spotify")
    ;;
  *)
    echo "row-layout: expected 'default' or 'gaming', got: $LAYOUT" >&2
    exit 2
    ;;
esac

no_focus=0
for arg in "$@"; do
  case "$arg" in
    --startup | --no-focus) no_focus=1 ;;
    *)
      echo "$LAYOUT: unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

lock_file="${XDG_RUNTIME_DIR:-/tmp}/row-layout-${WORKSPACE}.lock"
exec 9>"$lock_file"
flock -w 45 9

find_window_id() {
  local app="$1" json="$2"
  jq -r --arg app "$app" '
    [.[] | select((.app_id // "") == $app)] | sort_by(.id) | last | .id // empty
  ' <<<"$json"
}

# Launch missing apps, detached like juhradial-launch so bwrap sandboxes don't
# die with this script. Pass the session env explicitly for spawn-at-startup.
launched=0
windows="$(niri msg --json windows)"
for i in "${!APP_IDS[@]}"; do
  app="${APP_IDS[$i]}"
  [ -n "$(find_window_id "$app" "$windows")" ] && continue
  launched=1
  read -r -a cmd <<<"${APP_COMMANDS[$i]}"
  systemd-run --user --collect --quiet \
    --setenv=WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
    --setenv=DISPLAY="${DISPLAY:-}" \
    --setenv=XDG_CURRENT_DESKTOP="${XDG_CURRENT_DESKTOP:-niri}" \
    --setenv=PATH="$PATH" \
    -- "${cmd[@]}" >/dev/null 2>&1 ||
    niri msg action spawn -- "${cmd[@]}" >/dev/null 2>&1 || true
done

# Wait for the windows to appear (Steam/Spotify can cold-start slowly).
deadline=$((SECONDS + 45))
while [ "$SECONDS" -lt "$deadline" ]; do
  windows="$(niri msg --json windows)"
  all_present=1
  for app in "${APP_IDS[@]}"; do
    if [ -z "$(find_window_id "$app" "$windows")" ]; then
      all_present=0
      break
    fi
  done
  [ "$all_present" -eq 1 ] && break
  sleep 0.2
done

# Steam briefly shows a small startup window before replacing it with the
# main window; let that settle so we arrange the final window.
if [ "$WORKSPACE" = gaming ] && [ "$launched" -eq 1 ]; then
  sleep 1.5
  windows="$(niri msg --json windows)"
fi

ids=()
for app in "${APP_IDS[@]}"; do
  id="$(find_window_id "$app" "$windows")"
  [ -n "$id" ] && ids+=("$id")
done
count="${#ids[@]}"
[ "$count" -eq 0 ] && exit 0

orig_focus="$(niri msg --json focused-window 2>/dev/null | jq -r '.id // empty' 2>/dev/null || true)"

# If a target still shares a column with another window, expel stacked windows
# until every target is in its own column.
attempts=0
while [ "$attempts" -lt 20 ]; do
  windows="$(niri msg --json windows)"
  split_id=""
  for id in "${ids[@]}"; do
    ws_col="$(jq -r --argjson id "$id" '
      .[] | select(.id == $id)
      | "\(.workspace_id) \((.layout.pos_in_scrolling_layout // [])[0] // "")"
    ' <<<"$windows" | head -n1)"
    [ -n "$ws_col" ] || continue
    ws="${ws_col%% *}"
    col="${ws_col##* }"
    [ -n "$col" ] || continue
    shared="$(jq -r --argjson ws "$ws" --argjson col "$col" '
      [.[] | select(.workspace_id == $ws and ((.layout.pos_in_scrolling_layout // [])[0] // "") == $col)] | length
    ' <<<"$windows")"
    if [ "${shared:-0}" -gt 1 ]; then
      split_id="$id"
      break
    fi
  done
  [ -z "$split_id" ] && break
  niri msg action focus-window --id "$split_id" >/dev/null 2>&1 || true
  niri msg action expel-window-from-column >/dev/null 2>&1 || true
  attempts=$((attempts + 1))
done

# Move each target to the named workspace and order the columns left-to-right
# in the order listed above.
for id in "${ids[@]}"; do
  niri msg action move-window-to-workspace --window-id "$id" --focus false "$WORKSPACE" >/dev/null 2>&1 || true
done
for i in "${!ids[@]}"; do
  niri msg action focus-window --id "${ids[$i]}" >/dev/null 2>&1 || true
  niri msg action move-column-to-index "$((i + 1))" >/dev/null 2>&1 || true
done

# Full-height row, equal-width columns.
width="$((100 / count))%"
for id in "${ids[@]}"; do
  niri msg action focus-window --id "$id" >/dev/null 2>&1 || true
  niri msg action set-column-display normal >/dev/null 2>&1 || true
  niri msg action set-column-width "$width" >/dev/null 2>&1 || true
  niri msg action set-window-height --id "$id" "100%" >/dev/null 2>&1 || true
done

if [ "$no_focus" -eq 1 ]; then
  if [ -n "$orig_focus" ]; then
    if niri msg --json windows | jq -e --argjson id "$orig_focus" 'any(.[]; .id == $id)' >/dev/null 2>&1; then
      niri msg action focus-window --id "$orig_focus" >/dev/null 2>&1 || true
    fi
  fi
else
  niri msg action focus-window --id "${ids[0]}" >/dev/null 2>&1 || true
fi
