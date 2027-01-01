# melody's home on the MelTab1 tablet — minimal counterpart of home/melody.nix
# (desktop-only: Plasma-era GUI stack, JetBrains, games...) and the sibling of
# ../mellaptop5/home.nix. The heavy lifting — generated ~/.config/opencode,
# agenix secrets — comes from the shared modules imported by
# ./configuration.nix; this file is the shell + a small CLI toolset.
#
# This replaces the standalone tablet-home flake (Arch-era, retired): the same
# hm-module.nix + hm-secrets.nix now build the same ~/.config/opencode natively
# through `nixos-rebuild`.
{
  lib,
  pkgs,
  ...
}:
{
  home.username = "melody";
  home.homeDirectory = "/home/melody";

  # Keep this small — it's a tablet, not the desktop. Apps shared with
  # MelDesktop3 (sunbird, zed, spotify): home/desktop.nix; Plasma and firefox
  # come from the system config. The usual KDE apps are listed explicitly
  # because Plasma's NixOS module doesn't pull in the full application suite.
  home.packages = with pkgs; [
    # KDE Plasma apps: files, editing/viewing, and media.
    kdePackages.dolphin
    kdePackages.konsole
    kdePackages.kate
    kdePackages.okular
    kdePackages.gwenview
    kdePackages.elisa
    haruna
    kdePackages.ark
    kdePackages.dragon

    bat
    btop
    eza
    fd
    fzf
    just
    opencode-desktop # nixpkgs build, same version as the CLI (pkgs.opencode)
    ripgrep
    rsync
    unzip
    claude-code
  ];

  programs.home-manager.enable = true;
  # git/gh deliberately NOT managed here: identity + the gh-as-credential
  # helper live in /etc/gitconfig (modules/programs/git/git.nix), gh is
  # systemwide (modules/programs/gh.nix). A Nix-managed ~/.gitconfig or
  # ~/.config/gh is a read-only store symlink and breaks
  # `gh auth login/refresh`.
  programs.bash = {
    enable = true;
    historySize = 100000000;
  };

  # Same SSH behaviour as the other hosts (home/melody.nix)
  home.file.".ssh/config".text = ''
    Host *
      ForwardAgent no
      AddKeysToAgent yes
      Compression no
      ServerAliveInterval 0
      ServerAliveCountMax 3
      HashKnownHosts no
      ControlMaster auto
      ControlPath ~/.ssh/master-%r@%n:%p
  '';

  # NOTE hm-secrets.nix (imported via configuration.nix) decrypts the four
  # opencode secrets at activation with ~/.config/age/keys.txt. On a fresh
  # install restore it first (backup: desktop ~/Backups/age/MelTab1-keys.txt,
  # recipient registered in secrets.nix), or `nixos-rebuild switch` fails:
  #   install -m 600 -D MelTab1-keys.txt ~/.config/age/keys.txt
  #   chmod 600 ~/.config/age/keys.txt

  # Plasma lock screen: turn on the native Face authenticator (kscreenlocker
  # 6.8 → PAM service "kde-face", wired system-side by
  # nixos-surface-pro-11/modules/face.nix). Append-if-missing instead of
  # managing the whole file: Plasma edits kscreenlockerrc itself, and a
  # read-only store symlink there would swallow all its settings.
  home.activation.seedKscreenlockerFace = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    _cfg="$HOME/.config/kscreenlockerrc"
    if ! grep -q '^\[Authenticators\]' "$_cfg" 2>/dev/null; then
      mkdir -p "$HOME/.config"
      printf '\n[Authenticators]\nFace=true\n' >> "$_cfg"
    fi
  '';

  # Home-manager version
  home.stateVersion = "26.11";
}
