# What every host with a graphical desktop shares (MelDesktop3 via ../default.nix,
# MelTab1 directly). Servers and the WSL laptop don't import this.
#
# Apps go in ../../home/desktop.nix. Only things that need a NixOS option belong
# here. The host still sets up home-manager itself (useGlobalPkgs, its own home).
{ inputs, ... }:
{
  # NixOS option instead of a home-manager package: Plasma 6 adds its browser
  # integration (media controls, downloads in the tray) to this one.
  programs.firefox.enable = true;

  home-manager = {
    extraSpecialArgs = { inherit inputs; };
    users.melody.imports = [ ../../home/desktop.nix ];
  };
}
