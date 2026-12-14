import { createHmac } from "node:crypto";
import { flagOn, FLAG_VARS, type ServerVars } from "./flags";

/**
 * Internal balancing events, written to the BALANCE Workers Analytics Engine dataset (wrangler.jsonc) and read only by
 * claude-20261010\tools\balance-report.ps1. They never reach the game and cost no row. One bounded exception: a refused
 * open-games room (room-limit.ts) asks the player's Durable Object for the paid tag, one request per refused hit, only
 * while BALANCE_EVENTS is on, held open by the request's waitUntil and never on the response path.
 *
 * Every write is a no-op without the BALANCE binding or while BALANCE_EVENTS is off (the default), never throws and never
 * waits: the caller's request carries on whatever happens here. A point's index is a salted hash of the player id, never
 * the id; its first two blobs are the kind and `paid` or `free` (Full Journey active, or money ever spent: Player.paidNow, the one rule), then the
 * kind's own blobs and doubles as laid out by the helpers below. Analytics Engine keeps 20 blobs and 20 doubles a point.
 */
export type BalanceEnv = ServerVars & { BALANCE?: { writeDataPoint(point: { indexes?: string[]; blobs?: string[]; doubles?: number[] }): void } };

export type BalanceKind = "earn" | "spend" | "purchase" | "limit_hit" | "turn_gap" | "room_dead" | "stage_try" | "queue_wait" | "queue_none";
/** The limits a `limit_hit` names: the duels queue and friends queue caps (the queue branch calls these), the friend cap and the open games cap. */
export type LimitMode = "duel_queue" | "friend_queue" | "friends" | "open_games";
/** The queues a wait or an empty result is noted for. */
export type QueueMode = "duels" | "friends";

export function balanceOn(env: ServerVars): boolean { return flagOn(env, FLAG_VARS.balanceEvents); }

/** The player's index: a keyed hash, so the id is never stored and the same player joins up across events. */
function indexOf(env: ServerVars, player: string): string {
  return createHmac("sha256", "after-you-balance:" + (env.POLLEN_SECRET ?? "")).update(player).digest("hex").slice(0, 32);
}

/** How a caller says whether the player is paid: a value, or a function (read only when the events are on) that may answer later. */
export type PaidTag = boolean | (() => boolean | Promise<boolean>);

/** Analytics Engine takes 20 blobs and 20 doubles, 16 KB of blobs a point: every point is cut to fit, so no caller can make a write fail. */
const MAX_FIELDS = 20, MAX_BLOB = 128;
const fit = (blobs: readonly string[], doubles: readonly number[]) => ({
  blobs: blobs.slice(0, MAX_FIELDS - 2).map(blob => String(blob).slice(0, MAX_BLOB)),
  doubles: doubles.slice(0, MAX_FIELDS - 1).map(value => (Number.isFinite(value) ? value : 0)),
});

/**
 * How many events one written point stands for. The routine per-turn kinds are sampled 1 in N so the free plan's
 * points a day last; every other kind is written 1 in 1. The weight is the last double (WEIGHT_SLOT, zero-padded
 * before it), so claude-20261010\tools\balance-report.ps1 multiplies each point back up by it.
 */
export const SAMPLE_RATE: Partial<Record<BalanceKind, number>> = { turn_gap: 10, stage_try: 10 };
export const WEIGHT_SLOT = MAX_FIELDS - 1;

/**
 * The sampling decision: a hash of the point's own key (the player's index, its kind, blobs and doubles), so a retry
 * of the same call makes the same choice and nothing depends on Math.random. True means the point is written.
 */
export function sampled(kind: BalanceKind, index: string, blobs: readonly string[], doubles: readonly number[]): boolean {
  const rate = SAMPLE_RATE[kind] ?? 1;
  if (rate <= 1) return true;
  const hex = createHmac("sha256", "after-you-balance-sample").update([index, kind, ...blobs, ...doubles].join("|")).digest("hex");
  return parseInt(hex.slice(0, 8), 16) % rate === 0;
}

