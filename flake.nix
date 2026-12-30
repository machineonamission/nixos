{
  description = "Melody's machines: NixOS system + home-manager config, one flake, one host per nixosConfiguration";

  # Every input must be fetchable from EVERY machine (flake inputs are
  # fetched eagerly, even ones a given host never builds): no git+file paths,
  # ever. Private GitHub inputs need a read-only PAT in ~/.netrc (see
  # README.md "New machine").
  inputs = {
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    # alias (the old `nixpkgs = nixpkgs-unstable;` shorthand was accepted
    # historically; current nix wants an explicit follows)
    nixpkgs.follows = "nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # Declarative flatpaks (Spotify: pkgs.spotify was removed in 26.11).
    nixos-flatpak.url = "github:gmodena/nix-flatpak/latest";
    # NixOS-as-a-WSL-distro support for MelLaptop5 (systemd shim, /etc/wsl.conf,
    # WSL interop, GPU driver libs).
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # Secrets: age-encrypted files committed in ./secrets, decrypted at
    # activation. Recipients live in ./secrets.nix; private keys never in git.
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # opencode CLI + desktop app from upstream's own flake (nixpkgs lags several
    # releases; and we need to match the Windows desktop app's version for the
    # WSL connector on MelLaptop5). Bump with scripts/update-opencode.sh <tag>.
    # No nixpkgs follows on purpose: the node_modules FOD hash upstream ships in
    # nix/hashes.json (bot-maintained in their CI) is only valid for the Bun in
    # their own pinned nixpkgs. Wired up in modules/llm/opencode/.
    opencode.url = "github:anomalyco/opencode/v2.6.6";
    # llama.cpp from source, tracking master (nixpkgs lags weeks behind new
    # model architectures). Built with upstream's own .devops/nix expression on
    # pkgs-llama (modules/llm/llama-swap/helpers.nix). Bump:
    # `nix flake update llama-cpp` (full CUDA rebuild). Not a flake on purpose:
    # its flake pulls flake-parts and its own nixpkgs, and we only need the
    # source tree.
    # llama-cpp = {
    #   url = "github:ggml-org/llama.cpp/v1.1.1";
    #   flake = false;
    # };
    # The rama fork (tiered MoE runtime for Qwen3.8-Flash-Next), straight
    # from ruriww's main — flake.lock pins the current HEAD at `nix flake
    # update rama`, so "latest commit" without losing reproducibility.
    # Built the same way as `llama-cpp`, installed as rama-* so it
    # coexists (modules/llm/llama-swap/helpers.nix).
    # PRIVATE repo: every machine needs a CLASSIC PAT with `repo` scope in
    # ~/.netrc (and /root/.netrc for rebuilds). Fine-grained PATs do NOT work
    # for repos owned by someone else, only repos of the token's owner. See README.md.
    # TEMPORARILY pointed at Melody's fork (kept in sync by fast-forward pushes)
    # for the abliteration-LoRA commit that ruriww has not merged yet (Ruby is
    # away). Before the next `nix flake update rama`, fetch ruriww's
    # main into the fork's main, or this silently pins a fork-only tree.
    # Switch back (once merged upstream) by swapping the two url lines:
    # rama = { url = "github:ruriww/llama.cpp?ref=main"; flake = false; };
    #    rama = {
    #      url = "github:machineonamission/llama.cpp?ref=main";
    #      flake = false;
    #    };
    # Discord Phoenix + Sunbird (client mod) from Kalkaro's standalone flake:
    # packages.x86_64-linux.sunbird bundles the Phoenix distro with the pinned
    # Sunbird libphoenix loader + desktop entry. The upstream sunbird flake
    # only exports build tooling, not the app. Bump versions by bumping this
    # input (upstream pins them in its flake.nix).
    sunbird-flake.url = "github:Kalkaro/sunbird-flake";
    # Strata (https://github.com/Niko1221/Strata): RAM/SSD-tiered runtime for
    # Qwen3.8-Flash-Next. Only its source tree is used: the engine is built by
    # modules/llm/llama-swap/helpers.nix (its own CUDA 13.0 recipe, so not the
    # pkgs-llama-default 13.5) and its Python server fronts it as a llama-swap
    # `cmd` profile (models.nix: Qwen3.8-Flash-Next-Strata). Upstream has no
    # Nix package. Bump: `nix flake update strata` (engine rebuild).
    strata = {
      url = "github:Niko1221/Strata/v0.2.29";
      flake = false;
    };
    # Surface Pro 11 (X1E80100) kernel port + platform bits for MelTab1:
    # kernel/port-7.3/{config,sp11-port-7.3.patch}, rootfs services + udev,
    # audio UCM/filter-chain sources, firmware manifests. Source-only, MIT;
    # bump with `nix flake update sp11-linux` (full kernel rebuild).
    # See modules/hardware/surface-pro-11.nix + docs/meltab1-migration.md.
    sp11-linux = {
      url = "github:turbineBMW/surface-pro-11-linux";
      flake = false;
    };
    # PRIVATE (netrc token required, see README): the five non-redistributable
    # Denali firmware blobs, byte-identical to the live MelTab1 install.
    sp11-fw = {
      url = "github:machineonamission/sp11-firmware";
      flake = false;
    };
    # SP11 NixOS module (kernel + boot + audio), extracted from this repo for
    # reuse (2026-12-30). We keep our own sp11-linux/sp11-fw inputs and make
    # the module follow them: one lock, one kernel store path, and the private
    # firmware never leaves this repo. Local dev: add
    #   --override-input surface-pro-11 path:/home/melody/Projects/nixos-surface-pro-11
    # to the build (never commit a path: input).
    surface-pro-11 = {
      url = "github:machineonamission/nixos-surface-pro-11";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.sp11-linux.follows = "sp11-linux";
    };
  };

  outputs =
    inputs@{ nixpkgs-unstable, self, ... }:
    let
      system = "x86_64-linux";

      # Separate CUDA-enabled package set, so cudaSupport doesn't change (and
      # un-cache) every other package. Only the llama module uses it.
      pkgs-llama = import nixpkgs-unstable {
        inherit system;
        config = {
          allowUnfree = true;
          cudaSupport = true;
          cudaCapabilities = [ "12.0" ];
          nvidia.acceptLicense = true;
        };
      };

      # Upstream's opencode flake, shared by every host that builds opencode
      # itself (desktop + WSL laptop). modules/llm/opencode/package.nix wraps it.
      opencodePkgs = inputs.opencode.packages.${system};

      # One host = one directory under ./hosts + one line here. sharedModules
      # every host wants (agenix) is wired here so a new host cannot forget it.
      # `system` defaults to the x86_64 desktop/laptop; MelTab1 (aarch64
      # tablet) passes its own.
      mkSystem =
        {
          system ? "x86_64-linux",
          modules,
        }:
        nixpkgs-unstable.lib.nixosSystem {
          inherit system;
          # `self` is deliberately NOT in specialArgs: a module forcing self
          # would recurse into the very toplevel being built.
          specialArgs = {
            inherit
              inputs
              pkgs-llama
              opencodePkgs
              ;
          };
          modules = [ inputs.agenix.nixosModules.default ] ++ modules;
        };
    in
    {
      # MelDesktop3: the x64 desktop. Boot modes (normal/saver/igpu/headless)
      # are specialisations of it (modules/modes/specialisations.nix), so a
      # single nixos-rebuild builds them all.
      nixosConfigurations.MelDesktop3 = mkSystem {
        modules = [
          ./hosts/meldesktop3/configuration.nix
          inputs.nixos-flatpak.nixosModules.nix-flatpak
          inputs.home-manager.nixosModules.home-manager
        ];
      };

      # MelLaptop5: HP OMEN gaming laptop, Windows 11 host, NixOS under WSL2
      # (until it gets a native install). CLI-only: no desktop, no local
      # llama-swap — the models come over https://llama-swap.melhome.me.
      nixosConfigurations.MelLaptop5 = mkSystem {
        modules = [
          inputs.nixos-wsl.nixosModules.default
          ./hosts/mellaptop5/configuration.nix
          inputs.home-manager.nixosModules.home-manager
        ];
      };

      # MelTab1: Surface Pro 11 OLED (Snapdragon X1E80100, aarch64). Boots a
      # turbineBMW sp11 kernel (modules/hardware/surface-pro-11.nix); HM is
      # wired up here (Phase 4 — the old standalone tablet-home flake is
      # retired; see hosts/meltab1/home.nix).
      nixosConfigurations.MelTab1 = mkSystem {
        system = "aarch64-linux";
        modules = [
          ./hosts/meltab1/configuration.nix
          inputs.home-manager.nixosModules.home-manager
        ];
      };

      # Any future host that isn't NixOS (like the tablet before the NixOS
      # install, or a phone) can consume the same opencode module from its own
      # standalone home-manager flake:
      #   programs/imports = [ inputs.m2.homeManagerModules.opencode ]
      #   m2.opencode.host = "tablet"; (+ package from its own inputs)
      homeManagerModules.opencode = ./modules/llm/opencode/hm-module.nix;
      homeManagerModules.default = self.homeManagerModules.opencode;
    };
}
