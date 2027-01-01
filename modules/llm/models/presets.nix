# presets.nix: constructors that turn a short literal into a full model spec.
#
# A spec is plain data and names no backend. llama-swap and OpenCode both read it,
# so every number is defined once.
{ lib }:
let
  # A coder on the RTX, plain llama-server. Only name + hf are required.
  #   hfFile    exact GGUF (-hff), so a sidecar is never picked as the model
  #   image     multimodal; the mmproj stays on the CPU unless offloadMMProj
  #             (Vulkan on the iGPU garbles clip_encode)
  #   ctx       context window (-c, and OpenCode's limit)
  #   fitCtx    replaces -c: --fit may shrink the context to this before it
  #             offloads layers
  #   fitt      --fit headroom in MiB, null = the mode's meldesktop.llm.fitTarget
  #   kvq       KV quant for K and V; only symmetric q8_0 has a CUDA FA kernel
  #   np        parallel slots
  #   quant     label for the metadata
  #   mtp       null | "self" | { file; repo ? hf; nMax ? 2; device ? "igpu"; }
  #   effort    default reasoning effort, one of `efforts`
  #   efforts   levels the chat template accepts (some reject "high")
  #   reasoningBudget  token cap on thinking
  #   tags      labels profiles.nix matches on
  #   extra     raw llama-server flags, appended last
  #   rama      run the fork's binary (CUDA-only) as a plain server; the tiered
  #             runtime is tieredModel
  model =
    {
      name,
      hf,
      hfFile ? null,
      image ? false,
      ctx ? 262144,
      fitCtx ? null,
      mtp ? null,
      fitt ? null,
      kvq ? "q8_0",
      np ? 1,
      rama ? false,
      quant ? "APEX-I-NanoPlus",
      offloadMMProj ? false,
      effort ? "medium",
      reasoningBudget ? 16384,
      efforts ? [
        "low"
        "medium"
        "high"
      ],
      tags ? [ ],
      extra ? [ ],
    }:
    {
      kind = "coder";
      tools = true;
      maxOutput = 32768;
      # hard cap on the thinking phase so a reasoning doom-loop can't eat the context
      inherit
        reasoningBudget
        name
        hf
        hfFile
        image
        ctx
        fitCtx
        mtp
        fitt
        kvq
        np
        rama
        quant
        offloadMMProj
        effort
        efforts
        tags
        extra
        ;
    };

  # 27B dense hybrid, ~11–13 GB: won't fully fit 16 GB VRAM, so a 128K --fit-ctx
  # floor lets --fit spend VRAM on layers instead of KV cache. Embedded MTP head.
  valV3 =
    args:
    model (
      {
        quant = "VAL-APEX-I-NanoPlus-V3";
        image = true;
        ctx = 131072;
        fitCtx = 131072;
        mtp = "self";
      }
      // args
      // {
        tags = [ "dense" ] ++ args.tags or [ ];
      }
    );

  # Qwen3.8 Flash slices that fit without tiering. Thinking is off by default and
  # capped at 4096 tokens: with a long budget Flash-Coder looped on "return null;".
  # The fix is still unverified (llama-swap/TODO.md).
  flashNext =
    args:
    model (
      {
        effort = "none";
        efforts = [
          "low"
          "medium"
          "high"
          "xhigh"
        ];
        reasoningBudget = 4096;
      }
      // args
      // {
        tags = [ "qwen3.8-flash" ] ++ args.tags or [ ];
      }
    );

  # A model on one of the fork's serve.sh launchers. The family file supplies the
  # launcher's numbers; checkServeSh (llama-swap/helpers.nix) compares them.
  #   forkDir      the fork's launch/<forkDir>/
  #   files        { "<name serve.sh opens under models/>" = source; }, see fileOf
  #   ctx          context window, overrides the launcher's CTX
  #   maxOutput    OpenCode's output limit
  #   effortCaps   server-side thinking caps, {} when the launcher has none
  #   maxPct       the same for effort "max", % of the context
  #   answer       answer room kept free below ctx (see inputLimit)
  #   env          exported before serve.sh reads its knobs and again before exec
  #   envNoDma     the same, only where the model runs without DMA uploads (see modePin)
  #   args         extra llama-server flags, the last one wins
  #   cpus         taskset list, null = not pinned
  #   modePin      lock the mode's meldesktop.llm.expertPinMiB and follow its expertDma,
  #                false = the launcher's
  #   cacheRamMiB  --cache-ram, null = the launcher's
  #   compressAt   { min; max; } in tokens for DCP's nudges, null = DCP's own
  tieredModel =
    {
      name,
      quant,
      files,
      forkDir,
      ctx,
      maxOutput,
      effortCaps,
      maxPct,
      answer,
      image ? false,
      effort ? "low",
      efforts,
      tags ? [ ],
      env ? { },
      envNoDma ? { },
      args ? [ ],
      cpus ? null,
      modePin ? false,
      cacheRamMiB ? null,
      compressAt ? null,
    }:
    let
      # compaction point: keep half the largest thinking cap plus the answer free
      inputLimit = ctx - (lib.foldl' lib.max 0 (lib.attrValues effortCaps) / 2 + answer);
    in
    {
      kind = "tiered";
      tools = true;
      mtp = "sidecar"; # in serve.sh; only here for the derived "mtp" tag
      reasoningBudget = effortCaps.xhigh or (lib.foldl' lib.max 0 (lib.attrValues effortCaps)); # max has no fixed one
      inherit inputLimit compressAt;
      inherit
        name
        quant
        files
        forkDir
        ctx
        maxOutput
        effortCaps
        maxPct
        answer
        image
        effort
        efforts
        tags
        cpus
        modePin
        cacheRamMiB
        args
        env
        envNoDma
        ;
    };

  # A model on Strata (https://github.com/Niko1221/Strata). The weights are not
  # managed by Nix; provisioning is in modules/llm/strata/AGENTS.md.
  #   dataDir      holds pack/full/...
  #   nativeGguf   first GGUF shard, read at runtime
  #   pleGguf      second shard, the per-layer token embeddings
  #   modelGguf    any GGUF of the family, source of the tokenizer
  #   strataArgs   extra engine flags
  #   lazy         answer the API at once, load on the first request
  strataModel =
    {
      name,
      quant,
      dataDir,
      nativeGguf,
      pleGguf,
      modelGguf,
      tokenizerDir ? "${dataDir}/tokenizer",
      ctx ? 131072,
      maxOutput ? 16384,
      reasoningBudget ? 32768,
      effort ? "medium",
      efforts ? [
        "low"
        "medium"
        "high"
      ],
      strataArgs ? [ ],
      # Strata answers 403 to Host names it doesn't know, and llama-swap forwards the
      # caller's.
      allowedHosts ? [ "llama-swap.melhome.me" ],
      lazy ? true,
      cpus ? null,
      tokenizerWaitSecs ? 600,
      tags ? [ ],
    }:
    {
      kind = "strata";
      tools = true;
      image = false;
      inherit
        name
        quant
        dataDir
        nativeGguf
        pleGguf
        modelGguf
        tokenizerDir
        ctx
        maxOutput
        reasoningBudget
        effort
        efforts
        lazy
        cpus
        tokenizerWaitSecs
        tags
        allowedHosts
        ;
      # The server reads ctx from the first --max-context, the engine from the last:
      # never repeat it in strataArgs.
      engineArgs = [
        "--max-context"
        (toString ctx)
      ]
      ++ strataArgs;
    };

  # Tiny always-ready title models (device per mode: meldesktop.llm.titleDevice).
  # Thinking off by default.
  # presencePenalty is a STRING because Nix renders floats as "1.500000".
  titleModel =
    {
      name,
      hf,
      ctx,
      reasoningBudget,
      presencePenalty,
      effort ? "none",
      efforts ? [
        "low"
        "medium"
        "high"
      ],
      tags ? [ ],
    }:
    {
      kind = "title";
      tools = false;
      image = false;
      maxOutput = 2048;
      inherit
        name
        hf
        ctx
        reasoningBudget
        presencePenalty
        effort
        efforts
        tags
        ;
    };

  # Audio-input model (speech, sound, music in; text out) on the RTX. Check that a
  # new mmproj really has clip.has_audio_encoder: many are vision-only.
  #   hf         "repo" or "repo:QUANT"
  #   mmprojUrl  mmproj from another repo, null = the model repo's own
  #   thinking   -rea on; `efforts` = [ ] for a model that always thinks
  #   sampling   the vendor's sampler flags
  #   image      the mmproj also has a vision tower
  #   the rest   as in `model`
  audioModel =
    {
      name,
      hf,
      quant,
      hfFile ? null,
      mmprojUrl ? null,
      image ? false,
      tools ? false,
      thinking ? false,
      efforts ? lib.optionals thinking [
        "low"
        "medium"
        "high"
      ],
      effort ? (if thinking then "medium" else "none"),
      reasoningBudget ? 8192,
      ctx ? 65536,
      fitCtx ? null,
      # --fit counts neither the mmproj nor the encoder's workspaces
      fitt ? 2048,
      kvq ? "q8_0",
      maxOutput ? 16384,
      sampling ? "--temp 0.7 --top-k 20 --top-p 0.8 --min-p 0.0",
      tags ? [ ],
      extra ? [ ],
    }:
    {
      kind = "audio";
      audio = true;
      inherit
        efforts
        name
        hf
        quant
        hfFile
        mmprojUrl
        image
        tools
        thinking
        effort
        reasoningBudget
        ctx
        fitCtx
        fitt
        kvq
        maxOutput
        sampling
        tags
        extra
        ;
    };

  # Home Assistant voice model (the `jarvis` selector), thinking off.
  #   device   "cpu" (pinned to `cpus`) or "cuda" (all on the RTX)
  #   vramMiB  what a cuda model claims of the `vram` pool
  #   ttl      idle unload in s, -1 = the mode's. The CPU model needs a short one:
  #            while loaded, `fit` prefers it over a cold GPU model
  #   ctx      32768: HA's prompt, entity index and history overflowed 16384
  voiceModel =
    {
      name,
      hf,
      device ? "cpu",
      vramMiB ? 3600,
      ttl ? (if device == "cpu" then 600 else -1),
      ctx ? 32768,
      cpus ? "0-15",
      threads ? 8,
      batchThreads ? 16,
      efforts ? [
        "low"
        "medium"
        "high"
      ],
      tags ? [ ],
      extra ? [ ],
    }:
    {
      kind = "voice";
      tools = true;
      image = false;
      # -rea off; metaFor turns this into reasoning.supported = false
      thinking = false;
      maxOutput = 512;
      reasoningBudget = 0;
      effort = "none";
      inherit
        name
        hf
        device
        vramMiB
        ttl
        ctx
        cpus
        threads
        batchThreads
        efforts
        tags
        extra
        ;
    };
in
{
  inherit
    model
    valV3
    flashNext
    tieredModel
    strataModel
    titleModel
    voiceModel
    audioModel
    ;
}
