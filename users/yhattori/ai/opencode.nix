# opencode — AI coding agent (CLI).
#
# The `oc` alias. Package comes from the openchamber overlay, which reuses
# openchamber's pinned opencode (v2.x) both here and bundled in the desktop app,
# so there is a single opencode instead of the old 1.19.3 + 2.1.4 pair. Model
# selection is left to opencode's own config.
{ pkgs, ... }:
{
  home.packages = [ pkgs.opencode ];

  programs.zsh.shellAliases.oc = "opencode";
}
