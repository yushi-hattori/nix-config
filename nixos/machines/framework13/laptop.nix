# laptop — Framework 13 hardware-specific desktop behavior.
{ ... }:
{
  # Suspend on lid close on both battery and AC; ignore it only when docked
  # (clamshell mode with the eGPU's external display).
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
  };

  services.fprintd.enable = true;
  # fprintd injects pam_fprintd.so into every PAM service by default, which
  # makes DMS's lock screen (using the login PAM) require fingerprint *and*
  # password. Disable the chaining here so the PAM auth is password-only; DMS
  # can do fingerprint via fprintd's D-Bus API instead (concurrent, either one
  # unlocks) from its own Lock Screen settings.
  security.pam.services.login.fprintAuth = false;
}
