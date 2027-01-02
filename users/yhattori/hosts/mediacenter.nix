# mediacenter — host-specific home-manager additions.
#
# Everything shared (shell, CLI, editors, dev, AI, apps, theme, desktop,
# scripts, services) comes from users/yhattori/default.nix. Local AI
# (ollama/whisper) and Framework/eGPU hardware bits are excluded via
# constants.hosts.mediacenter.features.
{ constants, lib, pkgs, ... }:
let
  settings = import ../lib/settings.nix { inherit constants lib; };

  # input-remapper runs as a system daemon, but it learns which user config dir
  # to use only when a user-session client tells it. Run at login, wait for the
  # daemon, then point it at ~/.config/input-remapper-2 and autoload presets for
  # the controller if it is already connected.
  inputRemapperAutoload = pkgs.writeShellScript "input-remapper-autoload" ''
    set -eu
    control=${pkgs.input-remapper}/bin/input-remapper-control
    for _ in $(${pkgs.coreutils}/bin/seq 1 30); do
      if "$control" --command hello >/dev/null 2>&1; then
        break
      fi
      ${pkgs.coreutils}/bin/sleep 1
    done
    exec "$control" --command autoload
  '';

  # Steam launches games through a persistent "reaper SteamLaunch AppId=..."
  # helper. While one is alive, suppress the controller-as-mouse injection so
  # games get the full controller (right stick, A/B, LB/RB and rumble) and the
  # pointer doesn't move on stick input. When the last game exits, autoload the
  # desktop preset again. While gaming, also actively stop injection if it gets
  # (re)started (e.g. by the udev rule when the controller reconnects).
  steamMouseGuard = pkgs.writeShellApplication {
    name = "steam-mouse-guard";
    runtimeInputs = with pkgs; [
      coreutils
      input-remapper
      procps
      systemd
    ];
    text = ''
      control=${pkgs.input-remapper}/bin/input-remapper-control
      group="Microsoft Xbox Controller"
      dbus_call=(busctl --system call inputremapper.Control /inputremapper/Control inputremapper.Control)
      stop_injecting=("''${dbus_call[@]}" stop_injecting s "$group")

      while ! "$control" --command hello >/dev/null 2>&1; do
        sleep 1
      done

      gaming=0
      while :; do
        if pgrep -f 'reaper SteamLaunch AppId=' >/dev/null 2>&1; then
          gaming=1
          state="$("''${dbus_call[@]}" get_state s "$group" 2>/dev/null || true)"
          if [[ "$state" == *RUNNING* || "$state" == *STARTING* ]]; then
            "''${stop_injecting[@]}" >/dev/null 2>&1 || true
          fi
        elif [[ "$gaming" -eq 1 ]]; then
          gaming=0
          "$control" --command autoload >/dev/null 2>&1 || true
        fi
        sleep 1
      done
    '';
  };
in
{
  # Samsung TV output config, included by config.kdl via the optional
  # `host.kdl` include. Matched by make/model/serial rather than connector so
  # it still applies if the TV moves between HDMI and DisplayPort.
  xdg.configFile."niri/host.kdl".text = ''
    // GTX 1080 Ti (NVIDIA proprietary driver): the hardware cursor plane
    // can come up corrupted right after boot, drawing a gray square that
    // follows the pointer until the cursor shape changes. Render the cursor
    // with the rest of the frame instead (niri's documented workaround for
    // driver cursor-plane bugs).
    debug {
        disable-cursor-plane
    }

    output "Samsung Electric Company SAMSUNG 0x01000E00" {
        // 4K at the highest refresh rate the display reports (currently 4K@60
        // over DisplayPort; niri picks the highest rate automatically).
        mode "3840x2160"
        scale 2.75
    }

    // Open VyseTV automatically once the session is unlocked, fullscreen.
    spawn-at-startup "vyse-tv-autostart"

    window-rule {
        match app-id=r#"^com\.vyse\.vyse_tv$"#
        open-fullscreen true
    }
  '';

  # input-remapper preset (Xbox controller -> virtual mouse). Written as real
  # writable files from the repo copy so changes made in the GUI can be pulled
  # back by settings-pull (see users/yhattori/scripts/bin/settings-pull).
  home.activation.input-remapper-config = lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" "settingsPull" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      "${settings.path "input-remapper" "services/input-remapper/config.json"}" \
      "$HOME/.config/input-remapper-2/config.json"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      "${settings.path "input-remapper" "services/input-remapper/mouse.json"}" \
      "$HOME/.config/input-remapper-2/presets/Microsoft Xbox Controller/mouse.json"
  '';

  systemd.user.services.input-remapper-autoload = {
    Unit = {
      Description = "Autoload input-remapper presets for the Xbox controller";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart = "${inputRemapperAutoload}";
    };
  };

  systemd.user.services.steam-mouse-guard = {
    Unit = {
      Description = "Disable controller-as-mouse while a Steam game is running";
      After = [ "graphical-session.target" "input-remapper-autoload.service" ];
      PartOf = [ "graphical-session.target" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };

    Service = {
      Type = "simple";
      ExecStart = "${lib.getExe steamMouseGuard}";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };
}
