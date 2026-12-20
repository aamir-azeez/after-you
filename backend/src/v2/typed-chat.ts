import { ApiError, isObject } from "../protocol";
import { isLazyTable, type LazyTable } from "../storage-schema";

/**
 * A Relay room's typed chat (typed-chat-routes.ts has the routes and the order of checks). Two lazy tables, made by the
 * first message or ready mark, so a room without typed chat stores nothing more than before:
 * - typed_chat: the messages, at most KEEP_MESSAGES, none older than KEEP_MS. No secondary index, so a message costs one
 *   row written (two once the room is full: the oldest goes). `tier` is how the message was judged when sent,
 *   `hidden_for` the seat that reported it (hidden for that seat at once, kept for the partner and for review).
 * - typed_seats: "host" and "guest" rows say a member's app reads typed chat: level "all" once the server knows they are
 *   13 or over, "friends" otherwise. The "room" row keeps the room's tier as last judged ("friends" or "strangers").
 * Who sees what (typedChatView): a member always sees their own messages; a partner's message sent as friends; and a
 * partner's message sent as strangers only when their own seat is "all". So an under-13 member never sees a stranger's
 * text, and the sender's reply is the same either way: nothing tells a stranger the partner's age.
 * Text lives here alone: never in a recording, a checkpoint, the room list or a log.
 */
export const KEEP_MESSAGES = 40;
export const KEEP_MS = 30 * 86_400_000;
/** The furthest tick a place may name (an open turn is at most 600 s at 30 ticks a second; kept loose). */
export const MAX_PLACE_TICK = 1_000_000;
export type Seat = "host" | "guest";
export type Tier = "friends" | "strangers";
export type SeatLevel = "friends" | "all";
export type Place = { revision: number; tick?: number };
export type TypedMessage = { id: number; mine: boolean; text: string; at: number; place?: Place };
export type TypedChatView = { schema_version: 1; tier: Tier | null; seat_ready: boolean; messages: TypedMessage[] };
export const TYPED_CHAT_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "typed_chat", schema: "CREATE TABLE typed_chat (id INTEGER PRIMARY KEY, seat TEXT NOT NULL CHECK(seat IN ('host','guest')), client_id TEXT NOT NULL, tier TEXT NOT NULL CHECK(tier IN ('friends','strangers')), text TEXT NOT NULL, at INTEGER NOT NULL, place_revision INTEGER, place_tick INTEGER, hidden_for TEXT CHECK(hidden_for IN ('host','guest')))", maxRows: KEEP_MESSAGES + 1 },
  { name: "typed_seats", schema: "CREATE TABLE typed_seats (seat TEXT PRIMARY KEY CHECK(seat IN ('host','guest','room')), level TEXT NOT NULL CHECK(level IN ('friends','all','strangers')))", maxRows: 3 }
]);
export function isTypedChatTable(row: { name: string; sql: string }): boolean { return isLazyTable(TYPED_CHAT_TABLES, row); }

/** A message's optional place: the room revision it belongs to and, for a bubble in that turn, the tick. */
export function parsePlace(value: unknown): Place | undefined {
  if (value === undefined) return undefined;
  const fine = (n: unknown, max: number) => typeof n === "number" && Number.isInteger(n) && n >= 0 && n <= max;
  if (!isObject(value) || Object.keys(value).some(key => key !== "revision" && key !== "tick") || !fine(value.revision, Number.MAX_SAFE_INTEGER) || (value.tick !== undefined && !fine(value.tick, MAX_PLACE_TICK))) throw new ApiError(400, "invalid_chat_place");
  return value.tick === undefined ? { revision: value.revision as number } : { revision: value.revision as number, tick: value.tick as number };
}

/**
 * Whether the tables exist. Only "absent" is remembered per room instance (most rooms never chat, and their reads ask
 * on every poll); a write forgets it, and "present" is asked again each time, so a rolled-back transaction can never
 * leave a wrong answer behind.
 */
const absent = new WeakSet<DurableObjectStorage>();
function present(storage: DurableObjectStorage): boolean {
  if (absent.has(storage)) return false;
  const found = storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name='typed_chat'").toArray().length > 0;
  if (!found) absent.add(storage);
  return found;
}
function ensure(storage: DurableObjectStorage): void {
  if (present(storage)) return;
  absent.delete(storage);
  for (const table of TYPED_CHAT_TABLES) storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
}

type Levels = { host?: SeatLevel; guest?: SeatLevel; room?: Tier };
function levels(storage: DurableObjectStorage): Levels {
  if (!present(storage)) return {};
  const out: Record<string, string> = {};
  for (const row of storage.sql.exec<{ seat: string; level: string }>("SELECT seat,level FROM typed_seats LIMIT 3")) out[row.seat] = row.level;
  return out as Levels;
}
/** Both seats' levels ("friends" or "all"), for the suspicion record's under-13 flag; absent for a seat that never marked itself. */
export const typedLevels = levels;
/** The room's tier as last judged, or null before any message or ready mark. */
export function storedTier(storage: DurableObjectStorage): Tier | null { return levels(storage).room ?? null; }

/** Notes a member's seat level and the room's tier, writing only what changed. The caller owns the transaction. */
export function noteSeat(storage: DurableObjectStorage, seat: Seat, level: SeatLevel, tier: Tier): void {
  ensure(storage);
  const held = levels(storage);
  if (held[seat] !== level) storage.sql.exec("INSERT OR REPLACE INTO typed_seats VALUES (?,?)", seat, level);
  if (held.room !== tier) storage.sql.exec("INSERT OR REPLACE INTO typed_seats VALUES ('room',?)", tier);
}

