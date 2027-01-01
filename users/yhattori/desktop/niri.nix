# niri — the compositor (home-manager side).
#
# Plain config.kdl (nixpkgs' niri). DMS handles the shell layer; this file owns
# niri itself: input, layout, window rules, keybinds, and the monitor scripts.
{ constants, pkgs, ... }:
let
  # Framework13 has a laptop panel + two specific Dell monitors and picks them
  # by description; other hosts use logical-output order.
  monitorAction =
    if constants.host.features.egpu or false then
      ./niri/monitor_action.sh
    else
      ./niri/monitor_action_generic.sh;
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

  waitForKeyring = import ../scripts/wait-for-keyring.nix { inherit pkgs; };

  # Opens Discord, Beeper and Nimbra on the vertical monitor's "messages"
  # workspace and stacks them into a single full-width column of equal thirds.
  # Runs at niri startup, and on demand from DMS search / its niri keybind /
  # the JuhRadial macro.
  messages = pkgs.writeShellApplication {
    name = "messages";
    runtimeInputs = with pkgs; [
      niri
      jq
      coreutils
      systemd
      util-linux
      waitForKeyring
    ];
    text = builtins.readFile ./niri/messages.sh;
  };

  # 75%-width side-by-side layouts for the two main-monitor workspaces:
  # `default` (T3 Code | Zen) and `gaming` (Steam | Spotify).
  rowLayout = pkgs.writeShellApplication {
    name = "row-layout";
    runtimeInputs = with pkgs; [
      niri
      jq
      coreutils
      systemd
      util-linux
    ];
    text = builtins.readFile ./niri/row-layout.sh;
  };

  defaultLayout = pkgs.writeShellApplication {
    name = "default";
    text = ''
      exec ${rowLayout}/bin/row-layout default "$@"
    '';
  };

  gamingLayout = pkgs.writeShellApplication {
    name = "gaming";
    text = ''
      exec ${rowLayout}/bin/row-layout gaming "$@"
    '';
  };
in
{
  home.packages = [
    pkgs.xprop
    niriFullscreenInhibit
    messages
    defaultLayout
    gamingLayout
    pkgs.mission-center
    pkgs.nwg-drawer
  ];

  # btop is a terminal app (Terminal=true), which the DMS launcher can't spawn
  # on its own. Override its .desktop entry to launch inside Ghostty instead.
  # ~/.local/share/applications takes precedence over the nix-profile one.
  home.file.".local/share/applications/btop.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=btop++
    Comment=Resource monitor
    Icon=btop
    Exec=ghostty -e btop
    Terminal=false
    Categories=System;Monitor;
  '';

  # DMS search entry for the Messages layout helper.
  home.file.".local/share/applications/messages.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Messages
    Comment=Open Discord, Beeper and Nimbra stacked on the vertical monitor
    Icon=internet-chat
    Exec=messages
    Terminal=false
    StartupNotify=false
    Categories=Utility;
    Keywords=messages;vertical;monitor;layout;arrange;reset;discord;beeper;nimbra;social;chat;mail;inbox;
  '';

  # DMS search entries for the main-monitor row layouts.
  home.file.".local/share/applications/default.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Default
    Comment=Open T3 Code and Zen Browser side by side on the main monitor
    Icon=view-dual
    Exec=default
    Terminal=false
    StartupNotify=false
    Categories=Utility;
    Keywords=default;main;monitor;layout;arrange;t3;code;zen;browser;
  '';

  home.file.".local/share/applications/gaming.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Gaming
    Comment=Open Steam and Spotify side by side on the main monitor
    Icon=applications-games
    Exec=gaming
    Terminal=false
    StartupNotify=false
    Categories=Utility;
    Keywords=gaming;main;monitor;layout;arrange;steam;spotify;music;
  '';

  # nwg-drawer styling — matches the DMS "Oxeo Deep" theme (auto-loaded from
  # ~/.config/nwg-drawer/drawer.css).
  home.file.".config/nwg-drawer/drawer.css".source = ./nwg-drawer/drawer.css;

  xdg.configFile = {
    # Beeper and Nimbra write XDG autostart entries that launch them as soon as
    # graphical-session.target starts — before DMS unlocks the keyring. Hide
    # them; `messages --startup` launches them after wait-for-keyring instead.
    "autostart/beeper.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Beeper
      Hidden=true
    '';
    "autostart/nimbra.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Nimbra
      Hidden=true
    '';
    "autostart/com.riangle.nimbra.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Nimbra
      Hidden=true
    '';
    "niri/config.kdl".source = ./niri/config.kdl;
    # Gapless layout override, included after DMS's dms/layout.kdl.
    "niri/gapless.kdl".source = ./niri/gapless.kdl;
    # Smaller Alt-Tab preview override, included after DMS's alttab/colors.
    "niri/recent-windows.kdl".source = ./niri/recent-windows.kdl;
    # Pointer overrides, included after DMS's generated files (see the file).
    "niri/pointer.kdl".source = ./niri/pointer.kdl;
    # toggle_center.sh rewrites this at runtime; force reclaims it on rebuild.
    "niri/centering.kdl" = {
      source = ./niri/centering.kdl;
      force = true;
    };
    "niri/toggle_center.sh" = {
      source = ./niri/toggle_center.sh;
      executable = true;
    };
    "niri/monitor_action.sh" = {
      source = monitorAction;
      executable = true;
    };
    "niri/move_column.sh" = {
      source = ./niri/move_column.sh;
      executable = true;
    };
  };
}
