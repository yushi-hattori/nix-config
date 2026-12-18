# yazi — terminal file manager.
#
# Rust TUI file manager with image previews (kitty graphics). nixpkgs-unstable
# now ships a current yazi (26.9.x), so no overlay is needed. Integrated into
# neovim.
{ pkgs, ... }:
{
  home.packages = [ pkgs.yazi ];
}
