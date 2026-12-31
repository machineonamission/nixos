# tiel.nix — Tiel Coder 35B A3B family (IsValorum APEX-I-NanoPlus).
{ model }:
{
  vram = {
    # ---- Tiel 35B-A3B MoE (the main coder) --------------------------------
    "Tiel-Coder-35B-A3B" = model {
      name = "Tiel Coder 35B A3B (NanoPlus)";
      tags = [
        "tiel"
        "moe"
      ];
      hf = "IsValorum/Tiel-Coder-35B-A3B-APEX-I-NanoPlus-GGUF";
      hfFile = "Tiel-Coder-35B-A3B.APEX-I-NanoPlus.gguf";
      image = true;
    };

    # The IsValorum quant has no MTP layers, so the draft head comes from another repo.
    "Tiel-Coder-35B-A3B-MTP" = model {
      name = "Tiel Coder 35B A3B (NanoPlus, MTP)";
      tags = [
        "tiel"
        "moe"
      ];
      hf = "IsValorum/Tiel-Coder-35B-A3B-APEX-I-NanoPlus-GGUF";
      hfFile = "Tiel-Coder-35B-A3B.APEX-I-NanoPlus.gguf";
      image = true;
      mtp = {
        repo = "peculiar-ragdoll/Tiel-Coder-35B-A3B-GGUF";
        file = "mtp-Tiel-Coder-35B-A3B.gguf";
      };
    };

    "Cyber-Tiel-Coder-35B-A3B-APEX-I-NanoPlus-GGUF" = model {
      name = "CYBER (ABLITERATED) Tiel Coder 35B A3B";
      tags = [
        "tiel"
        "moe"
        "unsafe"
      ];
      hf = "IsValorum/Cyber-Tiel-Coder-35B-A3B-APEX-I-NanoPlus-GGUF";
      hfFile = "Cyber-Tiel-Coder-35B-A3B.APEX-I-NanoPlus.gguf";
      image = true;
    };

    # Same repo ships a separate 1.48 GB draft head.
    "Cyber-Tiel-Coder-35B-A3B-APEX-I-NanoPlus-GGUF-MTP" = model {
      name = "Cyber Tiel 35B A3B (NanoPlus, MTP)";
      tags = [
        "tiel"
        "moe"
        "unsafe"
      ];
      hf = "IsValorum/Cyber-Tiel-Coder-35B-A3B-APEX-I-NanoPlus-GGUF";
      hfFile = "Cyber-Tiel-Coder-35B-A3B.APEX-I-NanoPlus.gguf";
      image = true;
      mtp.file = "mtp-Cyber-Tiel-Coder-35B-A3B.gguf";
    };
  };
}
