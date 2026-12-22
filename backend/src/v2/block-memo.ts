import { isObject } from "../protocol";
import { PAIR_MEMO_TABLES, isLazyTable } from "../storage-schema";

/** A backstop only, for a block whose token change was lost. */
export const UNBLOCKED_MEMO_MS = 10 * 60_000;
const TABLE = PAIR_MEMO_TABLES[0];
export const isPairMemoTable = (row: { name: string; sql: string }): boolean => isLazyTable(PAIR_MEMO_TABLES, row);
type Memo = { pair: string | null; until: number; tokens: Map<string, string> };
const empty = (): Memo => ({ pair: null, until: 0, tokens: new Map() });
const present = (storage: DurableObjectStorage): boolean => storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", TABLE.name).toArray().length > 0;
function load(storage: DurableObjectStorage | undefined): Memo {
  const row = storage && present(storage) ? storage.sql.exec<{ data: string }>(`SELECT data FROM ${TABLE.name} WHERE id=1`).toArray()[0] : undefined;
  if (row) try {
    const value: unknown = JSON.parse(row.data);
    // An end further off than one window was not written by this rule.
    if (isObject(value) && typeof value.pair === "string" && Number.isSafeInteger(value.until) && Number(value.until) <= Date.now() + UNBLOCKED_MEMO_MS && isObject(value.tokens))
      return { pair: value.pair, until: Number(value.until), tokens: new Map(Object.entries(value.tokens).filter((entry): entry is [string, string] => typeof entry[1] === "string")) };
  } catch { /* unreadable: nothing remembered */ }
  return empty();
}

/**
 * One room's memory that its two players are not blocking each other, so the check before a room
 * request does not ask both SafetyProfiles each time.
 *
 * It keeps, per player, the safety token that player's request carried when the check last passed
 * (Player.safetyToken, read by auth() in the same call that checks the device). A block stores itself
 * and then gives both players a new random token before it answers, so from then on every request by
 * either player carries a token this room has not seen and is checked afresh. A blocked result forgets
 * everything, so a blocked pair is never remembered.
 *
 * With `storage` it is kept in one row, so it survives eviction: at most one write per player a window, plus one when a
 * player's token changed. A restore and an erasure drop it (forget). Code older than this row leaves it alone; see
 * block-memo-store.ts on rolling forward again after a rollback.
 */
export class UnblockedPairMemo {
  private memo: Memo | null = null;
  constructor(private readonly storage?: DurableObjectStorage) {}
  /** Drops what is remembered, stored and held. */
  forget(): void {
    this.storage?.sql.exec(`DROP TABLE IF EXISTS ${TABLE.name}`);
    this.memo = null;
  }
  private save(memo: Memo): void {
    if (!this.storage) return;
    this.storage.sql.exec(TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
    this.storage.sql.exec(`INSERT OR REPLACE INTO ${TABLE.name} VALUES (1,?)`, JSON.stringify({ pair: memo.pair, until: memo.until, tokens: Object.fromEntries(memo.tokens) }));
  }
  async blocked(requester: string, token: string, a: string, b: string | null, check: () => Promise<boolean>): Promise<boolean> {
    if (!b) return check();
    const pair = a < b ? `${a}:${b}` : `${b}:${a}`;
    const held = this.memo ??= load(this.storage);
    if (held.pair === pair && held.tokens.get(requester) === token && Date.now() < held.until) return false;
    const blocked = await check();
    // Read again: another request may have changed or dropped the memo while this check ran.
    const memo = this.memo ??= load(this.storage);
    if (blocked) { if (memo.pair !== null) this.forget(); return true; }
    if (memo.pair !== pair || Date.now() >= memo.until) { memo.pair = pair; memo.tokens.clear(); memo.until = Date.now() + UNBLOCKED_MEMO_MS; }
    else if (memo.tokens.get(requester) === token) return false;
    memo.tokens.set(requester, token);
    this.save(memo);
    return false;
  }
}
