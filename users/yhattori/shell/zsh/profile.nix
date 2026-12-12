# Zsh — login-shell profile (~/.zprofile).
#
# Runs once at login. getty autologs the user in on tty1; this launches the
# niri session there. The NIRI_SESSION_LAUNCHED guard is essential: niri-session
# re-execs itself through a login shell (`exec -l $SHELL`), which re-sources
# this file — without the guard it would recurse forever. Not exec'd: if niri
# fails we fall through to a plain shell on tty1.
{ ... }:
{
  programs.zsh.profileExtra = ''
    if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ] && [ -z "$NIRI_SESSION_LAUNCHED" ]; then
      export NIRI_SESSION_LAUNCHED=1
      # If an enclosure is on the Thunderbolt/USB4 bus (a device on a non-zero
      # port, e.g. 0-2), wait for its GPU to enumerate so niri starts on the eGPU
      # instead of the iGPU. USB4/bolt PCIe enumeration is slower than niri's
      # startup. Skipped entirely on mobile boots (no enclosure -> no wait).
      if ls /sys/bus/thunderbolt/devices/ 2>/dev/null | grep -qE '^[01]-[1-9]'; then
        for _ in {1..10}; do
          grep -q '0x7550' /sys/bus/pci/devices/*/device 2>/dev/null && break
          sleep 1
        done
      fi
      niri-session
    fi
  '';
}
