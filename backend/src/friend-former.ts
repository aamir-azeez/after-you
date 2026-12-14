/**
 * Friends a player removed (or who removed them) in the last FORMER_FRIEND_MS, kept in that player's own FriendRoomEvents
 * object next to the declines (friend-declines.ts), whose storage no older code checks, so this sets no rollback floor.
 * A report on a friend (safety-routes.ts) still works after unfriending first, for that long. The table is made by the
 * first removal of an accepted friend, holds at most MAX_FORMER_FRIENDS rows (the oldest go first) and goes with the
 * player's other friend events at erasure.
 */
export const FORMER_FRIEND_MS = 30 * 24 * 60 * 60 * 1000;
export const MAX_FORMER_FRIENDS = 64;
const SCHEMA = "CREATE TABLE former_friends (player_id TEXT PRIMARY KEY, until INTEGER NOT NULL) WITHOUT ROWID";
const known = new WeakMap<DurableObjectStorage, boolean>();
function present(storage: DurableObjectStorage): boolean {
  let found = known.get(storage);
  if (found === undefined) {
    found = storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name='former_friends'").toArray().length > 0;
    known.set(storage, found);
  }
  return found;
}
/** Whether `peer` was an accepted friend within the window. Reads one row at most. */
export function wasFriend(storage: DurableObjectStorage, peer: string, now: number): boolean {
  if (!present(storage)) return false;
  return (storage.sql.exec<{ until: number }>("SELECT until FROM former_friends WHERE player_id=?", peer).toArray()[0]?.until ?? 0) > now;
}
export function noteFormer(storage: DurableObjectStorage, peer: string, now: number): void {
  if (!present(storage)) { storage.sql.exec(SCHEMA); known.set(storage, true); }
  storage.sql.exec("DELETE FROM former_friends WHERE until<=?", now);
  storage.sql.exec("INSERT OR REPLACE INTO former_friends VALUES (?,?)", peer, now + FORMER_FRIEND_MS);
  storage.sql.exec("DELETE FROM former_friends WHERE player_id IN (SELECT player_id FROM former_friends ORDER BY until DESC LIMIT -1 OFFSET ?)", MAX_FORMER_FRIENDS);
}
export function dropFormer(storage: DurableObjectStorage): void {
  storage.sql.exec("DROP TABLE IF EXISTS former_friends"); known.delete(storage);
}
