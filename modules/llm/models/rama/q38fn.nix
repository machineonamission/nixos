# q38fn.nix — Qwen3.8-Flash-Next family on the ruriww fork. The APEX/MiniPlus/
# L448 slices run plain rama-server (presets.nix flashNext); the tiered builds
# run the fork's launch/Flash-Next serve.sh through flashNextTieredModel.
{ flashNext, tieredModel }:
let
  # Flash-Next's launcher declares the server-side effort table and reply cap.
  # Keep those family defaults beside the model args, not in the generic preset.
  flashNextTieredModel =
    args:
    tieredModel (
      {
        forkDir = "Qwen3.8-Flash-Next";
        ctx = 262144;
        maxOutput = 131072;
        effortCaps = {
          low = 1000;
          medium = 4000;
          high = 12000;
          xhigh = 20000;
        };
        maxPct = 70;
        answer = 12000;
        efforts = [
          "low"
          "medium"
          "high"
          "xhigh"
          "max"
        ];
        cpus = "0-15";
      }
      // args
    );

  # Shared spec of the five Qwen3.8-Flash-Next-Tiered-* entries in the vram
  # group (stock, bit-exact, exact-routing, boosted, abliterated). Tuning
  # history lives with it; the entries in vram only differ in the switches
  # SERVE.md lists under "Settings that change outputs" (and the abliterated
  # one's LoRA file). The bare id belongs to the family selector
  # (profiles.nix), which routes to whichever build is already warm.
  flashNextTieredArgs = {
    name = "RAMA Qwen3.8-Flash-Next (base args)";
    quant = "rev4_rbf_m48_a8_a1u7x64 (trellis tiers)";
    tags = [ "qwen3.8-flash" ];

    # bullshit compat i think
    env = {
      MOE_THINK_CHAIN_OPENAI = "1";
      MOE_COMPACT_THINKING = "1";
    };
    # Vision: unsloth's Flash-Next mmproj (qwen3vl_merger, projection dim 2560 = the
    # model's embedding; the 27B mmproj files are 5120 and do not fit). serve.sh turns
    # images on (2048 tokens each) when models/mmproj-F16.gguf exists.
    image = true;
    # keys = the exact names serve.sh opens under models/ (its MODEL /
    # MTP_SIDECAR / MMPROJ lines). All absolute paths: the serve wrapper only
    # symlinks them into $share/models (fileOf "used in place") — nothing is
    # copied into the store, hashed, or duplicated on disk.
    # The pool set (SERVE.md "Host expert pool"): serve.sh prefers the .rama
    # header over the GGUF when it exists, and the loader opens the four data
    # files next to the header by name — all five must be listed. Written by
    # make-pool-file.sh (2026-12-09), moved under /var/lib so the llama-swap
    # service can read them (ProtectHome; /home is invisible to it). The GGUF
    # stays as the fallback for when no pool set is present.
    files = {
      "flash-next.gguf" = "/var/lib/llm-models/flash-next/flash-next.gguf"; # rev4_rbf_m48_a8_a1u7x64.gguf
      "flash-next-mtp.gguf" = "/var/lib/llm-models/flash-next/flash-next-mtp.gguf"; # mtp-i2trn-t0.gguf
      "flash-next.rama" = "/var/lib/llm-models/flash-next/flash-next.rama";
      "flash-next.vocab.rama" = "/var/lib/llm-models/flash-next/flash-next.vocab.rama";
      "flash-next.dense.rama" = "/var/lib/llm-models/flash-next/flash-next.dense.rama";
      "flash-next.ple.rama" = "/var/lib/llm-models/flash-next/flash-next.ple.rama";
      "flash-next.moe.rama" = "/var/lib/llm-models/flash-next/flash-next.moe.rama";
      # the HF fetch that used to be here is a store duplicate now; same bytes
      # (unsloth/Qwen3.8-Flash-Next-GGUF, sha256 H3t/C5hM...), copied out 2026-12-09.
      "mmproj-F16.gguf" = "/var/lib/llm-models/flash-next/mmproj-F16.gguf";
    };
  };
