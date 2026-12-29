# Nimbra — fast Rust/GPUI email client (IMAP IDLE + JMAP push).
#
# Not in nixpkgs and no upstream flake; Linux ships an AppImage. Wrap it the
# same way as ImageMeter (extract + FHS bubblewrap runtime).
{ pkgs, ... }:
let
  nimbra = pkgs.appimageTools.wrapType2 {
    pname = "nimbra";
    version = "0.1.89";
    src = pkgs.fetchurl {
      url = "https://github.com/nimbra-mail/desktop/releases/download/v0.1.89/nimbra-0.1.89-linux-x86_64.AppImage";
      hash = "sha256-RBSEdYrdH5hSVyQnbiOyuU3HBjcX0zIHJ/f+WLxn+CE=";
    };
  };
in
{
  home.packages = [ nimbra ];

  xdg.dataFile."icons/hicolor/64x64/apps/nimbra.png".source = ./nimbra/nimbra.png;

  xdg.desktopEntries.nimbra = {
    name = "Nimbra";
    genericName = "Email Client";
    exec = "nimbra %U";
    icon = "nimbra";
    comment = "A calm, fast email client";
    categories = [ "Network" "Email" ];
    mimeType = [ "x-scheme-handler/mailto" "x-scheme-handler/nimbra" "message/rfc822" ];
    terminal = false;
    settings = {
      StartupWMClass = "com.riangle.nimbra";
      Keywords = "mail;email;gmail;outlook;imap;inbox;";
    };
    actions.new-message = {
      name = "New Message";
      exec = "nimbra mailto:";
    };
  };
}
