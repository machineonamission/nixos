# profiles.nix: model sets. Each becomes a llama-swap selector and an OpenCode
# model with the same id; limits and capabilities come from the targets.
#
#   match     tags a target must all have, "!tag" = must not have
#   prefer    ids put first; `warm` cold-starts the first target
#   targets   explicit ids, instead of or on top of match
#   fallback  ids put last
#   ctx       advertised context window, default: the smallest target's
#   effort    default reasoning effort
#   strategy  "warm" (default) stays on a loaded target; "fit" picks what the
#             capacity router can load at the lowest eviction cost
#   settings  llama-swap selector settings, passed through
#
# Unknown ids and empty profiles fail the build. ../AGENTS.md "Checks" shows how to
# print what a profile resolves to.
{
  # hand-picked: the two best safe coders
  coder = {
    name = "Coder";
    description = "Coder GPU Aligned";
    ctx = 131072; # EfficientThink (131072) is the smallest target; Tiel is 262144
    effort = "medium";
    targets = [
      "Qwen3.8-27B-EfficientThink-VAL-APEX-I-NanoPlus-V3-GGUF"
      "Tiel-Coder-35B-A3B"
    ];
  };

  coder-unsafe = {
    name = "Coder (Unsafe)";
    description = "Unsafe/Abliterated Coder GPU";
    ctx = 262144;
    effort = "high";
    match = [
      "tiel"
      "unsafe"
      "!mtp"
    ];
  };

  coder-mtp = {
    name = "Coder (MTP)";
    description = "MTP Speculative Tiel GPU";
    ctx = 262144;
    effort = "high";
    match = [
      "tiel"
      "mtp"
    ];
    prefer = [ "Tiel-Coder-35B-A3B-MTP" ];
  };

  moe = {
    name = "MoE 35B";
    description = "Other 35B-A3B / 29B / Occamy MoE GPU";
    ctx = 262144;
    effort = "medium";
    match = [ "moe" ];
    prefer = [ "Tiel-Coder-35B-A3B" ];
  };

  hybrid = {
    name = "Hybrid Coder";
    description = "Dense/Hybrid Qwen3.8-27B Coder GPU";
    ctx = 131072;
    effort = "high";
    match = [
      "dense"
      "!unsafe"
    ];
    prefer = [ "Qwen3.8-27B-EfficientThink-VAL-APEX-I-NanoPlus-V3-GGUF" ];
  };

  hybrid-unsafe = {
    name = "Hybrid Coder (Unsafe)";
    description = "Uncensored/Abliterated Dense/Hybrid Qwen3.8-27B Coder GPU";
    ctx = 131072;
    effort = "high";
    match = [
      "dense"
      "unsafe"
    ];
  };

  # Used by OpenCode's `title` agent. Thinking off (the title models' default).
  title = {
    name = "Title";
    description = "Title Generation (No Reasoning)";
    ctx = 8192; # Qwen3.5-2B (preferred) is the smallest title target
    match = [ "title" ];
    prefer = [ "Qwen3.5-2B" ];
  };

  # The tiered Flash-Next builds: same weights, only the expert routing differs, so a
  # request rides whichever is loaded.
  "Qwen3.8-Flash-Next-Tiered" = {
    name = "RAMA Qwen3.8-Flash-Next";
    description = "Flash-Next tiered family — rides the warm build, cold-starts Exact Routing";
    effort = "medium";
    match = [
      "qwen3.8-flash"
      "tiered"
    ];
    prefer = [ "Qwen3.8-Flash-Next-Tiered-NoBoost" ];
  };

  # Home Assistant voice. Must never evict or cold-start a coder: `fit` + no_evict
  # takes the GPU voice model when the card is free, else the CPU one. The tiered
  # models are listed last and only serve when already loaded (listed by id, since
  # selectors can't be chained). AGENTS.md "Voice" explains the tie-breaking.
  jarvis = {
    name = "HA Voice Assistant (Jarvis)";
    description = "HA voice: GPU voice model when no coder holds the RTX, else CPU model (warm tiered coders ride free)";
    ctx = 32768;
    effort = "low";
    strategy = "fit";
    settings.no_evict = true;
    targets = [
      "voice-gpu-gemma-4-12b"
      "voice-Qwen3.5-4B"
      "Qwen3.8-Flash-Next-Tiered-NoBoost"
      "Qwen3.8-Flash-Next-Tiered-Boost"
      "Qwen3.8-Flash-Next-Tiered-Exact"
      "Qwen3.8-Flash-Next-Tiered-Base"
    ];
  };
}
