# T3 Code — minimal web GUI / control panel for coding agents.
#
# Ships both the `t3` CLI (starts the server + local web app) and the
# `t3code-desktop` Electron app (desktop entry + icon included, so it shows up
# in the launcher). The nixpkgs wrapper bundles the agents it should talk to on
# its PATH: Codex, Git, and GitHub are on by default; OpenCode is enabled here
# so the wrapper picks up our v2.1.4 build (pkgs.opencode, from the openchamber
# overlay). Claude Code stays off — we don't use it. Telemetry is disabled by
# default in nixpkgs.
{ pkgs, ... }:
{
  home.packages = [
    (pkgs.t3code.override {
      enableOpencode = true;
    })
  ];
}
