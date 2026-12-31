# q38fn.nix: Qwen3.8-Flash-Next on the fork. The tiered builds run its
# launch/Qwen3.8-Flash-Next/serve.sh (docs: SERVE.md there); the small slices at the
# bottom fit in VRAM and run a plain rama-server. Notes: ../AGENTS.md "Flash-Next".
{ flashNext, tieredModel }:
let
  dir = "/var/lib/llm-models/flash-next";

  # The numbers are the launcher's own; the build fails when they drift apart.
  tiered =
    args:
    tieredModel (
      {
        forkDir = "Qwen3.8-Flash-Next";
        quant = "rev4_rbf_m48_a8_a1u7x64 (trellis tiers)";
        tags = [ "qwen3.8-flash" ];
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
        # The CPU experts are limited by arithmetic, so the E-cores help: 16 threads, not
        # pinned, because the disk and upload threads need free CPUs too. Block size below.
        args = [ "-t 16" ];
        modePin = true;
        image = true;
      }
      // args
      // {
        files = files // args.files or { };
        env = commonEnv // args.env or { };
      }
    );

  # The names serve.sh opens under models/. It prefers the .rama set and the MTP pool
  # file; the plain GGUFs are its fallback.
  files = builtins.listToAttrs (
    map
      (name: {
        inherit name;
        value = "${dir}/${name}";
      })
      [
        "flash-next.gguf"
        "flash-next.rama"
        "flash-next.vocab.rama"
        "flash-next.dense.rama"
        "flash-next.ple.rama"
        "flash-next.moe.rama"
        "flash-next-mtp.gguf"
        "flash-next-mtp.pool.gguf"
        "mmproj-F16.gguf"
      ]
  );

  commonEnv = {
    # `max` thinking in chunks on the OpenAI endpoint; keep thinking on for compaction
    MOE_THINK_CHAIN_OPENAI = 1;
    MOE_COMPACT_THINKING = 1;
    # smaller blocks of CPU work, so a slow E-core doesn't hold up the end of a layer
    MOE_FUSED_DN_ROWS = 64;
  };

  # The model's own expert routing, instead of preferring experts already on the GPU.
  exactRouting = {
    MOE_DYN_BOOST = 1;
    MOE_DYN_BOOST_THINK = 1;
    MOE_PREFILL_K = 0;
    MOE_HOT_BOOST_PREFILL = 1;
  };
in
{
  vram = {
    # ---- Tiered: one set of weights, different routing -------------------------
    # The bare id `Qwen3.8-Flash-Next-Tiered` is a selector over these (profiles.nix).

    # the launcher's defaults: boost 1.5, 1.25 while thinking, 9 experts in prompts
    "Qwen3.8-Flash-Next-Tiered-Base" = tiered {
      name = "RAMA Qwen3.8-Flash-Next (base args)";
    };

    "Qwen3.8-Flash-Next-Tiered-NoBoost" = tiered {
      name = "RAMA Qwen3.8-Flash-Next (Exact Routing)";
      env = exactRouting;
    };

    "Qwen3.8-Flash-Next-Tiered-Boost" = tiered {
      name = "RAMA Qwen3.8-Flash-Next (boosted routing)";
      env = exactRouting // {
        MOE_DYN_BOOST = "1.25";
        MOE_DYN_BOOST_THINK = "1.1";
      };
    };

    # Everything SERVE.md lists as changing outputs is off: about a third slower.
    "Qwen3.8-Flash-Next-Tiered-Exact" = tiered {
      name = "RAMA Qwen3.8-Flash-Next (bit-exact)";
      env = exactRouting // {
        MOE_TOPK_NOSORT = 0;
        MOE_IDX_MMA = 0;
        MOE_GDN_EXT_CPW = 1;
        MOE_JF_HC_FAST = 0;
        MOE_SWEEP_EXPMAJOR = 0;
        MOE_DL_STORE = 0;
      };
    };

    # NVIDIA's rank-1 abliteration adapter, which serve.sh applies when the file is
    # there. It changes what the model says, so it lacks the selector's tag.
    "Qwen3.8-Flash-Next-Tiered-Abliterated" = tiered {
      name = "RAMA Qwen3.8-Flash-Next (abliterated)";
      tags = [ "abliterated" ];
      env = exactRouting;
      files."abliteration-lora.gguf" = "${dir}/abliteration-lora.gguf";
    };

    # ---- Slices that fit in VRAM (text only) -----------------------------------
    "Qwen3.8-Flash-Coder" = flashNext {
      name = "Qwen3.8 Flash Coder (NanoPlus)";
      hf = "IsValorum/Qwen3.8-Flash-Coder-APEX-I-NanoPlus-GGUF";
    };

    # Q5-Q6 class, 20.3 GB: perplexity +0.17 % over BF16, NanoPlus is at +14 %.
    "Qwen3.8-Flash-Coder-MiniPlus" = flashNext {
      name = "Qwen3.8 Flash Coder (MiniPlus V2.1)";
      hf = "IsValorum/Qwen3.8-Flash-Coder-APEX-I-MiniPlus-V2.1-GGUF";
      quant = "APEX-I-MiniPlus-V2.1";
    };

    "Qwen3.8-Flash-Next" = flashNext {
      name = "Qwen3.8 Flash Next (L448, 16GB)";
      hf = "zephel01/Qwen3.8-Flash-Next-12G32G-GGUF";
      quant = "L448 (zephel01, 16GB)";
    };
  };
}
