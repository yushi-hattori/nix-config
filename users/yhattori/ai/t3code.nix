# T3 Code — AI coding agent GUI + CLI.
#
# Ships both the `t3` CLI (starts the server + local web app) and the
# `t3code-desktop` Electron app (desktop entry + icon included, so it shows up
# in the launcher). The nixpkgs wrapper bundles the agents it should talk to on
# its PATH: Codex, Git, and GitHub are on by default; OpenCode is enabled here
# so the wrapper picks up our opencode build (pkgs.opencode, from the openchamber
# overlay). Claude Code stays off — we don't use it. Telemetry is disabled by
# default in nixpkgs.
#
# T3's user settings (~/.t3/userdata/{settings,client-settings,keybindings}.json)
# are kept declarative: `t3-pull` (shell/zsh/functions.nix) copies the live
# files into ./t3/ before every `uphm`, and the activation below writes them
# back out as real (writable) files. We can't use a home-manager symlink here
# because T3 rewrites them at runtime.
#
# Everything under ~/.t3/userdata that's a real setting is declared:
# settings.json (model/provider selection), client-settings.json (the Settings
# UI toggles) and keybindings.json (custom keybindings). The only exception is
# desktop-settings.json — window geometry, which is machine/instance state like
# OpenChamber's window state, so it stays live-only.
{ pkgs, lib, ... }:
let
  settings = builtins.fromJSON (builtins.readFile ./t3/settings.json);
  clientSettings = builtins.fromJSON (builtins.readFile ./t3/client-settings.json);
  keybindings = builtins.fromJSON (builtins.readFile ./t3/keybindings.json);
in
{
  home.packages = [
    (pkgs.t3code.override {
      enableOpencode = true;
    })
  ];

  home.activation.t3-settings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m600 \
      ${pkgs.writeText "t3-settings.json" (builtins.toJSON settings)} \
      "$HOME/.t3/userdata/settings.json"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      ${pkgs.writeText "t3-client-settings.json" (builtins.toJSON clientSettings)} \
      "$HOME/.t3/userdata/client-settings.json"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -D -m644 \
      ${pkgs.writeText "t3-keybindings.json" (builtins.toJSON keybindings)} \
      "$HOME/.t3/userdata/keybindings.json"
  '';
}
