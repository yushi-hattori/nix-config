# eGPU — Razer Core X V2 (USB4/Thunderbolt) with a Radeon RX 9070 XT.
#
# Thunderbolt/USB4 device authorization is handled by bolt, already enabled in
# firmware.nix (services.hardware.bolt). The first time the enclosure is plugged
# in, authorize it once (bolt remembers it across reboots):
#
#   boltctl list                  # find the enclosure's UUID
#   boltctl authorize <uuid>
#
# On some USB4 hosts the enclosure enumerates natively and never shows up in
# bolt; in that case no authorization is needed — just check:
#
#   lspci | grep -i vga            # expect the 9070 XT to appear
#   amdgpu_top                     # should list both GPUs
#
# Unlike NVIDIA eGPUs, an AMD card needs no proprietary driver, no initramfs
# tricks, and no out-of-tree modules: the in-kernel amdgpu driver binds it on
# hotplug and Mesa/RADV picks it up automatically. The softdep below just makes
# the thunderbolt driver initialise before amdgpu probes, which the Arch wiki
# recommends when the eGPU shares a driver with the internal GPU (both are
# amdgpu here).
#
# Optional tweaks (only if you actually hit the problem — the defaults work for
# most AMD/USB4 setups, and this machine's suspend/resume is already carefully
# tuned, so these are intentionally left OFF):
#
#   # If the eGPU negotiates PCIe gen 1.1 and underperforms:
#   # options amdgpu pcie_gen_cap=0x40000   # force gen 3 (0x20000=gen2, 0x40000=gen3, 0x80000=gen4)
#
#   # Hotplug BAR sizing (Arch wiki) — only if the GPU fails to enumerate on
#   # hotplug; can rename network interfaces, so avoid unless needed:
#   # boot.kernelParams = [ "pcie_ports=native" "pci=assign-busses,hpbussize=0x33,realloc,hpmmiosize=128M,hpmmioprefsize=16G" ];
{ ... }:
{
  boot.extraModprobeConfig = ''
    # Load thunderbolt before amdgpu so an eGPU present at boot probes in order.
    softdep amdgpu pre: thunderbolt
  '';

  # Disable runtime power management for the eGPU (Navi 48, device 0x7550) so it
  # never enters D3cold over USB4 — a known source of GPU hangs and USB4 link
  # drops when the card idles or the display modesets (e.g. closing/reopening a
  # fullscreen game). Per-device (not the global `amdgpu.runpm=0`), so the iGPU
  # keeps its power saving on battery.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1002", ATTR{device}=="0x7550", ATTR{power/control}="on"
  '';
}
