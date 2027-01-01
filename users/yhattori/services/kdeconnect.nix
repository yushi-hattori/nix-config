# kdeconnect — Android device integration (notifications, SMS, clipboard,
# file sharing, remote input).
#
# The home-manager module runs `kdeconnectd` (the daemon) and
# `kdeconnect-indicator` (the tray icon) as systemd user services. The
# indicator needs a StatusNotifierItem host — DMS's `systemTray` bar widget
# provides that (enabled in desktop/dms/settings.json). The daemon's LAN
# ports are opened in each host's networking.nix (framework13 + mediacenter).
{ ... }:
{
  services.kdeconnect = {
    enable = true;
    indicator = true;
  };
}
