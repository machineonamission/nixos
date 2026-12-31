# Small server-only module set. Desktop modules are not imported here.
{
  imports = [
    ./system/nix.nix
    ./system/boot.nix
    ./system/memory.nix
    ./system/users.nix
    ./system/locale.nix
    ./system/networking.nix
    ./system/avahi.nix
    ./system/nh.nix

    ./hardware/firmware.nix
    ./hardware/graphics.nix
    ./hardware/audio.nix
    ./hardware/storage.nix

    ./services/immich.nix
    ./services/go2rtc.nix
    ./services/lva.nix
    ./services/kiosk.nix
    ./services/backlight.nix

    ./programs/cli-tools.nix
  ];
}
