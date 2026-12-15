import { RATES } from "./pollen/rates";
import { halfUp } from "./pollen/earn";
import { isObject } from "./protocol";
import { PLAYER_STATS_TABLES } from "./storage-schema";
import { fullJourneyUntil } from "./pollen/wallet";
import { PLAYER_LEVEL_RULES, SOLO_REPEAT_POLLEN, SOLO_REPEAT_POLLEN_CAP, SOLO_REPEAT_XP_CAP, addXp, levelOf, utcDay, type XpReceipt } from "./pollen/player-level";
import { CHAPTERS } from "./v2/chapters";

/**
 * A player's stats (PLAYER_STATS): one lazy row in the Player's own storage, kept by the credits that already run,
 * so it costs no Player request and one written row per credited call.
 *
 * - A together turn adds its ticks to `time_ticks` (Player.creditTurn). Its key is `t:<room>:<hash>`.
 * - A together clear adds a game, a play of its level and, when the room passes the run's ticks, a best time
 *   (Player.creditTurn on the finishing turn, creditTogetherClear for the partner). Both paths may reach the same
 *   player for one room, so the game is kept once by its key `c:<room>`; a best time is a minimum, so a repeat only improves it.
 * - A solo clear adds a solo game, the phone's ticks to `time_ticks` and a play (Player.creditSoloClear). Solo never sets `best`.
 * - A solo finish the phone claims with a `finish` id (noteSolo, SOLO_REPEAT_XP): counted once by `f:<finish>`. One that completes the level's stages is a first
 *   clear and pays as above; one that finds every stage already in the mask is a repeat: it pays `xp.replay` a stage (a quarter of a first clear) with no day bonus,
 *   counts only toward the day's repeat XP (`rep_day`, `rep_xp`, at most SOLO_REPEAT_XP_CAP a UTC day) and adds no game, play or ticks (the tally counts those).
 *   The receipt's `xp.note` says "repeat", or "cap" when the XP cap cut or ended the pay (a Pollen-only cap stays "repeat"). Off, a repeat pays nothing.
 * - A solo tally (noteTally) is the phone's own count of its solo play since its last confirmed send: ticks, and plays per level (each a solo game). It rides on a
 *   clear-claims request, counted once by its sequence number (`y:<seq>`), bounded by the real time since the last tally (`tally_at`) and by the known levels,
 *   and feeds these counters only: it pays no XP, Pollen or anything else.
 * - A duel adds `duels` and, for the winner, `duel_wins`, once per duel by `d:<duel>`.
 * - `fj_since` is the first moment a write here saw an active Full Journey end (pollen/wallet.ts fj_until).
 *
 * - PLAYER_LEVELS adds XP in the same writes (pollen/player-level.ts), per stage: `stages[level]` is a bitmask of the stages (by index in the
 *   chapter's stage list, at most 8) this player has finished. A stage-closing turn of theirs (role "b", counted once by its `t:` key) pays +40 for a
 *   stage not in the mask, else +10; the chapter's clear (`c:` key, which the partner's claim reaches too) pays +40 for every stage still not in the
 *   mask, so the partner's stages come in at the end of the chapter; a solo clear pays every stage of its level the same way. The first payment of
 *   each UTC day (`xp_day`) adds +30; a duel counted once by its `d:` key +25, and a duel won on time +50 more, once by its `x:` key,
 *   times the share the Pollen win bonus paid for it (100, 50, 25 percent for the 1st, 2nd and 3rd win over one pair in a week; 0 past the weekly limit). A retried claim finds its key and gives 0. Off, `xp`, `xp_day` and
 *   `stages` stay empty.
 *
 * `seen` keeps the last few keys so a retried claim counts once; a retry older than that counts again, which stays
 * a rare small drift, never a loss. Lifetime Pollen, Fruits and money spent are not here: they are read from the wallet
 * and the purse (Player.playerStats). Stats are the player's own record, never an authority: nothing pays from them.
 */
