# Declarative disk layout for MelServer2's 2 TB Toshiba HDD.
# WARNING: a fresh disko install wipes this disk. Preparation/builds do not run it.
#
# Btrfs gives checksums/scrub for important photos. zstd helps the Nix store;
# metadata is DUP'd on the single disk, while photo data remains single-copy.
# /home and /var/lib/immich are separate subvolumes for later targeted backups.
{
  disko.devices.disk.sda = {
    device = "/dev/disk/by-id/ata-TOSHIBA_DT01ACA200_17JJ8JTAS";
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot/efi";
          };
        };
        # A partition avoids Btrfs swapfile footguns and covers ML bursts.
        swap = {
          size = "16G";
          content = {
            type = "swap";
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [
              "-m"
              "dup"
              "-d"
              "single"
            ];
            subvolumes = {
              "@root" = {
                mountpoint = "/";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "@home" = {
                mountpoint = "/home";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "@immich" = {
                mountpoint = "/var/lib/immich";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
            };
          };
        };
      };
    };
  };
}
