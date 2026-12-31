# Nix daemon settings for a small server that also runs Immich.
{
  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "melody"
      "root"
    ];
    # Four physical cores; do not let builds starve the photo service.
    max-jobs = 4;
    keep-going = true;
    auto-optimise-store = true;
    substituters = [ "https://cache.nixos.org" ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    ];
  };

  nix.optimise.automatic = true;
}