in
{
  vram = {
    # ---- APEX-I-NanoPlus: text (the flashNext preset: rama binary, plain server)
    "Qwen3.8-Flash-Coder" = flashNext {
      name = "Qwen3.8 Flash Coder (NanoPlus)";
      hf = "IsValorum/Qwen3.8-Flash-Coder-APEX-I-NanoPlus-GGUF";
    };

    # Same base slice, higher-fidelity quant: APEX-I-MiniPlus-V2.1 is the Q5-Q6
    # class (20.3 GB) — PPL +0.17% vs the BF16 base vs +14.36% for NanoPlus.
    # ~3 GB more VRAM than NanoPlus for near-lossless quality. Text-only repo
    # (single GGUF, no MTP/mmproj), so the bare -hf auto-pick is safe.
    "Qwen3.8-Flash-Coder-MiniPlus" = flashNext {
      name = "Qwen3.8 Flash Coder (MiniPlus V2.1)";
      hf = "IsValorum/Qwen3.8-Flash-Coder-APEX-I-MiniPlus-V2.1-GGUF";
      quant = "APEX-I-MiniPlus-V2.1";
    };

    # No APEX quant exists for Flash Next (~167 GB BF16 MoE). zephel01's L448 is a
    # single quant (clean for bare -hf) tuned for 12 GB VRAM / 32 GB RAM.
    "Qwen3.8-Flash-Next" = flashNext {
      name = "Qwen3.8 Flash Next (L448, 16GB)";
      hf = "zephel01/Qwen3.8-Flash-Next-12G32G-GGUF";
      quant = "L448 (zephel01, 16GB)";
    };

    # The ruriww/llama.cpp fork's tiered build of Flash Next: 512 experts, ~94 GiB,
    # streamed from the NVMe around a VRAM expert cache. `files` takes paths
    # (used in place) or { url; hash; } / { hf; file; hash; } (fetched into the
    # store), see the tiered model spec. Local files live in /var/lib/llm-models
    # because the llama-swap service can't read /home. The spec (and its tuning
    # history) is the flashNextTieredArgs binding at the top of this file.
    "Qwen3.8-Flash-Next-Tiered-Base" = flashNextTieredModel flashNextTieredArgs;

    # Bit-exact mode: the same model, weights, MTP block, template and serve.sh,
    # with every knob SERVE.md lists under "Settings that change outputs" backed
    # off to the binary's exact default (defaults verified in the fork source):
    #   MOE_DYN_BOOST / MOE_DYN_BOOST_THINK = 1    cache-preferred expert routing off — the model's own routing
    #   MOE_PREFILL_K = 0 / MOE_HOT_BOOST_PREFILL = 1  prompt batches route their own 10 experts, no GPU boost
    #   MOE_TOPK_NOSORT / MOE_IDX_MMA = 0          indexer top-k sorted again, fp32 (not half-precision MMA) scoring
    #   MOE_GDN_EXT_CPW = 1 / MOE_JF_HC_FAST = 0   DeltaNet + hyper-connection kernels in their bit-exact layouts
    # Costs decode: SERVE.md's table puts boost 1.0 at ~-33% vs the 1.5 default
    # (rust arm; general arm within ±10% run noise), the exact-path kernels a
    # further few %. The launcher's MOE_DYN_VK=3 is exact, so it stays on.
    "Qwen3.8-Flash-Next-Tiered-Exact" = flashNextTieredModel (
      flashNextTieredArgs
      // {
        name = "RAMA Qwen3.8-Flash-Next (bit-exact)";
        env = flashNextTieredArgs.env // {
          MOE_DYN_BOOST = "1";
          MOE_DYN_BOOST_THINK = "1";
          MOE_PREFILL_K = "0";
          MOE_HOT_BOOST_PREFILL = "1";
          MOE_TOPK_NOSORT = "0";
          MOE_IDX_MMA = "0";
          MOE_GDN_EXT_CPW = "1";
          MOE_JF_HC_FAST = "0";
        };
      }
    );

    "Qwen3.8-Flash-Next-Tiered-NoBoost" = flashNextTieredModel (
      flashNextTieredArgs
      // {
        name = "RAMA Qwen3.8-Flash-Next (Exact Routing)";
        env = flashNextTieredArgs.env // {
          MOE_DYN_BOOST = "1";
          MOE_DYN_BOOST_THINK = "1";
          MOE_PREFILL_K = "0";
          MOE_HOT_BOOST_PREFILL = "1";
        };
      }
    );

    # The old bare `Qwen3.8-Flash-Next-Tiered`: the boost env is just another
    # routing variant, so it lost the bare id to the family selector.
    "Qwen3.8-Flash-Next-Tiered-Boost" = flashNextTieredModel (
      flashNextTieredArgs
      // {
        name = "RAMA Qwen3.8-Flash-Next (boosted routing)";
        env = flashNextTieredArgs.env // {
          MOE_DYN_BOOST = "1.25";
          MOE_DYN_BOOST_THINK = "1.1";
          MOE_PREFILL_K = "0";
          MOE_HOT_BOOST_PREFILL = "1";
        };
      }
    );

    # NVIDIA's abliterated variant: the same tiered build, plus NVIDIA's 2.3 MB
    # rank-1 adapter (mrfakename/Qwen3.8-Flash-Next-abliterated-GGUF, sha256
    # 1d901a08...) — serve.sh applies it with --lora only when the file is in
    # models/ (fork SERVE.md "Abliteration"), and this entry is the only one
    # that symlinks it, so the four stock builds above stay stock.
    # Kept OUT of the Qwen3.8-Flash-Next-Tiered family selector on purpose
    # (no "qwen3.8-flash" tag): the family rides any warm build because those
    # four differ only in expert-routing env, while the adapter changes what
    # the model says. Reach it by its own id. Routing env mirrors
    # Tiered-NoBoost (exact routing, no cache-preferred boost).
    "Qwen3.8-Flash-Next-Tiered-Abliterated" = flashNextTieredModel (
      flashNextTieredArgs
      // {
        name = "RAMA Qwen3.8-Flash-Next (abliterated)";
        tags = [ "abliterated" ];
        env = flashNextTieredArgs.env // {
          MOE_DYN_BOOST = "1";
          MOE_DYN_BOOST_THINK = "1";
          MOE_PREFILL_K = "0";
          MOE_HOT_BOOST_PREFILL = "1";
        };
        files = flashNextTieredArgs.files // {
          "abliteration-lora.gguf" = "/var/lib/llm-models/flash-next/abliteration-lora.gguf";
        };
      }
    );
  };
}
