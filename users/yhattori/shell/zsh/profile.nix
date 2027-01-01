# Zsh — login-shell profile (~/.zprofile).
#
# Runs once at login. getty autologs the user in on tty1; this launches the
# niri session there. The NIRI_SESSION_LAUNCHED guard is essential: niri-session
# re-execs itself through a login shell (`exec -l $SHELL`), which re-sources
# this file — without the guard it would recurse forever. Not exec'd: niri runs
# in a relaunch loop, so "logout" (niri quit) lands back on DMS's lock screen
# instead of a bare TTY; if niri crashes twice in quick succession the loop
# breaks and falls through to a plain shell on tty1 for recovery.
{ constants, lib, ... }:
let
  isFramework = constants.host.features.egpu or false;
in
{
  programs.zsh.profileExtra = ''
    if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ] && [ -z "$NIRI_SESSION_LAUNCHED" ]; then
      export NIRI_SESSION_LAUNCHED=1
      ${lib.optionalString isFramework ''
        # Pin niri's render GPU to the eGPU when an enclosure is on the
        # Thunderbolt/USB4 bus. On a cold boot the iGPU registers first and niri
        # picks it as its primary render node (via udev), so every game frame is
        # cross-GPU copied iGPU -> eGPU for scanout (~140 FPS vs ~250). Pointing
        # render-drm-device at the eGPU avoids that. Mobile boots (no enclosure)
        # leave the include empty so niri renders on the iGPU as normal.
      ''}
      # Relaunch loop: quitting niri (logout) restarts the session rather than
      # falling through to a bare TTY. DMS locks at startup (lockAtStartup), so
      # a relaunch lands back on the lock screen. Only fall through to a shell
      # after many consecutive rapid exits (a real niri config error); a longer
      # backoff on crash means a transient disruption (logind restart, GPU
      # reset) just relaunches niri instead of dumping us to the TTY.
      ${lib.optionalString isFramework ''
        # A planned restart from the eGPU hotplug watcher drops a marker so it
        # doesn't count as a crash. A failed eGPU resume leaves /run/niri-egpu/
        # unhealthy, which makes niri-render-gpu leave the include empty so the
        # relaunch renders on the iGPU instead of the wedged eGPU.
        first=1
      ''}crashes=0
      while true; do
        ${lib.optionalString isFramework ''
          if [ "$first" = 1 ]; then
            niri-render-gpu --login || true
            first=0
          else
            niri-render-gpu || true
          fi
        ''}
        # Drop any stale marker from an earlier session so it can't mask a
        # real crash in this one.
        rm -f "$XDG_RUNTIME_DIR/niri-planned-restart"
        start=$SECONDS
        niri-session
        elapsed=$((SECONDS - start))
        if [ -f "$XDG_RUNTIME_DIR/niri-planned-restart" ]; then
          rm -f "$XDG_RUNTIME_DIR/niri-planned-restart"
          crashes=0
          # niri-shutdown.target stops graphical-session.target asynchronously;
          # give it a beat so the next launch doesn't race the teardown.
          sleep 1
        elif [ "$elapsed" -lt 5 ]; then
          crashes=$((crashes + 1))
          [ "$crashes" -ge 10 ] && break
          sleep 3
        else
          crashes=0
          sleep 1
        fi
      done
    fi
  '';
}
