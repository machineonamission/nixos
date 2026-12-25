# llama-swap — local LLM serving + model swapping (all modes).
#
# Every mode runs it; how politely is per mode (modes/specialisations.nix):
# meldesktop.llm.fitTarget is the --fit headroom, meldesktop.llm.ttl becomes
# llama-swap's `globalTTL` — the idle-unload timer for every model that does
# not pin its own `ttl` (title, voice do; models/ specs can too).
#
# The models and profiles themselves live in modules/llm/models (shared with the
# OpenCode config); this module only turns them into llama-swap settings:
#   helpers.nix — spec -> llama-swap entry (all the llama-server flags)
#
# `settings` is freeform YAML; the NixOS module runs `llama-swap -validate`
# against config-schema.json at build time, so typos fail `nixos-rebuild build`.
#
# Don't use `aliases` / `setParamsByID`: aliases show up as separate /v1/models
# rows in OpenCode, and setParamsByID overrides the reasoning_effort that
# OpenCode's variants send. Variants are generated in modules/llm/opencode.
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
    inherit (config.meldesktop.llm) fitTarget titleDevice slotStore; # per-mode --fit headroom / title device / shared KV slot dir
  };
  cfg = config.services.llama-swap;

  # The nixpkgs module validates settings at build time by running
  # `llama-swap -validate` in an env-less sandbox — but apiKeys below uses the
  # `${env.LLAMA_SWAP_KEY}` macro, which fails config load when the var is
  # unset. This wrapper hands -validate a stand-in key (so schema checking
  # keeps working) and passes everything else through untouched. The REAL key
  # arrives at runtime via EnvironmentFile (modules/system/secrets.nix); if it
  # is missing, the service itself fails to load its config — a missing key
  # never silently opens the endpoint.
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

  # Capacity router (routing below). One pool, the RTX's VRAM in MiB. Coders
  # and audio models use `--fit on`, which grabs whatever VRAM is free, so each
  # claims the whole pool: two of them, or one + the GPU voice model, can't
  # coexist. CPU and iGPU models claim nothing, so nothing evicts them and they
  # evict nothing.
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

  # ---- llama-proxy-cache ("kvcache") variants -------------------------------
  # For every llama.cpp model: an `X-kv` twin (unlisted) whose cmd runs
  # lpcache in front of the real server (helpers.nix kvEntry). Selector twins
  # get `-kv` targets, because a profile pin rewrites only the ID the client
  # asks for — never what a selector resolves its targets to (llama-swap
  # internal/server/selector.go), so the selectors need their own variant.
  # Strata models are skipped: no slot save/restore API to proxy (helpers.nix).
  # The `kvcache` profile below pins every raw ID to its twin; switch it on in
  # the web UI (Profiles) or `curl -X PUT localhost:9930/api/profiles/active
  # -d '{"name":"kvcache"}'` — `{"name":null}` switches back. Pins apply before
  # aliases/routing, so OpenCode, HA and the web UI keep using the IDs they
  # already know; /v1/models is unchanged (the twins are unlisted), so
  # llama-claw re-registers nothing when the toggle flips.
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
    # iterate the RAW selector ids (kvSelectors' keys are already suffixed —
    # iterating those produced the nonexistent "S-kv-kv" pins llama-swap
    # rejects at -validate); only selectors that got a variant are pinned
    // lib.mapAttrs' (id: _: lib.nameValuePair id "${id}-kv") (
      lib.filterAttrs (id: _: kvSelectors ? "${id}-kv") catalog.profiles
    );
