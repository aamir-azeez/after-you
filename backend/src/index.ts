import { routeTesterSwitch } from "./tester-switches";
import { erasingV2Rooms } from "./public-match-rules";
import { routePhotosSetting } from "./photos-setting";
import { routePhotoTransfer } from "./photo-transfer-routes";
import { PHOTO_PURGE_PREFIX, routePhotoPurge } from "./photo-purge-routes";
import { JSON_HEADERS, errorResponse, json, result, bearerDigest } from "./http";
import { flags } from "./flags";
import { APP } from "./config";
import { requestLogLine, shouldLog } from "./request-log";
import { ApiError, ID_PATTERN, SECRET_PATTERN, IDEMPOTENCY_PATTERN, boundedJson, canonicalJson, digest, exactKeys, integer, inviteRoomId, legacySimulationVersion, newInvite, object, parseInvite, randomToken, recording, text, type RoomSnapshot, unwrap } from "./protocol";
import { entitlement } from "./entitlement";
import { requireHostAccess } from "./v2/host-access";
import { PRESENCE_SESSION, roomPresence } from "./presence";
import { friendsList, routeFriends } from "./friends-routes";
import { routeProfile } from "./profile";
import { USERNAME_PATH, routeUsername } from "./usernames";
import { friendNotifications, publishSocialRoom, socialInbox } from "./social-routes";
import { ROOM_INBOX_CLOSED_HEADER, closedInboxVersion, ROOM_INBOX_FRIEND_REQUESTS_HEADER, ROOM_INBOX_LEAVE_HEADER, ROOM_INBOX_HARD_HEADER, ROOM_INBOX_OPEN_TURNS_HEADER, ROOM_INBOX_REDO_HEADER, redoInboxVersion } from "./room-inbox";
import { endReactionsWanted } from "./v2/end-reactions";
import { DISPLAY_NAME_PATH, displayNamesShown, friendLinkCode, namesRoomRoute, routeDisplayName, routeFriendLinkName } from "./display-names";
import { leaveRoom, requireInPlay } from "./room-leave";
import { resolveInvitation } from "./invitation-resolve";
import { LIVE_PATH, forwardLiveUpgrade } from "./live";
import { abilitiesFor, energyFor, fruitsFor, grantHint, levelsFor, paidUntil, pollenAuthView, pollenEarning, pollenRoute, pollenMember, pollenMemberRoute, pollenStagesRoute, pollenTurnRoute, routePollen, stagesReply, walletMode } from "./pollen/routes";
import type { PollenMember } from "./pollen/turn-facts";
import type { HistoryView, PollenReceipt, WalletView } from "./pollen/wallet";
import { looksDuelRoute, looksMemberRoute, memberLookOf } from "./pollen/looks-routes";
import { chatAsked } from "./v2/chat-rooms";
import { routeChatAccount } from "./typed-chat-routes";
import { facePacksTurnRoute, servedFaceVersion } from "./v2/face-packs";
import type { Look } from "./pollen/catalog";
export { FriendRoomEvents } from "./friend-room-events";
import { friendEventsCapable } from "./friend-room-events";
import { publicPolicy } from "./public-policy";
import { appStatus, clientReach } from "./app-status";
import { requireInteraction, routeSafety } from "./safety-routes";
import { noteMatch } from "./match-partners";
import { routeSafetyOperator } from "./safety-operator";
import { requireOperator } from "./operator-auth";
import { routeOperatorResolve } from "./operator-players";
import { routeOperatorGrant } from "./pollen/operator-grant";
export { SafetyProfile, SafetyInbox } from "./safety";
import { deleteLinkedIdentity, roomDeletionDispatcher, roomLinkVersion, type RoomLink } from "./room-links";
import { reserveWithinRoomLimit } from "./room-limit";
import { indexedLegacyRooms, indexedRoomInbox, pageOffset, settleFromRoomIndex, withNext } from "./room-index-lists";
import { routeV2 } from "./v2/routes";
import { BINDING_PATTERN, friendAlertsOptedIn, registrationPlatform, validNotificationToken } from "./notifications";
export { PhotoTransfer, PhotoTransferBudget } from "./photo-transfer";
export { Player } from "./player";
export { PlatformLinks } from "./platform-links";
import { routePlatform, routePlatformRestore } from "./platform-routes";
import { CLIENT_UPDATE_REQUIRED, PLATFORM_REQUIRED, gatedWrite, platformExempt, platformRequired, unnamedClient, wantsPlatform } from "./platform-gate";
export { Room } from "./room";
export { RoomV2 } from "./v2/room";
export { LeaderboardBoard } from "./leaderboards/board";
export { LeaderboardMember } from "./leaderboards/member";
export { PollenClaims } from "./pollen/claims";
export { UsernameIndex } from "./username-index";
export { MatchQueue } from "./queue/match-queue";
import { queueJoinRoute, routeQueue } from "./queue/routes";
import { routeLeaderboardRead, routeLeaderboards } from "./leaderboards/routes";
import { OPERATOR_PREFIX as LEADERBOARD_OPERATOR_PREFIX, routeLeaderboardOperator } from "./leaderboards/operator";
import { forgetLeaderboardPlayer, forgetLeaderboardPlayerIfKnown } from "./leaderboards/members";
import { DUEL_INVITES_HEADER, inboxDuelInvites, routeDuels } from "./duels/routes";
import { limitAuth, limitCostly, limitIdentity, limitCostlyRoute, limitPlayer, limitPublic, limitRoomHost } from "./limits";
import { maskedResponse } from "./duels/public-mask";

