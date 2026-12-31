# mDNS makes MelServer2 and the LVA discoverable without LAN addresses in config.
{ config, ... }:
{
  services.avahi = {
    enable = true;
    openFirewall = true;
    nssmdns4 = true;
    nssmdns6 = true;
    settings.server.host-name = config.networking.hostName;
  };
}
