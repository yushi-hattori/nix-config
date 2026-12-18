# openchamber + openchamber-desktop — reuse upstream's packages, rebuilding
# only the desktop's Electron against our nixpkgs for GPU rendering.
#
# Upstream used to drift: its flake pinned opencode v2.1.3 while
# packages/electron required v2.1.4, and nix/hashes.json held stale bun-deps +
# opencode-node-modules hashes, so this overlay recreated both derivations.
# That's since been fixed upstream — it builds bun deps from bun.lock via
# bun2nix (no more hashes.json) and exposes the pinned OpenCode CLI as
# `packages.<system>.opencode-cli` — so those two are taken straight from the
# flake now. The only thing left to customize is the desktop app:
#
#   * Electron from `final` (our nixpkgs-unstable, glibc 2.44) rather than
#     openchamber's pinned nixpkgs, so Chromium can dlopen mesa's libgallium
#     (built against glibc 2.44) instead of silently falling back to software.
#   * Native Wayland + GL-backed ANGLE (see inline).
{ inputs, ... }:
final: prev:
let
  system = final.stdenv.hostPlatform.system;
  ocPkgs = inputs.openchamber.inputs.nixpkgs.legacyPackages.${system};
  ocPackages = inputs.openchamber.packages.${system};

  version = (builtins.fromJSON (builtins.readFile "${inputs.openchamber}/package.json")).version;

  # Upstream's pinned OpenCode CLI and server package (bun deps via bun2nix).
  opencode-cli = ocPackages.opencode-cli;
  openchamber = ocPackages.openchamber;

  # Electron major read from packages/electron devDependencies at eval time,
  # exactly as upstream does (nixpkgs' minor may trail the caret).
  electronSpec =
    (builtins.fromJSON (builtins.readFile "${inputs.openchamber}/packages/electron/package.json")).devDependencies.electron;
  electronMajor = ocPkgs.lib.versions.major (ocPkgs.lib.removePrefix "^" electronSpec);
  # Electron from `final` (our nixpkgs-unstable, glibc 2.44) rather than ocPkgs
  # (openchamber's pinned nixpkgs, glibc 2.42). The GPU driver in
  # /run/opengl-driver (mesa 26.2.5) is built against glibc 2.44; an electron
  # process running glibc 2.42 can't dlopen mesa's libgallium (missing
  # GLIBC_2.43 in libm), so Chromium silently falls back to software rendering.
  electron = final.${"electron_${electronMajor}"} or (throw "openchamber pins electron ${electronSpec}, but nixpkgs has no electron_${electronMajor}");

  openchamber-desktop = ocPkgs.callPackage "${inputs.openchamber}/nix/gui.nix" {
    self = inputs.openchamber;
    inherit version;
    opencodeCli = opencode-cli;
    src = openchamber.passthru.src;
    openchamberCore = openchamber.passthru.core;
    inherit electron;
    # Force native Wayland + hardware GPU rendering. Chromium otherwise falls
    # back to software (`--use-gl=disabled`) on the Radeon 890M, which is the
    # "everything feels laggy / typing is delayed" symptom. GL-backed ANGLE
    # (radeonsi) gives smoother scrolling/animations than the Vulkan backend
    # (radv), which micro-stutters on this iGPU; ignore-gpu-blocklist keeps
    # Chromium from refusing GPU on such a new device.
    ozonePlatformHint = "wayland";
    extraCommandLineFlags = [
      "--use-gl=angle"
      "--use-angle=gl"
      "--ignore-gpu-blocklist"
    ];
  };
in
{
  # Single opencode at upstream's pinned version: the same derivation bundled
  # into the desktop app is also exposed as `pkgs.opencode` for the standalone
  # CLI (`oc` alias).
  opencode = opencode-cli;
  openchamber = openchamber;
  openchamber-desktop = openchamber-desktop;
}
