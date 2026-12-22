/**
 * Friends a player removed (or who removed them) in the last FORMER_FRIEND_MS, kept in that player's own FriendRoomEvents
 * object next to the declines (friend-declines.ts), whose storage no older code checks, so this sets no rollback floor.
 * A report on a friend (safety-routes.ts) still works after unfriending first, for that long. The table is made by the
 * first removal of an accepted friend, holds at most MAX_FORMER_FRIENDS rows (the oldest go first) and goes with the
 * player's other friend events at erasure.
 *
 * Players met in a match (a public duel, a queue co-op room, a room joined by code) are kept the same way in
 * recent_partners, for the same window and cap, so the profile Report (safety-routes.ts) works on anyone the
 * reporter played with in the last month, friend or not. Both tables are read together by `reportable`, one request.
 */
export const FORMER_FRIEND_MS = 30 * 24 * 60 * 60 * 1000;
export const MAX_FORMER_FRIENDS = 64;
export const RECENT_PARTNER_MS = FORMER_FRIEND_MS;
export const MAX_RECENT_PARTNERS = 64;
const TABLES = ["former_friends", "recent_partners"] as const;
/** friend_declines has the same shape and is kept the same way (friend-declines.ts), but is dropped on its own. */
type Table = typeof TABLES[number] | "friend_declines";
const known = new WeakMap<DurableObjectStorage, Partial<Record<Table, boolean>>>();
export function present(storage: DurableObjectStorage, table: Table): boolean {
  let seen = known.get(storage);
  if (!seen) { seen = {}; known.set(storage, seen); }
  return seen[table] ??= storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", table).toArray().length > 0;
}
export function held(storage: DurableObjectStorage, table: Table, peer: string, now: number): boolean {
  return present(storage, table) && (storage.sql.exec<{ until: number }>(`SELECT until FROM ${table} WHERE player_id=?`, peer).toArray()[0]?.until ?? 0) > now;
}
/** Writes `peers` into `table` (made on first use), expired rows gone, the oldest past `max` gone. */
export function note(storage: DurableObjectStorage, table: Table, peers: readonly string[], now: number, ms: number, max: number): void {
  if (!present(storage, table)) { storage.sql.exec(`CREATE TABLE ${table} (player_id TEXT PRIMARY KEY, until INTEGER NOT NULL) WITHOUT ROWID`); known.get(storage)![table] = true; }
  storage.sql.exec(`DELETE FROM ${table} WHERE until<=?`, now);
  for (const peer of peers) storage.sql.exec(`INSERT OR REPLACE INTO ${table} VALUES (?,?)`, peer, now + ms);
  storage.sql.exec(`DELETE FROM ${table} WHERE player_id IN (SELECT player_id FROM ${table} ORDER BY until DESC LIMIT -1 OFFSET ?)`, max);
}
/** Whether `peer` was an accepted friend within the window. Reads one row at most. */
export function wasFriend(storage: DurableObjectStorage, peer: string, now: number): boolean { return held(storage, "former_friends", peer, now); }
/** Whether `peer` was a match partner within the window. Reads one row at most. */
export function wasPartner(storage: DurableObjectStorage, peer: string, now: number): boolean { return held(storage, "recent_partners", peer, now); }
/** A former friend or a recent match partner: who this player may still report by id. */
export function reportable(storage: DurableObjectStorage, peer: string, now: number): boolean { return wasFriend(storage, peer, now) || wasPartner(storage, peer, now); }
export function noteFormer(storage: DurableObjectStorage, peer: string, now: number): void { note(storage, "former_friends", [peer], now, FORMER_FRIEND_MS, MAX_FORMER_FRIENDS); }
export function notePartners(storage: DurableObjectStorage, peers: readonly string[], now: number): void { if (peers.length) note(storage, "recent_partners", peers, now, RECENT_PARTNER_MS, MAX_RECENT_PARTNERS); }
/** Forgets that `table` exists, after it was dropped on its own. */
export function forget(storage: DurableObjectStorage, table: Table): void { delete known.get(storage)?.[table]; }
export function dropFormer(storage: DurableObjectStorage): void {
  for (const table of TABLES) storage.sql.exec(`DROP TABLE IF EXISTS ${table}`);
  known.delete(storage);
}
