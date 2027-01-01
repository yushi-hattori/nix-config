# networking — NetworkManager + firewall for the desktop/media PC.
{ ... }:
{
  networking.networkmanager.enable = true;

  networking.firewall = {
    enable = true;
    # KDE Connect: discovery + device communication on the LAN.
    allowedTCPPortRanges = [
      {
        from = 1714;
        to = 1764;
      }
    ];
    allowedUDPPortRanges = [
      {
        from = 1714;
        to = 1764;
      }
    ];
  };
}
