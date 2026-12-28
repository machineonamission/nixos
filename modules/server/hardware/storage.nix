# Monitor the photo disk and scrub Btrfs checksums periodically.
{ pkgs, ... }:
{
  services.smartd.enable = true;
  services.btrfs.autoScrub.enable = true;
  environment.systemPackages = [
    pkgs.btrfs-progs
    pkgs.smartmontools
  ];
}
