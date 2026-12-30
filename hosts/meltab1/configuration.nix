# MelTab1 host entry point (Surface Pro 11 OLED, Snapdragon X1E80100, aarch64).
# Plan + install runbook: ../../docs/meltab1-migration.md
# Home-manager is deliberately NOT wired up here: the standalone tablet-home
# flake (home-manager switch --flake) owns ~/.config until Phase 4 convergence.
{
  config,
  inputs,
  lib,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/hardware/surface-pro-11.nix
  ]
  # TEMPORARY bootstrap WiFi profile — deliberately UNTRACKED (see .gitignore):
  # lives only on the tablet itself, other machines eval fine without it.
  # Never commit it (contains the PSK); replaced by agenix in Phase 2.
  ++ lib.optional (builtins.pathExists ./wifi.nix) ./wifi.nix;

  hardware.surfacePro11.enable = true;

  nixpkgs.config.allowUnfree = true; # linux-firmware (ath12k WiFi fw)

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "melody"
      "root"
    ];
    auto-optimise-store = true;
    # The sp11-fw input is private: nix-daemon (root) fetches it with this
    # netrc. Install puts the machineonamission PAT in /etc/nix/netrc (0600)
    # — see the runbook; on the Arch live env, pass
    # `--option netrc-file ~/.netrc` instead.
    netrc-file = "/etc/nix/netrc";
  };

  networking.hostName = "MelTab1";
  networking.networkmanager.enable = true;

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
  };

  # Password is managed out-of-band (mutableUsers default, same as desktop);
  # set it once after install with `sudo passwd melody`.
  users.users.melody = {
    isNormalUser = true;
    uid = 1000;
    description = "Melody";
    # video: camera ISP (Phase 2); input: iptsd/touch debug.
    extraGroups = [
      "networkmanager"
      "wheel"
      "video"
      "input"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEiF/cMzJoAYv9ykHcuMSQLRq1mu7Bx+X8Z9yzxCvoj9 melody@mel-desktop"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO9i9RwfEmxxt9ADisZXxozJh8tKclFkNMgU39/kwKRg melody@melserver3"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIdajlirjKGgfqDQi9aEW2pQnYUAglWysQYE0DATa/Ng melody@melservermk2"
    ];
  };

  security.sudo.wheelNeedsPassword = false;

  # Phase 1.5 — desktop session (see plan): SDDM (Wayland) + Plasma 6. The
  # desktop's modules/desktop/plasma.nix is nvidia/x86-flavoured, so the
  # tablet gets its own minimal variant here instead:
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };
  services.displayManager.defaultSession = "plasma";
  services.desktopManager.plasma6.enable = true;
  security.pam.services.melody.kwallet.enable = true;

  # TODO later phases: agenix identity (`age.identityPaths =
  # [ "/etc/age/MelTab1.key" ]` + secrets.nix recipient dance), the opencode
  # HM module (m2.opencode.host = "tablet" — already consumed by tablet-home
  # today; revisit at HM convergence), fwupd, power-profiles-daemon.

  # Do NOT bump this on upgrades; it pins stateful defaults to the install release.
  system.stateVersion = "26.11";
}
