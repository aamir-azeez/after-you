import { isObject } from "./protocol";
import { PLAYER_STATS_TABLES } from "./storage-schema";
import { fullJourneyUntil } from "./pollen/wallet";

/**
 * A player's stats (PLAYER_STATS): one lazy row in the Player's own storage, kept by the credits that already run,
 * so it costs no Player request and one written row per credited call.
 *
 * - A together turn adds its ticks to `time_ticks` (Player.creditTurn). Its key is `t:<room>:<hash>`.
 * - A together clear adds a game, a play of its level and, when the room passes the run's ticks, a best time
 *   (Player.creditTurn on the finishing turn, creditTogetherClear for the partner). Both paths may reach the same
 *   player for one room, so the game is kept once by its key `c:<room>`; a best time is a minimum, so a repeat only improves it.
 * - A solo clear adds a solo game, the phone's ticks to `time_ticks` and a play (Player.creditSoloClear). Solo never sets `best`.
 * - A duel adds `duels` and, for the winner, `duel_wins`, once per duel by `d:<duel>`.
 * - `fj_since` is the first moment a write here saw an active Full Journey end (pollen/wallet.ts fj_until).
 *
 * `seen` keeps the last few keys so a retried claim counts once; a retry older than that counts again, which stays
 * a rare small drift, never a loss. Lifetime Pollen, Fruits and money spent are not here: they are read from the wallet
 * and the purse (Player.playerStats). Stats are the player's own record, never an authority: nothing pays from them.
 */
export type StatsRow = {
  v: 1; time_ticks: number; games: number; solo_games: number; duels: number; duel_wins: number; fj_since: number;
  plays: Record<string, number>; best: Record<string, number>; seen: string[];
};
/** What the Player hands out (B3's profile read shows `favourite_level` to others): no keys, no counters of retries. */
export type StatsView = {
  schema_version: 1; time_ticks: number; games: number; solo_games: number; duels: number; duel_wins: number;
  fj_since: number | null; favourite_level: string | null; best: Record<string, number>;
};

const TABLE = PLAYER_STATS_TABLES[0];
const SEEN_KEPT = 16, MAX_LEVELS = 64, MAX_TICKS = 4_000_000_000, MAX_TIME = 8_640_000_000_000_000;
const LEVEL = /^[a-z0-9-]{1,40}$/, KEY = /^[a-z]:[A-Za-z0-9_:-]{1,60}$/;
const known = new WeakMap<DurableObjectStorage, boolean>();

const count = (value: unknown, max = Number.MAX_SAFE_INTEGER): value is number => typeof value === "number" && Number.isSafeInteger(value) && value >= 0 && value <= max;
const levelMap = (value: unknown): value is Record<string, number> => isObject(value) && Object.keys(value).length <= MAX_LEVELS &&
  Object.entries(value).every(([level, n]) => LEVEL.test(level) && count(n, MAX_TICKS));

export function validStats(value: unknown): value is StatsRow {
  return isObject(value) && Object.keys(value).length === 10 && value.v === 1 && count(value.time_ticks) && count(value.games) && count(value.solo_games) &&
    count(value.duels) && count(value.duel_wins) && count(value.fj_since, MAX_TIME) && levelMap(value.plays) && levelMap(value.best) &&
    Array.isArray(value.seen) && value.seen.length <= SEEN_KEPT && value.seen.every(key => typeof key === "string" && KEY.test(key));
}
const blank = (): StatsRow => ({ v: 1, time_ticks: 0, games: 0, solo_games: 0, duels: 0, duel_wins: 0, fj_since: 0, plays: {}, best: {}, seen: [] });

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
function addClear(row: StatsRow, clear: { room_id: string; level_id: string; run_ticks?: number }): boolean {
  if (!LEVEL.test(clear.level_id)) return false;
  const ticks = clear.run_ticks === undefined ? null : ticksOf(clear.run_ticks);
  let changed = false;
  if (first(row, `c:${clear.room_id}`)) { row.games++; play(row, clear.level_id); changed = true; }
  if (ticks !== null && ticks > 0 && (row.best[clear.level_id] === undefined ? Object.keys(row.best).length < MAX_LEVELS : ticks < row.best[clear.level_id])) { row.best[clear.level_id] = ticks; changed = true; }
  return changed;
}
/**
 * A together turn: its ticks, once per turn. `clear`: the turn finished the chapter, so the game is noted in the same
 * write (`run_ticks`: the room's finished run, from the room's own timing).
 */
export function noteTurn(storage: DurableObjectStorage, turn: { room_id: string; recording_hash: string; ticks: number }, now: number, clear?: { level_id: string; run_ticks?: number }): void {
  mutate(storage, now, row => { const added = addTurn(row, turn); return (clear ? addClear(row, { room_id: turn.room_id, ...clear }) : false) || added; });
}
/** A chapter finished together that this player's own turn did not finish (the partner's clear, or a claim): see addClear. */
export function noteClear(storage: DurableObjectStorage, clear: { room_id: string; level_id: string; run_ticks?: number }, now: number): void {
  mutate(storage, now, row => addClear(row, clear));
}
/** A solo clear the phone claims: `ticks` is what it measured, bounded here. */
export function noteSolo(storage: DurableObjectStorage, solo: { level_id: string; ticks?: number }, now: number): void {
  if (!LEVEL.test(solo.level_id)) return;
  const ticks = solo.ticks === undefined ? 0 : ticksOf(solo.ticks) ?? 0;
  mutate(storage, now, row => {
    if (!first(row, `s:${solo.level_id}-${ticks}`)) return false;
    row.solo_games++; row.time_ticks = Math.min(MAX_TIME, row.time_ticks + ticks); play(row, solo.level_id);
    return true;
  });
}
/** An ended duel this player played in: one duel, and a win when they won it. A win noted after the duel counts the win only. */
export function noteDuel(storage: DurableObjectStorage, duel: { duel_id: string; won: boolean }, now: number): void {
  const id = duel.duel_id.replace(/[^A-Za-z0-9_-]/g, "").slice(0, 40);
  if (id === "") return;
  mutate(storage, now, row => {
    const played = first(row, `d:${id}`), won = duel.won && first(row, `w:${id}`);
    if (played) row.duels++;
    if (won) row.duel_wins++;
    return played || won;
  });
}

/** Full Journey has just been noted active: starts `fj_since` when it is not started. */
export function noteJourney(storage: DurableObjectStorage, now: number): void {
  mutate(storage, now, row => row.fj_since === 0 && fullJourneyUntil(storage) > now);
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
