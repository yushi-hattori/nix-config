# OpenChamber Desktop — the Electron GUI for OpenCode sessions.
#
# Ships the desktop entry (openchamber.desktop) + icon so it shows up in the
# launcher. Package comes from the openchamber overlay (overlays/openchamber.nix).
#
# OpenChamber's user profile (~/.config/openchamber/preferences.json) is kept
# declarative: `openchamber-pull` (shell/zsh/functions.nix) copies the live
# file into ./openchamber/preferences.json before every rebuild, and the
# activation below writes it back out as a real (writable) file at activation
# time (using the freshly-pulled repo copy, not a build-time snapshot). We
# can't use a home-manager symlink here because OpenChamber rewrites it at
# runtime.
#
# Only `preferences.json` (the user profile) is declared. The sibling
# `settings.json` is instance state (projects + lastOpenedAt, window state) and
# `relay-identity.json` / `git-credential-endpoint.json` hold secrets, so those
# stay live-only.
{
  constants,
  pkgs,
  lib,
  ...
}:
let
  settings = import ../lib/settings.nix { inherit constants lib; };

  # Declarative overrides, re-applied on top of the pulled profile after every
  # rebuild so they survive the live->repo round-trip. Add any key you want
  # pinned here; everything else is taken verbatim from the pull.
  overrides = {
    reportUsage = false; # never send usage/telemetry
  };
in
{
  home.packages = [ pkgs.openchamber-desktop ];

  home.activation.openchamber-preferences =
    lib.hm.dag.entryAfter [ "writeBoundary" "settingsPull" ]
      ''
        oc_tmp="$(${pkgs.coreutils}/bin/mktemp)"
        ${pkgs.jq}/bin/jq --argjson overrides '${builtins.toJSON overrides}' '
          .fields = ((.fields // {})
            | reduce ($overrides | to_entries[]) as $e (.;
                .[$e.key] = ((.[$e.key] // {}) + {value: $e.value})))
        ' "${settings.path "openchamber" "ai/openchamber/preferences.json"}" > "$oc_tmp"
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 "$oc_tmp" "$HOME/.config/openchamber/preferences.json"
        ${pkgs.coreutils}/bin/rm -f "$oc_tmp"
      '';
}
