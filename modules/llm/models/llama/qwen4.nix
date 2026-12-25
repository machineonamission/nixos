# qwen4.nix — Qwen4-35B-A3B on stock llama.cpp (the ruriww fork serves only
# the tiered runtime; see rama/qwen4.nix for that).
{ model }:
{
  vram = {
    # ---- Qwen4-35B-A3B (qwen4exp hybrid) -------------------------------------
    # Qwen4's first open model: 35B/3B-active MoE (256 experts, 8+1 active),
    # Gated DeltaNet + sparse attention hybrid, native 1M ctx, vision encoder,
    # a 20B-param n-gram embedding table (per_layer_token_embd) and a separate
    # MTP draft file. Stock llama.cpp (the ruriww fork serves only the tiered
    # model now); the vendor targets b12973+, which the flake's master input
    # has.
    # Split GGUF: shard 1 = 11.4 GiB backbone, shard 2 = the 10.7 GiB IQ4_NL
    # n-gram table. hfFile pins shard 1 (bare -hf would also hit the mmproj,
    # mtp and ngram/ files); llama.cpp b12973+ fetches the sibling shard by
    # naming convention, and the vendor's `-ot per_layer_token_embd=CPU` (in
    # extra) keeps that table in system RAM where it belongs — never in VRAM.
    # Efforts: the Qwen4 chat template takes reasoning_effort xhigh|high|low|
    # off (default high) and RAISES on anything else — no "medium", so the
    # preset default is overridden here; "none"/noreasoning is added by
    # providers.nix (enable_thinking=false).
    # Sampling: the preset emits --temp 0.6; Qwen4 thinking is calibrated at
    # temp 1.0 / top_p 0.95 / top_k 20 / min_p 0 (generation_config + card),
    # so extra re-sets them (later flags win) — running it at 0.6 measurably
    # degrades thinking quality. Penalties stay zeroed (code-token rule).
    # MTP draft (1.2 GiB Q4_0) on CUDA0 with the main model, not the igpu: the
    # draft is a qwen4exp graph and the Vulkan iGPU path is untested on it.
    "Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-GGUF" = model {
      name = "Qwen4 35B A3B (VAL-APEX NanoPlus V3)";
      tags = [
        "qwen4"
        "moe"
      ];
      hf = "IsValorum/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-GGUF";
      hfFile = "Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-00001-of-00002.gguf";
      quant = "VAL-APEX-I-NanoPlus-V3";
      image = true;
      effort = "high";
      efforts = [
        "low"
        "high"
        "xhigh"
      ];
      extra = [
        "--temp"
        "1.0"
        "--top-p"
        "0.95"
        "--top-k"
        "20"
        "--min-p"
        "0.0"
        "-ot"
        "per_layer_token_embd=CPU"
      ];
      mtp = {
        file = "mtp-Qwen4-35B-A3B-Q4_0.gguf";
        device = "cuda";
      };
    };
  };
}
