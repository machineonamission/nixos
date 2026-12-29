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

  # nixpkgs' llama-cpp vulkan build is broken as of 1.2.0 (NixOS/nixpkgs#607336):
  # the Vulkan backend now builds shaderc itself via CMake FetchContent, which
  # dies in the networkless sandbox. Upstream fix is NixOS/nixpkgs PR #605331 —
  # ported here verbatim until nixpkgs ships it (then delete this + the
  # overrideAttrs below and `nix flake update nixpkgs-unstable`).
  # The four revs are the pins in llama.cpp's ggml/src/ggml-vulkan/cmake/
  # shaderc/sources.json: re-check them against that file whenever llama-cpp
  # in nixpkgs bumps, or the configure step fails with a version error.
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

  # The fork is CUDA-only (its trellis quants, fusions and KV lending are CUDA
  # kernels; Vulkan is untested there). libllama calls into the CPU backend
  # directly (fused MoE expert op), so it can't be a dlopen'd backend: one CPU
  # backend linked in, built for the i7-14700K (Raptor Lake: AVX2 + AVX-VNNI, no
  # AVX-512). All listed explicitly: in the Nix sandbox (SOURCE_DATE_EPOCH set)
  # ggml turns its default ISA flags off.
  # Only its llama-* executables are exposed, renamed rama-* (llama-server →
  # rama-server), so it sits next to `llama-cpp` in systemPackages without colliding.
  llama-cpp-rama-unwrapped = build rama-src { useCuda = true; } (
    map (isa: lib.cmakeBool "GGML_${isa}" true) [
      "SSE42"
      "AVX"
      "AVX2"
      "FMA"
      "F16C"
      "BMI2"
      "AVX_VNNI"
      # mistral nemochonk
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

  # serve-<id>: the fork's own serve.sh for one tiered model (its MOE_* tuning,
  # chat template and expert pins stay in the fork). The fork keeps each model's
  # launcher in launch/<forkDir>/ and resolves its files relative to itself —
  # model GGUFs under $HERE/../.., chat_template.jinja and expert-pins.txt next
  # to serve.sh — so share/ mirrors that depth, and s.files (the tiered model
  # spec) maps each name serve.sh expects under models/ to its source.
  # A differently tiered GGUF needs its own serve.sh (its -ot pattern and pins
  # are tied to one tier layout). Extra args go to llama-server last (e.g.
  # --port, overriding serve.sh's 8080).
  tieredServe =
    id: s:
    let
      fork = "${rama-src}/launch/${s.forkDir}";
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
      ${lib.optionalString (s.env != null && s.env != { }) ''
        # The env block goes in TWICE, because launchers read env at two
        # layers and each needs the exports before it:
        #  - right after the shebang: a launcher's own knobs are read there
        #    with ${"VAR:-default"} and drive its logic, not just llama-server's
        #    env (Mistral-5-Nano parses LEVEL and RING itself and derives
        #    MOE_* exports and even CLI args from them — exporting them only
        #    before exec would be read by nothing: they are not llama-server
        #    variables).
        #  - right before the final exec: the later export wins, so this
        #    defeats serve.sh's own hardcoded exports (Qwen3.8-Flash-Next's
        #    MOE_* baseline).
        # The exec's argv differs per launcher (Qwen3.8 execs "$SRV", Mistral
        # execs "$BIN"), so inject before the first line that starts `exec "`
        # rather than matching one literal; fail the build if either anchor
        # (shebang / exec line) is missing. Redundant exports are harmless:
        # `${"VAR:-"}` reads take the top copy, the final exports win regardless.
        # Plain flags need no patch: serve.sh appends "$@" to llama-server's
        # args and the last one wins.
        envs=$out/.tiered-envs
        ${lib.concatStrings (
          lib.mapAttrsToList (k: v: ''
            printf 'export %s=%s\n' ${lib.escapeShellArg k} ${lib.escapeShellArg (toString v)} >> $envs
          '') (s.env or { })
        )}
        srv=$share/launch/${s.forkDir}/serve.sh
        grep -q '^exec "' "$srv" || { echo "tieredServe: ${s.forkDir}/serve.sh has no top-level exec line to inject env before" >&2; exit 1; }
        head -1 "$srv" | grep -q '^#!' || { echo "tieredServe: ${s.forkDir}/serve.sh does not start with a shebang" >&2; exit 1; }
        awk -v e="$envs" '{if (!done && $0 ~ /^exec "/) {while ((getline l < e) > 0) print l; done = 1} print}' "$srv" > "$srv.new"
        { head -n1 "$srv.new"; cat "$envs"; tail -n +2 "$srv.new"; } > "$srv.new2"
        mv "$srv.new2" "$srv"
        chmod 755 "$srv"
        rm "$envs" "$srv.new"
      ''}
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
  # withHf: llama-server behind a launcher that does two things llama.cpp won't:
  #
  # 1. Hugging Face auth. llama.cpp only reads $HF_TOKEN (or -hft), never
  #    huggingface_hub's token file, so the launcher resolves it the way the `hf`
  #    CLI does: $HF_TOKEN, else the systemd credential `hf-token` (llama-swap/
  #    default.nix loads melody's `hf auth login` token, the service can't read
  #    /home), else $HF_TOKEN_PATH, else $HF_HOME/token (~/.cache/huggingface/token).
  #    A token gives gated repos and higher rate limits; without one, public
  #    downloads still work.
  # 2. Download progress in the logs. llama.cpp draws its progress bar only on a
  #    TTY, and llama-swap captures output through a pipe. So while partial
  #    downloads (*.downloadInProgress) exist under $LLAMA_CACHE, it prints one
  #    line per file every 5 s (size + rate). It gives up after 30 s with nothing
  #    in progress, and dies with the server.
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

  # Every model logs the same way (llama-swap's log view + journal, `logToStdout`
  # in default.nix): -lv 4 = trace, one step above info (prompt-cache and slot
  # scheduling decisions). Not 5 (debug): that logs a line per generated token.
  # Colors are forced on: llama.cpp's `auto` sees llama-swap's pipe, not a TTY.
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

  # ---- Discovery metadata (one block, every entry kind) ----------------------
  # llama-swap serves each entry's `metadata` verbatim under `meta.llamaswap`
  # on /v1/models — the block discovery clients (the llama-claw OpenCode
  # plugin, opencode-models-discovery, ...) read. It is DERIVED from the spec
  # here, once: efforts ladder, default effort, limits and thinking mode are
  # already defined in presets.nix/models.nix, and per-model or per-kind
  # metadata would only be a second source of truth waiting to drift.
  #   reasoning.efforts   — levels the chat template accepts (spec `efforts`;
  #                         [] = no selectable levels: always-thinking, or
  #                         none at all)
  #   reasoning.default   — the spec's default effort (`effort`); "none" =
  #                         thinking off via chat_template_kwargs
  #                         .enable_thinking=false (the #noreasoning variant)
  #   reasoning.supported — false = thinking is off server-side no matter what
  #                         the request says (voice: -rea off; audio models
  #                         without a thinking mode): clients must not build
  #                         effort variants. (spec `thinking`, default true)
  #   input_limit         — the room OpenCode may spend on a prompt (its
  #                         compaction point, compaction.buffer = 0): the
  #                         tiered spec's inputLimit (serve.sh reserves the
  #                         thinking + answer room), else ctx minus the
  #                         compaction headroom — the exact rule
  #                         llama-claw (meta.llamaswap.input_limit) and dcp.nix derive, so limits and
  #                         DCP thresholds agree whichever path discovers them.
  inputLimitFor = s: s.inputLimit or (s.ctx - s.ctx * compactionHeadroomPct / 100);
  metaFor = s: {
    # max_input_tokens duplicates capabilities.context on purpose: the
    # top-level field only exists when capabilities do, and llama-claw reads
    # the meta key as its context fallback (selectors have no capabilities —
    # llama-swap renders none for them).
    max_input_tokens = s.ctx;
    max_output_tokens = s.maxOutput;
    input_limit = inputLimitFor s;
    reasoning = {
      supported = s.thinking or true;
      efforts = s.efforts or [ ];
      default = s.effort;
    };
  };

  # Main coder on the RTX (CUDA0), full APEX-I-NanoPlus flag set.
  # s.rama runs it on the ruriww fork's binary: same llama-server flags (the fork
  # has --fit/--repack/--cache-idle-slots), plus its Qwen4Exp model-graph
  # optimizations for the Flash family. The fork is CUDA-only, so a rama model
  # must not use igpu MTP drafts or Vulkan0 mmproj offload (image = false,
  # mtp = null, offloadMMProj = false).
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

  # Tiny always-ready title model; ttl unloads it after 120 s idle.
  # Device is per mode (meldesktop.llm.titleDevice): Vulkan0 while the iGPU is
  # idle (normal/headless); CPU in saver/igpu, where the desktop itself renders
  # on the iGPU — a Vulkan title gen there queues behind the compositor
  # (~9 t/s) and stutters the desktop. CPU form = the voice CPU convention.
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
  # Home Assistant voice model. ttl and VRAM claim are set in llama-swap/default.nix
  # from the spec (presets.nix voiceModel): the CPU one pins 600 s idle, the GPU
  # one inherits the mode's globalTTL.
  # Benchmarked 2026-11-27 on the real HA Assist request (~7.8k-token prompt,
  # 50 tools): the iGPU is ~2x SLOWER than the CPU here (Qwen3.5-4B: Vulkan0
  # 48 t/s prefill / 4.6 t/s gen vs CPU 143 / 11), and it is busy rendering the
  # desktop/video in saver mode anyway, so this deliberately avoids it.
  # Pinning to the P-cores is worth ~20% generation speed. ngram-mod speculation
  # is lossless and ~5% faster (tool-call JSON repeats names from the prompt); a
  # Qwen3.5-0.8B draft model was slower (≈0% acceptance), no MTP head in the GGUF.
  #
  # device = "cuda": the same model fully on the RTX, for when no coder holds it
  # (loads on demand through the `jarvis` selector; any coder evicts it via the
  # capacity router, and the mode's globalTTL unloads it when left alone).
  # -rea off on BOTH: HA sends enable_thinking=true + reasoning_effort=low so that a
  # warm coder (Tiel is reasoning-mandatory and stops calling tools without it)
  # thinks a little; these voice models must ignore that and stay non-thinking.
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
  # Native audio-input model (presets.nix audioModel) on the RTX: placed like a
  # coder (--fit spills MoE experts to RAM, claims the whole card), with the mmproj
  # (audio encoder + projector, often a vision tower too) on CUDA0. --fit counts the
  # mmproj in its budget. Audio arrives as `input_audio` parts on /v1/chat/completions.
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

  # The numbers OpenCode is told about a tiered model (its family preset) are
  # copies of the fork's serve.sh, since the tablet builds the OpenCode config without
  # the fork. Read them back from launch/<forkDir>/serve.sh here and fail the build
  # when they differ. ctx is the exception: the `tiered` profile below appends its
  # own -c, which wins over serve.sh's (last flag wins), so the model spec owns the
  # context window and serve.sh's CTX only governs running the fork standalone.
  # Only the numbers a serve.sh actually declares are compared: a launcher without
  # the moe-opt effort machinery (no MOE_EFFORT_BUDGETS / -n / MOE_THINK_ANSWER,
  # e.g. Mistral-5-Nano) declares none of them, and the family preset owns those
  # numbers wholesale.
  checkServeSh =
    s:
    let
      rawLines = lib.splitString "\n" (builtins.readFile "${rama-src}/launch/${s.forkDir}/serve.sh");
      # Join shell continuation lines: the server flags live on the exec line and
      # its continuations, and a flat line-wise grep reads a `head -n 1` (the
      # nvidia-smi VRAM probe) as a -n flag. Merging continuations back into the
      # logical line lets `n` anchor on `exec` below.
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

  # A model on the fork's tiered MoE runtime: serve.sh as the fork ships it, only
  # the port is ours (plus optional local overrides in the model spec). serve.sh
  # keeps its cap-notice state under $HOME/.cache, so HOME points into
  # llama-swap's writable cache dir (the service cannot write a world dir).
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
        ++ lib.optional (s.cacheRamMiB != null) "--cache-ram ${toString s.cacheRamMiB}" # --cache-idle-slots"
        # the context window is ours, not serve.sh's: the fork's CTX is the
        # standalone fallback, and this trailing -c (appended via "$@") wins.
        # The model spec is the source of truth; the window is pay-as-you-go (KV
        # lending), so a big one is free until the session actually fills it.
        ++ [ "-c ${toString s.ctx}" ]
        ++ [ logFlags ] # serve.sh appends "$@" after its own flags, so these win
        ++ s.args
      );
      env = [ "HOME=/var/cache/llama-swap" ];
      checkEndpoint = "/health";
      capabilities = capabilities s;
      metadata = (metaFor s) // {
        inherit (s) quant;
      };
    };

  # A model on Strata's tiered runtime (launcher in modules/llm/strata). Same card-claiming
  # behavior as `tiered` (llama-swap/default.nix routing gives both a full
  # vram capacity), so the capacity router swaps them like it swaps coders:
  # loading one evicts the other. reasoning_effort is Strata-native
  # (low|medium|high), no llama.cpp --fit — Strata sizes itself to RAM/VRAM
  # through its own --mmap-experts / --resident-* knobs (spec engineArgs).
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

  # ---- KV slot-cache variant (llama-proxy-cache) ----------------------------
  # kvEntry: the same model, served behind a llama-proxy-cache (lpcache)
  # instance. The wrapper script is the llama-swap cmd: it starts the real
  # server on an inner port, waits for its /health, then runs lpcache on the
  # port llama-swap assigned, in front of it. lpcache hashes prompt prefixes,
  # pins conversations to llama.cpp slots and save/restores the slot KV caches
  # through POST /slots/{id}?action=save|restore, so long prompts sharing a
  # prefix with one already run skip most of the prefill. KV files live in the
  # one dir every variant shares (meldesktop.llm.slotStore); lpcache's model-
  # prefixed file names keep models apart inside it.
  #
  # rama compatibility (checked against the fork, not assumed): the fork keeps
  # the upstream wire API lpcache drives — `--slot-save-path` (arg.cpp:3701) and
  # the slots endpoint reading id_slot/action from the query and {"filename":
  # ...} from the JSON body (server-context.cpp handle_slots_save/restore). The
  # fork appends its own checkpoints after the llama state in the save file,
  # but the files are opaque blobs to lpcache (it only moves/deletes them), so
  # that change is harmless. lpcache's slot pin duplicates slot_id/id_slot into
  # the body root, `options` and the query string; llama.cpp ignores unknown
  # fields there.
  #
  # Not wrapped: strata — its Python server is OpenAI-shaped only, no slot
  # save/restore API, so there is no KV for lpcache to manage.
  #
  # The toggle: llama-swap v286 profiles. default.nix pins every model and
  # selector ID to its `-kv` variant; switching the "kvcache" profile on (web
  # UI, or PUT /api/profiles/active) rewrites requests at the edge, clients
  # keep asking for the same IDs. The variants are `unlisted`, so /v1/models —
  # and OpenCode, which builds its list from it — never sees the duplicates.
  kvInnerOffset = 30000; # llama-swap assigns model ports from startPort (default 5800); inner = port + 30000, never colliding with llama-swap's own range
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
    # The kind builders bake the llama-swap port macro (`--port ${PORT}`, a
    # literal ${PORT} in the cmd string) into the cmd. For the variant that
    # token becomes the wrapper's inner-port variable instead; lpcache takes
    # the macro itself, as $1.
    # `--slot-save-path` is what enables llama.cpp's slot save/restore
    # endpoints at all; `-a` pins the advertised model id to the llama-swap
    # id so lpcache's model-prefixed KV file names are unique per model in
    # the shared store.
    let
      innerCmd = builtins.replaceStrings [ "--port \${PORT}" ] [ "--port \${KVC_INNER}" ] base.cmd;
    in
    # everything the kind builder produced (capabilities, env, ttl,
    # capacities, ...) rides along untouched; these four attrs change.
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
