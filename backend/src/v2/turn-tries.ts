import { HASH_PATTERN, integer, text } from "../protocol";

/**
 * How many tries a player's phone says an accepted turn took. Never part of a
 * recording, its hash, a checkpoint, a receipt or replay bytes; it shows in Replays
 * and, in a duel room, adds a second a retry to the pair's time (retriesOf).
 *
 * The table is created by the first turn that sends a count, so every other
 * room's storage is unchanged. It is keyed by turn id and keeps the turn's
 * recording hash, so offload stubs, replay transfer and forks leave it alone and
 * the count stays readable for every attempt. Operator snapshots leave it out,
 * as they do inbox activity; the full room erase drops it.
 */
export const TURN_TRIES = {
  name: "turn_tries",
  schema: "CREATE TABLE turn_tries (turn_id TEXT PRIMARY KEY, recording_hash TEXT NOT NULL, tries INTEGER NOT NULL CHECK(tries BETWEEN 1 AND 999))"
} as const;
export const MAX_TRIES = 999;
/** Sent on GET /v2/capabilities by clients that send and read counts. */
export const TURN_TRIES_HEADER = "X-AfterYou-Turn-Tries";
export type TurnTriesView = { schema_version: 1; tries: Record<string, number> };

export function triesWanted(request: Request): boolean { return request.headers.get(TURN_TRIES_HEADER) === "1"; }

/** The optional field a turn body may carry, for the exact-key check. */
export function triesField(body: Record<string, unknown>): string[] { return body.tries === undefined ? [] : ["tries"]; }

/** A sent count, 1 to 999, or undefined when the body has none. */
export function parseTries(body: Record<string, unknown>): number | undefined {
  return body.tries === undefined ? undefined : integer(body.tries, 1, MAX_TRIES);
}

function present(storage: DurableObjectStorage): boolean {
  return storage.sql.exec("SELECT name FROM sqlite_master WHERE type='table' AND name=?", TURN_TRIES.name).toArray().length > 0;
}

/** The caller owns the transaction that inserted the turn row. */
export function recordTries(storage: DurableObjectStorage, turnId: string, recordingHash: string, tries: number | undefined): void {
  if (tries === undefined) return;
  storage.sql.exec(TURN_TRIES.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec("INSERT INTO turn_tries VALUES (?,?,?)", turnId, text(recordingHash, HASH_PATTERN), tries);
}

/** The count kept under `from` again under `to`, the same turn on a new branch (room.ts copyTurns). The caller owns the transaction. */
export function copyTries(storage: DurableObjectStorage, from: string, to: string): void {
  if (present(storage)) storage.sql.exec("INSERT INTO turn_tries SELECT ?,recording_hash,tries FROM turn_tries WHERE turn_id=?", to, from);
}

/** Every count the room holds, by recording hash. A room without the table reads no rows. */
export function turnTriesView(storage: DurableObjectStorage): TurnTriesView {
  const tries: Record<string, number> = {};
  if (present(storage)) {
    for (const row of storage.sql.exec<{ recording_hash: string; tries: number }>("SELECT recording_hash,tries FROM turn_tries ORDER BY rowid LIMIT 129")) tries[row.recording_hash] = row.tries;
  }
  return { schema_version: 1, tries };
}

/**
 * The retries the phone says these turns took: each one's tries after the first, added up. A turn with no kept count
 * (an older phone) counts none. One query for a stage's turns, only when the table exists. A duel's time reads it
 * (duels/ticks.ts stageProgress), the one place these counts are more than presentation.
 */
export function retriesOf(storage: DurableObjectStorage, turnIds: readonly string[]): number {
  if (!turnIds.length || !present(storage)) return 0;
  const marks = turnIds.map(() => "?").join(",");
  return storage.sql.exec<{ n: number }>(`SELECT COALESCE(SUM(tries-1),0) AS n FROM turn_tries WHERE turn_id IN (${marks})`, ...turnIds).one().n;
}

/**
 * A completed stage's tries for its pay (pollen/turn-facts.ts `stage`): 1 when no turn of it was restarted, 1 plus its
 * restarts otherwise (at most MAX_TRIES), or null when a turn of it has no kept count (an older phone), so an unknown
 * stage never earns First try. One query, only when the table exists.
 */
export function stageTries(storage: DurableObjectStorage, turnIds: readonly string[]): number | null {
  if (!turnIds.length || !present(storage)) return null;
  const marks = turnIds.map(() => "?").join(",");
  const row = storage.sql.exec<{ n: number; extra: number }>(`SELECT COUNT(*) AS n, COALESCE(SUM(tries-1),0) AS extra FROM turn_tries WHERE turn_id IN (${marks})`, ...turnIds).one();
  return row.n === turnIds.length ? Math.min(MAX_TRIES, 1 + row.extra) : null;
}

/** For the full room erase and a snapshot restore. */
export function clearTurnTries(storage: DurableObjectStorage): void {
  storage.sql.exec("DROP TABLE IF EXISTS turn_tries");
}

/** The table as sqlite_master lists it, so snapshot schema checks can let it pass. */
export function isTurnTriesTable(row: { name: string; sql: string }): boolean {
  return row.name === TURN_TRIES.name && row.sql === TURN_TRIES.schema;
}
