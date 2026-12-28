# Small system toolchain; user extras live in hosts/server/melserver2/home.nix.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    btop
    curl
    eza
    fd
    git
    jq
    nano
    ripgrep
    rsync
    tmux
    unzip
    wget
  ];
}
