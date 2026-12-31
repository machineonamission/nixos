// OpenCode plugin for the parts of the permission table that wildcard rules can't express
// (see AGENTS.md "Permissions"). The rules are in guard.js, who gets them in
// ../permissions.nix `guard`: agents not listed there are never touched.
import { checkEdit, checkShell } from "./guard.js"

const MAX_CALLS = 200

export default {
  id: "m2.shell-guard",
  async setup(ctx) {
    const { agents = {}, escalation = [] } = ctx.options
    // The permission hook only sees the split-up command; keep the original for its `cd` and workdir.
    const calls = new Map()

    await ctx.tool.hook("execute.before", (event) => {
      if (event.tool !== "shell" || typeof event.input?.command !== "string") return
      calls.set(event.id, { command: event.input.command, workdir: event.input.workdir })
      if (calls.size > MAX_CALLS) calls.delete(calls.keys().next().value)
    })

    await ctx.permission.hook("evaluate", (event) => {
      const agent = Object.hasOwn(agents, event.agent ?? "") ? agents[event.agent] : undefined
      if (!agent) return
      let verdict
      try {
        if (event.action === "edit" && agent.projectOnly) verdict = checkEdit(event.resources)
        if (event.action === "shell")
          verdict = checkShell(
            { resources: event.resources, ...calls.get(event.source?.id) },
            { escalation, root: agent.root },
          )
      } catch (error) {
        // A parser bug must never cost a command.
        console.error("shell-guard:", error)
      }
      if (!verdict) return
      event.effect = verdict.effect
      event.message = verdict.message
    })
  },
}
