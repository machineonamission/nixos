# apex.nix — the other IsValorum APEX-I-NanoPlus / V2.1 coders (one-model
# families that don't warrant their own file).
{ model }:
{
  vram = {
    # ---- APEX-I-NanoPlus: text ---------------------------------------------
    "LFM2.5-24B-A2B" = model {
      name = "LFM2.5 24B A2B (NanoPlus)";
      tags = [ "lfm" ];
      hf = "IsValorum/LFM2.5-24B-A2B-APEX-I-NanoPlus-GGUF";
      ctx = 131072;
    };

    "Thomson-1.0-Small" = model {
      name = "Thomson 1.0 Small (NanoPlus)";
      hf = "IsValorum/Thomson-1.0-Small-APEX-I-NanoPlus-GGUF";
    };

    # ---- APEX-I-NanoPlus: image --------------------------------------------
    "Ornith-1.5-35B-A3B" = model {
      name = "Ornith 1.5 35B A3B (NanoPlus)";
      tags = [ "moe" ];
      hf = "IsValorum/Ornith-1.5-35B-A3B-APEX-I-NanoPlus-GGUF";
      image = true;
    };

    "MiniCPM-V-4.7-35B-A3B" = model {
      name = "MiniCPM-V 4.7 35B A3B (NanoPlus)";
      tags = [
        "minicpm"
        "moe"
      ];
      hf = "IsValorum/MiniCPM-V-4.7-35B-A3B-APEX-I-NanoPlus-GGUF";
      image = true;
    };

    # UNVERIFIED: assumes the dspark-* file works as a MiniCPM draft head.
    "MiniCPM-V-4.7-35B-A3B-MTP" = model {
      name = "MiniCPM-V 4.7 35B A3B (NanoPlus, MTP)";
      tags = [
        "minicpm"
        "moe"
      ];
      hf = "IsValorum/MiniCPM-V-4.7-35B-A3B-APEX-I-NanoPlus-GGUF";
      image = true;
      mtp.file = "dspark-MiniCPM-V-4_7-35B-A3B-Q4_K_M.gguf";
    };

    "MiniCPM-V-4.7-35B-A3B-Abliterated" = model {
      name = "MiniCPM-V 4.7 35B A3B (Abliterated)";
      tags = [
        "minicpm"
        "moe"
        "unsafe"
      ];
      hf = "IsValorum/MiniCPM-V-4.7-35B-A3B-Abliterated-APEX-I-NanoPlus-GGUF";
      image = true;
    };

    "T-Search" = model {
      name = "T-Search (NanoPlus)";
      hf = "IsValorum/T-Search-APEX-I-NanoPlus-GGUF";
      image = true;
    };

    # ---- MoE with MTP --------------------------------------------------------
    "Xing4.0-29B-A4B-APEX-I-NanoPlus-Abliterated-GGUF" = model {
      name = "Xing 4.0 29B A4B (APEX-I NanoPlus, Abliterated)";
      tags = [
        "xing"
        "moe"
        "unsafe"
      ];
      hf = "IsValorum/Xing4.0-29B-A4B-APEX-I-NanoPlus-Abliterated-GGUF";
      quant = "APEX-I-NanoPlus-Abliterated";
      mtp = "self";
    };

    # Embedded MTP head in blk.40.
    "Qwen3.6-35B-A3B-MTP" = model {
      name = "Qwen3.6 35B A3B MTP (NanoPlus)";
      tags = [
        "qwen3.6"
        "moe"
      ];
      hf = "IsValorum/Qwen3.6-35B-A3B-MTP-APEX-I-NanoPlus-GGUF";
      image = true;
      mtp = "self";
    };

    "Occamy-1.0" = model {
      name = "Occamy 1.0 (NanoPlus)";
      tags = [
        "occamy"
        "moe"
      ];
      hf = "IsValorum/Occamy-1.0-APEX-I-NanoPlus-GGUF";
      hfFile = "Occamy-1.0.APEX-I-NanoPlus.gguf";
      image = true;
      mtp.file = "occamy-1.0-mtp-Q4_K_M.gguf";
    };

    "Occamy-1.0-APEX-I-NanoPlus-V2.1-Abliterated-GGUF" = model {
      name = "Occamy 1.0 (V2.1 Abliterated)";
      tags = [
        "occamy"
        "moe"
        "unsafe"
      ];
      hf = "IsValorum/Occamy-1.0-APEX-I-NanoPlus-V2.1-Abliterated-GGUF";
      quant = "APEX-I-NanoPlus-V2.1-Abliterated";
      image = true;
      mtp.file = "occamy-1.0-mtp-Q4_K_M.gguf";
    };

    # ---- APEX-I-NanoPlus-V2.1 ------------------------------------------------
    "Sage-A1.5" = model {
      name = "Sage-A1.5 (V2.1)";
      hf = "IsValorum/Sage-A1.5-APEX-I-NanoPlus-V2.1-GGUF";
      quant = "APEX-I-NanoPlus-V2.1";
      image = true;
    };

    "Flint" = model {
      name = "Flint (V2.1)";
      hf = "IsValorum/Flint-APEX-I-NanoPlus-V2.1-GGUF";
      quant = "APEX-I-NanoPlus-V2.1";
    };

    "KAT-Coder-V2.5-Dev" = model {
      name = "KAT-Coder V2.5 Dev (V2.1)";
      hf = "IsValorum/KAT-Coder-V2.5-Dev-APEX-I-NanoPlus-V2.1-GGUF";
      hfFile = "KAT-Coder-V2.5-Dev.APEX-I-NanoPlus-V2.1.gguf";
      quant = "APEX-I-NanoPlus-V2.1";
      mtp.file = "mtp-KAT-Coder-V2.5-Dev-Q4_0.gguf";
    };
  };
}
