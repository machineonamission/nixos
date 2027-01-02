# modules/llm/opencode

Generates everything in ~/.config/opencode: opencode.json, dcp.jsonc, the
global AGENTS.md and M2-GIT-GITHUB.md (from `global/`), and a README saying so.
They are read-only store symlinks: edit these Nix files and rebuild, never the output.

- `hm-module.nix`: shared home-manager module. The desktop, the tablet
  (`hosts/desktop/meltab1/`) and the WSL laptop (`hosts/desktop/mellaptop5/`) all
  build their config from it. `m2.opencode.host` picks `desktop`, `tablet` or `wsl`.
- `global/`: the global instruction files. `AGENTS.global.md` becomes
  ~/.config/opencode/AGENTS.md (named differently so it isn't loaded as this
  directory's AGENTS.md).
- `settings.nix`: the whole opencode.json.
- `providers.nix`: providers other than llama-swap — that one is registered at
  runtime by the npm `@machine-squared/llama-claw` plugin, no model list in
  git. `permissions.nix`: agents and rules.
- `dcp.nix`: the DCP plugin. DCP manages context; native compaction is the last resort.
- `identity.nix`: the shared M² git-identity wrapper used by `package.nix`.
- `package.nix`: the opencode CLI + desktop app builds from the `opencode`
  flake input (plain function, not a module). Shared by `default.nix` (desktop),
  `hosts/desktop/mellaptop5/` (laptop, CLI only), and MelTab1 (aarch64 CLI +
  desktop). `flake.nix` selects the package set for each host's architecture.
- `default.nix`: desktop wiring.
- `serve.nix`: `opencode serve --service` user unit.

## Permissions

The table of who may do what is at the top of `permissions.nix`. How OpenCode v2
evaluates it:

- Built-in rules, then global ones (we set none), then the agent's. The last match wins,
  no match asks. A deny is final; an ask can be settled by a saved approval.
- `*` also matches `/` and spaces. A trailing ` *` also matches no arguments at all.
- Shell rules see the raw text of each part of a compound command. With any shell deny
  in place, commands that can't be parsed are refused.
- Paths are relative inside the project and absolute outside. `~` and `$HOME` expand
  only in read, edit and external_directory rules. Never write `deny edit /*` for
  "outside the project": versions after v2.6.7 also match project files by their absolute
  path, so it would block every edit.
- external_directory covers read, grep, glob and edits outside the project.
- Subagents use their own agent's rules; `general` and `explore` are pinned. System Admin
  and NO RESTRICTIONS are `mode = "primary"`, so they can't be started as subagents.
- `build` and `plan` are hidden but still pinned, because the UI falls back to `build`.

### shell-guard

A plugin (`shell-guard/`) for what wildcard rules can't tell apart. It denies through the
`permission.evaluate` hook, with a message naming the right tool. Only agents listed in
`permissions.nix` `guard` are checked.

- Denied: `sed -i` and friends (perl, ruby, gawk), and literal text into a file
  (`cat > f <<EOF`, `echo x > f`, `tee f <<EOF`).
- Denied when it is the whole command: `cat file | grep x`, `sed -n 1,20p file`.
- Denied for Builder: edits outside the project and /tmp.
- Root behind a wrapper (`timeout 60 sudo ...`): denied or asked, like plain sudo.
- Never touched: program output into a file, anything under /tmp, text with expansions
  (`echo "$x" > f`), and whatever runs elsewhere (`ssh`, `podman exec`).

It steers, it is not a sandbox: `python -c` can write files and a script can call sudo.
When unsure it allows. Got a wrong denial? Add the command to the `allowed` table in
`guard.test.js` and fix `guard.js`; the tests run on every build, or `node --test` there.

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
