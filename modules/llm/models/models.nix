# models.nix: every model, assembled from the family files, keyed by the device
# group it runs on (cpu / vram / igpu).
#
#   llama/   stock llama.cpp
#   rama/    the ruriww fork's tiered runtime, plus the small Flash-Next slices
#   strata/  the Strata engine
#
# A family file returns { <group> = { <id> = spec; }; }. To add a model, put a
# literal into the right file with only the knobs that differ from presets.nix. The
# `tags` decide which profiles pick it up.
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
