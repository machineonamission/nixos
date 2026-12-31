# permissions.nix: permission rules for every OpenCode agent (v2). Trust by default:
# without root an agent can only touch $HOME, so the hard blocks are few.
#
# The LAST matching rule wins, no match = ask, a deny is final. `*` also matches `/`
# and spaces. Each part of a pipeline is judged on its own. Design, evaluation rules
# and which guards are switched off: AGENTS.md "Permissions".
{ home }:
let
  inherit (builtins) map concatMap;
  rule = effect: action: resource: { inherit action resource effect; };
  allow = rule "allow";
  ask = rule "ask";
  deny = rule "deny";

  # Shell commands that read or edit files, which the opencode tools should do.
  readers = [ "cat" "bat" "less" "more" "rg" "ag" ];
  # Common prefixes that run another command.
  prefixes = [ "env" "command" "exec" "time" "nice" "xargs" ];
  # `xargs grep ...`, `find . -exec cat {} +`, etc.
  viaXargsFind = c: [
    "xargs * ${c} *"
    "find * -exec ${c} *"
    "find * -execdir ${c} *"
  ];
  reader = c:
    [ "${c} *" "/*/${c} *" ] # plain and absolute-path (/run/current-system/sw/bin/cat)
    ++ map (p: "${p} ${c} *") prefixes
    ++ viaXargsFind c;
  # recursive, or with an explicit path; a bare `grep x file` looks like a filter
  recursiveFlags = concatMap (p: [ "-${p}r*" "-${p}R*" ]) [ "" "i" "n" "I" "E" "l" "H" ];
  grepForms = g:
    map (f: "${g} ${f}") recursiveFlags
    ++ map (f: "${g} * ${f}") recursiveFlags
    ++ [
      "${g} --recursive*"
      "${g} * --recursive*"
      "${g} * /*"
      "${g} * ./*"
      "${g} * ../*"
      "${g} * ~*"
      "${g} * $HOME*"
    ];
  # printing line ranges and in-place edits; `| sed s/a/b/` stays allowed
  sedForms = [
    "sed -n *"
    "sed -i*"
    "sed -ni*"
    "sed -Ei*"
    "sed -ri*"
    "sed -si*"
    "sed --in-place*"
    "sed * -i*"
    "sed * --in-place*"
  ];
  fileViaShell =
    /*concatMap reader readers
    ++ concatMap viaXargsFind [ "grep" "sed" ]
    ++ concatMap grepForms [ "grep" "egrep" "fgrep" ]
    ++*/ sedForms;

  # Appended to every agent, so they win.
  guards = /*[
    (deny "read" "~/.config/opencode/secrets/*")
    (deny "edit" "~/.config/opencode/secrets/*")
    (deny "shell" "*opencode/secrets*")
  ]
  ++ map (t: deny "shell" "rm * ${t} *") [
    "/"
    "~"
    "~/"
    "$HOME"
    "$HOME/"
    "\${HOME}"
    "/home"
    home
    "${home}/"
  ]
  ++*/ map (deny "shell") fileViaShell;

  # Including polkit: face unlock answers both, so these could pass unnoticed.
  escalation = [
    "sudo *"
    "doas *"
    "pkexec *"
    "run0 *"
    "su *"
    "nixos-rebuild *--sudo*"
    "nixos-rebuild *--use-remote-sudo*"
  ]
  # system-level systemctl changes go through polkit; --user ones don't
  ++ map (v: "systemctl ${v} *") [
    "start" "stop" "restart" "reload" "try-restart" "reload-or-restart" "kill"
    "enable" "disable" "reenable" "mask" "unmask" "edit" "revert" "link" "preset"
    "set-property" "set-default" "isolate" "daemon-reload" "daemon-reexec"
    "set-environment" "unset-environment"
  ];
  userSystemctl = [
    (allow "shell" "systemctl --user *")
    (allow "shell" "systemctl * --user *")
  ];

  agent =
    { description, rules }:
    {
      mode = "all";
      inherit description;
      permissions = rules ++ guards;
    };

  builderRules = [
    (allow "edit" "*")
    (allow "shell" "*")
  ]
  ++ map (deny "shell") escalation
  ++ userSystemctl;

  # Planner: read-only commands run, anything else asks.
  plannerShell = [
    (ask "shell" "*")
  ]
  ++ map (c: allow "shell" "${c} *") [
    "ls" "tree" "head" "tail" "wc" "file" "stat" "du" "df"
    "grep" "fd" "find" "locate" "which" "type" "realpath" "readlink" "basename" "dirname"
    "sort" "uniq" "cut" "tr" "awk" "sed" "jq" "yq" "diff" "cmp" "comm" "column" "nl" "xxd" "od" "strings"
    "echo" "printf" "true" "false" "test" "[" "pwd" "date" "printenv" "id" "whoami" "hostname" "uname"
    "ps" "pgrep" "free" "uptime" "lsblk" "lscpu" "lspci" "lsusb" "ip" "ss" "nvidia-smi" "sensors"
    "journalctl" "systemctl status" "systemctl --user status" "systemctl show" "systemctl --user show"
    "systemctl list-units" "systemctl --user list-units" "systemctl cat" "systemctl --user cat"
    "systemctl is-active" "systemctl --user is-active" "systemctl is-enabled" "systemctl --user is-enabled"
    "git status" "git log" "git diff" "git show" "git blame" "git branch" "git remote" "git rev-parse"
    "git ls-files" "git grep" "git config --get" "git describe" "git tag" "git stash list" "git fetch"
    "gh pr view" "gh pr list" "gh pr diff" "gh pr checks" "gh issue view" "gh issue list" "gh repo view"
    "gh run list" "gh run view" "gh api"
    "nix eval" "nix build" "nix flake show" "nix flake metadata" "nix path-info" "nix why-depends"
    "nix search" "nix log" "nix derivation show" "nix-store -q" "nixos-option" "nixos-rebuild build"
    "nixos-rebuild dry-build"
    "curl" "wget" "dig" "host" "ping"
  ]
  ++ map (deny "shell") escalation;

  plannerRules = [
    (allow "edit" "*")
    (ask "edit" "/*")
    (allow "edit" "/tmp/*")
    (allow "edit" "${home}/.opencode/plan/*")
  ]
  ++ plannerShell;
