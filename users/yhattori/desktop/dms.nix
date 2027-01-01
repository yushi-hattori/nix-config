# DankMaterialShell — the desktop shell (home-manager side).
#
# Enables DMS as a user service (systemd). DMS's lock screen is the login gate.
#
# DMS's settings.json is kept declarative: `dms-pull` (shell/zsh/functions.nix)
# copies the live file into this host's settings store before every rebuild
# (see lib/settings.nix / settings.shared), and the activation below writes it
# back out as a real (writable) file at activation time (using the
# freshly-pulled repo copy, not a build-time snapshot). We can't use a
# home-manager symlink here because DMS needs to write to it at runtime.
#
# Power/lock settings are overlaid on top of the pulled settings so they survive
# the live->repo round-trip (DMS only writes them when changed in its UI, and
# its defaults are lock-before-suspend=false and never suspend).
{
  inputs,
  constants,
  pkgs,
  lib,
  ...
}:
let
  settings = import ../lib/settings.nix { inherit constants lib; };

  overrides = {
    lockBeforeSuspend = true;
    # Blanking the panel on lock was making every boot go straight to a dark
    # screen (it fires on the startup lock too, not just lid-close). Force it
    # off; the suspend itself blanks the panel, so this extra blank isn't needed.
    lockScreenPowerOffMonitorsOnLock = false;
    acSuspendTimeout = 900; # seconds; 15 min (old hypridle idle timeout)
    batterySuspendTimeout = 900;

    # Power-menu actions run on a single click instead of hold-to-confirm.
    # (lock/restart are already immediate regardless; this makes suspend,
    # reboot, poweroff, etc. fire without holding.)
    powerActionConfirm = false;
  };

  # Host-specific adjustments applied after the shared live-pulled settings.
  # Non-eGPU/desktop hosts have no fingerprint reader, battery, GPU-status
  # plugin, or framework13 Windows boot entry.
  isFramework = constants.host.features.egpu or false;
  hostJq = ''
    if ${if isFramework then "true" else "false"} then
      .
    else
      .enableFprint = false
      | .powerMenuBootEntries = []
      | .barConfigs |= map(
          .rightWidgets |= map(
            select(
              if type == "object" then
                ((.id // "") != "gpuStatus" and (.id // "") != "battery")
              else
                . != "battery"
              end
            )
          )
        )
    end
  '';
in
{
  imports = [ inputs.dms.homeModules.dank-material-shell ];

  programs.dank-material-shell = {
    enable = true;

    # The shell runs as a user service (systemd). Defaults to false, so opt in.
    systemd.enable = true;

    # Disable optional integrations (they pull in extra deps we don't use):
    enableCalendarEvents = false; # khal (also has a broken sandbox man build)
    enableVPN = false;
    enableAudioWavelength = false; # cava
    enableSystemMonitoring = false; # dgop
  };

  home.activation.dms-settings = lib.hm.dag.entryAfter [ "writeBoundary" "settingsPull" ] ''
    dms_tmp="$(${pkgs.coreutils}/bin/mktemp)"
    ${pkgs.jq}/bin/jq --argjson overrides '${builtins.toJSON overrides}' \
      '. + $overrides | ${hostJq}' \
      "${settings.path "dms" "desktop/dms/settings.json"}" > "$dms_tmp"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 "$dms_tmp" "$HOME/.config/dms/settings.json"
    ${pkgs.coreutils}/bin/rm -f "$dms_tmp"
  '';

  # Bar button that opens nwg-drawer (the categorized app grid), plus the
  # GPU status widget on the framework13 eGPU host (it is AMD/eGPU specific).
  home.file = {
    ".config/dms/plugins/drawerLauncher/plugin.json".source = ./dms/plugins/drawerLauncher/plugin.json;
    ".config/dms/plugins/drawerLauncher/DrawerLauncherWidget.qml".source =
      ./dms/plugins/drawerLauncher/DrawerLauncherWidget.qml;
    ".config/dms/plugins/drawerLauncher/launch.sh".source = ./dms/plugins/drawerLauncher/launch.sh;
  }
  // lib.optionalAttrs (constants.host.features.egpu or false) {
    ".config/dms/plugins/gpuStatus/plugin.json".source = ./dms/plugins/gpuStatus/plugin.json;
    ".config/dms/plugins/gpuStatus/gpu-status.sh".source = ./dms/plugins/gpuStatus/gpu-status.sh;
    ".config/dms/plugins/gpuStatus/GpuStatusDaemon.qml".source =
      ./dms/plugins/gpuStatus/GpuStatusDaemon.qml;
    ".config/dms/plugins/gpuStatus/GpuStatusBarWidget.qml".source =
      ./dms/plugins/gpuStatus/GpuStatusBarWidget.qml;
    ".config/dms/plugins/gpuStatus/GpuStatusDesktopWidget.qml".source =
      ./dms/plugins/gpuStatus/GpuStatusDesktopWidget.qml;
  };
}
