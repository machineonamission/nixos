// Runs when the plugin is built (hm-module.nix), or by hand: node --test
import assert from "node:assert/strict"
import { test } from "node:test"
import { checkEdit, checkShell, parse } from "./guard.js"
import plugin from "./index.js"

const escalation = ["sudo *", "pkexec *", "systemctl restart *", "nixos-rebuild *--sudo*", "nh os switch *"]

/** `parts` is what OpenCode's scanner makes of the command, when that isn't one part. */
const check = (command, { parts = [command], root = "deny", workdir } = {}) =>
  checkShell({ resources: parts, command, workdir }, { escalation, root })?.effect

const allowed = {
  "pipes and output redirects": [
    ["nix build 2>&1 | grep error", ["nix build 2>&1", "grep error"]],
    ["cargo test 2>&1 | tee test.log | tail -20", ["cargo test 2>&1", "tee test.log", "tail -20"]],
    ["git diff > my.patch"],
    ["nix eval --json .#x >out.json 2>/dev/null"],
    ["cat a.txt b.txt > both.txt"],
    ["curl -s https://x.dev | cat > page.html", ["curl -s https://x.dev", "cat > page.html"]],
    ["sed 's/a/b/' in.txt > out.txt"],
    ["sort -u names > names.sorted && wc -l names.sorted", ["sort -u names > names.sorted", "wc -l names.sorted"]],
  ],
  "cat feeding something other than grep": [
    ["cat f.json | jq .", ["cat f.json", "jq ."]],
    ["cat f | grep x | sort | uniq -c", ["cat f", "grep x", "sort", "uniq -c"]],
    ["cat f | grep -v '^#'", ["cat f", "grep -v '^#'"]],
    ["cat f | grep -A5 x", ["cat f", "grep -A5 x"]],
    ["cat /proc/cpuinfo | grep model", ["cat /proc/cpuinfo", "grep model"]],
    ["cat a; git status", ["cat a", "git status"]],
    ["cat file.txt"],
  ],
  "grep, ls and sed as filters": [
    ["ls -la"],
    ["grep -rn foo src"],
    ["ps aux | sed -n 1,20p", ["ps aux", "sed -n 1,20p"]],
    ["git log | sed 's/a -i/b/'", ["git log", "sed 's/a -i/b/'"]],
    ["sed -n '/start/,/end/p' f"],
    ["sed -n 1,5p f; git diff", ["sed -n 1,5p f", "git diff"]],
    ["sed -e 's/i/j/' f"],
    ["sed -E 's/--in-place/x/' f"],
    ["perl -Mstrict -ne 'print if /x/' f"],
    ["perl -Ilib script.pl"],
    ["awk '{print $1}' f > g"],
  ],
  "echo that isn't a file write": [
    ["echo 'a -> b'"],
    ['echo "a > b" >&2'],
    ["echo hi 1>&2"],
    ["echo hi > /dev/null"],
    ["echo hi 2>err.log"],
    ['echo "$PATH" > path.txt'],
    ['echo "$(date) done" >> build.log'],
    ["printf '%s\\n' \"$x\" > f"],
  ],
  "heredocs that aren't a file write": [
    ["python3 - <<'EOF'\nprint('a > b')\nEOF"],
    ["cat <<EOF | jq .\n{\"a\": \"b > c\"}\nEOF", ["cat <<EOF", "jq ."]],
    ["git commit -F - <<'EOF'\nfix: sed -i foo > bar\nEOF"],
    ["git commit -m 'stop using sed -i x > y'"],
    ["cat > out.txt <<EOF\nbuilt at $(date)\nEOF"],
  ],
  "scratch files": [
    ["cat > /tmp/x.py <<'EOF'\nprint(1)\nEOF"],
    ["sed -i s/a/b/ /tmp/x/f"],
    ["cd /tmp/x && cat > t.py <<'EOF'\n1\nEOF", ["cat > t.py <<'EOF'\n1\nEOF"]],
    ["D=$(mktemp -d); cd \"$D\" && echo hi > f", ["mktemp -d", "echo hi > f"]],
    ["T=$(mktemp); cat > $T <<'EOF'\nx\nEOF", ["mktemp", "cat > $T <<'EOF'\nx\nEOF"]],
    ["find /tmp/x -name '*.c' -exec sed -i s/a/b/ {} +"],
  ],
  "other machines and containers": [
    ["ssh host \"sed -i s/a/b/ f\""],
    ["ssh host 'cat > f <<EOF\nx\nEOF'"],
    ["ssh host <<'EOF'\nsudo sed -i s/a/b/ f\necho x > y\nEOF"],
    ["ssh host sudo systemctl restart foo"],
    ["ssh host cat f | grep x", ["ssh host cat f", "grep x"]],
    ["timeout 20 ssh host 'echo x > f'"],
    ["podman exec app sed -i s/a/b/ /etc/f"],
  ],
  "things that only mention root": [
    ["which sudo"],
    ["command -v sudo"],
    ["man sudo"],
    ["echo 'run sudo nixos-rebuild switch'"],
    ["grep -rn 'sudo ' modules"],
    ["timeout 5 systemctl --user restart foo"],
    ["systemctl status foo"],
    ["nixos-rebuild build --flake ."],
  ],
}