export type StatsRow = {
  v: 1; xp: number; xp_day: number; stages: Record<string, number>; time_ticks: number; games: number; solo_games: number; duels: number; duel_wins: number; fj_since: number;
  plays: Record<string, number>; best: Record<string, number>; seen: string[]; tally_at?: number; /** The UTC day of `rep_xp`, and the repeat XP paid that day (both or neither). */ rep_day?: number; rep_xp?: number; /** The repeat Pollen paid on `rep_day` (SOLO_REPEAT_POLLEN_CAP at most); absent until one is paid. */ rep_pollen?: number;
};
/** What the Player hands out (B3's profile read shows `favourite_level` to others): no keys, no counters of retries. */
export type StatsView = {
  schema_version: 1; time_ticks: number; games: number; solo_games: number; duels: number; duel_wins: number;
  fj_since: number | null; favourite_level: string | null; best: Record<string, number>;
};

const TABLE = PLAYER_STATS_TABLES[0];
const SEEN_KEPT = 16, MAX_LEVELS = 64, MAX_TICKS = 4_000_000_000, MAX_XP = 1_000_000, MAX_STAGES = 8, MAX_TIME = 8_640_000_000_000_000;
const LEVEL = /^[a-z0-9-]{1,40}$/, KEY = /^[a-z]:[A-Za-z0-9_:-]{1,60}$/;
const known = new WeakMap<DurableObjectStorage, boolean>();

const count = (value: unknown, max = Number.MAX_SAFE_INTEGER): value is number => typeof value === "number" && Number.isSafeInteger(value) && value >= 0 && value <= max;
const levelMap = (value: unknown): value is Record<string, number> => isObject(value) && Object.keys(value).length <= MAX_LEVELS &&
  Object.entries(value).every(([level, n]) => LEVEL.test(level) && count(n, MAX_TICKS));

const maskMap = (value: unknown): value is Record<string, number> => isObject(value) && Object.keys(value).length <= MAX_LEVELS &&
  Object.entries(value).every(([level, n]) => LEVEL.test(level) && count(n, 255));

export function validStats(value: unknown): value is StatsRow {
  const extras = ["tally_at", "rep_day", "rep_xp", "rep_pollen"].filter(name => isObject(value) && Object.hasOwn(value, name));
  return isObject(value) && Object.keys(value).length === 13 + extras.length && (!extras.includes("tally_at") || count(value.tally_at, MAX_TIME)) &&
    extras.includes("rep_day") === extras.includes("rep_xp") && (!extras.includes("rep_day") || count(value.rep_day) && count(value.rep_xp, SOLO_REPEAT_XP_CAP)) && (!extras.includes("rep_pollen") || extras.includes("rep_day") && count(value.rep_pollen, SOLO_REPEAT_POLLEN_CAP)) && value.v === 1 && count(value.xp, MAX_XP) && count(value.xp_day) && maskMap(value.stages) && count(value.time_ticks) && count(value.games) && count(value.solo_games) &&
    count(value.duels) && count(value.duel_wins) && count(value.fj_since, MAX_TIME) && levelMap(value.plays) && levelMap(value.best) &&
    Array.isArray(value.seen) && value.seen.length <= SEEN_KEPT && value.seen.every(key => typeof key === "string" && KEY.test(key));
}
const blank = (): StatsRow => ({ v: 1, xp: 0, xp_day: 0, stages: {}, time_ticks: 0, games: 0, solo_games: 0, duels: 0, duel_wins: 0, fj_since: 0, plays: {}, best: {}, seen: [] });

function present(storage: DurableObjectStorage): boolean {
  let found = known.get(storage);
  if (found === undefined) {
    found = storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", TABLE.name).toArray().length > 0;
    known.set(storage, found);
  }
  return found;
}
/** The stored row, or a blank one. A row that fails its check throws, so a damaged row is never written over. */
function read(storage: DurableObjectStorage): StatsRow {
  if (!present(storage)) return blank();
  const row = storage.sql.exec<{ data: string }>("SELECT data FROM player_stats WHERE id=1").toArray()[0];
  if (!row) return blank();
  const value: unknown = JSON.parse(row.data);
  // A row written before PLAYER_LEVELS has no xp keys: it reads as no XP.
  if (isObject(value) && value.v === 1) for (const [key, blankValue] of [["xp", 0], ["xp_day", 0], ["stages", {}]] as const) if (!Object.hasOwn(value, key)) Object.assign(value, { [key]: structuredClone(blankValue) });
  if (!validStats(value)) throw new Error("unsupported_player_stats");
  return value;
}

