# voice.nix — Home Assistant voice models (plain llama.cpp). The `jarvis`
# selector in profiles.nix routes between these and the warm tiered riders.
{ voiceModel }:
{
  # CPU-only models (claim no VRAM, so they never evict anything).
  cpu = {
    # Picked 2026-11-27 with home-assistant-server/voice/eval.py (the live HA
    # Assist prompt + 50 tools, 15 utterances, first-round tool calls graded):
    #   Qwen3.5-4B  Q4_K_M  15/15  ~3.5 s/round warm, 11 t/s gen, 140 t/s prefill
    #   Qwen3.5-9B  Q4_K_M  13/15  ~1.5x slower
    #   gemma-4-E4B Q4_K_M   8/15  fast, but often emits tool calls as plain text
    #   Qwen3.5-2B (title)  "isn't cutting it" (user), 9 t/s on the busy iGPU
    # Cold prefill of the ~7.8k-token prompt is ~65 s — accepted: HA no longer
    # primes (the "Voice: pick pipeline" automation only routes now, since
    # 2026-12-04, because priming auto-loaded models on every HA start).
    "voice-Qwen3.5-4B" = voiceModel {
      name = "Qwen3.5 4B CPU (HA voice)";
      hf = "unsloth/Qwen3.5-4B-GGUF:Q4_K_M";
    };
  };

  # On the RTX 5070 Ti while no coder holds it: first target of `jarvis`,
  # loaded on demand (cold start ~4 s load + ~2.5 s prefill from the local HF
  # cache), unloaded after 600 s idle, evicted by any coder.
  vram = {
    # Picked 2026-11-27 with home-assistant-server/voice/bench.py (3 reps, prompt
    # with the 4 extra rules; hard set = args checked, 75 cases):
    #   gemma-4-12b Q4_K_M      hard 71/75  0.42 s/turn  7.9 GB   <- this
    #   gemma-4-26B-A4B MoE     hard 69/75  0.35 s/turn  12 GB    "lights off" -> HassLightSet
    #   Qwen3.5-4B              hard 67/75  0.24 s/turn  3.5 GB   the previous pick
    #   Inkling-2-Mini MoE      21/25 (1 rep), 1.5 s/turn, 12 GB; garbage with -rea off
    #   LFM2.5-24B-A2B MoE      hard 41/75  0.15 s/turn  11 GB    locks on "unlock"
    # Thinking on (effort low) made every model worse: gemma 69/75 with 13 s p90
    # (multi-action turns burn 2k tokens and return nothing), Qwen 4B/9B start
    # answering trivia and pick the opposite light script. Keep -rea off.
    "voice-gpu-gemma-4-12b" = voiceModel {
      name = "Gemma 4 12B GPU (HA voice)";
      hf = "unsloth/gemma-4-12b-it-GGUF:Q4_K_M";
      device = "cuda";
      vramMiB = 9200; # measured 7920 MiB at 16k ctx; KV roughly doubles at 32k
      ttl = 600;
    };
  };
}
