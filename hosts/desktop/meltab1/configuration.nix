# MelTab1 host entry point (Surface Pro 11 OLED, Snapdragon X1E80100, aarch64).
# Plan + install runbook: ../../../docs/meltab1-migration.md
# Home-manager is wired up here (Phase 4 convergence): melody's home is
# ./home.nix + the shared opencode + agenix modules, same pattern as
# ../mellaptop5/. The old standalone tablet-home flake (Arch-era) is retired.
{
  config,
  inputs,
  lib,
  pkgs,
  opencodePkgs,
  ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  opencodePackages = import ../../../modules/llm/opencode/package.nix {
    inherit opencodePkgs;
    inherit (inputs.opencode.inputs.nixpkgs.legacyPackages.${system}) aws-lc;
  };
in
{
  imports = [
    ./hardware-configuration.nix
    inputs.surface-pro-11.nixosModules.default # kernel/boot/audio/cameras/face (github:machineonamission/nixos-surface-pro-11)
    # Shared modules ported from the desktop set (all host-agnostic):
    ../../../modules/system/locale.nix # tz America/Chicago, en_US.UTF-8
    ../../../modules/system/avahi.nix # mDNS: MelTab1.local + _ssh._tcp
    ../../../modules/system/fonts.nix # atkinson-hyperlegible + noto, fontconfig tuning
    ../../../modules/hardware/bluetooth.nix # on, not powered at boot
    ../../../modules/hardware/storage.nix # fuse userAllowOther, partition-manager, udisks polkit (ntfs3=m in the sp11 kernel)
    ../../../modules/compat/steam-arm64 # native ARM64 Steam + Proton ARM64 Wine for Windows apps
    ../../../modules/programs/affinity-arm64.nix # x64 Affinity under Proton ARM64 Wine (tablet recipe)
    ../../../modules/programs/cli-tools.nix # jq/rg/fd/nixfmt/age/... (rar auto-skipped: x86_64-only)
    ../../../modules/desktop/common.nix # shared with MelDesktop3: firefox + home/desktop.nix (sunbird, zed, spotify)
    ../../../modules/desktop/flatpak.nix # flatpak + xdg portals + kde portal (meldesktop.desktop `or true` here)
    ../../../modules/programs/git/git.nix # /etc/gitconfig (Melody + gh credential helper)
    ../../../modules/programs/gh.nix # systemwide gh (auth = ~/.config/gh, never Nix-managed)
    ../../../modules/system/nh.nix # nh os/clean; flake = ~/nixos (same path here)
    ../../../modules/system/nix-store-mount.nix # /nix/store rw: ro mount (nixpkgs Dec-2026 default) bricks the root daemon
  ]
  # TEMPORARY bootstrap WiFi profile — deliberately UNTRACKED (see .gitignore):
  # lives only on the tablet itself, other machines eval fine without it.
  # Never commit it (contains the PSK); replaced by agenix in Phase 2.
  ++ lib.optional (builtins.pathExists ./wifi.nix) ./wifi.nix;

  nixpkgs.overlays = [ inputs.surface-pro-11.overlays.default ];

  hardware.surfacePro11.enable = true;
  hardware.surfacePro11.faceUnlock.enable = true; # facelock + IR camera (see nixos-surface-pro-11/modules/face.nix)

  # The non-redistributable Denali blobs live in the PRIVATE sp11-fw input
  # (byte-identical to the proven-good live install; see flake.nix +
  # docs/meltab1-migration.md for the provenance story). The public module
  # deliberately can't ship them.
  hardware.surfacePro11.firmware = pkgs.runCommand "sp11-firmware-private" { } ''
    mkdir -p $out/lib/firmware/qcom/x1e80100
    cp -r ${inputs.sp11-fw}/microsoft $out/lib/firmware/qcom/x1e80100/microsoft
    chmod -R a+rX $out
  '';
  # Ambient light sensor: Microsoft's sensor configuration, private as well
  hardware.surfacePro11.sensors.config = "${inputs.sp11-fw}/sensors";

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

  # From the desktop's programs/apps.nix, ARM-relevant subset only (steam is
  # x86_64-only, onedrive isn't wanted here).
  programs.kdeconnect.enable = true;

  # The cameras only exist in PipeWire (the raw /dev/video* nodes are ISP
  # plumbing), and Firefox still defaults to V4L2.
  programs.firefox.autoConfig = ''
    defaultPref("media.webrtc.camera.allow-pipewire", true);
  '';

  # Home-manager for melody (replaces the standalone tablet-home flake).
  # useGlobalPkgs: HM builds against the system's aarch64 pkgs, no second
  # nixpkgs copy; useUserPackages: HM's user env lands in the system profile,
  # so `nixos-rebuild switch` owns ~/.config in one shot.
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    sharedModules = [ inputs.agenix.homeManagerModules.age ];
    users.melody.imports = [
      ./home.nix
      # the shared generated ~/.config/opencode (desktop / tablet / wsl — same
      # source, host picked below). flake.nix selects opencodePkgs for this
      # host's architecture; package.nix wraps both OpenCode launchers.
      ../../../modules/llm/opencode/hm-module.nix
      ../../../modules/system/hm-secrets.nix # agenix: ~/.config/opencode/secrets/*
    ];
    users.melody.m2.opencode.package = opencodePackages.opencode;
    users.melody.home.packages = lib.mkAfter [ opencodePackages.opencode-desktop ];
  };

  home-manager.users.melody.m2.opencode.host = "tablet";

  # TODO later phases: system agenix identity (`age.identityPaths =
  # [ "/etc/age/MelTab1.key" ]` + secrets.nix recipient dance — only needed
  # for root-owned secrets; melody's HM secrets use ~/.config/age/keys.txt,
  # see ./home.nix), fwupd.

  # Do NOT bump this on upgrades; it pins stateful defaults to the install release.
  system.stateVersion = "26.11";
}
