# system — common system-wide settings.
#
# Locale, timezone, audio (PipeWire), sudo, bluetooth, docker, ssh, xwayland,
# fonts, and system packages.
{ config, pkgs, ... }:
let
  # Fonts vendored into files/fonts/ (not packaged in nixpkgs). See
  # files/fonts/README.md for sources and licences.
  vendoredFonts = pkgs.runCommand "vendored-fonts" { } ''
    mkdir -p $out/share/fonts/truetype/vendored
    cp ${./../../files/fonts}/*.ttf $out/share/fonts/truetype/vendored/
  '';
in
{
  # Locale + timezone
  i18n.defaultLocale = "en_US.UTF-8";
  time.timeZone = "America/Los_Angeles";

  # Nix flakes + new CLI (required by `nixos-rebuild --flake`/`home-manager --flake`)
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;

    # Build parallelism: cap concurrent derivations and per-job cores so a full
    # rebuild saturates the 24 threads (4 x 6) without oversubscribing, while a
    # single big build leaves headroom for interactive use. For a one-off
    # full-speed build, pass `--option cores 24`.
    max-jobs = 4;
    cores = 6;
  };

  # Passwordless sudo (wheel group)
  security.sudo.wheelNeedsPassword = false;

  # PATH: ~/.local/bin
  environment.localBinInPath = true;

  # Wayland for Chromium/Electron + cursor size
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    XCURSOR_SIZE = "24";
  };

  # Disable systemd services that slow boot
  systemd.services = {
    NetworkManager-wait-online.enable = false;
    plymouth-quit-wait.enable = false;
  };

  # Don't hang shutdown on a stuck user service (e.g. DMS): kill user services
  # after 3s instead of waiting the full default, which is what produces the
  # "A stop job is running for User Manager for UID 1000" 2-minute countdown.
  systemd.user.settings.Manager.DefaultTimeoutStopSec = "3s";

  # Input + power management
  services.libinput.enable = true;
  services.upower.enable = true;
  services.devmon.enable = true;

  # X server (for XWayland + keyboard layout)
  services.xserver = {
    xkb.layout = "us";
    xkb.variant = "";
    excludePackages = with pkgs; [ xterm ];
  };

  # Bluetooth
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # Audio: PipeWire (PulseAudio disabled)
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = true;
  };

  # Flatpak (system-level service)
  services.flatpak.enable = true;

  # Docker (rootless)
  virtualisation.docker.rootless.enable = true;
  virtualisation.docker.rootless.setSocketVariable = true;

  # XWayland (X11 apps)
  programs.xwayland.enable = true;

  # dconf (GTK settings)
  programs.dconf.enable = true;

  # Fonts
  fonts = {
    fontconfig.enable = true;
    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      nerd-fonts.meslo-lg
      roboto
      corefonts # Times New Roman (msttcorefonts)
      cormorant # Cormorant Garamond
      libre-baskerville # Libre Baskerville
      vendoredFonts # Sacramento, Alex Brush, Playfair Display, Brittany Signature, Amsterdam Two/Four
    ];
  };

  # locate + ssh
  services.locate.enable = true;
  services.openssh.enable = true;

  # System packages
  environment.systemPackages = with pkgs; [
    gcc
    glib
    gnumake
    killall
    mesa
    usbutils
    pciutils
    mold # fast linker for manual `cargo build` (see ~/.cargo/config.toml)
    claude-code
    efibootmgr # DMS "reboot to another OS" (sets UEFI BootNext)
  ];
}
