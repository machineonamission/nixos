# modules/llm/models

What the model entries can't say in a short comment. Spec fields are documented in
`presets.nix`, selectors in `profiles.nix`.

## Tiered models (`rama/`)

These run the `serve.sh` of the ruriww llama.cpp fork (flake input `rama`, checkout in
`~/Projects/rama`). The launcher owns the flags and `MOE_*` knobs; read its `SERVE.md`
before changing any. The specs only add what differs here.

- Launcher settings go in `env`, flags in `args`. How `env` gets in: `tieredServe` in
  `../llama-swap/helpers.nix`.
- `ctx`, `effortCaps`, `maxOutput` and so on repeat the launcher's numbers, since the
  tablet builds its OpenCode config without the private fork. `checkServeSh` compares
  them at build time and prints the right values when they differ.
- One sequence only (`-np 1`). Parallel sessions take turns through the KV twins and the
  host prompt cache.
- A large `ctx` is free until it fills: the KV cache takes VRAM from the expert slots as
  it grows. Mistral ~6 KiB per token (1M = ~6 GiB), Flash-Next ~14 KiB (262k = ~3.5 GiB).
- An 8 GiB expert pool is locked in RAM. Specs with `modePin` use the boot mode's
  `meldesktop.llm.expertPinMiB` (`modules/modes/specialisations.nix`): 16 GiB in headless,
  8 elsewhere, since igpu already idles at ~16 of 32 GiB. llama-swap.service has
  LimitMEMLOCK=infinity; a user shell has 8 MiB, so a run by hand prints "mlock failed"
  and works anyway.
- `maxOutput` must be the launcher's `-n`. Without one OpenCode asks for 32000 tokens,
  less than `xhigh` needs, and the fork answers 400.
- `MOE_PREFILL_RING_CACHE_GB` does nothing with a `.rama` model.

After a bump (`nix flake update rama`), read the changes to `launch/*/SERVE.md` and
`serve.sh`. A renamed knob is silently ignored.

### Mistral 5 Nano

Files in `/var/lib/llm-models/mistral-5-nano`, from there:

```bash
N=NemoChonk-Nano-95B-A7B-Preview; R=~/Projects/rama/tools/rama/rama.py
hf download unsloth/$N-GGUF --include 'UD-Q4_K_XL/*' --include "mtp-$N-Q8_0.gguf" --local-dir .
hf download ggml-org/$N-GGUF --include "mmproj-$N-Q8_0.gguf" --local-dir .
llama-gguf-split --merge $N-UD-Q4_K_XL-00001-of-00002.gguf $N-UD-Q4_K_XL.gguf
python3 $R write  $N-UD-Q4_K_XL.gguf $N.rama     # needs numpy and pyyaml
python3 $R verify $N-UD-Q4_K_XL.gguf $N.rama     # then the merged GGUF can go
python3 $R sidecar mtp-$N-Q8_0.gguf mtp-$N-Q8_0.pool.gguf
# the Q4 set by columns, which is what the Q4 entries use (rama.py from 2027 or later)
mkdir cols; for f in $N.rama mtp-$N-Q8_0.pool.gguf; do python3 $R cols $f cols/$f; done
```

- **Usage header.** `rama.py write` doesn't know which experts are used most. The
  `.rama` headers in ruriww/llama.cpp issue 1 (comment 8221925910) do, and lock those in
  RAM at startup. They replace only the small `.rama` file, and only for the same model
  files (compare the `sha256:` lines). It works when the log says `preloading 2560
  experts of the header's pin order`. Ours are installed, the old ones are `*.rama.old`.
- **Q4** (unsloth UD-Q4_K_XL): the experts are the original MXFP4 weights, 44.6 GiB.
- **GSQ** (ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF, IQ3_S): lossy experts, 33.4 GiB, so more of them
  fit in RAM. One file, packed with `rama.py write` directly. Uses the same MTP sidecar.
- **DFlash** (nxtlvltech/NemoChonk-Nano-95B-A7B-B-Line-DBlaze-V2, `gguf-v2-step4000/`):
  the draft takes 1.7 GiB of VRAM, hence `DYN_FIT_MB`.
