# Surface Pro 11 (Snapdragon X Elite X1E80100, codename "Denali") support:
# custom kernel (turbineBMW's sp11 7.3 port), non-redistributable firmware,
# DTB + systemd-boot wiring, and the handful of platform services.
#
# Plan + sources: ../../docs/meltab1-migration.md. Phase 1 scope: boot,
# firmware, Bluetooth address fixup, cpufreq boost, touch/pen (iptsd).
# Audio UCM/filter-chain, ISP cameras, ALS, face unlock: later phases (see doc).
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.hardware.surfacePro11;
  sp11 = inputs.sp11-linux;

  # turbineBMW's build identity: the tree self-reports 7.2.0 (7.3 merge-window
  # snapshot, no v7.3 tag existed yet) and the release name comes from
  # KERNELRELEASE= in their build script. In nixpkgs, manualConfig derives
  # kernel.release from Makefile + CONFIG_LOCALVERSION and *fails the build*
  # unless it matches modDirVersion — so rewrite the one config line.
  kernelVersion = "7.2.0-sp11-73beta1";

  kernelConfig = pkgs.runCommand "sp11-kernel-config" { } ''
    substitute ${sp11}/kernel/port-7.3/config $out \
      --replace 'CONFIG_LOCALVERSION=""' 'CONFIG_LOCALVERSION="-sp11-73beta1"'
  '';

  # Base: mainline snapshot 548e7bcd0c54 (BUILDINFO in kernel/port-7.3/).
  # The flat end-state patch applies cleanly to this exact snapshot (verified
  # with patch -p1 --dry-run).
  kernel = pkgs.linuxKernel.packagesFor (
    pkgs.linuxKernel.manualConfig {
      pname = "linux-sp11";
      version = kernelVersion;

      src = pkgs.fetchzip {
        url = "https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/snapshot/548e7bcd0c5460ddcbca9600cea603ebeebf4da7.tar.gz";
        hash = "sha256-eptSoicdrAECqyj4dqs0qbNeZML4jn1ziQeJyOWEUEo=";
        name = "linux-sp11-base";
      };

      configfile = kernelConfig;

      # configfile is a derivation, not a plain path, so nixpkgs would skip
      # eval-time config parsing and set config = { } → isModular false → no
      # modules output → the initrd modules closure depmods an empty lib/modules
      # ("kernel version is ." / depmod Bad version). allowImportFromDerivation
      # triggers builtins.readFile on configfile (IFD) so CONFIG_MODULES=y is
      # seen and the modules output is produced.
      allowImportFromDerivation = true;

      # manualConfig ships no default patches; bridge_stp_helper +
      # request_key_helper are the nixpkgs-kernel conventions vendor trees miss
      # (point the kernel at NixOS helper paths). The DGX Spark project hit the
      # same omission (graham33/nixos-dgx-spark modules/dgx-spark.nix).
      kernelPatches = [
        {
          name = "sp11-port-7.3";
          patch = "${sp11}/kernel/port-7.3/sp11-port-7.3.patch";
        }
        pkgs.kernelPatches.bridge_stp_helper
        pkgs.kernelPatches.request_key_helper
      ];

      # manualConfig passes features = { } through; the systemd-boot module and
      # the initrd code read efiBootStub. arm64 Image is a PE with the stub
      # linked in (CONFIG_EFI_STUB=y in their config).
      features = {
        efiBootStub = true;
        zfsSupport = false;
      };

      extraMeta.branch = "7.2";
    }
  );

  # ---- firmware (see firmware/external-required.tsv in the sp11 repo) ----

  # The five non-redistributable Denali blobs (GPU secure fw, ADSP/CDSP images
  # + DTBs). Provenance: private mirror of the EXACT bytes running on the live
  # MelTab1 install (verified 2026-12-21) — WOA-Project/Qualcomm-Reference-
  # Drivers, which turbineBMW's installer harvests from, carries older variants
  # of three of them (qcdxkmsuc8380.mbn and both CDSP files hash differently;
  # the tsv manifest itself is "informational only" per their sp11-firmware.py
  # and is two files off the live unit too). Flaky provenance = wrong GPU
  # firmware = dead panel, so we pin the hardware-proven bytes instead.
  sp11Firmware = pkgs.runCommand "sp11-firmware" { } ''
    mkdir -p $out/lib/firmware/qcom/x1e80100
    cp -r ${inputs.sp11-fw}/microsoft $out/lib/firmware/qcom/x1e80100/microsoft
    chmod -R a+rX $out
  '';

  # AudioReach topology: without it the sound card never registers; the kernel
  # loads it by the sound node's model name. Merged upstream but missed the
  # linux-firmware v1.0.4 cut (dwhinham's sp11-audioreach-topology PKGBUILD).
  audioTopology = pkgs.stdenv.mkDerivation {
    pname = "sp11-audioreach-topology";
    version = "20260918";
    src = pkgs.fetchFromGitHub {
      owner = "linux-msm";
      repo = "audioreach-topology";
      rev = "993a17dcb672357998a463a73f120064d6c74f4f";
      hash = "sha256-L2qem2uUvV/AgQRZCl/LOmAdaWyc13pDTlNjEXDtgVc=";
    };
    nativeBuildInputs = [
      pkgs.cmake
      pkgs.alsa-utils # alsatplg
      pkgs.m4
    ];
    configurePhase = "true";
    buildPhase = ''
      runHook preBuild
      cmake -B build -S .
      cmake --build build --target topology_X1E80100-Microsoft-Surface-Pro-11
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm644 build/qcom/x1e80100/X1E80100-Microsoft-Surface-Pro-11-tplg.bin \
        $out/lib/firmware/qcom/x1e80100/X1E80100-Microsoft-Surface-Pro-11-tplg.bin
      runHook postInstall
    '';
  };

  # WCN7850 (WiFi7) board-2.bin in linux-firmware carries many board configs;
  # the ath12k loader on this machine wants the matching one as board.bin
  # (bus=pci,vendor=17cb,...,qmi-board-id=255), extracted with QCA's bdencoder.
  ath12kBoard = pkgs.stdenvNoCC.mkDerivation {
    pname = "sp11-ath12k-board";
    version = "20261219"; # andre4ik3/nixos-surface-pro-11 pin
    nativeBuildInputs = [ pkgs.python3 ];
    src = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/qca/qca-swiss-army-knife/f2164085920540f4ecbfa0b12959918c601724b6/tools/scripts/ath12k/ath12k-bdencoder";
      hash = "sha256-hzn/GVo7nZmuBpuBsEZUcf928w03cgANq+kaUlGmeYA=";
    };
    buildCommand = ''
      mkdir -p $out/lib/firmware/ath12k/WCN7850/hw2.0
      python3 $src --extract ${pkgs.linux-firmware}/lib/firmware/ath12k/WCN7850/hw2.0/board-2.bin
      mv 'bus=pci,vendor=17cb,device=1107,subsystem-vendor=17cb,subsystem-device=3378,qmi-chip-id=2,qmi-board-id=255.bin' \
        $out/lib/firmware/ath12k/WCN7850/hw2.0/board.bin
      find "$out" -exec touch --date=2000-01-01 {} +
    '';
  };

  # Port of rootfs/usr/local/libexec/sp11-bluetooth-address (substitute the
  # bash path; btmgmt comes via the service's `path`).
  btAddressHelper = pkgs.runCommand "sp11-bluetooth-address" { } ''
    mkdir -p $out/bin
    substitute ${sp11}/rootfs/usr/local/libexec/sp11-bluetooth-address $out/bin/sp11-bluetooth-address \
      --replace '#!/bin/bash' '#!${pkgs.bash}/bin/bash'
    chmod +x $out/bin/sp11-bluetooth-address
  '';
