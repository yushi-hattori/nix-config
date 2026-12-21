# niri — the compositor (home-manager side).
#
# Plain config.kdl (nixpkgs' niri). DMS handles the shell layer; this file owns
# niri itself: input, layout, window rules, keybinds, and the monitor scripts.
{ pkgs, ... }:
let
  # Watches for a fullscreen X11 (Xwayland) window and blanks DMS's generated
  # binds (launcher Ctrl+Space, etc.) so game keybinds pass through to the game.
  #
  # niri has no "disable this bind" IPC, and toggle-keyboard-shortcuts-inhibit
  # only affects apps that request the inhibit protocol (VMs/remote desktop) —
  # not games. So we rewrite dms/binds.kdl and `load-config-file`. This only
  # changes *binds* (not outputs), so per niri's source it does NOT trigger
  # output reconfiguration; the reload is safe for a running game. Launched by
  # `spawn-at-startup` in config.kdl so it inherits niri's DISPLAY/WAYLAND env.
  niriFullscreenInhibit = pkgs.writeShellScriptBin "niri-fullscreen-inhibit" ''
    set -euo pipefail

    binds_file="$HOME/.config/niri/dms/binds.kdl"
    backup="$binds_file.fsh-inhibit"

    # Recover from a previous interrupted run (never leave binds blanked behind).
    if [ -f "$backup" ]; then
      cp "$backup" "$binds_file"
      rm -f "$backup"
    fi

    state="off"  # "off" = DMS binds active; "on" = blanked for a fullscreen game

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
        if [ -s "$binds_file" ]; then
          cp "$binds_file" "$backup"
          : > "$binds_file"
          niri msg action load-config-file || true
        fi
        state="on"
      elif [ "$fullscreen" = "0" ] && [ "$state" = "on" ]; then
        if [ -f "$backup" ]; then
          cp "$backup" "$binds_file"
          rm -f "$backup"
          niri msg action load-config-file || true
        fi
        state="off"
      fi

      sleep 0.5
    done
  '';
in
{
  home.packages = [ pkgs.xprop niriFullscreenInhibit pkgs.mission-center pkgs.nwg-drawer ];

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

  # nwg-drawer styling — matches the DMS "Oxeo Deep" theme (auto-loaded from
  # ~/.config/nwg-drawer/drawer.css).
  home.file.".config/nwg-drawer/drawer.css".source = ./nwg-drawer/drawer.css;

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
