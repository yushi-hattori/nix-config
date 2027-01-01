# Zsh — shell functions (multi-step commands + help).
#
# Multi-command helpers that don't fit the single-short-command alias model,
# plus a `help` function that prints the full alias/function cheat-sheet,
# grouped by topic.
{ constants, lib, ... }:
{
  programs.zsh.initContent = lib.mkAfter ''
    # Live app settings are pulled into the repo by the `settings-pull` script
    # (scripts/bin/settings-pull) before every rebuild. Thin per-app wrappers:
    dms-pull() { settings-pull dms; }
    openchamber-pull() { settings-pull openchamber; }
    t3-pull() { settings-pull t3; }
    juhradial-pull() { settings-pull juhradial; }
    openlogi-pull() { settings-pull openlogi; }
    nautilus-pull() { settings-pull nautilus; }
    mimeapps-pull() { settings-pull mimeapps; }
    files-pull() { settings-pull nautilus mimeapps; }

    # `home-manager` and `nixos-rebuild` are wrapped in ~/.local/bin (see
    # scripts/bin/) to run `settings-pull` first, so even direct/agent
    # invocations save the live settings before switching.
    upfw() { cd ${constants.nixConfigDir} && sudo nixos-rebuild switch --flake ".#$(hostname -s)"; }
    uphm() { cd ${constants.nixConfigDir} && home-manager switch --flake ".#${constants.user.name}@$(hostname -s)" -b backup && niri msg action load-config-file; }
    upall() { upfw && uphm; }
    update-bios() { fwupdmgr refresh --force && fwupdmgr get-updates && fwupdmgr update; }

    help() {
      echo "shell:"
      echo "  main            zellij attach --create main"
      echo "  ff              fastfetch"
      echo "  cd              z (zoxide)"
      echo "  ls/ll/la/lt     eza (icons/long/all/tree)"
      echo ""
      echo "network:"
      echo "  wifi            nmtui-go"
      echo "  login           open captive-portal login page"
      echo "  bt              bluetui"
      echo ""
      echo "dev:"
      echo "  lg              lazygit"
      echo "  v/vi/vim        nvim"
      echo ""
      echo "ai:"
      echo "  oc              opencode"
      echo ""
      echo "python:"
      echo "  conda/mamba     micromamba"
      echo "  deeplearning    conda activate deeplearning"
      echo ""
      echo "navigation:"
      echo "  repo            cd ~/Documents/repositories"
      echo "  temp            cd ~/Downloads/temp"
      echo "  ..              cd .."
      echo ""
      echo "functions:"
      echo "  dms-pull         copy live DMS settings into the repo"
      echo "  openchamber-pull copy live OpenChamber prefs into the repo"
      echo "  t3-pull          copy live T3 Code settings into the repo"
      echo "  juhradial-pull   copy live JuhRadial MX config into the repo"
      echo "  openlogi-pull    copy live OpenLogi config into the repo"
      echo "  nautilus-pull    copy live Files (Nautilus) + file-chooser settings into the repo"
      echo "  mimeapps-pull    copy live default-app associations into the repo"
      echo "  files-pull       nautilus-pull + mimeapps-pull"
      echo "  settings-pull    run all pulls above (per-machine; opt a component into shared in hosts/<host>/settings.shared)"
      echo "                   (also runs automatically before home-manager/nixos-rebuild)"
      echo "  upfw             rebuild system (nixos-rebuild; pulls settings first)"
      echo "  uphm             rebuild home-manager (pulls settings first)"
      echo "  upall           upfw + uphm"
      echo "  update-bios     fwupdmgr update"
      echo "  update-t3code-nightly  bump T3 Code to the latest nightly (script)"
    }
  '';
}
