# nirinit — session manager for niri: periodically saves open windows and
# restores them to their workspaces/outputs on the next login.
#
# Built from source (not in nixpkgs). The vertical-monitor trio is skipped so
# `vertical-layout` keeps owning its stacked layout; X11/Steam child windows
# are skipped too since nirinit can't map them to a reliable launch command.
{ pkgs, lib, ... }:
let
  src = pkgs.fetchFromGitHub {
    owner = "amaanq";
    repo = "nirinit";
    rev = "ba586c503520921aa3ea961c9d4296ee2b0549a9";
    hash = "sha256-zarI/7aQ7gJQbzsZRJlKDpoalxdwHcerjaOAJqmzzRQ=";
  };

  nirinit = pkgs.rustPlatform.buildRustPackage {
    pname = "nirinit";
    version = "0.3.1";
    inherit src;
    cargoLock.lockFile = "${src}/Cargo.lock";
    meta.mainProgram = "nirinit";
  };

  configFile = (pkgs.formats.toml { }).generate "nirinit-config.toml" {
    skip.apps = [
      "discord-ptb"
      "Beeper"
      "com.riangle.nimbra"
      "steam_app_2357570"
    ];
    launch = {
      # The com.t3tools.T3Code.desktop URL handler is not a real launcher.
      "com.t3tools.T3Code" = "t3code-desktop";
    };
  };
in
{
  home.packages = [ nirinit ];

  systemd.user.services.nirinit = {
    Unit = {
      Description = "nirinit session manager for niri";
      After = [ "graphical-session.target" ];
      Wants = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };

    Service = {
      Type = "simple";
      ExecStart = "${lib.getExe nirinit} --config ${configFile} --save-interval 60";
      Restart = "on-failure";
      RestartSec = 5;
      PrivateTmp = true;
    };
  };
}
