# `opencode serve --service` as a user unit, in every mode.
#
# Not home-manager's web.enable: that runs plain `serve`, which the desktop app can't
# find. Service mode reads hostname, port and password from its own state, so
# ExecStartPre writes them on every start. opencode.melhome.me proxies here; the
# password is all that protects it.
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
        # restart when a generated config file changes, not only the package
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
        # opencode-local-memory loads a prebuilt onnxruntime that needs libstdc++;
        # plugins run in this process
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
