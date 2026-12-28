# qwen4.nix — Qwen4-35B-A3B on the ruriww fork's tiered runtime (the stock
# llama.cpp variant lives in llama/qwen4.nix).
{ tieredModel }:
let
  qwen4TieredModel =
    args:
    tieredModel (
      {
        forkDir = "Qwen4-35B-A3B";
        ctx = 262144;
        maxOutput = 131072;
        effortCaps = {
          low = 1000;
          medium = 4000;
          high = 12000;
          xhigh = 20000;
        };
        maxPct = 70;
        answer = 12000;
        efforts = [
          "low"
          "medium"
          "high"
          "xhigh"
          "max"
        ];
        cpus = "0-15";
      }
      // args
    );
in
{
  vram = {
    # ---- Qwen4-35B-A3B on the fork's tiered runtime --------------------------
    # Same runtime as the Flash Next tiered coder above, this model's launcher
    # (fork launch/Qwen4-35B-A3B/, SERVE.md there). 35B/3B-active, 12 GiB
    # VAL-APEX-NanoPlus-V3 backbone rewritten into the runner layout (same
    # weights), streamed from NVMe around a VRAM expert cache; the 20B-param
    # n-gram table (shard 2, IQ4_NL, byte-identical across Qwen4 GGUFs) is read
    # on demand via --ple. serve.sh reads the MTP block from the model file, so
    # the VAL-APEX MTP sidecar (blk.40.* + nextn.*, stamped block_count=41 /
    # nextn_predict_layers=1) is merged INTO the run file at build time — the
    # wrapper's model names stay the ones serve.sh hardcodes (UD-Q4_K_XL-run /
    # -00002-of-00002), the sources are the VAL-APEX files below. serve.sh
    # numbers (-n 131072, effort budgets, 12000 answer room) are the Qwen4 family
    # preset's defaults, so checkServeSh passes; the context window comes from that
    # preset's ctx (262144, injected as a trailing -c — serve.sh's own CTX is a
    # standalone fallback), and the template's effort map (medium→high, max→xhigh)
    # keeps the default list.
    # No cacheRamMiB (unlike Flash Next): serve.sh streams all the expert
    # weights through the page cache on long prompts, so RAM is page-cache fuel,
    # not prompt-parking room; serve.sh's own -cram 2048 stays.
    # cpus: the P-core pinning that won ~90 t/s on the other tiered model.
    # Images off: the repo's Q8_0 mmproj is untested and serve.sh wants an F16.
    # One-time data step before it can serve (llama-swap loads lazily; the entry
    # is inert until the files exist). Provisioning (done 2026-12-05; script kept
    # at /var/lib/llm-models/qwen4/build_runner_model.py — the fork's
    # to_runner_layout.py plus an MTP-sidecar merge; run under
    # nix-shell -p python3 python3Packages.numpy python3Packages.pyyaml with
    # PYTHONPATH=<fork>/gguf-py on the PATH, not clobbering it):
    #   hf download IsValorum/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-GGUF
    #   build_runner_model.py <shard1> <mtp sidecar> Qwen4-...-run.gguf
    #   shard 2 moved to this folder as -00002-of-00002.gguf (serve.sh's PLE)
    "Qwen4-35B-A3B-Tiered" = qwen4TieredModel {
      name = "RAMA TIERED Qwen4 35B A3B FORK";
      quant = "VAL-APEX-NanoPlus-V3 (IsValorum, runner layout, MTP merged)";
      # no "moe" tag: stays out of the `moe` selector's warm list until it has
      # actually been run; still selectable directly as llama-swap/<id>
      tags = [ "qwen4" ];
      files = {
        # keys = the names serve.sh hardcodes under models/; sources = the
        # VAL-APEX files (wrapper symlink hides the naming difference)
        "Qwen4-35B-A3B-UD-Q4_K_XL-run.gguf" =
          "/var/lib/llm-models/qwen4/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-run.gguf";
        "Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf" =
          "/var/lib/llm-models/qwen4/Qwen4-35B-A3B-VAL-APEX-NanoPlus-V3-00002-of-00002.gguf";
      };
    };
  };
}
