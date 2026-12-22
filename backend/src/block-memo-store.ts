import { ID_PATTERN, isObject, randomToken } from "./protocol";
import { FRIEND_BLOCK_CLEAR_MS, FRIEND_BLOCK_HIDDEN_MS, type FriendBlockMemo, type FriendLink } from "./friends";
import { BLOCK_MEMO_TABLES, isLazyTable } from "./storage-schema";

/**
 * What a Player remembers about blocks, kept in one row so it survives eviction: its safety token (rooms skip the block
 * check for a token they have seen pass, v2/block-memo.ts) and the friends list's block checks (friends-routes.ts).
 *
 * The one rule: a block that involves this player replaces the row (rotate) before the block is answered, so nothing
 * remembered from before it is trusted again. Anything missing or unreadable reads as "nothing remembered", which only
 * costs a check. A restore and an erasure drop the table (dropBlockMemo). The table is made by the first token or check.
 *
 * Code older than this table neither reads nor rotates it. After a rollback, wait FRIEND_BLOCK_CLEAR_MS before rolling
 * forward again, so nothing stored before the rollback is still trusted when this code returns.
 */
const TABLE = BLOCK_MEMO_TABLES[0];
type Memo = { token: string; clear: Map<string, number>; hidden: Map<string, number> };
/** Write-through copy of the row; null: nothing stored. */
const loaded = new WeakMap<DurableObjectStorage, Memo | null>();

export const isBlockMemoTable = (row: { name: string; sql: string }): boolean => isLazyTable(BLOCK_MEMO_TABLES, row);
const present = (storage: DurableObjectStorage): boolean => storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", TABLE.name).toArray().length > 0;

/** Times from the future are dropped: they would be trusted for longer than a check is good for. */
function checks(value: unknown): Map<string, number> {
  const now = Date.now();
  return new Map(Array.isArray(value) ? value.filter((entry): entry is [string, number] =>
    Array.isArray(entry) && typeof entry[0] === "string" && ID_PATTERN.test(entry[0]) && Number.isSafeInteger(entry[1]) && entry[1] <= now) : []);
}
function read(storage: DurableObjectStorage): Memo | null {
  let memo = loaded.get(storage);
  if (memo !== undefined) return memo;
  memo = null;
  const row = present(storage) ? storage.sql.exec<{ data: string }>(`SELECT data FROM ${TABLE.name} WHERE id=1`).toArray()[0] : undefined;
  if (row) try {
    const value: unknown = JSON.parse(row.data);
    if (isObject(value) && typeof value.token === "string" && ID_PATTERN.test(value.token)) memo = { token: value.token, clear: checks(value.clear), hidden: checks(value.hidden) };
  } catch { /* unreadable: nothing remembered */ }
  loaded.set(storage, memo);
  return memo;
}
function write(storage: DurableObjectStorage, memo: Memo): Memo {
  storage.sql.exec(TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec(`INSERT OR REPLACE INTO ${TABLE.name} VALUES (1,?)`, JSON.stringify({ token: memo.token, clear: [...memo.clear], hidden: [...memo.hidden] }));
  loaded.set(storage, memo);
  return memo;
}
const fresh = (): Memo => ({ token: randomToken(16), clear: new Map(), hidden: new Map() });
const current = (storage: DurableObjectStorage): Memo => read(storage) ?? write(storage, fresh());

/** The token rooms remember this player under. Stored the first time it is asked for. */
export const safetyToken = (storage: DurableObjectStorage): string => current(storage).token;
/** A block involving this player: a new token and no remembered checks. */
export function rotateBlockMemo(storage: DurableObjectStorage): void { write(storage, fresh()); }
export function dropBlockMemo(storage: DurableObjectStorage): void {
  storage.sql.exec(`DROP TABLE IF EXISTS ${TABLE.name}`);
  loaded.delete(storage);
}
/** What the memo says of one friend now: "clear", "hidden" (one of the pair blocked the other), or "unknown". */
export function friendBlockState(storage: DurableObjectStorage, peer: string): "clear" | "hidden" | "unknown" {
  const now = Date.now(), memo = read(storage);
  if (now - (memo?.hidden.get(peer) ?? -Infinity) < FRIEND_BLOCK_HIDDEN_MS) return "hidden";
  return now - (memo?.clear.get(peer) ?? -Infinity) < FRIEND_BLOCK_CLEAR_MS ? "clear" : "unknown";
}
/** The checks a friends list read may start from. Its generation is the safety token, so any block since changes it. */
export function friendBlocksKnown(storage: DurableObjectStorage, links: readonly FriendLink[]): FriendBlockMemo {
  const memo = current(storage), now = Date.now(), linked = links.map(link => link.player_id);
  return { generation: memo.token, clear: linked.filter(id => now - (memo.clear.get(id) ?? -Infinity) < FRIEND_BLOCK_CLEAR_MS),
    hidden: linked.filter(id => now - (memo.hidden.get(id) ?? -Infinity) < FRIEND_BLOCK_HIDDEN_MS) };
}
/** Keeps checks made under `seen.generation` for friends still on the list; checks from before a rotation are dropped. Writes only on a change. */
export function noteFriendBlocks(storage: DurableObjectStorage, seen: FriendBlockMemo, links: readonly FriendLink[]): void {
  const memo = read(storage);
  if (!memo || seen.generation !== memo.token) return;
  const now = Date.now(), linked = new Set(links.map(link => link.player_id));
  let changed = false;
  for (const map of [memo.clear, memo.hidden]) for (const id of map.keys()) if (!linked.has(id)) changed = map.delete(id);
  for (const id of seen.clear) if (linked.has(id)) { memo.hidden.delete(id); memo.clear.set(id, now); changed = true; }
  for (const id of seen.hidden) if (linked.has(id)) { memo.clear.delete(id); memo.hidden.set(id, now); changed = true; }
  if (changed) write(storage, memo);
}
