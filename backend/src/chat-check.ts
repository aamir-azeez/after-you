import { flags, type ServerVars } from "./flags";
import { isObject } from "./protocol";
import { logWarning } from "./log";

/**
 * The meaning check on typed chat, after the word filters (chat-filter.ts), on every message, friends and strangers:
 * - Under 13: Cloudflare Workers AI Llama Guard 3 8B (our own server, free), when CONFIG lists TYPED_CHAT_AI and the Worker
 *   has the `AI` binding (wrangler.jsonc "ai"). Never OpenAI.
 * - 13 and over: OpenAI's moderation endpoint (omni-moderation-latest) first, when CONFIG lists TYPED_CHAT_OPENAI and the
 *   secret OPENAI_MODERATION_KEY is set; only the message text is sent: no id, name or room. If OpenAI errors, times out
 *   or is over its limit: Llama Guard, but only while more than half of the day's Cloudflare neurons are left (one daily
 *   counter in the safety inbox, SafetyInbox.takeCheck).
 * - Fails closed: with no verdict from any layer (both failed, timed out, paused or out of budget; for under 13 Llama
 *   Guard alone), the player's typed message is held (503 chat_check_unavailable, typed-chat-routes.ts) whenever a check
 *   is switched on (checkRequired), and quick chat still works. The word filters and the contact block run first, unchanged.
 *
 * Each layer that fails pauses itself in this isolate for PAUSE_MS (a rate limit's Retry-After, up to an hour) and logs
 * `typed_chat_check_fallback` with a layer and a reason code only (counted in fallbackCounts): never the text, the reply
 * or the upstream message. The wait is network time, which the Worker's CPU limit does not count.
 */
export const GUARD_MODEL = "@cf/meta/llama-guard-3-8b";
export const CHECK_TIMEOUT_MS = 2000;
export const PAUSE_MS = 10 * 60_000;
export type CheckVerdict = "safe" | "unsafe" | "unchecked";
/** What the layers together said: `meaning` when an unsafe answer also counts for the suspicion record (safety.ts SusKind "meaning"). */
export type Moderated = { verdict: CheckVerdict; meaning: boolean };
export const OPENAI_URL = "https://api.openai.com/v1/moderations", OPENAI_MODEL = "omni-moderation-latest";
type AiBinding = { run(model: string, input: Record<string, unknown>): Promise<unknown> };

let pausedUntil = 0, openaiPausedUntil = 0;
/** Fallbacks since this isolate started, by "layer:reason" (also logged, one line each). */
export const fallbackCounts: Record<string, number> = {};
/** For tests: forget a pause and the counts. */
export function resetCheckPause(): void { pausedUntil = 0; openaiPausedUntil = 0; for (const key of Object.keys(fallbackCounts)) delete fallbackCounts[key]; }
function noteFallback(layer: "cloudflare" | "openai", reason: string): void {
  fallbackCounts[layer + ":" + reason] = (fallbackCounts[layer + ":" + reason] ?? 0) + 1;
  logWarning("typed_chat_check_fallback", { layer, reason });
}

function binding(env: ServerVars): AiBinding | null {
  const ai = env.AI;
  return ai && typeof ai.run === "function" ? ai : null;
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
  noteFallback("cloudflare", reason);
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

/** Whether OpenAI's layer would run now: the flag, the key and no pause. */
export function openaiAvailable(env: ServerVars, now = Date.now()): boolean {
  return flags.typedChatOpenai(env) && typeof env.OPENAI_MODERATION_KEY === "string" && env.OPENAI_MODERATION_KEY.length > 0 && now >= openaiPausedUntil;
}
/** Whether a check is switched on for this sender, so a message with no verdict must be held (fail closed). */
export function checkRequired(env: ServerVars, under13: boolean): boolean {
  return flags.typedChatAi(env) || (!under13 && flags.typedChatOpenai(env));
}
function openaiFallback(reason: "rate_limited" | "timeout" | "error" | "unknown_reply", now: number, waitMs = PAUSE_MS): "unchecked" {
  openaiPausedUntil = now + Math.min(Math.max(waitMs, PAUSE_MS), 3_600_000);
  noteFallback("openai", reason);
  return "unchecked";
}
/** OpenAI's categories that also count for the suspicion record: sexual/minors and every self-harm one. */
export const isSafetyCategory = (name: string): boolean => name === "sexual/minors" || name.startsWith("self-harm");
/** The text alone goes to OpenAI. Any flagged category blocks. */
async function openaiCheck(env: ServerVars, said: string, now: number): Promise<Moderated> {
  const unchecked: Moderated = { verdict: "unchecked", meaning: false };
  const controller = new AbortController(), timer = setTimeout(() => controller.abort(), CHECK_TIMEOUT_MS);
  try {
    const response = await fetch(OPENAI_URL, { method: "POST", signal: controller.signal,
      headers: { "Content-Type": "application/json", Authorization: "Bearer " + env.OPENAI_MODERATION_KEY },
      body: JSON.stringify({ model: OPENAI_MODEL, input: said }) });
    if (response.status === 429) { openaiFallback("rate_limited", now, (Number(response.headers.get("retry-after")) || 0) * 1000); return unchecked; }
    if (!response.ok) { openaiFallback("error", now); return unchecked; }
    const body: unknown = await response.json(), result = isObject(body) && Array.isArray(body.results) ? body.results[0] : undefined;
    if (!isObject(result) || typeof result.flagged !== "boolean" || !isObject(result.categories)) { openaiFallback("unknown_reply", now); return unchecked; }
    if (!result.flagged) return { verdict: "safe", meaning: false };
    return { verdict: "unsafe", meaning: Object.entries(result.categories).some(([name, on]) => on === true && isSafetyCategory(name)) };
  } catch (error) {
    openaiFallback(error instanceof Error && error.name === "AbortError" ? "timeout" : "error", now); return unchecked;
  } finally { clearTimeout(timer); }
}
/**
 * Every layer in order for one message from a player of known age: our own check, then (13 and over only) OpenAI.
 * "unchecked" when neither answered.
 */
export async function moderate(env: Env & ServerVars, said: string, under13: boolean, now = Date.now()): Promise<Moderated> {
  if (!under13 && openaiAvailable(env, now)) {
    const first = await openaiCheck(env, said, now);
    if (first.verdict !== "unchecked") return first;
  }
  // Our own check: always for under 13; for 13 and over only as the backup, while more than half the day's allowance is left.
  if (!checkAvailable(env, now)) return { verdict: "unchecked", meaning: false };
  try { if (!await env.SAFETY_INBOX.getByName("moderation-v1").takeCheck(!under13, now)) { noteFallback("cloudflare", "budget_reserved"); return { verdict: "unchecked", meaning: false }; } }
  catch { if (!under13) return { verdict: "unchecked", meaning: false }; }
  const own = await meaningCheck(env, said, now);
  return { verdict: own, meaning: own === "unsafe" };
}