/**
 * Every route under a room id except leave, which is already a quiet success for a room the caller has
 * no link to and never opens it. A player with no link to that room gets 404 room_not_found before any
 * room object is opened.
 */
const ROOM_ROUTE = /^\/v[12]\/rooms\/([A-Za-z0-9_-]{22})(?:\/(?!leave(?:\/|$))|$)/;
/** The credential headers of a signed-in request, checked for form, and the per-address limit. The Player checks the token. */
async function credentials(request: Request, env: Env): Promise<{ id: string; hash: string }> {
  const id = request.headers.get("X-Player-Id");
  if (!id || !ID_PATTERN.test(id)) throw new ApiError(401, "invalid_auth");
  const value = request.headers.get("Authorization");
  if (!value?.startsWith("Bearer ")) throw new ApiError(401, "invalid_auth");
  const token = value.slice(7);
  if (!SECRET_PATTERN.test(token)) throw new ApiError(401, "invalid_auth");
  // Per address before the Player is asked, so requests with bad credentials cost no Player request past it.
  await limitAuth(request, env);
  return { id, hash: await digest(token) };
}
/** The platform account rule for this request: the code a player with no platform link is refused with, or null. */
function platformRefusal(request: Request, path: string, env: Env, id: string): string | null {
  if (!gatedWrite(request, path) || !platformRequired(request, env) || platformExempt(env, id)) return null;
  return unnamedClient(request, env) ? CLIENT_UPDATE_REQUIRED : PLATFORM_REQUIRED;
}
/** An app naming no version is refused whether or not it is linked. */
function requirePlatformLink(refusal: string | null, linked: boolean | undefined): void {
  if (refusal !== null && (refusal === CLIENT_UPDATE_REQUIRED || linked !== true)) throw new ApiError(403, refusal);
}
/**
 * POST /v1/presence, in one Player request: updatePresence checks the device and the platform rule itself before it
 * writes. The player limit comes after it, since only a checked token may count against a player.
 */
