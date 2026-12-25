# dcp.nix — ~/.config/opencode/dcp.jsonc for the Dynamic Context Pruning plugin
# (@tarquinen/opencode-dcp), generated like opencode.json.
#
# DCP nudges the model to compress its own context (`compress` tool) between
# minContextLimit and maxContextLimit (stronger above max). A "%" there is of the
# model's limit.context; the per-model absolute thresholds this used to generate
# from the Nix model catalog are gone: the llama-claw plugin sets every model's
# limit.input from the live meta.llamaswap.input_limit (tiered: the serve.sh
# thinking+answer room), which is exactly the window DCP should watch — the
# catalog copy would only drift. Per-model % overrides (modelMin/modelMaxLimits,
# keyed "providerID/modelID" — DCP's own key, matched against its live model
# list) are fine: % of the live limit.context, no drift either.
{ lib, ... }:
{
  "$schema" =
    "https://raw.githubusercontent.com/Opencode-DCP/opencode-dynamic-context-pruning/master/dcp.schema.json";
  
  # DISABLED TEMPORARILY, the re-prefill stalls in rama are so much slower than normal compaction its not worth it 
  enabled = false;



  compress = {
    # DCP is the context manager (native compaction is the last resort, settings.nix):
    # above max, nudge on EVERY request (default: every 5th) and strongly; and keep
    # the thresholds fixed (summaryBuffer would raise max by the summaries' size).
    # 2026-11-28: with the defaults a tiered session grew 94k -> 139k past max (113k)
    # without one compress call, and native compaction caught it.
    # summaryBuffer = false;
    minContextLimit = "33%";
    # nudgeForce = "soft";
    # nudgeFrequency = 10;
    maxContextLimit = "80%";
  };
}
