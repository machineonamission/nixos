# Hyprland session config, home-manager side (MelDesktop3 only — imported
# from hosts/desktop/meldesktop3/configuration.nix, not from modules/default.nix,
# because it is not desktop-mode-agnostic).
#
# The system side (modules/desktop/hyprland.nix) owns the compositor package,
# the SDDM session entry and the saver-mode env carve-out; this file owns
# ~/.config/hypr/hyprland.lua, generated from ./files/hyprland.lua by HM's
# lua config generator (configType = "lua" → Hyprland 0.5x Lua config).
#
# HyprMod caveat: hyprland.lua is a read-only HM symlink, so HyprMod can no
# longer append its `require` line — it's already baked in at the bottom of
# files/hyprland.lua, and its live-settings target (hyprland-gui.lua) stays a
# plain user-owned file, so HyprMod keeps working. Port tweaks you want to
# keep into files/hyprland.lua (or ask the agent) and rebuild.
{
  config,
  lib,
  ...
}:
{
  wayland.windowManager.hyprland = {
    enable = true;

    # The system module installs Hyprland (programs.hyprland, incl. the
    # saver-mode wrapper); keep HM from shadowing it with its own copy.
    # Same for the portal: NixOS's programs.hyprland wires
    # xdg-desktop-portal-hyprland through the system xdg.portal already.
    package = null;
    portalPackage = null;

    # Hyprland 0.5x reads Lua configs; HM generates hyprland.lua from these
    # options instead of the old hyprland.conf.
    configType = "lua";

    systemd = {
      # hyprland-session.target + dbus-update-activation-environment on start
      # (needed for kwalletd6/ksecretd D-Bus activation to see the session).
      enable = true;
      # Import the Qt platform-theme pick into the D-Bus/systemd user env too,
      # so dbus-activated apps get BreezeDark + kdeglobals fonts as well.
      variables = [
        "DISPLAY"
        "HYPRLAND_INSTANCE_SIGNATURE"
        "WAYLAND_DISPLAY"
        "XDG_CURRENT_DESKTOP"
        "XDG_SESSION_TYPE"
        "QT_QPA_PLATFORMTHEME"
      ];
    };

    # Everything lives in the Lua file verbatim (keybinds/autostart need the
    # raw Lua API anyway); HM only prepends its systemd session hooks.
    extraConfig = builtins.readFile ./files/hyprland.lua;
  };

  # Shells / TTYs get the same Qt platform theme as the graphical session.
  home.sessionVariables.QT_QPA_PLATFORMTHEME = lib.mkDefault "kde";
}
