# VyseTV — streaming/media app (self-updating AppImage in ~/Applications).
#
# The AppImage lives in the user's home so its built-in updater can replace it.
# appimage-run provides the FHS environment it needs; libepoxy/libva are extra
# runtime libs required by its GTK/WebKit UI.
#
# Launched through a small LD_PRELOAD shim (vyse-tv/preload.c):
#   - forces Flutter's Skia renderer instead of Impeller, which on NVIDIA +
#     Wayland stalls the UI thread for seconds after startup;
#   - exits via _exit() so the NVIDIA EGL exit handler (upstream issue #10)
#     does not segfault and dump a huge core whenever the app closes.
{ pkgs, ... }:
let
  appimage-run = pkgs.appimage-run.override {
    extraPkgs =
      pkgs: with pkgs; [
        libepoxy
        libva
      ];
  };

  preload = pkgs.stdenv.mkDerivation {
    pname = "vyse-tv-preload";
    version = "1";
    dontUnpack = true;
    buildPhase = ''
      runHook preBuild
      $CC -shared -fPIC -O2 -Wall -Wextra -o libvyse-tv-preload.so ${./vyse-tv/preload.c} -ldl
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm755 libvyse-tv-preload.so $out/lib/libvyse-tv-preload.so
      runHook postInstall
    '';
  };

  vyse-tv = pkgs.writeShellScriptBin "vyse-tv" ''
    export LD_PRELOAD="${preload}/lib/libvyse-tv-preload.so''${LD_PRELOAD:+:$LD_PRELOAD}"
    exec ${appimage-run}/bin/appimage-run /home/yhattori/Applications/VyseTV-x86_64.AppImage "$@"
  '';

  waitForKeyring = import ../scripts/wait-for-keyring.nix { inherit pkgs; };

  # Called from mediacenter's niri host.kdl spawn-at-startup. Wait for DMS to
  # unlock the session/keyring so VyseTV doesn't pop its own gcr prompt, and
  # skip launching if a window is already open.
  vyse-tv-autostart = pkgs.writeShellApplication {
    name = "vyse-tv-autostart";
    runtimeInputs = with pkgs; [
      coreutils
      jq
      niri
      systemd
      waitForKeyring
    ];
    text = ''
      wait-for-keyring 300

      windows="$(niri msg --json windows)"
      if jq -e 'any(.[]; (.app_id // "") == "com.vyse.vyse_tv")' <<<"$windows" >/dev/null 2>&1; then
        exit 0
      fi

      # Detach like messages.sh; pass the session env explicitly because
      # spawn-at-startup can run before systemd has imported it.
      systemd-run --user --collect --quiet \
        --setenv=WAYLAND_DISPLAY="''${WAYLAND_DISPLAY:-}" \
        --setenv=DISPLAY="''${DISPLAY:-}" \
        --setenv=XDG_CURRENT_DESKTOP="''${XDG_CURRENT_DESKTOP:-niri}" \
        --setenv=PATH="$PATH" \
        -- ${vyse-tv}/bin/vyse-tv >/dev/null 2>&1 ||
        niri msg action spawn -- ${vyse-tv}/bin/vyse-tv >/dev/null 2>&1 || true
    '';
  };
in
{
  home.packages = [
    appimage-run
    vyse-tv
    vyse-tv-autostart
  ];

  xdg.desktopEntries.vyse-tv = {
    name = "VyseTV";
    comment = "Movies, TV shows, anime and live TV";
    exec = "${vyse-tv}/bin/vyse-tv %U";
    icon = "vyse-tv";
    terminal = false;
    categories = [
      "AudioVideo"
      "Video"
      "Player"
    ];
    startupNotify = true;
  };
}
