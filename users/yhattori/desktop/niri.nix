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

  # Regenerate ~/.config/niri/render-gpu.kdl from the GPUs currently present.
  # If the eGPU (RX 9070 XT, PCI 0x7550) has a DRM render node, pin niri's
  # render-drm-device to it (avoids iGPU->eGPU cross-GPU copies: ~250 vs ~140
  # FPS). Otherwise leave the include empty so niri renders on the iGPU.
  niriRenderGpu = pkgs.writeShellScriptBin "niri-render-gpu" ''
    set -uo pipefail

    marker=/run/niri-egpu/unhealthy

    # Set by the systemd-sleep resume hook when the eGPU failed to come back
    # after s2idle. Cleared only when udev sees amdgpu bind the eGPU again
    # (replug/power-cycle) or on reboot (/run is tmpfs).
    egpu_quarantined() {
      local mb="" cb=""
      [ -e "$marker" ] || return 1
      while IFS='=' read -r key val; do
        if [ "$key" = "boot_id" ]; then
          mb="$val"
        fi
      done < "$marker"
      cb="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
      if [ -n "$mb" ] && [ -n "$cb" ] && [ "$mb" != "$cb" ]; then
        return 1
      fi
      return 0
    }

    egpu_render_node_path() {
      local devfile dir dev
      egpu_quarantined && return 1
      for devfile in /sys/bus/pci/devices/*/device; do
        [ -r "$devfile" ] || continue
        dir="$(dirname "$devfile")"
        [ "$(cat "$dir/vendor" 2>/dev/null)" = "0x1002" ] || continue
        [ "$(cat "$devfile" 2>/dev/null)" = "0x7550" ] || continue
        dev="$(basename "$dir")"
        if [ -e "/dev/dri/by-path/pci-''${dev}-render" ]; then
          printf '%s\n' "/dev/dri/by-path/pci-''${dev}-render"
          return 0
        fi
      done
      return 1
    }

    if [ "''${1:-}" = "--login" ]; then
      # Cold boot: wait briefly for the eGPU to enumerate. Poll for a
      # Thunderbolt/USB4 device for a few seconds so slow bus enumeration isn't
      # mistaken for a mobile boot. A quarantined eGPU must not add this delay.
      waited=0
      while [ "$waited" -lt 10 ]; do
        egpu_quarantined && break
        egpu_render_node_path >/dev/null && break
        if ! ls /sys/bus/thunderbolt/devices/ 2>/dev/null | grep -qE '^[01]-[1-9]'; then
          [ "$waited" -ge 3 ] && break
        fi
        sleep 1
        waited=$((waited + 1))
      done
    fi

    render_gpu="$HOME/.config/niri/render-gpu.kdl"
    dir="$(dirname "$render_gpu")"
    mkdir -p "$dir"
    # home-manager used to symlink this into the read-only nix store; replace
    # the symlink with a real file we can rewrite.
    if [ -L "$render_gpu" ]; then
      rm -f "$render_gpu"
    fi

    tmp="$(mktemp "$dir/.render-gpu.kdl.XXXXXX")" || exit 1
    if egpu="$(egpu_render_node_path)"; then
      printf 'debug {\n    render-drm-device "%s"\n}\n' "$egpu" > "$tmp"
    fi
    mv -f "$tmp" "$render_gpu"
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

  # On eGPU hot-unplug, niri loses its primary render device. niri only reads
  # render-drm-device at startup and cannot re-select a primary GPU at runtime
  # (it destroys the primary renderer and leaves primary_render_node pointing
  # at the removed node), so relaunch the session onto the iGPU via the login
  # relaunch loop. Also keeps render-gpu.kdl in sync on plug/unplug.
  niriEgpuHotplugWatch = pkgs.writeShellScriptBin "niri-egpu-hotplug-watch" ''
    set -uo pipefail

    render_gpu_helper="${niriRenderGpu}/bin/niri-render-gpu"
    marker=/run/niri-egpu/unhealthy

    egpu_quarantined() {
      local mb="" cb=""
      [ -e "$marker" ] || return 1
      while IFS='=' read -r key val; do
        if [ "$key" = "boot_id" ]; then
          mb="$val"
        fi
      done < "$marker"
      cb="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
      if [ -n "$mb" ] && [ -n "$cb" ] && [ "$mb" != "$cb" ]; then
        return 1
      fi
      return 0
    }

    egpu_present() {
      local devfile dir
      for devfile in /sys/class/drm/renderD*/device/device; do
        [ -r "$devfile" ] || continue
        dir="$(dirname "$devfile")"
        [ "$(cat "$dir/vendor" 2>/dev/null)" = "0x1002" ] || continue
        [ "$(cat "$devfile" 2>/dev/null)" = "0x7550" ] && return 0
      done
      return 1
    }

    egpu_usable() {
      egpu_quarantined && return 1
      egpu_present
    }

    niri_main_pid() {
      local pid
      pid="$(timeout 3 systemctl --user show -p MainPID --value niri.service 2>/dev/null || true)"
      if [ -n "$pid" ] && [ "$pid" != "0" ]; then
        printf '%s\n' "$pid"
        return 0
      fi
      return 1
    }

    # Cache the render node path niri logged for its current MainPID (the log
    # line only appears once per niri start; re-query until journald has it).
    cached_pid=""
    cached_path=""
    update_render_path() {
      local pid="$1" path
      if [ "$pid" = "$cached_pid" ] && [ -n "$cached_path" ]; then
        return
      fi
      path="$(timeout 5 journalctl --user -b -u niri _PID="$pid" --no-pager 2>/dev/null \
        | grep -o 'using as the render node: "/dev/dri/[^"]*"' \
        | tail -1 | sed 's#.*"\(/dev/dri/[^"]*\)".*#\1#')"
      cached_pid="$pid"
      cached_path="$path"
    }

    # Echo niri's current render node device id, "gone" if its render node is
    # no longer in sysfs, or nothing when we don't know yet.
    niri_render_dev() {
      local node dev
      [ -n "$cached_path" ] || return 0
      node="$(basename "$(readlink -f "$cached_path" 2>/dev/null || echo "$cached_path")")"
      dev="$(cat "/sys/class/drm/$node/device/device" 2>/dev/null || true)"
      if [ -n "$dev" ]; then
        printf '%s\n' "$dev"
      else
        printf 'gone\n'
      fi
    }

    restart_niri() {
      local pid="$1" reason="''${2:-}" sock i
      : > "$XDG_RUNTIME_DIR/niri-planned-restart" || true

      if [ "$reason" = "render-node-unusable" ]; then
        # niri's primary render GPU is already gone or unhealthy. Its normal
        # shutdown path can block in GPU tear-down (hw_done/flip_done timed out)
        # and linger past SIGKILL, leaving the login loop stuck on a blank
        # screen. Skip graceful quit and SIGKILL immediately.
        timeout 3 systemctl --user kill -s KILL niri.service >/dev/null 2>&1 || true
        return 0
      fi

      for sock in "$XDG_RUNTIME_DIR"/niri.*."$pid".sock; do
        if [ -S "$sock" ]; then
          NIRI_SOCKET="$sock" timeout 5 niri msg action quit --skip-confirmation >/dev/null 2>&1 || true
          break
        fi
      done
      # Verify niri actually exited; escalate to stop/kill if it's wedged.
      niri_exited() {
        timeout 3 systemctl --user is-active --quiet niri.service
        [ $? -eq 3 ]
      }
      for i in 1 2 3 4 5 6 7 8 9 10; do
        niri_exited && return 0
        sleep 0.3
      done
      timeout 3 systemctl --user stop --no-block niri.service >/dev/null 2>&1 || true
      for i in 1 2 3 4 5 6 7 8 9 10; do
        niri_exited && return 0
        sleep 0.3
      done
      timeout 3 systemctl --user kill -s KILL niri.service >/dev/null 2>&1 || true
    }

    # Refresh the pin file at startup in case it was reset or the eGPU was
    # already unplugged before this watcher started.
    "$render_gpu_helper" || true

    prev=""
    last_attempt_pid=""
    last_attempt_time=0

    while true; do
      if egpu_usable; then
        cur="egpu"
      elif egpu_present; then
        # Present but quarantined after a failed resume; keep rendering on iGPU.
        cur="unhealthy"
      else
        cur="igpu"
      fi
      need_restart=""
      pid="$(niri_main_pid)" || true

      if [ "$cur" != "$prev" ]; then
        if [ -n "$prev" ]; then
          echo "niri-egpu-hotplug: GPU state changed ($prev -> $cur), refreshing render-gpu.kdl"
          "$render_gpu_helper" || true
          if [ "$cur" = "egpu" ] && [ "$prev" != "egpu" ]; then
            # eGPU hot-plugged, or recovered/re-probed after quarantine, while
            # niri is still rendering on the iGPU; relaunch so the new session
            # starts with the pinned eGPU.
            need_restart="egpu-hotplug"
          fi
        fi
        prev="$cur"
      fi

      if [ -n "$pid" ]; then
        update_render_path "$pid"
        dev="$(niri_render_dev)"
        if [ -n "$need_restart" ]; then
          # Don't restart if niri is already rendering on the eGPU.
          [ "$dev" = "0x7550" ] && need_restart=""
        elif [ -n "$dev" ] && { [ "$dev" = "gone" ] || { [ "$cur" != "egpu" ] && [ "$dev" != "0x150e" ]; }; }; then
          # Level-triggered health check: niri's logged render node must still
          # exist (and, when the eGPU is absent or quarantined, must be the
          # iGPU 0x150e). If not, relaunch the session onto the iGPU.
          need_restart="render-node-unusable"
        fi

        if [ -n "$need_restart" ]; then
          now="$(date +%s)"
          if [ "$pid" != "$last_attempt_pid" ] || [ $((now - last_attempt_time)) -ge 10 ]; then
            echo "niri-egpu-hotplug: relaunching session ($need_restart) for pid $pid (dev=$dev)"
            last_attempt_pid="$pid"
            last_attempt_time="$now"
            restart_niri "$pid" "$need_restart"
          fi
        fi
      fi

      sleep 2
    done
  '';
in
{
  home.packages = [
    pkgs.xprop
    niriFullscreenInhibit
    niriRenderGpu
    niriEgpuHotplugWatch
    messages
    defaultLayout
    gamingLayout
    pkgs.mission-center
    pkgs.nwg-drawer
  ];

  systemd.user.services.niri-egpu-hotplug = {
    Unit = {
      Description = "Fall back to the iGPU when the eGPU is unplugged or unhealthy";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${niriEgpuHotplugWatch}/bin/niri-egpu-hotplug-watch";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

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
      source = ./niri/monitor_action.sh;
      executable = true;
    };
    "niri/move_column.sh" = {
      source = ./niri/move_column.sh;
      executable = true;
    };
  };
}
