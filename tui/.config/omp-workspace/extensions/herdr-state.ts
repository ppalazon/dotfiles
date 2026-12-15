// Reports the main agent's state to the omp-workspace launcher, which relays it to Herdr.
// The launcher passes a write-only pipe as OMP_WORKSPACE_HERDR_FD; without it this does nothing.
import { writeSync } from "node:fs";
import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";

const IDLE_DEBOUNCE_MS = 250;

export default function (pi: ExtensionAPI) {
	const fd = Number(process.env.OMP_WORKSPACE_HERDR_FD);
	if (!Number.isInteger(fd) || fd < 3) return;
	pi.setLabel("Herdr state reporter");

	const blockers = new Set<string>();
	let active = false;
	let reported = "";
	let idleTimer: NodeJS.Timeout | undefined;

	// Reports are best effort: a closed pipe must never disturb the session.
	const send = (state: string, message?: string) => {
		const line = JSON.stringify({ state, message });
		if (line === reported) return;
		reported = line;
		try {
			writeSync(fd, `${line}\n`);
		} catch {}
	};

	const refresh = () => {
		clearTimeout(idleTimer);
		if (blockers.size) send("blocked", "Waiting for your decision");
		else if (active) send("working");
		else idleTimer = setTimeout(() => send("idle"), IDLE_DEBOUNCE_MS);
	};

	const block = (id: string) => {
		blockers.add(id);
		refresh();
	};
	const unblock = (id: string) => {
		blockers.delete(id);
		refresh();
	};

	pi.on("session_start", (_event, ctx) => {
		if (ctx.agent.kind === "main") send("idle");
	});
	pi.on("agent_start", (_event, ctx) => {
		if (ctx.agent.kind !== "main") return;
		active = true;
		refresh();
	});
	pi.on("turn_start", (_event, ctx) => {
		if (ctx.agent.kind !== "main") return;
		active = true;
		refresh();
	});
	pi.on("agent_end", (_event, ctx) => {
		if (ctx.agent.kind !== "main") return;
		active = false;
		refresh();
	});
	pi.on("tool_call", (event, ctx) => {
		if (ctx.agent.kind === "main" && event.toolName === "ask") block(`call:${event.toolCallId}`);
	});
	pi.on("tool_result", (event, ctx) => {
		if (ctx.agent.kind === "main" && event.toolName === "ask") unblock(`call:${event.toolCallId}`);
	});
	pi.on("tool_approval_requested", (event, ctx) => {
		if (ctx.agent.kind === "main") block(`approval:${event.approvalId}`);
	});
	pi.on("tool_approval_resolved", (event, ctx) => {
		if (ctx.agent.kind === "main") unblock(`approval:${event.approvalId}`);
	});
	pi.on("session_shutdown", () => clearTimeout(idleTimer));
}
