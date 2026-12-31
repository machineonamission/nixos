# Melody's machines — NixOS flake

One flake, one `nixosConfiguration` per machine, with `hosts/desktop/` and
`hosts/server/` categories plus shared `modules/` + `home/`. A new machine is
one new host directory + one outputs line in `flake.nix`.

| Host | What | Build |
|---|---|---|
| **MelDesktop3** | x64 desktop (RTX 4070 Ti Super, llama.cpp/llama-swap host) | `sudo ./scripts/deploy.sh` (rsync → /etc/nixos) or `sudo nixos-rebuild switch --flake .#MelDesktop3` |
| **MelLaptop5** | HP OMEN gaming laptop, Win11 + NixOS under WSL2 | clone this repo on it, `sudo nixos-rebuild switch --flake .#MelLaptop5` (see `hosts/desktop/mellaptop5/README.md`) |
| **MelServer2** | HP Pavilion AIO — Immich + HA satellite/kiosk | `nixos-rebuild build --flake .#MelServer2` (preparation only; disko can wipe the disk on install) |
| **MelTab1** | Surface Pro 11 OLED (Snapdragon X Elite, aarch64), hardware support from [nixos-surface-pro-11](https://github.com/machineonamission/nixos-surface-pro-11) | on the tablet: `sudo nixos-rebuild switch --flake ~/nixos#MelTab1` (see `docs/meltab1-migration.md`) |

`scripts/test.sh` builds everything without root. Boot modes (normal/saver/igpu/
headless) are specialisations of MelDesktop3 — see `AGENTS.md` + `docs/`.

## Secrets (agenix)

Real values (tokens, the M2 App `.pem`, the llama-swap API key) live in
`secrets/*.age`, committed **encrypted**; only the machines listed in
`secrets.nix` can open them. Private age keys are never in git:

- `/etc/age/<Host>.key` (root) — system services (llama-swap's EnvironmentFile)
- `~/.config/age/keys.txt` (melody) — home-manager agenix → the same files
  OpenCode already references (`~/.config/opencode/secrets/*`, `identity.pem`)

Edit a secret: `nix run nixpkgs#agenix -- -e <name>` (repo root).
Add a machine: `age-keygen`, pubkey → `secrets.nix`, `agenix -r`, copy key to
both paths. Full flow in the header of `secrets.nix`.

## Private flake inputs — the netrc token

`rama` = `github:ruriww/llama.cpp` (private; Melody's account is a
collaborator) and, in the future, any private input, must be fetchable by nix
on EVERY machine — flakes fetch all inputs regardless of what you build.

One-time per machine: create a **classic** PAT with `repo` scope
(https://github.com/settings/tokens — a *fine-grained* PAT cannot access repos
owned by someone else), then:

```
# melody — the setting nix actually uses (verified): access-tokens
echo 'access-tokens = github.com=<github_pat_classic>' >> ~/.config/nix/nix.conf
# + netrc too (harmless belt-and-braces for curl-ish tooling)
cat >> ~/.netrc <<EOF
machine github.com
login <github-username>
password <github_pat_classic>
EOF
chmod 600 ~/.netrc
# root (for `nixos-rebuild switch` fetching flake inputs)
sudo sh -c 'mkdir -p /root/.config/nix && echo "access-tokens = github.com=<github_pat_classic>" >> /root/.config/nix/nix.conf'
sudo tee /root/.netrc >/dev/null <<EOF
machine github.com
login <github-username>
password <github_pat_classic>
EOF
sudo chmod 600 /root/.netrc
```

## Endpoints (no LAN IPs in this repo)

Everything remote goes through `https://*.melhome.me` (Nginx Proxy Manager on
MelServer3), so configs work off the home network too:

- `llama-swap.melhome.me` → desktop llama-swap (public! auth via `apiKeys`,
  key = agenix secret `llama-swap-key`; consumers send `Bearer`)
- `opencode.melhome.me` → desktop `opencode serve` (password from agenix
  secret `opencode-server-password`, provisioned by the serve unit)
- `ha.melhome.me` → Home Assistant
- Desktop-internal endpoints use `127.0.0.1`, never LAN addresses.

After enabling llama-swap auth, update HA's `local_openai` entry —
`scripts/ha-llama-swap-auth.sh` checks and walks you through it.

## opencode

Built from upstream's own flake (tag in `flake.nix`) so it matches the Windows
desktop app the WSL connector version-checks. Since v2.6.x upstream maintains
its own `nix/hashes.json` (node_modules + desktop FOD hashes) in CI, so there
are no local pins — bump with

```
scripts/update-opencode.sh v2.6.7
```

which updates the tag, the lock, and smoke-builds the CLI.
