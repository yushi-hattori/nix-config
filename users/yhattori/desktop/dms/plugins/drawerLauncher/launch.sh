#!/usr/bin/env bash
# Toggle the nwg-drawer app grid from a DMS bar widget. DMS runs as a systemd
# user service whose PATH doesn't include the home-manager profile, so add the
# profile bin dirs before exec'ing nwg-drawer (which just signals the resident
# instance started by niri's spawn-at-startup).
set -euo pipefail
export PATH="$HOME/.nix-profile/bin:$HOME/.local/state/nix/profiles/home-manager/bin:$PATH"
exec nwg-drawer
