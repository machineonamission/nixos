# q38fn.nix: Qwen3.8-Flash-Next on Strata. Provisioning: modules/llm/strata/AGENTS.md.
{ strataModel }:
{
  vram = {
    # --mmap-experts because the pack wants 34-50 GiB of locked RAM otherwise. The
    # other flags are what setup.py writes on this box.
    "Qwen3.8-Flash-Next-Strata" = strataModel {
      name = "STRATA Qwen3.8 Flash Next";
      quant = "strata pack (RAM/SSD tiered)";
      tags = [ "qwen3.8-flash" ];
      dataDir = "/var/lib/llm-models/strata";
      nativeGguf = "/var/lib/llm-models/strata/models/Qwen3.8-Flash-Next-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf";
      pleGguf = "/var/lib/llm-models/strata/models/Qwen3.8-Flash-Next-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf";
      # reuse the tiered model's copy: the tokenizer only reads GGUF metadata
      modelGguf = "/var/lib/llm-models/flash-next/flash-next.gguf";
      strataArgs = [
        "--mmap-experts"
        "--kv"
        "int8"
        "--spec"
        "4"
        "--spec-min-p"
        "0.5"
        "--pool-workers"
        "13"
      ];
    };

    # NVIDIA's native 4-bit experts, for quality comparison rather than speed. The pack
    # comes from scripts/provision-nvfp4-strata.sh; images are not wired up.
    "Qwen3.8-Flash-Next-NVFP4-Strata" = strataModel {
      name = "STRATA Qwen3.8 Flash Next (NVFP4)";
      quant = "NVFP4 pack (4-bit experts, Strata repack)";
      # no "moe" tag: direct-select only, like the Qwen4 tiered entry
      tags = [ "qwen3.8-flash" ];
      dataDir = "/var/lib/llm-models/strata-nvfp4";
      # canonical names created by scripts/provision-nvfp4-strata.sh
      nativeGguf = "/var/lib/llm-models/strata-nvfp4/dense.gguf";
      pleGguf = "/var/lib/llm-models/strata-nvfp4/ple.gguf";
      # only used if the pack's own tokenizer is missing
      modelGguf = "/var/lib/llm-models/flash-next/flash-next.gguf";
      strataArgs = [
        # the run line from Strata's docs/NVFP4.md; budget = 31 GiB RAM - 17
        "--native-dense-gguf"
        "/var/lib/llm-models/strata-nvfp4/dense.gguf"
        "--mtp"
        "/var/lib/llm-models/strata-nvfp4/mtp"
        "--resident-budget-gib"
        "14"
        "--kv"
        "int8"
        "--spec"
        "4"
        "--spec-min-p"
        "0.5"
        "--pool-workers"
        "13"
      ];
    };
  };
}