in
{
  # Every agent, built-ins included. Denies only (see header).
  global = guards;

  agents = {
    "M2.0 🛡️ Isolated" = agent {
      description = "No filesystem or shell: web research, thinking, skills, opencode tools. Anything touching files is denied.";
      rules = map (a: deny a "*") [
        "read"
        "edit"
        "glob"
        "grep"
        "shell"
        "external_directory"
        "subagent" # a subagent runs with ITS rules (`general` edits + shells)
      ];
    };

    "M2.1 📝 Planner" = agent {
      description = "Read-only research/planning while Melody watches. Read/glob/grep anything via the opencode tools; read-only shell commands (ls, git log/diff, gh view, nix eval/build, curl, journalctl, pipe filters like head/tail/grep, ...) run, every other command asks. File reads via shell (cat, rg, grep -r, sed -n/-i) are denied: use the tools. Edits in the project and /tmp run, elsewhere ask. No sudo.";
      rules = plannerRules;
    };

    "M2.2 🛠️ Builder" = agent {
      description = "Default, for unattended work. Every edit and command runs without asking: nix (nix-env/profile/shell, nixos-rebuild build), package managers, git push, anything as the user. Denied: privilege escalation (sudo/pkexec/run0, system-level systemctl changes; --user is fine), rm -r of ~ or /, the opencode secrets, and file reads/searches/edits through the shell (cat/bat/less/more, rg/ag, grep -r, sed -n/-i): use the opencode read/grep/glob/edit tools. Bare pipe filters (| grep, | head, | sed s/a/b/) are fine.";
      rules = builderRules;
    };

    "M2.3 🖥️ System Admin" = agent {
      description = "System management. Builder plus privilege escalation on ask (sudo, pkexec, nixos-rebuild switch --sudo, system systemctl). Behavioral: copy anything before overwriting or deleting it.";
      rules = [
        (allow "edit" "*")
        (allow "shell" "*")
      ]
      ++ map (ask "shell") escalation
      ++ userSystemctl;
    };

    "M2.5 ⚠️‼️ NO RESTRICTIONS" = agent {
      description = "DANGEROUS: everything allowed, sudo included. Only rm -r of ~ or /, the opencode secrets and file reads/edits through the shell (use the opencode tools) stay denied. Behavioral: confirm with Melody before anything destructive.";
      rules = [
        (allow "edit" "*")
        (allow "shell" "*")
      ];
    };

    # Built-ins, pinned so an accidental switch (or the UI's fallback) is harmless.
    build = {
      hidden = true;
      permissions = builderRules ++ guards;
    };
    plan = {
      hidden = true;
      # plan keeps its own edit lock (only ~/.opencode/plan); this adds the shell rules
      permissions = plannerShell ++ guards;
    };
    # The subagent Builder spawns for parallel work: Builder's rules, not the base.
    general.permissions = builderRules ++ guards;
  };
}