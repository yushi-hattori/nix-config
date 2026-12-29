# Google Messages (web) — standalone PWA-style window via Chrome's --app mode.
#
# No official Google Messages desktop app; this runs messages.google.com/web
# without browser tabs/chrome. Phone pairing is still done via QR in-app.
{ ... }:
{
  xdg.desktopEntries.google-messages = {
    name = "Google Messages";
    exec = "google-chrome --app=https://messages.google.com/web/";
    icon = "google-chrome";
    comment = "Google Messages web app (QR-paired with phone)";
    categories = [ "Network" "Chat" ];
    terminal = false;
    type = "Application";
  };
}
