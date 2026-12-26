# `opencode serve --service` as a user unit, started with melody's session
# (every mode; headless autologins on the TTY).
#
# Service config is DECLARATIVE (it used to be runtime `opencode service set`
# state, which only survived on one machine): an ExecStartPre script re-applies
# hostname/port/password from Nix + agenix on every start, and the unit then
# execs `opencode serve --service`, which reads that state (packages/cli/src/
# server-process.ts: service mode uses the persisted password, NOT
# OPENCODE_SERVER_PASSWORD — which is why this isn't HM's programs.opencode.web
# unit: web.enable runs plain `opencode serve` + env password, and the desktop
# app would never find it via the channel registration file).
#
# hostname 0.0.0.0 + port 4096: opencode.melhome.me (Nginx Proxy Manager on
# MelServer3) forwards here. The password (agenix: opencode-server-password,
# {file:...} never in the store) gates it: NPM proxies plain TCP, so without
# the password anyone holding the URL would own a shell.
#
# The old service.json -> service-prod.json symlink hack (2.4.3 era: Electron
# desktop looked up the default service.json while the prod-channel CLI
# registered under service-prod.json) is gone: the Rune desktop bakes
# OPENCODE_RUNE_SERVICE_FILE=service-prod.json at build time (nix/desktop.nix,
# opencode-kit/src/local_service.rs), so it reads exactly the file this unit's
# CLI writes.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.m2.opencode.serve;
  hm = config.home-manager.users.melody;
  opencode = hm.programs.opencode.package;

  # Runs before serve: `opencode service set` writes ~/.local/state/opencode/
  # service-<channel>.json; serve --service reads it at boot.
  provision = pkgs.writeShellScript "opencode-service-provision" ''
    set -eu
    oc="${opencode}/bin/opencode"
    $oc service set hostname ${cfg.hostname}
    $oc service set port 4096
    $oc service set password "$(cat "$HOME/.config/opencode/secrets/opencode-server-password")"
  '';
in
{
  options.m2.opencode.serve.hostname = lib.mkOption {
    type = lib.types.str;
    default = "0.0.0.0";
    description = ''
      Address the opencode background service binds to. The desktop keeps
      0.0.0.0 (opencode.melhome.me proxies to it); hosts where 0.0.0.0 would
      leak the service onto the LAN (the WSL laptop runs WSL mirrored
      networking, which shares the Windows host's interfaces) override it to
      "127.0.0.1".
    '';
  };

  options.m2.opencode.serve.llmClawDebug = lib.mkEnableOption ''
    llama-claw request digests: sets LLAMA_CLAW_DEBUG on the opencode serve
    unit so the plugin appends per-request digests (tools, effort, kinds)
    and setup logs to ~/.local/state/opencode/llama-claw-debug.log. Used to
    diff compaction requests against normal turns (cache-break hunting);
    leave off normally — the log grows one line per model request
  '';

  config = {
    home-manager.users.melody.systemd.user.services.opencode = {
      Unit = {
        Description = "opencode server";
        # Home-manager activation restarts a user service when its unit
        # content or X-Restart-Triggers change. The unit otherwise only
        # embeds the opencode *package*, so editing settings/dcp/instruction
        # files swapped the store symlinks but left the running server on the
        # old config. Listing every generated file the server loads at
        # startup gives the same restart-on-change NixOS gives llama-swap
        # (whose unit embeds its generated settings path): edit
        # modules/llm/opencode/, `nh os switch`, the service restarts.
        X-Restart-Triggers = [
          "${hm.xdg.configFile."opencode/opencode.json".source}"
          "${hm.xdg.configFile."opencode/dcp.jsonc".source}"
          "${hm.xdg.configFile."opencode/AGENTS.md".source}"
          "${hm.xdg.configFile."opencode/M2-GIT-GITHUB.md".source}"
        ];
      };
      Service = {
        WorkingDirectory = "%h";
        ExecStartPre = provision;
        ExecStart = "${opencode}/bin/opencode serve --service";
        Restart = "on-failure";
        # opencode-local-memory embeds with @huggingface/transformers + onnxruntime-node
        # (CPU-only, never touches llama-swap/VRAM): a prebuilt glibc .so that dlopens
        # libstdc++.so.6, which NixOS has nowhere the default loader looks. Plugins run
        # in this process, so the unit's env is what they load libraries with.
        Environment = [
          "LD_LIBRARY_PATH=${pkgs.stdenv.cc.cc.lib}/lib"
        ]
        ++ lib.optionals cfg.llmClawDebug [
          "LLAMA_CLAW_DEBUG=%h/.local/state/opencode/llama-claw-debug.log"
        ];
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
