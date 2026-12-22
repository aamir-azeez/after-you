/**
 * Friend requests a player declined, kept in that player's own FriendRoomEvents object (friend-room-events.ts),
 * whose storage no older code checks or exports, so this sets no rollback floor. The same player's request is
 * refused as unavailable for FRIEND_DECLINE_MS after a decline (Friends, Decline on an incoming request), so a
 * decline is not answered by the same request again at once. Choosing Add for that player clears it.
 *
 * The table is made by the first decline, never for a player who never declined, holds at most
 * MAX_FRIEND_DECLINES rows (the oldest go first), and goes with the player's other friend events at erasure.
 */
import { forget, held, note, present } from "./friend-former";
export const FRIEND_DECLINE_MS = 7 * 24 * 60 * 60 * 1000;
export const MAX_FRIEND_DECLINES = 64;
const TABLE = "friend_declines";
/** Whether `peer`'s requests are still refused after a decline. Reads one row at most. */
export function declined(storage: DurableObjectStorage, peer: string, now: number): boolean { return held(storage, TABLE, peer, now); }
export function noteDecline(storage: DurableObjectStorage, peer: string, now: number): void { note(storage, TABLE, [peer], now, FRIEND_DECLINE_MS, MAX_FRIEND_DECLINES); }
/** The player chose Add for `peer`: their earlier decline no longer holds. Writes only when there was one. */
export function clearDecline(storage: DurableObjectStorage, peer: string): void {
  if (present(storage, TABLE) && storage.sql.exec("SELECT 1 FROM friend_declines WHERE player_id=?", peer).toArray().length) storage.sql.exec("DELETE FROM friend_declines WHERE player_id=?", peer);
}
export function dropDeclines(storage: DurableObjectStorage): void {
  storage.sql.exec("DROP TABLE IF EXISTS friend_declines"); forget(storage, TABLE);
}
