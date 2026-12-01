{ config, pkgs, lib, ... }: {
  services.printing.enable = true;

  # HPLIP supplies the hpcups driver plus hp-setup/hp-info. The LaserJet Pro
  # MFP M26nw is a host-based device that needs HP's proprietary plugin, so
  # use hplipWithPlugin instead of plain hplip. allowUnfree is already set in
  # system/configuration.nix, which this needs.
  services.printing.drivers = [ pkgs.hplipWithPlugin ];

  # The lp group is what lets lpadmin/hp-setup manage queues without a
  # PolicyKit prompt. extraGroups is concatenated across modules, so this
  # adds to the list in system/modules/users.nix rather than replacing it.
  users.users.thedreamdev.extraGroups = [ "lp" ];
}
