# storage — 4 TB Seagate HDD as a single ext4 filesystem labeled `media`.
#
# Mounted at /srv/media (media library / streaming storage). `nofail` keeps the
# boot from hanging if the disk is disconnected or dies.
{ ... }:
{
  fileSystems."/srv/media" = {
    device = "/dev/disk/by-label/media";
    fsType = "ext4";
    options = [
      "defaults"
      "nofail"
    ];
  };

  systemd.tmpfiles.rules = [
    "d /srv/media 0775 yhattori users -"
  ];
}
