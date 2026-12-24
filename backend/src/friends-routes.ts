import { ApiError, ID_PATTERN, boundedJson, object, randomToken, text, unwrap } from "./protocol";
import { bearerDigest } from "./http";
import { FRIEND_REFRESH_SECONDS, OLDER_APP_PAGE_ROWS, fitFriendsPage, friendCap, sameFriendLink, validSharedFriendRoom, type FriendBlockMemo, type FriendEdge, type FriendLink, type SharedFriendRoom, type SocialState } from "./friends";
import { interactionBlocked } from "./safety";
import { FRIEND_ALIAS_HEADER, aliasShaped, friendAliasFor, resolveFriendAlias } from "./friend-aliases";
import { announceToFriends } from "./live";
import { splitParty } from "./duels/routes";
import { tellSocial } from "./social-push";
import { displayNamesShown, shownName } from "./display-names";
import { limitCostly } from "./limits";
import { outfitOf } from "./outfit";
import { lookupUsername, shownUsername, usernameShaped, usernamesOn, usernamesShown } from "./usernames";
import { roomStub } from "./room-stub";

/** Opt-in request header for the optional `outfit` field ({h, ids}) on the rows of GET /v1/friends (friends and requests); older apps check exact row keys and read at most OLDER_APP_PAGE_ROWS rows. */
export const FRIEND_OUTFIT_HEADER = "X-AfterYou-Outfits";
const exact = (v: Record<string, unknown>, keys: string[]) => {
  if (Object.keys(v).length !== keys.length || keys.some(k => !Object.hasOwn(v, k)) || v.schema_version !== 1) throw new ApiError(400, "invalid_friend_request");
};
async function authorized(env: Env, owner: string, hash: string): Promise<void> {
  if (!await env.PLAYERS.getByName(owner).authorize(hash)) throw new ApiError(401, "invalid_auth");
}
/**
 * A 22-character id as before, an owner-reserved alias resolved to its id, or while usernames are on a username
 * resolved through the index (one read; `username` is then its key, for the holder's Player to confirm). An unknown
 * alias or username gets the same answer as an unknown id. Older apps send a lowercase name in the alias shape, so
 * names of letters and digits work for them too.
 */
async function friendCode(env: Env, value: unknown): Promise<{ id: string; username?: string }> {
  if (typeof value === "string" && !ID_PATTERN.test(value)) {
    const alias = aliasShaped(value) ? resolveFriendAlias(env, value) : null;
    if (alias) return { id: alias };
    const named = usernamesOn(env) && usernameShaped(value) ? await lookupUsername(env, value) : null;
    if (named) return { id: named.id, username: named.key };
    if (aliasShaped(value) || (usernamesOn(env) && usernameShaped(value))) throw new ApiError(404, "friend_unavailable");
  }
  return { id: text(value, ID_PATTERN, "invalid_friend_code") };
}
async function allowed(env: Env, owner: string, peer: string): Promise<void> {
  if (owner === peer) throw new ApiError(400, "invalid_friend_request");
  if (await interactionBlocked(env, owner, peer)) throw new ApiError(403, "player_blocked");
}
const responseLink = (owner: string, link: FriendLink, accepted = link.accepted) => ({ schema_version: 1, player_id: link.player_id, request_id: link.request_id,
  status: accepted ? "accepted" : link.requested_by === owner ? "outgoing" : "incoming" });
