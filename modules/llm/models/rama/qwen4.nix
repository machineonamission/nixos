# qwen4.nix: Qwen4-35B-A3B on the fork's tiered runtime (docs: SERVE.md in its
# launch/Qwen4-35B-A3B/; stock llama.cpp build: ../llama/qwen4.nix). How the model files
# were made: ../AGENTS.md "Qwen4".
{ tieredModel }:
let
  dir = "/var/lib/llm-models/qwen4";
in
{
  vram = {
    "Qwen4-35B-A3B-Tiered" = tieredModel {
      name = "RAMA TIERED Qwen4 35B A3B FORK";
      quant = "VAL-APEX-NanoPlus-V3 (IsValorum, runner layout, MTP merged)";
      # no "moe" tag: not run enough yet for the `moe` selector
      tags = [ "qwen4" ];
      forkDir = "Qwen4-35B-A3B";
      # The numbers are the launcher's own; the build fails when they drift apart.
      ctx = 262144;
      maxOutput = 131072;
      effortCaps = {
        low = 1000;
        medium = 4000;
        high = 12000;
        xhigh = 20000;
      };
      maxPct = 70;
      answer = 12000;
      efforts = [
        "low"
        "medium"
        "high"
        "xhigh"
        "max"
      ];
      cpus = "0-15";
      # serve.sh hardcodes unsloth's names; the files are VAL-APEX. Shard 2 is the
      # n-gram table.
      files = {
        "Qwen4-35B-A3B-UD-Q4_K_XL-run.gguf" = "${dir}/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-run.gguf";
        "Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf" =
          "${dir}/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-00002-of-00002.gguf";
      };
    };
  };
}
