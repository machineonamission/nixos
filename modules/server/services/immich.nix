# Immich stores its media on the @immich Btrfs subvolume on the 2 TB HDD.
# PostgreSQL uses a unix socket, so no database secret is needed.
{
  services.immich = {
    enable = true;
    host = ""; # all interfaces; the host firewall remains enabled
    port = 2283;
    openFirewall = true;
    mediaLocation = "/var/lib/immich";
    accelerationDevices = [ "/dev/dri/renderD128" ];
  };
}
