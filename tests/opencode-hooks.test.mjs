import assert from "node:assert/strict"
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import plugin from "../.opencode/plugins/praxis-hooks/server.js"

// Tests may run inside a Herdr pane: never send real notifications.
delete process.env.HERDR_SOCKET_PATH
delete process.env.HERDR_BIN_PATH

async function workspace(t, events = [], getSession = () => assert.fail("unexpected session lookup")) {
  const directory = await mkdtemp(join(tmpdir(), "praxis hooks "))
  t.after(() => rm(directory, { recursive: true, force: true }))
  const trace = join(directory, "trace.jsonl")
  const sessionHooks = new Map()
  const toolHooks = new Map()
  const startEvents = Promise.withResolvers()
  const finishEvents = Promise.withResolvers()
  const cleanup = await plugin.setup({
    location: { directory },
    session: {
      hook: (name, callback) => sessionHooks.set(name, callback),
      get: getSession,
    },
    tool: { hook: (name, callback) => toolHooks.set(name, callback) },
    event: {
      async *subscribe({ types }) {
        await startEvents.promise
        yield* events.filter((event) => types.includes(event.type))
        finishEvents.resolve()
      },
    },
  })
  t.after(async () => {
    cleanup()
    startEvents.resolve()
    await finishEvents.promise
  })

  return {
    directory, sessionHooks, toolHooks,
    async finishEvents() {
      startEvents.resolve()
      await finishEvents.promise
    },
    async dropIn(folder, event, name, body) {
      const path = join(directory, folder, event)
      await mkdir(path, { recursive: true })
      await writeFile(join(path, name), `#!/usr/bin/env bash\n${body}\n`, { mode: 0o755 })
    },
    async trace() {
      return (await readFile(trace, "utf8")).trim().split("\n").map(JSON.parse)
    },
  }
}

const record = `jq -c --arg project "$CLAUDE_PROJECT_DIR" '. + {project: $project}' >> trace.jsonl`

test("routes startup and prompts through both directories and adds their context", async (t) => {
  const ws = await workspace(t)
  await ws.dropIn(".agents/hook.d", "SessionStart", "10-start", `${record}
echo '{"hookSpecificOutput":{"additionalContext":"startup context"}}'`)
  await ws.dropIn(".agents/hooks.d", "UserPromptSubmit", "10-prompt", `input=$(cat)
${record} <<<"$input"
echo '{"hookSpecificOutput":{"additionalContext":"prompt context"}}'`)
  await ws.dropIn(".agent/hook.d", "UserPromptSubmit", "10-old", "exit 2")

  const prompt = { sessionID: "session-a", prompt: { text: "First" } }
  await ws.sessionHooks.get("prompt")(prompt)
  await ws.sessionHooks.get("prompt")({ sessionID: prompt.sessionID, prompt: { text: "Second" } })
  const request = { sessionID: prompt.sessionID, system: [], messages: [{ role: "user", metadata: prompt.metadata }] }
  await ws.sessionHooks.get("context")(request)

  const events = await ws.trace()
  assert.deepEqual(events.map((event) => event.hook_event_name), ["SessionStart", "UserPromptSubmit", "UserPromptSubmit"])
  assert.deepEqual(events.map((event) => event.prompt), [undefined, "First", "Second"])
  assert.equal(events[0].source, "startup")
  for (const event of events) {
    assert.equal(event.client, "opencode")
    assert.equal(event.session_id, prompt.sessionID)
    assert.equal(event.cwd, ws.directory)
    assert.equal(event.project, ws.directory)
  }
  assert.deepEqual(request.system.map((part) => part.text), ["startup context", "prompt context"])
})