/** A pending request one side pushed out of a list at its link limit (player.ts oldestIncoming) also goes from its sender's list, so it never keeps a slot there. */
async function clearEvicted(env: Env, holder: string, evicted: FriendLink | null): Promise<void> {
  if (evicted) await env.PLAYERS.getByName(evicted.player_id).friendForget(evicted.player_id, holder, evicted.request_id).catch(() => undefined);
}
async function pair(env: Env, owner: string, peer: string, requestId: string): Promise<[FriendEdge, FriendEdge]> {
  const [a, b] = await Promise.all([env.PLAYERS.getByName(owner).friendEdge(owner, peer), env.PLAYERS.getByName(peer).friendEdge(peer, owner)]);
  if (!a || !b || a.link.request_id !== requestId || !sameFriendLink(a.link, b.link, owner)) throw new ApiError(409, "friend_request_changed");
  return [a, b];
}
async function accept(env: Env, owner: string, hash: string, peer: string, requestId: string) {
  await allowed(env, owner, peer);
  const [a, b] = await pair(env, owner, peer, requestId);
  if (a.link.requested_by !== peer) throw new ApiError(409, "friend_request_changed");
  // A repeat of an acceptance both sides already hold answers as it is, with no further calls or writes.
  if (a.link.accepted && b.link.accepted) return responseLink(owner, a.link);
  unwrap(await env.PLAYERS.getByName(owner).friendApprove(owner, hash, peer, requestId, friendCap(env)));
  await allowed(env, owner, peer); await authorized(env, owner, hash);
  const [approved] = await pair(env, owner, peer, requestId);
  if (!approved.link.accepted) throw new ApiError(409, "friend_request_changed");
  unwrap(await env.PLAYERS.getByName(peer).friendConfirm(peer, owner, requestId));
  const [current, other] = await pair(env, owner, peer, requestId);
  await allowed(env, owner, peer); await authorized(env, owner, hash);
  if (!current.link.accepted || !other.link.accepted) throw new ApiError(409, "friend_request_changed");
  // The one who asked hears the yes (a repeat of an acceptance both sides held returned above, so it tells nobody twice).
  await tellSocial(env, peer, "friend_accepted", requestId);
  return responseLink(owner, current.link);
}
/**
 * The friends list's block check, a pair hidden if either blocked the other: a pair the owner's Player already holds
 * (`memo`) costs nothing; the rest cost the owner's own list once plus one read per friend, as safety.ts partnerBlocks.
 * `made` is what this read found, for the Player to keep.
 */
function friendBlocks(env: Env, owner: string, memo: FriendBlockMemo) {
  const clear = new Set(memo.clear), hidden = new Set(memo.hidden), made: FriendBlockMemo = { generation: memo.generation, clear: [], hidden: [] };
  let own: Promise<Set<string>> | null = null;
  return {
    hidden: (peer: string) => hidden.has(peer),
    async blocked(peer: string): Promise<boolean> {
      if (clear.has(peer)) return false;
      own ??= env.SAFETY_PROFILES.getByName(owner).blocks(owner).then(value => new Set(value.blocked_players));
      const result = (await own).has(peer) || await env.SAFETY_PROFILES.getByName(peer).hasBlocked(peer, owner);
      (result ? made.hidden : made.clear).push(peer);
      return result;
    },
    made: () => made
  };
}
/** Never reserves a slot. The normal join route performs the authoritative join. */
async function sharedInvite(env: Env, host: string, visitor: string, shared: SharedFriendRoom | null) {
  if (!shared) return null;
  const result = await roomStub(env, shared.api_version, shared.room_id).friendInvite(host, visitor);
  if (!result.ok) return null;
  return { api_version: shared.api_version, ...result.value };
}

/** Authenticated only. No public player lookup, room discovery, or additional presence lease. */
/**
 * A friend request sent from a public duel (duels/public-routes.ts) carries an id that starts so. The sender's own
 * list leaves it out until it is accepted, so their phone never learns the other player's id without their yes.
 */
export const DUEL_REQUEST_PREFIX = "duelq";
const hiddenOutgoing = (link: { request_id: string; accepted: boolean; requested_by: string }, owner: string) => !link.accepted && link.requested_by === owner && link.request_id.startsWith(DUEL_REQUEST_PREFIX);

/**
 * A friend request from `owner` to `peer`, the one path both Add friend and a public duel's seat use: it repairs an
 * orphan, accepts a request already waiting the other way, or proposes and delivers a new one. `requestId`: the
 * new request's id (a public duel's starts with DUEL_REQUEST_PREFIX). `username`: the name the code gave, which the
 * peer must still hold. Answers the link as the owner sees it.
 */
