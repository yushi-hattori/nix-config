# apps — desktop AppImage support (used by VyseTV and other AppImages).
{ pkgs, ... }:
{
  programs.appimage = {
    enable = true;
    binfmt = true;
    # VyseTV's GTK/WebKit runtime needs libepoxy, which the default
    # appimage-run FHS environment doesn't include.
    package = pkgs.appimage-run.override {
      extraPkgs =
        pkgs: with pkgs; [
          libepoxy
          libva
        ];
    };
  };
}
