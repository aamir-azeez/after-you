import { ApiError, HASH_PATTERN, fail, isObject, ok, unwrap, type Outcome } from "./protocol";
import { safetyMembers } from "./safety-routes";
import { interactionBlocked } from "./safety";
import type { CampaignRoomContext } from "./v2/campaign-room-access";
import { MemoryBudget } from "./limits";

export const PRESENCE_SESSION = /^[a-f0-9]{36}$/;
export const PRESENCE_HEARTBEAT_SECONDS = 30;
/**
 * A lease's life. The phone heartbeats every 30 seconds and is told leases last 90 (presencePolicy, and every read caps
 * what it shows at 90), so a lease extended only in its last minute (PRESENCE_EXTEND_WITHIN_MS) still survives one lost
 * heartbeat while costing one write a minute.
 */
export const PRESENCE_TTL_MS = 120_000;
export const MAX_PRESENCE_SESSIONS = 8;
/** A heartbeat for a lease with more than this left writes nothing, so a phone's 30 second heartbeat writes about once a minute. */
export const PRESENCE_EXTEND_WITHIN_MS = 60_000;
/**
 * Lease rows a Player adds or removes in a minute at most (a new session, an offline). A phone makes one pair per
 * focus change; past this an answer is the usual one with nothing written: an online lease waits for the next
 * heartbeat and an offline one simply expires. Memory only.
 */
export const PRESENCE_CHANGES_PER_MINUTE = 10;
export const presenceChangeBudget = (): MemoryBudget => new MemoryBudget(PRESENCE_CHANGES_PER_MINUTE, 60_000);
/**
 * Friends whose list read (friends-routes.ts, friendEdge with `watch`) looked at this player's presence lately are the ones
 * with a Friends screen open now. Past this a watcher is forgotten, and a come-online reaches only the rest.
 */
export const PRESENCE_WATCH_MS = 180_000;
/** The lease a presence hint tells a watcher to show: what every read shows at most (presencePolicy). */
export const PRESENCE_HINT_SECONDS = 90;
/** Who read this player's presence in the last PRESENCE_WATCH_MS, newest last; never more than `cap` (the friend count). Memory only. */
export class PresenceWatchers {
  private readonly seen = new Map<string, number>();
  constructor(private readonly cap: number) {}
  note(peer: string, now: number): void {
    this.seen.delete(peer);
    this.prune(now);
    if (this.seen.size >= this.cap) this.seen.delete(this.seen.keys().next().value!);
    this.seen.set(peer, now);
  }
  recent(now: number): string[] { this.prune(now); return [...this.seen.keys()]; }
  forget(peer: string): void { this.seen.delete(peer); }
  clear(): void { this.seen.clear(); }
  get size(): number { return this.seen.size; }
  private prune(now: number): void {
    for (const [peer, at] of this.seen) { if (now - at < PRESENCE_WATCH_MS) break; this.seen.delete(peer); }
  }
}
export const PRESENCE_TABLES = [
  { name: "presence_leases", schema: "CREATE TABLE presence_leases (session_id TEXT PRIMARY KEY, device_hash TEXT NOT NULL, expires_at INTEGER NOT NULL)" },
  { name: "presence_alarm", schema: "CREATE TABLE presence_alarm (id INTEGER PRIMARY KEY CHECK(id=1), due_at INTEGER NOT NULL)" }
] as const;
type Lease = { session_id: string; device_hash: string; expires_at: number };
export type PresencePolicy = { schema_version: 1; heartbeat_seconds: 30; expires_after_seconds: 90 };
export type RoomPresence = { schema_version: 1; partner_joined: boolean; partner_online: boolean; expires_after_seconds: number };
export const presencePolicy = (): PresencePolicy => ({ schema_version: 1, heartbeat_seconds: PRESENCE_HEARTBEAT_SECONDS, expires_after_seconds: 90 });
export function initializePresence(storage: DurableObjectStorage): void {
  for (const table of PRESENCE_TABLES) storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
}
/** Revocation is synchronous with identity rotation/deletion. The owned alarm
 * may remain until its imminent cleanup, but no session remains visible. */