test("blocks prompt admission and tool execution and observes successful results", async (t) => {
  const ws = await workspace(t)
  await ws.dropIn(".agents/hooks.d", "UserPromptSubmit", "10-guard", "echo 'prompt denied' >&2; exit 2")
  await ws.dropIn(".agents/hook.d", "PreToolUse", "10-deny", `
echo '{"hookSpecificOutput":{"permissionDecision":"deny","permissionDecisionReason":"tool denied"}}'`)
  await ws.dropIn(".agents/hooks.d", "PreToolUse", "20-allow", `
echo '{"hookSpecificOutput":{"permissionDecision":"allow"}}'`)
  await ws.dropIn(".agents/hooks.d", "PostToolUse", "10-log", record)

  const sessionID = "session-a"
  await assert.rejects(ws.sessionHooks.get("prompt")({ sessionID, prompt: { text: "blocked" } }), /prompt denied/)
  const tool = { sessionID, tool: "read", id: "call-a", input: { path: "notes.md" } }
  await assert.rejects(ws.toolHooks.get("execute.before")(tool), /tool denied/)
  await ws.toolHooks.get("execute.after")({ ...tool, status: "error", error: "read failed" })
  await ws.toolHooks.get("execute.after")({ ...tool, status: "completed", result: { content: "contents" } })

  const [result, ...rest] = await ws.trace()
  assert.equal(rest.length, 0)
  assert.equal(result.hook_event_name, "PostToolUse")
  assert.equal(result.tool_name, tool.tool)
  assert.equal(result.tool_use_id, tool.id)
  assert.deepEqual(result.tool_input, tool.input)
  assert.deepEqual(result.tool_response, { content: "contents" })
})

test("passes additional context to the compaction request", async (t) => {
  const ws = await workspace(t)
  await ws.dropIn(".agents/hooks.d", "PreCompact", "10-context", `${record}
echo '{"hookSpecificOutput":{"additionalContext":"compaction context"}}'`)
  const request = { sessionID: "session-a", system: [] }
  await ws.sessionHooks.get("compaction")(request)
  assert.deepEqual(request.system, [{ type: "text", text: "compaction context" }])
  assert.equal((await ws.trace())[0].hook_event_name, "PreCompact")
})

test("routes successful top-level and child completion only in this workspace", async (t) => {
  const events = []
  const ws = await workspace(t, events, ({ sessionID }) => ({
    location: { directory: ws.directory },
    parentID: sessionID === "child" ? "parent" : undefined,
  }))
  await ws.dropIn(".agents/hook.d", "Stop", "10-log", record)
  await ws.dropIn(".agents/hooks.d", "SubagentStop", "10-log", record)
  events.push(
    { type: "session.execution.succeeded", data: { sessionID: "parent" }, location: { directory: ws.directory } },
    { type: "session.execution.succeeded", data: { sessionID: "child" }, location: { directory: ws.directory } },
    { type: "session.execution.succeeded", data: { sessionID: "other" }, location: { directory: `${ws.directory}/other` } },
    { type: "session.execution.failed", data: { sessionID: "failed" } },
  )

  await ws.finishEvents()
  assert.deepEqual((await ws.trace()).map(({ hook_event_name, session_id }) => [hook_event_name, session_id]), [
    ["Stop", "parent"],
    ["SubagentStop", "child"],
  ])
})

async function fakeHerdr(t, directory) {
  const calls = join(directory, "herdr.jsonl")
  const bin = join(directory, "fake-herdr")
  await writeFile(bin, `#!/usr/bin/env bash\nprintf '%s\\0' "$@" | jq -cRs 'split("\\u0000")[:-1]' >> "${calls}"\n`, { mode: 0o755 })
  process.env.HERDR_SOCKET_PATH = join(directory, "herdr.sock")
  process.env.HERDR_BIN_PATH = bin
  t.after(() => {
    delete process.env.HERDR_SOCKET_PATH
    delete process.env.HERDR_BIN_PATH
  })
  return async (count) => {
    for (let i = 0; i < 100; i++) {
      const lines = await readFile(calls, "utf8").then((text) => text.trim().split("\n"), () => [])
      if (lines.length >= count) return lines.map(JSON.parse)
      await new Promise((resolve) => setTimeout(resolve, 20))
    }
    assert.fail(`expected ${count} Herdr notifications`)
  }
}

