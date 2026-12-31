# Generated on the tablet by nixos-generate-config (real disk UUIDs), then
# trimmed. The bootloader, kernel and boot-critical initrd modules come from
# the surface-pro-11 flake input, which also sets
# boot.initrd.includeDefaultModules = false.
{
  config,
  lib,
  modulesPath,
  ...
}:
{
  # Merged with the surface-pro-11 module's lists (tcsrcc, gpucc, PCIe PHY).
  # xhci_pci/USB_HID/HID_GENERIC/XFS are all =y in the sp11 kernel config.
  boot.initrd.availableKernelModules = [
    "nvme"
    "phy_qcom_qmp_pcie"
    "usb_storage"
    "uas"
  ];
  boot.initrd.kernelModules = [
    "nvme"
    "phy_qcom_qmp_pcie"
  ];

  fileSystems."/" =
    { device = "/dev/disk/by-uuid/6247de07-00c7-4e7f-a6a3-88207202e3e3";
      fsType = "xfs";
    };

  fileSystems."/boot" =
    { device = "/dev/disk/by-uuid/F58E-5BEB";
      fsType = "vfat";
      options = [ "fmask=0022" "dmask=0022" ];
    };

  swapDevices =
    [ { device = "/dev/disk/by-uuid/715c1602-dca5-45e7-86f3-5114b7f041b6"; }
    ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
}
