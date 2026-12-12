import { execFile } from "node:child_process"
import { fileURLToPath } from "node:url"

const dispatcher = fileURLToPath(new URL("../../../hooks/dispatch.sh", import.meta.url))
const promptContextKey = "praxis.hooks.promptContext"

function dispatch(directory, name, sessionID, fields, signal) {
  const event = {
    client: "opencode",
    hook_event_name: name,
    session_id: sessionID,
    cwd: directory,
    ...fields,
  }
  return new Promise((resolve, reject) => {
    const child = execFile(dispatcher, [name], {
      cwd: directory,
      env: { ...process.env, CLAUDE_PROJECT_DIR: directory },
      signal,
      timeout: 60_000,
      killSignal: "SIGKILL",
    }, (error, stdout, stderr) => {
      if (signal.aborted) {
        resolve({})
        return
      }
      if (error?.code === 2) {
        const blocked = stderr.trim() || "Hook exited with status 2"
        console.warn(`[praxis-hooks] ${name}: ${blocked}`)
        resolve({ blocked })
        return
      }
      if (error) {
        console.warn(`[praxis-hooks] ${name}: ${stderr.trim() || error.message}`)
        resolve({})
        return
      }
      if (stderr.trim()) console.warn(`[praxis-hooks] ${name}: ${stderr.trim()}`)
      try {
        const output = stdout.trim() ? JSON.parse(stdout) : {}
        if (typeof output.systemMessage === "string") {
          console.info(`[praxis-hooks] ${name}: ${output.systemMessage}`)
        }
        resolve(output)
      } catch (error) {
        reject(error)
      }
    })
    child.stdin.on("error", (error) => {
      if (error.code !== "EPIPE" && !signal.aborted) reject(error)
    })
    child.stdin.end(JSON.stringify(event))
  })
}

function rejectBlock(name, output) {
  const hook = output.hookSpecificOutput
  const reason = output.blocked
    ?? (output.continue === false ? output.stopReason || "Hook requested a stop" : undefined)
    ?? (output.decision === "block" ? output.reason || "Hook blocked the operation" : undefined)
    ?? (hook?.permissionDecision === "deny" ? hook.permissionDecisionReason || "Hook denied the tool" : undefined)
  if (reason) throw new Error(`[praxis-hooks] ${name}: ${reason}`)
}

function addContext(event, text) {
  if (typeof text === "string" && text.trim()) event.system.push({ type: "text", text })
}

async function observeStops(ctx, run, starts, signal) {
  const types = ["session.execution.succeeded", "session.deleted"]
  for await (const event of ctx.event.subscribe({ types, signal })) {
    const { sessionID } = event.data
    if (event.type === "session.deleted") {
      starts.delete(sessionID)
      continue
    }
    if (event.location && (event.location.directory !== ctx.location.directory
      || event.location.workspaceID !== ctx.location.workspaceID)) continue
    try {
      const session = await ctx.session.get({ sessionID })
      if (session.location.directory !== ctx.location.directory) continue
      const name = session.parentID ? "SubagentStop" : "Stop"
      await run(name, sessionID)
    } catch (error) {
      if (!signal.aborted) console.warn(`[praxis-hooks] Stop: ${error.message}`)
    }
  }
}

export default {
  id: "praxis-hooks",
  async setup(ctx) {
    const controller = new AbortController()
    const starts = new Map()
    const run = (name, sessionID, fields = {}) =>
      dispatch(ctx.location.directory, name, sessionID, fields, controller.signal)

    await ctx.session.hook("prompt", async (event) => {
      if (!starts.has(event.sessionID)) {
        starts.set(event.sessionID, run("SessionStart", event.sessionID, { source: "startup" }))
      }
      await starts.get(event.sessionID)
      const output = await run("UserPromptSubmit", event.sessionID, { prompt: event.prompt.text })
      rejectBlock("UserPromptSubmit", output)
      const context = output.hookSpecificOutput?.additionalContext
      if (typeof context === "string") {
        event.metadata = { ...event.metadata, [promptContextKey]: context }
      }
    })

    await ctx.session.hook("context", async (event) => {
      const start = await starts.get(event.sessionID)
      const prompt = event.messages.findLast((message) => message.role === "user")
      addContext(event, start?.hookSpecificOutput?.additionalContext)
      addContext(event, prompt?.metadata?.[promptContextKey])
    })

    await ctx.tool.hook("execute.before", async (event) => {
      const output = await run("PreToolUse", event.sessionID, {
        tool_name: event.tool,
        tool_use_id: event.id,
        tool_input: event.input,
      })
      rejectBlock("PreToolUse", output)
    })

    await ctx.tool.hook("execute.after", async (event) => {
      if (event.status !== "completed") return
      await run("PostToolUse", event.sessionID, {
        tool_name: event.tool,
        tool_use_id: event.id,
        tool_input: event.input,
        tool_response: event.result,
      })
    })

    await ctx.session.hook("compaction", async (event) => {
      const output = await run("PreCompact", event.sessionID)
      rejectBlock("PreCompact", output)
      addContext(event, output.hookSpecificOutput?.additionalContext)
    })

    void observeStops(ctx, run, starts, controller.signal).catch((error) => {
      if (!controller.signal.aborted) console.warn(`[praxis-hooks] Event stream: ${error.message}`)
    })
    return () => controller.abort()
  },
}
