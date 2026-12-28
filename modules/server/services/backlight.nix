# Real backlight control for the physical screen. The API requires a bearer
# token in /etc/melserver2/backlight-token (root-only; never commit it).
# HA's companion YAML is hosts/server/melserver2/ha.yaml.
{ pkgs, ... }:
{
  networking.firewall.allowedTCPPorts = [ 8080 ];

  systemd.tmpfiles.rules = [
    "d /etc/melserver2 0700 root root -"
  ];

  systemd.services.melserver2-backlight = {
    description = "MelServer2 physical-screen backlight API";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python3 ${./backlight.py}";
      Environment = "BACKLIGHT_TOKEN_FILE=/etc/melserver2/backlight-token";
      Restart = "always";
    };
  };
}
