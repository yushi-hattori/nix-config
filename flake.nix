{
  description = "yhattori's NixOS configuration (v2)";

  # Flake inputs. NOTE: the flake evaluator requires `inputs` to be a *literal*
  # attrset — an `import` (of individual files or a computed set) is rejected as
  # a lazy thunk. So specs live inline here, not in inputs/*.nix.
  inputs = {
    # primary package set (unstable); `stable` is nixpkgs-stable below
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # pinned stable channel, backs the stable-packages overlay (pkgs.stable.*)
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";

    # Kernel input. Was pinned to a known-good rev (7.1.2) because nixpkgs'
    # 7.2.x kernel-panicked on this Framework 13 ~1 min after boot. Now tracking
    # nixos-unstable again to test whether a newer kernel (7.3+) fixes both the
    # boot panic and the s2idle suspend hang. If it panics again, revert to the
    # last known-good rev below.
    nixpkgs-kernel.url = "github:nixos/nixpkgs/nixos-unstable";
    # last known-good: github:nixos/nixpkgs/65179426c83bb3f6bc14898b42ea1c6f01d374b0

    # per-user config
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Framework 13 AMD + common cpu/gpu/ssd profiles
    hardware.url = "github:nixos/nixos-hardware";

    # Secure Boot (Lanzaboote) — signs kernel/initrd/systemd-boot with our own
    # keys so the firmware can enforce Secure Boot. Tracked to a stable release
    # tag (not HEAD) so the signing interface doesn't drift out from under us.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # declarative flatpak (Zoom, Bambu Studio)
    nix-flatpak.url = "github:gmodena/nix-flatpak?ref=v0.6.0";

    # Google Antigravity agentic IDE (google-antigravity-cli via overlay)
    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Zen browser (twilight home module)
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # OpenChamber web UI for OpenCode (nixosModules.openchamber). Upstream now
    # builds its bun deps via bun2nix (no more stale hashes.json) and pins
    # opencode consistently, so we follow its opencode input as-is instead of
    # overriding it. The desktop's Electron/GPU customization lives in
    # overlays/openchamber.nix.
    openchamber.url = "github:openchamber/openchamber";

    # DankMaterialShell — desktop shell for niri (stable branch)
    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # dsearch — indexed filesystem search (backs DMS's launcher file search)
    dsearch = {
      url = "github:duxlabs-dev/dux-search";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # JuhRadial MX — radial menu + Logitech MX control for Linux. Its overlay
    # supports niri natively via gtk4-layer-shell (unlike OpenLogi's GPUI/Wayland
    # overlay). NixOS module: services.juhradial-mx.
    juhradial-mx = {
      url = "github:JuhLabs/juhradial-mx";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      lanzaboote,
      ...
    }@inputs:
    let
      lib = nixpkgs.lib;
      constants = import ./constants.nix;
      overlays = import ./overlays { inherit inputs; };
      hostNames = builtins.attrNames constants.hosts;

      # Per-host constants: shared values plus the host's own entry. Modules
      # keep reading `constants.hostname` / `constants.user` as before.
      mkConstants =
        hostname:
        constants
        // {
          inherit hostname;
          host = constants.hosts.${hostname};
        };

      homeOverlays = [
        overlays.stable-packages
        overlays.nmtui-go
        overlays.openchamber
        overlays.juhradial-mx
        overlays.qtengine
        overlays.t3code-nightly
        inputs.antigravity-nix.overlays.default
      ];
    in
    {
      nixosConfigurations = lib.genAttrs hostNames (
        hostname:
        let
          host = constants.hosts.${hostname};
          c = mkConstants hostname;
        in
        nixpkgs.lib.nixosSystem {
          system = constants.system;
          specialArgs = {
            inherit inputs;
            constants = c;
          };
          modules = [
            ./nixos/machines/${hostname}
            {
              nixpkgs.config.allowUnfree = true;
              nixpkgs.overlays = [
                overlays.openchamber
                overlays.juhradial-mx
                overlays.xwayland-satellite-dark
              ];
            }
          ]
          ++ lib.optional (host.lanzaboote or false) lanzaboote.nixosModules.lanzaboote;
        }
      );

      homeConfigurations = lib.listToAttrs (
        map (
          hostname:
          let
            c = mkConstants hostname;
            hostModule = ./users/${constants.user.name}/hosts/${hostname}.nix;
          in
          lib.nameValuePair "${constants.user.name}@${hostname}" (
            home-manager.lib.homeManagerConfiguration {
              pkgs = import nixpkgs {
                system = constants.system;
                config.allowUnfree = true;
                overlays = homeOverlays;
              };
              extraSpecialArgs = {
                inherit inputs;
                constants = c;
              };
              modules = [
                ./users/${constants.user.name}
              ]
              ++ lib.optional (builtins.pathExists hostModule) hostModule;
            }
          )
        ) hostNames
      );
    };
}
