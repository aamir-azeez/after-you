import { makeSocialHint, notificationsConfigured, type SocialKind } from "./notifications";
import { SOCIAL_PUSH_TABLES, isLazyTable } from "./storage-schema";

/** Per kind of social push to one player: at least this far apart, and at most this many in any day. */
export const SOCIAL_PUSH_GAP_MS = 60_000, SOCIAL_PUSH_DAILY = 8;
const TABLE = SOCIAL_PUSH_TABLES[0];
export const isSocialPushTable = (row: { name: string; sql: string }): boolean => isLazyTable(SOCIAL_PUSH_TABLES, row);
/**
 * Whether one more `kind` push may go now, counted if so. The times are kept in the recipient's own storage, so the limits
 * hold after the object is evicted: one row written for a push that goes, nothing for one that is skipped.
 */
export function takeSocialPush(storage: DurableObjectStorage, kind: SocialKind, now: number): boolean {
  let row: { data: string } | undefined;
  try { row = storage.sql.exec<{ data: string }>(`SELECT data FROM ${TABLE.name} WHERE id=1`).toArray()[0]; }
  catch (error) { if (!String(error).includes("no such table")) throw error; }
  const log = (row ? JSON.parse(row.data) : {}) as Partial<Record<SocialKind, number[]>>;
  const recent = (log[kind] ?? []).filter(at => now - at < 86_400_000);
  if (recent.length >= SOCIAL_PUSH_DAILY || (recent.length > 0 && now - recent[recent.length - 1]! < SOCIAL_PUSH_GAP_MS)) return false;
  storage.sql.exec(TABLE.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec(`INSERT OR REPLACE INTO ${TABLE.name} VALUES (1,?)`, JSON.stringify({ ...log, [kind]: [...recent, now] }));
  return true;
}
/** Account erasure. */
export function dropSocialPushes(storage: DurableObjectStorage): void { storage.sql.exec(`DROP TABLE IF EXISTS ${TABLE.name}`); }

/**
 * One push to `player` for a social event (notifications.ts SocialHint). The callers have already checked blocks in both
 * directions (`allowed`, `friends`), so nobody who blocked the sender is told. One Player request, only with notifications
 * configured; best effort, never fails the request that caused it.
 */
export async function tellSocial(env: Env, player: string, kind: SocialKind, key: string): Promise<void> {
  if (!notificationsConfigured(env)) return;
  try { await env.PLAYERS.getByName(player).deliverSocialNotification(player, await makeSocialHint(kind, key)); } catch { /* the lists are the authority */ }
}
