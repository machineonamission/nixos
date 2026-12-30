# PLACEHOLDER — regenerate on the tablet during install and paste the whole
# file over this one (runbook: ../../docs/meltab1-migration.md, step 5):
#
#   mount root at /mnt (XFS), ESP at /mnt/boot
#   nixos-generate-config --root /mnt
#   # keep boot.loader commented out (modules/hardware/surface-pro-11.nix owns boot)
#   cp /mnt/etc/nixos/hardware-configuration.nix hosts/meltab1/
#
# The values below keep the flake evaluable; the install WILL NOT BOOT
# with them. Do not `nixos-rebuild switch` before replacing this file.
{
  config,
  lib,
  modulesPath,
  ...
}:
{
  # modules/hardware/surface-pro-11.nix sets boot.initrd.includeDefaultModules
  # = false (custom kernel lacks some 7.2-final default modules), so this list
  # is authoritative. NVMe needs the Qualcomm PCIe PHY to enumerate the root
  # disk; force both modules to load before the root filesystem is mounted.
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
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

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
