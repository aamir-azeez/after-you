import { ID_PATTERN } from "../protocol";
import { PUBLIC_ROOM_TABLES, forgetLinkTables, isLazyTable, linkTablePresent } from "../storage-schema";
import { duelLink, duelMasks } from "../duels/room-link";
import type { DuelMasks } from "../duels/public-mask";

/**
 * Rooms whose two members may be strangers: a public duel's room (duels/room-link.ts, its link's masks) and a room the
 * match queue made for public Play with a friend (queue/routes.ts), which keeps its stand-ins here, one row written in
 * the creating transaction (storage-schema.ts PUBLIC_ROOM_TABLES). A queue room of two friends keeps the row (it is
 * still a queue room) but is no strangers' room. Both kinds of strangers' room answer the same way: every reply carries
 * `duel_masks` for the Worker to swap ids on the way out (duels/public-mask.ts), presence and history stay off, and a
 * block or report treats the partner as a stranger (safety-routes.ts).
 */
const [TABLE] = PUBLIC_ROOM_TABLES;
/**
 * What the queue knew of the pair when it made the room (queue/routes.ts makeRoom). `known`: the two are friends, so
 * they see each other as in any friend room (no stand-ins, no stranger rules) and the masks only mark it a queue room.
 * A row from before (a bare masks array, or masks with a `shown` pair) reads as the same room, `shown` ignored.
 */
export type PublicRoomFacts = { known?: boolean };
type HeldRoom = { masks: string[]; known: boolean };
const memo = new WeakMap<DurableObjectStorage, HeldRoom | null>();

function validMasks(value: unknown): value is string[] {
  return Array.isArray(value) && value.length === 2 && value.every(id => typeof id === "string" && ID_PATTERN.test(id)) && value[0] !== value[1];
}

function heldRoom(value: unknown): HeldRoom | null {
  if (validMasks(value)) return { masks: value, known: false };
  if (typeof value !== "object" || value === null || Array.isArray(value)) return null;
  const row = value as { masks?: unknown; known?: unknown };
  if (!validMasks(row.masks)) return null;
  return { masks: row.masks, known: row.known === true };
}

/** The queue room's row, or null for any other room. Never throws. */
function held(storage: DurableObjectStorage): HeldRoom | null {
  if (memo.has(storage)) return memo.get(storage)!;
  let room: HeldRoom | null = null;
  try {
    if (linkTablePresent(storage, TABLE.name)) {
      const row = storage.sql.exec<{ data: string }>("SELECT data FROM public_room WHERE id=1").toArray()[0];
      room = row ? heldRoom(JSON.parse(row.data)) : null;
    }
  } catch { room = null; }
  memo.set(storage, room);
  return room;
}

/** A queue room's stand-ins (the host's, then the guest's), or null for any other room. Never throws. */
export function publicRoomMasks(storage: DurableObjectStorage): string[] | null {
  return held(storage)?.masks ?? null;
}

/** Inside the creating transaction. */
export function recordPublicRoom(storage: DurableObjectStorage, masks: string[], facts: PublicRoomFacts = {}): void {
  if (!validMasks(masks)) return;
  const data = facts.known ? { masks, known: true } : masks;
  storage.sql.exec(TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec("INSERT OR REPLACE INTO public_room VALUES (1,?)", JSON.stringify(data));
  memo.delete(storage);
  forgetLinkTables(storage);
}

/** For the full room erase and a snapshot restore. */
export function clearPublicRoom(storage: DurableObjectStorage): void {
  storage.sql.exec("DROP TABLE IF EXISTS public_room");
  memo.delete(storage);
  forgetLinkTables(storage);
}

/** The table as sqlite_master lists it, so snapshot schema checks let it pass. */
export function isPublicRoomTable(row: { name: string; sql: string }): boolean { return isLazyTable(PUBLIC_ROOM_TABLES, row); }

/** The masks a room's replies carry for the Worker: a public duel room's, a queue room's, or none. */
export function roomMasks(storage: DurableObjectStorage, state: { host_id: string; guest_id: string | null }): { duel_masks?: DuelMasks } {
  const duel = duelMasks(duelLink(storage), state);
  if (duel.duel_masks) return duel;
  const room = held(storage);
  if (!room || room.known) return {};
  return { duel_masks: { host: room.masks[0], guest: room.masks[1], host_id: state.host_id, guest_id: state.guest_id } };
}

/** Whether the room's members may be strangers (masked), so presence, history and the block route treat it so. */
export function strangersRoom(storage: DurableObjectStorage): boolean {
  const room = held(storage);
  return duelLink(storage)?.masks !== undefined || (room !== null && !room.known);
}

/** Whether a retried create asks for what the room holds: masks or none. */
export function samePublicRoom(storage: DurableObjectStorage, masks: string[] | undefined): boolean {
  const held = publicRoomMasks(storage);
  return held === null ? masks === undefined : masks !== undefined && held[0] === masks[0] && held[1] === masks[1];
}