export async function requestFriend(env: Env, owner: string, hash: string, peer: string, requestId = randomToken(16), username?: string) {
  const player = env.PLAYERS.getByName(owner), cap = friendCap(env);
  await allowed(env, owner, peer);
  // Reject nonexistent codes (and names their holder let go) before reserving the caller's limited slots.
  if (!await env.PLAYERS.getByName(peer).safetyIdentityActive(peer, username)) throw new ApiError(404, "friend_unavailable");
  // A player who declined this one lately answers as an unknown code does (friend-declines.ts); this Add clears the caller's own decline of the peer.
  const [barred] = await Promise.all([env.FRIEND_ROOM_EVENTS.getByName(peer).declined(owner), env.FRIEND_ROOM_EVENTS.getByName(owner).clearDecline(peer)]);
  if (barred) throw new ApiError(404, "friend_unavailable");
  const [local, remote] = await Promise.all([player.friendEdge(owner, peer), env.PLAYERS.getByName(peer).friendEdge(peer, owner)]);
  // A lost second DELETE reply can leave an orphan. Repair only on an
  // explicit Add action, never on a list read between proposal/delivery.
  if (local && !remote && (local.link.accepted || local.link.requested_by === peer)) unwrap(await player.friendForget(owner, peer, local.link.request_id, hash));
  if (remote && !local && (remote.link.accepted || remote.link.requested_by === owner)) {
    await authorized(env, owner, hash);
    unwrap(await env.PLAYERS.getByName(peer).friendForget(peer, owner, remote.link.request_id));
  } else if (remote && !local && remote.link.requested_by === peer) {
    // Both people explicitly chose Add. Finish delivery of their retained
    // proposal and apply this person's consent through the usual handshake.
    await authorized(env, owner, hash);
    await clearEvicted(env, owner, unwrap(await player.friendReceive(owner, peer, remote.link.request_id, remote.link.created_at, true, cap)).evicted);
    return accept(env, owner, hash, peer, remote.link.request_id);
  }
  const { link: proposed, evicted: pushedOut } = unwrap(await player.friendPropose(owner, hash, peer, requestId, cap));
  if (proposed.requested_by === peer) return accept(env, owner, hash, peer, proposed.request_id);
  const received = await env.PLAYERS.getByName(peer).friendReceive(peer, owner, proposed.request_id, proposed.created_at, false, cap);
  if (!received.ok) {
    await player.friendForget(owner, peer, proposed.request_id, hash);
    // The request this Add pushed out takes its place again, so a refused Add loses nobody's request.
    if (pushedOut) await player.friendReceive(owner, pushedOut.player_id, pushedOut.request_id, pushedOut.created_at, false, cap).catch(() => undefined);
    // The peer's full list is told apart from the sender's own (friendPropose answers friend_list_full for that).
    if (received.code === "friend_list_full") throw new ApiError(409, "friend_list_full_peer");
    return unwrap(received);
  }
  await clearEvicted(env, owner, pushedOut);
  await clearEvicted(env, peer, received.value.evicted);
  await tellSocial(env, peer, "friend_request", proposed.request_id);
  try {
    const [current, other] = await pair(env, owner, peer, proposed.request_id);
    await allowed(env, owner, peer); await authorized(env, owner, hash);
    if (other.link.accepted && !current.link.accepted) unwrap(await player.friendConfirm(owner, peer, proposed.request_id));
    return responseLink(owner, { ...current.link, accepted: other.link.accepted && (current.link.accepted || current.link.requested_by === owner) });
  } catch (error) {
    // If removal/recovery/deletion won the race, do not leave an actionable
    // invitation behind. Exact-token cleanup cannot remove a newer request.
    if (error instanceof ApiError && ["invalid_auth", "player_blocked", "friend_request_changed"].includes(error.code)) {
      await env.PLAYERS.getByName(peer).friendForget(peer, owner, proposed.request_id);
      await player.friendForget(owner, peer, proposed.request_id);
    }
    throw error;
  }
}

/**
 * GET /v1/friends past its first read. `social` is that read (friendList with `blocks`), which also checked the
 * device, so the route asks no separate auth() (index.ts).
 */
