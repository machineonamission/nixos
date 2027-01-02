# MelTab1 → NixOS migration plan

Surface Pro 11 (OLED, Snapdragon X Elite **X1E80100**, aarch64, 16 GB RAM,
user-swapped 931 GB NVMe). Was Arch Linux (Ports) + turbineBMW's
SP11 kernel stack. Target: this flake, `nixosConfigurations.MelTab1`,
mirroring the desktop settings as far as the hardware allows.

## Status snapshot (2026-12-31)

The `meltab1` branch is deployed and boots to Plasma, with `main` merged in.
Everything SP11-specific comes from the public flake
`github:machineonamission/nixos-surface-pro-11`. Only the non-redistributable
firmware and sensor configuration stay private (`sp11-fw`).

| Area | State |
| --- | --- |
| Display, Wi-Fi, Bluetooth, touch/pen, MAC address | Work |
| Audio, volume keys | Work |
| Cameras | Front and rear work in Firefox, through libcamera's software ISP. The hardware ISP is optional |
| Video decode (IRIS) | Works in Firefox |
| Speakers in Plasma's volume applet | Fixed: the applet hides virtual devices, which the speaker filter chain was marked as. It now reports as hardware |
| Face unlock | Works on the lock screen. Enrolling used to get no frames, because libcamera clients reset the IR camera's links and `awk` was missing from the script that restores them |
| Battery | Works, one battery. The Surface EC holds the charge at 80% by itself |
| Power profiles | Work: patched power-profiles-daemon + CPU frequency caps |
| Ambient light sensor | Works: hexagonrpcd + patched iio-sensor-proxy, also after suspend |
| HDR | Doesn't work: the picture is bright but washed out. Driver patches, tests and results are on the SP11 flake's `hdr` branch, see `docs/hdr.md` there |

By hand after a reinstall:

1. `sudo facelock enroll --user melody --label primary`, then turn on Face in
   Plasma's screen locking settings.
2. KWallet asks for a password at login as long as its password differs from the
   login password. KWalletManager > kdewallet > Change Password.

Light sensor stuck (`monitor-sensor --light`):
`journalctl -b -u sp11-sensors -u iio-sensor-proxy`.

Plasma hides the battery icon while it neither charges nor discharges:
right-click the tray > Configure System Tray > Entries > Power & Battery >
Always shown.

Black screen but SSH works:
`journalctl -k -b | grep -E '3da0000.iommu|adreno'`.

Still open: HDR, charge limit, Flex Keyboard pairing, hardware camera ISP.

## Decisions (2026-12-21)