/** Runs `change` on the row and writes it once, only when it changed something. `change` returns whether it did. */
function mutate(storage: DurableObjectStorage, now: number, change: (row: StatsRow) => boolean): void {
  storage.transactionSync(() => {
    const row = read(storage);
    if (!change(row)) return;
    if (row.fj_since === 0) { const until = fullJourneyUntil(storage); if (until > now) row.fj_since = now; }
    if (!present(storage)) {
      storage.sql.exec(TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
      known.delete(storage);
    }
    storage.sql.exec("INSERT INTO player_stats (id, data) VALUES (1, ?) ON CONFLICT(id) DO UPDATE SET data=excluded.data", JSON.stringify(row));
  });
}
/** Notes `key` as counted; false when it already was. */
function first(row: StatsRow, key: string): boolean {
  if (row.seen.includes(key)) return false;
  row.seen.push(key);
  if (row.seen.length > SEEN_KEPT) row.seen.shift();
  return true;
}
const ticksOf = (value: unknown): number | null => count(value, MAX_TICKS) ? value : null;
const play = (row: StatsRow, level: string): void => {
  // A chapter past the bound is not counted rather than dropping another: levels are a short fixed list.
  if (level in row.plays || Object.keys(row.plays).length < MAX_LEVELS) row.plays[level] = (row.plays[level] ?? 0) + 1;
};

/** Adds a turn's ticks once per turn. */
function addTurn(row: StatsRow, turn: { room_id: string; recording_hash: string; ticks: number }): boolean {
  const ticks = ticksOf(turn.ticks);
  if (ticks === null || !first(row, `t:${turn.room_id}:${turn.recording_hash.slice(0, 12)}`)) return false;
  row.time_ticks = Math.min(MAX_TIME, row.time_ticks + ticks);
  return true;
}
/** Adds a finished chapter: a game and a play once per room, and the best time when `run_ticks` beats it (also when the game was counted before). */
function addClear(row: StatsRow, clear: { room_id: string; level_id: string; run_ticks?: number }, paid?: () => void): boolean {
  if (!LEVEL.test(clear.level_id)) return false;
  const ticks = clear.run_ticks === undefined ? null : ticksOf(clear.run_ticks);
  let changed = false;
  if (first(row, `c:${clear.room_id}`)) { paid?.(); row.games++; play(row, clear.level_id); changed = true; }
  if (ticks !== null && ticks > 0 && (row.best[clear.level_id] === undefined ? Object.keys(row.best).length < MAX_LEVELS : ticks < row.best[clear.level_id])) { row.best[clear.level_id] = ticks; changed = true; }
  return changed;
}
const stagesOf = (level: string): number => Math.min(MAX_STAGES, CHAPTERS.find(row => row.adapter.key.level_id === level)?.adapter.stages.length ?? 1);
/** A stage's bit in its level's mask: its place in the chapter's stage list (a level or stage the registry does not know is bit 0). */
const stageBit = (level: string, stage: string): number => {
  const index = CHAPTERS.find(row => row.adapter.key.level_id === level)?.adapter.stages.findIndex(entry => entry.id === stage) ?? -1;
  return index < 0 || index >= MAX_STAGES ? 1 : 1 << index;
};
/** What one write gave: XP so far in this write, as the receipt will say. */
type Given = { gain: number; touched: boolean; total: number; hard?: true; note?: "repeat" | "cap"; day_bonus?: number; pollen?: number };
const receipt = (given: Given): XpReceipt | null => given.touched ? { gain: given.gain, total: given.total, level: levelOf(given.total), ...(given.hard ? { hard: true as const } : {}), ...(given.note ? { note: given.note } : {}), ...(given.day_bonus ? { day_bonus: given.day_bonus } : {}), ...(given.pollen !== undefined ? { pollen: given.pollen } : {}) } : null;
/**
 * Pays the stages in `bits` of `level`: +40 for each not in the mask (and sets it), +10 for each already in it when `replays` says they count,
 * and +30 once for the first payment of the UTC day.
 */
function payStages(row: StatsRow, now: number, given: Given, level: string, bits: number, replays: boolean, hard = false): void {
  // A Hard room's stages keep their own mask and pay hard_xp_percent of every amount (owner-pending, POLLEN-RULES.md "Hard rooms").
  const xp = PLAYER_LEVEL_RULES.xp, key = hard ? `${level}-hard` : level, mask = row.stages[key] ?? 0;
  if (!(key in row.stages) && Object.keys(row.stages).length >= MAX_LEVELS) return;
  let gain = 0;
  for (let bit = 1; bit <= 128; bit <<= 1) {
    if (!(bits & bit)) continue;
    if (mask & bit) { if (replays) gain += xp.replay; } else gain += xp.new_stage;
  }
  row.stages[key] = mask | bits;
  let bonus = 0;
  if (gain > 0 && row.xp_day !== utcDay(now)) { bonus = xp.first_of_day; gain += bonus; row.xp_day = utcDay(now); }
  if (hard) { gain = halfUp(gain * RATES.hard_xp_percent, 100); bonus = halfUp(bonus * RATES.hard_xp_percent, 100); if (gain > 0) given.hard = true; }
  const before = row.xp;
  row.xp = addXp(row.xp, gain);
  given.gain += row.xp - before;
  if (bonus) given.day_bonus = (given.day_bonus ?? 0) + Math.min(bonus, row.xp - before);
}
/** A duel played: +25, no day bonus. */
function payDuel(row: StatsRow): void { row.xp = addXp(row.xp, PLAYER_LEVEL_RULES.xp.duel); }
/** A duel won on time: +50 times `percent` (the Pollen win bonus's share, duel-pay.ts winPercent), no day bonus. */
function payDuelWin(row: StatsRow, percent: number): void { row.xp = addXp(row.xp, duelWinXp(percent)); }
/** What an ended duel gave this player in XP, for the duel result page: played, plus the win share. Reads only. */
export function duelXpGain(winPercent: number): number { return PLAYER_LEVEL_RULES.xp.duel + duelWinXp(winPercent); }
/** The win part of that gain: +50 times the win share (50, 25, 13 on the repeat list), 0 when no win paid. */
export function duelWinXp(winPercent: number): number { return halfUp(PLAYER_LEVEL_RULES.xp.duel_win * winPercent, 100); }

/**
 * A together turn: its ticks, once per turn. `clear`: the turn finished the chapter, so the game is noted in the same
 * write (`run_ticks`: the room's finished run, from the room's own timing).
 */
export function noteTurn(storage: DurableObjectStorage, turn: { room_id: string; recording_hash: string; ticks: number; level_id?: string; stage_id?: string; role?: string; stage?: boolean; hard?: boolean }, now: number,
  clear?: { level_id: string; run_ticks?: number }, xpOn = false): XpReceipt | null {
  const given: Given = { gain: 0, touched: false, total: 0 };
  mutate(storage, now, row => {
    const before = row.xp;
    const added = addTurn(row, turn);
    // The stage-closing turn finishes its stage for this player, once per turn. Under stage pay (`stage` facts, one per member, friend and duel rooms alike)
    // each member's credit is that stage's close and its role is host or guest, so both are paid.
    if (xpOn && (turn.role === "b" || turn.stage === true) && turn.level_id && turn.stage_id && LEVEL.test(turn.level_id)) {
      given.touched = true;
      if (added) payStages(row, now, given, turn.level_id, stageBit(turn.level_id, turn.stage_id), true, turn.hard === true);
    }
    const counted = clear ? addClear(row, { room_id: turn.room_id, ...clear }, xpOn ? () => { given.touched = true; payStages(row, now, given, clear.level_id, (1 << stagesOf(clear.level_id)) - 1, false, turn.hard === true); } : undefined) : false;
    if (xpOn && clear) given.touched = true;
    given.total = row.xp;
    return counted || added || row.xp !== before;
  });
  return receipt(given);
}
/** A chapter finished together that this player's own turn did not finish (the partner's clear, or a claim): see addClear. */
export function noteClear(storage: DurableObjectStorage, clear: { room_id: string; level_id: string; run_ticks?: number; hard?: boolean }, now: number, xpOn = false): XpReceipt | null {
  const given: Given = { gain: 0, touched: false, total: 0 };
  mutate(storage, now, row => {
    const counted = addClear(row, clear, xpOn ? () => { payStages(row, now, given, clear.level_id, (1 << stagesOf(clear.level_id)) - 1, false, clear.hard === true); } : undefined);
    if (xpOn) given.touched = true;
    given.total = row.xp;
    return counted;
  });
  return receipt(given);
}
const FINISH = /^[a-f0-9]{16}$/;
/**
 * Pays a repeat solo clear: `xp.replay` a stage (no day bonus, at most SOLO_REPEAT_XP_CAP a UTC day) and SOLO_REPEAT_POLLEN Pollen a stage (at most
 * SOLO_REPEAT_POLLEN_CAP a day, the same UTC day). The Pollen is only counted here: the Player credits `given.pollen` to the wallet in the same transaction.
 */
function payRepeat(row: StatsRow, now: number, given: Given, stages: number): void {
  const day = utcDay(now);
  if (row.rep_day !== day) { row.rep_day = day; row.rep_xp = 0; delete row.rep_pollen; }
  const want = stages * PLAYER_LEVEL_RULES.xp.replay, pay = Math.min(want, Math.max(0, SOLO_REPEAT_XP_CAP - (row.rep_xp ?? 0)));
  const wantPollen = stages * SOLO_REPEAT_POLLEN, pollen = Math.min(wantPollen, Math.max(0, SOLO_REPEAT_POLLEN_CAP - (row.rep_pollen ?? 0)));
  const before = row.xp;
  row.xp = addXp(row.xp, pay);
  row.rep_xp = (row.rep_xp ?? 0) + pay;
  if (pollen > 0) row.rep_pollen = (row.rep_pollen ?? 0) + pollen;
  given.gain += row.xp - before;
  given.pollen = pollen;
  given.note = pay < want ? "cap" : "repeat";  // a Pollen-only cap keeps "repeat": the XP still paid in full
}
/**
 * A solo clear the phone claims: `ticks` is what it measured, bounded here. `finish` (a run id the phone made, SOLO_REPEAT_XP): the claim counts once by it,
 * and a finish that finds the level's every stage done is a repeat (payRepeat) when `repeatOn`, else it pays nothing. A claim with no finish is the
 * first-clear claim as before, except that with `repeatOn` it pays no replay XP on a level already done.
 */
export function noteSolo(storage: DurableObjectStorage, solo: { level_id: string; ticks?: number; finish?: string }, now: number, xpOn = false, repeatOn = false): XpReceipt | null {
  if (!LEVEL.test(solo.level_id) || solo.finish !== undefined && !FINISH.test(solo.finish)) return null;
  const ticks = solo.ticks === undefined ? 0 : ticksOf(solo.ticks) ?? 0;
  const given: Given = { gain: 0, touched: xpOn, total: 0 };
  mutate(storage, now, row => {
    given.total = row.xp;
    const stages = stagesOf(solo.level_id), full = (1 << stages) - 1, done = ((row.stages[solo.level_id] ?? 0) & full) === full;
    if (!first(row, solo.finish !== undefined ? `f:${solo.finish}` : `s:${solo.level_id}-${ticks}`)) return false;
    if (solo.finish !== undefined && done) {
      if (xpOn && repeatOn) payRepeat(row, now, given, stages);
      given.total = row.xp;
      return true;
    }
    if (xpOn && !(repeatOn && done)) payStages(row, now, given, solo.level_id, full, true);
    given.total = row.xp;
    row.solo_games++; row.time_ticks = Math.min(MAX_TIME, row.time_ticks + ticks); play(row, solo.level_id);
    return true;
  });
  return receipt(given);
}
const TICK_RATE = 30, FIRST_TALLY_MS = 7 * 86_400_000, MAX_TALLY_MS = 14 * 86_400_000, MAX_TALLY_PLAYS = 200;
export type Tally = { seq: number; ticks: number; plays: Record<string, number> };
/** A tally's shape as the route takes it, or null. */
export function tallyOf(value: unknown): Tally | null {
  if (!isObject(value) || Object.keys(value).length !== 3 || !count(value.seq, 2_147_483_647) || value.seq < 1 || !count(value.ticks, MAX_TICKS) || !isObject(value.plays)) return null;
  const entries = Object.entries(value.plays);
  if (entries.length > MAX_LEVELS || !entries.every(([level, n]) => LEVEL.test(level) && count(n, MAX_TICKS))) return null;
  return { seq: value.seq, ticks: value.ticks, plays: value.plays as Record<string, number> };
}
/**
 * The phone's solo tally, counted once per `seq` (a retry after a lost reply finds its key). Ticks are held to the real time since the last
 * tally (a first one to a week), plays to valid level ids (the route keeps only chapters), at most MAX_TALLY_PLAYS in all, and the row to its MAX_* limits.
 * Adds to time_ticks and solo_games only; never XP, stages or anything paid.
 */
export function noteTally(storage: DurableObjectStorage, tally: Tally, now: number): void {
  mutate(storage, now, row => {
    if (!first(row, `y:${tally.seq}`)) return false;
    const span = Math.min(row.tally_at ? Math.max(0, now - row.tally_at) : FIRST_TALLY_MS, MAX_TALLY_MS);
    row.time_ticks = Math.min(MAX_TIME, row.time_ticks + Math.min(tally.ticks, Math.floor(span / 1000 * TICK_RATE)));
    let room = MAX_TALLY_PLAYS;
    for (const [level, n] of Object.entries(tally.plays)) {
      if (!LEVEL.test(level) || room <= 0 || !(level in row.plays || Object.keys(row.plays).length < MAX_LEVELS)) continue;
      const added = Math.min(n, room);
      room -= added; row.solo_games += added; row.plays[level] = Math.min(MAX_TICKS, (row.plays[level] ?? 0) + added);
    }
    row.tally_at = now;
    return true;
  });
}
/**
 * An ended duel this player played in: one duel, and a win when they won it. A win noted after the duel counts the win only.
 * `winPercent`: given by the win bonus credit (duel-pay.ts winPercent), it pays the win XP once by `x:<duel>`; a note without it (the duel read) pays played XP only.
 */
export function noteDuel(storage: DurableObjectStorage, duel: { duel_id: string; won: boolean }, now: number, xpOn = false, winPercent?: number): void {
  const id = duel.duel_id.replace(/[^A-Za-z0-9_-]/g, "").slice(0, 40);
  if (id === "") return;
  mutate(storage, now, row => {
    const played = first(row, `d:${id}`), won = duel.won && first(row, `w:${id}`);
    if (played) { row.duels++; if (xpOn) payDuel(row); }
    if (won) row.duel_wins++;
    const winXp = xpOn && duel.won && winPercent !== undefined && first(row, `x:${id}`);
    if (winXp) payDuelWin(row, winPercent);
    return played || won || winXp;
  });
}

/** Full Journey has just been noted active: starts `fj_since` when it is not started. */
export function noteJourney(storage: DurableObjectStorage, now: number): void {
  mutate(storage, now, row => row.fj_since === 0 && fullJourneyUntil(storage) > now);
}

/** This player's XP and level, for the wallet read and the level gates. One read of the stats row; zeros for a player with none. */
export function playerXp(storage: DurableObjectStorage): { xp: number; level: number } {
  const { xp } = read(storage);
  return { xp, level: levelOf(xp) };
}

/** The stats as the Player hands them out. Zeros for a player with none. */
export function statsView(storage: DurableObjectStorage): StatsView {
  const row = read(storage);
  const favourite = Object.entries(row.plays).sort(([a, x], [b, y]) => y - x || (a < b ? -1 : 1))[0]?.[0] ?? null;
  return { schema_version: 1, time_ticks: row.time_ticks, games: row.games, solo_games: row.solo_games, duels: row.duels, duel_wins: row.duel_wins,
    fj_since: row.fj_since === 0 ? null : row.fj_since, favourite_level: favourite, best: row.best };
}
/** Account erasure: the row goes. */
export function dropStats(storage: DurableObjectStorage): void {
  storage.sql.exec(`DROP TABLE IF EXISTS ${TABLE.name}`);
  known.delete(storage);
}
