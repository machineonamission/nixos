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
| Speakers in Plasma's volume applet | **Untested fix**: the applet hides virtual devices, which the speaker filter chain was marked as |
| Face unlock | **Untested fix**: enrolling got no frames, because libcamera clients reset the IR camera's links and `awk` was missing from the script that restores them |
| Battery | **Untested fix**: `qcom_battmgr` showed the same pack twice and is blacklisted. The Surface EC holds the charge at 80% by itself |
| Power profiles | **Untested**: patched power-profiles-daemon + CPU frequency caps |
| Ambient light sensor | **Untested**: hexagonrpcd + patched iio-sensor-proxy |
| HDR | **Untested**: separate `hdr` boot entry with a patched display driver |

After switching **and rebooting**:

1. One battery at 80%, and three power profiles in the battery applet. Plasma
   hides the battery icon while it neither charges nor discharges: right-click
   the tray > Configure System Tray > Entries > Power & Battery > Always shown.
2. `monitor-sensor --light` reacts to a hand over the sensor. If not:
   `journalctl -b -u sp11-sensors -u iio-sensor-proxy`.
3. `sudo facelock enroll --user melody --label primary`, then lock the screen.
4. The speakers are listed in the volume applet.
5. Reboot into the `hdr` entry: display settings offer HDR. Black screen there
   = hold the power button and pick the default entry again.
6. KWallet asks for a password at login as long as its password differs from the
   login password. KWalletManager > kdewallet > Change Password.

Black screen but SSH works:
`journalctl -k -b | grep -E '3da0000.iommu|adreno'`.

Still open: charge limit, Flex Keyboard pairing, hardware camera ISP.

## Decisions (2026-12-21)

