# Per-machine settings path resolution.
#
# App settings live under users/<user>/hosts/<hostname>/settings/<rel> by
# default. A host can opt components into the shared repo location
# users/<user>/<rel> by listing them in
# users/<user>/hosts/<hostname>/settings.shared (one component per line;
# "all" shares everything). Keep this in sync with scripts/bin/settings-pull.
#
# The legacy users/<user>/<rel> files are NOT dead: they are the seed defaults
# for fresh per-host settings (settings-pull ensure_seed) and the destination
# when a component opts into shared mode. Do not delete them.
{ constants, lib }:
let
  userRoot = ../.;
  sharedFile = userRoot + "/hosts/${constants.hostname}/settings.shared";

  parseLine =
    line:
    builtins.filter (w: builtins.isString w && w != "") (
      builtins.split "[[:space:]]+" (lib.head (lib.splitString "#" line))
    );

  sharedComponents =
    if builtins.pathExists sharedFile then
      lib.concatMap parseLine (lib.splitString "\n" (builtins.readFile sharedFile))
    else
      [ ];

  isShared =
    component: builtins.elem "all" sharedComponents || builtins.elem component sharedComponents;

  # Runtime path inside the live repo (after settings-pull has run). Used by
  # home-manager activation scripts so they read the freshly-pulled repo copy.
  path =
    component: rel:
    if isShared component then
      "${constants.nixConfigDir}/users/${constants.user.name}/${rel}"
    else
      "${constants.nixConfigDir}/users/${constants.user.name}/hosts/${constants.hostname}/settings/${rel}";
in
{
  inherit isShared path;
}
