# juhradial-mx — per-user radial-menu overlay + ydotool daemon.
#
# The NixOS module (nixos/shared/programs/juhradial-mx.nix) provides the
# juhradiald HID++/evdev daemon and udev rules. The Python/PyQt6 overlay is a
# separate process that subscribes to the daemon's D-Bus MenuRequested signal;
# on niri it uses the GTK4 layer-shell host (gtk4-layer-shell) so the ring is
# placed at the pointer as a proper layer-shell surface.
#
# We wrap the overlay ourselves instead of using the packaged juhradial-mx
# launcher: the launcher also starts/kills juhradiald, which fights the
# systemd-managed daemon.
#
# JuhRadial's config stays declarative like the other apps: `juhradial-pull`
# (shell/zsh/functions.nix) copies the live config into ./juhradial/config.json
# before every `uphm`, and the activation writes it back as a real writable
# file (JuhRadial rewrites it at runtime). Split overrides are merged on top so
# OpenLogi keeps owning everything except the radial menu.
{ pkgs, lib, inputs, ... }:
let
  juhradial = pkgs.juhradial-mx-patched;

  liveConfig = builtins.fromJSON (builtins.readFile ./juhradial/config.json);

  # Keep OpenLogi as the owner of gesture button, haptics, thumbwheel and
  # startup; JuhRadial only serves the radial menu on the Haptic Sense Panel.
  mergedConfig = liveConfig // {
    buttons = (liveConfig.buttons or {}) // {
      gesture = "none";
      custom = builtins.removeAttrs (liveConfig.buttons.custom or {}) [ "gesture" ];
    };
    haptics = (liveConfig.haptics or {}) // {
      enabled = false;
      intensity = 0;
      level = null;
      panel_force = null;
    };
    thumbwheel = (liveConfig.thumbwheel or {}) // {
      mode = "off";
      invert = false;
    };
    app = (liveConfig.app or {}) // {
      start_at_login = false;
    };
  };

  gtkRuntimeLibs = with pkgs; [
    glib
    gtk4
    libadwaita
    gtk4-layer-shell
    (lib.getLib pango)
    gdk-pixbuf
    graphene
    gobject-introspection
    harfbuzz
  ];

  pythonEnv = pkgs.python3.withPackages (ps: with ps; [
    pyqt6
    pygobject3
    pycairo
  ]);

  typelibPath = lib.makeSearchPath "lib/girepository-1.0" gtkRuntimeLibs;
  qtPluginPath = lib.makeSearchPath "lib/qt-6/plugins" [
    pkgs.qt6.qtbase
    pkgs.qt6.qtsvg
    pkgs.qt6.qtwayland
  ];

  juhradial-overlay = pkgs.writeShellApplication {
    name = "juhradial-overlay";
    runtimeInputs = [ pythonEnv ];
    text = ''
      export GDK_BACKEND="''${GDK_BACKEND:-wayland}"
      export LD_LIBRARY_PATH="${lib.makeLibraryPath [ pkgs.gtk4-layer-shell ]}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      export GI_TYPELIB_PATH="${typelibPath}"
      export QT_PLUGIN_PATH="${qtPluginPath}"
      export PYTHONPATH="${juhradial}/share/juhradial''${PYTHONPATH:+:$PYTHONPATH}"
      exec python3 ${juhradial}/share/juhradial/juhradial-overlay.py
    '';
  };

  # Launch a command and then focus its niri window by app_id. Existing
  # single-instance apps (Spotify, Discord, T3, Zen) don't raise themselves on
  # niri when re-launched from the radial menu, so the newly focused target
  # would otherwise stay behind.
  juhradial-launch = pkgs.writeShellApplication {
    name = "juhradial-launch";
    runtimeInputs = [ pkgs.systemd pkgs.niri pkgs.jq pkgs.coreutils ];
    text = ''
      app_id="$1"
      shift
      # Run in a transient user service, not as a child of the overlay
      # service: apps sandboxed with bwrap use --die-with-parent, and any app
      # would otherwise be killed when the overlay restarts (cgroup teardown).
      systemd-run --user --collect --quiet -- "$@" >/dev/null 2>&1 || true
      sleep 0.25
      for _ in $(seq 1 60); do
        id="$(niri msg --json windows 2>/dev/null | jq -r --arg app "$app_id" '
          [.[] | select((.app_id // "") == $app)] | sort_by(.id) | last | .id // empty
        ' 2>/dev/null || true)"
        if [ -n "$id" ]; then
          niri msg action focus-window --id "$id" >/dev/null 2>&1 || true
          exit 0
        fi
        sleep 0.1
      done
    '';
  };
in
{
  home.packages = [ juhradial-launch ];

  systemd.user.services.juhradial-overlay = {
    Unit = {
      Description = "JuhRadial MX radial menu overlay";
      After = [ "graphical-session.target" "juhradialmx-daemon.service" ];
      PartOf = [ "graphical-session.target" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${juhradial-overlay}/bin/juhradial-overlay";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  # Shortcut/action injection on Wayland goes through ydotool's uinput daemon.
  systemd.user.services.ydotoold = {
    Unit = {
      Description = "ydotool virtual input daemon";
      PartOf = [ "graphical-session.target" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.ydotool}/bin/ydotoold";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  home.activation.juhradial-config = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      ${pkgs.writeText "juhradial-config.json" (builtins.toJSON mergedConfig)} \
      "$HOME/.config/juhradial/config.json"
  '';

  # Cached app icons referenced by the radial slices (absolute paths in the
  # config, since JuhRadial stores picked application icons that way).
  home.file = {
    ".config/juhradial/icons/t3code.png".source = ./juhradial/icons/t3code.png;
    ".config/juhradial/icons/discord.png".source = ./juhradial/icons/discord.png;
    ".config/juhradial/icons/zen.png".source = ./juhradial/icons/zen.png;
    ".config/juhradial/icons/spotify.png".source = ./juhradial/icons/spotify.png;
    ".config/juhradial/icons/notes.svg".source = ./juhradial/icons/notes.svg;
    ".config/juhradial/icons/sleep.svg".source = ./juhradial/icons/sleep.svg;
  };
}