export async function friendsList(request: Request, env: Env, owner: string, hash: string, social: SocialState & { block_memo?: FriendBlockMemo; presence_until?: number }): Promise<unknown> {
  const player = env.PLAYERS.getByName(owner);
  // One edge read per friend carries the link, presence, sharing and names; blocks the owner's Player already
  // checked and still remembers are not asked again (player.ts friendBlocks).
  const names = displayNamesShown(request, env), usernames = usernamesShown(request, env), outfits = request.headers.get(FRIEND_OUTFIT_HEADER) === "1";
  const memo = social.block_memo ?? { generation: "", clear: [], hidden: [] };
  const blocks = friendBlocks(env, owner, memo);
  const friends = (await Promise.all(social.links.map(async link => {
    if (blocks.hidden(link.player_id)) return null;
    const other = await env.PLAYERS.getByName(link.player_id).friendEdge(link.player_id, owner, names, usernames, outfits, social.presence_until ?? 0);
    // A request can be between its two durable writes. Reads must not remove
    // one side while delivery is still in flight; pending links expire.
    if (!other || !sameFriendLink(link, other.link, owner)) {
      // An accepted edge could only exist after both proposal writes. Its
      // missing/replaced counterpart is a removal, not in-flight delivery.
      if (link.accepted) unwrap(await player.friendForget(owner, link.player_id, link.request_id, hash));
      return null;
    }
    const accepted = link.accepted && other.link.accepted;
    // Recorded turns can be joined while the host is away. Presence only
    // controls the online indicator; reciprocal consent and sharing grant access.
    const invite = accepted ? await sharedInvite(env, link.player_id, owner, other.shared_room) : null;
    if (await blocks.blocked(link.player_id)) return null;
    const remaining = accepted ? Math.max(0, Math.min(90, Math.ceil((other.presence_expires_at - Date.now()) / 1000))) : 0;
    return { player_id: link.player_id, request_id: link.request_id, status: accepted ? "accepted" : link.requested_by === owner ? "outgoing" : "incoming",
      online: remaining > 0, expires_after_seconds: remaining, join_available: invite !== null,
      ...(names ? { display_name: accepted ? shownName(other.display_name) : null } : {}),
      // A username shows on every row, a request too, so a player always knows who asked or whom they asked.
      ...(usernames ? { username: shownUsername(other.username) } : {}),
      // The worn look of a friend or a request, only for phones that ask (the picture is drawn once per hash on the phone).
      ...(outfits && other.look ? { outfit: await outfitOf(other.look) } : {}) };
  }))).filter(x => x !== null);
  // One batched local recheck replaces twenty same-owner RPCs. It also
  // reauthorizes the device after all peer/room I/O, honors removals and keeps the block checks this read made.
  const current = unwrap(await player.friendList(owner, hash, false, names, usernames, blocks.made()));
  // A block that involved the owner came in during this read: every row is checked again, afresh.
  const fresh = current.block_memo?.generation === memo.generation ? null : friendBlocks(env, owner, { generation: "", clear: [], hidden: [] });
  const unblocked = fresh ? await Promise.all(friends.map(row => fresh.blocked(row.player_id).then(blocked => !blocked))) : null;
  const visible = friends.filter((row, i) => (!unblocked || unblocked[i]) && current.links.some(link => link.player_id === row.player_id && link.request_id === row.request_id && !hiddenOutgoing(link, owner)));
  // Only clients that ask get the optional alias; older ones require exactly these five keys.
  const alias = request.headers.get(FRIEND_ALIAS_HEADER) === "2" ? friendAliasFor(env, owner) : undefined;
  return { schema_version: 1, friend_code: owner, ...(alias ? { friend_alias: alias } : {}), ...(names ? { display_name: shownName(current.display_name) } : {}), ...(usernames ? { username: shownUsername(current.username) } : {}), refresh_after_seconds: FRIEND_REFRESH_SECONDS, shared_room: current.shared_room, friends: outfits ? visible : fitFriendsPage(visible, OLDER_APP_PAGE_ROWS) };
}

