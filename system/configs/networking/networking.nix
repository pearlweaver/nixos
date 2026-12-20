{ config, pkgs, ... }: {
  imports = [
    ./services/tailscale.nix
    ./services/adguard-home.nix
    ./services/navidrome.nix
    ./services/avahi.nix
    ./services/nginx.nix
    # ./services/minecraft.nix
  ];

  networking.hostName = "nixos";
  networking.networkmanager.enable = true;
  networking.nftables.enable = false;

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 80 443 3000 25565 9000 8000 8010 9001 ];
    allowedUDPPorts = [ 53 ];
    trustedInterfaces = [ "tailscale0" ];
  };

  networking.hosts = {
    "127.0.0.1" = [
      "notebook.local"
      "immich.local"
      "adguard.local"
      "navidrome.local"
    ];
  };

  # Enabling dns cache
  services.nscd.config = ''
    enable-cache            hosts           yes
    positive-time-to-live   hosts           3600
    negative-time-to-live   hosts           20
    shared                  hosts           yes
  '';
}
