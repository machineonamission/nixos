# OpenCode on the desktop: the packages (package.nix) and the `opencode serve` user
# service. The generated config is hm-module.nix, shared with the other machines.
{
  lib,
  pkgs,
  inputs,
  ...
}:
let
  # bump: change the tag in flake.nix, then `nix flake update opencode`
  inherit (pkgs.stdenv.hostPlatform) system;
  opencodePkgs = inputs.opencode.packages.${system};
  inherit
    (import ./package.nix {
      inherit opencodePkgs;
      inherit (inputs.opencode.inputs.nixpkgs.legacyPackages.${system}) aws-lc;
    })
    opencode
    opencode-desktop
    ;
in
{
  imports = [ ./serve.nix ]; # `opencode serve` as a user service

  # the CLI comes from hm-module.nix
  environment.systemPackages = [ opencode-desktop ];

  # The desktop app downloads its browser and Office-preview engines at runtime; these
  # are the libraries nix-ld needs to start them.
  programs.nix-ld.libraries = opencode-desktop.passthru.nixLdLibraries;

  home-manager.users.melody = {
    imports = [ ./hm-module.nix ];
    m2.opencode.package = opencode;
  };
}
