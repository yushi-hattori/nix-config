{
  imports = [
    # ./openchamber.nix  # disabled: redundant with the desktop app (each spawns its own opencode server)
    ./auto-timezone.nix
    ./captive-portal.nix
    ./printing.nix
    ./waydroid.nix
    ./nix-ld.nix
    ./nix-gc.nix
  ];
}
