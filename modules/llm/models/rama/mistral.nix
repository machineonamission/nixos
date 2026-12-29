# mistral.nix — Mistral 5 Nano (NemoChonk-Nano-95B-A7B) on the ruriww fork's
# tiered runtime, plus its DFlash2 draft variant.
{ tieredModel }:
let
  # NemoChonk's serve.sh has no server-side effort table or -n cap. Its
  # chat template owns low/high/max reasoning, so keep those defaults here.
  nemochonkModel =
    args:
    tieredModel (
      {
        forkDir = "Mistral-5-Nano";
        ctx = 256000;
        maxOutput = 65536;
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
      }
      // args
    );

  baseArgs = {
    # ---- Mistral 5 Nano (NemoChonk-Nano-95B-A7B-Preview) ---------------------
    # 95.2B / 6.7B-active MoE (512 experts, top-10 + shared expert), GDP
    # linear-attention hybrid + 8 sparse-attention blocks, MTP head: the fork's
    # second tiered model (fork launch/Mistral-5-Nano/). Local upstream docs:
    # /home/melody/Projects/rama/launch/Mistral-5-Nano/SERVE.md
    # (deployed source is the rama input pinned in flake.lock, f859a578.
    # Tool-call grammar off by default, DFlash drafts default 2, and
    # mid-batch checkpoints keep the draft context in step - the
    # "inconsistent sequence positions" failure of the DFlash variant.
    # f859a578 also adds per-layer slot caps, ring layer sweeping and the
    # newer uploader/prediction rule; see SERVE.md).
    # Only the ~5 GiB dense Q8_0 part needs the card next to the KV + expert slots;
    # the ~45 GiB of MXFP4 experts stream from the NVMe.
    # The fork's launcher ships WITHOUT the moe-opt effort table (no
    # MOE_EFFORT_BUDGETS, no -n, no MOE_THINK_ANSWER): thinking is the chat
    # template's own (efforts low|high|max; serve.sh starts the server at low
    # via EFFORT and passes reasoning_effort as a chat-template kwarg), so the
    # NemoChonk family preset owns the OpenCode window numbers. checkServeSh
    # only compares what serve.sh actually declares.
    # The launcher is fully self-contained: MTP drafts run inside the main
    # graph (MOE_MTP_GRAPH, the q8_0 file attached as a MOE_MTP_SIDECAR at
    # load; only the MTP_GRAPH=0 fallback loads it separately, and DYN_FIT_MB
    # counts it there), and it ships its own prompt cache (-cram 2048) and
    # context checkpoints (--ctx-checkpoints 8). Since the 2026-12-26 bump
    # (f934367) the launcher also exports MOE_TOOL_GRAMMAR=0 (tool calls
    # written without a grammar) and defaults DFLASH_N to 2. The tiered
    # profile appends no draft-count flags: serve.sh's MTP_N/DFLASH_N own the
    # draft depth (the profile's trailing args are only -c, port, logFlags and
    # the spec's own `args`).
    # ctx: native 1M (nemochonk.context_length = 1048576 in the GGUF); the
    # fork ships 32768 and tests 65536. The default profile uses 256000; the
    # separate Highctx variant requests 1048576. The tiered profile injects
    # its own -c, so serve.sh's CTX only governs standalone runs.
    # LEVEL=2 makes this the pay-as-you-go window SERVE.md describes:
    # MOE_KV_LEND (CUDA VMM — GPU-side virtual reservation, NOT host RAM)
    # backs the q8_0 KV only as the session fills it and lends the unused tail
    # to the expert arena. Only the 8 sparse-attention layers carry KV. A full
    # 262144-token session was estimated at ~1.7 GiB of arena; the 1M variant
    # would need roughly 7 GiB and needs VRAM testing before being treated as
    # a safe default. Vision uses the official Pixtral Q8_0 projector below.
    # The fork's Mistral launcher has no MMPROJ block, so the spec passes
    # --mmproj explicitly and keeps it on CPU: the card is reserved for dense
    # weights, KV and expert slots.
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

    name = "RAMA NemoChonk (unsloth Q4)";
    quant = "UD-Q4_K_XL (unsloth, MXFP4 experts)";
    tags = [ "mistral" ];
    # serve.sh has no MMPROJ block; pass the projector explicitly. CPU
    # placement keeps the 1.8 GiB Q8_0 vision tower out of the tiered
    # runtime's dense/KV/expert VRAM budget.
    image = true;
    args = [
      "--mmproj /var/lib/llm-models/mistral-5-nano/mmproj-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf"
      # "--no-mmproj-offload"  hopefully fixed????
      "--image-min-tokens 2048"
    ];
    env = {
      LEVEL = "2";
      RING = "1";

      # Upstream derives per-layer MOE_DYN_CAPS on this 16 GiB card. Keep
      # SWEEP explicit; serve.sh disables it for DFlash/separate drafts.
      SWEEP = "1";

      # Of the ring's cyclic prefill reads, the first G GB go through the
      # page cache, the rest O_DIRECT (llama-moe-ring.cpp). G must be about
      # the RAM left for the page cache: this model streams ~45 GiB of
      # experts, and a G larger than what can stay resident means every
      # prompt pass evicts the hot set again. serve.sh's default of 64 does
      # exactly that on 32 GiB of RAM (q38fn's SERVE.md: "lower with 16-24
      # GB, higher with 64 GB or more"). 16 leaves room for the pool's 8 GiB
      # pinned area (MOE_POOL_PIN_MB default), -cram 2048, the checkpoints,
      # and the rest of the server and desktop.
      MOE_PREFILL_RING_CACHE_GB = 16;

      # Predicted GPU uploads. serve.sh (LEVEL>=1 and PREDICT=1, both on by
      # default) sets the whole prediction surface EXCEPT MOE_DYN_PRED, which
      # llama-moe-dyn.cpp leaves at 0: out of the box this model only does the
      # pool's one-layer-early disk reads, and every disk miss pays its upload
      # inside the layer boundary. Journal evidence from the deployed runs
      # (MOE_DYN_PRED=0 lines, 2026-12-28):
      #   * the pool side works: 7.7 -> 10.7 pool reads started per call, 83-88 %
      #     of them used by their call - the early start pays for itself
      #   * "not in RAM 3.11/call" are the true disk misses, and
      #     "uploads 0.00/call" says none of them got a head start on the card
      #   * "past the window 15-47/call": candidates whose upload window had
      #     already closed when the pass got its ids - ids land 315-443 us after
      #     the op starts and the default budget is 68 us per CPU item
      #   * "the layer had started" 30-58k of ~724k ops (~8 %): passes whose
      #     answer arrived after their layer began routing
      PREDICT = "1";
      # Free slots kept per predicted layer. 2 because the 2026-12-25 run with
      # MOE_DYN_PRED=1 logged "no free slot 11.45/call" above "past the window
      # 4.97/call": with one slot held per layer the slots, not the window,
      # capped uploads. 2 holds ~92 MiB of the arena across the 28 MoE layers (a
      # slot is 3.3 MiB); MOE_DYN_FIT leaves the arena holding ~11 GiB of slots,
      # so this is noise.
      MOE_DYN_PRED = 2;
      # Upload window = PICK_US x layer L's CPU items - time since the op started
      # + POST_US, and uploads = window / UP_US (llama-moe-spec.h). Measured on
      # this box: ~654 us of CPU read-wait per fused op at ~4.9 items (~133
      # us/item), ids read 315-443 us after op start - with the 68 us default the
      # window was dead before the ids arrived ("no window left" 95258 of 217365
      # posted ops). 130 matches the measured cost. After the next run check
      # "no window left", "late (the CPU computed them)" and "the layer had
      # started" - the last grows if the window outlives the CPU phase.
      MOE_DYN_PRED_PICK_US = 130;

      # DYN_FIT_MB = 256;
      THREADS = 16;

      # CRAM_MB = 4 * 1024;
      # CTX_CKPT = 3;
      # not sure if these fix things or not lolsies
      MOE_THINK_CHAIN_OPENAI = 1;
      MOE_COMPACT_THINKING = "1";
      MTP_N = 2;
    };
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

  # Upstream's UD-Q4_K_XL measurements favor 1.25 as the conservative
  # boost: it changes routing, so the other variants keep BOOST=1.
  q4BoostArgs = baseArgs // {
    env = baseArgs.env // {
      BOOST = "1.25";
    };
  };

  # ---- GSQ-RCO IQ3_S variant (ISTA-DASLab) ---------------------------------
  # The community non-uniform quant: RCO assigns one of the standard ggml
  # types to every one of the 273 big tensors under a 3.25 bpw budget
  # (experts land on IQ3_XXS/IQ3_S/IQ2_S per sensitivity, dense Q8_0, output
  # Q4_K, embeddings BF16 -> RAM); GSQ learned the scalar grids. Same nemochonk
  # arch, so serve.sh is reused untouched; the pool file is the point (SERVE.md
  # "Pool file": smaller quants work as pool files, and this file carries no
  # MTP head, so rama.py packs it directly).
  # WHY a second quant at all: the 33.4 GiB routed-expert set vs the Q4's
  # 44.6 GiB - the only Nemochonk file whose stream size matches this box's
  # usable page cache (32 GiB RAM - 8 GiB pinned pool - server/desktop), so
  # far more of the hot set survives between decode passes (O_DIRECT misses
  # and ring re-reads go down). The trade is real: IQ3_S is a LOSSY
  # requantization of the native MXFP4 experts, unlike UD-Q4_K_XL whose
  # experts are bit-exact (unsloth KLD 0.0016 vs ISTA's own benchmark bars,
  # which still put IQ3_S close to the full model on AIME25/LCB/Terminal-Bench).
  # GGUF: ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF, single
  # shard, 39,965,122,144 B, sha256 39f1a2f2c07d827973a198e65a7ede995d5e137cf
  # 6562e0012c11c0c21276409 (matches the pin in Strata's nemochonk_family.py;
  # both verified 2026-12-26). Packed 2026-12-26 with rama.py write + verify.
  # The MTP sidecar is the same Q8_0 block as the base profile's (MTP is the
  # model's own head, independent of the main file's quant), and its existing
  # .pool.gguf joins the same runtime pool. The -rco-allocation.txt ships with
  # the repo for reference.
  # serve.sh's MODEL search hits "NemoChonk-Nano-95B-A7B-Preview.rama" first:
  # this derivation's share dir symlinks the GSQ header under exactly that
  # name, and the loader finds its vocab/dense/moe parts by sha256 scan of the
  # header's directory (llama-rama.cpp) - so the GSQ data files keep their own
  # names and nothing collides with the base profile's pack, which lives in a
  # different derivation's share dir.
  gsqArgs = baseArgs // {
    name = "RAMA Nemochonk (GSQ-RCO IQ3_S)";
    quant = "GSQ-RCO-IQ3_S (ISTA-DASLab, per-tensor 3.25 bpw mix)";
    tags = [
      "mistral"
      "gsq"
    ];
    files = {
      "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview.rama" =
        "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.rama";
      "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.vocab.rama" =
        "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.vocab.rama";
      "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.dense.rama" =
        "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.dense.rama";
      "Mistral-5-Nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.moe.rama" =
        "/var/lib/llm-models/mistral-5-nano/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-IQ3_S.moe.rama";
      "Mistral-5-Nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.pool.gguf" =
        "/var/lib/llm-models/mistral-5-nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.pool.gguf";
      "Mistral-5-Nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf" =
        "/var/lib/llm-models/mistral-5-nano/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf";
    };
  };

  highctxArgs = gsqArgs // {
    name = "RAMA NemoChonk (1M ctx)";
    ctx = 1048576;
    maxOutput = 256000;
  };

  # Optional DFlash2 draft variant, reusing the MTP spec: the DFLASH_FILE
  # env var makes serve.sh switch drafts (and force MTP_N=0). DFLASH_FILE is
  # absolute because serve.sh checks it before its own model-dir setup.
  # GGUF source: nxtlvltech/NemoChonk-Nano-95B-A7B-B-Line-DBlaze-V2,
  # gguf-v2-step4000/nemochonk-dblaze2-v2-step4000-q8_0.gguf; SHA256SUMS verified.
  # It inherits the prediction env from baseArgs (MOE_DYN_PRED=2 + PICK_US=130):
  # the 2 slots/layer it holds cost ~92 MiB of the arena, against a 1792 MiB
  # DYN_FIT_MB margin carved before the draft loads. Watch for cuMemCreate OOM
  # in the load log; if it appears, drop MOE_DYN_PRED here before shrinking the
  # margin (the draft's own footprint is ~1.7 GiB, see DYN_FIT_MB below).
  dflashArgs = baseArgs // {
    name = "RAMA NemoChonk (Q4+DFlash2)";
    quant = "UD-Q4_K_XL + DFlash2 Q8_0";
    tags = [
      "mistral"
      "dflash"
    ];
    # resolves to [], cause the env var summons dflash into existance
    # args = baseArgs.args ++ [ "--spec-draft-n-max 4" ];
    env = baseArgs.env // {
      # https://huggingface.co/nxtlvltech/NemoChonk-Nano-95B-A7B-B-Line-DBlaze-V2
      DFLASH_FILE = "/var/lib/llm-models/mistral-5-nano/nemochonk-dblaze2-v2-step4000-q8_0.gguf";
      # 2 since f934367: upstream found 2 drafts faster than 4 (a third and
      # fourth are kept too rarely to pay for the experts they read); the
      # tiered profile appends no --spec-draft-n-max, so serve.sh's
      # "$DFLASH_N" governs. Set explicitly so an upstream default change
      # can't silently move this profile.
      DFLASH_N = 2;
      # The draft loads AFTER the expert arena took everything else, and its
      # real footprint is ~1.7 GiB, NOT serve.sh's weights+512 estimate:
      #   719 weights + 60 SWA KV + 480 layer-input device buffer
      #   (5 extracted layers x n_batch 8192 x 3072 f32; the 8192 is the
      #   RING_UB batch, so RING=1 makes the draft expensive)
      #   + ~25 compute/graph + 256 CUDA pool pre-grow + slack.
      # At margin 1024 it dies after loading: the 480 MiB feature buffer
      # fails (graceful, host copies) but the pool re-grow then hits
      # cuMemCreate OOM and aborts (2026-12-26 log). The margin is carved
      # out of the arena at load and never reclaimed, so don't overshoot
      # either: 2048 idles ~120 expert slots (400 MiB) wasted.
      DYN_FIT_MB = 1792;
      # PREDICT = "1";
      # MOE_DYN_PRED = "1";
      # MOE_DYN_PRED_POOL = "1";
    };
  };
in
{
  vram = {
    "Mistral-5-Nano-Tiered" = nemochonkModel q4BoostArgs;
    "Mistral-5-Nano-Tiered-GSQ" = nemochonkModel gsqArgs;
    # Re-run the preset instead of updating the finished spec: inputLimit and
    # reasoningBudget are derived from ctx/effortCaps and must not stay stale.
    "Nemochonk-Highctx" = nemochonkModel highctxArgs;
    "Mistral-5-Nano-Tiered-DFlash" = nemochonkModel dflashArgs;
  };
}
