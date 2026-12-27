# openlogi — background agent for the OpenLogi Logitech device manager.
#
# The NixOS `programs.openlogi` module (nixos/shared/programs/openlogi.nix)
# installs the package + udev rules but does not start the agent. This mirrors
# upstream's `launchAtLogin = true` behavior: the agent runs as a systemd user
# service, wanted by the graphical session.
#
# OpenLogi's config stays declarative like DMS / T3 / OpenChamber:
# `openlogi-pull` (shell/zsh/functions.nix) copies the live config into
# ./openlogi/config.toml before every `uphm`, and the activation writes it back
# as a real writable file (OpenLogi rewrites it at runtime). We pin HapticPanel
# to None on top of the pulled config so JuhRadial MX keeps owning the radial
# menu while OpenLogi owns everything else.
{ pkgs, lib, ... }:
{
  systemd.user.services.openlogi-agent = {
    Unit = {
      Description = "OpenLogi background agent";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.openlogi}/bin/openlogi-agent";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  home.activation.openlogi-config = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 ${./openlogi/config.toml} "$HOME/.config/openlogi/config.toml"
    # Split invariant: JuhRadial owns the Haptic Sense Panel (radial menu).
    $DRY_RUN_CMD ${pkgs.perl}/bin/perl -0pi -e 's/^HapticPanel\s*=.*$/HapticPanel = "None"/m; s/^\[[^\n]*\.disabled_gestures\.HapticPanel\]\n(?:(?!\[)[^\n]*\n)*//m' "$HOME/.config/openlogi/config.toml"
  '';
}
