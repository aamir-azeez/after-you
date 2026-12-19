import { duelLink } from "../duels/room-link";
import { flags, type ServerVars } from "../flags";

/**
 * Who may share photos in a room (owner rule, 2026-12-13): only two players who are friends right now and who both
 * switched Photos on (Settings, off by default; Player.photosSetting). Never in a room whose members may be strangers.
 * The Player instances hold both facts, so the check is two Player requests (photoConsent each way), made on an
 * upload, on a read of a photo that exists, and on the phone's gate read; a room with no photo costs nothing.
 */
export const PHOTOS_OFF = "photos_off";
/** Relay photos switched off but not retired (PHOTO_PURGE_ENABLED): every read and delivery is refused, stored photos are kept, and only delete stays open. */
export function photosPaused(env: ServerVars): boolean { return !flags.relayPhotos(env) && !flags.photoPurge(env); }

/** Whether the room itself closes photos: a public duel's room (duels/room-link.ts), or a room the match queue made for public Play with a friend. */
export function roomClosed(storage: DurableObjectStorage): boolean {
  const link = duelLink(storage);
  return link?.public === true || link?.masks !== undefined || publicQueueRoom(storage);
}

/**
 * The match queue's marker (backend/src/v2/public-room.ts on train/match-queue): one row in `public_room`, written in the
 * creating transaction and never later. Read here by table so this rule needs no import from that file; no table, no rows read.
 */
const known = new WeakSet<DurableObjectStorage>();
function publicQueueRoom(storage: DurableObjectStorage): boolean {
  if (known.has(storage)) return true;
  let held = false;
  try { held = storage.sql.exec("SELECT 1 FROM public_room WHERE id=1").toArray().length > 0; } catch { held = false; }
  if (held) known.add(storage);
  return held;
}

/** Both are friends (accepted both ways) and both have Photos on. Two Player requests. */
export async function photosBetween(env: Env, a: string, b: string | null): Promise<boolean> {
  if (b === null || a === b) return false;
  const [x, y] = await Promise.all([env.PLAYERS.getByName(a).photoConsent(a, b), env.PLAYERS.getByName(b).photoConsent(b, a)]);
  return x.friend && y.friend && x.on && y.on;
}