async function presenceHeartbeat(request: Request, path: string, env: Env): Promise<Response> {
  const { id, hash } = await credentials(request, env), player = env.PLAYERS.getByName(id), refusal = platformRefusal(request, path, env, id);
  let input: Record<string, unknown>;
  try {
    input = object(await boundedJson(request, 1024));
    if (Object.keys(input).length !== 3 || input.schema_version !== 1 || typeof input.session_id !== "string" || !PRESENCE_SESSION.test(input.session_id) || typeof input.online !== "boolean") throw new ApiError(400, "invalid_presence_request");
  } catch (error) {
    // A bad body is told only to a caller who passes the checks a good one would.
    const access = await player.authorizeAccess(hash);
    if (!access.authorized) throw new ApiError(401, "invalid_auth");
    await limitPlayer(env, id);
    requirePlatformLink(refusal, access.platform);
    throw error;
  }
  const outcome = await player.updatePresence(id, hash, input.session_id as string, input.online as boolean, refusal);
  if (!outcome.ok && outcome.code === "invalid_auth") throw new ApiError(401, "invalid_auth");
  await limitPlayer(env, id);
  return result(outcome);
}
/**
 * The authenticated player, and on a room route its current safety token (Player.authorizeRoom).
 * While display names are on, a room route, room creation and joining also learn the player's
 * display name from the same call (`memberName`: a name, or null when anonymous); otherwise undefined.
 * While Pollen earning is on, a turn, room creation and joining learn the player's Full Journey end
 * the same way (`pollen`), and the wallet reads get their answer from it (`pollenView`).
 * While looks are on, a turn, room creation and joining learn the look the player wears the same way (`memberLook`), as do the duel routes that keep it (looksDuelRoute).
 * A turn from a phone that sends faces beyond the everyday ones learns the faces the player owns the same way (`facePacks`, v2/face-packs.ts).
 */
