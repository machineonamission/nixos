# qwen4.nix: Qwen4-35B-A3B on stock llama.cpp (tiered build: ../rama/qwen4.nix).
{ model }:
{
  vram = {
    # Two shards: the backbone and a 10.7 GiB n-gram table that -ot keeps in RAM.
    # hfFile pins shard 1, llama.cpp finds the other. The template rejects "medium".
    # Thinking is calibrated for temp 1.0, hence the sampler flags in `extra`. The
    # draft runs on CUDA: this architecture is untested on Vulkan.
    "Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-GGUF" = model {
      name = "Qwen4 35B A3B (VAL-APEX NanoPlus V3)";
      tags = [
        "qwen4"
        "moe"
      ];
      hf = "IsValorum/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-GGUF";
      hfFile = "Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-00001-of-00002.gguf";
      quant = "VAL-APEX-I-NanoPlus-V3";
      image = true;
      effort = "high";
      efforts = [
        "low"
        "high"
        "xhigh"
      ];
      extra = [
        "--temp"
        "1.0"
        "--top-p"
        "0.95"
        "--top-k"
        "20"
        "--min-p"
        "0.0"
        "-ot"
        "per_layer_token_embd=CPU"
      ];
      mtp = {
        file = "mtp-Qwen4-35B-A3B-Q4_0.gguf";
        device = "cuda";
      };
    };
  };
}
