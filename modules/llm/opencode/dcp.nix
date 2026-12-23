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
  compress = {
    # DCP is the context manager (native compaction is the last resort, settings.nix):
    # above max, nudge on EVERY request (default: every 5th) and strongly; and keep
    # the thresholds fixed (summaryBuffer would raise max by the summaries' size).
    # 2026-11-28: with the defaults a tiered session grew 94k -> 139k past max (113k)
    # without one compress call, and native compaction caught it.
    summaryBuffer = true;
    showCompression = true;
    minContextLimit = 90000;
    nudgeForce = "soft";
    nudgeFrequency = 5;
    maxContextLimit = "80%";

    # Mistral-5-Nano-Tiered (nemochonk): tighter than the global 80%. Its cold
    # prefill streams ~46 GiB of experts from NVMe (120-250 t/s warm, ~72 cold):
    # a session the global lets grow to ~210k means a ~30 min re-prefill after
    # any eviction, and the native-compaction backstop (limit.input = ctx -
    # answer = 253952) would arrive only ~43k tokens past a 210k nudge — too
    # little room for DCP to react between agentic burst turns. 35%/55% of the
    # 262144 window keeps the working session ~92-144k: ~10 min worst-case
    # re-prefill, ~110k tokens of slack before native compaction. Both keys are
    # written bare and per effort-variant: DCP matches "providerID/modelID"
    # against its live model list and it is not pinned whether the effort
    # variants (`#low`/`#high`/`#max`, the llama-claw plugin's) ride in the
    # match key; unmatched entries are simply never looked up. Qwen3.8-Flash-
    # Next keeps the global values (its working set is resident, prefill ~3000
    # t/s, and 90k/80% has been measured good there).
    modelMinLimits = {
      "llama-claw/Mistral-5-Nano-Tiered" = "35%";
      "llama-claw/Mistral-5-Nano-Tiered#low" = "35%";
      "llama-claw/Mistral-5-Nano-Tiered#high" = "35%";
      "llama-claw/Mistral-5-Nano-Tiered#max" = "35%";
    };
    modelMaxLimits = {
      "llama-claw/Mistral-5-Nano-Tiered" = "55%";
      "llama-claw/Mistral-5-Nano-Tiered#low" = "55%";
      "llama-claw/Mistral-5-Nano-Tiered#high" = "55%";
      "llama-claw/Mistral-5-Nano-Tiered#max" = "55%";
    };
  };
}