- **`BOOST`** favours experts already on the GPU, which changes the output. Upstream
  measured on thinking text: 1 = KL 0.003 and 66 t/s, 1.25 = 0.012 and 76, 1.5 = 0.019
  and 82. Every variant here turns it off, except `-Base`, which leaves the launcher's
  default (1.5) alone.
- **`THREADS` and `MTP_N`** stay at the launcher's 8 and 1, on CPUs 0-15. Boost off
  (2026-12-30, decode t/s, noise ~4 %): 95. 16 threads on 0-15 gave 76, because nothing is
  left for the disk and upload threads; with two draft tokens and 8 GiB locked, 64. E-cores
  and more locked RAM gained nothing: the CPU experts are already close to the RAM's speed.
- **`MOE_DYN_PRED=2`** (`envNoDma`, so not in headless): with 1, 11 uploads per call found
  no free slot. `MOE_DYN_PRED_PICK_US=130` is the measured time per CPU expert; at the
  default of 68 the upload window closed before the predictions arrived.
- **Headless** locks 16 GiB, uploads by DMA and leaves `MOE_DYN_PRED` off (2027-01-01, Q4,
  boost off, 3 rounds): ~5 % less time per token and 18-36 % less for prompts than with
  the other modes' settings. GSQ and DFlash, two starts each: 13k prompts 12 % and 28 %
  faster, ~500-token prompts 2-3 times as fast, decode level or slightly faster. Not
  measured: which of the three does it, and `MOE_DYN_PRED` together with DMA.
