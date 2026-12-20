import { flags, type ServerVars } from "./flags";
import { isObject } from "./protocol";
import { logWarning } from "./log";

/**
 * The meaning check on typed chat: Cloudflare Workers AI's Llama Guard 3 8B, run after the word filters
 * (chat-filter.ts) on messages to players who are not friends, and on friends' too with TYPED_CHAT_AI_FRIENDS.
 * Off unless CONFIG lists TYPED_CHAT_AI and the Worker has the `AI` binding (wrangler.jsonc "ai").
 *
 * Fails open: an error, a reply it cannot read, or no answer within CHECK_TIMEOUT_MS lets the message go on the word
 * filters alone and pauses checks in this isolate for PAUSE_MS, so a used-up free allowance (10,000 neurons a day on
 * Workers Free, after which requests fail) costs one failed call per isolate per pause. Each fallback logs
 * `typed_chat_check_fallback` with a reason code only: never the text, the reply or the upstream message.
 * The wait is network time, which the Worker's CPU limit does not count.
 */
export const GUARD_MODEL = "@cf/meta/llama-guard-3-8b";
export const CHECK_TIMEOUT_MS = 2000;
export const PAUSE_MS = 10 * 60_000;
export type CheckVerdict = "safe" | "unsafe" | "unchecked";
type AiBinding = { run(model: string, input: Record<string, unknown>): Promise<unknown> };

let pausedUntil = 0;
/** For tests: forget a pause. */
export function resetCheckPause(): void { pausedUntil = 0; }

function binding(env: ServerVars): AiBinding | null {
  const ai = (env as { AI?: unknown }).AI;
  return isObject(ai) && typeof (ai as { run?: unknown }).run === "function" ? ai as unknown as AiBinding : null;
}

/** Whether a check would run now: the flag, the binding, and no pause. */
export function checkAvailable(env: ServerVars, now = Date.now()): boolean {
  return flags.typedChatAi(env) && binding(env) !== null && now >= pausedUntil;
}

/** Llama Guard's answer: `{ response: "safe" | "unsafe\nS1,..." }`, or an object with `safe`; null when neither. */
export function readVerdict(reply: unknown): "safe" | "unsafe" | null {
  const response = isObject(reply) ? reply.response : undefined;
  if (isObject(response) && typeof response.safe === "boolean") return response.safe ? "safe" : "unsafe";
  if (typeof response !== "string") return null;
  const said = response.trim().toLowerCase();
  return said.startsWith("unsafe") ? "unsafe" : said.startsWith("safe") ? "safe" : null;
}

function fallback(reason: "error" | "timeout" | "unknown_reply", now: number): "unchecked" {
  pausedUntil = now + PAUSE_MS;
  logWarning("typed_chat_check_fallback", { reason });
  return "unchecked";
}

/** The check of one message: "unchecked" when it is off, paused or failed. */
export async function meaningCheck(env: ServerVars, text: string, now = Date.now()): Promise<CheckVerdict> {
  const ai = binding(env);
  if (ai === null || !checkAvailable(env, now)) return "unchecked";
  let timer: ReturnType<typeof setTimeout> | null = null;
  const late = new Promise<"timeout">(resolve => { timer = setTimeout(() => resolve("timeout"), CHECK_TIMEOUT_MS); });
  try {
    const reply = await Promise.race([ai.run(GUARD_MODEL, { messages: [{ role: "user", content: text }], max_tokens: 16, temperature: 0 }), late]);
    if (reply === "timeout") return fallback("timeout", now);
    return readVerdict(reply) ?? fallback("unknown_reply", now);
  } catch { return fallback("error", now); } finally { if (timer !== null) clearTimeout(timer); }
}
