# GUI apps / programs with their own NixOS modules (all modes). MelDesktop3 only;
# apps for every desktop host (firefox, zed, ...): ../desktop/common.nix.
{
  programs.steam.enable = true;
  programs.kdeconnect.enable = true;
  services.onedrive.enable = true; # uni files, user-level service
}
