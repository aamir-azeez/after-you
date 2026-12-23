import { errorCode, logWarning } from "./log";
import { fail, randomToken, type Outcome } from "./protocol";
import { SAFETY_PAUSE_TABLES, isLazyTable } from "./storage-schema";

/**
 * How a block reaches what other objects remember about it. The block is one row in the blocker's SafetyProfile; both
 * Players hold memos made from it (friends list checks, and the token under which rooms skip the check, v2/block-memo.ts).
 *
 * whileUntrusted asks both Players to trust nothing first, then stores the block, then lets them start again with
 * nothing remembered. A Player that cannot be asked means the block is refused and nothing is stored. Once it is stored
 * no later call has to arrive: a Player that never hears back stays paused until the pause runs out, and then begins
 * with a token no room has seen. The pause is a stored row, so a restart in between keeps it; the table is there only
 * while a pause is.
 */
export const PAUSE_MS = 30_000;
/** A block is stored within this long of asking, well inside the pause its Players gave it. */
export const STORE_WITHIN_MS = 10_000;
const TABLE = SAFETY_PAUSE_TABLES[0];
export const isSafetyPauseTable = (row: { name: string; sql: string }): boolean => isLazyTable(SAFETY_PAUSE_TABLES, row);

/** The pauses one Player is in: one for each block being stored, by a random id. */
export class SafetyPause {
  private held: Map<string, number> | null = null;
  constructor(private readonly storage: DurableObjectStorage) {}
  private load(): Map<string, number> {
    if (this.held) return this.held;
    let rows: { id: string; until: number }[] = [];
    try { rows = this.storage.sql.exec<{ id: string; until: number }>(`SELECT id,until FROM ${TABLE.name}`).toArray(); }
    catch (error) { if (!String(error).includes("no such table")) throw error; }
    return this.held = new Map(rows.map(row => [row.id, row.until]));
  }
  begin(id: string): void {
    const until = Date.now() + PAUSE_MS;
    this.load().set(id, until);
    this.storage.sql.exec(TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
    this.storage.sql.exec(`INSERT OR REPLACE INTO ${TABLE.name} VALUES (?,?)`, id, until);
  }
  end(id: string): void { if (this.load().has(id)) this.remove([id]); }
  /** Whether nothing remembered may be trusted, kept or handed out now. */
  active(): boolean {
    const held = this.load(), now = Date.now();
    if (held.size) this.remove([...held].filter(([, until]) => until <= now).map(([id]) => id));
    return held.size > 0;
  }
  private remove(ids: string[]): void {
    const held = this.load();
    if (!ids.length) return;
    if (ids.length === held.size) this.drop();
    else for (const id of ids) { this.storage.sql.exec(`DELETE FROM ${TABLE.name} WHERE id=?`, id); held.delete(id); }
  }
  /** Account erasure. */
  drop(): void { this.storage.sql.exec(`DROP TABLE IF EXISTS ${TABLE.name}`); this.held?.clear(); }
}

/** Stores a block that involves `players` with `store`, while none of them trusts anything remembered. */
export async function whileUntrusted<T>(env: Env, players: string[], store: () => Outcome<T> | Promise<Outcome<T>>): Promise<Outcome<T>> {
  const id = randomToken(16), asked = Date.now();
  // One more try each, on a fresh stub: a refused block matters, and an end that arrives leaves no pause row behind.
  const pause = (player: string) => env.PLAYERS.getByName(player).pauseSafety(id), end = (player: string) => env.PLAYERS.getByName(player).rotateSafetyToken(id);
  try {
    await Promise.all(players.map(player => pause(player).catch(() => pause(player))));
    if (Date.now() - asked > STORE_WITHIN_MS) throw new Error("late");
  } catch (error) {
    logWarning("block_not_stored", { error: errorCode(error) });
    return fail(503, "block_unavailable");
  }
  const stored = await store();
  await Promise.all(players.map(player => end(player).catch(() => end(player)).catch(error => logWarning("block_pause_left", { error: errorCode(error) }))));
  return stored;
}
