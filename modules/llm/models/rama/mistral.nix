# mistral.nix — Mistral 5 Nano (NemoChonk-Nano-95B-A7B) on the ruriww fork's
# tiered runtime, plus its DFlash2 draft variant.
{ tieredModel }:
{
  vram = rec {
    # ---- Mistral 5 Nano (NemoChonk-Nano-95B-A7B-Preview) ---------------------
    # 95.2B / 6.7B-active MoE (512 experts, top-10 + shared expert), GDP
    # linear-attention hybrid + 8 sparse-attention blocks, MTP head: the fork's
    # second tiered model (fork launch/Mistral-5-Nano/). Local upstream docs:
    # /home/melody/Projects/rama/launch/Mistral-5-Nano/SERVE.md
    # (deployed source is the rama input pinned in flake.lock, currently a419d12).
    # Only the ~5 GiB dense Q8_0 part needs the card next to the KV + expert slots;
    # the ~45 GiB of MXFP4 experts stream from the NVMe.
    # The fork's launcher ships WITHOUT the moe-opt effort table (no
    # MOE_EFFORT_BUDGETS, no -n, no MOE_THINK_ANSWER): thinking is the chat
    # template's own (efforts low|high|max; card default high, serve.sh starts
    # the server at low via EFFORT and passes reasoning_effort as a
    # chat-template kwarg), so this spec owns the window numbers
    # (checkServeSh only compares what the serve.sh declares). The current
    # a419d12 launcher is fully self-contained: MTP drafts run inside the main
    # graph (MOE_MTP_GRAPH, the q8_0 file attached as a MOE_MTP_SIDECAR at
    # load; only the MTP_GRAPH=0 fallback loads it separately, and DYN_FIT_MB
    # counts it there), and it ships its own prompt cache (-cram 2048) and
    # context checkpoints (--ctx-checkpoints 8). presets.nix appends
    # --spec-draft-n-max 1: same value as serve.sh's MTP_N default here, so
    # the fork's "specified multiple times" warning is harmless. The DFlash
    # variant below appends --spec-draft-n-max 4 after that default (and sets
    # DFLASH_N=4), so the later flag wins; raise MTP_N/DFLASH_N only with a
    # corresponding later draft-count override.
    # ctx: native 1M (nemochonk.context_length = 1048576 in the GGUF); the
    # fork ships 32768 and tests 65536; presets.nix injects its own -c so the
    # spec owns the window (serve.sh's CTX only governs standalone runs).
    # LEVEL=2 makes this the pay-as-you-go window SERVE.md describes:
    # MOE_KV_LEND (CUDA VMM — GPU-side virtual reservation, NOT host RAM,
    # see the Flash-Next SERVE.md "Not CPU-mapped" note) backs the q8_0 KV
    # only as the session fills it and lends the unused tail to the expert
    # arena — a big -c costs nothing until a session actually uses it. Only
    # the 8 sparse-attention layers carry KV. The older eager-KV measurement
    # was ~6 KiB/token at -c 131072 (612 + 153 MiB CUDA0); current serve.sh
    # also enables KV lending at LEVEL=1, so that is not a fallback baseline.
    # A session FULL to 262144 was estimated at ~1.7 GiB of arena — survivable.
    # 262144 is the pick,
    # matching the Flash-Next family: 1M would eat ~7 GiB and starve the
    # arena into a decode collapse the moment a session really grew that
    # big, and would hang OpenCode's native-compaction backstop (compaction
    # fires at limit.input = ctx - answer = 253952 here) an hour of cold
    # re-prefill out of reach. CRAM_MB=2048 covers a full 262k session in
    # the prompt cache anyway. Vision uses the official Pixtral Q8_0
    # projector below. The fork's Mistral launcher has no MMPROJ block, so
    # the spec passes --mmproj explicitly and keeps it on CPU: the card is
    # reserved for dense weights, KV and expert slots.
    # Provisioned 2026-12-22 (UD-Q4_K_XL shards + mtp q8_0 sidecar in
    # /var/lib/llm-models/mistral-5-nano) and packed 2026-12-23 into the
    # .rama pool the LEVEL=2 path wants (SERVE.md "Pool file"):
    # llama-gguf-split --merge on the shards, rama.py write + verify,
    # rama.py sidecar for the MTP pool file (its experts join the same host
    # pool), merged GGUF removed after packing. serve.sh prefers the .rama
    # and falls back to the shards if it is missing. Direct-select only, no
    # "moe" tag, same precedent as Qwen4-35B-A3B-Tiered. To re-provision:
    #   hf download unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF \
    #     --include 'UD-Q4_K_XL/*' --include mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf \
    #     --local-dir /var/lib/llm-models/mistral-5-nano
    #   hf download ggml-org/NemoChonk-Nano-95B-A7B-Preview-GGUF \
    #     --include mmproj-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf \
    #     --local-dir /var/lib/llm-models/mistral-5-nano
    #   cd /var/lib/llm-models/mistral-5-nano && mv UD-Q4_K_XL/* . && rmdir UD-Q4_K_XL
    # The provisioned UD-Q4_K_XL pair + MTP sidecar is the set named first in
    # SERVE.md. Current docs also allow pool files from smaller quants;
    # lmstudio-community's MXFP4_MOE pair works with in-file MTP (no sidecar).
    # serve.sh searches .rama, UD-Q4_K_XL, MXFP4_MOE, then smaller GGUFs; the
    # files below wire the provisioned set, with .rama preferred when present.
    "Mistral-5-Nano-Tiered" = tieredModel {
      name = "RAMA Mistral 5 Nano (NemoChonk 95B tiered)";
      quant = "UD-Q4_K_XL (unsloth, MXFP4 experts)";
      tags = [ "mistral" ];
      forkDir = "Mistral-5-Nano";
      cpus = "0-15";
      # serve.sh has no MMPROJ block; pass the projector explicitly. CPU
      # placement keeps the 1.8 GiB Q8_0 vision tower out of the tiered
      # runtime's dense/KV/expert VRAM budget.
      image = true;
      args = [
        "--mmproj /var/lib/llm-models/mistral-5-nano/mmproj-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf"
        "--no-mmproj-offload"
        "--image-max-tokens 2048"
      ];
      env = {
        # Why LEVEL=2 + RING (measured 2026-12-23 at LEVEL=1, cold): prefill
        # 15.1 t/s then 4.9 t/s — this box's 31 GiB RAM can never hold the
        # ~49 GiB of experts, so prefill is permanent NVMe streaming and the
        # 64-slot pool just thrashes it; clients timed out mid-prefill and
        # llama-swap SIGKILLed the stuck batch (looked like a hang, was not
        # one — see memory/environment notes). Keep the current a419d12
        # defaults: with .rama + LEVEL=2 + RING=1, serve.sh enables direct
        # stores, MOE_KV_LEND, MOE_DYN_ARENA, MOE_RING_DIRECT, MOE_MIDPASS and
        # PREDICT. SERVE.md marks the newest CUDA paths as untested; use its
        # troubleshooting switches if needed rather than treating LEVEL=1 as
        # an old-behavior fallback (it also enables KV lending and buffers).
        # With .rama, RING starts at 1792 new tokens and uses RING_UB=8192.
        # Level 2 with .rama also passes -ub 1024 and sets MOE_POOL_DLS_TRANSIT=1.
        # The presets baseline's 16 GiB MOE_POOL_PIN_MB deliberately overrides
        # serve.sh's 8192 default: a private, non-reclaimable expert cache is
        # exactly what survives this box's page-cache roulette.
        LEVEL = "2";
        RING = "1";

        # i think this setrting is Not applicable to this model

        # The ring streams each layer's experts; this var splits how much of
        # that stream reads through the page cache (the first G GiB of
        # CPU-tier weights; MOE_RING_CACHE_READ=1, resident-or-O_DIRECT
        # fallback) vs pure O_DIRECT. The fork ships 64 — i.e. cache
        # everything — which on this box just fills the reclaimable page
        # cache against the 16 GiB pin, the prompt cache and the checkpoints
        # (reclaim churn, no speed win: NVMe is the floor). 22 is the value
        # that survived the 14/22/26 scan on the Flash-Next spec (26
        # "risks RAM pressure on 31 GB", 14 no worse); same box, same reason.
        #
        MOE_PREFILL_RING_CACHE_GB = 22; # TODO: 22 if headless, like less than that for igpu/other modes yeesh it slams da swap
        DYN_FIT_MB = 256;
        THREADS = 16;

        PREDICT = "1";
        MOE_DYN_PRED = "1";
        MOE_DYN_PRED_POOL = "1";

        MOE_POOL_PIN_MB = 16 * 1024;

        CRAM_MB = 4 * 1024;
        CTX_CKPT = 3;
        MOE_COMPACT_THINKING = "1";
      };
      ctx = 262144;
      maxOutput = 65536;
      # no server-side thinking budgets (see above): OpenCode's prompt room is
      # just ctx minus the answer reserve
      effortCaps = { };
      maxPct = 0;
      answer = 8192;
      effort = "low";
      efforts = [
        "low"
        "high"
        "max"
      ];
      # keys = the names serve.sh opens under models/Mistral-5-Nano/ (its MODEL
      # search list + MTP_FILE); the -00002 shards exist so the GGUF loader
      # finds its sibling next to the opened -00001. With .rama, MTP_GRAPH=1
      # prefers the .pool.gguf sidecar; MTP_GRAPH=0 needs the plain sidecar.
      # MTP is dropped with a warning if the required sidecar is absent.
      # ALL .rama parts must be next to the header (symlinked in place here):
      # llama-rama.cpp scans the header's directory for the vocab/dense/moe
      # files by their sha256 identifiers — a header alone fails to load
      # ("rama header files.vocab: no vocab file with sha256 ...").
      files = {
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview.rama" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview.rama";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview.vocab.rama" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview.vocab.rama";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview.dense.rama" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview.dense.rama";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview.moe.rama" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview.moe.rama";
        "Mistral-5-Nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.pool.gguf" =
          "/var/lib/llm-models/mistral-5-nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.pool.gguf";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00001-of-00002.gguf" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00001-of-00002.gguf";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00002-of-00002.gguf" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00002-of-00002.gguf";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-MXFP4_MOE-00001-of-00002.gguf" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-MXFP4_MOE-00001-of-00002.gguf";
        "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-MXFP4_MOE-00002-of-00002.gguf" =
          "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-MXFP4_MOE-00002-of-00002.gguf";
        "Mistral-5-Nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf" =
          "/var/lib/llm-models/mistral-5-nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf";
      };
    };

    # Optional DFlash2 draft variant. Reuse the MTP spec, but append 4 after
    # the preset's --spec-draft-n-max 1 so the later flag wins. DFLASH_FILE is
    # absolute because serve.sh checks it before its own model-dir setup.
    # GGUF source: nxtlvltech/NemoChonk-Nano-95B-A7B-B-Line-DBlaze-V2,
    # gguf-v2-step4000/nemochonk-dblaze2-v2-step4000-q8_0.gguf; SHA256SUMS verified.
    # The inherited -ub 1024 gives the draft a 480 MiB layer-input buffer;
    # together with its weights and KV that left too little room for the
    # allocator's 256 MiB CUDA pool pre-grow. Reserve 2 GiB for the draft.
    # Enable full predicted admissions/uploads as well as pool prefetch.
    "Mistral-5-Nano-Tiered-DFlash" = Mistral-5-Nano-Tiered // {
      name = "RAMA Mistral 5 Nano (NemoChonk 95B tiered, DFlash 2)";
      quant = "UD-Q4_K_XL + DFlash2 Q8_0";
      tags = [
        "mistral"
        "dflash"
      ];
      mtp = null;
      args = Mistral-5-Nano-Tiered.args ++ [ "--spec-draft-n-max 4" ];
      env = Mistral-5-Nano-Tiered.env // {
        DFLASH_FILE = "/var/lib/llm-models/mistral-5-nano/nemochonk-dblaze2-v2-step4000-q8_0.gguf";
        DFLASH_N = "1";
        DYN_FIT_MB = "2048";
        PREDICT = "1";
        MOE_DYN_PRED = "1";
        MOE_DYN_PRED_POOL = "1";
      };
    };
  };
}
