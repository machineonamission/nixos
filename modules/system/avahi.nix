# Avahi mDNS: every machine announces itself on the LAN as <hostname>.local
# (+ _ssh._tcp, published by the stock avahi service file). server.host-name
# already defaults to networking.hostName in the nixpkgs module, so the
# announcement follows the hostname for free.
#
# Hostname patterns: networking.hostName is a plain string at BUILD time, so
# any Nix string function can branch on it — lib.hasPrefix, lib.hasInfix,
# builtins.match "regex" = ...; everything below is just that.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.networking) hostName;

  # machine class derived from the hostname pattern (add prefixes as hosts appear)
  class =
    if lib.hasPrefix "MelDesktop" hostName then
      "desktop"
    else if lib.hasPrefix "MelLaptop" hostName then
      "laptop"
    else if lib.hasPrefix "MelTab" hostName then
      "tablet"
    else
      "generic";
in
{
  services.avahi = {
    enable = true;

    # resolve <name>.local through glibc (ping/ssh/apps)
    nssmdns4 = true;
    nssmdns6 = true;

    settings = {
      server.host-name = lib.mkDefault hostName; # explicit, but also the module default

      publish = {
        disable-publishing = false; # announce our own records
        publish-addresses = true; # A/AAAA alongside the hostname
        # _workstation._tcp only on desktops: hostname pattern -> per-class record
        publish-workstation = true;
        publish-hinfo = true;
        # publish-domain = true;

      };
    };
  };

  # resolvconf sends SIGHUP to the PID in avahi's PID file on every DNS change.
  # avahi writes that file before it handles signals, so at boot the SIGHUP can
  # kill it (seen on MelTab1, 2026-12-31).
  systemd.services.avahi-daemon.serviceConfig = {
    # systemd counts death by SIGHUP as a clean exit, "on-failure" would ignore it
    Restart = "always";
    RestartSec = 1;
    # The killed avahi leaves its PID file behind, and the next one can't delete
    # it: the unit's sandbox takes away root's right to. "+" runs outside of it.
    ExecStartPre = "+${lib.getExe' pkgs.coreutils "rm"} -f /run/avahi-daemon/pid";
  };
}
