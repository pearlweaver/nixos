# AGENTS.md

Notes for AI agents working in this repo. Everything here was verified against
the tree; if something looks stale, check it rather than trusting it.

## What this is

A single-user NixOS + home-manager flake for one laptop (`hostName = "nixos"`,
user `thedreamdev`). System and home are **switched independently** — nothing in
`system/` imports `home/`, and home-manager is not wired into NixOS.

```
flake.nix                  the only top-level entry point; declares all 4 configs
system/configuration.nix   NixOS root
system/modules/            flat, single-concern feature modules
system/configs/            grouped service clusters with their own imports/
home/home.nix              home-manager root (Niri + Noctalia)
home/home-ryoku.nix        home-manager root (Hyprland + Ryoku)
home/modules/              aggregator/feature modules
home/modules/sekaipop-phone.nix  SekaiPop's phone shell for niri — DISABLED, not imported
home/modules/sekaipop-phone/     its shell.qml
home/configs/<app>/        per-app modules, each with a themes/ subdir
pkgs/                      custom packages (overlaid onto pkgs)
secrets/                   sops-encrypted YAML — committed
shells/                    dead code, see gotchas
configs/                   orphaned raw assets, see gotchas
```

## Build and verify

```sh
rebuild-nix         # sudo nixos-rebuild switch --flake .#nixos
rebuild-nix-ryoku   # sudo nixos-rebuild switch --flake .#ryoku
rebuild-home        # home-manager switch --flake .#thedreamdev
rebuild-home-ryoku  # home-manager switch --flake .#thedreamdev-ryoku
```

These are fish aliases in `home/configs/fish/fish.nix`. Run them from
`~/nixos-config` — several modules hardcode that absolute path.

**Almost every change is home-manager, not NixOS.** If you touch `home/`, you
need `rebuild-home`, not `rebuild-nix`. The names are misleading: `nixos` and
`ryoku` are *desktop profiles* for the same machine, not two hosts.

There is **no CI, no linters, no formatter, and no `checks` output** in this
flake. Verification is `nix flake show`, a dry-build, and — for Perla —
`bash ~/perla-app/tests/run.sh`. Don't invent a `nix flake check` gate; it
covers almost nothing.

## The two `pkgs` universes (biggest structural trap)

`flake.nix` builds a `pkgs` with custom overlays and passes it **only to the
two home-manager outputs** (`inherit pkgs`). The `nixosConfigurations` are built
via `nixpkgs.lib.nixosSystem` and never see it. Then `system/configuration.nix`
defines a *second, separate* overlay set.

Result: `brave-origin`, `rose-pine-gtk-theme`, and the `aseprite` fmt pin exist
for home only. Adding an overlay in one place does **not** make it available in
the other, and the two lists must be kept in sync by hand. `allowUnfree` is
also set in both files, and their `permittedInsecurePackages` differ.

## Nix conventions here

- 2-space indent, double-quoted strings, trailing `;`, unquoted relative import
  paths (`./modules/boot.nix`) with a leading `.` on every one.
- Blank line between the `imports` block and the settings block.
- Modules are flat `{ config, pkgs, lib, inputs, ... }: { ... }` — no `let`.
  A comment line *above* the function header is a deliberate style used in a few
  files (e.g. `home/configs/fastfetch/fastfetch.nix`).
- **Rich "why" comments are the norm, not noise.** Most non-obvious lines carry a
  comment explaining the constraint. Match it. Commented-out config
  (`minecraft.nix`, the lazymc block) is intentionally preserved — it is
  load-bearing history. Don't "clean it up".
- `ryokuSession` is a boolean passed via `extraSpecialArgs`, **not**
  `_module.args`, because reading it in `imports` would recurse infinitely.
  Consume it as `{ ryokuSession ? false, ... }:` and gate with
  `lib.optionals`. `home/modules/apps.nix` is the only aggregator that imports
  `home/configs/*` — `home.nix` never does.
- `home/configs/<app>/<app>.nix` is a thin session switcher that imports
  `themes/<session>.nix`. Add app config to the theme, not the dispatcher.
- **`.force = true` is required** on any `xdg.configFile` / `home.file` that
  manages a path a dotfile already exists at, or the build fails on collision.
- The `ryoku` NixOS output fights the shared `system/configuration.nix` with
  inline `lib.mkForce` overrides for niri/plasma6/`XDG_CURRENT_DESKTOP`. Editing
  `system/modules/desktop.nix` or `system/configs/services/services.nix` can
  break the `ryoku` generation silently. Some settings are also declared twice,
  once in each of those files.

## The phone on niri (disabled)

`home/modules/sekaipop-phone.nix` used to run SekaiPop's Quick Panel (the
SekaiPop phone) as a **second, tiny Quickshell shell** (`qs -c sekaipop-phone`)
on the Niri + Noctalia session, owning `org.freedesktop.Notifications` and the
wallpaper. It is **currently disabled**: `home/home.nix` does not import it, so
Noctalia is again the only background and the only notification daemon
(`[wallpaper].enabled = true`, `[notification].enable_daemon = true` in
`home/modules/noctalia.nix`). Noctalia also owns the palette, derived from its
wallpaper (`theme.source = "wallpaper"`).

