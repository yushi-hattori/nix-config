# openlogi — background agent for the OpenLogi Logitech device manager.
#
# The NixOS `programs.openlogi` module (nixos/shared/programs/openlogi.nix)
# installs the package + udev rules but does not start the agent. This mirrors
# upstream's `launchAtLogin = true` behavior: the agent runs as a systemd user
# service, wanted by the graphical session.
#
# OpenLogi's config stays declarative like DMS / T3 / OpenChamber:
# `openlogi-pull` (shell/zsh/functions.nix) copies the live config into
# ./openlogi/config.toml before every rebuild, and the activation writes it back
# as a real writable file from the freshly-pulled repo copy (OpenLogi rewrites
# it at runtime). Whatever is set in the app's UI is preserved verbatim.
{
  pkgs,
  lib,
  constants,
  ...
}:
let
  settings = import ../lib/settings.nix { inherit constants lib; };
in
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

  home.activation.openlogi-config = lib.hm.dag.entryAfter [ "writeBoundary" "settingsPull" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      "${settings.path "openlogi" "services/openlogi/config.toml"}" \
      "$HOME/.config/openlogi/config.toml"
  '';
}
