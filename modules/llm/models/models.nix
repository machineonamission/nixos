# models.nix — every model, assembled from the family files under the backend
# folders, keyed by the device group they run on (cpu / vram / igpu).
#
#   llama/   plain llama.cpp models (binary from llama-cpp; a `rama = true`
#            attr only swaps in the fork's binary for a plain llama-server
#            run, so the family still lives under llama/)
#     titles.nix        tiny title models
#     voice.nix         HA voice models
#     tiel.nix          Tiel Coder 35B A3B
#     qwen3.8-27b.nix   Qwen3.8-27B VAL-APEX-I-NanoPlus-V3 family + Arete
#     qwen4.nix         stock Qwen4-35B-A3B
#     apex.nix          the other APEX-I-NanoPlus coders
#     gemma.nix         Gemma 4 medical (medgemma, stock + rama twin)
#     audio.nix         native audio-input models
#   rama/    the ruriww fork's serve.sh tiered runtime (kind = "tiered")
#     q38fn.nix         Qwen3.8-Flash-Next (plain slices + tiered variants)
#     qwen4.nix         Qwen4-35B-A3B tiered
#     mistral.nix       Mistral 5 Nano (NemoChonk) + DFlash2 variant
#   strata/  the Strata engine
#     q38fn.nix         Flash-Next packs (IQ3 repack + NVFP4)
#
# Each family file returns { <group> = { <id> = spec; }; }: a model's group
# comes from where you put it, so models and groups can never drift apart.
# The attribute name is the model id llama-swap serves, OpenCode lists, and
# profiles.nix refers to. An id defined in two files fails the build.
#
# Add a model: drop a literal into the right family file's group with only the
# knobs that differ from the defaults documented in presets.nix, and give it
# `tags` so the profiles in profiles.nix that match on them pick it up
# automatically. Derived tags (kind, group, mtp, image, nanoplus) are added
# for you.
{
  model,
  valV3,
  flashNext,
  tieredModel,
  strataModel,
  titleModel,
  voiceModel,
  audioModel,
}:
let
  # Fold the per-family { group = { id = spec; } } chunks into one device-group
  # attrset, loudly rejecting an id a file defines twice.
  mergeGroups =
    chunks:
    builtins.foldl' (
      acc: chunk:
      builtins.foldl' (
        a: group:
        let
          part = chunk.${group};
          dupes = builtins.attrNames (builtins.intersectAttrs (a.${group} or { }) part);
        in
        if dupes != [ ] then
          throw "llm/models.nix: model ids defined in more than one file in group '${group}': ${toString dupes}"
        else
          a // { ${group} = (a.${group} or { }) // part; }
      ) acc (builtins.attrNames chunk)
    ) { } chunks;
in
mergeGroups [
  # ---- llama.cpp backend -----------------------------------------------------
  (import ./llama/titles.nix { inherit titleModel; })
  (import ./llama/voice.nix { inherit voiceModel; })
  (import ./llama/tiel.nix { inherit model; })
  (import ./llama/qwen3.8-27b.nix { inherit valV3 model; })
  (import ./llama/qwen4.nix { inherit model; })
  (import ./llama/apex.nix { inherit model; })
  (import ./llama/gemma.nix { inherit model; })
  (import ./llama/audio.nix { inherit audioModel; })
  # ---- ruriww fork (serve.sh tiered runtime, + plain rama-server slices) -----
  (import ./rama/q38fn.nix { inherit flashNext tieredModel; })
  (import ./rama/qwen4.nix { inherit tieredModel; })
  (import ./rama/mistral.nix { inherit tieredModel; })
  # ---- Strata engine -----------------------------------------------------------
  (import ./strata/q38fn.nix { inherit strataModel; })
]
