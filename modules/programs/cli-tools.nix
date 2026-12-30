# System-wide command-line tools (all modes).
{
  pkgs,
  lib,
  ...
}:
{
  environment.localBinInPath = true;

  environment.systemPackages = with pkgs; [
    jq
    curl
    wget
    unzip
    tree
    ripgrep
    fd
    nixfmt
    ccache
    gnupg

    openssl.dev
    pkg-config
    android-tools

    unrar
    p7zip

    ragenix
    age
  ]
  # rar (the archiver proper) is a proprietary x86_64-only binary.
  ++ lib.optionals stdenv.hostPlatform.isx86_64 [ rar ];
}
