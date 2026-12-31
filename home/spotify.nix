# Spotify ships no arm64 Linux build at all (deb, snap and flatpak are x86_64):
#   x86_64:  the flatpak. Inactive in headless mode, where flatpak is off.
#   aarch64: the web player in its own Chromium window, with its own profile.
#            Chromium because nixpkgs can give it Widevine (DRM) on arm64.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  chromium = pkgs.chromium.override { enableWideVine = true; };

  spotify-web = pkgs.writeShellScriptBin "spotify" ''
    exec ${lib.getExe chromium} \
      --user-data-dir="${config.xdg.dataHome}/spotify-web" \
      --no-first-run --no-default-browser-check \
      --app=https://open.spotify.com "$@"
  '';

  # Breeze has no Spotify icon
  icon = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/PapirusDevelopmentTeam/papirus-icon-theme/20260801/Papirus/64x64/apps/spotify-client.svg";
    hash = "sha256-GyV/RQlp1wgziJeJRG4ge54n93L8nj6ItezGc4vEam4=";
  };
in
lib.mkMerge [
  (lib.mkIf pkgs.stdenv.hostPlatform.isx86_64 {
    services.flatpak.packages = [
      {
        appId = "com.spotify.Client";
        origin = "flathub";
      }
    ];
  })

  (lib.mkIf pkgs.stdenv.hostPlatform.isAarch64 {
    home.packages = [ spotify-web ];
    xdg.desktopEntries.spotify = {
      name = "Spotify";
      genericName = "Music Player";
      comment = "Spotify web player";
      exec = "spotify";
      icon = "${icon}";
      categories = [
        "Audio"
        "Music"
        "AudioVideo"
      ];
      # The app-id Chromium gives this --app window, so the taskbar matches it
      settings.StartupWMClass = "chrome-open.spotify.com__-Default";
    };
  })
]
