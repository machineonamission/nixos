# permissions.nix: what every OpenCode agent may do (v2).
#
#                        Isolated  Planner     Builder     Sys Admin  UNRESTRICTED
#   web, memory, skills  allow     allow       allow       allow      allow
#   read, grep, glob     deny      project     allow       allow      allow
#   edit, write          deny      deny        project     allow      allow
#   shell                deny      deny        allow       allow      allow
#   sudo & co.           deny      deny        deny        ask        allow
#   edit files by shell  deny      deny        deny        deny       allow
#
# The LAST matching rule wins, no match = ask, a deny is final. `*` also matches `/`
# and spaces. Two cells can't be written as rules and are checked by ./shell-guard, with
# the settings in `guard` below: Builder's "project" and the last row. More in AGENTS.md
# "Permissions".
{ home }:
let
  inherit (builtins) map;
  rule = effect: action: resource: { inherit action resource effect; };
  allow = rule "allow";
  ask = rule "ask";
  deny = rule "deny";

  isolated = "M2.0 🛡️ Isolated";
  planner = "M2.1 📝 Planner";
  builder = "M2.2 🛠️ Builder";
  admin = "M2.3 🖥️ System Admin";
  unrestricted = "M2.5 ⚠️‼️ NO RESTRICTIONS";

  # Including polkit: face unlock answers both, so these could pass unnoticed.
  escalation = [
    "sudo *"
    "doas *"
    "pkexec *"
    "run0 *"
    "su *"
    "nixos-rebuild *--sudo*"
    "nixos-rebuild *--use-remote-sudo*"
    # nh runs sudo by itself
    "nh os switch *"
    "nh os boot *"
    "nh os test *"
    "nh os rollback *"
    "nh clean all *"
    "nh clean system *"
  ]
  # system-level systemctl changes go through polkit; --user ones don't
  ++ map (v: "systemctl ${v} *") [
    "start" "stop" "restart" "reload" "try-restart" "reload-or-restart" "kill"
    "enable" "disable" "reenable" "mask" "unmask" "edit" "revert" "link" "preset"
    "set-property" "set-default" "isolate" "daemon-reload" "daemon-reexec"
    "set-environment" "unset-environment"
  ];
  escalationIs =
    effect:
    map (effect "shell") escalation
    ++ [
      (allow "shell" "systemctl --user *")
      (allow "shell" "systemctl * --user *")
    ];

  # An allowlist, so a new tool (or OpenCode's own API, which can start a session with
  # another agent) is off until it is added here. No subagents: they run with THEIR rules.
  isolatedRules = [
    (deny "*" "*")
  ]
  ++ map (action: allow action "*") [
    "websearch"
    "webfetch"
    "memory_*"
    "question"
    "skill"
    "todo*"
    "classify"
    "compress" # DCP's context management
    "execute" # Code Mode; the tools it calls are checked one by one
    "ha-mcp_*"
  ];

  # external_directory covers read, grep and glob outside the project.
  plannerRules =
    isolatedRules
    ++ map (action: allow action "*") [
      "read"
      "grep"
      "glob"
    ]
    ++ [
      # the built-in .env rules, which the `deny *` above overrides
      (ask "read" "*.env")
      (ask "read" "*.env.*")
      (allow "read" "*.env.example")
      # uploads, and the full text of truncated tool output
      (allow "external_directory" "/tmp/opencode/*")
      (allow "external_directory" "${home}/.local/share/opencode/tool-output/*")
    ];

  builderRules = [
    (allow "edit" "*") # project only, see `guard`
    (allow "shell" "*")
  ]
  ++ escalationIs deny;

  builderGuard = {
    projectOnly = true;
    root = "deny";
  };
in
{
  # Options of ./shell-guard. An agent not listed here is never checked by it.
  #   projectOnly  edits only inside the project and /tmp
  #   root         what `escalation` does behind a wrapper (`timeout 60 sudo ...`)
  guard = {
    inherit escalation;
    agents = {
      ${builder} = builderGuard;
      ${admin}.root = "ask";
      build = builderGuard;
      general = builderGuard;
      explore = builderGuard;
    };
  };

  agents = {
    ${isolated} = {
      mode = "all";
      description = "No filesystem or shell: web research, memory, thinking, skills, Home Assistant. Anything touching files is denied.";
      permissions = isolatedRules;
    };

    ${planner} = {
      mode = "all";
      description = "Read-only research and planning: reads, greps and globs inside the project directory, plus web and memory. No edits, no shell, no subagents.";
      permissions = plannerRules;
    };

    ${builder} = {
      mode = "all";
      description = "Default, for unattended work. Reads anything, edits inside the project directory (and /tmp), runs any shell command as the user without asking: builds, git push, package managers, ssh, one-liners. Denied: root (sudo, pkexec, run0, system-level systemctl changes, nh os switch; systemctl --user is fine) and editing files through the shell (sed -i, perl -i, heredocs or echo into a file): use the edit and write tools.";
      permissions = builderRules;
    };

    # `primary` = can't be started as a subagent, which would hand Builder its rules.
    ${admin} = {
      mode = "primary";
      description = "System management. Builder plus edits anywhere, and root on ask (sudo, pkexec, nixos-rebuild switch --sudo, system systemctl). Editing files through the shell stays denied: use the edit and write tools. Behavioral: copy anything before overwriting or deleting it.";
      permissions = [
        (allow "edit" "*")
        (allow "shell" "*")
      ]
      ++ escalationIs ask;
    };

    ${unrestricted} = {
      mode = "primary";
      description = "DANGEROUS: no permission gates at all, sudo included. Behavioral: confirm with Melody before anything destructive.";
      permissions = [
        (allow "*" "*")
        # these two ignore a blanket allow
        (allow "artifact_publish" "*")
        (allow "handoff" "*")
      ];
    };

    # Built-ins, pinned so an accidental switch (or the UI's fallback) is harmless.
    build = {
      hidden = true;
      permissions = builderRules;
    };
    plan = {
      hidden = true;
      permissions = plannerRules ++ [
        (allow "edit" "${home}/.opencode/plan/*")
        (allow "external_directory" "${home}/.opencode/plan/*")
      ];
    };
    # The subagents Builder spawns. Both come with a shell of their own.
    general.permissions = builderRules;
    explore.permissions = escalationIs deny;
  };
}
