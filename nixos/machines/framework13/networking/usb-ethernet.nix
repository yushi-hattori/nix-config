# USB Ethernet adapter (ASIX AX88179B, 0b95:1790) — the USB-C/Thunderbolt dock's
# NIC. It enumerates as a CDC-NCM device, so the in-tree `cdc_ncm` driver claims
# it and it works... until USB runtime PM autosuspends it.
#
# Once the device idles out, autosuspend drops its PHY/link state: the carrier
# goes away (NetworkManager then reports "device has no carrier" and the wired
# profile stays unavailable), or, if carrier survives, the adapter looks up but
# silently stalls so most/all packets are lost. Re-enumerating (replug) wakes it
# briefly, which is why it seems intermittent.
#
# Keep the device runtime-active. It can't autosuspend itself, so its parent hub
# with an active port stays active too — the hub needs no rule of its own.
# This rule re-fires on dock replug / re-enumeration. Note TLP's USB autosuspend
# udev helper normally runs after rules and forces `auto` back on, so this is
# paired with USB_DENYLIST in machines/framework13/services/tlp.nix (the actual safeguard).
#
# Preferred over `usbcore.autosuspend=-1` so the rest of the USB tree
# (fingerprint reader, receivers, webcam) keeps its normal power management.
{ ... }:
{
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0b95", ATTR{idProduct}=="1790", ATTR{power/control}="on"
  '';

  # Prefer the wired link over Wi-Fi whenever the adapter is connected. The
  # profile is matched by MAC (stable regardless of how the interface gets
  # named) and given an autoconnect-priority above the Wi-Fi profiles' 100, so
  # it wins the autoconnect decision for eth0. A lower route-metric makes its
  # default route beat Wi-Fi's (metric 100), so traffic actually flows through
  # Ethernet whenever a cable is present. It coexists with the ad-hoc
  # "Wired connection 1" profile NM created (autoconnect-priority -999), which
  # just never wins.
  networking.networkmanager.ensureProfiles.profiles.wired = {
    connection = {
      id = "wired";
      type = "ethernet";
      autoconnect = true;
      autoconnect-priority = 200;
    };
    ethernet = {
      mac-address = "9c:69:d3:e3:0e:a9";
    };
    ipv4 = {
      method = "auto";
      route-metric = 10;
    };
    ipv6 = {
      method = "auto";
      route-metric = 10;
    };
  };
}
