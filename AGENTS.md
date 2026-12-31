# NIXOS — NixOS flake for all of Melody's machines

NixOS-unstable flake, one `nixosConfiguration` per machine (`MelDesktop3`,
`MelLaptop5`, `MelServer2`, `MelTab1`). This checkout is for editing and test
builds; /etc/nixos tracks the same GitHub repo and is what gets deployed (MelTab1
deploys straight from ~/nixos). Deploying needs root: only Melody does it.

This repo is PUBLIC: never commit secrets. Encrypted ones (`secrets/*.age`) are
fine; keys are not. See `README.md` (agenix flow, netrc token for private
flake inputs) and `secrets.nix` (add-a-host dance).

## Layout

- `flake.nix`: inputs (ALL must be fetchable from every machine — no `git+file`
  paths, ever) + `mkSystem`/`mkServerSystem` + one `nixosConfigurations.<Host>`
  line per host. A new machine = one host directory + one output line.
- `hosts/desktop/<name>/configuration.nix` and `hosts/server/<name>/configuration.nix`:
  per-host entry points. `hosts/desktop/meldesktop3/hardware-configuration.nix`
  is generated, do not edit. Server disks use `hosts/server/<name>/disk.nix` + disko.
- `modules/`: shared modules, one concern per file, file name says what it is.
  `modules/default.nix` imports the desktop stack; `modules/server/` is the small
  server-only stack. Other hosts import only the files they want.
  - `modes/`: boot modes (see below).
  - `system/`, `hardware/`, `desktop/`, `programs/`, `compat/`
  - `system/secrets.nix` (NixOS agenix) + `system/hm-secrets.nix` (HM agenix).
  - `llm/`: llama-swap, the model list, the OpenCode config. Has its own AGENTS.md.
- `home/`: per-user home-manager. `home/desktop.nix` = apps every graphical host gets
  (MelDesktop3 + MelTab1, so x86_64 AND aarch64), wired in by `modules/desktop/common.nix`.
- `secrets/`, `secrets.nix`: agenix (see README.md).
- `docs/`: reference material (`repo-structure.md` maps every file;
  `multi-host-refactor.md` = this restructure's design notes).
- `scripts/`: `test.sh` (build), `deploy.sh`, `update-opencode.sh` (bump the
  opencode tag + lock + smoke-build), `init-secrets.sh`,
  `ha-llama-swap-auth.sh`.

## Boot modes

Four boot entries, built as specialisations in `modules/modes/specialisations.nix`:
`normal` (default, full desktop), `saver` (desktop on the iGPU to free VRAM),
`igpu` (whole desktop incl. KWin on the iGPU, monitors on the motherboard
outputs, dGPU display engine off — pure compute), `headless` (TTY only,
llama-swap + `opencode serve` at boot).
Modules branch on `config.meldesktop.mode` with `lib.mkIf`, never in `imports`.
`config.meldesktop.desktop` means "not headless".

## Commands

```bash
nixos-rebuild build --flake .#MelDesktop3   # all modes into ./result (no root)
nixos-rebuild build --flake .#MelServer2    # server test build (no activation)
nixos-rebuild build --flake .#MelTab1       # aarch64: only builds on the tablet
nix flake update <input>          # bump one input (llama-cpp = long CUDA rebuild)
scripts/update-opencode.sh v2.6.7 # opencode bump (tag + lock + build check)
```

## Rules

- A pure refactor must not change
  `nix eval --raw .#nixosConfigurations.MelDesktop3.config.system.build.toplevel.drvPath`.
- After touching `modules/llm`, run a real `nixos-rebuild build`: llama-swap and
  opencode.json are schema-checked at build time, eval alone misses errors.
- No LAN IPs (192.168.*) in any generated config: remote = `https://*.melhome.me`,
  local = `127.0.0.1`. Endpoints must work off the home network.
- Keep this file short. Long notes, history and benchmarks go in CLAUDE.md.
  Don't read CLAUDE.md whole: grep it for the topic you need.
