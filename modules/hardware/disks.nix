# Internal disks + filesystem tools.
#   nvme1n1 2TB  -> /, /boot, swap (XFS root)
#   nvme0n1 1TB  -> /mnt/scratch (pool survivor, untrusted, disposable)
#   sda   WD Red 8TB -> sda2 = old decrypted NTFS (kept for now),
#                      sda3 = LUKS2 -> btrfs, mounted at /mnt/hdd
# HDD migration notes: docs/storage-migration.md
{ pkgs, ... }:
{
  # Logs SMART changes to the journal and wall()s on failure. Plasma's own
  # disk-health notifier (plasma-disks, via udisks) covers the desktop popup.
  # Self-tests: short daily 02:00, long on the 1st of the month 03:00 (the
  # long test on the 8TB HDD takes ~13 h; it runs in the background).
  services.smartd = {
    enable = true;
    defaults.autodetected = "-a -o on -S on -n standby,q -s (S/../.././02|L/../01/./03)";
  };

  environment.systemPackages = with pkgs; [
    smartmontools # smartctl
    nvme-cli
    btrfs-progs
    compsize # actual on-disk size of compressed btrfs files
  ];

  # WD Red data hoard (sda3): unlock in the initrd with a keyfile, then mount.
  # /etc/secrets/hdd.key is created on the running system (never in git) and
  # appended to the initrd by systemd-boot (boot.initrd.secrets). The initrd
  # copies secrets before cryptsetup-pre.target, so boot needs no passphrase.
  # Caveat: root is unencrypted and the key is in the initrd/ESP, so a stolen
  # whole machine exposes the HDD; the HDD alone stays encrypted. A boot
  # passphrase prompt is the stricter alternative.
  boot.initrd.luks.devices.hdd-data = {
    device = "/dev/disk/by-uuid/52b6ed74-2ff6-4ded-ad7e-b11c01e8c30e";
    keyFile = "/etc/secrets/hdd.key";
  };
  boot.initrd.secrets = {
    "/etc/secrets/hdd.key" = null;
  };

  fileSystems."/mnt/hdd" = {
    device = "/dev/mapper/hdd-data";
    fsType = "btrfs";
    # compress=zstd is a mount-time default for new writes; existing files stay
    # uncompressed until rewritten. zstd:3 = good ratio; CPU stays idle vs HDD.
    # nofail = boot continues if the HDD is disconnected.
    options = [
      "compress=zstd:3"
      "noatime"
      "nofail"
    ];
  };

  # Monthly checksum scrub catches bitrot before it becomes data loss.
  services.btrfs.autoScrub.enable = true;
}
