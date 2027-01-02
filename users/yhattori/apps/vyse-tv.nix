# VyseTV — streaming/media app (self-updating AppImage in ~/Applications).
#
# The AppImage lives in the user's home so its built-in updater can replace it.
# appimage-run provides the FHS environment it needs; libepoxy/libva are extra
# runtime libs required by its GTK/WebKit UI.
{ pkgs, ... }:
{
  home.packages = [
    (pkgs.appimage-run.override {
      extraPkgs =
        pkgs: with pkgs; [
          libepoxy
          libva
        ];
    })
  ];

  xdg.desktopEntries.vyse-tv = {
    name = "VyseTV";
    comment = "Movies, TV shows, anime and live TV";
    exec = "appimage-run /home/yhattori/Applications/VyseTV-x86_64.AppImage %U";
    icon = "vyse-tv";
    terminal = false;
    categories = [
      "AudioVideo"
      "Video"
      "Player"
    ];
    startupNotify = true;
  };
}
