# nixos-rebuild helper and periodic store cleanup.
{
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 4d --keep 3";
    # Canonical checkout after the server flake is unified into this repo.
    flake = "/home/melody/nixos";
  };
}
