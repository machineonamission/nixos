# MelServer2 host entry point (HP Pavilion AIO — Immich + HA satellite).
# Server modules are intentionally separate from the desktop module stack.
{ ... }:
{
  imports = [
    ./disk.nix
    ../../../modules/server
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    users.melody.imports = [ ./home.nix ];
  };

  # agenix stays out until a real server secret is needed. The Immich database
  # uses PostgreSQL's unix socket, so it does not need a database password.
  # Do NOT bump this on upgrades; it pins stateful defaults to the install release.
  system.stateVersion = "26.11";
}
