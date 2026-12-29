# dcp.nix — ~/.config/opencode/dcp.jsonc for the Dynamic Context Pruning plugin
# (@tarquinen/opencode-dcp), generated like opencode.json.
#
# DCP nudges the model to compress its own context (`compress` tool) between
# minContextLimit and maxContextLimit (stronger above max). A "%" there is of the
# model's limit.context
{ lib, ... }:
{
  "$schema" =
    "https://raw.githubusercontent.com/Opencode-DCP/opencode-dynamic-context-pruning/master/dcp.schema.json";
  
  # DISABLED TEMPORARILY, the re-prefill stalls in rama are so much slower than normal compaction its not worth it 
  enabled = true;

  compress = {
    summaryBuffer = false;
    minContextLimit = 64000;
    nudgeForce = "hard";
    # nudgeFrequency = 10;
    maxContextLimit = "80%";
  };
}
