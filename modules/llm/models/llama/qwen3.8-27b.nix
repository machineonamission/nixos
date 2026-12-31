# qwen3.8-27b.nix — the Qwen3.8-27B VAL-APEX-I-NanoPlus-V3 family (dense
# hybrid, embedded MTP + dflash sidecar; IsValorum), plus Arete (same
# backbone family, text-only, no MTP head, so a plain `model`).
{ valV3, model }:
{
  vram = {
    # ---- Qwen3.8-27B VAL-APEX-I-NanoPlus-V3 (dense hybrid, embedded MTP) --
    "Qwen3.8-27B-VAL-APEX-I-NanoPlus-V3-GGUF" = valV3 {
      name = "Qwen3.8 27B (VAL-APEX NanoPlus V3)";
      tags = [ "qwen3.8" ];
      hf = "IsValorum/Qwen3.8-27B-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Qwen3.8-27B-VAL-APEX-I-NanoPlus-V3.gguf";
    };

    "Huihui-Qwen3.8-27B-Abliterated-VAL-APEX-I-NanoPlus-V3-GGUF" = valV3 {
      name = "Qwen3.8 27B (Abliterated, VAL-APEX NanoPlus V3)";
      # DAU reasoning template: accepts low|medium|xhigh (rejects "high")
      efforts = [
        "low"
        "medium"
        "xhigh"
      ];
      tags = [
        "qwen3.8"
        "unsafe"
      ];
      hf = "IsValorum/Huihui-Qwen3.8-27B-Abliterated-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Huihui-Qwen3.8-27B-Abliterated-VAL-APEX-I-NanoPlus-V3.gguf";
    };

    # Ships an embedded MTP head AND a dflash sidecar; hfFile avoids the collision.
    "Qwen3.8-27B-EfficientThink-VAL-APEX-I-NanoPlus-V3-GGUF" = valV3 {
      name = "Qwen3.8 27B EfficientThink (VAL-APEX NanoPlus V3)";
      # DAU reasoning template: accepts low|medium|xhigh (rejects "high")
      efforts = [
        "low"
        "medium"
        "xhigh"
      ];
      tags = [ "qwen3.8" ];
      hf = "IsValorum/Qwen3.8-27B-EfficientThink-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Qwen3.8-27B-EfficientThink-VAL-APEX-I-NanoPlus-V3.gguf";
    };

    # Projector embedded in the GGUF (no separate mmproj file).
    "Qwen3.8-27B-TTURBO-709-Uncen-VAL-APEX-I-NanoPlus-V3-GGUF" = valV3 {
      name = "Qwen3.8 27B TTURBO-709 Unc (VAL-APEX NanoPlus V3)";
      # DAU reasoning template: accepts low|medium|xhigh (rejects "high")
      efforts = [
        "low"
        "medium"
        "xhigh"
      ];
      tags = [
        "qwen3.8"
        "unsafe"
      ];
      hf = "IsValorum/Qwen3.8-27B-TTURBO-709-Uncen-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Qwen3.8-27B-TTURBO-709-Uncen.APEX-I-NanoPlus-V3.gguf";
    };

    "Huihui-Qwen3.8-27B-Coder390-EfficientThink-abliterated-VAL-APEX-I-NanoPlus-V3-GGUF" = valV3 {
      name = "Huihui Qwen3.8 27B Coder390 EfficientThink (VAL-APEX NanoPlus V3, Abliterated)";
      # DAU reasoning template: accepts low|medium|xhigh (rejects "high")
      efforts = [
        "low"
        "medium"
        "xhigh"
      ];
      tags = [
        "qwen3.8"
        "unsafe"
      ];
      hf = "IsValorum/Huihui-Qwen3.8-27B-Coder390-EfficientThink-abliterated-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Huihui-Qwen3.8-27B-Coder390-EfficientThink-abliterated.VAL-APEX-I-NanoPlus-V3.gguf";
    };

    "Swift-1.5-Qwen3.8-27B-Uncensored-MTP-VAL-APEX-I-NanoPlus-V3-GGUF" = valV3 {
      name = "Swift 1.5 Qwen3.8 27B (VAL-APEX NanoPlus V3, Uncensored)";
      tags = [
        "qwen3.8"
        "unsafe"
      ];
      hf = "IsValorum/Swift-1.5-Qwen3.8-27B-Uncensored-MTP-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Swift-1.5-Qwen3.8-27B-Uncensored-VAL-APEX-I-NanoPlus-V3.gguf";
    };

    # Same family but text-only with no MTP head, so a plain `model`.
    # ctx pinned to the family's 131072 (the plain preset defaults to 262144,
    # which would overstate the window in OpenCode).
    "Arete-27B-VAL-APEX-I-NanoPlus-V3-GGUF" = model {
      name = "Arete 27B (VAL-APEX NanoPlus V3)";
      tags = [
        "qwen3.8"
        "dense"
      ];
      hf = "IsValorum/Arete-27B-VAL-APEX-I-NanoPlus-V3-GGUF";
      hfFile = "Arete-27B-VAL-APEX-I-NanoPlus-V3.gguf";
      ctx = 131072;
    };
  };
}
