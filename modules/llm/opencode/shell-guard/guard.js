// The decisions behind index.js, kept free of OpenCode so guard.test.js can run them.
//
// Steering, not a sandbox: it stops the lazy ways of editing files through the shell
// (`sed -i`, `cat > f <<EOF`, `echo x > f`). When in doubt a command is ALLOWED: a missed
// edit is cheap, a denied one-liner costs the model a turn. `ssh host ...`, `podman exec`
// and the like are never looked into, since the edit tool can't reach those files.

// ---------------------------------------------------------------- shell parsing

const isName = (char) => char !== undefined && /[A-Za-z_]/.test(char)
const isExpansion = (next) => next !== undefined && /[A-Za-z_0-9@*#?$!({-]/.test(next)

/** Index just past the `)` or `}` closing the bracket opened right before `start`. */
function skipBalanced(input, start, open, close) {
  let depth = 1
  let index = start
  while (index < input.length && depth > 0) {
    const char = input[index]
    if (char === "\\") index++
    else if (char === "'") {
      const end = input.indexOf("'", index + 1)
      index = end < 0 ? input.length : end
    } else if (char === open) depth++
    else if (char === close) depth--
    index++
  }
  return index
}

/** Index just past an expansion starting at the `$` or backtick at `start`. */
function skipExpansion(input, start) {
  if (input[start] === "`") {
    const end = input.indexOf("`", start + 1)
    return end < 0 ? input.length : end + 1
  }
  if (input[start + 1] === "(") return skipBalanced(input, start + 2, "(", ")")
  if (input[start + 1] === "{") return skipBalanced(input, start + 2, "{", "}")
  return start + 1
}

const REDIRECTS = ["&>>", "&>", "<<<", "<<-", "<<", "<>", "<&", ">&", ">|", ">>", ">", "<"]

/**
 * Splits shell text into simple commands: `{ words, redirects, heredocs }`. A word is
 * `{ text, dynamic }`, dynamic when it contains an expansion whose value isn't known here.
 */
export function parse(input) {
  const commands = []
  let command = { words: [], redirects: [], heredocs: [] }
  let word
  let redirect
  let pending = []
  let index = 0

  const append = (text, dynamic = false) => {
    word ??= { text: "", dynamic: false, quoted: false }
    word.text += text
    word.dynamic ||= dynamic
  }
  const endWord = () => {
    if (!word) return
    if (redirect) {
      redirect.target = word
      if (redirect.op === "<<" || redirect.op === "<<-") {
        const heredoc = { delimiter: word.text, quoted: word.quoted, tabs: redirect.op === "<<-", body: "" }
        command.heredocs.push(heredoc)
        pending.push(heredoc)
      } else command.redirects.push(redirect)
      redirect = undefined
    } else command.words.push(word)
    word = undefined
  }
  const endCommand = () => {
    endWord()
    redirect = undefined
    if (command.words.length || command.redirects.length || command.heredocs.length) commands.push(command)
    command = { words: [], redirects: [], heredocs: [] }
  }

  while (index < input.length) {
    const char = input[index]
    if (char === "\\") {
      if (input[index + 1] !== "\n") append(input[index + 1] ?? "")
      if (word) word.quoted = true
      index += 2
    } else if (char === "'" || (char === "$" && input[index + 1] === "'")) {
      const ansi = char === "$"
      let end = index + (ansi ? 2 : 1)
      const start = end
      while (end < input.length && input[end] !== "'") end += ansi && input[end] === "\\" ? 2 : 1
      append(input.slice(start, end))
      word.quoted = true
      index = end + 1
    } else if (char === '"') {
      append("")
      word.quoted = true
      index++
      while (index < input.length && input[index] !== '"') {
        if (input[index] === "\\") {
          append(input[index + 1] ?? "")
          index += 2
        } else if (input[index] === "`" || (input[index] === "$" && isExpansion(input[index + 1]))) {
          const end = skipExpansion(input, index)
          append(input.slice(index, end), true)
          index = end
        } else append(input[index++])
      }
      index++
    } else if (char === "`" || (char === "$" && isExpansion(input[index + 1]))) {
      const end = skipExpansion(input, index)
      append(input.slice(index, end), true)
      index = end
    } else if (char === "\n") {
      endWord()
      index++
      for (const heredoc of pending) {
        const lines = []
        while (index < input.length) {
          const eol = input.indexOf("\n", index)
          const line = input.slice(index, eol < 0 ? input.length : eol)
          index = eol < 0 ? input.length : eol + 1
          if ((heredoc.tabs ? line.replace(/^\t+/, "") : line) === heredoc.delimiter) break
          lines.push(line)
        }
        heredoc.body = lines.join("\n")
      }
      pending = []
      endCommand()
    } else if (char === " " || char === "\t") {
      endWord()
      index++
    } else if (char === "#" && !word) {
      const eol = input.indexOf("\n", index)
      index = eol < 0 ? input.length : eol
    } else if ((char === "<" || char === ">") && input[index + 1] === "(") {
      const end = skipBalanced(input, index + 2, "(", ")")
      append(input.slice(index, end), true)
      index = end
    } else if (char === "<" || char === ">" || (char === "&" && input[index + 1] === ">")) {
      const op = REDIRECTS.find((item) => input.startsWith(item, index))
      let fd = ""
      if (word && !word.quoted && !word.dynamic && /^\d+$/.test(word.text)) {
        fd = word.text
        word = undefined
      } else endWord()
      redirect = { op, fd, target: undefined }
      index += op.length
    } else if (";&|()".includes(char)) {
      // A heredoc's body follows the whole line, so commands after `<<EOF |` still end here.
      endCommand()
      index++
    } else {
      append(char)
      index++
    }
  }
  endCommand()
  return commands
}

// ------------------------------------------------------------- wrapper commands

const base = (word) => (word ? word.text.slice(word.text.lastIndexOf("/") + 1) : "")
const KEYWORDS = new Set(["!", "{", "}", "if", "then", "elif", "else", "while", "until", "do", "coproc", "builtin", "nohup"])
const SHELLS = new Set(["bash", "sh", "zsh", "dash"])
// Options that take their value as the next word.
const WRAPPERS = {
  env: ["-u", "-C", "--unset", "--chdir"],
  command: [],
  exec: ["-a"],
  time: ["-f", "-o"],
  nice: ["-n"],
  ionice: ["-c", "-n"],
  setsid: [],
  stdbuf: ["-i", "-o", "-e"],
  timeout: ["-k", "-s"],
  xargs: ["-I", "-n", "-P", "-L", "-d", "-a", "-s", "-E"],
}

const skipOptions = (words, index, valued) => {
  while (index < words.length && words[index].text.startsWith("-") && words[index].text !== "-") {
    if (words[index].text === "--") return index + 1
    index += valued.includes(words[index].text) ? 2 : 1
  }
  return index
}

/** The commands a simple command really runs: through env, timeout, xargs, find -exec, bash -c... */
export function unwrap(command, depth = 0) {
  let words = command.words
  while (words.length) {
    const head = base(words[0])
    if (KEYWORDS.has(head) || (isName(head[0]) && /^\w+\+?=/.test(words[0].text))) {
      words = words.slice(1)
      continue
    }
    if (head === "command" && /^-[pvV]*[vV]/.test(words[1]?.text ?? "")) break
    if (Object.hasOwn(WRAPPERS, head)) {
      let index = skipOptions(words, 1, WRAPPERS[head])
      if (head === "timeout") index++
      if (index >= words.length) break
      words = words.slice(index)
      continue
    }
    if (head === "find") {
      const nested = []
      words.forEach((word, index) => {
        if (!/^-(exec|execdir|ok|okdir)$/.test(word.text)) return
        const rest = words.slice(index + 1)
        const end = rest.findIndex((item) => item.text === ";" || item.text === "+")
        const root = words[1] && !words[1].text.startsWith("-") ? words[1] : { text: ".", dynamic: false }
        nested.push({
          words: rest.slice(0, end < 0 ? undefined : end).map((item) => (item.text === "{}" ? root : item)),
          redirects: [],
          heredocs: [],
        })
      })
      return [{ ...command, words }, ...nested.flatMap((item) => unwrap(item, depth))]
    }
    if (depth < 4 && SHELLS.has(head)) {
      const flag = words.findIndex((word) => /^-[a-z]*c$/.test(word.text))
      const script = flag > 0 ? words[flag + 1] : undefined
      if (script) return [{ ...command, words }, ...parse(script.text).flatMap((item) => unwrap(item, depth + 1))]
    }
    if (depth < 4 && head === "eval")
      return parse(words.slice(1).map((word) => word.text).join(" ")).flatMap((item) => unwrap(item, depth + 1))
    break
  }
  return [{ ...command, words }]
}

// ------------------------------------------------------------------ file writes

const SCRATCH = /^\/(tmp|var\/tmp|dev|proc|sys|run)(\/|$)/
const SCRATCH_VARIABLE = /^\$\{?\w*(tmp|temp|scratch)/i
const PROJECT_VARIABLE = /^\$\{?(HOME|PWD|OLDPWD)\b/

/** Whether a file is a throwaway. `unknown` answers for a path that is only known at run time. */
function scratch(word, context, unknown) {
  if (word.dynamic && SCRATCH_VARIABLE.test(word.text)) return true
  if (word.dynamic && PROJECT_VARIABLE.test(word.text)) return false
  if (word.dynamic && /^[$`]/.test(word.text)) return unknown
  if (/^[/~]/.test(word.text)) return SCRATCH.test(word.text)
  return context.scratch
}

const outputFiles = (command) =>
  command.redirects
    .filter(({ op, fd, target }) => {
      if (!target || !["", "1"].includes(fd)) return false
      if (op === ">&") return !/^(\d+|-)$/.test(target.text)
      return [">", ">>", ">|", "&>", "&>>"].includes(op)
    })
    .map(({ target }) => target)

/** Text spelled out in the command itself, as opposed to the output of something. */
const literalInput = (command) =>
  command.heredocs.some((item) => item.quoted || !/(^|[^\\])(\$[A-Za-z_{(]|`)/.test(item.body)) ||
  command.redirects.some(({ op, target }) => op === "<<<" && target && !target.dynamic)

/** Whether a short-option cluster (`-ni.bak`, `-0pi`) has `i`, before an option that takes the rest as its value. */
function hasInPlace(option, valued) {
  if (!/^-[^-]/.test(option)) return false
  for (const char of option.slice(1)) {
    if (char === "i") return true
    if (valued.includes(char)) return false
  }
  return false
}

/** Files an in-place edit touches, or undefined when the command isn't one. */
function inPlaceFiles(command) {
  const head = base(command.words[0])
  const valued = { sed: "efl", gsed: "efl", perl: "eEIMmFxDCV", ruby: "eIrCFEx" }[head]
  const args = command.words.slice(1)
  if (["awk", "gawk"].includes(head)) {
    const inplace = args.some(
      ({ text }, index) =>
        /^(-i|--include=)inplace$/.test(text) || (/^(-i|--include)$/.test(text) && args[index + 1]?.text === "inplace"),
    )
    return inplace ? args.filter(({ text }) => !text.startsWith("-") && text !== "inplace").slice(1) : undefined
  }
  if (!valued) return undefined
  const sed = head.endsWith("sed")
  let found = false
  let script = false
  const files = []
  for (let index = 0; index < args.length; index++) {
    const { text } = args[index]
    if (text === "--") {
      files.push(...args.slice(index + 1))
      break
    }
    if (/^-./.test(text)) {
      if (hasInPlace(text, valued) || (sed && /^--in-place(=|$)/.test(text))) found = true
      if (/^--(expression|file)(=|$)/.test(text)) script = true
      // `-e script`, or a cluster ending in it: the next word is the script.
      if (/^-[^-]*[eEf]$/.test(text) || /^--(expression|file)$/.test(text)) {
        script = true
        index++
      }
    } else files.push(args[index])
  }
  if (!found) return undefined
  return script ? files : files.slice(1)
}

const EDIT = "Permission denied: this edits files through the shell. Use the opencode `edit` tool (it has `replaceAll`) instead."
const WRITE =
  "Permission denied: this writes literal text to a file through the shell. Use the opencode `write` or `edit` tool instead. (Redirecting a program's output to a file is fine, and so is anything under /tmp.)"

function writes(command, context) {
  const files = inPlaceFiles(command)
  if (files && !(files.length ? files.every((file) => scratch(file, context, false)) : context.scratch)) return EDIT

  const head = base(command.words[0])
  const args = command.words.slice(1)
  const targets =
    head === "tee"
      ? literalInput(command) && args.filter(({ text }) => !text.startsWith("-"))
      : head === "cat"
        ? // `cat a b > c` and `cmd | cat > c` hold no text of their own
          literalInput(command) && outputFiles(command)
        : (head === "echo" || head === "printf") && !args.some((word) => word.dynamic)
          ? args.length > 0 && outputFiles(command)
          : false
  if (targets && targets.some((file) => !scratch(file, context, true))) return WRITE
}

// ------------------------------------------------------------------- file reads

const plainFile = (word) => !word.dynamic && !/^\/(proc|sys|dev|run)\//.test(word.text)
const quiet = (command) => command.heredocs.length === 0 && command.redirects.every(({ fd }) => fd === "2")

/** `sed -n 5,20p file`: what the read tool does. */
function readsRange(command) {
  const [head, ...args] = command.words
  if (base(head) !== "sed" || args[0]?.text !== "-n" || !quiet(command)) return false
  const [script, ...files] = args.slice(args[1]?.text === "-e" ? 2 : 1)
  return /^\d+(,(\d+|\$))?p$/.test(script?.text ?? "") && files.length > 0 && files.every(plainFile)
}

const isCat = (command) => {
  const [head, ...args] = command.words
  return base(head) === "cat" && quiet(command) && args.length > 0 && args.every((word) => !word.text.startsWith("-") && plainFile(word))
}

/** `| grep pattern` using only flags the grep tool has an answer for (so not -v, -c, -o, -A...). */
const isPlainGrep = (command) => {
  const [head, ...args] = command.words
  if (!["grep", "egrep", "fgrep", "rg"].includes(base(head)) || !quiet(command)) return false
  const rest = args.filter(({ text }) => !/^(-[niEFePHhs]+|--color(=.*)?|--line-number|--ignore-case)$/.test(text))
  return rest.length === 1 && !rest[0].text.startsWith("-")
}

const READ = "Permission denied: this only reads a file. Use the opencode `read` tool with `offset` and `limit` instead of `sed -n`."
const SEARCH =
  "Permission denied: this only searches files. Use the opencode `grep` tool instead of `cat file | grep`. (Piping a program's output into grep is fine.)"

/** Only when reading is ALL the command does: any other part makes it a real pipeline. */
function reads(commands) {
  const parts = commands.filter((command) => !["cd", "pushd"].includes(base(command.words[0])))
  if (parts.length === 0) return
  if (parts.every(readsRange)) return READ
  if (parts.length % 2) return
  if (parts.every((command, index) => (index % 2 ? isPlainGrep(command) : isCat(command)))) return SEARCH
}

// ------------------------------------------------------------------- the checks

/** OpenCode's own rule matching (core/src/util/wildcard.ts). */
export function matches(text, pattern) {
  let source = pattern.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".")
  if (source.endsWith(" .*")) source = `${source.slice(0, -3)}( .*)?`
  return new RegExp(`^${source}$`, "s").test(text)
}

const ROOT = {
  deny: "Permission denied: this needs root, which this agent doesn't have. Don't work around it: give Melody the exact command to run, or ask her to switch to System Admin.",
  ask: "This command needs root.",
}

/**
 * Judges one shell call. `resources` are the parts OpenCode's scanner split it into, `command` and
 * `workdir` the call itself when known. Returns `{ effect, message }`, or undefined to leave it alone.
 */
export function checkShell({ resources, command, workdir }, { escalation, root } = {}) {
  const text = command ?? resources.join("\n")
  const context = {
    // Relative paths are throwaway when the command works in /tmp or a `mktemp -d`.
    scratch:
      SCRATCH.test(workdir ?? "") ||
      /(^|[\s;&|(])cd\s+["']?(\/(var\/)?tmp\b|\$(?!\{?(HOME|PWD|OLDPWD)\b))/.test(text),
  }
  const commands = resources.flatMap(parse)
  const effective = commands.flatMap((item) => unwrap(item))
  if (root) {
    // The permission rules already judged a plain `sudo ...`; asking again here would undo an
    // "Allow always". What they miss is one behind a wrapper: `timeout 60 sudo ...`.
    const wrapped = resources.filter((resource) => !escalation.some((pattern) => matches(resource, pattern)))
    const escalates = wrapped.flatMap(parse).flatMap((item) => unwrap(item)).some(({ words }) => {
      if (words.length === 0) return false
      if (base(words[0]) === "systemctl" && words.some((word) => word.text === "--user")) return false
      const line = [base(words[0]), ...words.slice(1).map((word) => word.text)].join(" ")
      return escalation.some((pattern) => matches(line, pattern))
    })
    if (escalates) return { effect: root, message: ROOT[root] }
  }
  for (const item of effective) {
    const message = writes(item, context)
    if (message) return { effect: "deny", message }
  }
  const message = reads(commands)
  if (message) return { effect: "deny", message }
}

/** Edits outside the project: OpenCode names project files relatively and all others absolutely. */
export function checkEdit(resources) {
  const outside = resources.filter((file) => file.startsWith("/") && !file.startsWith("/tmp/"))
  if (outside.length === 0) return
  return {
    effect: "deny",
    message: `Permission denied: ${outside.join(", ")} is outside the project directory, and this agent only edits inside it (and /tmp). Ask Melody to switch to System Admin or to move the session there.`,
  }
}
