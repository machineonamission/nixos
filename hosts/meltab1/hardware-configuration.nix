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

  fileSystems."/" = {
    device = "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
    fsType = "xfs";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/00000000";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  swapDevices = [
    { device = "/dev/disk/by-uuid/11111111-1111-1111-1111-111111111111"; }
  ];
}
