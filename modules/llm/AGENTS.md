# modules/llm

Local LLM serving (llama-swap) and the OpenCode config that uses it. Code comments
stay short; background, measurements and pitfalls belong in the `AGENTS.md` next to
the code.

- `models/`: the model list, plain data. Add or change a model or profile only here.
  Each entry becomes a llama-swap model and an OpenCode model `llama-swap/<id>`.
  Own AGENTS.md (voice, audio, tiered models).
  - `presets.nix`: constructors with the shared defaults; documents every spec field.
  - `models.nix`: collects the family files under `llama/` (stock llama.cpp), `rama/`
    (the ruriww fork) and `strata/`.
  - `profiles.nix`: selectors, sets of models picked by tag.
- `llama-swap/`: turns specs into server commands (`helpers.nix`) and settings
  (`default.nix`), and pins llama-swap (`package.nix`). Open items: `TODO.md`.
- `llama-proxy-cache/`: package for lpcache, see "KV twins".
- `strata/`: package and launcher for the Strata engine. Own AGENTS.md.
- `opencode/`: the generated OpenCode config. Own AGENTS.md.

## Settings that differ per boot mode

`meldesktop.llm.{fitTarget,ttl,expertPinMiB,expertDma,titleDevice}` in
`modules/modes/specialisations.nix`.

`fitTarget` is the VRAM left free. Plain llama.cpp models get it as `--fit` headroom,
unless the spec sets `fitt`. The tiered launchers have a margin of their own, meant for
a card nothing else uses, so they add whatever `fitTarget` has above 128 MiB to it.
A coder in `normal` mode therefore has ~1.4 GiB less for experts than in `headless`.

## Discovery metadata

`metaFor` in `llama-swap/helpers.nix` derives the `metadata` block that llama-swap
serves under `meta.llamaswap`. llama-claw (OpenCode) reads it. Never write it by hand.

- `reasoning.efforts`: levels the chat template accepts, `[ ]` = nothing to choose
- `reasoning.default`: `none` = thinking off through `enable_thinking=false`
- `reasoning.supported`: `false` = off on the server whatever the request says
- `input_limit`: OpenCode's compaction point. The spec's `inputLimit`, else ctx minus
  `compactionHeadroomPct`. `opencode/dcp.nix` uses the same rule.
- `max_input_tokens`: repeats the context size for selectors, which llama-swap gives no
  capabilities

The web UI groups models by capability; there is no category field to set (v286).

## KV twins

Each llama.cpp model and selector `X` has an unlisted twin `X-kv`: the same server with
lpcache in front. lpcache saves and restores slot KV caches, so a prompt that starts
like an earlier one skips most of its prefill.

- The `kvcache` profile rewrites every id to its twin. It is on at startup. Off until
  the next start: Profiles page in the web UI, or
  `curl -X PUT localhost:9930/api/profiles/active -d '{"name":null}'`
- Clients keep using the plain ids, and `/v1/models` never lists the twins.
- Selectors need their own twin because a pin rewrites only the requested id, not what
  a selector resolves to.
- The wrapper starts the server on the assigned port + 30000, waits for `/health`, then
  starts lpcache on the assigned port. If either dies, both stop.
- All models share one directory, `meldesktop.llm.slotStore`. File names start with the
  model id. `llama-swap.service` has RequiresMountsFor on it.
- The fork adds its checkpoints to the save files. lpcache never looks inside them.
- Strata has no twin: its server can't save slots.

## Checks

```bash
# what a selector resolves to
nix eval .#nixosConfigurations.MelDesktop3.config.specialisation.saver.configuration.services.llama-swap.settings.selectors.<id>.targets
# a tiered model by hand; needs `ulimit -l` of 8 GiB to lock its expert pool
rama-serve-<id> --port 8099 -c 65536
```

Older benchmarks and tuning history are in the root CLAUDE.md (grep it).
