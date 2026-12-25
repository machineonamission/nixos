# gemma.nix — Gemma 4 architecture models (medical).
{ model }:
{
  vram = {
    # ---- Medical (Gemma 4 architecture) --------------------------------------
    # MedGemma 2 26B-A4B: gemma4 MoE (26B total, 4B active), multimodal
    # (text + medical images: X-ray, pathology, derm, histology). UD-Q4_K_XL
    # (17 GB) exceeds the card, but --fit spills the expert stack to system
    # RAM and the 4B active path stays on CUDA, like the other MoE coders.
    # imatrix quant. Vision tower comes via --mmproj-auto (mmproj-F16, 1.2 GB,
    # CPU: ANV Vulkan garbles clip_encode). No MTP head in the repo.
    # Google's repo is license-gated but unsloth's GGUF is public.
    # Gemma sampling: temp 1.0 (the APEX default 0.6 is too greedy here).
    "medgemma-2-26B-A4B-it" = model {
      name = "MedGemma 2 26B A4B (UD-Q4_K_XL)";
      tags = [
        "gemma"
        "medical"
        "moe"
      ];
      hf = "unsloth/medgemma-2-26B-A4B-it-GGUF";
      hfFile = "medgemma-2-26B-A4B-it-UD-Q4_K_XL.gguf";
      quant = "UD-Q4_K_XL";
      image = true;
      extra = [ "--temp 1.0 --top-k 64 --top-p 0.95 --min-p 0.0" ];
    };

    # Same model on the ruriww fork's binary (presets.nix `rama`). What that
    # actually buys a Gemma 4 MoE: the fork's generic CUDA work (MMVQ/MMQ decode
    # kernels, fusions, Unsloth UD-quant fast paths, server fixes) — the stock
    # gemma4 model graph. NOT the tiered runtime: expert pool / .rama layout /
    # MTP experts key on the fork's own qwen4exp tensor layout, so the headline
    # Qwen3.8-Flash-Next tricks stay Qwen-only. Fork is CUDA-only: fine here
    # (mmproj already CPU, no MTP). Direct-select only: no "moe" tag, so the
    # `moe` selector doesn't double up (same precedent as Qwen4-35B-A3B-Tiered).
    "medgemma-2-26B-A4B-it-rama" = model {
      name = "MedGemma 2 26B A4B (UD-Q4_K_XL, rama)";
      tags = [
        "gemma"
        "medical"
      ];
      rama = true;
      hf = "unsloth/medgemma-2-26B-A4B-it-GGUF";
      hfFile = "medgemma-2-26B-A4B-it-UD-Q4_K_XL.gguf";
      quant = "UD-Q4_K_XL";
      image = true;
      extra = [ "--temp 1.0 --top-k 64 --top-p 0.95 --min-p 0.0" ];
    };
  };
}
