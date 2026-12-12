# niri — the compositor (home-manager side).
#
# Plain config.kdl (nixpkgs' niri). DMS handles the shell layer; this file owns
# niri itself: input, layout, window rules, keybinds, and the monitor scripts.
{ pkgs, ... }:
let
  # Watches for a fullscreen X11 (Xwayland) window and toggles niri's
  # keyboard-shortcuts-inhibit so game keybinds (e.g. Ctrl+Space) pass through
  # to the game instead of triggering the compositor/DMS launcher. Launched by
  # `spawn-at-startup` in config.kdl so it inherits niri's DISPLAY/WAYLAND env.
  niriFullscreenInhibit = pkgs.writeShellScriptBin "niri-fullscreen-inhibit" ''
    set -euo pipefail

    # Our tracked inhibit state ("off" = not inhibited). The toggle action is
    # blind, so we track it ourselves; this assumes we're the only thing toggling
    # it (the manual Mod+Escape bind can desync us — a harmless edge case).
    state="off"

    while true; do
      fullscreen=0
      # _NET_ACTIVE_WINDOW on the Xwayland root gives the focused X11 window id.
      active="$(xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | grep -o '0x[0-9a-fA-F]*' | head -1 || true)"
      if [ -n "$active" ] && [ "$active" != "0x0" ]; then
        if xprop -id "$active" _NET_WM_STATE 2>/dev/null | grep -q '_NET_WM_STATE_FULLSCREEN'; then
          fullscreen=1
        fi
      fi

      if [ "$fullscreen" = "1" ] && [ "$state" = "off" ]; then
        niri msg action toggle-keyboard-shortcuts-inhibit
        state="on"
      elif [ "$fullscreen" = "0" ] && [ "$state" = "on" ]; then
        niri msg action toggle-keyboard-shortcuts-inhibit
        state="off"
      fi

      sleep 0.5
    done
  '';
in
{
  home.packages = [ pkgs.xorg.xprop niriFullscreenInhibit pkgs.mission-center ];

  # btop is a terminal app (Terminal=true), which the DMS launcher can't spawn
  # on its own. Override its .desktop entry to launch inside Ghostty instead.
  # ~/.local/share/applications takes precedence over the nix-profile one.
  home.file.".local/share/applications/btop.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=btop++
    Comment=Resource monitor
    Exec=ghostty -e btop
    Terminal=false
    Categories=System;Monitor;
  '';

  xdg.configFile = {
    "niri/config.kdl".source = ./niri/config.kdl;
    # Pointer overrides, included after DMS's generated files (see the file).
    "niri/pointer.kdl".source = ./niri/pointer.kdl;
    # toggle_center.sh rewrites this at runtime; force reclaims it on rebuild.
    "niri/centering.kdl" = {
      source = ./niri/centering.kdl;
      force = true;
    };
    # Written by the login profile (see shell/zsh/profile.nix) to pin niri's
    # render GPU to the eGPU when an enclosure is present. Declared so the
    # include above never points at a missing file; force keeps the empty
    # default authoritative until the next login regenerates it.
    "niri/render-gpu.kdl" = {
      text = "";
      force = true;
    };
    "niri/toggle_center.sh" = {
      source = ./niri/toggle_center.sh;
      executable = true;
    };
    "niri/monitor_action.sh" = {
      source = ./niri/monitor_action.sh;
      executable = true;
    };
    "niri/move_column.sh" = {
      source = ./niri/move_column.sh;
      executable = true;
    };
  };
}
