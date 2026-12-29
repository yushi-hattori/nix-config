# tlp — power management.
#
# Uses tlp's own tlp-pd (power-profiles-daemon-compatible DBus interface) since
# real power-profiles-daemon conflicts with TLP.
{ ... }:
{
  services = {
    tlp = {
      enable = true;
      pd.enable = true;

      settings = {
        # amd_pstate=active runs the amd-pstate-epp driver, which only exposes
        # "performance"/"powersave" governors (not schedutil). The actual CPU
        # behaviour is driven by the CPU_ENERGY_PERF_POLICY_* EPP values below,
        # so keep the governor at "powersave" and let EPP do the tuning.
        CPU_SCALING_GOVERNOR_ON_AC = "powersave";
        CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
        CPU_BOOST_ON_AC = 1;
        CPU_BOOST_ON_BAT = 0;
        CPU_SCALING_MIN_FREQ_ON_BAT = 400000;
        CPU_SCALING_MAX_FREQ_ON_BAT = 3000000;
        # Cap the boost on AC: the Ryzen AI 9 HX 370 otherwise pins at its 100°C
        # TJMax under a gaming load (~5.1 GHz boost). 5 GHz is effectively the
        # full boost. Bump down to trade FPS for thermals, or remove to boost
        # freely to the hardware max.
        CPU_SCALING_MAX_FREQ_ON_AC = 5000000;

        # balance_performance lets the CPU boost under load (fixes lag in
        # CPU-bound apps like Bambu Studio's slice preview, which was stuck at
        # ~2.8 GHz under balance_power). balance_power is left to override the
        # platform profile below otherwise.
        CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "power";

        PLATFORM_PROFILE_ON_AC = "performance";
        PLATFORM_PROFILE_ON_BAT = "low-power";

        USB_EXCLUDE_BTUSB = 1;
        USB_AUTOSUSPEND = 1;
        # TLP's udev helper runs after other udev rules and forces `auto` on
        # non-excluded USB devices (the old USB_AUTOSUSPEND_ON_AC knob no
        # longer exists), which autosuspends the dock's ASIX AX88179B NIC and
        # drops its carrier. Deny it so TLP keeps power/control = on.
        USB_DENYLIST = "0b95:1790";

        # ABM (Adaptive Backlight Management) re-initializes the panel backlight
        # when the level changes, so differing AC vs battery levels make the
        # screen visibly blink off/on every power-source switch. Pin both to 0
        # (off) to avoid the blink.
        AMDGPU_ABM_LEVEL_ON_AC = 0;
        AMDGPU_ABM_LEVEL_ON_BAT = 0;

        DISK_IOSCHED = [ "none" ];
        DISK_APM_LEVEL_ON_BAT = "1 1";

        SATA_LINKPWR_ON_BAT = "min_power";
        PCIE_ASPM_ON_AC = "performance";
        PCIE_ASPM_ON_BAT = "default";

        RUNTIME_PM_ON_AC = "on";
        RUNTIME_PM_ON_BAT = "auto";

        WIFI_PWR_ON_BAT = "on";

        SOUND_POWER_SAVE_ON_BAT = 1;
        SOUND_POWER_SAVE_CONTROLLER = "Y";

        START_CHARGE_THRESH_BAT0 = 85;
        STOP_CHARGE_THRESH_BAT0 = 90;
      };
    };

    power-profiles-daemon.enable = false;
  };
}
