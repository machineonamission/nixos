# titles.nix — tiny title-generation models. Device is per mode: Vulkan0 in
# normal/headless, CPU in saver/igpu (meldesktop.llm.titleDevice). Claim no
# VRAM, coexist, ttl 120 s.
{ titleModel }:
{
  igpu = {
    "Qwen3.5-2B" = titleModel {
      name = "Qwen3.5-2B iGPU (titles)";
      hf = "unsloth/Qwen3.5-2B-GGUF";
      ctx = 8192;
      reasoningBudget = 512;
      presencePenalty = "1.5";
    };

    "Qwen3.5-0.8B" = titleModel {
      name = "Qwen3.5-0.8B iGPU (titles)";
      hf = "unsloth/Qwen3.5-0.8B-GGUF";
      ctx = 16384;
      reasoningBudget = 256;
      presencePenalty = "2";
    };
  };
}
