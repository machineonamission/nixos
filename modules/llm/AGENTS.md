# modules/llm

- `models/`: THE model list, plain data. Add or change a model or profile only
  here. Each entry becomes a llama-swap model AND an OpenCode model
  `llama-swap/<id>` (with effort variants).
  - `models.nix`: device groups (cpu / vram / igpu) assembled from per-family
    files under the backend folders `llama/` (plain llama.cpp), `rama/` (fork
    serve.sh tiered, + the plain rama-server flashNext slices) and `strata/`.
    Each family file returns `{ <group> = { <id> = spec; }; }`.
  - `profiles.nix`: model sets picked by tag (`match`, `prefer`, `fallback`). See its header.
  - `presets.nix`: shared defaults.
- `llama-swap/`: turns specs into llama-server flags (`helpers.nix`, which also
  builds llama.cpp from the `llama-cpp` input) and pins llama-swap (`package.nix`).
  The web UI's Models grouping is hard-coded by capability class (Chat/Image/
  Audio/Embed/...) — there is no user-defined category field (checked through
  v286/main), so `capabilities` + `metaFor` metadata are the only UI levers;
  `routing.groups` would change swap behavior, not the UI.
- `llama-proxy-cache/`: package for lpcache, the KV-slot-cache proxy. Every
  llama.cpp model has an unlisted `<id>-kv` twin that runs lpcache in front of
  the real server (helpers.nix `kvEntry`); the llama-swap `kvcache` profile
  pins every model+selector ID to its twin and is the startup default
  (`hooks.on_startup.profile`; toggle off at runtime with the web UI Profiles
  page or `curl -X PUT localhost:9930/api/profiles/active -d '{"name":null}'`).
  Slot KV
  files share ONE dir, `meldesktop.llm.slotStore` (move it to a spare SSD by
  overriding the option — the unit has RequiresMountsFor on it). Strata has no
  kv twin (no slot save/restore API).
  - `helpers.nix` `metaFor`: THE single place a spec becomes the `metadata`
    block llama-swap serves under `meta.llamaswap` (reasoning supported/efforts/
    default, input/output limits). Discovery clients (llama-claw,
    opencode-models-discovery) read it; selectors get it from the profile spec
    (llama-swap renders no capabilities for selectors, so it is their only
    context-window channel). Never hand-write per-model metadata.
  - `kind = "strata"`: the Strata engine (flake input `strata`, packaged in
    `../strata/`) behind Strata's own Python server — a llama-swap `cmd`
    profile, llama-server-shaped API. Its tokenizer is extracted at
    BOOT (`strata-tokenizer-<id>.service`), not build time (the GGUF is
    machine data, see the unit's comment). Needs a downloaded pack before it
    can load (setup.py, see models.nix entry comment).
- `opencode/`: the generated OpenCode config. Has its own AGENTS.md.

Per-mode settings (`meldesktop.llm.fitTarget`, `meldesktop.llm.ttl`,
`meldesktop.llm.titleDevice`) live in `modules/modes/specialisations.nix`. A
model's `fitt` overrides the mode's.

The main coder is `Qwen3.8-Flash-Next-Tiered`: a llama.cpp fork run through
its own `serve.sh`. Tune it per model in models.nix with `env` (MOE_* vars),
`args` (extra flags), `cpus`. It needs `-np 1` (one sequence).

`jarvis` is the Home Assistant selector. It must never load or evict a coder.

Check what a profile resolves to:
`nix eval .#nixosConfigurations.MelDesktop3.config.specialisation.saver.configuration.services.llama-swap.settings.selectors.<id>.targets`

Benchmarks, tuning history and the reasons behind each setting are in the
root CLAUDE.md (grep for the model or setting name).
