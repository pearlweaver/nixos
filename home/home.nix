{ config, pkgs, inputs, ... }: {
  imports = [
    ./modules/niri.nix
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
    ./modules/perla.nix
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
