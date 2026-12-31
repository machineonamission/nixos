# Cage + Chromium on tty1, showing the existing HA dashboard.
{ pkgs, ... }:
let
  kiosk = pkgs.writeShellScriptBin "melserver2-ha-kiosk" ''
    exec ${pkgs.chromium}/bin/chromium \
      --kiosk \
      --no-first-run \
      --no-default-check \
      --disable-session-crashed-bubble \
      --disable-infobars \
      --ozone-platform=wayland \
      https://ha.melhome.me/lovelace/new-home
  '';
in
{
  services.cage = {
    enable = true;
    user = "melody";
    program = "${kiosk}/bin/melserver2-ha-kiosk";
  };
}
