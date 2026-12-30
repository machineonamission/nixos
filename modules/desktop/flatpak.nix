# Flatpak + XDG portals (normal + saver). /usr/share/{fonts,icons,themes} for
# flatpak apps: compat/usr-share-mounts.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
lib.mkMerge [
  # Installed in EVERY mode (headless too, where it's dead weight: it pulls in
  # ~200 MiB of Plasma libs). Kept ungated only because it always was.
  { environment.systemPackages = [ pkgs.kdePackages.xdg-desktop-portal-kde ]; }

  # `or true`: hosts outside the MelDesktop3 family (e.g. MelTab1) don't
  # import modes/specialisations.nix, so the option simply isn't defined there.
  (lib.mkIf (config.meldesktop.desktop or true) {
    services.flatpak.enable = true;
    xdg.portal.enable = true; # required by flatpak
  })
]
