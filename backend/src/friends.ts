import { hasExactKeys, ID_PATTERN, fail, isObject, ok, type Outcome } from "./protocol";
import { isMember } from "./room-departure";
import { duelLink } from "./duels/room-link";
import { flags, type ServerVars } from "./flags";
import type { Look } from "./pollen/catalog";

export const MAX_FRIENDS = 20;
/** The friend cap while FRIEND_CAP_50 is on, and the most links any stored list may hold, so a list grown then stays readable after it goes off. */
export const LARGE_FRIEND_CAP = 50;
/** How many links a list may grow to now: LARGE_FRIEND_CAP while FRIEND_CAP_50 is on, else MAX_FRIENDS. A list already longer keeps its links. */
export const friendCap = (env: ServerVars): number => flags.friendCap50(env) ? LARGE_FRIEND_CAP : MAX_FRIENDS;
/**
 * Pending incoming requests a player holds at most. They sit in the same stored list as friends but do not count
 * against the friend cap (ownLinkCount); a new one past this, or past LARGE_FRIEND_CAP links in all, takes the place
 * of the oldest, so the newest requests stay. Accepted friends and requests the player sent are never pushed out.
 * Alone it fits the stored list (MAX_FRIENDS + this is LARGE_FRIEND_CAP), so no stored format changes.
 */
export const MAX_INCOMING_REQUESTS = 30;
/** The most rows an app that does not ask for outfits reads in one friends page (apps before 0.9.0 refuse more). */
export const OLDER_APP_PAGE_ROWS = 20;
export const FRIEND_REFRESH_SECONDS = 30;
/** How long the friends list trusts a pair it found unblocked (player.ts friendBlocks); every new block ends it sooner. */
export const FRIEND_BLOCK_CLEAR_MS = 15 * 60_000;
/** How long the friends list keeps hiding a pair it found blocked without asking again, so an unblock shows within a minute. */
export const FRIEND_BLOCK_HIDDEN_MS = 60_000;
/** The block checks one friends list read started from or made (player.ts friendBlocks): friend ids, by what was found. */
export type FriendBlockMemo = { generation: string; clear: string[]; hidden: string[] };
export function validFriendBlockMemo(v: unknown): v is FriendBlockMemo {
  return isObject(v) && typeof v.generation === "string" && v.generation.length <= 32 && [v.clear, v.hidden].every(ids => Array.isArray(ids) && ids.length <= LARGE_FRIEND_CAP && ids.every(id => typeof id === "string" && ID_PATTERN.test(id)));
}
export const FRIEND_REQUEST_TTL_MS = 7 * 24 * 60 * 60 * 1000;
export type SharedFriendRoom = { api_version: 1 | 2; room_id: string };
export type FriendLink = { player_id: string; request_id: string; requested_by: string; accepted: boolean; created_at: number };
export type SocialState = { schema_version: 1; links: FriendLink[]; shared_room: SharedFriendRoom | null; next_refresh_at: number };
/** `display_name` and `username` only when the caller asked for them (display-names.ts, usernames.ts). */
export type FriendEdge = { link: FriendLink; shared_room: SharedFriendRoom | null; presence_expires_at: number; display_name?: string | null; username?: string | null; look?: Look };
export type FriendRoomInvite = { room_id: string; invite_code: string };
export const emptySocial = (): SocialState => ({ schema_version: 1, links: [], shared_room: null, next_refresh_at: 0 });
export function validSharedFriendRoom(v: unknown): v is SharedFriendRoom {
  return isObject(v) && hasExactKeys(v, ["api_version", "room_id"]) && (v.api_version === 1 || v.api_version === 2) && typeof v.room_id === "string" && ID_PATTERN.test(v.room_id);
}
export function validSocial(v: unknown, owner: string): v is SocialState {
  return isObject(v) && hasExactKeys(v, ["schema_version", "links", "shared_room", "next_refresh_at"]) && v.schema_version === 1 &&
    Number.isSafeInteger(v.next_refresh_at) && Number(v.next_refresh_at) >= 0 && (v.shared_room === null || validSharedFriendRoom(v.shared_room)) &&
    Array.isArray(v.links) && v.links.length <= LARGE_FRIEND_CAP && new Set(v.links.map(x => isObject(x) ? x.player_id : null)).size === v.links.length &&
    v.links.every(x => isObject(x) && hasExactKeys(x, ["player_id", "request_id", "requested_by", "accepted", "created_at"]) && typeof x.player_id === "string" && ID_PATTERN.test(x.player_id) && x.player_id !== owner &&
      typeof x.request_id === "string" && ID_PATTERN.test(x.request_id) && (x.requested_by === owner || x.requested_by === x.player_id) && typeof x.accepted === "boolean" && Number.isSafeInteger(x.created_at) && Number(x.created_at) > 0);
}
/** Requests others sent this owner that wait for an answer and have not run out (the badge on Home's Friends row), at most MAX_INCOMING_REQUESTS. */
export function pendingRequestCount(links: readonly FriendLink[], owner: string, now: number): number {
  return Math.min(MAX_INCOMING_REQUESTS, links.filter(link => !link.accepted && link.requested_by !== owner && link.created_at + FRIEND_REQUEST_TTL_MS > now).length);
}
/** A request another player sent that still waits for an answer. */
export const isIncomingRequest = (link: FriendLink): boolean => !link.accepted && link.requested_by === link.player_id;
/** The links that count against the friend cap: friends and the requests this player sent. Incoming requests do not. */
export const ownLinkCount = (links: readonly FriendLink[]): number => links.filter(link => !isIncomingRequest(link)).length;
/** The oldest pending request a list holds from someone else, the one a newer request takes the place of; null when there is none. */
export function oldestIncoming(links: readonly FriendLink[]): FriendLink | null {
  return links.filter(isIncomingRequest).reduce<FriendLink | null>((oldest, link) => oldest === null || link.created_at < oldest.created_at ? link : oldest, null);
}
/**
 * Makes room in `links` for one more link. `incoming`: the new link is a request from someone else (it needs no
 * friend-cap room); otherwise it counts against `cap`. Answers the pending request to push out (null when none is
 * needed) or "full" when nothing may be pushed out: a list of friends and sent requests at `cap`, or one at
 * LARGE_FRIEND_CAP links holding no incoming request to give up.
 */
