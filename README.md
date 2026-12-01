# NixOS Config

A personal NixOS + [home-manager](https://github.com/nix-community/home-manager) flake for one
laptop, tracking `nixos-unstable`. System and home are switched **independently** — the
`nixos` and `sekaipop` outputs are two desktop profiles for the same machine, not two hosts.

Every dependency is pinned in `flake.lock`, so a rebuild is reproducible until you deliberately
run `nix flake update`.

## What's in it

- **Niri + Noctalia** as the daily driver: scrollable tiling, a Quickshell-based panel, and a
  wallpaper-derived colour palette.
- **SekaiPop** — a Hyprland + Quickshell desktop shell, exposed as its own system and home
  generation without touching the Niri setup.
- **ChillPill** — a Niri pill bar with matugen theming, exposed as a separate home generation.
- **Perla** — a local voice/text assistant built on OpenCode, with speech-to-text,
  text-to-speech, MCP servers and systemd user units.
- **sops-nix** secrets and a handful of custom packages overlaid onto nixpkgs.

## Configurations

| Kind   | Output                    | What it is                                                              |
| ------ | ------------------------- | ----------------------------------------------------------------------- |
| System | `.#nixos`                 | Niri + Noctalia session                                                  |
| System | `.#sekaipop`              | Hyprland + SekaiPop shell                                                |
| Home   | `.#thedreamdev`           | home-manager side of the Niri session                                    |
| Home   | `.#thedreamdev-sekaipop`  | home-manager side of the SekaiPop session                                |
| Home   | `.#thedreamdev-chillpill` | Niri + ChillPill pill bar with matugen theming                           |

## Switching

The fish aliases defined in `home/configs/fish/fish.nix` are the short path. They all `cd` into
`~/nixos-config` first, because several modules hardcode that absolute path.

```sh
# system (needs sudo)
rebuild-nix              # sudo nixos-rebuild switch --flake .#nixos
rebuild-sekaipop         # sudo nixos-rebuild switch --flake .#sekaipop

# home (no sudo)
rebuild-home             # home-manager switch --flake .#thedreamdev
rebuild-noctalia         # same as rebuild-home
rebuild-home-sekaipop    # home-manager switch --flake .#thedreamdev-sekaipop
rebuild-chillpill        # home-manager switch --flake .#thedreamdev-chillpill
```

Without the aliases:

```sh
sudo nixos-rebuild switch --flake .#nixos
home-manager switch --flake .#thedreamdev
```

Most day-to-day changes live under `home/` and only need a home-manager switch. Changing
anything in `system/` requires a `nixos-rebuild`.

## Layout

```
flake.nix                  all inputs and outputs; the only top-level entry point
flake.lock                 pinned revisions of every input

system/
  configuration.nix        NixOS root
  modules/                 single-concern modules (boot, audio, desktop, sops, …)
  configs/                 grouped service clusters and their imports
  hardware-configuration.nix   generated for this machine — do not edit

home/
  home.nix                 home-manager root for the Niri + Noctalia session
  home-sekaipop.nix        home-manager root for the SekaiPop session
  home-chillpill.nix       home-manager root for the ChillPill session
  modules/                 aggregator modules, Niri, Noctalia, Perla, packages
  configs/<app>/           per-app config, with per-session themes
pkgs/                      custom packages overlaid onto nixpkgs
secrets/                   sops-encrypted YAML (safe to commit)
```

## Custom packages

The flake overlays these onto nixpkgs for the home profiles:

| Package             | Why it exists                                                        |
| ------------------- | -------------------------------------------------------------------- |
| `brave-origin`      | Brave Origin, not packaged in nixpkgs                                 |
| `rose-pine-gtk-theme` | Rose Pine GTK theme                                                |
| `google-sans-flex`  | Font used by the desktop configs                                      |
| `sekaipop`          | Stages SekaiPop's QML/Hyprland tree into the store                    |
| `horizon-launcher`  | Horizon game launcher                                                 |
| `flutter`           | Rebuilt from a vendored `data.json`, since nixpkgs lags upstream      |
| `chillpill`         | Wraps the upstream flake package with its lockscreen script           |

Some are exposed as top-level outputs so they can be built or checked without a whole
home-manager generation:

```sh
nix build .#sekaipop
nix build .#google-sans-flex
```

## Secrets

Secrets are managed with [sops-nix](https://github.com/Mic92/sops-nix). The age identity is
derived from the machine's SSH key, and `secrets/*.yaml` are committed **encrypted** — never
commit plaintext. Adding a key to a file without a matching `creation_rules` entry requires
passing `--age` explicitly.

## Development shells

```sh
nix develop          # C++ / raylib (same as .#cpp)
nix develop .#cpp
nix develop .#python # pandas, numpy, matplotlib, scipy, scikit-learn, …
```

## Credits

- [SekaiPop](https://github.com/Blapples/SekaiPop) — the Hyprland + Quickshell desktop shell.
- [ChillPill-Shell](https://github.com/LUCKYS1NGHH/ChillPill-Shell) — the Niri pill bar.
