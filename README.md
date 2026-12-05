# NixOS Config

A personal NixOS and [home-manager](https://github.com/nix-community/home-manager) flake for one laptop, tracking `nixos-unstable`. System and home configurations are switched separately. The `nixos` and `sekaipop` outputs are two desktop profiles for the same machine; there is only one host.

Every input is pinned in `flake.lock`, so a rebuild gives the same result until you run `nix flake update`.

## Contents

Niri with Noctalia is the daily session. Niri is a scrollable tiling compositor, and Noctalia is a Quickshell-based panel that builds its colour palette from the wallpaper.

SekaiPop is a Hyprland and Quickshell desktop shell. It has its own system and home generation, so the Niri setup stays untouched. ChillPill is a Niri pill bar themed with matugen, built as a separate home generation.

Perla is a local voice and text assistant built on OpenCode. It has speech-to-text, text-to-speech, MCP servers, and systemd user units. The flake also uses sops-nix for secrets and overlays a few custom packages onto nixpkgs.

## Configurations

| Kind   | Output                    | Description                                       |
| ------ | ------------------------- | ------------------------------------------------- |
| System | `.#nixos`                 | Niri and Noctalia session                         |
| System | `.#sekaipop`              | Hyprland and SekaiPop shell                       |
| Home   | `.#thedreamdev`           | home-manager side of the Niri session             |
| Home   | `.#thedreamdev-sekaipop`  | home-manager side of the SekaiPop session         |
| Home   | `.#thedreamdev-chillpill` | Niri and ChillPill pill bar with matugen theming  |

## Switching

The fish aliases in `home/configs/fish/fish.nix` are the short route. Each one runs `cd ~/nixos-config` first, because several modules hardcode that path.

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

The same switches without the aliases:

```sh
sudo nixos-rebuild switch --flake .#nixos
home-manager switch --flake .#thedreamdev
```

Most everyday changes are under `home/` and need only a home-manager switch. Anything in `system/` needs a `nixos-rebuild`.

## Layout

```
flake.nix                  all inputs and outputs; the only top-level entry point
flake.lock                 pinned revisions of every input

system/
  configuration.nix        NixOS root
  modules/                 single-concern modules (boot, audio, desktop, sops, ...)
  configs/                 grouped service clusters and their imports
  hardware-configuration.nix   generated for this machine; do not edit

home/
  home.nix                 home-manager root for the Niri and Noctalia session
  home-sekaipop.nix        home-manager root for the SekaiPop session
  home-chillpill.nix       home-manager root for the ChillPill session
  modules/                 aggregator modules, Niri, Noctalia, Perla, packages
  configs/<app>/           per-app config, with per-session themes
pkgs/                      custom packages overlaid onto nixpkgs
secrets/                   sops-encrypted YAML (safe to commit)
```

## Custom packages

The flake overlays these packages onto nixpkgs for the home profiles.

| Package               | Description                                                     |
| --------------------- | --------------------------------------------------------------- |
| `rose-pine-gtk-theme` | Rose Pine GTK theme                                             |
| `google-sans-flex`    | Font used by the desktop configs                                |
| `sekaipop`            | Stages SekaiPop's QML and Hyprland tree into the store          |
| `horizon-launcher`    | Horizon game launcher                                           |
| `flutter`             | Rebuilt from a vendored `data.json`, since nixpkgs lags upstream |
| `chillpill`           | Wraps the upstream flake package with its lockscreen script     |

Brave Origin used to be packaged here. nixpkgs now packages it, so it is no longer in this list.

Some of them are also top-level outputs, so you can build them without a full home-manager generation:

```sh
nix build .#sekaipop
nix build .#google-sans-flex
```

## Secrets

Secrets are managed with [sops-nix](https://github.com/Mic92/sops-nix). The age identity is derived from the machine's SSH key. Commit only the encrypted `secrets/*.yaml` files. If you add a key to a file that has no matching `creation_rules` entry, pass `--age` explicitly.

## Development shells

```sh
nix develop          # C++ / raylib (same as .#cpp)
nix develop .#cpp
nix develop .#python # pandas, numpy, matplotlib, scipy, scikit-learn, ...
```

## Credits

The desktop shell comes from [SekaiPop](https://github.com/Blapples/SekaiPop), and the Niri pill bar comes from [ChillPill-Shell](https://github.com/LUCKYS1NGHH/ChillPill-Shell).

## License

MIT License. See [LICENSE](LICENSE) for details.