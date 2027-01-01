# Generated on the tablet by nixos-generate-config (real disk UUIDs), then
# trimmed. The bootloader, kernel and every initrd module the SSD needs come
# from the surface-pro-11 flake input.
{ lib, ... }:
{
  fileSystems."/" = {
    device = "/dev/disk/by-uuid/6247de07-00c7-4e7f-a6a3-88207202e3e3";
    fsType = "xfs";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/F58E-5BEB";
    fsType = "vfat";
    options = [
      "fmask=0022"
      "dmask=0022"
    ];
  };

  swapDevices = [
    { device = "/dev/disk/by-uuid/715c1602-dca5-45e7-86f3-5114b7f041b6"; }
  ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
}
