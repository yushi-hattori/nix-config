# Zen Browser — Firefox-based browser.
#
# Primary browser. Twilight build via the zen-browser flake; hardened with
# tracking-protection + telemetry/pocket disabled, plus firefoxpwa for
# installed web apps.
{ pkgs, inputs, ... }:
{
  imports = [
    inputs.zen-browser.homeModules.twilight
  ];

  programs.zen-browser = {
    enable = true;
    nativeMessagingHosts = [ pkgs.firefoxpwa ];

    # Disable GPU acceleration: the RX 9070 XT eGPU hangs on browser GPU work
    # (ring gfx timeout) and its reset path fails, taking the whole desktop down
    # with it. Force software rendering so Zen never submits GPU commands.
    env = {
      LIBGL_ALWAYS_SOFTWARE = "1";
    };
    extraPrefs = ''
      // Force software rendering (see env above) — the eGPU hangs on
      // WebRender/GPU compositing and can't recover.
      pref("gfx.webrender.software", true);
      pref("layers.acceleration.disabled", true);
      pref("media.hardware-video-decoding.enabled", false);
    '';

    policies = {
      AutofillAddressEnabled = true;
      AutofillCreditCardEnabled = false;
      DisableAppUpdate = true;
      DisableFeedbackCommands = true;
      DisableFirefoxStudies = true;
      DisablePocket = true;
      DisableTelemetry = true;
      DontCheckDefaultBrowser = true;
      NoDefaultBookmarks = true;
      OfferToSaveLogins = true;
      EnableTrackingProtection = {
        Value = true;
        Locked = true;
        Cryptomining = true;
        Fingerprinting = true;
      };
    };
  };
}
