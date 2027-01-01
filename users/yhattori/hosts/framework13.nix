# framework13 — host-specific home-manager additions.
{ pkgs, ... }:
{
  imports = [
    ../desktop/framework13.nix
  ];

  # ROCm visibility for the Framework 13 AMD GPUs (iGPU 890M + eGPU 9070 XT).
  home.packages = with pkgs; [
    rocmPackages.rocm-smi
    rocmPackages.rocminfo
  ];

  # Monitor/output-specific niri layout rules (main + vertical Dell monitors,
  # laptop panel) and the eDP-1 fallback bind. Included by config.kdl via the
  # optional `host.kdl` include so the shared config stays machine-agnostic.
  xdg.configFile."niri/host.kdl".text = ''
    // Discord, Beeper and Nimbra on the vertical monitor, stacked in one column.
    spawn-at-startup "messages" "--startup"

    // Dedicated "messages" workspace on the vertical monitor (Dell S2721D) for
    // the stacked Discord / Beeper / Nimbra layout.
    workspace "messages" {
        open-on-output "Dell Inc. DELL S2721D 1PVGP43"
    }

    window-rule {
        match app-id=r#"^(discord-ptb|Beeper|com\.riangle\.nimbra)$"#
        open-on-workspace "messages"
        default-column-width { proportion 1.0; }
    }

    // Main-monitor workspaces: "default" (T3 Code | Zen) above "gaming"
    // (Steam | Spotify).
    workspace "default" {
        open-on-output "Dell Inc. DELL S2721DGF FVM4093"
    }

    workspace "gaming" {
        open-on-output "Dell Inc. DELL S2721DGF FVM4093"
    }

    binds {
        // Re-enable the laptop panel before undocking the eGPU, so the desktop
        // has a display to fall back on when the external monitors drop.
        Mod+Shift+D { spawn "niri" "msg" "output" "eDP-1" "on"; }
    }
  '';
}