const denied = {
  "in-place edits": [
    ["sed -i s/a/b/ f"],
    ["sed -i.bak 's/a/b/' f"],
    ["sed -Ei 's/a/b/' f"],
    ["sed -n -i 1p f"],
    ["sed --in-place=.bak s/a/b/ f"],
    ["sed -e s/a/b/ -i f"],
    ["sed -i s/a/b/ ~/nixos/f"],
    ["sed 's/a/b/' f -i"],
    ["/run/current-system/sw/bin/sed -i s/a/b/ f"],
    ["LC_ALL=C sed -i s/a/b/ f"],
    ["timeout 5 sed -i s/a/b/ f"],
    ["bash -c 'cd src && sed -i s/a/b/ f'"],
    ["for f in *.ts; do sed -i s/a/b/ \"$f\"; done", ["sed -i s/a/b/ \"$f\""]],
    ["grep -rl a src | xargs sed -i s/a/b/", ["grep -rl a src", "xargs sed -i s/a/b/"]],
    ["find . -name '*.ts' -exec sed -i s/a/b/ {} +"],
    ["perl -pi -e 's/a/b/' f"],
    ["perl -i.bak -pe 's/a/b/' f"],
    ["perl -0pi -e 's/a/b/' f"],
    ["gawk -i inplace '{print}' f"],
  ],
  "literal text into a file": [
    ["cat > f.nix <<'EOF'\n{ x = \"$y\"; }\nEOF"],
    ["cat <<EOF > f\nplain\nEOF"],
    ["cat >> f <<-EOF\n\tplain\n\tEOF"],
    ["cat <<'EOF' >f && nix build\nx\nEOF", ["cat <<'EOF' >f\nx\nEOF", "nix build"]],
    ["tee f <<'EOF'\nx\nEOF"],
    ["tee -a f <<< 'x'"],
    ["echo 'x = 1' > f"],
    ["echo x >> $HOME/.bashrc"],
    ["printf 'a\\nb\\n' > f"],
    ["cat > /home/melody/x <<'EOF'\nx\nEOF"],
  ],
  "commands that are nothing but a file read": [
    ["cat f | grep x", ["cat f", "grep x"]],
    ["cd src && cat a b | grep -in 'x y'", ["cat a b", "grep -in 'x y'"]],
    ["sed -n '10,40p' f"],
    ["sed -n 5p f"],
  ],
  "root behind a wrapper": [
    ["FOO=1 sudo ls"],
    ["timeout 60 sudo ls"],
    ["/run/wrappers/bin/sudo ls"],
    ["env -u X sudo ls"],
    ["bash -c 'echo hi; sudo ls'"],
    ["find / -exec sudo rm {} ;"],
    ["timeout 900 nixos-rebuild switch --flake . --sudo"],
    ["nice -n 5 nh os switch ."],
  ],
}

for (const [name, commands] of Object.entries(allowed))
  test(`allows ${name}`, () => {
    for (const [command, parts] of commands) assert.equal(check(command, { parts }), undefined, command)
  })

for (const [name, commands] of Object.entries(denied))
  test(`denies ${name}`, () => {
    for (const [command, parts] of commands) assert.equal(check(command, { parts }), "deny", command)
  })

test("wrapped root asks where the agent may escalate; plain root is left to the permission rules", () => {
  assert.equal(check("timeout 60 sudo ls", { root: "ask" }), "ask")
  assert.equal(check("sudo ls", { root: "ask" }), undefined)
  // the edit tool can't do this one
  assert.equal(check("sudo sed -i s/a/b/ /etc/f", { root: "ask" }), undefined)
})

test("a workdir in /tmp makes relative paths scratch", () => {
  assert.equal(check("echo hi > f", { workdir: "/tmp/opencode" }), undefined)
  assert.equal(check("echo hi > f", { workdir: "/home/melody/nixos" }), "deny")
})

test("edits stay in the project and /tmp", () => {
  assert.equal(checkEdit(["src/a.ts", "../b.ts", "/tmp/opencode/x"]), undefined)
  assert.equal(checkEdit(["src/a.ts", "/home/melody/.bashrc"])?.effect, "deny")
})

test("survives malformed input", () => {
  for (const command of ["", "'", '"', "$(", "`", "a <<", "a <<EOF", ">", "\\", "${", "<(", "&>", "bash -c", "find -exec"])
    assert.doesNotThrow(() => (parse(command), check(command)), command)
})

test("the hooks only touch listed agents", async () => {
  const hooks = {}
  const domain = { hook: async (name, callback) => void (hooks[name] = callback) }
  await plugin.setup({
    options: { escalation, agents: { builder: { projectOnly: true, root: "deny" } } },
    tool: domain,
    permission: domain,
  })
  const run = (agent, action, resources, id) => {
    const event = { agent, action, resources, source: { id }, effect: "allow" }
    hooks.evaluate(event)
    return event
  }
  assert.equal(run("builder", "shell", ["sed -i s/a/b/ f"]).effect, "deny")
  assert.match(run("builder", "shell", ["sed -i s/a/b/ f"]).message, /`edit` tool/)
  assert.equal(run("free", "shell", ["sed -i s/a/b/ f"]).effect, "allow")
  assert.equal(run("builder", "edit", ["/etc/x"]).effect, "deny")
  assert.equal(run("free", "edit", ["/etc/x"]).effect, "allow")
  assert.equal(run("builder", "read", ["/etc/x"]).effect, "allow")
  hooks["execute.before"]({ tool: "shell", id: "1", input: { command: "echo hi > f", workdir: "/tmp" } })
  assert.equal(run("builder", "shell", ["echo hi > f"], "1").effect, "allow")
  assert.equal(run("builder", "shell", ["echo hi > f"], "2").effect, "deny")
})
