{ pkgs, ... }:
{
  # Xbox One / Series controller support for the Xbox Wireless Adapter
  # (Microsoft 045e:02e6) attached to this machine. Uses the open-source xone
  # driver (GPL) instead of xpad; xpad-noone keeps support for older pads.
  #
  # The only non-free component is the dongle's radio firmware blob
  # (xone-dongle-firmware, extracted from Microsoft's Windows Update CABs),
  # which the adapter requires to initialize. No Microsoft software/driver is
  # installed. For a zero-blob setup, use a wired controller with in-kernel
  # xpad, or Bluetooth + xpadneo (needs a BT adapter; this box has none).
  hardware.xone.enable = true;

  # nixpkgs still ships xone 0.5.8, which predates the upstream fixes for this
  # dongle (WCID/shared-key table clearing, cold-boot/warm-reset handling, and
  # radio init robustness). Without them the controller associates at the radio
  # level (active_clients=1) but never completes the GIP handshake, so no input
  # device appears. Pull in v0.6.2 (the current tag) until nixpkgs catches up.
  nixpkgs.overlays = [
    (final: prev: {
      linuxPackages = prev.linuxPackages.extend (self: super: {
        xone = super.xone.overrideAttrs (old: {
          version = "0.6.2";
          src = prev.fetchFromGitHub {
            owner = "dlundqvist";
            repo = "xone";
            tag = "v0.6.2";
            hash = "sha256-rBGXDXx3PkuN+qSsl/oWJrqsdaUtoxowxe4OB6w3hFw=";
          };
        });
      });
    })
  ];

  # Controller -> mouse mapping (input-remapper). Preset config lives in
  # users/yhattori/hosts/mediacenter/settings/services/input-remapper and is
  # installed by the mediacenter home-manager activation. The user service in
  # users/yhattori/hosts/mediacenter.nix sets the daemon's config dir at login;
  # this udev rule asks the daemon to autoload the preset whenever the
  # controller (re)connects (e.g. powered on after the desktop is up).
  services.input-remapper.enable = true;
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_JOYSTICK}=="1", ENV{ID_SERIAL_SHORT}=="229899", RUN+="${pkgs.input-remapper}/bin/input-remapper-control --command autoload --device $env{DEVNAME}"
  '';
}
