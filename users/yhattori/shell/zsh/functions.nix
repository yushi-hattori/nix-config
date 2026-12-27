# Zsh — shell functions (multi-step commands + help).
#
# Multi-command helpers that don't fit the single-short-command alias model,
# plus a `help` function that prints the full alias/function cheat-sheet,
# grouped by topic.
{ constants, lib, ... }:
{
  programs.zsh.initContent = lib.mkAfter ''
    # pull-json <dst> <src...> — copy the first existing source into <dst> in
    # the repo, atomically, with keys sorted + pretty-printed (stable diffs).
    # No-op (returns 0) if none of the sources exist. Shared by the *-pull
    # helpers below.
    pull-json() {
      local dst="$1" src="" tmp
      shift
      while [ "$#" -gt 0 ]; do
        if [ -f "$1" ]; then src="$1"; break; fi
        shift
      done
      [ -n "$src" ] || return 0
      tmp="$dst.tmp"
      jq -S . "$src" > "$tmp" && mv "$tmp" "$dst"
    }
    # Copy the live DMS settings into the repo so home-manager can keep it
    # declarative (see users/yhattori/desktop/dms.nix). Run before every uphm.
    dms-pull() {
      pull-json \
        "${constants.nixConfigDir}/users/${constants.user.name}/desktop/dms/settings.json" \
        "$HOME/.config/dms/settings.json" \
        "$HOME/.config/DankMaterialShell/settings.json"
    }
    # Copy the live OpenChamber user profile into the repo so home-manager can
    # keep it declarative (see users/yhattori/ai/openchamber.nix). Run before
    # every uphm. Only preferences.json is pulled; settings.json and the
    # relay/git-credential identity files stay live-only (secrets + instance
    # state).
    openchamber-pull() {
      pull-json \
        "${constants.nixConfigDir}/users/${constants.user.name}/ai/openchamber/preferences.json" \
        "$HOME/.config/openchamber/preferences.json"
    }
    # Copy the live T3 Code settings into the repo (see users/yhattori/ai/t3code.nix).
    # Run before every uphm. settings.json, client-settings.json and
    # keybindings.json are pulled; only desktop-settings.json (window geometry)
    # stays live-only.
    t3-pull() {
      local d="${constants.nixConfigDir}/users/${constants.user.name}/ai/t3"
      pull-json "$d/settings.json" "$HOME/.t3/userdata/settings.json"
      pull-json "$d/client-settings.json" "$HOME/.t3/userdata/client-settings.json"
      pull-json "$d/keybindings.json" "$HOME/.t3/userdata/keybindings.json"
    }
    # Copy the live JuhRadial / OpenLogi configs into the repo (see
    # users/yhattori/services/juhradial-mx.nix and openlogi.nix). Run before
    # every uphm. The activation writes them back as real writable files and
    # re-applies the split overrides (JuhRadial radial only; OpenLogi rest).
    juhradial-pull() {
      pull-json \
        "${constants.nixConfigDir}/users/${constants.user.name}/services/juhradial/config.json" \
        "$HOME/.config/juhradial/config.json"
    }
    openlogi-pull() {
      local dst="${constants.nixConfigDir}/users/${constants.user.name}/services/openlogi/config.toml"
      [ -f "$HOME/.config/openlogi/config.toml" ] || return 0
      local tmp="$dst.tmp"
      cp "$HOME/.config/openlogi/config.toml" "$tmp" && mv "$tmp" "$dst"
    }
    upfw() { cd ${constants.nixConfigDir} && sudo nixos-rebuild switch --flake .#framework13; }
    uphm() { cd ${constants.nixConfigDir} && dms-pull && openchamber-pull && t3-pull && juhradial-pull && openlogi-pull && home-manager switch --flake .#yhattori@framework13 -b backup && niri msg action load-config-file; }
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
      echo "  upfw             rebuild system (nixos-rebuild)"
      echo "  uphm             rebuild home-manager (runs dms-pull + openchamber-pull + t3-pull + juhradial-pull + openlogi-pull first)"
      echo "  upall           upfw + uphm"
      echo "  update-bios     fwupdmgr update"
      echo "  update-t3code-nightly  bump T3 Code to the latest nightly (script)"
    }
  '';
}