type Row = { id: number; seat: Seat; client_id: string; tier: Tier; text: string; at: number; place_revision: number | null; place_tick: number | null; hidden_for: Seat | null };
const shown = (row: Row, reader: Seat): TypedMessage => ({ id: row.id, mine: row.seat === reader, text: row.text, at: row.at,
  ...(row.place_revision === null ? {} : { place: row.place_tick === null ? { revision: row.place_revision } : { revision: row.place_revision, tick: row.place_tick } }) });

/** A seat's last `limit` messages since `since`, oldest first: the strict filter reads them with a new one, so a number
 * or a handle split over several messages is still seen. */
export function recentTexts(storage: DurableObjectStorage, seat: Seat, since: number, limit: number): string[] {
  if (!present(storage)) return [];
  return storage.sql.exec<{ text: string }>("SELECT text FROM typed_chat WHERE seat=? AND at>=? ORDER BY id DESC LIMIT ?", seat, since, limit).toArray().map(row => row.text).reverse();
}
/** The message a seat already sent under `clientId` (a retry or a double tap), if it is still kept. */
export function sentBefore(storage: DurableObjectStorage, seat: Seat, clientId: string): { message: TypedMessage; text: string } | null {
  if (!present(storage)) return null;
  const row = storage.sql.exec<Row>("SELECT * FROM typed_chat WHERE seat=? AND client_id=? LIMIT 1", seat, clientId).toArray()[0];
  return row ? { message: shown(row, seat), text: row.text } : null;
}

/** Stores a message, then drops what is past the bound or too old. The caller owns the transaction and checked everything. */
export function storeMessage(storage: DurableObjectStorage, seat: Seat, clientId: string, tier: Tier, text: string, now: number, place?: Place): TypedMessage {
  ensure(storage);
  const id = storage.sql.exec<{ id: number }>("INSERT INTO typed_chat (seat,client_id,tier,text,at,place_revision,place_tick,hidden_for) VALUES (?,?,?,?,?,?,?,NULL) RETURNING id",
    seat, clientId, tier, text, now, place?.revision ?? null, place?.tick ?? null).one().id;
  storage.sql.exec("DELETE FROM typed_chat WHERE at<? OR id NOT IN (SELECT id FROM typed_chat ORDER BY id DESC LIMIT ?)", now - KEEP_MS, KEEP_MESSAGES);
  return { id, mine: true, text, at: now, ...(place ? { place } : {}) };
}

/**
 * What `reader` may see, newest KEEP_MESSAGES at most: after `since` (the last id the phone holds, 0 for all). Null when
 * `onlyNew` and nothing newer is visible, so the small unchanged poll reply stays as it was.
 */
export function typedChatView(storage: DurableObjectStorage, reader: Seat, since: number, now: number, onlyNew = false): TypedChatView | null {
  const held = levels(storage);
  const level = held[reader];
  const rows = present(storage) ? storage.sql.exec<Row>("SELECT * FROM typed_chat WHERE id>? AND at>=? AND (hidden_for IS NULL OR hidden_for<>?) ORDER BY id DESC LIMIT ?", since, now - KEEP_MS, reader, KEEP_MESSAGES).toArray() : [];
  const messages = rows.filter(row => row.seat === reader || row.tier === "friends" || level === "all").reverse().map(row => shown(row, reader));
  if (onlyNew && messages.length === 0) return null;
  return { schema_version: 1, tier: held.room ?? null, seat_ready: level !== undefined, messages };
}

/** A report's hide: the partner's message `id` as `reader` sees it, hidden for `reader` from now on (once). Null when it is not one they can see. */
export function hideForReport(storage: DurableObjectStorage, reader: Seat, id: number, now: number): { seat: Seat; text: string; at: number; tier: Tier } | null {
  if (!present(storage) || !Number.isSafeInteger(id) || id < 1) return null;
  const row = storage.sql.exec<Row>("SELECT * FROM typed_chat WHERE id=? AND at>=?", id, now - KEEP_MS).toArray()[0];
  if (!row || row.seat === reader || (row.hidden_for !== null && row.hidden_for !== reader)) return null;
  if (row.tier === "strangers" && levels(storage)[reader] !== "all") return null;
  if (row.hidden_for === null) storage.sql.exec("UPDATE typed_chat SET hidden_for=? WHERE id=?", reader, id);
  return { seat: row.seat, text: row.text, at: row.at, tier: row.tier };
}

/** A member leaves a finished room: their messages and seat go. The caller owns the transaction. */
export function eraseTypedChatOf(storage: DurableObjectStorage, seat: Seat): void {
  if (!present(storage)) return;
  storage.sql.exec("DELETE FROM typed_chat WHERE seat=?", seat);
  storage.sql.exec("DELETE FROM typed_seats WHERE seat=?", seat);
}
/** Support reset a member's age answer: their seat reads as a friends-only reader until they are ready again. */
export function forgetSeat(storage: DurableObjectStorage, seat: Seat): void {
  if (present(storage)) storage.sql.exec("DELETE FROM typed_seats WHERE seat=?", seat);
}
/** The whole room goes. The caller owns the transaction. */
export function clearTypedChat(storage: DurableObjectStorage): void {
  absent.delete(storage);
  for (const table of TYPED_CHAT_TABLES) storage.sql.exec(`DROP TABLE IF EXISTS ${table.name}`);
}
