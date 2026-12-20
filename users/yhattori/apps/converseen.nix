# Converseen — batch image converter/resizer (GUI).
#
# Purpose-built for format conversion (HEIC/HEIF -> JPG/PNG/WebP/etc.) and
# batch resizing. Backed by ImageMagick, which nixpkgs builds with libheif,
# so HEIC/HEIF read/write works out of the box.
{ pkgs, ... }:
{
  home.packages = [ pkgs.converseen ];
}
