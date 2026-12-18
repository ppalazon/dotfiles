// Sends every tool call and tool result to the OpenAPPA runtime, and enforces its answer.
// The launcher passes the runtime address as OMP_WORKSPACE_APPA_URL and loads this file only when the guard is on.
// A missing address, an unreachable runtime, an unreadable answer, or a hook timeout blocks the call: silence never means yes.
import { spawn } from "node:child_process";
import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";

const REMEDY_TOOL = "mcp__appa__execute_remedy_plan";
const HOOK_TIMEOUT_MS = 15_000;
const MCP_TIMEOUT_MS = 15_000;

interface HookResult {
	code: number;
	stdout: string;
	stderr: string;
}

// One trajectory per root session: subagent calls share the taint of the session that started them.
let rootSessionId = "";

export default function (pi: ExtensionAPI) {
	const z = pi.zod;
	const url = process.env.OMP_WORKSPACE_APPA_URL ?? "";
	pi.setLabel("OpenAPPA guard");

	// What `appa hook` prints on stdout. Unknown fields pass through untouched.
	const HookOutput = z
		.object({
			decision: z.string().optional(),
			reason: z.string().optional(),
			error: z.string().optional(),
			permissionDecision: z.string().optional(),
			permissionDecisionReason: z.string().optional(),
			hookSpecificOutput: z
				.object({
					permissionDecision: z.string().optional(),
					permissionDecisionReason: z.string().optional(),
					updatedToolOutput: z.object({ output: z.string().optional(), isError: z.boolean().optional() }).passthrough().optional(),
				})
				.passthrough()
				.optional(),
		})
		.passthrough();
	type HookOutput = z.infer<typeof HookOutput>;

	// One JSON-RPC message of the runtime's MCP endpoint.
	const McpMessage = z
		.object({
			id: z.union([z.string(), z.number()]).optional(),
			error: z.unknown().optional(),
			result: z
				.object({
					isError: z.boolean().optional(),
					content: z.array(z.object({ type: z.string(), text: z.string().optional() }).passthrough()).optional(),
				})
				.passthrough()
				.optional(),
		})
		.passthrough();

	const runHook = (payload: object, args: string[] = []): Promise<HookResult> => {
		const { promise, resolve } = Promise.withResolvers<HookResult>();
		const child = spawn("appa", ["hook", ...args], {
			env: { PATH: process.env.PATH ?? "/usr/bin:/bin", HOME: process.env.HOME ?? "/home/omp", APPA_GATE: "1", APPA_RUNTIME_URL: url },
			stdio: ["pipe", "pipe", "pipe"],
		});
		let stdout = "";
		let stderr = "";
		const timer = setTimeout(() => {
			child.kill("SIGKILL");
			resolve({ code: -1, stdout, stderr: `appa hook timed out after ${HOOK_TIMEOUT_MS} ms` });
		}, HOOK_TIMEOUT_MS);
		child.stdout.on("data", chunk => (stdout += chunk));
		child.stderr.on("data", chunk => (stderr += chunk));
		child.on("error", error => resolve({ code: -1, stdout, stderr: `appa hook failed to start: ${error.message}` }));
		child.on("close", code => {
			clearTimeout(timer);
			resolve({ code: code ?? -1, stdout, stderr });
		});
		child.stdin.on("error", () => {});
		child.stdin.end(JSON.stringify(payload));
		return promise;
	};

	const stderrReason = (result: HookResult) => result.stderr.trim().replace(/^OpenAPPA hook blocked: /, "") || `appa hook exited ${result.code}`;

	// An empty answer is a plain release. Text that is not the expected JSON is an error, never a release.
	const readOutput = (result: HookResult): HookOutput | "unreadable" | undefined => {
		const text = result.stdout.trim();
		if (!text || text === "{}") return undefined;
		try {
			const parsed = HookOutput.safeParse(JSON.parse(text));
			return parsed.success ? parsed.data : "unreadable";
		} catch {
			return "unreadable";
		}
	};

	// Returns the block reason, or undefined when the runtime released the call.
	const callVerdict = (result: HookResult): string | undefined => {
		const out = readOutput(result);
		if (out === "unreadable") return `OpenAPPA guard: unreadable answer from the runtime: ${result.stdout.slice(0, 200)}`;
		const specific = out?.hookSpecificOutput;
		if ((specific?.permissionDecision ?? out?.permissionDecision) === "deny") {
			return specific?.permissionDecisionReason ?? out?.permissionDecisionReason ?? out?.reason ?? "denied by APPA policy";
		}
		if (result.code !== 0) return out?.error ?? stderrReason(result);
		if (out?.decision !== undefined && out.decision !== "allow") return out.reason ?? `unrecognized APPA decision: ${out.decision}`;
		return undefined;
	};

	// Returns replacement text for the result, or undefined to deliver it unchanged.
	const resultVerdict = (result: HookResult): { text: string; isError: boolean } | undefined => {
		const out = readOutput(result);
		if (out === "unreadable") return { text: "OpenAPPA guard: the runtime's answer was unreadable, so the result was withheld.", isError: true };
		const updated = out?.hookSpecificOutput?.updatedToolOutput;
		if (result.code === 0 && updated) return { text: updated.output ?? JSON.stringify(updated, null, 2), isError: updated.isError === true };
		if (result.code === 0 && (out === undefined || out.decision === undefined || out.decision === "allow")) return undefined;
		return { text: out?.reason ?? (result.code === 0 ? "tool result withheld by APPA policy" : stderrReason(result)), isError: true };
	};

	// PostToolUse must echo the exact input the runtime saw at PreToolUse.
	const sentInputs = new Map<string, Record<string, unknown>>();

	pi.on("session_start", async (event, ctx) => {
		if (ctx.agent.kind !== "main") return;
		rootSessionId = ctx.sessionManager.getSessionId();
		const resumed = "reason" in event && (event.reason === "resume" || event.reason === "fork" || event.reason === "reload");
		const result = await runHook({ session_id: rootSessionId, hook_event_name: "SessionStart", source: resumed ? "resume" : "startup", cwd: ctx.cwd });
		if (result.code !== 0) ctx.ui.notify(`OpenAPPA guard: ${stderrReason(result)}. Every tool call is blocked until the runtime answers.`, "error");
	});

	pi.on("tool_call", async (event, ctx) => {
		if (!url) return { block: true, reason: "OpenAPPA guard: OMP_WORKSPACE_APPA_URL is not set." };
		if (!rootSessionId) return { block: true, reason: "OpenAPPA guard: no session was registered with the runtime." };
		sentInputs.set(event.toolCallId, event.input);
		const result = await runHook({
			session_id: rootSessionId,
			hook_event_name: "PreToolUse",
			tool_use_id: event.toolCallId,
			tool_name: event.toolName,
			tool_input: event.input,
			cwd: ctx.cwd,
		});
		const reason = callVerdict(result);
		if (reason === undefined) return;
		sentInputs.delete(event.toolCallId);
		return { block: true, reason };
	});

	pi.on("tool_result", async (event, ctx) => {
		const input = sentInputs.get(event.toolCallId);
		if (input === undefined) return;
		sentInputs.delete(event.toolCallId);
		const output = event.content.flatMap(part => (part.type === "text" ? [part.text] : [])).join("\n");
		const result = await runHook({
			session_id: rootSessionId,
			hook_event_name: "PostToolUse",
			tool_use_id: event.toolCallId,
			tool_name: event.toolName,
			tool_input: input,
			tool_response: { output, isError: event.isError === true },
			cwd: ctx.cwd,
		});
		const replacement = resultVerdict(result);
		if (replacement === undefined) return;
		return { content: [{ type: "text", text: replacement.text }], isError: replacement.isError };
	});

	pi.on("agent_end", async (_event, ctx) => {
		if (ctx.agent.kind !== "main" || !rootSessionId) return;
		await runHook({ session_id: rootSessionId, hook_event_name: "Stop" }, ["--turn-end"]);
	});

	// The runtime's remedy tool is an MCP tool. Its blocking feedback names it as mcp__appa__execute_remedy_plan.
	let mcpSession: string | undefined;

	const mcp = async (body: object, sessionId?: string) => {
		const response = await fetch(`${url}/mcp`, {
			method: "POST",
			headers: {
				"content-type": "application/json",
				accept: "application/json, text/event-stream",
				...(sessionId ? { "mcp-session-id": sessionId } : {}),
			},
			body: JSON.stringify(body),
			signal: AbortSignal.timeout(MCP_TIMEOUT_MS),
		});
		if (!response.ok) throw new Error(`runtime answered HTTP ${response.status}`);
		const text = await response.text();
		const reply = text
			.split("\n")
			.filter(line => line.startsWith("data:") && line.slice(5).trim())
			.map(line => McpMessage.parse(JSON.parse(line.slice(5))))
			.find(message => message.id !== undefined);
		return { sessionId: response.headers.get("mcp-session-id") ?? sessionId, reply };
	};

	const callRemedy = async (args: object): Promise<string> => {
		if (!mcpSession) {
			const init = await mcp({
				jsonrpc: "2.0",
				id: 1,
				method: "initialize",
				params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "omp-workspace", version: "1" } },
			});
			if (!init.sessionId) throw new Error("runtime opened no MCP session");
			await mcp({ jsonrpc: "2.0", method: "notifications/initialized" }, init.sessionId);
			mcpSession = init.sessionId;
		}
		const { reply } = await mcp({ jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "execute_remedy_plan", arguments: args } }, mcpSession);
		if (!reply || reply.error !== undefined) throw new Error(JSON.stringify(reply?.error ?? "no answer"));
		const text = (reply.result?.content ?? []).map(part => part.text ?? "").join("\n");
		if (reply.result?.isError) throw new Error(text || "the runtime refused the plan");
		return text;
	};

	pi.registerTool({
		name: REMEDY_TOOL,
		label: "APPA remedy",
		description:
			"Execute one OpenAPPA remedy plan by the offer id that blocking feedback surfaced. Quote the id exactly. After it succeeds, propose the blocked call again with exactly the arguments the reply gives.",
		parameters: z.object({
			offer_id: z.string().optional(),
			label: z.object({ audience: z.array(z.string()).nullable().optional(), trust: z.string().nullable().optional() }).nullable().optional(),
			return_schema: z.unknown().optional(),
		}),
		async execute(_toolCallId, params) {
			const args = Object.fromEntries(Object.entries(params).filter(([, value]) => value !== undefined && value !== null));
			try {
				return { content: [{ type: "text", text: await callRemedy(args) }], details: {} };
			} catch (error) {
				mcpSession = undefined;
				throw new Error(`OpenAPPA remedy failed: ${error instanceof Error ? error.message : String(error)}`);
			}
		},
	});
}
