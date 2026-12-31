# modules/llm/opencode

Generates everything in ~/.config/opencode: opencode.json, dcp.jsonc, the
global AGENTS.md and M2-GIT-GITHUB.md (from `global/`), and a README saying so.
They are read-only store symlinks: edit these Nix files and rebuild, never the output.

- `hm-module.nix`: shared home-manager module. The desktop (this repo), the
  tablet (~/Projects/tablet-home, via the `homeManagerModules.opencode` flake
  output) and the WSL laptop host (this repo, `hosts/mellaptop5/`) all build
  their config from it. `m2.opencode.host` picks `desktop`, `tablet` or `wsl`.
- `global/`: the global instruction files. `AGENTS.global.md` becomes
  ~/.config/opencode/AGENTS.md (named differently so it isn't loaded as this
  directory's AGENTS.md).
- `settings.nix`: the whole opencode.json.
- `providers.nix`: providers other than llama-swap — that one is registered at
  runtime by the npm `@machine-squared/llama-claw` plugin, no model list in
  git. `permissions.nix`: agents and rules.
- `dcp.nix`: the DCP plugin. DCP manages context; native compaction is the last resort.
- `package.nix`: the opencode CLI + desktop app builds from the `opencode`
  flake input (plain function, not a module). Shared by `default.nix` (desktop)
  and `hosts/mellaptop5/` (laptop, CLI only): same version + same M² identity wrapper.
- `default.nix`: desktop wiring.
- `serve.nix`: `opencode serve --service` user unit.

## Permissions

How OpenCode v2 evaluates `permissions.nix`:

- Built-in rules, then global ones, then the agent's. The last match wins, no match
  asks. A deny is final; an ask can be settled by a saved approval.
- `*` also matches `/` and spaces. A trailing ` *` also matches no arguments at all.
- Shell rules see the raw text of each part of a compound command. With any shell deny
  in place, commands that can't be parsed (`eval`) are refused.
- Paths are relative inside the project and absolute outside. `~` and `$HOME` expand
  only in read, edit and external_directory rules.
- The grep tool is matched on its regex, so it can't be limited by path.
- Subagents use their own agent's rules; `general` is pinned to Builder.
- Global rules also reach the hidden title and summary agents, so keep them denies only.
- `build` and `plan` are hidden but still pinned, because the UI falls back to `build`.

Agents, weakest first: Isolated, Planner, Builder (no privilege escalation), System
Admin (sudo asks), NO RESTRICTIONS.

Most of `guards` and `fileViaShell` is commented out: only the `sed -n` and `sed -i`
denies are active. The denies for the secrets directory, `rm -r ~` and `cat`/`rg` are
off, although the agent descriptions still promise them.

## Rules

- Secrets: `{file:~/.config/opencode/secrets/<name>}`, never inline (public repo).
- Compaction must use the session's own model. Never set a `compaction` agent
  model: another model makes llama-swap evict the coder.
- Do not leave an opencode.jsonc next to opencode.json: it loads on top and wins.
- Check the loaded config with `opencode debug config --standalone`.
- Instruction files: OpenCode auto-loads AGENTS.md (global + cwd up to ~).
  `instructions` adds MACHINE-SQUARED.md and M2-GIT-GITHUB.md. CLAUDE.md and
  README.md are deliberately NOT loaded, and the CLAUDE.md fallback is off
  (`OPENCODE_DISABLE_CLAUDE_CODE_PROMPT`, hm-module.nix).
