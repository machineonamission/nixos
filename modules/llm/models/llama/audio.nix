# audio.nix — native audio-input models (presets.nix audioModel).
{ audioModel }:
{
  vram = {
    # ---- Native audio input (presets.nix audioModel) -------------------------
    # Audio understanding beyond ASR (sound, music, tone, spoken instructions),
    # text out. Send audio as an OpenAI `input_audio` content part (base64 wav/mp3)
    # to /v1/chat/completions. llama.cpp marks audio input experimental, and only
    # the "thinker" side of these omni models exists there (no speech output).
    # Every mmproj below was checked for clip.has_audio_encoder (2026-12-01).
    # Quants: mixed per-tensor where one exists with a working audio mmproj
    # (APEX, unsloth UD, imatrix K); sizes are the GGUF alone, 31 GB RAM total.
    # MMAU (Nemotron Omni report, 2026): Qwen3-Omni 77.5, Nemotron Omni 74.6;
    # VoiceBench: Nemotron 89.4, Qwen3-Omni 88.8. Not available open: Qwen3.5-Omni
    # (API only); MiMo-V2.5 (310B) and Step-Audio-R1 (33B dense, no llama.cpp)
    # don't fit.

    # Best general audio understanding (speech + sound + music) that fits. Q5_K_M
    # imatrix (21.7 GB): ~7 GB of experts in RAM. BF16 mmproj (vision + audio).
    "Qwen3-Omni-30B-A3B-Instruct" = audioModel {
      name = "Qwen3 Omni 30B A3B Instruct (audio)";
      hf = "grapeV-ai/Qwen3-Omni-30B-A3B-Instruct-GGUF:Q5_K_M";
      quant = "Q5_K_M imatrix";
      image = true;
      tools = true;
      tags = [ "qwen3-omni" ];
    };

    # Always thinks (no toggle in its template), so no effort variants. Only
    # ggml-org quants it (Q8_0 is 32.5 GB = too much RAM): Q4_K_M + the Q8_0 mmproj.
    "Qwen3-Omni-30B-A3B-Thinking" = audioModel {
      name = "Qwen3 Omni 30B A3B Thinking (audio)";
      hf = "ggml-org/Qwen3-Omni-30B-A3B-Thinking-GGUF:Q4_K_M";
      quant = "Q4_K_M";
      image = true;
      tools = true;
      thinking = true;
      efforts = [ ];
      sampling = "--temp 0.6 --top-k 20 --top-p 0.95 --min-p 0.0";
      tags = [ "qwen3-omni" ];
    };

    # Describes any audio in detail, no text prompt needed (send audio alone).
    # The i1 repo has no mmproj; the static repo's Q8_0 one has the audio tower.
    "Qwen3-Omni-30B-A3B-Captioner" = audioModel {
      name = "Qwen3 Omni 30B A3B Captioner (audio)";
      hf = "mradermacher/Qwen3-Omni-30B-A3B-Captioner-i1-GGUF";
      hfFile = "Qwen3-Omni-30B-A3B-Captioner.i1-Q5_K_M.gguf";
      mmprojUrl = "https://huggingface.co/mradermacher/Qwen3-Omni-30B-A3B-Captioner-GGUF/resolve/main/Qwen3-Omni-30B-A3B-Captioner.mmproj-Q8_0.gguf";
      quant = "i1-Q5_K_M";
      image = true;
      tags = [ "qwen3-omni" ];
    };

    # Newer (2026), Mamba hybrid: long audio is cheap (trained on clips up to 20
    # min). mudler's APEX-I-Quality (23 GB, Q5/Q6 class, ~8 GB of experts in RAM).
    # Its own mmproj.gguf, like unsloth's, is VISION-ONLY (nemotron_v2_vl, no
    # Parakeet audio tower), so the audio+vision mmproj comes from ggml-org's
    # conversion of the same Reasoning checkpoint.
    "Nemotron-3-Nano-Omni-30B-A3B" = audioModel {
      name = "Nemotron 3 Nano Omni 30B A3B (APEX-I-Quality, audio)";
      hf = "mudler/Nemotron-3-Nano-Omni-30B-A3B-Reasoning-APEX-GGUF";
      hfFile = "Nemotron-3-Nano-Omni-30B-A3B-Reasoning-APEX-I-Quality.gguf";
      mmprojUrl = "https://huggingface.co/ggml-org/NVIDIA-Nemotron-3-Nano-Omni-30B-A3B-GGUF/resolve/main/mmproj-NVIDIA-Nemotron-3-Nano-Omni-30B-A3B-Q8_0.gguf";
      quant = "APEX-I-Quality";
      image = true;
      tools = true;
      thinking = true;
      ctx = 131072;
      sampling = "--temp 0.6 --top-p 0.95 --min-p 0.0";
      tags = [ "nemotron" ];
    };

    # Gemma 4 12B "Unified": no audio encoder at all, raw 16 kHz audio is
    # projected straight in (gemma4ua), so the mmproj is 0.17 GB. Clips up to
    # 30 s. unsloth UD-Q8_K_XL (13.6 GB) fits on the card with the mmproj.
    # Same base model as voice-gpu-gemma-4-12b, which runs --no-mmproj.
    "gemma-4-12b-audio" = audioModel {
      name = "Gemma 4 12B (UD-Q8_K_XL, audio)";
      hf = "unsloth/gemma-4-12b-it-GGUF";
      hfFile = "gemma-4-12b-it-UD-Q8_K_XL.gguf";
      quant = "UD-Q8_K_XL";
      image = true;
      tools = true;
      thinking = true;
      ctx = 131072;
      fitCtx = 32768;
      sampling = "--temp 1.0 --top-k 64 --top-p 0.95 --min-p 0.0";
      tags = [ "gemma" ];
    };

    # Music specialist (NVIDIA, Qwen2.5-7B + AF-Whisper encoder): genre, theory,
    # instrumentation, structure, lyrics. NVIDIA OneWay non-commercial licence.
    # Q8_0 (8 GB) + Q8_0 mmproj, all on the card.
    "music-flamingo" = audioModel {
      name = "Music Flamingo 7B (audio)";
      hf = "mradermacher/music-flamingo-hf-GGUF";
      hfFile = "music-flamingo-hf.Q8_0.gguf";
      quant = "Q8_0";
      ctx = 32768;
      sampling = "--temp 0.2 --top-p 0.9 --min-p 0.0";
      tags = [ "flamingo" ];
    };

    # Mistral Small 3.1 24B + Whisper encoder: strongest TEXT brain of the speech
    # models (Q&A over long recordings, function calls from speech), but mostly
    # speech, little sound/music. Dense, so Q4_K_M (14.3 GB) + the 1.4 GB mmproj
    # spills a few layers to RAM.
    "Voxtral-Small-24B" = audioModel {
      name = "Voxtral Small 24B 2507 (audio)";
      hf = "bartowski/mistralai_Voxtral-Small-24B-2507-GGUF:Q4_K_M";
      quant = "Q4_K_M imatrix";
      tools = true;
      ctx = 32768;
      sampling = "--temp 0.2 --top-p 0.95 --min-p 0.0";
      tags = [ "voxtral" ];
    };
  };
}
