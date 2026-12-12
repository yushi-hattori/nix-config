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
      # Pin niri's render GPU to the eGPU when an enclosure is on the
      # Thunderbolt/USB4 bus. On a cold boot the iGPU registers first and niri
      # picks it as its primary render node (via udev), so every game frame is
      # cross-GPU copied iGPU -> eGPU for scanout (~140 FPS vs ~250). Pointing
      # render-drm-device at the eGPU avoids that. Mobile boots (no enclosure)
      # leave the include empty so niri renders on the iGPU as normal.
      render_gpu="$HOME/.config/niri/render-gpu.kdl"
      # home-manager symlinks this into the read-only nix store; replace the
      # symlink with a real file we can write to (same as toggle_center.sh).
      if [ -L "$render_gpu" ]; then
        rm "$render_gpu"
      fi
      : > "$render_gpu"
      if ls /sys/bus/thunderbolt/devices/ 2>/dev/null | grep -qE '^[01]-[1-9]'; then
        egpu_dev=""
        for _ in {1..10}; do
          egpu_dev="$(grep -l '0x7550' /sys/bus/pci/devices/*/device 2>/dev/null | head -1)"
          [ -n "$egpu_dev" ] && break
          sleep 1
        done
        if [ -n "$egpu_dev" ]; then
          pci_addr="$(basename "$(dirname "$egpu_dev")")"
          printf 'debug {\n    render-drm-device "/dev/dri/by-path/pci-%s-render"\n}\n' "$pci_addr" > "$render_gpu"
        fi
      fi
      niri-session
    fi
  '';
}
