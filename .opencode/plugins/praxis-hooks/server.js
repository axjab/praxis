import { execFile } from "node:child_process"
import { basename } from "node:path"
import { fileURLToPath } from "node:url"

const dispatcher = fileURLToPath(new URL("../../../hooks/dispatch.sh", import.meta.url))
const promptContextKey = "praxis.hooks.promptContext"
const promptMessageKey = "praxis.hooks.promptMessage"

// Events whose systemMessage the agent relays in its reply: OpenCode V2 plugins can't show text in the chat themselves.
const relayedEvents = new Set(["SessionStart", "UserPromptSubmit"])

// Warnings (block reasons, drop-in diagnostics) and messages that can't reach the chat go to the server log
// and, when OpenCode runs in a Herdr pane, to a Herdr notification.
function notify(directory, name, level, message) {
  const text = message.trim()
  if (!text) return
  const log = level === "info" ? console.info : console.warn
  log(`[praxis-hooks] ${name}: ${text}`)
  if (!process.env.HERDR_SOCKET_PATH) return
  const title = `${basename(directory)} · ${name}${level === "info" ? "" : " ⚠️"}`
  const args = ["notification", "show", title, "--body", text, "--position", "top-right", "--sound", "none"]
  execFile(process.env.HERDR_BIN_PATH || "herdr", args, { timeout: 5_000 }, (error) => {
    if (error) console.warn(`[praxis-hooks] Herdr notification failed: ${error.message}`)
  })
}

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
        notify(directory, name, "warn", blocked)
        resolve({ blocked })
        return
      }
      if (error) {
        notify(directory, name, "warn", stderr.trim() || error.message)
        resolve({})
        return
      }
      notify(directory, name, "warn", stderr)
      try {
        const output = stdout.trim() ? JSON.parse(stdout) : {}
        if (typeof output.systemMessage === "string") {
          if (relayedEvents.has(name)) console.info(`[praxis-hooks] ${name}: ${output.systemMessage}`)
          else notify(directory, name, "info", output.systemMessage)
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

function relayInstruction(messages) {
  const text = messages.filter((message) => typeof message === "string" && message.trim())
    .map((message) => message.trim()).join("\n\n")
  if (!text) return undefined
  return "Hook message for the user, who cannot see it otherwise. Start your reply to the current prompt"
    + " with it, word for word, then answer. Show it once: if you already showed it in this reply, don't repeat it."
    + `\n\n${text}`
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
      const first = !starts.has(event.sessionID)
      if (first) {
        starts.set(event.sessionID, run("SessionStart", event.sessionID, { source: "startup" }))
      }
      const start = await starts.get(event.sessionID)
      const output = await run("UserPromptSubmit", event.sessionID, { prompt: event.prompt.text })
      rejectBlock("UserPromptSubmit", output)
      const context = output.hookSpecificOutput?.additionalContext
      if (typeof context === "string") {
        event.metadata = { ...event.metadata, [promptContextKey]: context }
      }
      const relay = relayInstruction([first ? start?.systemMessage : undefined, output.systemMessage])
      if (relay) event.metadata = { ...event.metadata, [promptMessageKey]: relay }
    })

    await ctx.session.hook("context", async (event) => {
      const start = await starts.get(event.sessionID)
      const prompt = event.messages.findLast((message) => message.role === "user")
      addContext(event, start?.hookSpecificOutput?.additionalContext)
      addContext(event, prompt?.metadata?.[promptContextKey])
      addContext(event, prompt?.metadata?.[promptMessageKey])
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