| Topic | Choice | Why |
| --- | --- | --- |
| Kernel | `pkgs.linuxKernel.manualConfig` over mainline snapshot `548e7bcd0c54` + turbineBMW `sp11-port-7.3.patch` + their `kernel/port-7.3/config` (LOCALVERSION rewritten) | source-complete, reproducible, maintainer's daily kernel; patch applies clean to the cgit snapshot (verified). Alternative nixpkgs kernels lack all SP11 support. |
| Boot | systemd-boot + EFI stub kernel; `hardware.deviceTree.name = "qcom/x1e80100-microsoft-denali-oled.dtb"` → nixpkgs systemd-boot installs the DTB on the ESP and emits a `devicetree` line (`installDeviceTree`) | no GRUB needed; the official NixOS ISO route is dead (GRUB aarch64 can't pass the DTB, and the nixpkgs kernel has no SP11 support anyway) |
| Kernel cmdline | `loglevel=7 systemd.tpm2_wait=false efi_pstore.pstore_disable=0 mem_sleep_default=deep cpufreq.default_governor=schedutil` | exactly what turbineBMW's installer writes; `clk_ignore_unused`/`pd_ignore_unused`/`sp11_deep_idle` are legacy and audited-out on the 7.3 port |
| Install route | boot turbineBMW live ISO (hardware works there), quick-install nix, `nixos-install --flake .#MelTab1` from this repo; user pastes `nixos-generate-config` output into `hosts/desktop/meltab1/hardware-configuration.nix` | the standard graphical installer cannot boot this device; live ISO gives touch+WiFi during install |
| Disk layout | GPT: 1G ESP (vfat, `/boot`) + dedicated swap partition **16–32 G** + rest XFS root, no subvolumes | Melody's choice (XFS + room for hibernate on 16 GB RAM); swapfile-on-XFS is not swappable, hibernate needs partition/file offset — dedicated partition simplest |
| Home-manager | Phase 1: none on the NixOS side; keep the standalone `tablet-home` HM flake (`home-manager switch --flake`). Convergence onto `home/melody.nix` is a later phase | two HM sources cannot own `~/.config` at once; tablet-home works unchanged under NixOS |
| agenix | deferred (Phase 2): add `MelTab1` recipient per README dance, `age.identityPaths = [ "/etc/age/MelTab1.key" ]` | no secrets needed for Phase 1 |

## Kernel recipe (all hashes pinned in the SP11 flake's `overlay.nix`)

- base: `https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/snapshot/548e7bcd0c54...` (7.3 merge-window snapshot, self-reports 7.2.0)
- patch: `github:turbineBMW/surface-pro-11-linux` (flake=false input) → `kernel/port-7.3/sp11-port-7.3.patch` (end-state diff vs the base, 41 commits, applies cleanly)
- config: `kernel/port-7.3/config` as-is, except `CONFIG_LOCALVERSION="-sp11-73beta1"` so `kernel.release` == `modDirVersion` (manualConfig enforces this). Release string `7.2.0-sp11-73beta1`.
- `kernelPatches` also carries nixpkgs' `bridge_stp_helper` + `request_key_helper` (vendor kernels need them explicitly).
- `features.efiBootStub = true` (manualConfig ships no features attr).
- DTB: `x1e80100-microsoft-denali-oled.dtb` (**OLED variant — the panel only probes on it**).

## Firmware (all non-redistributable pieces, hashes from turbineBMW `firmware/external-required.tsv`)

| Path | Source |
| --- | --- |
| `qcom/x1e80100/microsoft/qcdxkmsuc8380.mbn` (GPU secure fw) | private mirror `machineonamission/sp11-firmware` — bytes from the live install |
| `qcom/x1e80100/microsoft/Denali/{adsp_dtb,cdsp_dtb}.mbn`, `qcadsp8380.mbn`, `qccdsp8380.mbn` | same (private flake input `sp11-fw`, netrc token required) |
| `qcom/x1e80100/microsoft/Denali/qcvss8380.mbn` (video codec) | same repo; from Microsoft's MSI `SurfacePro11_ARM_Win11_26100_26.094.41119.0` (sha256 `8b299016…`, details in its README) |
| `qcom/x1e80100/X1E80100-Microsoft-Surface-Pro-11-tplg.bin` (AudioReach; missed linux-firmware v1.0.4 cut) | built from `github:linux-msm/audioreach-topology` with cmake+alsatplg+m4 |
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
- [x] **Phase 1.5 — audio**: done + verified (UCM overlay pkg via `ALSA_CONFIG_UCM2`, wireplumber no-suspend, filter-chain; default sink `surface_pro_11_speakers`). Ears-on loudness check pending.
- [ ] **Phase 2 — sensors/ISP/face**: face unlock **done** (facelock packaged in the flake repo; enrollment pending). Cameras **done** via the software ISP (SP11 flake `modules/camera.nix`); the hardware ISP needs `camss-icp` kernel patches, `CAMERA_ICP.mbn` and Windows tuning data. Light sensor and power profiles written, see the status table. Charge limit and Flex Keyboard — pending.
- [ ] **Phase 3 — apps**: FEX-Emu (package? not in nixpkgs — port `pkgbuilds/fex-emu-wine` + upstream CMake build), native arm64 Steam (Steam Frame client + Proton ARM64; `arch/pkgbuilds/steam-arm64` PKGBUILD to port), Affinity under wine-proton (compat/wine-apps is x86 — needs rework for binfmt+FEX).
- [ ] **Phase 4 — polish**: banding fix (`sp11-fix-banding`, remodeset 120→60→120 at autostart), ksystemstats Adreno patch, Plasma Keyboard layout + ydotool, HM convergence, agenix, fwupd for firmware updates.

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

- `manualConfig` + their config: nixpkgs' kernel-common patches/flags may bump symbols
  (`oldconfig` fills them silently) — acceptable; validate dmesg on first boot.
- `hardware.firmware` must also land **in the initrd** for the GPU fw (qcdxkmsuc8380):
  verify panel comes up at boot; if late, add `boot.initrd.firmware`/kernelModules tweaks.
- ~~Does the pinned nixpkgs `alsa-ucm-conf` ship the Denali UCM?~~ **No** (verified
  against tag v1.2.16.1: `Qualcomm/x1e80100/` has the Surface **Pro 12in** but no
  MICROSOFT-Surface-Pro-11). Phase 1.5 ships `${sp11-linux}/rootfs/usr/share/alsa/
  ucm2/Qualcomm/x1e80100/{MICROSOFT-Surface-Pro-11.conf,Surface11-HiFi.conf}` + its
  conf.d match via a symlinkJoin over `pkgs.alsa-ucm-conf` (verify with
  `alsaucm list card` at runtime).
- iptsd across suspend: turbineBMW's per-device restart hook exists because the SPI-HID
  digitizer resets on resume; try plain `services.iptsd` first, add the hook if the pen
  dies after resume.
- `opencode` flake input: does `github:anomalyco/opencode` ship `packages.aarch64-linux`?
  If not, tablet opencode stays as a separate HM install (as today) — check when wiring Phase 1.5.
- USB4 dock displays: broken on all X1E machines — don't chase.
- 16 GB RAM: keep `max-jobs` sane for native aarch64 builds; heavy builds (kernel) are
  cross-built on the desktop anyway.

## Reference sources (maintained)

- `github:machineonamission/nixos-surface-pro-11` (local:
  `~/Projects/nixos-surface-pro-11`) — **this machine's own flake**: sp11
  kernel/boot/audio/face modules + `docs/video-decode.md`. `docs/` there is
  where deep-dive analyses live.
- `github:dwhinham/linux-sp11` — Arch SP11 kernel (v7.3.4 branch); its
  cff543312f IRIS DT-enable commit is the proven video-decode recipe.
- `github:turbineBMW/surface-pro-11-linux` — kernel port, rootfs units, UCM, audio m4,
  firmware manifests, `scripts/install.sh` (cmdline + enabled units), docs/BLUETOOTH.md.
- `github:turbineBMW/surface-pro-11-omarchy` — what the tablet runs today (binary pkgs:
  qualcomm-isp-{runtime,libcamera}, facelock, surface-pro-11-face, sensors).
- `github:graham33/nixos-dgx-spark` — aarch64 vendor-kernel + nixos-anywhere NixOS patterns.
- `github:andre4ik3/nixos-surface-pro-11` — dated (6.17-rc3) but the firmware-derivation
  shape and the GRUB/DTB dead-end documentation.
- `~/Projects/tablet-home` (also on the tablet) — Arch-side ground truth: AGENTS.md,
  PKGBUILDs (steam-arm64, fex-emu-wine, wine-aarch64, sp11-*), custom keyboard, banding fix.
