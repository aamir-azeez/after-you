import { ABILITY_KEY } from "../v2/protocol-physical-recording";
import { isObject } from "../protocol";
import { utcDay } from "./player-level";

/**
 * What the Fishing rod's catches pay (FISH_POLLEN). The game reels up a thing by a sum both sides can do from the record
 * alone (game/core/physical/abilities.gd catch_of), so the server prices each catch itself and trusts no amount from a phone.
 *
 * - The room adds up a turn's or a completed stage's catches as it freezes the facts those turns are paid from
 *   (turn-facts.ts `fish`), from the headers it already holds, so only a kept turn pays, once, with the turn's own claim key.
 * - The wallet pays them in that same credit (wallet.ts creditTurn), up to FISH_DAY_CAP a UTC day. The day's count is one row,
 *   written over each day, so a catch costs one more row written and no Durable Object request.
 */
/** The Pollen each thing sells for, by its number (player_copy.gd ABILITY_CATCHES lists the same ten). */
export const FISH_PRICES = Object.freeze([1, 1, 1, 2, 2, 2, 3, 3, 4, 5]);
/** The most catches pay in one UTC day: the one place it is set. */
export const FISH_DAY_CAP = 15;
export const FISHING_ROD_CODE = 7;
/** Ticks from the cast to the catch (abilities.gd REEL_TICKS): a turn that ended sooner caught nothing, one that ended on that very tick caught it. */
export const REEL_TICKS = 60;
/** Ticks between casts by level (ability_catalog.gd, 60, 45 and 30 s): casts closer than the rules allow pay nothing. */
const REST_TICKS = Object.freeze([1800, 1350, 900]);
/** One row, kept out of the history: the paid turn's own line carries the amount. */
const DAY_KEY = "fishday";
export const FISH_DAY_KIND = "fishday";

/** What a receipt says of the catches it sold: `left` is what the day still pays after it. */
export type FishReceipt = { earned: number; left: number };

export function catchOf(checkpointHash: string, slot: string, tick: number): number {
  return (parseInt(checkpointHash.slice(0, 6), 16) + tick * 7 + (slot === "p1" ? 5 : 0)) % FISH_PRICES.length;
}

type Fished = { checkpoint_hash: string; player_slot: string; duration_ticks: number };
/** What one kept turn's catches sell for, from its header; 0 for a turn with no rod. */
export function fishWorth(recording: Fished): number {
  const worn = (recording as unknown as Record<string, unknown>)[ABILITY_KEY];
  if (!isObject(worn) || worn.code !== FISHING_ROD_CODE || typeof worn.uses !== "string" || worn.uses === "") return 0;
  const rest = REST_TICKS[Number(worn.level) - 1] ?? REST_TICKS[0];
  let worth = 0, next = 0;
  for (const use of worn.uses.split(",")) {
    const tick = Number(use);
    if (!Number.isSafeInteger(tick) || tick < next || tick + REEL_TICKS > recording.duration_ticks) continue;
    worth += FISH_PRICES[catchOf(recording.checkpoint_hash, recording.player_slot, tick)];
    next = tick + rest;
  }
  return worth;
}

/** Sells `worth` of catches on the day of `at`, inside the credit's transaction: what the day's limit still allows. */
export function payFish(storage: DurableObjectStorage, worth: number, at: number, now: number): FishReceipt {
  const day = utcDay(at), row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_claims WHERE claim_key=?", DAY_KEY).toArray()[0];
  const kept = row ? JSON.parse(row.data) as { day: number; paid: number } : null;
  // A late claim for an earlier day than the row's counts on the row's day, so a day is never paid twice over.
  const current = kept !== null && kept.day >= day ? kept : { day, paid: 0 };
  const earned = Math.max(0, Math.min(worth, FISH_DAY_CAP - current.paid)), paid = current.paid + earned;
  if (earned > 0) storage.sql.exec("INSERT OR REPLACE INTO pollen_claims VALUES (?,?,0,?,?)", DAY_KEY, FISH_DAY_KIND, now, JSON.stringify({ day: current.day, paid }));
  return { earned, left: Math.max(0, FISH_DAY_CAP - paid) };
}
