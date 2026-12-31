# voice.nix: Home Assistant voice models (stock llama.cpp). The `jarvis` selector in
# profiles.nix picks between these and an already loaded tiered model.
{ voiceModel }:
{
  # CPU-only models (claim no VRAM, so they never evict anything).
  cpu = {
    # 15/15 in the HA eval; cold prefill of HA's prompt takes about 65 s
    "voice-Qwen3.5-4B" = voiceModel {
      name = "Qwen3.5 4B CPU (HA voice)";
      hf = "unsloth/Qwen3.5-4B-GGUF:Q4_K_M";
    };
  };

  # On the RTX while no coder holds it; any coder evicts it.
  vram = {
    # Best of the candidates in the HA eval (../AGENTS.md "Voice").
    "voice-gpu-gemma-4-12b" = voiceModel {
      name = "Gemma 4 12B GPU (HA voice)";
      hf = "unsloth/gemma-4-12b-it-GGUF:Q4_K_M";
      device = "cuda";
      vramMiB = 9200; # measured 7920 MiB at 16k ctx; KV roughly doubles at 32k
      ttl = 600;
    };
  };
}
