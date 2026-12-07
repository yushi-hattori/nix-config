# nix-gc — keep the Nix store small by generation count.
#
# Once a day, prune every profile down to its newest 5 generations and then
# garbage-collect store paths that are no longer reachable. This is
# deliberately count-based (keep N) rather than the age-based `nix.gc` module:
# rebuilding several times in one day used to pin hundreds of generations.
{ config, pkgs, lib, ... }:
let
  keep = 5;

  nix = config.nix.package;

  # System-wide profiles that always live under /nix/var.
  systemProfiles = [
    "/nix/var/nix/profiles/system"
    "/nix/var/nix/profiles/per-user/root/home-manager"
    "/nix/var/nix/profiles/per-user/root/profile"
  ];

  # Per-user home-manager and legacy `nix-env` profiles.
  userProfiles = lib.concatMap (
    u:
    lib.optionals (u.home != null) [
      "${u.home}/.local/state/nix/profiles/home-manager"
      "${u.home}/.local/state/nix/profiles/profile"
    ]
  ) (lib.filter (u: u.isNormalUser or false) (lib.attrValues config.users.users));

  profiles = systemProfiles ++ userProfiles;

  pruneScript = pkgs.writeShellScript "nix-gc-prune" ''
    set -eu
    ${lib.concatMapStringsSep "\n" (profile: ''
      if [ -e ${lib.escapeShellArg profile} ]; then
        echo "pruning ${profile} (keep ${toString keep})"
        ${nix}/bin/nix-env --profile ${lib.escapeShellArg profile} --delete-generations +${toString keep} || true
      fi
    '') profiles}

    echo "collecting garbage"
    ${nix}/bin/nix-collect-garbage
  '';
in
{
  systemd.services.nix-gc-prune = {
    description = "Prune old Nix generations (keep ${toString keep}) and collect garbage";
    restartIfChanged = false;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pruneScript;
      Nice = 19;
      IOSchedulingClass = "idle";
      IOSchedulingPriority = 7;
    };
  };

  systemd.timers.nix-gc-prune = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      OnStartupSec = "5min";
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
  };
}