test("has the agent relay startup and prompt messages once, in the reply to the prompt they belong to", async (t) => {
  const ws = await workspace(t)
  await ws.dropIn(".agents/hook.d", "SessionStart", "10-greet", `echo '{"systemMessage":"\\n\\n👋 online"}'`)
  await ws.dropIn(".agents/hook.d", "UserPromptSubmit", "10-remind", `
jq -e '.prompt | test("remind")' >/dev/null && echo '{"systemMessage":"⏰ call Sam"}'
exit 0`)

  const prompts = ["hello", "remind me", "thanks"].map((text) => ({ sessionID: "session-a", prompt: { text } }))
  const systems = []
  for (const prompt of prompts) {
    await ws.sessionHooks.get("prompt")(prompt)
    const request = { sessionID: "session-a", system: [], messages: [{ role: "user", metadata: prompt.metadata }] }
    await ws.sessionHooks.get("context")(request)
    systems.push(request.system.map((part) => part.text).join("\n"))
  }

  assert.match(systems[0], /Start your reply to the current prompt with it, word for word/)
  assert.match(systems[0], /\n\n👋 online$/)
  assert.doesNotMatch(systems[1], /online/)
  assert.match(systems[1], /\n\n⏰ call Sam$/)
  assert.equal(systems[2], "")
})

test("shows warnings and messages that can't reach the chat as Herdr notifications", async (t) => {
  const ws = await workspace(t)
  const notifications = await fakeHerdr(t, ws.directory)
  await ws.dropIn(".agents/hook.d", "SessionStart", "10-greet", `echo '{"systemMessage":"hello"}'`)
  await ws.dropIn(".agents/hook.d", "UserPromptSubmit", "10-noisy", "cat >/dev/null; echo 'disk almost full' >&2")
  await ws.dropIn(".agents/hook.d", "PreToolUse", "10-guard", "echo 'no writes here' >&2; exit 2")
  await ws.dropIn(".agents/hook.d", "PostToolUse", "10-note", `echo '{"systemMessage":"\\n\\nformatted\\n   notes.md"}'`)

  await ws.sessionHooks.get("prompt")({ sessionID: "session-a", prompt: { text: "hi" } })
  const tool = { sessionID: "session-a", tool: "write", id: "c", input: {} }
  await assert.rejects(ws.toolHooks.get("execute.before")(tool))
  await ws.toolHooks.get("execute.after")({ ...tool, status: "completed", result: {} })

  const name = ws.directory.split("/").pop()
  await notifications(3)
  await new Promise((resolve) => setTimeout(resolve, 200))
  const sorted = (await notifications(3)).sort((a, b) => a[2].localeCompare(b[2]))
  assert.deepEqual(sorted.map((args) => [args[2], args[4]]), [
    [`${name} · PostToolUse`, "formatted\n   notes.md"],
    [`${name} · PreToolUse ⚠️`, "no writes here"],
    [`${name} · UserPromptSubmit ⚠️`, "disk almost full"],
  ])
  for (const args of sorted) {
    assert.deepEqual([...args.slice(0, 2), args[3], ...args.slice(5)],
      ["notification", "show", "--body", "--position", "top-right", "--sound", "none"])
  }
})

test("sends no Herdr notification outside Herdr", async (t) => {
  const ws = await workspace(t)
  const bin = join(ws.directory, "fake-herdr")
  await writeFile(bin, `#!/usr/bin/env bash\ntouch "${ws.directory}/called"\n`, { mode: 0o755 })
  process.env.HERDR_BIN_PATH = bin
  t.after(() => delete process.env.HERDR_BIN_PATH)
  await ws.dropIn(".agents/hook.d", "SessionStart", "10-warn", "echo 'something broke' >&2")
  await ws.sessionHooks.get("prompt")({ sessionID: "session-a", prompt: { text: "hi" } })
  await new Promise((resolve) => setTimeout(resolve, 200))
  await assert.rejects(readFile(join(ws.directory, "called")))
})