async function auth(request: Request, env: Env, path: string, deleting = false): Promise<{ playerId: string; safetyToken?: string; memberName?: string | null; pollen?: PollenMember; pollenView?: WalletView | HistoryView; memberLook?: Look; facePacks?: string[]; platformLinked: boolean; pollenStages?: unknown; erased: boolean }> {
  const { id, hash } = await credentials(request, env);
  const player = env.PLAYERS.getByName(id), room = ROOM_ROUTE.exec(path)?.[1];
  // The same single Player call either way; a room route also learns whether the room is linked.
  const memberRoute = pollenMemberRoute(request, path, env), view = pollenAuthView(request, path, env), looks = looksMemberRoute(request, path, env) || looksDuelRoute(request, path, env);
  // A queue join learns the caller's Full Journey end the same way (paid levels, priority; queue/routes.ts).
  const queueJoin = queueJoinRoute(request, path);
  const access: { authorized: boolean; linked: boolean; platform?: boolean; safety_token?: string; display_name?: string | null; fj_until?: number; pollen?: WalletView | HistoryView; look?: Look; owned_faces?: string[]; pollen_stages?: Record<string, PollenReceipt> } = room !== undefined ? await player.authorizeRoom(hash, room, pollenTurnRoute(request, path, env), looks, facePacksTurnRoute(request, path), pollenStagesRoute(request, path, env), request.method !== "GET")
    : namesRoomRoute(request, path, env) || memberRoute || looks || queueJoin ? await player.authorizeNamed(hash, memberRoute || queueJoin, looks) : view !== null ? await player.authorizeWallet(hash, view, walletMode(request, env), grantHint(request), fruitsFor(request, env), energyFor(request, env), clientReach(request), levelsFor(request, env), abilitiesFor(request, env))
    : wantsPlatform(request, path, env) ? await player.authorizeAccess(hash, deleting) : { authorized: await player.authorize(hash, deleting), linked: true };
  // A retried deletion whose first answer never reached the phone: its receipt says it is done, and once that has
  // expired (safety.ts ERASURE_RECEIPT_DAYS) the erased mark does, to the same credential only (leaderboards/member.ts erasedBy),
  // so the phone can still clear its own copy. Anyone else gets the 401 of an id nobody had.
  const erased = !access.authorized && deleting && (await env.SAFETY_PROFILES.getByName(id).deletionReceipt(id, hash)
    || await env.LEADERBOARD_MEMBERS.getByName(id).erasedBy(hash) && await player.identityErased());
  if (!access.authorized && !erased) throw new ApiError(401, "invalid_auth");
  await limitPlayer(env, id);
  if (!access.linked) throw new ApiError(404, "room_not_found");
  // The platform account rule (platform-gate.ts): the mark rides on the identity read above. Wallet reads never carry it and are never gated.
  requirePlatformLink(platformRefusal(request, path, env, id), access.platform);
  return { playerId: id, erased, safetyToken: access.safety_token, memberName: flags.displayNames(env) ? access.display_name : undefined, pollen: pollenMember(access), pollenView: access.pollen, memberLook: looks ? memberLookOf(access) : undefined,
    facePacks: Array.isArray(access.owned_faces) ? access.owned_faces : undefined, platformLinked: access.platform === true, pollenStages: access.pollen_stages ? stagesReply(request, env, access.pollen_stages) : undefined };
}
async function ensurePremium(snapshot: RoomSnapshot, nextLevel: boolean, env: Env): Promise<void> {
  if (snapshot.level_index + (nextLevel ? 1 : 0) < 3) return;
  await requireHostAccess(snapshot.host_id, env);
}
export default {
  /** One privacy-safe log line per request: method, templated path, status, ApiError code, duration. Nothing else is ever logged. */
  async fetch(request: Request, env: Env, ctx?: ExecutionContext): Promise<Response> {
    const started = Date.now(); const seen: { code?: string } = {};
    const response = await handle(request, env, ctx, seen);
    if (shouldLog(response.status, Math.random())) console.log(JSON.stringify(requestLogLine(request.method, new URL(request.url).pathname, response.status, seen.code, Date.now() - started)));
    return response;
  }
} satisfies ExportedHandler<Env>;
async function handle(request: Request, env: Env, ctx: ExecutionContext | undefined, seen: { code?: string }): Promise<Response> {
  {
    try {
      const url = new URL(request.url); const path = url.pathname;
      const policy = publicPolicy(request, env); if (policy) return policy;
      if (url.search) throw new ApiError(400, "query_not_supported");
      if (path === "/health" && request.method === "GET") return json({ status: "ok", api_version: 1, environment: APP.environment });
      // The friend link page's headline name: public, read-only, limited per address.
      const linkCode = friendLinkCode(path);
      if (linkCode !== null && request.method === "GET") { await limitPublic(request, env); return await routeFriendLinkName(request, linkCode, env); }
      // Public: whether this client must update before playing online (app-status.ts).
      if (path === "/v1/app-status" && request.method === "GET") { await limitPublic(request, env); return json(appStatus(request, env)); }
      if (path.startsWith("/operator/players/")) { await limitPublic(request, env); await requireOperator(request, env); return json(await routeOperatorResolve(request, path, env) ?? await routeOperatorGrant(request, path, env) ?? (() => { throw new ApiError(404, "not_found"); })()); }
      if (path.startsWith("/operator/safety/")) { await limitPublic(request, env); return json(await routeSafetyOperator(request, path, env)); }
      if (path.startsWith(LEADERBOARD_OPERATOR_PREFIX)) { await limitPublic(request, env); return await routeLeaderboardOperator(request, path, env, work => ctx?.waitUntil(work)); }
      // Absent unless CONFIG lists LEADERBOARDS: a board read is public and cached, so it needs no Player request.
      const board = await routeLeaderboardRead(request, path, env); if (board) return board;
      // Absent unless CONFIG lists PHOTO_PURGE_ENABLED: the path then falls through to auth() as before.
      if (path.startsWith(PHOTO_PURGE_PREFIX) && flags.photoPurge(env)) { await limitPublic(request, env); return json(await routePhotoPurge(request, path, env)); }
      if (request.method === "OPTIONS") return new Response(null, { status: 405, headers: JSON_HEADERS });
      if (path === "/v1/identity" && request.method === "POST") {
        await limitIdentity(request, env); const input = object(await boundedJson(request, 4096)); exactKeys(input, []);
        const player_id = randomToken(16), device_token = randomToken(), recovery_code = randomToken();
        unwrap(await env.PLAYERS.getByName(player_id).create(player_id, await digest(device_token), await digest(recovery_code)));
        return json({ player_id, device_token, recovery_code }, 201);
      }
      if (path === "/v1/identity/recover" && request.method === "POST") {
        await limitPublic(request, env); const input = object(await boundedJson(request, 4096));
        exactKeys(input, ["player_id", "recovery_code", "idempotency_key", "next_device_token", "next_recovery_code"]);
        // Legacy clients cannot safely receive server-generated secrets if their
        // response is lost. Reject that protocol without rotating anything.
        if (input.idempotency_key === undefined || input.next_device_token === undefined || input.next_recovery_code === undefined) throw new ApiError(400, "recovery_request_required");
        const player_id = text(input.player_id, ID_PATTERN), recovery = text(input.recovery_code, SECRET_PATTERN);
        const idempotency_key = text(input.idempotency_key, IDEMPOTENCY_PATTERN);
        const nextDevice = text(input.next_device_token, SECRET_PATTERN), nextRecovery = text(input.next_recovery_code, SECRET_PATTERN);
        const requestHash = await digest(canonicalJson({ player_id, recovery_code: recovery, idempotency_key, next_device_token: nextDevice, next_recovery_code: nextRecovery }));
        return result(await env.PLAYERS.getByName(player_id).recover(await digest(recovery), await digest(nextDevice), await digest(nextRecovery), requestHash));
      }
      // Absent unless CONFIG lists PLAY_GAMES_ENABLED or GAME_CENTER_ENABLED: the path then falls through to auth() as before.
      const restored = await routePlatformRestore(request, path, env); if (restored) return restored;
      if (path === "/v1/identity/deletion-ack" && request.method === "POST") {
        await limitPublic(request, env);
        const owner = text(request.headers.get("X-Player-Id"), ID_PATTERN, "invalid_auth");
        const authorization = request.headers.get("Authorization");
        if (!authorization?.startsWith("Bearer ") || !SECRET_PATTERN.test(authorization.slice(7))) throw new ApiError(401, "invalid_auth");
        const input = object(await boundedJson(request, 1024)); exactKeys(input, ["schema_version"]);
        if (Object.keys(input).length !== 1 || input.schema_version !== 1) throw new ApiError(400, "invalid_safety_request");
        const deviceHash = await digest(authorization.slice(7)), acknowledged = await env.SAFETY_PROFILES.getByName(owner).acknowledgeDeletion(owner, deviceHash);
        if (acknowledged.ok) await env.LEADERBOARD_MEMBERS.getByName(owner).confirmErased(deviceHash);
        return result(acknowledged);
      }
      // The two timer reads of a signed-in phone ask their Player once: the call that does the work checks the device.
      if (path === "/v1/presence" && request.method === "POST") return await presenceHeartbeat(request, path, env);
      if (path === "/v1/friends" && request.method === "GET") {
        const { id, hash } = await credentials(request, env);
        const first = await env.PLAYERS.getByName(id).friendList(id, hash, true, false, false, true);
        if (!first.ok && first.code === "invalid_auth") throw new ApiError(401, "invalid_auth");
        await limitPlayer(env, id);
        return json(await friendsList(request, env, id, hash, unwrap(first)));
      }
      const { playerId, safetyToken, memberName, pollen, pollenView, memberLook, facePacks, platformLinked, pollenStages, erased } = await auth(request, env, path, path === "/v1/identity" && request.method === "DELETE");
      const player = env.PLAYERS.getByName(playerId);
      await limitCostlyRoute(request, path, playerId, env);
      // Absent unless a platform games flag is on: the paths then answer 404 as before.
      const platform = await routePlatform(request, path, playerId, env); if (platform) return platform;
      // Absent unless CONFIG lists LIVE_CONNECTION_ENABLED: the path then answers 404 as before.
      if (path === LIVE_PATH && flags.liveConnection(env)) return await forwardLiveUpgrade(request, player, await bearerDigest(request));
      if (path === "/v1/room-inbox") {
        if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
        const showClosed = closedInboxVersion(request.headers.get(ROOM_INBOX_CLOSED_HEADER)), showLeft = request.headers.get(ROOM_INBOX_LEAVE_HEADER) === "1";
        // The face on the friend's latest turn, only for clients that show it.
        const showReactions = endReactionsWanted(request), showNames = displayNamesShown(request, env);
        // A friend's duel party invites, for Home's notice: only on the first page, only for clients that show them.
        const offset = pageOffset(request), invites = offset === 0 && request.headers.get(DUEL_INVITES_HEADER) === "1" ? inboxDuelInvites(env, playerId, Date.now()) : Promise.resolve({});
        const [page, waiting] = await Promise.all([indexedRoomInbox(playerId, env, showClosed, showLeft, offset, showReactions, showNames, servedFaceVersion(request, env), redoInboxVersion(request.headers.get(ROOM_INBOX_REDO_HEADER), request.headers.get("X-AfterYou-Redo-Extras")), request.headers.get(ROOM_INBOX_OPEN_TURNS_HEADER) === "1", offset === 0 && request.headers.get(ROOM_INBOX_FRIEND_REQUESTS_HEADER) === "1", request.headers.get(ROOM_INBOX_HARD_HEADER) === "1", chatAsked(request)), invites]);
        return await maskedResponse(withNext(json({ ...page.body, ...waiting }), page.next), playerId);
      }
      if (path === DISPLAY_NAME_PATH) return json(await routeDisplayName(request, playerId, env));
      if (path === "/v1/profile/photos") return json(await routePhotosSetting(request, playerId, env));
      if (path === USERNAME_PATH) return json(await routeUsername(request, playerId, env));
      // Absent unless CONFIG lists PROFILES: the path then answers as before.
      const profile = await routeProfile(request, path, playerId, env); if (profile) return profile;
      if (pollenRoute(path, env)) return json(await routePollen(request, path, playerId, env, pollenView));
      const leaderboards = await routeLeaderboards(request, path, playerId, env); if (leaderboards !== null) return json(leaderboards);
      const duels = await routeDuels(request, path, playerId, env, memberLook); if (duels !== null) return json(duels);
      const queue = await routeQueue(request, path, playerId, env, Date.now(), pollen, work => ctx?.waitUntil(work)); if (queue !== null) return json(queue);
      if (path === "/v1/invitations/resolve") return json(await resolveInvitation(request, env));
      if (path === "/v1/social/inbox") {
        if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
        return await maskedResponse(json(await socialInbox(playerId, env, friendEventsCapable(request))), playerId);
      }
      if (path === "/v1/social/publication") return json(await publishSocialRoom(request, playerId, env));
      const friendNotificationsMatch = path.match(/^\/v1\/friends\/([A-Za-z0-9_-]{22})\/notifications$/);
      if (friendNotificationsMatch) return json(await friendNotifications(request, playerId, friendNotificationsMatch[1], env));
      if (path === "/v1/friends" || path.startsWith("/v1/friends/")) return json(await routeFriends(request, path, playerId, env));
      // A POST went to presenceHeartbeat above.
      if (path === "/v1/presence") throw new ApiError(405, "method_not_allowed");
      const presenceMatch = path.match(/^\/v([12])\/rooms\/([A-Za-z0-9_-]{22})\/presence$/);
      if (presenceMatch) {
        if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
        return json(await roomPresence(env, playerId, await bearerDigest(request), presenceMatch[1] === "1" ? "legacy" : "relay", presenceMatch[2], safetyToken));
      }
      if (path === "/v1/tester/full-journey-off") return json(await routeTesterSwitch(request, playerId, env));
      if (path.startsWith("/v1/safety/")) return json(await routeSafety(request, path, playerId, env));
      // Absent unless CONFIG lists TYPED_CHAT_ENABLED: the paths then answer 404.
      const chatAccount = await routeChatAccount(request, path, playerId, env); if (chatAccount !== null) return json(chatAccount);
      if (path === "/v1/photo-transfer" || path.startsWith("/v1/photo-transfer/")) return await routePhotoTransfer(request, path, playerId, env);
      if (path === "/v1/notifications/registration" && (request.method === "POST" || request.method === "DELETE")) {
        const input = object(await boundedJson(request, 8192));
        exactKeys(input, ["schema_version", "binding_epoch", ...(request.method === "POST" ? ["token"] : [])]);
        if (input.schema_version !== 1) throw new ApiError(400, "invalid_notification_registration");
        const epoch = text(input.binding_epoch, BINDING_PATTERN, "invalid_notification_registration");
        const deviceHash = await bearerDigest(request);
        if (request.method === "DELETE") return result(await player.unregisterNotifications(deviceHash, epoch));
        if (!validNotificationToken(input.token)) throw new ApiError(400, "invalid_notification_registration");
        const platform = registrationPlatform(request);
        if (platform === "invalid") throw new ApiError(400, "invalid_notification_registration");
        return result(await player.registerNotifications(deviceHash, input.token, epoch, friendEventsCapable(request), platform, friendAlertsOptedIn(request)));
      }
      if (path === "/v1/notifications/categories" && request.method === "POST") {
        // Separate from registration, whose exact keys older servers enforce.
        const input = object(await boundedJson(request, 1024));
        exactKeys(input, ["schema_version", "binding_epoch", "redo_requests"]);
        if (input.schema_version !== 1 || typeof input.redo_requests !== "boolean") throw new ApiError(400, "invalid_notification_categories");
        const epoch = text(input.binding_epoch, BINDING_PATTERN, "invalid_notification_categories");
        return result(await player.setNotificationCategories(await bearerDigest(request), epoch, input.redo_requests));
      }
      if (path === "/v1/identity" && request.method === "GET") return json({ player_id: playerId });
      if (path === "/v1/identity" && request.method === "DELETE") {
        if (erased || await env.SAFETY_PROFILES.getByName(playerId).deletionReceipt(playerId, await bearerDigest(request))) return json({ deleted: true });
        const deviceHash = await bearerDigest(request);
        // Every leaderboard forgets the player first; a retried deletion runs it again. While leaderboards
        // are off only a player who ever touched them is forgotten (a blank member's read stores nothing),
        // and a failure here never holds up the deletion.
        if (flags.leaderboards(env)) await forgetLeaderboardPlayer(env, playerId, deviceHash);
        else await forgetLeaderboardPlayerIfKnown(env, playerId, deviceHash).catch(() => undefined);
        const dispatcher = roomDeletionDispatcher(env.ROOMS, erasingV2Rooms(env));
        return result(await deleteLinkedIdentity(playerId, player, dispatcher, deviceHash));
      }
      if (path === "/v1/entitlement" && request.method === "GET") {
        // While Pollen earning is on, the Full Journey end this check reports is noted by the authorize call it already makes.
        let until: number | undefined;
        const checked = await entitlement(playerId, env, pollenEarning(env) ? value => { until = value; } : undefined, () => limitCostly(env, "entitlement", playerId));
        if (!await player.authorize(await bearerDigest(request), false, pollenEarning(env) ? paidUntil(checked, until) : undefined)) throw new ApiError(401, "invalid_auth");
        return json(checked);
      }
      // A public duel's room shows a phone its partner's stand-in, never their id (duels/public-mask.ts).
      if (path.startsWith("/v2/")) return await maskedResponse(await routeV2(request, path, playerId, env, safetyToken, memberName, pollen, memberLook, facePacks, platformLinked, pollenStages), playerId);
      if (path === "/v1/rooms" && request.method === "GET") {
        const page = await indexedLegacyRooms(playerId, env, pageOffset(request)); return withNext(json(page.body), page.next);
      }
      if (path === "/v1/rooms" && request.method === "POST") {
        await limitRoomHost(env, playerId);
        const input = object(await boundedJson(request, 4096)); exactKeys(input, ["idempotency_key", "simulation_version"]);
        const key = text(input.idempotency_key, IDEMPOTENCY_PATTERN);
        const simulationVersion = legacySimulationVersion(input.simulation_version === undefined ? 1 : input.simulation_version);
        const invite_code = newInvite();
        const proposed: RoomLink = { room_id: await inviteRoomId(invite_code, 1), invite_code, host: true };
        const link = unwrap(await reserveWithinRoomLimit(env, playerId, settled => player.reserveRoom(key, proposed, settled), settleFromRoomIndex, work => ctx?.waitUntil(work)));
        return result(await env.ROOMS.getByName(link.room_id).initialize(link.room_id, playerId, link.invite_code, simulationVersion));
      }
      if (path === "/v1/rooms/join" && request.method === "POST") {
        const input = object(await boundedJson(request, 4096)); exactKeys(input, ["invite_code", "simulation_version"]);
        const supportedSimulationVersion = legacySimulationVersion(input.simulation_version === undefined ? 1 : input.simulation_version);
        const code = parseInvite(input.invite_code), roomId = await inviteRoomId(code, 1);
        const alreadyLinked = (await player.listRooms()).some(link => roomLinkVersion(link) === 1 && link.room_id === roomId);
        unwrap(await reserveWithinRoomLimit(env, playerId, settled => player.addRoom({ room_id: roomId, invite_code: "", host: false }, settled), settleFromRoomIndex, work => ctx?.waitUntil(work)));
        const joined = await env.ROOMS.getByName(roomId).join(playerId, code, supportedSimulationVersion);
        if (!joined.ok) { if (!alreadyLinked) await player.removeRoom(roomId); return result(joined); }
        if (!await player.authorize(await bearerDigest(request))) {
          await env.ROOMS.getByName(roomId).eraseForPlayer(playerId); throw new ApiError(401, "identity_unavailable");
        }
        await noteMatch(env, [playerId], [joined.value.host_id]);
        return result(joined);
      }
      const match = path.match(/^\/v1\/rooms\/([a-zA-Z0-9_-]{22})(?:\/(turns|fork|advance|collection|reactions|redo|leave))?$/);
      if (!match) throw new ApiError(404, "not_found");
      const roomId = match[1], operation = match[2]; const room = env.ROOMS.getByName(roomId);
      if (operation === "leave") {
        if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
        return json(await leaveRoom(request, playerId, env, 1, roomId));
      }
      if (request.method !== "DELETE") await requireInteraction(env, playerId, "legacy", roomId);
      if (operation === "redo") {
        if (request.method === "GET") return result(await room.redo(playerId, undefined, await bearerDigest(request)));
        if (request.method === "POST") return result(await room.redo(playerId, await boundedJson(request, 4096), await bearerDigest(request)));
        throw new ApiError(405, "method_not_allowed");
      }
      if (!operation && request.method === "GET") return result(await room.snapshot(playerId));
      if (!operation && request.method === "DELETE") {
        await requireInPlay(request, () => room.memberRoomState(playerId));
        const deleted = unwrap(await room.eraseForPlayer(playerId)); await player.removeRoom(roomId); return json(deleted);
      }
      if (operation === "collection" && request.method === "GET") return json({ islands: unwrap(await room.collection(playerId)) });
      if (request.method !== "POST" || operation === "collection") throw new ApiError(405, "method_not_allowed");
      const input = object(await boundedJson(request));
      exactKeys(input, ["base_revision", "idempotency_key", ...(operation === "turns" ? ["recording"] : operation === "reactions" ? ["reaction"] : operation === "fork" ? ["redo_request_id"] : [])]);
      const redoRequestId = input.redo_request_id === undefined ? undefined : text(input.redo_request_id, /^[a-f0-9]{64}$/, "invalid_redo_request");
      if (redoRequestId !== undefined && !await player.authorize(await bearerDigest(request))) throw new ApiError(401, "invalid_auth");
      const revision = integer(input.base_revision, 0, Number.MAX_SAFE_INTEGER), key = text(input.idempotency_key, IDEMPOTENCY_PATTERN);
      const requestHash = await digest(canonicalJson({ operation, ...input }));
      // Reconciliation reads an already accepted result. Entitlement checks apply
      // only to new mutations, not retries evaluated against a later island.
      const operationState = unwrap(await room.operationSnapshot(playerId, key, requestHash));
      if (operationState.accepted) return json(operationState.room);
      const snapshot = operationState.room;
      if (operation === "turns") { const value = recording(input.recording); await ensurePremium(snapshot, false, env); return result(await room.commit(playerId, revision, key, requestHash, value)); }
      if (operation === "fork") { await ensurePremium(snapshot, false, env); return result(await room.fork(playerId, revision, key, requestHash, redoRequestId, redoRequestId === undefined ? undefined : await bearerDigest(request))); }
      if (operation === "advance") { await ensurePremium(snapshot, true, env); return result(await room.advance(playerId, revision, key, requestHash)); }
      if (operation === "reactions") {
        if (input.reaction !== "love" && input.reaction !== "sparkles" && input.reaction !== "again") throw new ApiError(400, "invalid_reaction");
        return result(await room.react(playerId, revision, key, requestHash, input.reaction));
      }
      throw new ApiError(404, "not_found");
    } catch (error) {
      // Never log request bodies, credentials, invite codes or upstream error payloads.
      seen.code = error instanceof ApiError ? error.code : "unexpected";
      return errorResponse(error);
    }
  }
}