in
{
  # The same CUDA+Vulkan build llama-swap runs (llama-server, llama-cli, ...),
  # plus the ruriww fork as rama-server, rama-cli, ... and each
  # tiered model's launcher as rama-serve-<id> (helpers.nix), and the Strata
  # engine + its server launcher as strata-serve-<id> (handy for
  # `strata-serve-<id> --port 8137` debugging outside llama-swap).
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
      # Public endpoint (proxied by Nginx Proxy Manager): every consumer —
      # OpenCode (npm llama-claw plugin, settings.nix), HA voice, the web UI —
      # must send this key (Bearer / x-api-key). Resolved from the
      # LLAMA_SWAP_KEY env var at config load (EnvironmentFile from agenix,
      # modules/system/secrets.nix); unset = service refuses to start.
      # Auth-exempt by design (llama-swap v280, internal/server/server.go):
      # GET /health and /wol-health — what HA's binary_sensor.llama_swap_voice
      # polls — plus the UI's install-prompt assets. Everything else 401s.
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
            # Same discovery metadata the models get (helpers.nix metaFor), from
            # the profile's virtual spec. llama-swap renders no capabilities for
            # selectors, so meta.llamaswap.max_input_tokens is what gives them a
            # context window in /v1/models (llama-claw's fallback chain), and
            # reasoning/efforts reach clients that list them.
            metadata = llama.metaFor p.spec;
          }
          // lib.optionalAttrs (p ? settings) { inherit (p) settings; }
        ) catalog.profiles)
        // kvSelectors;

      # The on/off switch. Inactive = every id runs its raw server; active =
      # each id is rewritten to its `-kv` twin before routing, so
      # llama-proxy-cache sits in front of whatever model you ask for, sharing
      # meldesktop.llm.slotStore. This profile is the STARTUP DEFAULT
      # (hooks.on_startup below); `{"name":null}` via the API turns it off for
      # the boot.
      profiles.kvcache = {
        description = "Run every model/selector behind llama-proxy-cache (KV slot save/restore in ${config.meldesktop.llm.slotStore})";
        pins = kvPins;
      };

      # Start with kvcache active (also re-applied after a config reload).
      hooks.on_startup.profile = "kvcache";

      healthCheckTimeout = 500; # seconds; big models load slowly

      # Per-mode idle unload (modes/specialisations.nix): every model without its
      # own `ttl` unloads this long after its last request. Loads are sub-10 s,
      # so an unloaded model is a bad-trade-away ghost, not a lost afternoon.
      globalTTL = config.meldesktop.llm.ttl;

      # Logs are watched live: llama-swap's own decisions at debug, and every
      # stream except per-request HTTP access lines also goes to stdout (= the
      # journal: `journalctl -fu llama-swap`), not only to the web UI's log view.
      # The models' own verbosity/colors are helpers.nix logFlags.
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

  # Static service user instead of the nixpkgs module's DynamicUser: the
  # dynamic uid is reallocated on every service (re)start, and with
  # PrivateUsers the cache then lives behind an idmapped bind mount at
  # /var/cache/private/llama-swap — uid churn orphaned the multi-GB HF cache
  # there (2026-12-14 incident: llama.cpp could no longer write refs/locks, and
  # the mount got so inconsistent that even root couldn't repair it without a
  # restart). A pinned uid means /var/cache/llama-swap keeps the same owner
  # across reboots, and the tree is a plain directory visible from the host.
  # Everything else (all hardening except PrivateUsers — pointless without a
  # userns to pin, and it keeps the idmapped-mount machinery out of the cache
  # path) is upstream's.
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

  # Hugging Face auth for llama-server's -hf downloads: melody's `hf auth login`
  # token, handed to the service as a systemd credential (ProtectHome keeps
  # /home unreadable to the service; the service manager reads the token at
  # start and exposes a private copy in $CREDENTIALS_DIRECTORY). helpers.nix
  # withHf turns it into $HF_TOKEN. The
  # empty SetCredential is the fallback that makes a missing token file non-fatal
  # (logged out of hf = anonymous downloads, not a dead llama-swap). Picked up at
  # the next service start, so after `hf auth login`: systemctl restart llama-swap.
  systemd.services.llama-swap.serviceConfig = {
    LoadCredential = [ "hf-token:/home/melody/.cache/huggingface/token" ];
    SetCredential = [ "hf-token:" ];
    # Strata's engine pins (mlock) its embedding table and expert arena; the
    # systemd default of 8 MiB makes it fall back to VRAM (fine while the card
    # is free) or 4 KB anonymous pages (slow SSD streaming) — engine log lines
    # "cannot pin ... MiB". Infinity is the documented setup for it.
    LimitMEMLOCK = "infinity";
    # If meldesktop.llm.slotStore points at a separate disk (the spare SSD),
    # wait for its mount unit instead of failing on the missing directory.
    RequiresMountsFor = [ config.meldesktop.llm.slotStore ];
    # Upstream hardens the unit with ProtectSystem=strict + only
    # CacheDirectory=llama-swap writable, so anything outside
    # /var/cache/llama-swap is EROFS inside the sandbox — a slotStore on
    # another disk must be added here or llama.cpp's slot saves fail with
    # "Read-only file system" even though the mount is rw on the host.
    ReadWritePaths = [ config.meldesktop.llm.slotStore ];
  };

  # Drop-in place for local model files (models.nix `files` paths). Owned by
  # melody so files can be moved in without root; the llama-swap service can't
  # read /home (ProtectHome), but /var/lib is readable.
  # The KV slot store (meldesktop.llm.slotStore) + lpcache's meta mirror go here
  # too, owned by the service user: llama.cpp refuses to start with a
  # nonexistent --slot-save-path, and tmpfiles-setup runs before the service.
  systemd.tmpfiles.rules = [
    "d /var/lib/llm-models 0755 melody users -"
    "d ${config.meldesktop.llm.slotStore} 0755 llama-swap llama-swap -"
    "d ${config.meldesktop.llm.slotStore}/meta 0755 llama-swap llama-swap -"
  ];

  # Strata tokenizers: extracted at BOOT, not build time — the pack/GGUF files
  # are machine data the nix sandbox can't see, and a 100 GB GGUF doesn't
  # belong in the store anyway. CPU-only, idempotent (self-skip + the unit
  # condition), runs before llama-swap so the serve scripts find the tokenizer.
  # First boot extracts (~6 min, llama-swap waits); later boots skip.
  # (Wrapped in inline imports modules: a whole-attrset `systemd.services =`
  # assignment — or an `options` attribute — clashes with the path assignments
  # above when they share one module file. The `options` one would also force
  # every config key of this module under a `config` wrapper.)
  imports = [
    # The ONE place llama.cpp slot KV saves live, shared by every model served
    # through a `-kv` variant (llama-proxy-cache saves/restores slot KV caches
    # there; file names are model-prefixed, so nothing collides). Point it at a
    # spare SSD to keep the churn off the system disk — mount it where you like
    # (systemd mount unit or bind mount) and set this option; llama-swap.service
    # gets a RequiresMountsFor on the path, so it waits for the mount instead of
    # failing on a missing directory.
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
