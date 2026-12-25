# q38fn.nix — Qwen3.8-Flash-Next on the Strata engine (https://github.com/Niko1221/Strata):
# the IQ3 repack and the NVIDIA NVFP4 build.
{ strataModel }:
{
  vram = {
    # ---- Strata runtime (https://github.com/Niko1221/Strata) -----------------
    # Same Flash-Next family as the tiered fork above, different runtime: Strata
    # keeps dense layers + KV on the GPU and streams experts from system RAM/SSD.
    # The engine is built from the pinned `strata` flake input
    # (llama-swap/helpers.nix); llama-swap profiles it as a `cmd` kind and the
    # capacity router swaps it against the other full-card models.
    # Needs a one-time data step before it can serve (the profile is healthy at
    # /health via --lazy but the engine exits 2 without the pack):
    #   git clone https://github.com/Niko1221/Strata && cd Strata
    #   ./setup.sh --yes --no-start --family qwen --model IQ3_XXS --data-dir ~/strata-models
    # (setup.sh is the NixOS path — it builds terminal/.venv via uv; plain
    # `uv run terminal/setup.py` dies on PEP 668. setup.py REFUSES a --data-dir
    # under /var/lib, so the data lands in $HOME and is moved by hand — strata
    # reads it through symlinks either way. The llama-swap profile expects:
    #   /var/lib/llm-models/strata/pack/full/   <- ~/strata-models/packs/<size>/
    #   /var/lib/llm-models/strata/models/*.gguf  <- ~/strata-models/models/*/*.gguf
    # the engine demands the ORIGINAL GGUF shards at runtime (--native,
    # --ple-gguf: the pack is an expert/dense repack, not a full model).
    # Tokenizer: extracted from the tiered model's GGUF at boot (same family,
    # quant-independent), service strata-tokenizer-<id>.
    # --mmap-experts is the safe pick for 31 GiB RAM — the main packs want
    # 34-50 GiB pinned otherwise. --kv int8/--spec/--pool-workers mirror what
    # setup.py's own run-config writes on this box, so the llama-swap engine
    # and `strata launch` start identically.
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

    # ---- Qwen3.8-Flash-Next NVFP4, served by Strata's NVFP4 runtime ----------
    # NVIDIA's NVFP4 build of Flash Next (native 4-bit experts; the 5070 Ti is
    # sm_120, so the FP4 tensor cores are real). Strata runs this format
    # natively — the pinned input ships the engine kernels and the docs/NVFP4.md
    # provisioning flow. Why not the other runtimes:
    #   * rama fork / stock llama.cpp: ModelOpt safetensors are not GGUF. The
    #     conversion path exists upstream, but llama.cpp's GGUF would run
    #     untiered here — the fork's tiering keys on its own layout,
    #     ffn_{gate,up,down}_exps.t<k> tensors (src/models/qwen4exp.cpp), and a
    #     plain NVFP4 GGUF has none. Streaming ~130 GB without the tiered
    #     runtime is unusable on this box.
    #   * vLLM: it is the only runtime that reads the nvidia checkpoint
    #     directly, but it wants the whole model resident: ~133 GB weights vs
    #     16 GB VRAM + 31 GiB RAM. It cannot run here at all.
    # Strata is the designed home for this checkpoint: 4-bit experts in
    # experts.bin (2.76 MB/expert, half the cache hit rate of i-quant but half
    # the bytes), resident expert budget = RAM − 17 GiB (the pack's native
    # format cannot use --mmap-experts), streamed from NVMe like the IQ3 pack
    # above. Expect decode below the tiered rev4 coder (68 GB of NVFP4 experts
    # > the IQ3 pack's); this entry is for the FP4-family quality comparison
    # and Blackwell prefill, not to replace the main coder.
    # Provisioning: scripts/provision-nvfp4-strata.sh — downloads a ready-made
    # Strata pack (setup.sh, no local conversion; the nvidia safetensors repo is
    # NOT needed for this path) and lays out this dataDir. The entry is inert
    # until the pack exists. Images: setup downloads the picture reader with
    # the pack, but the strata serve launcher has no mmproj wiring yet.
    "Qwen3.8-Flash-Next-NVFP4-Strata" = strataModel {
      name = "STRATA Qwen3.8 Flash Next (NVFP4)";
      quant = "NVFP4 pack (4-bit experts, Strata repack)";
      # no "moe" tag: direct-select only, like the Qwen4 tiered entry
      tags = [ "qwen3.8-flash" ];
      dataDir = "/var/lib/llm-models/strata-nvfp4";
      # canonical names created by scripts/provision-nvfp4-strata.sh
      nativeGguf = "/var/lib/llm-models/strata-nvfp4/dense.gguf";
      pleGguf = "/var/lib/llm-models/strata-nvfp4/ple.gguf";
      # fallback source for the boot tokenizer extraction (same family, quant-
      # independent); provisioning copies the pack's own tokenizer to
      # dataDir/tokenizer, so the extraction normally never runs
      modelGguf = "/var/lib/llm-models/flash-next/flash-next.gguf";
      strataArgs = [
        # the NVFP4 run line from Strata docs/NVFP4.md: dense weights from the
        # pack's own GGUF, MTP head from the pack, NVFP4 experts budgeted to
        # fit RAM (31 GiB − 17, the setup.py formula on this box). The
        # launcher's own --native/--ple-gguf/--expert-profile/--expert-cache
        # auto/--prefill auto complete the line.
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