export function roomForLink(links: readonly FriendLink[], cap: number, incoming: boolean): { evict: FriendLink | null } | "full" {
  if (!incoming && ownLinkCount(links) >= cap) return "full";
  const tooMany = links.length >= LARGE_FRIEND_CAP || incoming && links.filter(isIncomingRequest).length >= MAX_INCOMING_REQUESTS;
  if (!tooMany) return { evict: null };
  const evict = oldestIncoming(links);
  return evict ? { evict } : "full";
}
/** The friends page for an app that reads at most `limit` rows: friends and sent requests first, then the newest incoming ones that fit. `rows` run oldest first. */
export function fitFriendsPage<T extends { status: string }>(rows: readonly T[], limit: number): T[] {
  if (rows.length <= limit) return [...rows];
  let free = Math.max(0, limit - rows.filter(row => row.status !== "incoming").length);
  const keep = new Set<T>();
  for (let i = rows.length - 1; i >= 0; i--) if (rows[i].status !== "incoming" || free-- > 0) keep.add(rows[i]);
  return rows.filter(row => keep.has(row));
}
export function sameFriendLink(a: FriendLink, b: FriendLink, owner: string): boolean {
  return b.player_id === owner && a.request_id === b.request_id && a.requested_by === b.requested_by;
}

/** Binding-only projection: do not move recordings/checkpoints between objects
 * for a foreground friends refresh. SQL extracts only these five metadata fields. */
export function friendRoomInvite(storage: DurableObjectStorage, host: string, visitor: string): Outcome<FriendRoomInvite> {
  const row = storage.sql.exec<{ room_id: string | null; host_id: string | null; guest_id: string | null; invite_code: string | null; invite_expires_at: string | null }>(
    "SELECT json_extract(data,'$.room_id') AS room_id,json_extract(data,'$.host_id') AS host_id,json_extract(data,'$.guest_id') AS guest_id,json_extract(data,'$.invite_code') AS invite_code,json_extract(data,'$.invite_expires_at') AS invite_expires_at FROM room WHERE id=1 AND json_extract(data,'$.deleted') IS NOT 1"
  ).toArray()[0];
  if (!ID_PATTERN.test(host) || !ID_PATTERN.test(visitor) || !row || row.host_id !== host || !isMember(storage, row, host) || !row.room_id || !row.invite_code || !/^[A-F0-9]{20}$/.test(row.invite_code)) return fail(404, "room_not_found");
  // A duel's room is its pair's alone: it is never shared and its code is never handed out (duels/room-link.ts).
  if (duelLink(storage)) return fail(409, "room_full");
  // A guest who left the room is no longer its guest, so they get no invitation back.
  if (visitor !== host && row.guest_id !== null && !(row.guest_id === visitor && isMember(storage, row, visitor))) return fail(409, "room_not_available");
  const expiry = Date.parse(row.invite_expires_at ?? "");
  // The host can share an existing partnership; an expired invitation never
  // prevents that same guest from returning through the ordinary join route.
  const returning = row.guest_id !== null && (visitor === host || row.guest_id === visitor);
  if (!returning && (!Number.isFinite(expiry) || expiry <= Date.now())) return fail(410, "invite_expired");
  return ok({ room_id: row.room_id, invite_code: row.invite_code });
}