in
{
  options.hardware.surfacePro11.enable = lib.mkEnableOption ''
    Microsoft Surface Pro 11 (X1E80100 "Denali") support: custom sp11 kernel,
    firmware, DTB booting and platform services
  '';

  config = lib.mkIf cfg.enable {
    boot.kernelPackages = lib.mkDefault kernel;

    # Boot: systemd-boot + EFI stub; the OLED Denali DTB is installed on the
    # ESP and referenced from every boot entry (nixpkgs systemd-boot
    # installDeviceTree, driven by hardware.deviceTree.name below).
    boot.loader.systemd-boot.enable = lib.mkDefault true;
    boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;
    hardware.deviceTree.name = lib.mkDefault "qcom/x1e80100-microsoft-denali-oled.dtb";

    # turbineBMW scripts/install.sh's exact cmdline (minus quiet/splash).
    # clk_ignore_unused/pd_ignore_unused are legacy from the dwhinham era and
    # deliberately NOT set (audited out in their repo).
    boot.kernelParams = [
      "loglevel=7"
      "systemd.tpm2_wait=false"
      "efi_pstore.pstore_disable=0"
      "mem_sleep_default=deep"
      "cpufreq.default_governor=schedutil"
      # Default is 10 s, which expires around switch-root, just as udev loads
      # the display/GPU clock drivers off the real root. See gpucc below.
      "deferred_probe_timeout=60"
    ];

    boot.supportedFilesystems = [ "xfs" ];

    # Opt out of nixpkgs' default initrd module list: our kernel is a 7.3-rc
    # snapshot whose config predates some 7.2-final additions (xhci_pci_prom21
    # is in the defaults for kernel >= 7.2 but CONFIG_USB_XHCI_PCI_PROM21 does
    # not exist in this tree). Everything boot-critical is builtin here
    # (XFS=y, xhci_hcd/xhci_pci=y, USB_HID=y, HID_GENERIC=y); the initrd also
    # needs NVMe, its Qualcomm PCIe PHY — and the TCSRCC clock controller that
    # PHY (and the 1bf8000/1c08000 root ports) consume for their clock-parent
    # chain: modules.dep has no idea DT phandle clock providers exist, so the
    # coldplug-computed set silently omits tcsrcc, the PHY defers forever, and
    # the NVMe controller never enumerates. turbineBMW's ISO MODULES= and
    # dwhinham's build.sh both load tcsrcc-x1e80100 first for the same reason.
    #
    # gpucc is the same trap for the screen: the GPU's IOMMU (3da0000.iommu,
    # builtin arm-smmu) waits for it, and if it isn't there before the
    # deferred probe timeout the IOMMU fails for good with -110, adreno fails
    # with -19, and msm takes the panel down with it: no /dev/dri/card*, black
    # screen, everything else fine. Loaded from the real root it was a coin
    # flip per boot (12.5-14 s vs a ~12.7 s timeout), whatever the generation.
    # turbineBMW's initcpio preloads it too.
    boot.initrd.includeDefaultModules = false;
    boot.initrd.availableKernelModules = [
      "tcsrcc_x1e80100"
      "gpucc_x1e80100"
      "phy_qcom_qmp_pcie"
      "nvme"
      "usb_storage"
      "uas"
    ];
    boot.initrd.kernelModules = [
      "tcsrcc_x1e80100"
      "gpucc_x1e80100"
      "phy_qcom_qmp_pcie"
    ];

    # turbineBMW's config has CONFIG_TCG_CRB unset (the SP11's TPM is an SPI
    # CR50 secure element, not a TPM2 CRB device), so the tpm-crb module can
    # never exist. nixpkgs' systemd initrd unconditionally wants it on
    # aarch64 (tpm2.nix) — Arch masks tpm2.target for the same reason.
    boot.initrd.systemd.tpm2.enable = false;

    hardware.enableRedistributableFirmware = lib.mkDefault true;
    hardware.firmware = [
      sp11Firmware
      audioTopology
      ath12kBoard
    ];

    # WCN7850 comes up as an *unconfigured* HCI controller: its public address
    # must be written from the MacAddressEmulationAddress-* EFI variable before
    # bluetoothd starts (port of turbineBMW's rootfs unit).
    systemd.services.sp11-bluetooth-address = {
      description = "Configure Surface Pro 11 Bluetooth public address";
      after = [ "sys-subsystem-bluetooth-devices-hci0.device" ];
      before = [ "bluetooth.service" ];
      wantedBy = [ "bluetooth.target" ];
      path = [ pkgs.bluez ]; # btmgmt
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        CapabilityBoundingSet = "CAP_NET_ADMIN";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        RestrictAddressFamilies = "AF_BLUETOOTH AF_UNIX";
      };
      script = "${btAddressHelper}/bin/sp11-bluetooth-address hci0";
    };

    # The 7.3 port enables boost support; without this the performance profile
    # tops out at 2515200 kHz instead of 3417600 (rootfs sp11-cpufreq-boost).
    systemd.services.sp11-cpufreq-boost = {
      description = "Enable cpufreq boost (SP11 7.3 port kernel only)";
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionKernelVersion = "*-sp11-73*";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "/bin/sh -ec 'echo 1 > /sys/devices/system/cpu/cpufreq/boost; [ \"$(cat /sys/devices/system/cpu/cpufreq/boost)\" = 1 ]'";
        ExecStop = "/bin/sh -c 'echo 0 > /sys/devices/system/cpu/cpufreq/boost'";
      };
    };

    # Touch + stylus over HID-over-SPI. Arch runs stock iptsd today (its own
    # udev rules tag the hidraw device and start an instance), which works on
    # this hardware, so start with nixpkgs' services.iptsd; if the pen dies
    # after resume, port rootfs/etc/systemd/system/sp11-iptsd@.service + the
    # 70-sp11-iptsd.rules + the suspend hook (see docs plan, Phase 1).
    services.iptsd.enable = lib.mkDefault true;

    # TODO Phase 1.5: UCM overlay (if nixpkgs alsa-ucm-conf lacks the Denali
    # conf.d match), wireplumber 51-sp11-speaker-no-suspend.conf, loud
    # filter-chain (userspace/audio m4 + swh-plugins).
    # TODO Phase 2: sp11-sensors, IR camera + facelock, charge-limit,
    # flex-keyboard pairing, power-profiles-daemon cpufreq patch.
  };
}