/** The one writer. A paid tag that is still being worked out is waited for off the request: nothing here is ever awaited by a caller. */
export function note(env: BalanceEnv, kind: BalanceKind, player: string, paid: PaidTag, blobs: readonly string[] = [], doubles: readonly number[] = []): void {
  try {
    const dataset = env.BALANCE;
    if (!dataset || !balanceOn(env)) return;
    const index = indexOf(env, player);
    if (!sampled(kind, index, blobs, doubles)) return;
    const weight = SAMPLE_RATE[kind] ?? 1;
    const write = (isPaid: boolean) => { try { const fitted = fit(blobs, doubles); const padded = [...fitted.doubles]; while (padded.length < WEIGHT_SLOT) padded.push(0); dataset.writeDataPoint({ indexes: [index], blobs: [kind, isPaid ? "paid" : "free", ...fitted.blobs], doubles: [...padded, weight] }); } catch { /* never worth a failed request */ } };
    const tag = typeof paid === "function" ? paid() : paid;
    if (typeof tag === "boolean") write(tag); else tag.then(write, () => write(false));
  } catch { /* never worth a failed request */ }
}

/** Pollen or Fruits earned (blobs: currency, source). */
export const noteEarn = (env: BalanceEnv, player: string, paid: PaidTag, currency: "pollen" | "fruits", source: string, amount: number) =>
  note(env, "earn", player, paid, [currency, source], [amount]);
/** Pollen or Fruits spent (blobs: currency, what was bought, its id). */
export const noteSpend = (env: BalanceEnv, player: string, paid: PaidTag, currency: "pollen" | "fruits", kind: string, id: string, cost: number) =>
  note(env, "spend", player, paid, [currency, kind, id], [cost]);
/** Money spent on a bundle (blobs: bundle, currency; doubles: US cents, amount credited). Always paid. */
export const notePurchase = (env: BalanceEnv, player: string, bundle: string, currency: "pollen" | "fruits", usdCents: number, amount: number) =>
  note(env, "purchase", player, true, [bundle, currency], [usdCents, amount]);
/** A limit that refused something (blobs: mode). */
export const noteLimitHit = (env: BalanceEnv, player: string, paid: PaidTag, mode: LimitMode) => note(env, "limit_hit", player, paid, [mode]);
/** Milliseconds from the partner's last turn landing to this reply (blobs: level). */
export const noteTurnGap = (env: BalanceEnv, player: string, paid: PaidTag, level: string, ms: number) => note(env, "turn_gap", player, paid, [level], [ms]);
/** A room closed before its last stage (blobs: level; doubles: the stage it was on, the stages it has). */
export const noteRoomDead = (env: BalanceEnv, player: string, paid: PaidTag, level: string, stageIndex: number, stages: number) =>
  note(env, "room_dead", player, paid, [level], [stageIndex, stages]);
/** A stage's accepted turn with the tries it took, or a player leaving it (blobs: level, stage; doubles: tries, gave_up 0 or 1). A player's last point names the stage they quit at. */
export const noteStageTry = (env: BalanceEnv, player: string, paid: PaidTag, level: string, stage: string, tries: number, gaveUp: boolean) =>
  note(env, "stage_try", player, paid, [level, stage], [tries, gaveUp ? 1 : 0]);
/** Queue call sites, stubs for the queue branch: a matched wait, and a queue that ended with no match (doubles: ms waited). */
export const noteQueueWait = (env: BalanceEnv, player: string, paid: PaidTag, mode: QueueMode, waitedMs: number) => note(env, "queue_wait", player, paid, [mode], [waitedMs]);
export const noteQueueNone = (env: BalanceEnv, player: string, paid: PaidTag, mode: QueueMode, waitedMs: number) => note(env, "queue_none", player, paid, [mode], [waitedMs]);
