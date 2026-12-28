# systemd-boot and the filesystems used by hosts/server/melserver2/disk.nix.
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.efi.efiSysMountPoint = "/boot/efi";
  boot.supportedFilesystems = [ "btrfs" ];

  # Keep the built-in UVC camera available across kernel updates.
  boot.kernelModules = [ "uvcvideo" ];
}
