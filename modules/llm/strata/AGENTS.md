# modules/llm/strata

[Strata](https://github.com/Niko1221/Strata) runs Flash-Next with its experts on the
CPU and SSD. `default.nix` packages the engine, its Python server and the launcher
`strata-serve-<id>`. The model specs are in `../models/strata/`.

## Provisioning

The weights are machine data and not in Nix. A model won't load before this is done.

IQ3_XXS:

```bash
git clone https://github.com/Niko1221/Strata && cd Strata
./setup.sh --yes --no-start --family qwen --model IQ3_XXS --data-dir ~/strata-models
```

`setup.py` refuses `/var/lib`, and plain `uv run` fails on PEP 668. Then move
`packs/<size>/` to `/var/lib/llm-models/strata/pack/full` and `models/*/*.gguf` to
`/var/lib/llm-models/strata/models/`. The original GGUF shards are read at runtime
(`--native`, `--ple-gguf`): keep them.

NVFP4: `scripts/provision-nvfp4-strata.sh`. It can't use `--mmap-experts`. Nothing else
here runs these weights: the fork would run the stock GGUF untiered, and vLLM needs
about 133 GB of memory.

## Pitfalls

- `strata-tokenizer-<id>.service` extracts the tokenizer from the GGUF at boot. The
  first run takes about 6 minutes.
- `model_name` in the run-config must be the llama-swap id, or requests fail with
  "model not loaded".
- Strata answers 403 to Host names it doesn't know.
- `CUDA_ERROR_STUB_LIBRARY` means the engine found the CUDA stubs before the driver. Its
  RUNPATH must start with `/run/opengl-driver/lib` and not contain the stubs directory.
- Everything is built with gcc15. nvcc 13.0 rejects the stdenv's gcc16, and CUDA 13.2
  miscompiles for this card.