export function clearPresence(storage: DurableObjectStorage): void { storage.sql.exec("DELETE FROM presence_leases"); }
export function prunePresence(storage: DurableObjectStorage, now = Date.now()): void {
  storage.sql.exec("DELETE FROM presence_leases WHERE expires_at<=?", now);
}
/** Only this exact operational state may be omitted from portable snapshots.
 * An earlier alarm is valid after a read prunes expired leases or identity
 * rotation removes them. Unowned alarms and malformed rows remain a hold. */
export function presenceAlarmOwned(storage: DurableObjectStorage, actual: number | null, consumed = false): boolean {
  const leases = storage.sql.exec<Lease>("SELECT session_id,device_hash,expires_at FROM presence_leases LIMIT 9").toArray();
  const markers = storage.sql.exec<{ id: number; due_at: number }>("SELECT id,due_at FROM presence_alarm LIMIT 2").toArray();
  const raw = storage.sql.exec<{ data: string }>("SELECT data FROM identity WHERE id=1").toArray()[0];
  let identity: unknown = null; try { if (raw) identity = JSON.parse(raw.data); } catch { return false; }
  if (leases.length > MAX_PRESENCE_SESSIONS || leases.some(row => !PRESENCE_SESSION.test(row.session_id) || !HASH_PATTERN.test(row.device_hash) ||
    !Number.isSafeInteger(row.expires_at) || row.expires_at <= 0 || !isObject(identity) || identity.state !== "active" || row.device_hash !== identity.device_hash)) return false;
  if (!markers.length) return actual === null && leases.length === 0;
  if (markers.length !== 1 || markers[0].id !== 1 || !Number.isSafeInteger(markers[0].due_at) || markers[0].due_at <= 0) return false;
  return (actual === markers[0].due_at || (consumed && actual === null)) && leases.every(row => markers[0].due_at <= row.expires_at);
}
/**
 * Caller owns one SQLite transaction and has already verified alarm ownership. The marker holds the Player's
 * one alarm: the earliest lease expiry, or `extra` (the monthly grant's wake, pollen/grant-alarm.ts) when that
 * is sooner. A marker earlier than every lease, or with no lease at all, is what presenceAlarmOwned already
 * accepts (and older code too: its alarm prunes, finds nothing and clears it). Writes only on a change.
 */
export async function schedulePresence(storage: DurableObjectStorage, extra: number | null = null): Promise<void> {
  const lease = storage.sql.exec<{ due_at: number | null }>("SELECT MIN(expires_at) AS due_at FROM presence_leases").one().due_at;
  const next = lease === null ? extra : extra === null ? lease : Math.min(lease, extra);
  const marker = storage.sql.exec<{ due_at: number }>("SELECT due_at FROM presence_alarm WHERE id=1").toArray()[0]?.due_at ?? null;
  if (next === null) { if (marker !== null) storage.sql.exec("DELETE FROM presence_alarm"); await storage.deleteAlarm(); return; }
  if (marker !== next) storage.sql.exec("INSERT OR REPLACE INTO presence_alarm VALUES (1,?)", next);
  if (await storage.getAlarm() !== next) await storage.setAlarm(next);
}
export async function resetPresence(storage: DurableObjectStorage): Promise<void> {
  clearPresence(storage); storage.sql.exec("DELETE FROM presence_alarm"); await storage.deleteAlarm();
}
/** A room's pair as its membership read answers it (RoomV2.safetyMembers); `public_duel`: a public duel's room, whose partner may be a stranger. */
export type RoomPair = { host_id: string; guest_id: string | null; public_duel?: true };
/** The room's half of a partner presence read: its pair and the partner's lease end (0 when nothing was read). */
export type PartnerLease = RoomPair & { expires_at: number };
const presenceAnswer = (joined: boolean, expires: number): RoomPresence => {
  const seconds = Math.max(0, Math.min(90, Math.ceil((expires - Date.now()) / 1000)));
  return { schema_version: 1, partner_joined: joined, partner_online: seconds > 0, expires_after_seconds: seconds };
};

/**
 * The room's half of GET /v2/rooms/<id>/presence (RoomV2.partnerPresence), once its pair gate passed (membership, then
 * blocks through the room's memo). A public duel's room, or one with no partner yet, answers here with nothing read:
 * a stranger never learns when you are online. Otherwise the partner's lease is read, then the room reads its own
 * membership again (no request), so a join, leave or erasure that landed while the read was out answers 409 or 404.
 */
