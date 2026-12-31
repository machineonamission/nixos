# The llama-swap service: turns the model list (../models) into settings. The
# flags per model kind are in helpers.nix, background in ../AGENTS.md.
#
# `settings` is schema-checked at build time. Don't use `aliases` (duplicate
# /v1/models rows) or `setParamsByID` (overrides OpenCode's effort variants).
{
  config,
  lib,
  pkgs,
  pkgs-llama,
  inputs,
  ...
}:
let
  catalog = import ../models { inherit lib; };
  strata-pkgs = import ../strata {
    inherit lib pkgs-llama;
    strata-src = inputs.strata;
  };
  # llama-proxy-cache: built once here, used by helpers.nix (kvEntry wrappers)
  # and shipped in systemPackages for poking at the running proxies.
  lpcache = import ../llama-proxy-cache/package.nix {
    inherit pkgs;
    src = inputs.llama-proxy-cache;
  };
  llama = import ./helpers.nix {
    inherit
      lib
      pkgs-llama
      strata-pkgs
      lpcache
      ;
    inherit (catalog) compactionHeadroomPct;
    # llama-cpp-src = inputs.llama-cpp;
    rama-src = inputs.rama;
    # per-mode --fit headroom / locked expert RAM / title device, and the shared KV slot dir
    inherit (config.meldesktop.llm)
      fitTarget
      expertPinMiB
      expertDma
      titleDevice
      slotStore
      ;
  };
  cfg = config.services.llama-swap;

  # `llama-swap -validate` runs at build time without LLAMA_SWAP_KEY, which apiKeys
  # needs: give it a placeholder. At runtime a missing key still stops the service.
  llama-swap-wrapped =
    let
      real = import ./package.nix { inherit pkgs; };
    in
    pkgs.writeShellScriptBin "llama-swap" ''
      if [[ " $* " == *" -validate "* ]]; then
        export LLAMA_SWAP_KEY="''${LLAMA_SWAP_KEY:-nix-validate-placeholder}"
      fi
      exec "${real}/bin/llama-swap" "$@"
    '';

  # Normal mode: the desktop owns the dGPU, and the GPU voice model claims a fixed
  # ~9 GB (-ngl all, no --fit), so it never loads there: `jarvis` runs CPU-only.
  selectorTargets =
    targets:
    if config.meldesktop.mode == "normal" then
      lib.filter (
        t:
        let
          s = catalog.models.${t};
        in
        !(s.kind == "voice" && s.device == "cuda")
      ) targets
    else
      targets;

  # Capacity router pool: the RTX's VRAM in MiB. Full-card models claim all of it,
  # so loading one evicts the other. CPU and iGPU models claim nothing.
  vramMiB = 16000;
  routing =
    s:
    if
      lib.elem s.kind [
        "coder"
        "tiered"
        "strata"
        "audio"
      ]
    then
      {
        capacities.vram = vramMiB;
        evict_cost = 100; # never worth unloading for voice (the selector skips it anyway)
      }
    else if s.kind == "voice" then
      {
        inherit (s) ttl;
      }
      // lib.optionalAttrs (s.device == "cuda") { capacities.vram = s.vramMiB; }
    else
      { };

  # ---- KV twins --------------------------------------------------------------
  # An unlisted `X-kv` twin per llama.cpp model and selector. Selectors need their
  # own, because a profile pin rewrites only the requested id. ../AGENTS.md "KV twins".
  kvKinds = [
    "coder"
    "tiered"
    "audio"
    "voice"
    "title"
  ];
  kvModelsRaw = lib.filterAttrs (_: s: lib.elem s.kind kvKinds) catalog.models;
  kvModels = lib.mapAttrs' (
    id: s:
    lib.nameValuePair "${id}-kv" (
      llama.kvEntry id s ((llama.entry (s // { inherit id; })) // routing s)
    )
  ) kvModelsRaw;

  kvSelectorOf =
    id: p:
    let
      targets = map (t: "${t}-kv") (
        lib.filter (t: lib.elem catalog.models.${t}.kind kvKinds) (selectorTargets p.targets)
      );
    in
    lib.optionalAttrs (targets != [ ]) {
      "${id}-kv" = {
        inherit (p)
          strategy
          name
          description
          ;
        inherit targets;
        unlisted = true;
        metadata = llama.metaFor p.spec;
      }
      // lib.optionalAttrs (p ? settings) { inherit (p) settings; };
    };
  kvSelectors = lib.mergeAttrsList (lib.mapAttrsToList kvSelectorOf catalog.profiles);

  kvPins =
    lib.mapAttrs' (id: _: lib.nameValuePair id "${id}-kv") kvModelsRaw
    # the raw selector ids: kvSelectors' keys already end in -kv
    // lib.mapAttrs' (id: _: lib.nameValuePair id "${id}-kv") (
      lib.filterAttrs (id: _: kvSelectors ? "${id}-kv") catalog.profiles
    );
in
{
  # The server builds, plus rama-serve-<id> and strata-serve-<id> for debugging.
  environment.systemPackages = [
    llama.llama-cpp
    llama.llama-cpp-rama
    strata-pkgs.cli # `strata` on PATH = the terminal CLI (the engine is execed by store path)
    cfg.package
    lpcache # `lpcache` on PATH: the KV proxy the -kv variants run (handy for manual debugging against a running server)
  ]
  ++ lib.mapAttrsToList llama.tieredServe (lib.filterAttrs (_: s: s.kind == "tiered") catalog.models)
  ++ lib.mapAttrsToList strata-pkgs.serve (lib.filterAttrs (_: s: s.kind == "strata") catalog.models);

  services.llama-swap = {
    enable = true;
    package = llama-swap-wrapped;
    inherit (catalog) port;
    listenAddress = "0.0.0.0"; # reachable via https://llama-swap.melhome.me (NPM on MelServer3)
    settings = {
      # Public endpoint: every client sends this key (agenix, EnvironmentFile).
      # Only GET /health and /wol-health work without it.
      apiKeys = [ "\${env.LLAMA_SWAP_KEY}" ];

      models =
        (lib.mapAttrs (id: s: llama.entry (s // { inherit id; }) // routing s) catalog.models) // kvModels;
      selectors =
        (lib.mapAttrs (
          _: p:
          {
            inherit (p)
              strategy
              name
              description
              ;
            targets = selectorTargets p.targets;
            # same metadata as a model, from the profile's virtual spec
            metadata = llama.metaFor p.spec;
          }
          // lib.optionalAttrs (p ? settings) { inherit (p) settings; }
        ) catalog.profiles)
        // kvSelectors;

      # Rewrites every id to its -kv twin. On at startup; {"name":null} on
      # /api/profiles/active turns it off until the next start.
      profiles.kvcache = {
        description = "Run every model/selector behind llama-proxy-cache (KV slot save/restore in ${config.meldesktop.llm.slotStore})";
        pins = kvPins;
      };

      # Start with kvcache active (also re-applied after a config reload).
      hooks.on_startup.profile = "kvcache";

      healthCheckTimeout = 500; # seconds; big models load slowly

      # idle unload per mode; a model's own `ttl` wins
      globalTTL = config.meldesktop.llm.ttl;

      # everything except per-request access lines also goes to the journal
      logLevel = "debug";
      logToStdout = "proxy,upstream";
      sendLoadingState = false; # don't inject loading updates into reasoning
      includeAliasesInList = false;

      routing.router = {
        use = "capacity";
        settings.capacity.pools.vram = vramMiB;
      };

      # No preload: the GPU voice model loads on demand (the `jarvis` selector) and
      # unloads on its ttl, so nothing sits in VRAM while idle.
    };
  };

  # A fixed uid instead of DynamicUser: changing uids orphaned the HF cache in
  # /var/cache/llama-swap (2026-12-14).
  users.users.llama-swap = {
    isSystemUser = true;
    uid = 967;
    group = "llama-swap";
    home = "/var/cache/llama-swap";
    createHome = false;
    shell = pkgs.shadow;
  };
  users.groups.llama-swap.gid = 967;

  systemd.services.llama-swap.serviceConfig = {
    User = "llama-swap";
    Group = "llama-swap";
    DynamicUser = lib.mkForce false;
    PrivateUsers = lib.mkForce false;
  };

  # The service runs with a restricted environment, so point the
  # Vulkan loader straight at Intel's ICD (exposes the iGPU as Vulkan0; the RTX
  # is reached through CUDA).
  systemd.services.llama-swap.environment.VK_ICD_FILENAMES = config.meldesktop.intelIcd;

  # melody's `hf auth login` token as a credential (the service can't read /home).
  # The empty SetCredential makes a missing file non-fatal. Restart llama-swap after
  # logging in.
  systemd.services.llama-swap.serviceConfig = {
    LoadCredential = [ "hf-token:/home/melody/.cache/huggingface/token" ];
    SetCredential = [ "hf-token:" ];
    # Strata and the rama expert pool lock several GiB of RAM
    LimitMEMLOCK = "infinity";
    # If meldesktop.llm.slotStore points at a separate disk (the spare SSD),
    # wait for its mount unit instead of failing on the missing directory.
    RequiresMountsFor = [ config.meldesktop.llm.slotStore ];
    # ProtectSystem=strict leaves only the cache dir writable
    ReadWritePaths = [ config.meldesktop.llm.slotStore ];
  };

  # Model files, put there by melody, and the KV slot store (llama.cpp won't start
  # without its directory).
  systemd.tmpfiles.rules = [
    "d /var/lib/llm-models 0755 melody users -"
    "d ${config.meldesktop.llm.slotStore} 0755 llama-swap llama-swap -"
    "d ${config.meldesktop.llm.slotStore}/meta 0755 llama-swap llama-swap -"
  ];

  # Inline modules, because `options` and a whole `systemd.services =` can't share
  # the attrset above. Strata tokenizers are extracted at boot, before llama-swap:
  # the GGUFs are machine data the build sandbox can't see.
  imports = [
    # one dir for every model's KV saves; file names are model-prefixed
    ({
      options.meldesktop.llm.slotStore = lib.mkOption {
        type = lib.types.str;
        default = "/var/cache/llama-swap/kv-slots";
        description = "Shared directory for llama.cpp slot KV saves used by the llama-swap -kv (llama-proxy-cache) model variants.";
      };
    })
    ({
      systemd.services = lib.mapAttrs' (
        id: s:
        lib.nameValuePair "strata-tokenizer-${id}" {
          description = "Strata tokenizer for ${id} (extracted from ${s.modelGguf})";
          after = [ "systemd-tmpfiles-setup.service" ];
          before = [ "llama-swap.service" ];
          wantedBy = [ "multi-user.target" ];
          unitConfig.ConditionPathExists = "!${s.tokenizerDir}/tokenizer.json";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # extraction is a full GGUF metadata pass + tokenizer build; give it room
            TimeoutStartSec = 3600;
            ExecStart = strata-pkgs.extractTokenizer id s;
          };
        }
      ) (lib.filterAttrs (_: s: s.kind == "strata") catalog.models);
    })
  ];
}
