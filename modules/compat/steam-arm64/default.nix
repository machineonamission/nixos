# Native ARM64 Steam for MelTab1. nixpkgs' Steam launcher only ships the
# x86_64 bootstrap; Valve's ARM64 client is a separate, self-updating payload.
# nix-ld handles its generic ELF interpreter without patching Steam's files, so
# client updates remain intact. Affinity uses Proton's ARM64 Wine, not x86 Wine.
{ lib, pkgs, ... }:
let
  # Valve steam_client_linuxarm64 manifest 1797911173 (2026-12-21).
  client = pkgs.fetchurl {
    url = "https://client-update.steamstatic.com/bins_linuxarm64_linuxarm64.zip.f6846a7ecec89cbb7a9902beac0da7e1a0a5918c";
    hash = "sha256-bRByog8rtoFZi2IHIfQlo+vP9sOLwqCpj1KWQZzLKQ0=";
  };
  bootstrap =
    pkgs.runCommand "steam-arm64-bootstrap"
      {
        nativeBuildInputs = [
          pkgs.unzip
          pkgs.gnutar
          pkgs.xz
        ];
      }
      ''
        mkdir -p $out
        cd $out
        unzip -q ${client} steamrtarm64/steam
        chmod 755 steamrtarm64/steam
        tar --sort=name --mtime="@0" --owner=0 --group=0 --numeric-owner \
          -cJf bootstraplinux_linuxarm64.tar.xz steamrtarm64
        rm -rf steamrtarm64
      '';
  launcher = pkgs.writeShellApplication {
    name = "steam";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnutar
      pkgs.xz
    ];
    text = lib.replaceStrings [ "@BOOTSTRAP@" ] [ "${bootstrap}/bootstraplinux_linuxarm64.tar.xz" ] (
      builtins.readFile ./steam.sh
    );
  };
  steam = pkgs.steam-unwrapped.overrideAttrs (old: {
    pname = "steam-arm64";
    postInstall = (old.postInstall or "") + ''
      install -Dm755 ${launcher}/bin/steam $out/bin/steam
      install -Dm644 ${bootstrap}/bootstraplinux_linuxarm64.tar.xz $out/lib/steam/
    '';
  });
in
{
  # Steam ARM64's steamui.so still links GTK2. nixpkgs marks that legacy
  # package broken because it is old; this host needs it, so make only this
  # known problem a warning instead of suppressing unrelated package checks.
  nixpkgs.config.problems.handlers."gtk+".broken = "warn";

  environment.systemPackages = [
    steam
    pkgs.lsof
    pkgs.pciutils
  ];
  # Steam downloads helper scripts with #!/bin/bash; NixOS only guarantees
  # /bin/sh. Keep this as a system symlink so future Steam updates work too.
  systemd.tmpfiles.rules = [
    "L+ /bin/bash - - - - /run/current-system/sw/bin/bash"
  ];
  programs.nix-ld = {
    enable = true;
    # Keep the NixOS defaults and add the libraries loaded by Steam's bundled
    # SDL, crash handler, and game/audio stack. This also covers child ELFs
    # which Steam downloads during a client update.
    libraries = with pkgs; [
      zlib
      zstd
      stdenv.cc.cc
      curl
      openssl
      attr
      libssh
      bzip2
      libxml2
      acl
      libsodium
      util-linux
      xz
      systemd
      libglvnd
      networkmanager
      SDL2
      mesa
      libgbm
      vulkan-loader
      libX11
      libxcb
      libXext
      libXrender
      libXcursor
      libXrandr
      libXi
      libXinerama
      libXfixes
      libXdamage
      libXcomposite
      libXt
      libXtst
      gtk2
      gtk3
      glib
      gdk-pixbuf
      libva
      libdrm
      nss
      nspr
      dbus
      atk
      at-spi2-core
      cups
      expat
      fontconfig
      freetype
      openal
      libxkbcommon
      pango
      cairo
      ibusMinimal
      libsm
      libice
      wayland
      pipewire
      pulseaudio
      alsa-lib
    ];
  };
  hardware.graphics.enable = true;
  hardware.steam-hardware.enable = true;
}
