# MelTab1: x86 and Windows apps

What worked on the tablet under Arch (2026-10 to 2026-12), as a starting point
for Phase 3 in `meltab1-migration.md`. The NixOS implementation is in
`modules/compat/steam-arm64` and `modules/programs/affinity-arm64.nix`; this
file keeps the runtime recipe and hardware notes.
Hardware quirks are in the SP11 flake's `docs/hardware-notes.md`.

## x86 Linux programs: FEX

- FEX runs x86 and x86_64 binaries through binfmt. nixpkgs has it as `fex`
  (2612.1 on 2026-12-31).
- It needs an x86 root filesystem for libraries. Arch used FEX's ArchLinux
  image, which includes x86 Mesa with the Adreno drivers.
- Zoom and Android Studio worked this way. Box64 was dropped for FEX.

## Steam

Use Valve's native arm64 client (the Steam Frame build), not the x86 one.
On NixOS, `modules/compat/steam-arm64` supplies that client and enables
`nix-ld` for its generic ELF loader; do not patch the client binary, because
Steam replaces it during self-updates. The first launch initializes
`~/.local/share/Steam`.

- Public manifest: `client-update.steamstatic.com/steam_client_linuxarm64`.
  `arch/pkgbuilds/steam-arm64/` in tablet-home unpacks the bootstrap from it
  and lists the host libraries. Easy to miss: `gtk2`, `libibus`, `lsof`.
  The NixOS module provides the GTK/GLib stack too; its ARM64 `steamui.so`
  still links GTK2, so the tablet has a narrowly scoped warning for nixpkgs'
  legacy `gtk2` broken mark. The module also supplies `/bin/bash` for Steam's
  helper scripts, `lspci`, SDL2 compatibility for its driver queries, and
  NetworkManager's `libnm` for `steamclient.so`.
- In Settings > Compatibility pick **Proton Experimental (ARM64)**. The client
  may default to the x86 Proton, which is far slower because Wine is emulated
  too. It also needs `SteamLinuxRuntime_4-arm64` (app `4185400`). Proton ARM64
  is an account-restricted Steam tool (app `4427310`); an anonymous DepotDownloader
  login is not sufficient, so sign in to Steam and install it there.
- The first run of a game stutters while FEX fills its code cache
  (`steamapps/shadercache/<appid>/fex-emu`).
- Unity games default to 2880×1920 at 120 Hz. Lowering that in the game helps
  a lot. `DXVK_HUD=fps,frametimes,gpuload %command%` shows what limits it.
- Canonical's arm64 snap runs x86 Steam in FEX: about 3 fps in a game that was
  playable with the native client.

## Windows programs outside Steam

Use the Wine inside Proton Experimental (ARM64):
`steamapps/common/Proton Experimental (ARM64)/files/bin-arm64/wine`. ARM64, x64
and x86 programs all worked. Set `WINESERVER` and `WINELOADER` to the same
directory, or it picks up another Wine's server ("version mismatch").

Building Wine ourselves was worse: ARM64 programs ran, x64 and x86 ones
crashed. If it's ever needed:

- `--enable-archs=arm64ec,aarch64,i386`, with clang and lld.
- GNU `strip` corrupts ARM64X DLLs (`failed to load ntdll.dll error c00000bb`).
  Use `llvm-strip --strip-debug`. On Nix that means turning off the default
  strip phase.

**"Wine can't create windows": check `echo $DISPLAY` first.** It has to be
`:0`. `loginctl` shows `Display=2`, but that's the VT number. With a wrong
display Wine silently switches to its Wayland driver, and x64 programs then
fail with misleading errors (`Win32Exception: Success`, `CreateWindow: Success`).

## Affinity

The **x64** version works in Proton's Wine: main window, panels and editor.
Pen pressure is untested. On NixOS, `affinity` uses the official x64 MSIX and
its normal update timer, with a runtime adapter for Proton's ARM64 Wine. It
requires Proton Experimental (ARM64) to be installed first; it deliberately
does not copy the desktop APL/WineFix/DXVK recipe.

- Needs real .NET 4.8, `vcrun2022`, `corefonts` and `tahoma` from winetricks,
  run with `WINE` and `WINESERVER` pointing at Proton's.
- Installer: `https://downloads.affinity.studio/Affinity%20x64.exe`.
- The home page and the Canva login need WebView2. winetricks can't install it
  here ("Unknown file arch"). Download
  `https://go.microsoft.com/fwlink/p/?LinkId=2124703` and run it in the prefix
  with `/silent /install`.
- Locked out after a crash: empty `%APPDATA%/Affinity/Affinity/3.0/CrashReports/`
  and `%APPDATA%/Affinity/Common/3.0/locks/`. In the "Clear User Data" dialog
  press Cancel, never Clear.
- To let Wine see the pen, see "Pen in Wine" in the SP11 flake's notes.

The **ARM64** version is a dead end: Wine Mono can't run its mixed C++/.NET
code, and Microsoft's ARM64 .NET 4.8.1 crashes in it even after patching. The
full debugging log is in tablet-home, `arch/AGENTS.md` section 6.

A Windows VM isn't an option either, since the tablet has no `/dev/kvm`.
