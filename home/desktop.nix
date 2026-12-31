# Shared by every host with a graphical desktop (MelDesktop3 x86_64, MelTab1
# aarch64), on top of each host's own home. THE place for "I want this app
# everywhere"; wired in by ../modules/desktop/common.nix.
#
# Anything here must exist on both architectures. For x86_64-only packages:
#   ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [ ... ]
# Firefox is in common.nix (NixOS option, so Plasma can hook into it).
{
  inputs,
  pkgs,
  ...
}:
let
  # The flake only builds x86_64 (on its own pinned nixpkgs with unfree allowed);
  # aarch64 gets our own package of the arm64 binaries.
  sunbird =
    if pkgs.stdenv.hostPlatform.isx86_64 then
      inputs.sunbird-flake.packages.x86_64-linux.sunbird
    else
      pkgs.callPackage ../modules/programs/sunbird/package.nix { };
in
{
  imports = [
    # Declarative user flatpaks (services.flatpak.packages). Follows the system's
    # services.flatpak.enable, so it is a no-op in MelDesktop3's headless mode.
    inputs.nixos-flatpak.homeManagerModules.nix-flatpak
    ./spotify.nix # flatpak on x86_64, web player on aarch64
  ];

  home.packages = [
    sunbird # Discord Phoenix + Sunbird client mod
    pkgs.posy-cursors # Posy's Improved Cursors (share/icons/Posy_Cursor*)
    pkgs.atkinson-hyperlegible-next # 2024 revision of Atkinson Hyperlegible
  ];

  programs.zed-editor = {
    enable = true;
    installRemoteServer = true;
  };
}
