# Discord Phoenix + Sunbird for aarch64-linux. x86_64 hosts use the sunbird-flake
# input instead (it only builds x86_64); this is the same recipe on arm64 binaries.
#
# Discord has no stable arm64 Linux channel yet: upstream Sunbird pins a build from
# Discord's `development` CDN, so it lags behind the desktop's version. Bump both
# together, from https://update.sunbird.tools/discord.json:
#   discord:  .distros."linux-aarch64" (version, url, sha256)
#   sunbird:  latest release, UNLESS .loaders."<discord version>" and version.json's
#             discord_loaders list an older one for linux-aarch64 (then use that).
{
  lib,
  stdenv,
  fetchurl,
  runtimeShell,
  autoPatchelfHook,
  brotli,
  copyDesktopItems,
  makeDesktopItem,
  patchelf,
  addDriverRunpath,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  curl,
  dbus,
  expat,
  fontconfig,
  freetype,
  glib,
  gst_all_1,
  libdrm,
  libgbm,
  libglvnd,
  libnotify,
  libpulseaudio,
  libva,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  mesa,
  nspr,
  nss,
  pango,
  pipewire,
  systemdLibs,
  vulkan-loader,
  wayland,
  xdg-utils,
  xz,
}:
let
  discordVersion = "0.1.0.2498";
  sunbirdVersion = "0.9.0";

  discordDistro = fetchurl {
    url = "https://development.dl2.discordapp.net/distro/phoenix/development/linux/arm64/2.0.1/full.distro";
    hash = "sha256-Rmo3gWNOw7zlAKSMWFgyFDO1WYPAB2cFdRATxNgyzHQ=";
  };
  libphoenixSrc = fetchurl {
    url = "https://github.com/sunbird-tools/sunbird/releases/download/v${sunbirdVersion}/libphoenix-linux-aarch64.so";
    hash = "sha256-zNcGJNeHVp1JtU1AoUZ76+rjWltjx3LAmbD83zadkS4=";
  };
  icon = fetchurl {
    url = "https://raw.githubusercontent.com/sunbird-tools/sunbird/v${sunbirdVersion}/.github/assets/sunbird-dark.svg";
    hash = "sha256-MWdp/oEZxeJoPkdcEK3GiDTapRKZDAsPYlH2cei4hVs=";
  };

  gstPlugins = with gst_all_1; [
    gstreamer
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad
    gst-plugins-ugly
    gst-libav
  ];

  libs = gstPlugins ++ [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    curl
    dbus
    expat
    fontconfig
    freetype
    glib
    libdrm
    libgbm
    libglvnd
    libpulseaudio
    libva
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    mesa
    nspr
    nss
    pango
    pipewire
    stdenv.cc.cc.lib
    systemdLibs
    vulkan-loader
    wayland
    xz
  ];
in
stdenv.mkDerivation {
  pname = "sunbird";
  version = "${sunbirdVersion}-discord-${discordVersion}";

  dontUnpack = true;
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
    brotli
    copyDesktopItems
    patchelf
  ];
  buildInputs = libs;
  runtimeDependencies = map lib.getLib libs;
  appendRunpaths = map (p: "${lib.getLib p}/lib") libs ++ [
    "${addDriverRunpath.driverLink}/lib"
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "com.discord.libdiscord";
      desktopName = "Sunbird";
      comment = "Discord Phoenix with Sunbird";
      exec = "sunbird %U";
      icon = "sunbird";
      startupWMClass = "com.discord.libdiscord";
      categories = [
        "Network"
        "InstantMessaging"
      ];
      mimeTypes = [ "x-scheme-handler/discord" ];
    })
  ];

  installPhase = ''
    runHook preInstall

    app=$out/opt/discord-phoenix
    mkdir -p $app $out/bin
    brotli -dc ${discordDistro} | tar -x -C $app --strip-components=1 files

    # The bundled CEF Vulkan loader shadows ours and finds no driver on NixOS
    find $app -name libvulkan.so.1 -delete

    # Load Sunbird through the executable's own dependencies: no LD_PRELOAD to
    # leak into every link or file Discord opens
    install -Dm755 ${libphoenixSrc} $out/lib/libphoenix.so
    patchelf --add-needed libphoenix.so $app/bin/discord-phoenix

    # The sandboxed H.264 helper dlopens Cisco's libopenh264 (downloaded at
    # runtime, so never patched), which needs libstdc++: have it loaded already
    patchelf --add-needed libstdc++.so.6 $app/lib/discord-phoenix/discord-openh264-helper

    install -Dm644 ${icon} $out/share/icons/hicolor/scalable/apps/sunbird.svg

    cat > $out/bin/sunbird <<EOF
    #!${runtimeShell}
    export GST_PLUGIN_SYSTEM_PATH_1_0="${lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" gstPlugins}"
    export PATH="\$PATH:${
      lib.makeBinPath [
        libnotify
        xdg-utils
      ]
    }"
    # Sunbird's safe mode: Discord without the plugin runtime
    if [ "\''${1:-}" = --no-runtime ]; then
      export SUNBIRD_GATE_ONLY=1
      shift
    fi
    exec $app/bin/discord-phoenix "\$@"
    EOF
    chmod +x $out/bin/sunbird

    runHook postInstall
  '';

  meta = {
    description = "Discord Phoenix with the Sunbird loader and plugin platform";
    homepage = "https://sunbird.tools";
    license = with lib.licenses; [
      eupl12
      unfree
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "sunbird";
    platforms = [ "aarch64-linux" ];
  };
}
