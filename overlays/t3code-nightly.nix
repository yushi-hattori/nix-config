# t3code-nightly — T3 Code built from the nightly train instead of the stable
# release that the pinned nixpkgs ships (0.0.45 "Alpha").
#
# nixpkgs only packages stable t3code, so this vendors nixpkgs HEAD's t3code
# packaging (the 0.1.8-era build: electron_44 + nodejs_26 + pnpm_12, which the
# current nightlies require) into ./t3code-nightly/ and points it at a nightly
# release tag. It overrides `pkgs.t3code` wholesale, so the home-manager module
# (users/yhattori/ai/t3code.nix) keeps referencing `pkgs.t3code` unchanged.
#
# Nightly releases are GitHub pre-releases tagged v<VERSION>-nightly.<YYYYMMDD>.<N>,
# e.g. v0.1.14-nightly.20261203.5637. To bump:
#   1. Update `version` in ./t3code-nightly/unwrapped.nix.
#   2. Re-bake the three hashes (src, pnpmDeps, cargoHash) — build with
#      fakeHash and read each "got: sha256-..." from the mismatch error.
# Drop this overlay once the pinned nixpkgs ships a newer stable, or switch back
# to plain `pkgs.t3code` in users/yhattori/ai/t3code.nix.
final: prev: {
  t3code = prev.callPackage ./t3code-nightly/package.nix { };
}
