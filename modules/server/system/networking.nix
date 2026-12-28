# Hostname, NetworkManager, firewall (on), and key-only SSH.
{
  networking = {
    hostName = "MelServer2";
    networkmanager.enable = true;
    firewall.enable = true;
  };

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
  };
}
