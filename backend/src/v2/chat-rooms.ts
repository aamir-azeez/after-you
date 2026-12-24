import { flags, type ServerVars } from "../flags";

/**
 * Which rooms take quick chat (v2/quick-chat.ts). A phone that shows lines sends CHAT_HEADER; while CHAT_ENABLED is on it
 * is told `chat_version: 1`, and its create or join notes its seat as a reader. A room whose host and guest both did is
 * a chat room for good: it takes the "chat" record key and an end-of-turn line, and a read or turn reply that asked says
 * `chat_room: true` beside the room. Every other room refuses a recording with the key (422 chat_not_allowed), so a member
 * on an older app never meets a key it cannot read. With the flag off a chat room says nothing of it and drops the
 * end-of-turn line, but still takes a turn whose recording already holds the key. The seats hold no player id. Same shape
 * as packed-rooms.ts.
 */
export const CHAT_HEADER = "X-AfterYou-Chat";
export const CHAT_TABLE = { name: "chat_readers", schema: "CREATE TABLE chat_readers (seat TEXT PRIMARY KEY CHECK(seat IN ('host','guest')))", columns: ["rowid", "seat"], maxRows: 2 } as const;

export function chatAsked(request: Request): boolean { return request.headers.get(CHAT_HEADER) === "1"; }
/** Whether this create or join notes its seat as a reader. */
export function chatReader(request: Request, env: ServerVars): boolean { return chatAsked(request) && flags.chatEnabled(env); }
export function chatCapability(request: Request, env: ServerVars): { chat_version?: 1 } {
  return chatReader(request, env) ? { chat_version: 1 } : {};
}

/** Rooms already known to be chat rooms: that never changes back. */
const known = new WeakSet<DurableObjectStorage>();
/** Inside the create or join transaction. */
export function noteChatReader(storage: DurableObjectStorage, seat: "host" | "guest"): void {
  storage.sql.exec(CHAT_TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec("INSERT OR IGNORE INTO chat_readers VALUES (?)", seat);
}
/**
 * A room made without the phones' headers (the match queue builds both seats on the server) has no seats yet: the first read
 * or turn reply that asks notes the reader's own seat, once per seat while this room is held in memory.
 */
const seen = new WeakMap<DurableObjectStorage, Set<string>>();
export function noteChatSeat(storage: DurableObjectStorage, seat: "host" | "guest"): void {
  let seats = seen.get(storage);
  if (!seats) seen.set(storage, seats = new Set());
  if (seats.has(seat) || known.has(storage)) return;
  seats.add(seat);
  noteChatReader(storage, seat);
}
export function chatRoom(storage: DurableObjectStorage): boolean {
  if (known.has(storage)) return true;
  let readers = 0;
  try { readers = storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM chat_readers").one().n; } catch { return false; }
  if (readers === 2) known.add(storage);
  return readers === 2;
}
