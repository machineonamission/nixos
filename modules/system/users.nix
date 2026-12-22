# User accounts. (openrgb's system user: hardware/openrgb.nix.)
{
  # Passwordless sudo for wheel (= melody): sudo and nixos-rebuild/nh switch
  # never prompt. Guarded by the account login itself, so howdy no longer
  # gates sudo (a process running as melody is effectively root — accepted).
  security.sudo.wheelNeedsPassword = false;

  users.users.melody = {
    isNormalUser = true;
    # Pinned to the current live uid (matches the existing account, so this
    # changes nothing at rebuild) so other modules — e.g. programs/penguin-burner's
    # daemon ALLOWED_UID — can reference it from the config.
    uid = 1000;
    description = "Melody";
    extraGroups = [
      "networkmanager"
      "wheel"
      "i2c"
      "input"
    ];
  };
}
