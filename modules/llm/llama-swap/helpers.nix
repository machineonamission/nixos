# helpers.nix — turn a model spec (modules/llm/models) into a llama-swap entry.
#
#   entry     — spec -> { name; cmd; checkEndpoint; capabilities; metadata; ... }
#   llama-cpp — the unified CUDA + Vulkan build every entry runs
#   llama-cpp-rama — the ruriww fork "rama" (CUDA only), binaries renamed rama-*
{
  lib,
  pkgs-llama,
  # llama-cpp-src, # flake input `llama-cpp` (master, flake = false)
  rama-src, # flake input `rama` (the ruriww fork, flake = false)
  strata-pkgs, # modules/llm/strata — Strata engine/python packaging + launchers (this file keeps only the entry kind)
  fitTarget, # meldesktop.llm.fitTarget: the mode's --fit headroom (MiB); a spec's `fitt` overrides
  expertPinMiB, # meldesktop.llm.expertPinMiB: locked expert RAM for tiered specs with `modePin`
  expertDma, # meldesktop.llm.expertDma: DMA uploads out of that RAM, same specs
  titleDevice, # meldesktop.llm.titleDevice: "Vulkan0" (iGPU idle) or "cpu" (desktop owns the iGPU: saver/igpu)
  compactionHeadroomPct, # models/default.nix: reply room below ctx when a spec has no inputLimit
  lpcache, # llama-proxy-cache package (kvEntry: KV slot-cache proxy variant)
  slotStore, # meldesktop.llm.slotStore: shared dir for llama.cpp slot KV saves
}:
let
  # Upstream's own Nix expression from a llama.cpp source tree (it tracks the
  # tree, and its web UI uses importNpmLock, so bumps never need a hash update).
  # CUDA arch comes from pkgs-llama's cudaCapabilities ("12.0").
  build =
    src: backends: cpuFlags:
    let
      scope = pkgs-llama.callPackage "${src}/.devops/nix/scope.nix" {
        llamaVersion = "0-unstable-${lib.substring 0 8 src.lastModifiedDate}";
      };
    in
    (scope.llama-cpp.override backends).overrideAttrs (old: {
      cmakeFlags =
        old.cmakeFlags
        ++ cpuFlags
        ++ [
          # shown by `llama-server --version` and /props
          (lib.cmakeFeature "LLAMA_BUILD_COMMIT" src.shortRev)
        ];
    });

  # nixpkgs' vulkan build fetches shaderc at configure time and fails in the
  # sandbox (nixpkgs#607336, fix in PR #605331): drop this once that lands. The
  # revs must match ggml/src/ggml-vulkan/cmake/shaderc/sources.json.
  shadercDeps =
    let
      inherit (pkgs-llama) fetchFromGitHub runCommand;
    in
    runCommand "llama-cpp-shaderc-deps" { } ''
      mkdir -p $out/third_party
      cp -r ${
        fetchFromGitHub {
          owner = "google";
          repo = "shaderc";
          rev = "b64fd42c4a2a9d501c47aca5d3571f7673a5e9cc";
          hash = "sha256-T9+bpLgBQc3XmyMKL3l2Us6ZJ2d7LZJL/FpSCgA3OfE=";
        }
      }/* $out/
      chmod -R +w $out
      ln -s ${
        fetchFromGitHub {
          owner = "KhronosGroup";
          repo = "glslang";
          rev = "e1b562a8bed273a02f30b59b66a5d499793cede5";
          hash = "sha256-Dg51nelPWj19Ug1Eo2NFerDoSxEB0mo8VWsRWkNgcn8=";
        }
      } $out/third_party/glslang
      ln -s ${
        fetchFromGitHub {
          owner = "KhronosGroup";
          repo = "SPIRV-Tools";
          rev = "ef96ed763b43b59b33b31b362f09a02b729fa1c9";
          hash = "sha256-EYMtZe3gcskWKgJ1VTS89poc/RyuzmcnJiOys5qfrwU=";
        }
      } $out/third_party/spirv-tools
      ln -s ${
        fetchFromGitHub {
          owner = "KhronosGroup";
          repo = "SPIRV-Headers";
          rev = "04fd3caa1e8267e4d95c806cad901181728e1006";
          hash = "sha256-RFOwYoGsiGKwUWQqhq2cruLM5oZZPALShn2cR7aUwGw=";
        }
      } $out/third_party/spirv-headers
    '';

  # One binary that sees BOTH devices:
  #   CUDA0   -> RTX 5070 Ti (weights of the main coders)
  #   Vulkan0 -> Intel iGPU  (title models when the iGPU is idle — per mode,
  #              see titleDevice — + separate MTP draft heads)
  llama-cpp =
    (pkgs-llama.llama-cpp.override {
      vulkanSupport = true;
      cudaSupport = true;
    }).overrideAttrs
      (
        finalAttrs: previousAttrs: {
          cmakeFlags = previousAttrs.cmakeFlags ++ [
            (pkgs-llama.lib.cmakeFeature "GGML_VULKAN_SHADERC_SOURCE_DIR" "${shadercDeps}")
          ];
        }
      );

  # The fork is CUDA-only and calls the CPU backend directly, so that backend is
  # linked in, not dlopened. ISA flags are explicit (14700K: AVX2 + AVX-VNNI)
  # because ggml turns its defaults off in the Nix sandbox. Binaries become rama-*.
  llama-cpp-rama-unwrapped = build rama-src { useCuda = true; } (
    map (isa: lib.cmakeBool "GGML_${isa}" true) [
      "SSE42"
      "AVX"
      "AVX2"
      "FMA"
      "F16C"
      "BMI2"
      "AVX_VNNI"
      # CPU-mapped VRAM, for the tiered runtime's direct stores
      "CUDA_RM_MAP"
    ]
  );
  llama-cpp-rama =
    pkgs-llama.runCommand "llama-cpp-rama-${llama-cpp-rama-unwrapped.version}"
      {
        passthru.unwrapped = llama-cpp-rama-unwrapped;
        meta.mainProgram = "rama-server";
      }
      ''
        mkdir -p $out/bin
        for f in ${llama-cpp-rama-unwrapped}/bin/llama-*; do
          [ -x "$f" ] && [ ! -d "$f" ] || continue
          n=$(basename "$f"); ln -s "$f" "$out/bin/rama-''${n#llama-}"
        done
        test -e $out/bin/rama-server
      '';

  # A model file source (models.nix `files`) -> a path llama-server can open:
  #   "/abs/path.gguf"                  used in place (not copied; checked at load)
  #   { url; hash; }                    fetched into the Nix store
  #   { hf = "owner/repo"; file; hash; rev ? "main"; }   same, from Hugging Face
  # Fetched files are fixed-output derivations: put lib.fakeHash, build, and copy
  # the hash nix prints. A fetch the size of the model needs that much free disk.
  fileOf =
    src:
    if builtins.isString src then
      src
    else
      pkgs-llama.fetchurl {
        url = src.url or "https://huggingface.co/${src.hf}/resolve/${src.rev or "main"}/${src.file}";
        inherit (src) hash;
        name = baseNameOf (src.file or src.url);
      };

  # rama-serve-<id>: the fork's launch/<forkDir>/serve.sh with our `env` and the
  # model files linked where it looks for them (share/ mirrors the repo layout).
  tieredServe =
    id: s:
    let
      fork = "${rama-src}/launch/${s.forkDir}";
      extraMargin = lib.max 0 (fitTarget - 128); # 128 MiB is the launchers' own
      env =
        lib.optionalAttrs s.modePin { MOE_POOL_PIN_MB = expertPinMiB; }
        // (if s.modePin && expertDma then { MOE_DYN_DMA = 1; } else s.envNoDma)
        // s.env;
    in
    pkgs-llama.runCommand "rama-serve-${id}" { meta.mainProgram = "rama-serve-${id}"; } ''
      share=$out/share/rama-serve
      mkdir -p $share/models $share/launch/${s.forkDir} $out/bin
      install -m755 ${fork}/serve.sh $share/launch/${s.forkDir}/serve.sh
      ${lib.optionalString (lib.pathExists (
        fork + "/chat_template.jinja"
      )) "ln -s ${fork}/chat_template.jinja $share/launch/${s.forkDir}/chat_template.jinja"}
      ${lib.optionalString (lib.pathExists (
        fork + "/expert-pins.txt"
      )) "ln -s ${fork}/expert-pins.txt $share/launch/${s.forkDir}/expert-pins.txt"}
      patchShebangs $share/launch/${s.forkDir}/serve.sh
      # `env` goes in twice: after the shebang, where a launcher reads its own knobs
      # (BOOST, THREADS, ...), and before the exec, where it overrides the launcher's
      # hardcoded MOE_* exports. The launchers size their VRAM margin for a card nothing
      # else uses; modes with a desktop on it add their fitTarget to that.
      # (Flags need no patch: serve.sh appends "$@", and the last one wins.)
      srv=$share/launch/${s.forkDir}/serve.sh
      head -1 "$srv" | grep -q '^#!' || { echo "tieredServe: ${s.forkDir}/serve.sh has no shebang" >&2; exit 1; }
      grep -q '^exec "' "$srv" || { echo "tieredServe: ${s.forkDir}/serve.sh has no top-level exec line" >&2; exit 1; }
      cat > env.top <<'EOF'
      ${lib.toShellVars env}
      EOF
      sed -i '/./s/^/export /' env.top
      cp env.top env.exec
      ${lib.optionalString (extraMargin > 0) ''
        echo 'export MOE_DYN_FIT_MB=$((MOE_DYN_FIT_MB + ${toString extraMargin}))' >> env.exec
      ''}
      awk '/^exec "/ && !done { while ((getline l < "env.exec") > 0) print l; done = 1 }
           { print }
           NR == 1 { while ((getline l < "env.top") > 0) print l }' "$srv" > serve.new
      cat serve.new > "$srv"
      ${lib.concatStrings (
        lib.mapAttrsToList (
          name: src: "mkdir -p $share/models/${lib.dirOf name}\nln -s ${fileOf src} $share/models/${name}\n"
        ) s.files
      )}
      cat > $out/bin/rama-serve-${id} <<EOF
      #!${pkgs-llama.runtimeShell}
      export LLAMA_SERVER="\''${LLAMA_SERVER:-${llama-cpp-rama-unwrapped}/bin/llama-server}"
      exec $share/launch/${s.forkDir}/serve.sh "\$@"
      EOF
      chmod +x $out/bin/rama-serve-${id}
    '';

  # llama-server launcher that finds the HF token the way the `hf` CLI does
  # (llama.cpp only reads $HF_TOKEN) and logs download progress, which llama.cpp
  # only draws on a TTY.
  withHf =
    name: bin:
    pkgs-llama.writeShellScript "${name}-hf" ''
      if [ -z "''${HF_TOKEN:-}" ]; then
        for f in "''${CREDENTIALS_DIRECTORY:-/nonexistent}/hf-token" "''${HF_TOKEN_PATH:-}" \
          "''${HF_HOME:-''${HOME:-/nonexistent}/.cache/huggingface}/token"; do
          if [ -n "$f" ] && [ -s "$f" ] && [ -r "$f" ]; then
            HF_TOKEN=$(tr -d '[:space:]' < "$f")
            export HF_TOKEN
            break
          fi
        done
      fi

      cache=''${LLAMA_CACHE:-}
      if [ -n "$cache" ] && [ -d "$cache" ]; then
        server=$$
        (
          declare -A last
          idle=0
          while kill -0 "$server" 2>/dev/null && [ "$idle" -lt 6 ]; do
            parts=$(find "$cache" -name '*.downloadInProgress' -printf '%s %P\n' 2>/dev/null)
            if [ -z "$parts" ]; then
              idle=$((idle + 1))
            else
              idle=0
              while read -r size path; do
                rate=$(( (size - ''${last[$path]:-$size}) / 5 / 1048576 ))
                last[$path]=$size
                # models--<org>--<repo>/blobs/<sha256>.downloadInProgress
                repo=''${path%%/*}
                repo=''${repo#models--}
                blob=''${path##*/}
                printf '\e[36m[download]\e[0m %s (blob %.12s)  %d MiB  (%d MiB/s)\n' \
                  "''${repo/--//}" "$blob" $((size / 1048576)) "$rate" >&2
              done <<< "$parts"
            fi
            sleep 5
          done
        ) &
      fi

      exec ${bin} "$@"
    '';

  # The llama.cpp the models run on: upstream master by default, the ruriww fork's
  # binary (rama-server) for specs with `rama = true` (presets.nix).
  server = withHf "llama-server" (lib.getExe' llama-cpp "llama-server");
  ramaServer = withHf "rama-server" (lib.getExe' llama-cpp-rama "rama-server");

  # -lv 4 = trace (prompt-cache and slot decisions); 5 logs every token. Colors are
  # forced because llama-swap reads a pipe.
  logFlags = "-lv 4 --log-colors on --log-prefix --log-timestamps";

  # Where a SEPARATE draft head runs. igpu keeps 100% of the RTX VRAM for the coder.
  draftDevice = {
    igpu = [ "--spec-draft-device Vulkan0 --spec-draft-ngl all" ];
    cpu = [ "--spec-draft-device none --spec-draft-ngl 0" ];
    cuda = [ "--spec-draft-device CUDA0 --spec-draft-ngl all" ];
  };

  # MTP speculative-decode flags. `mtp` is one of:
  #   null   — no speculative decoding
  #   "self" — MTP head embedded in the main GGUF (e.g. blk.64.*)
  #   { file; repo ? <model repo>; nMax ? 2; device ? "igpu"; }
  #          — separate draft .gguf
  mtpFlags =
    hf: mtp:
    if mtp == null then
      [ ]
    else if mtp == "self" then
      [ "--spec-draft-n-max 4" ]
    else
      [
        "--spec-draft-hf ${mtp.repo or hf}"
        "--spec-draft-model ${mtp.file}"
        "--spec-draft-n-max ${toString (mtp.nMax or 2)}"
        "-ctkd q8_0 -ctvd q8_0"
      ]
      ++ draftDevice.${mtp.device or "igpu"};

  capabilities = s: {
    "in" = [ "text" ] ++ lib.optional s.image "image" ++ lib.optional (s.audio or false) "audio";
    out = [ "text" ];
    inherit (s) tools;
    context = s.ctx;
  };

  # The `metadata` block llama-swap serves under meta.llamaswap, derived from the
  # spec in this one place. input_limit is OpenCode's compaction point. Fields:
  # ../AGENTS.md "Discovery metadata".
  inputLimitFor = s: s.inputLimit or (s.ctx - s.ctx * compactionHeadroomPct / 100);
  metaFor = s: {
    # also the context-window fallback for selectors, which get no capabilities
    max_input_tokens = s.ctx;
    max_output_tokens = s.maxOutput;
    input_limit = inputLimitFor s;
    reasoning = {
      supported = s.thinking or true;
      efforts = s.efforts or [ ];
      default = s.effort;
    };
  };

  # Main coder on the RTX. With s.rama it runs the fork's binary, which is
  # CUDA-only: no iGPU draft, no Vulkan mmproj.
  coder = s: {
    inherit (s) name;
    cmd = toString (
      [
        (if s.rama or false then ramaServer else server)
        "--port \${PORT}"
        "-hf ${s.hf}"
      ]
      ++ lib.optional (s.hfFile != null) "-hff ${s.hfFile} --mmproj-auto"
      ++ [
        "--image-min-tokens 1024"
        "--load-mode auto"
        "-t 8 -tb 16"
        "--poll 50"
        "-dev CUDA0 -ngl auto -mg 0"
        "-fa on"
        "--repack"
        "--fit on"
        (if s.fitCtx != null then "--fit-ctx ${toString s.fitCtx}" else "-c ${toString s.ctx}")
        # one headroom per boot mode (modes/specialisations.nix), unless the spec
        # pins its own
        "-fitt ${toString (if s.fitt != null then s.fitt else fitTarget)}"
        (if s.offloadMMProj then "--mmproj-offload --mmproj-device Vulkan0" else "--no-mmproj-offload")
        # vendor sampling defaults
        "--temp 0.6 --top-k 20 --top-p 0.95 --min-p 0.05"
        "-rea on"
        "--jinja"
        "--cache-type-k ${s.kvq} --cache-type-v ${s.kvq}"
        "--spec-type ${if s.mtp != null then "draft-mtp" else "none"}"
        "--host 0.0.0.0"
        "-np ${toString s.np}"
        "-cb --cache-prompt --cache-ram -1 --cache-idle-slots"
        "--slots --threads-http -1 --metrics --webui"
        logFlags
        "--no-warmup"
        "--n-predict ${toString s.maxOutput}"
        "--reasoning-budget ${toString s.reasoningBudget}"
        # penalties OFF (vendor requirement for code: otherwise `{` `=` and
        # indentation tokens get penalised and the model swaps characters)
        "--repeat-penalty 1.0 --presence-penalty 0.0 --frequency-penalty 0.0"
      ]
      ++ s.extra
      ++ mtpFlags s.hf s.mtp
    );
    checkEndpoint = "/health";
    capabilities = capabilities s;
    # surfaced verbatim in /v1/models meta.llamaswap
    metadata =
      (metaFor s)
      // {
        hf_repo = s.hf;
        inherit (s) quant;
      }
      // lib.optionalAttrs (s.hfFile != null) { hf_file = s.hfFile; };
  };

  # Tiny title model, unloaded after 120 s idle. Device per mode (titleDevice).
  title = s: {
    inherit (s) name;
    cmd = toString [
      server
      "--port \${PORT}"
      "-hf ${s.hf}"
      "--temp 0.6 --top-k 20 --top-p 0.95 --min-p 0.0"
      "--presence-penalty ${s.presencePenalty}"
      "-c ${toString s.ctx}"
      "--reasoning-budget ${toString s.reasoningBudget}"
      "--n-predict ${toString s.maxOutput}"
      "--jinja"
      "--host 0.0.0.0"
      "-np 1 -t 4 -tb 8"
      "--no-warmup"
      (if titleDevice == "cpu" then "--device none -ngl 0" else "--device ${titleDevice}")
      logFlags
    ];
    checkEndpoint = "/health";
    ttl = 120;
    metadata = metaFor s;
    capabilities = capabilities s;
  };
  # Home Assistant voice model, on the P-cores or fully on the RTX (`device`).
  # -rea off on both: HA asks for thinking, which these must ignore. Never on the
  # iGPU, it is half as fast as the CPU. Benchmarks: ../models/AGENTS.md "Voice".
  voice = s: {
    inherit (s) name;
    cmd = toString (
      lib.optionals (s.device == "cpu") [
        (lib.getExe' pkgs-llama.util-linux "taskset")
        "-c ${s.cpus}"
      ]
      ++ [
        server
        "--port \${PORT}"
        "-hf ${s.hf}"
        "--no-mmproj"
      ]
      ++ (
        if s.device == "cuda" then
          [ "-dev CUDA0 -ngl all -t 4 -tb 8" ]
        else
          [
            "--device none -ngl 0"
            "-t ${toString s.threads} -tb ${toString s.batchThreads}"
          ]
      )
      ++ [
        "-c ${toString s.ctx}"
        "-np 1"
        "-fa on"
        "--jinja"
        "-rea off --reasoning-budget 0"
        "--n-predict ${toString s.maxOutput}"
        # HA's Assist prompt + tool list is a static ~6-8k-token prefix (live
        # state comes through the GetLiveContext tool), so with the prompt cache
        # every turn after the first is a few-token prefill.
        "--cache-prompt --cache-ram -1"
        "--spec-type ngram-mod"
        "--host 0.0.0.0"
        "--no-warmup"
        logFlags
      ]
      ++ s.extra
    );
    checkEndpoint = "/health";
    metadata = (metaFor s) // {
      hf_repo = s.hf;
    };
    capabilities = capabilities s;
  };
  # Audio-input model: placed like a coder, with the mmproj (audio encoder) on CUDA0.
  audio = s: {
    inherit (s) name;
    cmd = toString (
      [
        server
        "--port \${PORT}"
        "-hf ${s.hf}"
      ]
      ++ lib.optional (s.hfFile != null) "-hff ${s.hfFile}"
      ++ (if s.mmprojUrl != null then [ "-mmu ${s.mmprojUrl}" ] else [ "--mmproj-auto" ])
      ++ [
        "--mmproj-offload --mmproj-device CUDA0"
        "--load-mode auto"
        "-t 8 -tb 16"
        "--poll 50"
        "-dev CUDA0 -ngl auto -mg 0"
        "-fa on"
        "--repack"
        "--fit on"
        (if s.fitCtx != null then "--fit-ctx ${toString s.fitCtx}" else "-c ${toString s.ctx}")
        "-fitt ${toString (if s.fitt != null then s.fitt else fitTarget)}"
        s.sampling
        (
          if s.thinking then
            "-rea on --reasoning-budget ${toString s.reasoningBudget}"
          else
            "-rea off --reasoning-budget 0"
        )
        "--jinja"
        "--cache-type-k ${s.kvq} --cache-type-v ${s.kvq}"
        "--host 0.0.0.0"
        "-np 1"
        "--cache-prompt --cache-ram -1"
        "--slots --threads-http -1 --metrics --webui"
        logFlags
        "--no-warmup"
        "--n-predict ${toString s.maxOutput}"
      ]
      ++ s.extra
    );
    checkEndpoint = "/health";
    capabilities = capabilities s;
    metadata =
      (metaFor s)
      // {
        hf_repo = s.hf;
        inherit (s) quant;
      }
      // lib.optionalAttrs (s.hfFile != null) { hf_file = s.hfFile; }
      // lib.optionalAttrs (s.mmprojUrl != null) { mmproj_url = s.mmprojUrl; };
  };

  # The spec repeats numbers from the fork's serve.sh, because the tablet builds the
  # OpenCode config without the fork. Fail the build when they differ. Only what a
  # launcher declares is compared; ctx is always ours.
  checkServeSh =
    s:
    let
      rawLines = lib.splitString "\n" (builtins.readFile "${rama-src}/launch/${s.forkDir}/serve.sh");
      # join continuation lines, so `-n` matches on the exec line, not in `head -n 1`
      lines = lib.reverseList (
        builtins.foldl' (
          acc: l:
          if acc != [ ] && lib.hasSuffix "\\" (lib.head acc) then
            [
              (builtins.substring 0 (builtins.stringLength (lib.head acc) - 1) (lib.head acc) + " " + l)
            ]
            ++ lib.tail acc
          else
            [ l ] ++ acc
        ) [ ] rawLines
      );
      grab = re: lib.findFirst (m: m != null) null (map (l: builtins.match re l) lines);
      budgets = grab "export MOE_EFFORT_BUDGETS=([^ ]+)";
      budgetPairs = lib.listToAttrs (
        map (
          kv:
          let
            p = lib.splitString ":" kv;
          in
          lib.nameValuePair (lib.head p) (lib.last p)
        ) (lib.splitString "," (lib.head budgets))
      );
      n = grab "exec .* -n ([0-9]+) .*";
      answer = grab "export MOE_THINK_ANSWER=([0-9]+).*";
      actual =
        (lib.optionalAttrs (budgets != null) {
          effortCaps = lib.mapAttrs (_: lib.toInt) (removeAttrs budgetPairs [ "max" ]);
          maxPct = lib.toInt (lib.removeSuffix "%" budgetPairs.max);
        })
        // lib.optionalAttrs (n != null) {
          maxOutput = lib.toInt (lib.head n);
        }
        // lib.optionalAttrs (answer != null) {
          answer = lib.toInt (lib.head answer);
        };
      expected = lib.getAttrs (lib.attrNames actual) s;
    in
    if actual == expected then
      true
    else
      throw "llm: ${s.name}: tiered model spec no longer matches the fork's serve.sh. Set ${builtins.toJSON actual} (now ${builtins.toJSON expected}).";

  # A model on one of the fork's serve.sh launchers, which keep state in
  # $HOME/.cache: point HOME at the service's writable dir.
  tiered =
    s:
    assert checkServeSh s;
    {
      inherit (s) name;
      cmd = toString (
        lib.optionals (s.cpus != null) [
          (lib.getExe' pkgs-llama.util-linux "taskset")
          "-c ${s.cpus}"
        ]
        ++ [
          (lib.getExe (tieredServe s.id s))
          "--port \${PORT}"
        ]
        ++ lib.optional (s.cacheRamMiB != null) "--cache-ram ${toString s.cacheRamMiB}"
        # serve.sh puts our flags last, so these win over its own
        ++ [
          "-c ${toString s.ctx}"
          logFlags
        ]
        ++ s.args
      );
      env = [ "HOME=/var/cache/llama-swap" ];
      checkEndpoint = "/health";
      capabilities = capabilities s;
      metadata = (metaFor s) // {
        inherit (s) quant;
      };
    };

  # A model on Strata (modules/llm/strata). Claims the whole card like `tiered`.
  strata = s: {
    inherit (s) name;
    cmd = toString (
      lib.optionals (s.cpus != null) [
        (lib.getExe' pkgs-llama.util-linux "taskset")
        "-c ${s.cpus}"
      ]
      ++ [
        (lib.getExe (strata-pkgs.serve s.id s))
        "--port \${PORT}"
      ]
    );
    env = [ "HOME=/var/cache/llama-swap" ];
    checkEndpoint = "/health";
    capabilities = capabilities s;
    metadata = (metaFor s) // {
      inherit (s) quant;
    };
  };

  # ---- KV twin ---------------------------------------------------------------
  # The same model behind lpcache, which saves and restores slot KV caches so a
  # known prompt prefix skips its prefill. ../AGENTS.md "KV twins" has the details.
  kvInnerOffset = 30000; # inner port = the port llama-swap assigned + this
  kvSlots =
    s:
    if s.kind == "coder" then
      s.np or 1 # lpcache's N_SLOTS must match the server's -np, else it waits forever for slots that don't exist
    else
      1; # audio/voice/title run -np 1; every serve.sh does too
  kvScript =
    id: s: innerCmd:
    pkgs-llama.writeShellScript "kv-wrap-${id}" ''
      # llama-swap runs this as the model cmd and passes the assigned port as
      # $1: its ''${PORT} macro is expanded in the cmd STRING, not inside this
      # file, so the port can only arrive as an argument.
      set -u
      port="''${1:?usage: kv-wrap <llama-swap-port>}"
      inner=$((port + ${toString kvInnerOffset}))
      export KVC_INNER="$inner"

      ${innerCmd} &
      inner_pid=$!

      # Wait for the backend (its logs keep streaming to the same pipe, so
      # llama-swap still shows load progress; the health endpoint just isn't
      # bound yet). Exit if the load itself dies so llama-swap can fail fast.
      until ${pkgs-llama.curl}/bin/curl -fsS --max-time 2 "http://127.0.0.1:''${inner}/health" >/dev/null 2>&1; do
        kill -0 "$inner_pid" 2>/dev/null || { echo "kv-wrap: backend exited before becoming healthy" >&2; exit 1; }
        sleep 1
      done

      PORT="$port" \
      LLAMA_URL="http://127.0.0.1:''${inner}" \
      N_SLOTS=${toString (kvSlots s)} \
      SLOT_SAVE_PATH=${lib.escapeShellArg slotStore} \
      META_DIR=${lib.escapeShellArg (slotStore + "/meta")} \
      MODEL_ID=${lib.escapeShellArg id} \
      LOG_LEVEL="''${LPCACHE_LOG_LEVEL:-INFO}" \
        ${lpcache}/bin/lpcache &
      kv_pid=$!

      # If either half dies, tear the whole thing down and let llama-swap
      # unload: a lpcache surviving its dead backend would keep answering
      # /v1/models (llama-swap's checkEndpoint) while serving nothing, and
      # the dead server would hold its VRAM claim.
      wait -n "$inner_pid" "$kv_pid"
      kill "$inner_pid" "$kv_pid" 2>/dev/null || true
      exit 1
    '';
  kvEntry =
    id: s: base:
    # The server gets the wrapper's inner port, lpcache the llama-swap port macro
    # as $1. `-a` keeps the KV file names unique per model.
    let
      innerCmd = builtins.replaceStrings [ "--port \${PORT}" ] [ "--port \${KVC_INNER}" ] base.cmd;
    in
    # keep everything else the kind builder set
    builtins.removeAttrs base [
      "cmd"
      "name"
      "checkEndpoint"
      "metadata"
    ]
    // {
      cmd = "${
        kvScript id s (
          innerCmd + " --slot-save-path ${lib.escapeShellArg slotStore} -a ${lib.escapeShellArg id}"
        )
      } \${PORT}";
      name = "${base.name} (KV)";
      # lpcache has no /health; the wrapper only binds this port once the
      # backend is healthy, so a 2xx /v1/models here means the pair is ready.
      checkEndpoint = "/v1/models";
      # requestable (by the profile pins) but kept out of /v1/models: the raw
      # id is the name clients keep using.
      unlisted = true;
      metadata = (base.metadata or { }) // {
        kv_proxy = true;
      };
    };
in
{
  inherit
    llama-cpp
    llama-cpp-rama
    tieredServe
    metaFor
    kvEntry
    ;
  entry =
    s:
    {
      inherit
        coder
        title
        voice
        tiered
        audio
        strata
        ;
    }
    .${s.kind}
      s;
}
