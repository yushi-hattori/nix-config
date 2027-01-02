# nix-config (v2)

Declarative NixOS + home-manager configuration.

## Structure

```
flake.nix             entrypoint (inputs + outputs, one config per host)
constants.nix         shared values (system, user info, stateVersion, hosts)
inputs/               flake inputs, one file per input (auto-imported)
nixos/                system-wide configuration (NixOS)
  shared/             modules reusable across all machines
  machines/<host>/    per-machine config (hardware, boot, power, networking)
users/<user>/         per-user configuration (home-manager)
  hosts/<host>.nix    optional per-host home-manager additions
```

- **`nixos/`** is machine-scoped: `shared/` holds reusable modules, `machines/<host>/` holds what's unique to each box.
- **`users/<user>/`** is user-scoped: one folder per user, containing their home-manager config. `users/<user>/hosts/<host>.nix` is merged in for that host only.
- **Hosts** are listed in `constants.nix` under `hosts`. Each entry can enable per-host features (e.g. `egpu`, `localAi`) and toggle `lanzaboote`.
- **App settings** are pulled per machine into `users/<user>/hosts/<host>/settings/` by default. To share a component across machines via the legacy shared paths (`users/<user>/<rel>`), list it in `users/<user>/hosts/<host>/settings.shared` (one component per line, or `all`). Valid components: `dms openchamber t3 juhradial openlogi input-remapper nautilus mimeapps`.

Every category is a folder with a `default.nix` that only lists imports, plus one leaf file per concern.

## Usage

```sh
# system (uses the current hostname)
sudo nixos-rebuild switch --flake .#$(hostname -s)

# home-manager
home-manager switch --flake ".#$(whoami)@$(hostname -s)"

# or the shell helpers: upfw, uphm, upall
```
