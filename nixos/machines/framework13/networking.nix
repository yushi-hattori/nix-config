# networking — NetworkManager (iwd backend) + firewall.
#
# NetworkManager with the iwd WiFi backend (the self-managed wiphy quirk is
# handled automatically by the iwd module).
{ ... }:
{
  imports = [
    ./networking/usb-ethernet.nix
  ];

  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.backend = "iwd";
  networking.wireless.iwd.enable = true;

  networking.firewall = {
    enable = true;
    # KDE Connect: discovery + device communication on the LAN.
    allowedTCPPortRanges = [ { from = 1714; to = 1764; } ];
    allowedUDPPortRanges = [ { from = 1714; to = 1764; } ];
  };
}
