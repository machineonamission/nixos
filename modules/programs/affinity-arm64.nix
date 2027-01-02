# MelTab1: x64 Affinity under Proton Experimental (ARM64) Wine.
#
# Do not use the desktop recipe here: its APL/WineFix and DXVK overrides are
# desktop-tested, while the old Arch tablet recipe is the known-working ARM64
# route. The MSIX App/ payload is still x64 and can be extracted without running
# Affinity's Windows setup bootstrapper.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Proton is installed by Steam in the user's mutable Steam directory. These
  # wrappers deliberately discover it at runtime instead of baking a store path
  # or a particular Proton version into NixOS.
  protonEnv = ''
    proton_root() {
      local root
      for root in \
        "''${PROTON_ARM64_ROOT:-}" \
        "$HOME/.local/share/Steam/steamapps/common/Proton Experimental (ARM64)" \
        "$HOME/.steam/steam/steamapps/common/Proton Experimental (ARM64)" \
        "$HOME/.local/share/Steam/compatibilitytools.d/Proton Experimental (ARM64)" \
        "$HOME/.steam/steam/compatibilitytools.d/Proton Experimental (ARM64)"
      do
        if [[ -n $root && -x $root/files/bin-arm64/wine && -x $root/files/bin-arm64/wineserver ]]; then
          printf '%s\n' "$root"
          return 0
        fi
      done
      return 1
    }
    root=$(proton_root) || {
      echo "Proton Experimental (ARM64) not found; install it in Steam and restart Steam." >&2
      exit 1
    }
    bin=$root/files/bin-arm64
    export PROTON_USE_ARM64=1
    export WINE=$bin/wine
    export WINELOADER=$bin/wine
    export WINESERVER=$bin/wineserver
  '';
  protonCommand =
    name: text:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.coreutils ];
      text = protonEnv + text;
    };
  protonWine = pkgs.symlinkJoin {
    name = "proton-arm64-wine";
    paths = [
      (protonCommand "wine" ''exec "$bin/wine" "$@"'')
      (protonCommand "wineserver" ''exec "$bin/wineserver" "$@"'')
      # Proton ARM64 ships wineboot.exe in its ARM64 builtin directory, not in
      # bin-arm64. Invoke it through Proton's Wine with the matching DLL path.
      (protonCommand "wineboot" ''
        export WINEDLLPATH="$root/files/lib/wine/aarch64-windows''${WINEDLLPATH:+:$WINEDLLPATH}"
        wineboot_path=$root/files/lib/wine/aarch64-windows/wineboot.exe
        wineboot_exe="Z:''${wineboot_path//\//\\}"
        exec "$bin/wine" "$wineboot_exe" "$@"
      '')
      # winetricks is a separate process, so child-process exports from the
      # wine wrapper cannot propagate to it. Set the same Proton environment
      # here before executing nixpkgs' winetricks.
      (protonCommand "winetricks" ''exec ${pkgs.winetricks}/bin/winetricks "$@"'')
    ];
  };
in
{
  imports = [ ../compat/wine-apps ];

  meldesktop.wineApps.affinity = {
    displayName = "Affinity";
    wine = protonWine;
    exe = "Program Files/Affinity/Affinity/Affinity.exe";
    # This is the old Arch tablet recipe, not the desktop recipe. In
    # particular, tahoma is required by the working ARM64 route.
    winetricks = [
      "remove_mono"
      "vcrun2022"
      "dotnet48"
      "corefonts"
      "tahoma"
      "win11"
    ];
    setup = ''
      # Canva sign-in needs WebView2. Proton does not install it automatically.
      if [[ ! -d "$WINEPREFIX/drive_c/Program Files (x86)/Microsoft/EdgeWebView" ]]; then
        webview=$cache/webview2-setup.exe
        if ! curl -fL --retry 3 -o "$webview" \
          'https://go.microsoft.com/fwlink/p/?LinkId=2124703' ||
          ! wine "$webview" /silent /install; then
          msg "WebView2 setup failed; Affinity can still run, but sign-in may need a manual install"
        fi
      fi
    '';
    msix = {
      url = "https://downloads.affinity.studio/Affinity%20x64.msix";
      appDir = "Program Files/Affinity/Affinity";
      icon = "Package/AppLogo.targetsize-256.png";
    };
    mimeTypes = {
      "application/x-affinity" = [ "*.af" ];
      "application/x-affinity-designer" = [ "*.afdesign" ];
      "application/x-affinity-photo" = [ "*.afphoto" ];
      "application/x-affinity-publisher" = [ "*.afpub" ];
      "application/x-affinity-template" = [ "*.aftemplate" ];
      "application/x-affinity-book" = [ "*.afbook" ];
      "application/x-affinity-package" = [ "*.afpackage" ];
      "application/x-affinity-resource" = [
        "*.afassets"
        "*.afbrushes"
        "*.affont"
        "*.afluts"
        "*.afmacros"
        "*.afpalette"
        "*.afstyles"
        "*.afstudio"
        "*.afshort"
      ];
    };
    extraMimeTypes = [
      "image/vnd.adobe.photoshop"
      "x-scheme-handler/affinity"
    ];
    categories = [
      "Graphics"
      "2DGraphics"
      "RasterGraphics"
      "VectorGraphics"
    ];
    wmClass = "affinity.exe";
  };
}