export async function partnerLease(env: Env, player: string, pair: RoomPair, again: () => Promise<Outcome<RoomPair>>): Promise<Outcome<PartnerLease>> {
  const partner = player === pair.host_id ? pair.guest_id : pair.host_id;
  if (pair.public_duel || partner === null) return ok({ ...pair, expires_at: 0 });
  const expires_at = await env.PLAYERS.getByName(partner).presenceExpiry(partner);
  const current = await again(); if (!current.ok) return current;
  if (current.value.host_id !== pair.host_id || current.value.guest_id !== pair.guest_id) return fail(409, "room_membership_changed");
  return ok({ ...pair, expires_at });
}

/**
 * The only public read is through a room both identities actually share. An ordinary Relay room (no Story context)
 * takes the one shared path: auth() already checked the device and gave `safetyToken`; the room gates the pair with
 * its block memo and reads the partner's lease (partnerLease). Every guard that can withhold the answer then runs
 * after that read: the room's own membership read inside it, and here the asker's device and room link again, in the
 * same call that gives their current safety token. A block involving the asker gives them a new token before it
 * answers (safety.ts rotateSafetyTokens), so an unchanged token means no block landed since auth(); any other token
 * checks both block lists. 4 requests with a warm memo (auth, room, partner, asker), 2 for a public duel's room.
 * Legacy rooms and Story contexts keep the full sequence (legacyRoomPresence).
 */
export async function roomPresence(env: Env, owner: string, deviceHash: string, family: "legacy" | "relay", roomId: string, context?: CampaignRoomContext, safetyToken?: string): Promise<RoomPresence> {
  if (family !== "relay" || context !== undefined) return legacyRoomPresence(env, owner, deviceHash, family, roomId, context);
  const lease = unwrap(await env.ROOMS_V2.getByName(roomId).partnerPresence(owner, safetyToken));
  const joined = (owner === lease.host_id ? lease.guest_id : lease.host_id) !== null;
  if (lease.public_duel || !joined) return presenceAnswer(joined, 0);
  const access = await env.PLAYERS.getByName(owner).authorizeRoom(deviceHash, roomId);
  if (!access.authorized) throw new ApiError(401, "invalid_auth");
  if (!access.linked) throw new ApiError(404, "room_not_found");
  if ((safetyToken === undefined || access.safety_token !== safetyToken) && await interactionBlocked(env, lease.host_id, lease.guest_id)) throw new ApiError(403, "player_blocked");
  return presenceAnswer(true, lease.expires_at);
}

/** Legacy rooms (no block memo) and Story contexts: membership and both block lists before and after the partner's read. */
async function legacyRoomPresence(env: Env, owner: string, deviceHash: string, family: "legacy" | "relay", roomId: string, context?: CampaignRoomContext): Promise<RoomPresence> {
  const members = await safetyMembers(env, owner, family, roomId, context);
  if (await interactionBlocked(env, members.host_id, members.guest_id)) throw new ApiError(403, "player_blocked");
  const partner = owner === members.host_id ? members.guest_id : members.host_id;
  const expires = partner ? await env.PLAYERS.getByName(partner).presenceExpiry(partner) : 0;
  // A peer deletion or block may complete while the presence RPC is suspended.
  const current = await safetyMembers(env, owner, family, roomId, context);
  if (current.host_id !== members.host_id || current.guest_id !== members.guest_id) throw new ApiError(409, "room_membership_changed");
  if (await interactionBlocked(env, current.host_id, current.guest_id)) throw new ApiError(403, "player_blocked");
  if (!await env.PLAYERS.getByName(owner).authorize(deviceHash)) throw new ApiError(401, "invalid_auth");
  if (context) {
    const latest = await safetyMembers(env, owner, family, roomId, context);
    if (latest.host_id !== members.host_id || latest.guest_id !== members.guest_id) throw new ApiError(409, "room_membership_changed");
  }
  // A public duel's partner may be a stranger, who never learns when you are online.
  return presenceAnswer(partner !== null, members.public_duel ? 0 : expires);
}