- **Q4 files and prompt settings** (2027-01-01, headless, boost off, 99 server starts on
  rama 7852aeb3c and d252a1612, full report `~/tune-1231/col2/REPLY.md`):
  - `cols/` (`MXFP4_COL`) takes 6-8 % less time per token than the original order. The
    newer `MXFP4_COL2` gains nothing on this CPU.
  - `GGML_CUDA_MMQ_PREC=q8`: ~10 % less time for prompts from 13k tokens on. The native FP4
    path turns off `MOE_MMQ_BUCKETS`. `cols/` without it makes long prompts 3-5 % slower.
  - `UB=1792`: 26 % less time for a 1500-token prompt. It is upstream's default, but the
    launcher looks for `libllama.so` beside the binary, and Nix puts it in `../lib`.
  - `MOE_DL_STORE_MIN`: 512 (upstream's default) takes 10 % longer than 128 for a 300-token
    prompt with DMA uploads. Not measured without DMA.
  - Not measured with GSQ, which therefore keeps the launcher's values.
- Prompts past ~160k tokens failed with "Compute error" before fork commit 13e1ac29f.

### Flash-Next

Files in `/var/lib/llm-models/flash-next`, all written by the fork's
`launch/Qwen3.8-Flash-Next/make-pool-file.sh`. Run it again after a bump: it keeps what
exists and adds what is new. The vision file is `mmproj-F16.gguf` from
unsloth/Qwen3.8-Flash-Next-GGUF, the abliteration adapter comes from
mrfakename/Qwen3.8-Flash-Next-abliterated-GGUF.

- `flash-next-mtp.pool.gguf` puts the draft head's experts in the same RAM pool as the
  model's. Upstream measured +4.5 % decode.
- Threads and locked RAM (2026-12-30, headless, boost off, 4 rounds, decode t/s, noise
  ~3 %): `-t 8` on CPUs 0-15 103 with 8 GiB locked and 108 with 16; `-t 16` on all CPUs
  with `MOE_FUSED_DN_ROWS=64` and 16 GiB 114. Never fill the CPU list with threads: 16 on
  0-15 gave 63. Binding threads to cores made prompts 30 % slower. No gain: 20 GiB.
  Worse: one draft token. Full report: `~/tune-1231/REPORT.md`.
- `MOE_DYN_DMA=1` (2026-12-31, headless, 16 GiB locked, 4 rounds, decode t/s without and
  with it): 92 and 111 in the first answer after a 13k prompt, 102 and 110 after a later
  long prompt, no clear difference in short follow-ups. The CPU writes into VRAM at only
  ~11 GB/s here whatever the copy routine, DMA does 50. It registers the locked RAM with
  the driver at start, which once hung upstream's machine for 8 minutes; over 130 clean
  starts here. On in headless only, through `meldesktop.llm.expertDma` (specs with `modePin`).
- No clear gain on top of `MOE_DYN_DMA=1` (2026-12-31 and 2027-01-01, 4 rounds each):
  `MOE_DYN_STAGE=1`, `MOE_DYN_DMA_GATE=0`, `MOE_DYN_NAP_US=auto`, `MOE_DYN_SAMECALL`
  (at best ~2 %, with `MOE_DYN_SAMECALL_US=40`), 20 GiB locked.
- RAM for experts matters more than these switches: ~2.8 % less time per token per GiB. When
  RAM runs short, the pool lowers its limit and hardly raises it again, so a server that
  got slow after other heavy work may need a restart.
- Boost 2.0 (2026-11-27, before several fork updates): 96-100 t/s against ~90, for 16 %
  more KL divergence on code. Not worth it.
- The launcher sets no tool-call grammar, so calls are free-form XML, with booleans often
  as `True`. If a model repeats a failing call, replay the session with `logprobs: true`
  to see the raw text; the parser may be at fault.

### Qwen4

Files in `/var/lib/llm-models/qwen4`, from IsValorum/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-GGUF.
`build_runner_model.py` there is the fork's `to_runner_layout.py` plus merging the MTP
sidecar (needs numpy, pyyaml and `PYTHONPATH=~/Projects/rama/gguf-py`):

```bash
python3 build_runner_model.py <shard 1> <mtp sidecar> <run.gguf>
```

No vision: `serve.sh` wants an F16 mmproj and the repo only has an untested Q8_0.

## Voice

The `jarvis` selector must never unload or cold-start a coder.

- `fit` takes the target with the lowest summed `evict_cost`, then the fewest unloads,
  then ready before starting before cold, then list order. With `no_evict` a request
  that would need an unload gets a 429.
- GPU free: the GPU model, ~6.5 s for the first turn and ~0.4 s after. Coder loaded: the
  CPU model, 2-5 s per turn.
- A loaded CPU model wins ties over a cold GPU one, so voice stays on the CPU until its
  ttl runs out (10 idle minutes).
- The tiered builds only win when already loaded. A voice turn then waits for a running
  generation.
- Thinking is off on the server (`-rea off`), as Home Assistant asks for it. The tiered
  builds do think, up to 1000 tokens at effort `low`.
- `ctx` is 32768 because HA's prompt, entity index and history overflowed 16k.

Results of the eval in `~/Projects/home-assistant-server/voice/` (2026-11-27):

| Device | Model | Passed | s per turn | VRAM |
| --- | --- | --- | --- | --- |
| GPU | gemma-4-12b | 71 of 75 | 0.42 | 7.9 GB |
| GPU | gemma-4-26B-A4B | 69 of 75 | 0.35 | 12 GB |
| GPU | Qwen3.5-4B | 67 of 75 | 0.24 | 3.5 GB |
| GPU | LFM2.5-24B-A2B | 41 of 75 | | |
| GPU | Inkling-2-Mini | 21 of 25 | 1.5 | |
| CPU | Qwen3.5-4B Q4_K_M | 15 of 15 | 3.5 | |
| CPU | Qwen3.5-9B | 13 of 15 | | |
| CPU | gemma-4-E4B | 8 of 15 | | |

The GPU and CPU rows used different test sets. Thinking made every model worse. The iGPU
is slower than the CPU (prompt 48 vs 143 t/s, output 4.6 vs 11). `ngram-mod` drafting is
~5 % faster and lossless; a 0.8B draft model was slower.

## Audio input

- Many omni repos ship a vision-only mmproj. Check for `clip.has_audio_encoder` in the
  GGUF header, and take one from another repo with `mmprojUrl` if needed.
- MMAU (sound, music, speech): Qwen3-Omni 77.5, Nemotron Omni 74.6. VoiceBench: Nemotron
  89.4, Qwen3-Omni 88.8.
- Not usable here: Qwen3.5-Omni (API only), MiMo-V2.5 (310B), Step-Audio-R1 (no
  llama.cpp support).
