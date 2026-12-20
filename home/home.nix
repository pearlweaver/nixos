{ config, pkgs, inputs, ... }: {
  imports = [
    ./modules/niri.nix
    ./modules/focus-music.nix
    ./modules/noctalia.nix
    ./modules/app-themes.nix
    # Disabled: the SekaiPop phone is no longer part of the Noctalia session.
    # Noctalia owns the wallpaper, notifications and theming again. The module
    # and its shell.qml are kept (not deleted); re-add this import to restore
    # the phone, and re-comment the three toggles in noctalia.nix and the
    # startup/binds in niri.nix.
    # ./modules/sekaipop-phone.nix
    ./modules/apps.nix
    ./modules/packages.nix
    ./modules/xdg.nix
    # Perla is an external flake input now (repo: ~/perla-app). Its module is
    # curried: the outer call supplies the sops secrets directory, which stays
    # in this repo. Same import in home-chillpill.nix and home-sekaipop.nix.
    (import "${inputs.perla}/perla.nix" { perlaSecretsDir = ../secrets; })
    ./modules/flutter.nix
    ./modules/cod-clients.nix
  ];

  home.username = "thedreamdev";
  home.homeDirectory = "/home/thedreamdev";
  home.stateVersion = "25.11";

  xdg.configFile.niri-config.force = true;
  xdg.configFile."gtk-4.0/gtk.css".force = true;
  home.file."${config.xdg.configHome}/starship.toml".force = true;

  programs.home-manager.enable = true;
}
