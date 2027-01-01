# niri — the compositor (NixOS side).
#
# Enables niri (nixpkgs module), autologin on tty1 (the login flow: getty →
# zsh profileExtra → niri-session), and the desktop packages/apps. Laptop-only
# lid-switch/fingerprint behavior lives in the machine's laptop.nix.
{ constants, pkgs, ... }:
{
  programs.niri.enable = true;

  # Login flow: autologin straight into niri (no display manager). DMS's lock
  # screen is the real login gate. Launched from zsh's profileExtra.
  services.getty.autologinUser = constants.user.name;

  services.blueman.enable = true;

  # Lid-switch handling and fingerprint login are laptop-only and live in
  # nixos/machines/framework13/laptop.nix.

  # Security, keyring, and file services (DMS needs polkit for its auth agent).
  # pam_gnome_keyring only unlocks the keyring named "login"; apps use whichever
  # collection the Secret Service "default" alias points at, so that alias must
  # also be the login keyring (otherwise DMS logs in but apps still prompt).
  services.gnome.gnome-keyring.enable = true;
  services.gvfs.enable = true;
  security.polkit.enable = true;

  # Allow unprivileged wheel members to set the one-time UEFI BootNext entry
  # (DMS's "reboot to another OS" power-menu action runs `pkexec efibootmgr
  # --bootnext <id>`) without a password prompt.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.policykit.exec" &&
            subject.isInGroup("wheel")) {
            var program = action.lookup("program");
            if (program && String(program).indexOf("/efibootmgr") !== -1) {
                return polkit.Result.YES;
            }
        }
    });
  '';

  # Portals (screen sharing, file dialogs)
  xdg.portal = {
    enable = true;
    config.common.default = [
      "niri"
      "gnome"
      "gtk"
    ];
    extraPortals = [
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-gtk
    ];
  };

  environment.systemPackages = with pkgs; [
    # GNOME apps
    nautilus
    loupe
    gnome-calculator
    gnome-calendar
    gnome-text-editor
    seahorse
    file-roller
    baobab
    gnome-system-monitor

    # Wayland/niri utilities
    xwayland-satellite
    grim
    slurp
    satty
    wl-clipboard
    wtype
    libnotify
    brightnessctl
    pamixer
    pavucontrol
    wdisplays
  ];
}
