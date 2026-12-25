# DankMaterialShell — the desktop shell (home-manager side).
#
# Enables DMS as a user service (systemd). DMS's lock screen is the login gate.
#
# DMS's settings.json is kept declarative: `dms-pull` (shell/zsh/functions.nix)
# copies the live file into ./dms/settings.json before every `uphm`, and the
# activation below writes it back out as a real (writable) file. We can't use a
# home-manager symlink here because DMS needs to write to it at runtime.
#
# Power/lock settings are overlaid on top of the pulled settings so they survive
# the live->repo round-trip (DMS only writes them when changed in its UI, and
# its defaults are lock-before-suspend=false and never suspend).
{ inputs, pkgs, lib, ... }:
let
  settings = builtins.fromJSON (builtins.readFile ./dms/settings.json);
  mergedSettings = settings // {
    lockBeforeSuspend = true;
    # Turn the backlight off as soon as the lock screen engages. On lid close
    # niri locks first and *then* logind suspends — but s2idle suspend stalls
    # for 3-20s in the kernel (see kernel.nix), during which the lock screen
    # keeps the panel lit, so a closed lid visibly "stays on". Blanking on lock
    # makes the screen go dark immediately and hides the stall.
    lockScreenPowerOffMonitorsOnLock = true;
    # The "fade to DPMS" feature (default on) makes the above blank a slow 30s
    # fade instead of an instant off — which reads as "the screen never turns
    # off". Disable it so locking powers the panel off immediately.
    fadeToDpmsEnabled = false;
    acSuspendTimeout = 900; # seconds; 15 min (old hypridle idle timeout)
    batterySuspendTimeout = 900;

    # Power-menu actions run on a single click instead of hold-to-confirm.
    # (lock/restart are already immediate regardless; this makes suspend,
    # reboot, poweroff, etc. fire without holding.)
    powerActionConfirm = false;
  };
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

  home.activation.dms-settings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      ${pkgs.writeText "dms-settings.json" (builtins.toJSON mergedSettings)} \
      "$HOME/.config/dms/settings.json"
  '';

  # GPU status widget — shows whether the desktop renders on the eGPU/iGPU.
  # Provides both a bar widget and a desktop widget (enable either in DMS).
  home.file = {
    ".config/dms/plugins/gpuStatus/plugin.json".source = ./dms/plugins/gpuStatus/plugin.json;
    ".config/dms/plugins/gpuStatus/gpu-status.sh".source = ./dms/plugins/gpuStatus/gpu-status.sh;
    ".config/dms/plugins/gpuStatus/GpuStatusDaemon.qml".source = ./dms/plugins/gpuStatus/GpuStatusDaemon.qml;
    ".config/dms/plugins/gpuStatus/GpuStatusBarWidget.qml".source = ./dms/plugins/gpuStatus/GpuStatusBarWidget.qml;
    ".config/dms/plugins/gpuStatus/GpuStatusDesktopWidget.qml".source = ./dms/plugins/gpuStatus/GpuStatusDesktopWidget.qml;
    # Bar button that opens nwg-drawer (the categorized app grid).
    ".config/dms/plugins/drawerLauncher/plugin.json".source = ./dms/plugins/drawerLauncher/plugin.json;
    ".config/dms/plugins/drawerLauncher/DrawerLauncherWidget.qml".source = ./dms/plugins/drawerLauncher/DrawerLauncherWidget.qml;
    ".config/dms/plugins/drawerLauncher/launch.sh".source = ./dms/plugins/drawerLauncher/launch.sh;
  };
}