export async function routeFriends(request: Request, path: string, owner: string, env: Env): Promise<unknown> {
  const hash = await bearerDigest(request), player = env.PLAYERS.getByName(owner);
  if (path === "/v1/friends/request" && request.method === "POST") {
    const input = object(await boundedJson(request, 1024)); exact(input, ["schema_version", "friend_code"]);
    const code = await friendCode(env, input.friend_code);
    return await requestFriend(env, owner, hash, code.id, undefined, code.username);
  }
  if (path === "/v1/friends/accept" && request.method === "POST") {
    const input = object(await boundedJson(request, 1024)); exact(input, ["schema_version", "player_id", "request_id"]);
    return accept(env, owner, hash, text(input.player_id, ID_PATTERN), text(input.request_id, ID_PATTERN));
  }
  if (path === "/v1/friends/share" && request.method === "POST") {
    const input = object(await boundedJson(request, 1024)); exact(input, ["schema_version", "room"]);
    if (input.room !== null && !validSharedFriendRoom(input.room)) throw new ApiError(400, "invalid_friend_request");
    if (input.room !== null) {
      unwrap(await roomStub(env, input.room.api_version, input.room.room_id).friendInvite(owner, owner));
    }
    const previous = unwrap(await player.friendList(owner, hash, false));
    // A change reaches every friend (hints and revokes below), so changes are in the costly class; a repeat is free.
    if (previous.shared_room?.room_id !== input.room?.room_id || previous.shared_room?.api_version !== input.room?.api_version) await limitCostly(env, "friend-share", owner);
    const { quiet, ...result } = unwrap(await player.friendShare(owner, hash, input.room));
    if (!quiet && (previous.shared_room?.room_id !== result.shared_room?.room_id || previous.shared_room?.api_version !== result.shared_room?.api_version)) {
      await Promise.all([announceToFriends(env, owner, previous.links),
        ...previous.links.filter(link => link.accepted).map(async link => { try { await env.FRIEND_ROOM_EVENTS.getByName(link.player_id).revoke(owner); } catch { /* eligibility rechecks still cancel a stale event */ } })]);
    }
    return { schema_version: 1, ...result };
  }
  const match = path.match(/^\/v1\/friends\/([A-Za-z0-9_-]{22})(\/join)?$/);
  if (match && (request.method === "DELETE" && !match[2] || request.method === "POST" && match[2])) {
    const input = object(await boundedJson(request, 1024)); exact(input, ["schema_version", "request_id"]);
    const peer = match[1], requestId = text(input.request_id, ID_PATTERN);
    if (request.method === "DELETE") {
      // The peer's side is always asked, so a lost reply's half removal is repaired; a removal of nothing writes nothing anywhere.
      const mine = unwrap(await player.friendForget(owner, peer, requestId, hash));
      const theirs = unwrap(await env.PLAYERS.getByName(peer).friendForget(peer, owner, requestId));
      // Removing a pending request from the peer is a decline (friend-declines.ts).
      if (mine.declined) await env.FRIEND_ROOM_EVENTS.getByName(owner).noteDecline(peer);
      // A friendship that ended stays reportable for 30 days (friend-former.ts), for both people.
      if (mine.accepted || theirs.accepted) await Promise.all([env.FRIEND_ROOM_EVENTS.getByName(owner).noteFormer(peer), env.FRIEND_ROOM_EVENTS.getByName(peer).noteFormer(owner)].map(promise => promise.catch(() => undefined)));
      if (mine.changed || theirs.changed) await Promise.all([env.FRIEND_ROOM_EVENTS.getByName(owner).revoke(peer), env.FRIEND_ROOM_EVENTS.getByName(peer).revoke(owner)].map(promise => promise.catch(() => undefined)));
      // Removing a duel partner ends the party too.
      if (mine.accepted || theirs.accepted) await splitParty(env, owner, peer, Date.now());
      return { schema_version: 1, removed: true };
    }
    await allowed(env, owner, peer);
    const [a, b] = await pair(env, owner, peer, requestId);
    if (!a.link.accepted || !b.link.accepted) throw new ApiError(409, "friend_not_joinable");
    const invite = await sharedInvite(env, peer, owner, b.shared_room);
    if (!invite) throw new ApiError(409, "friend_not_joinable");
    await allowed(env, owner, peer); await authorized(env, owner, hash);
    const [current, other] = await pair(env, owner, peer, requestId);
    if (!current.link.accepted || !other.link.accepted || other.shared_room?.room_id !== invite.room_id || other.shared_room.api_version !== invite.api_version) throw new ApiError(409, "friend_not_joinable");
    return { schema_version: 1, ...invite };
  }
  throw new ApiError(405, "method_not_allowed");
}
