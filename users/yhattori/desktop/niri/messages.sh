#!/usr/bin/env bash
# messages — keep Discord, Beeper and Nimbra stacked on the vertical
# monitor's dedicated "messages" workspace.
#
# Called at niri startup (spawn-at-startup in config.kdl) and on demand from
# DMS search, the niri keybind, or the JuhRadial "Messages" macro.
# Missing apps are launched; existing windows are moved back into the layout.
set -euo pipefail

WORKSPACE="messages"
APP_IDS=(discord-ptb Beeper com.riangle.nimbra)
APP_COMMANDS=("DiscordPTB" "beeper --no-sandbox" "nimbra")

no_focus=0
startup=0
for arg in "$@"; do
  case "$arg" in
    --startup)
      no_focus=1
      startup=1
      ;;
    --no-focus) no_focus=1 ;;
    *)
      echo "messages: unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

# Serialize concurrent invocations (e.g. startup plus a quick manual trigger).
lock_file="${XDG_RUNTIME_DIR:-/tmp}/messages.lock"
exec 9>"$lock_file"
flock -w 45 9

# DMS locks the session at startup and only unlocks the keyring when its
# password goes through PAM. Launching Electron apps before that makes them
# ask for the keyring password separately, so at startup wait for the login
# keyring (the default collection) to be unlocked first.
if [ "$startup" -eq 1 ]; then
  wait-for-keyring 300
fi

find_window_id() {
  local app="$1" json="$2"
  jq -r --arg app "$app" '
    [.[] | select((.app_id // "") == $app)] | sort_by(.id) | last | .id // empty
  ' <<<"$json"
}

# Launch apps that don't have a window yet, detached like juhradial-launch so
# bwrap sandboxes don't die with this script.
windows="$(niri msg --json windows)"
for i in "${!APP_IDS[@]}"; do
  app="${APP_IDS[$i]}"
  [ -n "$(find_window_id "$app" "$windows")" ] && continue
  read -r -a cmd <<<"${APP_COMMANDS[$i]}"
  # Pass the session env explicitly: at login this runs from spawn-at-startup,
  # before the systemd user manager has necessarily imported the display vars.
  systemd-run --user --collect --quiet \
    --setenv=WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
    --setenv=DISPLAY="${DISPLAY:-}" \
    --setenv=XDG_CURRENT_DESKTOP="${XDG_CURRENT_DESKTOP:-niri}" \
    --setenv=PATH="$PATH" \
    -- "${cmd[@]}" >/dev/null 2>&1 ||
    niri msg action spawn -- "${cmd[@]}" >/dev/null 2>&1 || true
done

# Wait for the windows to appear (new starts at login can take a while).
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

ids=()
for app in "${APP_IDS[@]}"; do
  id="$(find_window_id "$app" "$windows")"
  [ -n "$id" ] && ids+=("$id")
done
count="${#ids[@]}"
[ "$count" -eq 0 ] && exit 0

orig_focus="$(niri msg --json focused-window 2>/dev/null | jq -r '.id // empty' 2>/dev/null || true)"

# If a target window still shares a column with another window (e.g. after one
# app was closed and reopened), expel stacked windows until every target is in
# its own column. Otherwise column moves below would move the whole stack.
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

# Move every target window to the named workspace as its own column, then put
# the columns in Discord -> Beeper -> Nimbra left-to-right order.
for id in "${ids[@]}"; do
  niri msg action move-window-to-workspace --window-id "$id" --focus false "$WORKSPACE" >/dev/null 2>&1 || true
done
for i in "${!ids[@]}"; do
  niri msg action focus-window --id "${ids[$i]}" >/dev/null 2>&1 || true
  niri msg action move-column-to-index "$((i + 1))" >/dev/null 2>&1 || true
done

# Fold the columns into one, consuming the right-hand window each time. The
# first column is focused, so the result is a single column with Discord on
# top, Beeper in the middle and Nimbra at the bottom.
for ((i = 1; i < count; i++)); do
  niri msg action focus-window --id "${ids[0]}" >/dev/null 2>&1 || true
  niri msg action consume-window-into-column >/dev/null 2>&1 || true
done

# Full-width column, equal heights.
niri msg action focus-window --id "${ids[0]}" >/dev/null 2>&1 || true
niri msg action set-column-display normal >/dev/null 2>&1 || true
niri msg action set-column-width "100%" >/dev/null 2>&1 || true
case "$count" in
  1) height="100%" ;;
  2) height="50%" ;;
  *) height="33.33333%" ;;
esac
for id in "${ids[@]}"; do
  niri msg action set-window-height --id "$id" "$height" >/dev/null 2>&1 || true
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
