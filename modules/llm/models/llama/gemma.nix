# gemma.nix — Gemma 4 architecture models (medical).
{ model }:
{
  vram = {
    # MedGemma 2: multimodal medical MoE (X-ray, pathology, derm, histology). 17 GB,
    # --fit spills the experts to RAM. Gemma wants temp 1.0.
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

    # The same model on the fork's binary: its generic CUDA kernels, not the tiered
    # runtime. No "moe" tag, so the `moe` selector doesn't list the model twice.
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
