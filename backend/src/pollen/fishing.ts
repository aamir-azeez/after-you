import table from "../../../game/content/fishing_catches.json";
import { ABILITY_KEY } from "../v2/protocol-physical-recording";
import { isObject } from "../protocol";
import { utcDay } from "./player-level";

/**
 * What the Fishing rod's catches pay (FISH_POLLEN). The game reels up a thing by a sum both sides can do from the record
 * alone (game/core/physical/abilities.gd catch_of), so the server prices each catch itself and trusts no amount from a phone.
 *
 * - The room adds up a turn's or a completed stage's catches as it freezes the facts those turns are paid from
 *   (turn-facts.ts `fish`), from the headers it already holds, so only a kept turn pays, once, with the turn's own claim key.
 * - The wallet pays them in that same credit (wallet.ts creditTurn), up to FISH_PAY's limits. The day's count is one row,
 *   written over each day, so a catch costs one more row written and no Durable Object request.
 * - A solo finish claim carries its kept turns' casts (soloFish), and the same credit pays them (wallet.ts creditSoloFish).
 * - The phone shows a catch's price as it comes up, by the same sums (game/services/fish_pay.gd) from FISH_PAY, which the
 *   capabilities hand it: so the numbers live only here.
 */
/**
 * `prices`: the Pollen each thing sells for, by its number, from the one list of catches the game reads too
 * (game/content/fishing_catches.json). The limits are set here only. `stage`, `game` (a room, or a solo run from its first turn) and `day` (UTC): the most a player's catches
 * pay in each.
 */
export const FISH_PAY = Object.freeze({ prices: Object.freeze(table.catches.map(thing => thing.pollen)), stage: 20, game: 50, day: 200 });
/** The capability while the catches pay (FISH_POLLEN), for a phone that reads the second set of abilities. */
export function fishCapability(asked: boolean, on: boolean): { fish_pay?: typeof FISH_PAY } { return asked && on ? { fish_pay: FISH_PAY } : {}; }
export const FISHING_ROD_CODE = 7;
/** Ticks from the cast to the catch (abilities.gd REEL_TICKS): a turn that ended sooner caught nothing, one that ended on that very tick caught it. */
export const REEL_TICKS = 60;
/** Ticks between casts by level (ability_catalog.gd, 60, 45 and 30 s): casts closer than the rules allow pay nothing. */
const REST_TICKS = Object.freeze([1800, 1350, 900]);
/** The day's count: one row, kept out of the history, as the paid turn's own line carries the amount. */
const DAY_KEY = "fishday";
/** What a receipt says of the catches it sold: `left` is what that UTC `day` still pays after it, `game` what the whole game's catches paid so far. */
export type FishReceipt = { earned: number; left: number; game: number; day: number };

export function catchOf(checkpointHash: string, slot: string, tick: number): number {
  return (parseInt(checkpointHash.slice(0, 6), 16) + tick * 7 + (slot === "p1" ? 5 : 0)) % FISH_PAY.prices.length;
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
    worth += FISH_PAY.prices[catchOf(recording.checkpoint_hash, recording.player_slot, tick)];
    next = tick + rest;
  }
  return worth;
}

/** What one player's catches in one stage's turns sell for, up to the stage's limit. */
export function stageFish(turns: readonly Fished[]): number { return Math.min(FISH_PAY.stage, turns.reduce((sum, turn) => sum + fishWorth(turn), 0)); }

/** A solo run's catches as its finish claim carries them: `game` names the run (its first turn's hash, so finishing it again is the same game). */
export type SoloFish = { game: string; worth: number };
const TURN = /^([a-f0-9]{6}):(p[01]):([123]):(\d{1,5}(?:,\d{1,5}){0,39})$/;
const MAX_STAGES = 16, MAX_STAGE_LENGTH = 700;
/**
 * A solo claim's `fish`, priced, or null when it is not {game, stages}. A stage is its rod turns joined by "/", each
 * "<checkpoint hash's first 6>:<pip>:<rod level>:<cast ticks>" with only the casts whose line came in.
 */
export function soloFish(value: unknown): SoloFish | null {
  if (!isObject(value) || Object.keys(value).length !== 2 || typeof value.game !== "string" || !/^[a-f0-9]{16}$/.test(value.game) || !Array.isArray(value.stages) || value.stages.length < 1 || value.stages.length > MAX_STAGES) return null;
  let worth = 0;
  for (const stage of value.stages) {
    if (typeof stage !== "string" || stage.length > MAX_STAGE_LENGTH) return null;
    const turns = stage.split("/").map(turn => TURN.exec(turn));
    if (!turns.every(turn => turn !== null)) return null;
    worth += stageFish(turns.map(([, checkpoint_hash, player_slot, level, uses]) => ({ checkpoint_hash, player_slot, duration_ticks: Infinity, [ABILITY_KEY]: { code: FISHING_ROD_CODE, level: Number(level), uses } })));
  }
  return { game: value.game, worth };
}

/** Sells `worth` of catches on the day of `at`, inside the credit's transaction: what the game (`paid` so far) and the day still allow. */
export function payFish(storage: DurableObjectStorage, worth: number, paid: number, at: number, now: number): FishReceipt {
  const day = utcDay(at), row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_claims WHERE claim_key=?", DAY_KEY).toArray()[0];
  const kept = row ? JSON.parse(row.data) as { day: number; paid: number } : null;
  // A late claim for an earlier day than the row's counts on the row's day, so a day is never paid twice over.
  const current = kept !== null && kept.day >= day ? kept : { day, paid: 0 };
  const earned = Math.max(0, Math.min(worth, FISH_PAY.game - paid, FISH_PAY.day - current.paid)), sold = current.paid + earned;
  if (earned > 0) storage.sql.exec("INSERT OR REPLACE INTO pollen_claims VALUES (?,'fishday',0,?,?)", DAY_KEY, now, JSON.stringify({ day: current.day, paid: sold }));
  return { earned, left: Math.max(0, FISH_PAY.day - sold), game: paid + earned, day: current.day };
}
