# Secure Boot — Lanzaboote signs the kernel, initrd and systemd-boot so the
# firmware only boots binaries signed with our own keys.
#
# Lanzaboote REPLACES the plain systemd-boot module (loader.nix turns it on;
# we force it off here). It ships its own signed systemd-boot binary and manages
# boot entries itself, but it still inherits the shared boot-loader settings:
#   - configurationLimit  <- boot.loader.systemd-boot.configurationLimit (= 5)
#   - timeout             <- boot.loader.timeout (= 3)
#   - editor/console-mode <- boot.loader.systemd-boot.*
# The `default @saved` rewrite that loader.nix did via `extraInstallCommands` is
# instead set through Lanzaboote's own `settings` below (its generated
# loader.conf), since the systemd-boot install hook no longer runs.
#
# ONE-TIME SETUP (manual — needs firmware interaction, so it can't be automated
# from here). Do this in order:
#
#   1. Generate our keys (into /var/lib/sbctl):
#        sudo sbctl create-keys
#
#   2. Rebuild so Lanzaboote signs every boot file:
#        sudo nixos-rebuild switch --flake .#framework13
#        sudo sbctl verify     # everything except kernel-*.efi should be ✓
#
#   3. Reboot -> "Reboot into Firmware Interface" -> "Administer Secure Boot".
#      Put the firmware in Setup Mode by DELETING the PK, KEK and DB entries
#      one-by-one. Do NOT pick "Erase all Secure Boot Settings" (it's buggy on
#      Framework and also drops the dbx forbidden list). F10 to save/exit.
#
#   4. Enroll our keys + Microsoft's (so Windows keeps booting) + the firmware's
#      built-in vendor keys (so fwupd capsules keep verifying):
#        sudo sbctl enroll-keys --microsoft --firmware-builtin
#
#   5. Reboot -> "Administer Secure Boot" -> "Enforce Secure Boot" -> F10.
#
#   6. Confirm:
#        bootctl status    # Secure Boot: enabled (user)
#        sbctl status      # Setup Mode: Disabled, Secure Boot: Enabled
#
# Back up the keys afterwards (they're your root of trust — lose them and you
# can't sign new kernels):
#   sudo tar czf ~/secureboot-keys-$(date +%F).tar.gz /var/lib/sbctl
{ pkgs, lib, ... }:
{
  # Lanzaboote takes over from systemd-boot (which loader.nix enables).
  boot.loader.systemd-boot.enable = lib.mkForce false;

  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";

    # Preserve the "boot the last-used OS" behaviour from loader.nix. (If @saved
    # misbehaves under Lanzaboote, drop this to fall back to `default nixos-*`.)
    settings.default = "@saved";
  };

  # sbctl for key management + troubleshooting (`sbctl status`/`verify`).
  environment.systemPackages = [ pkgs.sbctl ];
}