| Topic | Choice | Why |
| --- | --- | --- |
| Kernel (2027-01-01) | turbineBMW's Omarchy kernel, derived from his recipe through a flake input, see [Kernel](#kernel). Before: a mainline snapshot + his `sp11-port-7.3.patch` | he maintains that one first; an update is a lock file change. nixpkgs' kernels lack all SP11 support |
| Boot | systemd-boot + EFI stub kernel; `hardware.deviceTree.name = "qcom/x1e80100-microsoft-denali-oled.dtb"` → nixpkgs systemd-boot installs the DTB on the ESP and emits a `devicetree` line (`installDeviceTree`) | no GRUB needed; the official NixOS ISO route is dead (GRUB aarch64 can't pass the DTB, and the nixpkgs kernel has no SP11 support anyway) |
| Kernel cmdline | set by the SP11 flake's `modules/hardware.nix` | what Omarchy uses on Snapdragon, plus crash logs and a longer probe timeout |
| Install route | boot turbineBMW live ISO (hardware works there), quick-install nix, `nixos-install --flake .#MelTab1` from this repo; user pastes `nixos-generate-config` output into `hosts/desktop/meltab1/hardware-configuration.nix` | the standard graphical installer cannot boot this device; live ISO gives touch+WiFi during install |
| Disk layout | GPT: 1G ESP (vfat, `/boot`) + dedicated swap partition **16–32 G** + rest XFS root, no subvolumes | Melody's choice (XFS + room for hibernate on 16 GB RAM); swapfile-on-XFS is not swappable, hibernate needs partition/file offset — dedicated partition simplest |
| Home-manager | Phase 1: none on the NixOS side; keep the standalone `tablet-home` HM flake (`home-manager switch --flake`). Convergence onto `home/melody.nix` is a later phase | two HM sources cannot own `~/.config` at once; tablet-home works unchanged under NixOS |
| agenix | deferred (Phase 2): add `MelTab1` recipient per README dance, `age.identityPaths = [ "/etc/age/MelTab1.key" ]` | no secrets needed for Phase 1 |

## Kernel

Since 2027-01-01 it's turbineBMW's Omarchy kernel, built from the `sp11-omarchy`
input. `nix flake update sp11-omarchy` brings a new one, if he has one: the
version, patches, config and device trees are read from his recipe. See "Where
everything comes from" in the SP11 flake's README, and `kernel/default.nix` there.

- A kernel build takes the tablet a while and needs no babysitting. Only real
  kernel changes in his repo cause one.
- If a new kernel doesn't boot, pick the previous generation in the boot menu.
- DTB: `x1e80100-microsoft-denali-oled.dtb` (**OLED variant — the panel only probes on it**).

## Firmware (all non-redistributable pieces, hashes from turbineBMW `firmware/external-required.tsv`)

| Path | Source |
| --- | --- |
| `qcom/x1e80100/microsoft/qcdxkmsuc8380.mbn` (GPU secure fw) | private mirror `machineonamission/sp11-firmware` — bytes from the live install |
| `qcom/x1e80100/microsoft/Denali/{adsp_dtb,cdsp_dtb}.mbn`, `qcadsp8380.mbn`, `qccdsp8380.mbn` | same (private flake input `sp11-fw`, netrc token required) |
| `qcom/x1e80100/microsoft/Denali/qcvss8380.mbn` (video codec) | same repo; from Microsoft's MSI `SurfacePro11_ARM_Win11_26100_26.094.41119.0` (sha256 `8b299016…`, details in its README) |
| `qcom/x1e80100/X1E80100-Microsoft-Surface-Pro-11-spv5-tplg.bin` (audio topology with speaker protection) | built by the SP11 flake from turbineBMW's support package. The plain one is in linux-firmware |
| `ath12k/WCN7850/hw2.0/board.bin` (WiFi7 board config) | bdencoder-extracted from `linux-firmware` board-2.bin |
| everything else (ath12k fw, turnip GPU fw, …) | `hardware.enableRedistributableFirmware` |

> WOA-Project/Qualcomm-Reference-Drivers is **not** used: its Denali cabs
> hash-differ from the firmware actually running (and proven) on this unit for
> three of the five files, and turbineBMW's tsv manifest is "informational
> only" and off for two. Wrong GPU firmware = dead panel; pin the real bytes.

## Boot / firmware gotchas learned from the reference repos

- `graham33/nixos-dgx-spark`: vendor-kernel `buildLinux` pitfalls — `out`↔`dev` reference cycles (scrub with `removeReferencesTo` if hit), `stripExclude = [ "*.ko" ]` to keep kmodigest signatures when MODULE_COMPRESS_ALL is off, 64K-page kernels break FEX (keep 4K pages — ours is 4K).
- `andre4ik3/nixos-surface-pro-11` (dated, 6.17-rc era): proved GRUB-ISO needs a manual `devicetree` line (nixpkgs never emits it) — moot for us; firmware-from-WOA derivation pattern (adopted); Flex Keyboard "magic pairing" was unsolvable then — turbineBMW now solves it natively (`sp11-flex-bt-oob-pairing` in the 7.3 kernel + `sp11-flex-bt-autoconnect` rootfs helper, Phase 2 port).
- BT: WCN7850 boots **unconfigured**; public address must be set from the `MacAddressEmulationAddress-*` EFI var via `btmgmt public-addr` (port of `sp11-bluetooth-address`, shipped in the module).

## Phases

- [x] **Phase 0** — research + this plan + branch scaffold (kernel/firmware/boot module, host config, flake plumbing).
- [x] **Phase 1 — boots + desktop + core HW**: Gen-4 live (see status snapshot). Plasma 6/SDDM Wayland, WiFi/BT, touch/pen (`iptsd`), suspend, fonts, headless SSH — all working.
- [x] **Phase 1.5 — audio**: done; default sink `surface_pro_11_speakers`. Since 2027-01-01 turbineBMW's full setup: +15 dB amplifier gain, the DSP's speaker protection and his tuning (SP11 flake README, "Speakers").
- [ ] **Phase 2 — sensors/ISP/face**: face unlock **done** (facelock packaged in the flake repo). Cameras **done** via the software ISP (SP11 flake `modules/camera.nix`); the hardware ISP needs `CAMERA_ICP.mbn` and Windows tuning data (the kernel has its driver now). Light sensor and power profiles **done**. Flex Keyboard pairing — pending (kernel side is there, scripts in turbineBMW's support package).
- [ ] **Phase 3 — apps**: FEX (`pkgs.fex`) is still pending. Native arm64 Steam and the Proton-adapted Affinity declaration are in `modules/compat/steam-arm64` + `modules/programs/affinity-arm64.nix`; Proton ARM64 installation and runtime verification require a logged-in Steam client. Runtime recipe: `meltab1-apps.md`.
- [ ] **Phase 4 — polish**: colour banding after boot (if it still happens), ksystemstats Adreno patch, Plasma Keyboard layout + ydotool (all three in the SP11 flake: `docs/hardware-notes.md`, `contrib/`), agenix, fwupd for firmware updates.

## Phase 1 install runbook

1. Backup what matters from the tablet (`/home`: 75G `.local/share`, Projects, not Downloads).
2. Flash turbineBMW ISO (github:turbineBMW/surface-pro-11-linux releases); create extra
   ESP-labelled partition or just use the SP11FW stick trick? — **not needed here**: our
   firmware derivation feeds the installed system's initrd; the live environment only
   needs WiFi (its kernel loads GPU/audio fw from its own rootfs; if GPU fw is missing
   audio/GPU-accel are degraded, still fine to partition + install).
3. Boot the ISO → in a shell: `curl -L https://nixos.org/nix/install | sh` (Nix, multi-user),
   clone this repo (or copy it over SSH), copy `~/.netrc` (machineonamission PAT —
   the `sp11-fw` private input can't be fetched without it) into the live env
   (`/etc/nix/...` or root's `~/.netrc`), partition:
   - `p1` 1G EF00 (vfat, → `/boot/efi` or `/boot`), `p2` 16–32G 8200 swap, `p3` 100% XFS `/`
4. Mount: root at `/mnt` (XFS), ESP at `/mnt/boot`; `nixos-generate-config --root /mnt`.
5. Paste generated `hardware-configuration.nix` over `hosts/desktop/meltab1/hardware-configuration.nix`
   (keep `fsType = "xfs"`; confirm `boot.loader` lines stay commented — the module owns boot).
6. `sudo nixos-install --flake .#MelTab1` — **build native on the tablet**
   (`nixosSystem system=aarch64-linux` is a native eval: a `nix build` of the
   toplevel from an x86_64 host fails with platform mismatches; the desktop
   can only eval-check, and `nix flake check`-style CI stays x86-only).
   16 GB RAM is plenty for the kernel (it's the only custom derivation;
   everything else comes from cache.nixos.org's aarch64 substitutes).
   Set root password when prompted; `sudo passwd melody` once booted.
7. `reboot`, pick the MelTab1 entry; verify: `ls /dev/dri`, touch (`iptsd`), `bluetoothctl
   show` (address set from EFI var?), `iwctl station list`, `systemctl suspend`.

Rollback safety: keep the Arch NVMe install? **No — the disk gets repartitioned.**
Keep the live ISO + this flake + age keys instead. (`Boot0004 Windows Boot Manager`
efivar is stale — `efibootmgr -b 0004 -B` while in the live system.)

## Operational notes (running system)

- **Store ownership**: nix builds run as `melody` with `NIX_CONFIG='sandbox = false'`
  (the ISO/chroot recovery recipe) register store paths owned by `melody:1000`.
  That bit us on Gen-4: NetworkManager 1.58 loads the wifi device plugin at runtime
  and refuses any `.so` not owned by root ("file has invalid owner (should be root)"
  in `journalctl -u NetworkManager`) → `nmcli` shows the interface as
  `plugin missing` and Wi-Fi is dead despite healthy ath12k/firmware. Fix on a
  running system: `mount -o remount,rw /nix/store && chown -Rh root:root /nix/store &&
  systemctl restart NetworkManager && mount -o remount,ro /nix/store` (the ro remount
  may EBUSY; the next boot is ro again regardless). Going forward on the running
  tablet use plain `sudo nixos-rebuild switch --flake .#MelTab1` (root, sandboxed);
  the sandbox=false dance is only for the ISO env.
- `hosts/desktop/meltab1/wifi.nix` is a TEMPORARY bootstrap profile with the MelWiFi PSK in
  the clear — it got committed once (73ecefc, public repo). Rotate the PSK, keep the
  file git-excluded, and replace with agenix in Phase 2.

## Open questions / risks

- `opencode` flake input: resolved 2027-01-02 — it ships `packages.aarch64-linux`.
  MelTab1 now uses that 2.7.0 CLI + desktop build through `package.nix`, including
  the M² git-identity wrapper.
- USB4 dock displays: broken on all X1E machines — don't chase.
- 16 GB RAM: keep `max-jobs` sane for native aarch64 builds; heavy builds (kernel) are
  cross-built on the desktop anyway.

## Reference sources (maintained)

- `github:machineonamission/nixos-surface-pro-11` (local:
  `~/Projects/nixos-surface-pro-11`) — **this machine's own flake**:
  kernel/boot/audio/face modules. `docs/` there is where deep-dive analyses live.
- `github:turbineBMW/surface-pro-11-omarchy` — **where he works first**: kernel recipe,
  device trees, audio, sleep hooks, facelock, qualcomm-isp, sensors. Our kernel and
  audio come from here.
- `github:turbineBMW/surface-pro-11-linux` — his older, distribution independent repo:
  rootfs units, libcamera/sensor patches, firmware manifests, docs/BLUETOOTH.md.
- `github:dwhinham/linux-sp11` — Arch SP11 kernel (v7.3.4 branch).
- `github:graham33/nixos-dgx-spark` — aarch64 vendor-kernel + nixos-anywhere NixOS patterns.
- `github:andre4ik3/nixos-surface-pro-11` — dated (6.17-rc3) but the firmware-derivation
  shape and the GRUB/DTB dead-end documentation.
- `github:machineonamission/tablet-home` (private) — the retired Arch setup. Everything
  still useful moved to `meltab1-apps.md` and the SP11 flake's `docs/hardware-notes.md` +
  `contrib/` (2026-12-31). Left there: Arch PKGBUILDs (steam-arm64, fex-emu-wine,
  wine-aarch64) and the ARM64 Affinity debugging log (`arch/AGENTS.md` section 6).