The module, `shell.qml` and the `niri.nix` binds/layer rule are **commented out,
not deleted**, so restoring the phone is a small, explicit change. To bring it
back: un-comment the import in `home.nix`, the startup/binds/layer rule in
`home/modules/niri.nix`, and re-disable Noctalia's wallpaper and notification
daemon in `home/modules/noctalia.nix`. Keep those toggles in sync with the
module.

- Its QML is `pkgs.sekaipop`'s tree, symlinked around `home/modules/sekaipop-phone/shell.qml`.
- Every patch in `pkgs/sekaipop/phone-niri.patch` is gated on
  `NiriWorkspaces.running`, so the Hyprland `sekaipop` profile is unchanged.
  Do not add an ungated patch.
- Lock and sleep go through `noctalia msg session lock` (the phone has no lock
  surface of its own).

## Secrets

sops-nix, age identity derived from `/home/thedreamdev/.ssh/id_ed25519`
(declared in `system/modules/sops.nix` on the system side, and inside the
Perla module of the `perla` flake input at `~/perla-app` for home-manager).
`age`/`sops`/`ssh-to-age` are installed system-wide, so sops works without
activating the flake.

`secrets/*.yaml` are committed encrypted. `.sops.yaml` has `creation_rules` for
`perla.yaml` and `perla-tokens.yaml` but **not** for `immich.yaml` — adding a key
there fails with "no matching creation rules found" unless you pass `--age`
explicitly. Never print decrypted values.

---

# Perla (external repo)

Perla is a local AI companion reachable from a hotkey, a wake word, the web UI,
and a phone over Tailscale. The app and its home-manager module live in their
own repo at **`~/perla-app`** (its own git repo, not this one). This repo only
consumes and runs it.

- `~/perla-app` holds the daemon, the MCP servers, the prompts, the UI sources,
  the tests, and `perla.nix` — the module that deploys all of it. Its
  `README.md` is the detailed documentation (tier model, safety model, vault,
  HTTP surface, UI build). Read it there rather than duplicating it here.
- Its runtime prompt is `tier1-instructions.md`, deployed as
  `~/.config/perla/AGENTS.md`. That file is Perla's system prompt, **not** a
  dev guide, and it is deliberately not named `AGENTS.md` in the source tree.
- This repo wires it in: `flake.nix` declares the `perla` input
  (`path:/home/thedreamdev/perla-app`), and the three home profiles import
  `(import "${inputs.perla}/perla.nix" { perlaSecretsDir = ../secrets; })`.
  The module is curried because the sops-encrypted secrets stay here.
- **After editing (or committing) anything in `~/perla-app`, run
  `nix flake update perla` before rebuilding.** The flake lock pins the input
  by content hash (git state included), so the rebuild silently uses the old
  copy otherwise. The rebuild aliases do not do this for you.
- Perla is home-manager only: every Perla change needs one of the home
  rebuilds, never `rebuild-nix`.
- Runtime paths are unchanged by the move: binaries in `~/.local/bin/perla*`,
  config in `~/.config/perla/`, the user systemd units, and the vault at
  `~/Documents/Obsidian/PerlaNew`.
- `perla-companion.py` still references `~/nixos-config` at runtime for its
  scoped commands (e.g. `rebuild_nixos`), so that path must keep existing.
- Tests: `bash ~/perla-app/tests/run.sh`. One suite, `test_scales.sh`, reads
  `system/modules/fonts.nix` from this repo through `NIXOS_CONFIG` (default
  `~/nixos-config`).

## Gotchas

- `shells/shell.nix` is **dead** — not imported, and it `builtins.fetchTarball`s
  a pinned nixpkgs instead of following the flake. The real shells are the
  `devShells` in `flake.nix` (`nix develop`, `nix develop .#python`).
- `pkgs/sf-pro-fonts/` is unreferenced by any overlay.
- `configs/` at the repo root is **not** `home/configs/`. Nearly all of it is
  orphaned (kitty.conf, init.vim, fastfetch assets) — nvim is configured through
  nixvim and kitty's theme is generated by Noctalia. Only one file is referenced,
  by absolute path. Don't go looking there.
- `programs.home-manager.enable = true;` in `home/home.nix` is not a real
  home-manager option; it has no effect. Don't propagate it.
- `system/hardware-configuration.nix` is a generated, committed,
  machine-specific artifact. Don't edit it.
- `home/home-ryoku.nix` intentionally lacks the three `.force = true` lines that
  `home/home.nix` has. That difference is deliberate.
- `docs/` and `.superpowers/` are gitignored local scratch. Don't force-add
  them. The old README is still the nixos-generate-config default and is
  inaccurate — this file supersedes it.
