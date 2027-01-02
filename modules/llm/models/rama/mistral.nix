# mistral.nix: Mistral 5 Nano (NemoChonk-Nano-95B-A7B) on the fork's tiered runtime.
# Launcher docs: launch/Mistral-5-Nano/SERVE.md in the fork. Provisioning, quants and
# the measurements behind these numbers: ../AGENTS.md "Mistral 5 Nano".
{ tieredModel }:
let
  dir = "/var/lib/llm-models/mistral-5-nano";
  base = "NemoChonk-Nano-95B-A7B-Preview";

  # serve.sh looks for these names under models/Mistral-5-Nano/
  linkFrom =
    src: names:
    builtins.listToAttrs (
      map (n: {
        name = "Mistral-5-Nano/${n}";
        value = "${src}/${n}";
      }) names
    );
  link = linkFrom dir;
  # a .rama header and the data files it names; the loader needs them side by side
  ramaSet = stem: [
    "${stem}.rama"
    "${stem}.vocab.rama"
    "${stem}.dense.rama"
    "${stem}.moe.rama"
  ];
  # used by every quant: the MTP head (plain, and packed for the expert pool) and vision
  sidecars = [
    "mtp-${base}-Q8_0.gguf"
    "mtp-${base}-Q8_0.pool.gguf"
    "mmproj-${base}-Q8_0.gguf"
  ];

  mistral =
    args:
    tieredModel (
      {
        forkDir = "Mistral-5-Nano";
        ctx = 256000;
        maxOutput = 65536;
        # the launcher has no thinking caps: the chat template owns the efforts
        effortCaps = { };
        maxPct = null;
        answer = 8192;
        effort = "low";
        efforts = [
          "low"
          "high"
          "max"
        ];
        cpus = "0-15";
        modePin = true;
        image = true;
        tags = [ "mistral" ];
        args = [ "--image-min-tokens 2048" ];
        # Upload predicted experts early: free slots per layer, and us per CPU expert.
        # Off with DMA uploads, the combination is untested.
        envNoDma = {
          MOE_DYN_PRED = 2;
          MOE_DYN_PRED_PICK_US = 130;
        };
      }
      // args
      // {
        env = commonEnv // args.env or { };
      }
    );

  commonEnv = {
    # `max` thinking in chunks on the OpenAI endpoint; keep thinking on for compaction
    MOE_THINK_CHAIN_OPENAI = 1;
    MOE_COMPACT_THINKING = 1;
  };

  # The model's own expert routing, instead of preferring experts already on the GPU.
  exactRouting.BOOST = 1;

  # Measured with the Q4 files only.
  q4Env = {
    # not the card's native FP4, which makes long prompts slower
    GGML_CUDA_MMQ_PREC = "q8";
    # upstream's default; its launcher doesn't see that a Nix build supports it
    UB = 1792;
    # upstream's 512 is slower here with DMA uploads
    MOE_DL_STORE_MIN = 128;
  };

  q4 = {
    name = "RAMA NemoChonk (unsloth Q4)";
    quant = "UD-Q4_K_XL (unsloth, MXFP4 experts)";
    # cols/ has the experts stored by columns, for the model and for the MTP head
    files = link sidecars // linkFrom "${dir}/cols" (ramaSet base ++ [ "mtp-${base}-Q8_0.pool.gguf" ]);
    env = q4Env;
  };

  q4_exact = q4 // {
    env = q4Env // exactRouting;
  };

  # Smaller, lossy experts: 33 GiB instead of 45, so more of them stay in RAM.
  gsq = {
    name = "RAMA Nemochonk (GSQ-RCO IQ3_S)";
    quant = "GSQ-RCO-IQ3_S (ISTA-DASLab, per-tensor 3.25 bpw mix)";
    tags = [
      "mistral"
      "gsq"
    ];
    files = link (ramaSet "${base}-GSQ-RCO-IQ3_S" ++ sidecars);
    env = exactRouting;
  };
in
{
  vram = {
    "Mistral-5-Nano-Tiered" = mistral q4_exact;

    # the launcher's own boost (1.5): faster, but it changes the routing
    "Mistral-5-Nano-Tiered-Base" = mistral (q4 // { name = "RAMA NemoChonk (base args)"; });

    "Mistral-5-Nano-Tiered-GSQ" = mistral gsq;

    # The native 1M window. KV is ~6 KiB per token, taken from the expert slots as it fills.
    "Nemochonk-Highctx" = mistral (
      gsq
      // {
        name = "RAMA NemoChonk (iq3s+high ctx)";
        ctx = 432000;
      }
    );
    "Nemochonk-Highctx-q4" = mistral (
      q4_exact
      // {
        name = "RAMA NemoChonk (q4+high ctx)";
        ctx = 432000;
      }
    );

    # Drafts from a separate DFlash2 model instead of the MTP head. No layer sweep, so
    # long prompts are slower.
    "Mistral-5-Nano-Tiered-DFlash" = mistral (
      q4
      // {
        name = "RAMA NemoChonk (Q4+DFlash2)";
        quant = "UD-Q4_K_XL + DFlash2 Q8_0";
        tags = [
          "mistral"
          "dflash"
        ];
        env = q4_exact.env // {
          DFLASH_FILE = "${dir}/nemochonk-dblaze2-v2-step4000-q8_0.gguf";
          DFLASH_N = 2;
          # VRAM kept free for the draft, which really takes ~1.7 GiB: 1024 ran out of
          # memory, 2048 wastes 400 MiB
          DYN_FIT_MB = 1792;
        };
      }
    );
  };
}
