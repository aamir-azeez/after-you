import { packedAsked, packedCapability, packedReader } from "./packed-rooms";
import { ApiError, IDEMPOTENCY_PATTERN, boundedJson, canonicalJson, digest, inviteRoomId, newInvite, object, parseInvite, readBounded, text, unwrap, type Outcome } from "../protocol";
import { platformCapability } from "../platform-routes";
import { bytes, json, bearerDigest } from "../http";
import { flags } from "../flags";
import { roomLinkVersion, type RoomLink } from "../room-links";
import { reserveWithinRoomLimit } from "../room-limit";
import { indexedRelayRooms, pageOffset, settleFromRoomIndex, withNext } from "../room-index-lists";
import { MAX_V2_BODY_BYTES, exact, boundedTurnValue } from "./protocol";
import { advertisedChapters, chapter, creatable, paid } from "./chapters";
import { MAX_ROOM_STAGES } from "./chapter-types";
import { stageWithin } from "./room-stage";
import { noteMatch } from "../match-partners";
import type { Beside, KnownRoom, PolledRoomV2 } from "./room";
import { PHOTO_TURN_PATTERN } from "./photos";
import { REACTION_PAIR_PATTERN } from "./reactions";
import { requireInteraction, requirePhotoTerms } from "../safety-routes";
import { routeCampaign } from "./campaign-routes";
import { advertisedCampaigns } from "./campaign-registry";
import { campaignRequestContext } from "./campaign-room-access";
import { campaignProductionEnabled } from "./campaign-production";
import { MAX_REPLAY_ARCHIVE_BYTES } from "./replay-transfer";
import { leaveRoom, requireInPlay } from "../room-leave";
import { HISTORY_HEADER, historySupport } from "./history";
import { MAX_ATTEMPT_BYTES } from "./history-blob";
import { parsePosition } from "./history-room";
import { requireHostAccess, requireRoomHostAccess } from "./host-access";
import { testerSwitchCapability } from "../test-codes";
import { liveCapability } from "../live";
import { triesWanted } from "./turn-tries";
import { endReactionsWanted, facePacksWanted } from "./end-reactions";
import { requireOwnedFaces, servedFaceVersion } from "./face-packs";
import { limitRoomTransfer } from "../limits";
import { runReactionsWanted } from "./run-reactions";
import { hardWanted, parseMode, parseSince } from "./hard-mode";
import { CHAPTER_NOT_OPEN, chapterOpen, openChapters } from "./chapter-unlocks";
import { displayNamesCapability, displayNamesShown } from "../display-names";
import { usernamesCapability } from "../usernames";
import { checkedWithEnd, creditCommitted, creditTurn, pollenCapability } from "../pollen/routes";
import { storeCapability } from "../entitlement";
import type { PollenMember } from "../pollen/turn-facts";
import type { Look } from "../pollen/catalog";
import { looksCapability, looksShown } from "../pollen/looks-routes";
import { leaderboardsCapability } from "../leaderboards/routes";
import { profilesCapability } from "../profile";
import { postFinishedRun, postPreparedRun } from "../leaderboards/submit";
import { claimDuelRoom, duelsCapability, parseDuelAsk, prepareDuelRoom } from "../duels/routes";
import { queueCapability } from "../queue/routes";
import { duelsOn, noteDuelTurn, sendDuelNote } from "../duels/turn-hook";
import { MAX_TURN_BODY_BYTES, compressedAsked, compressedCapability, exactTurnFields, readTurnBody, replyResponse } from "./turn-wire";
import type { RoomV2, TurnAsk } from "./room";
import type { LeaderboardRun } from "../leaderboards/run";
import { sendTurnHints } from "../duels/news";
import { runExportCapability } from "../run-export";

/** A raw body of at most `max` bytes. */
async function boundedBytes(request: Request, max: number): Promise<Uint8Array> {
  if (request.headers.get("content-type")?.toLowerCase() !== "application/octet-stream") throw new ApiError(415, "bytes_required");
  if (Number(request.headers.get("content-length")) > max) throw new ApiError(413, "body_too_large");
  if (!request.body) throw new ApiError(400, "body_required");
  const data = await readBounded(request.body, max);
  if (!data) throw new ApiError(413, "body_too_large");
  return data;
}
/** A client opts into chapters with more than two stages with a header (like X-AfterYou-Campaign-Schema); the router refuses query strings, and older servers ignore unknown headers. */
/** Sent by 0.6.1 and later on a room read: the client treats 410 replay_transferred as a finished room. */
export const FINISHED_ROOM_HEADER = "X-AfterYou-Finished-Room";
/**
 * 0.6.0 and older stop all online play when their saved last room answers 410
 * replay_transferred. Such a client (no FINISHED_ROOM_HEADER) gets the Story
 * boundary answer instead, which those builds accept
 * and move past. Its cost on those builds: that room reads as Story for the app
 * session, and a redo of the finished room cannot restore its replay.
 */
function legacyTransferredUnblock(request: Request, context: unknown): boolean {
  return context === undefined && request.headers.get(FINISHED_ROOM_HEADER) !== "2";
}
/**
 * A room poll may name the revision and branch it already holds as
 * `<revision>.<branch>`. A standalone room that still matches answers with a
 * small `unchanged` reply. No header, a stale one or a malformed one gets the
 * full snapshot, byte for byte what older builds receive.
 */
export const KNOWN_ROOM_HEADER = "X-AfterYou-Known-Room";
export function knownRoom(request: Request): KnownRoom | undefined {
  const match = /^(0|[1-9][0-9]{0,14})\.(0|[1-9][0-9]?)$/.exec(request.headers.get(KNOWN_ROOM_HEADER) ?? "");
  return match ? { revision: Number(match[1]), branch: Number(match[2]) } : undefined;
}
/**
 * Sent with X-AfterYou-Known-Room by a client that reads the redo state from its poll instead of
 * a separate GET /redo. Its capabilities then say poll_redo_version 1, and both poll replies end
 * with `redo`. Without it every byte is as before. With REDO_EXTRAS_HEADER too, `redo` (and GET /redo) is
 * RedoStateV2 (redo-control.ts), with the room's start over request and whether Play my turn again is open.
 */
export const POLL_REDO_HEADER = "X-AfterYou-Poll-Redo";
/** Sent beside it (and on GET /redo and the inbox) by a client that reads redo version 2; its capabilities then say redo_extras_version 1. */
export const REDO_EXTRAS_HEADER = "X-AfterYou-Redo-Extras";
const redoExtras = (request: Request): boolean => request.headers.get(REDO_EXTRAS_HEADER) === "1";
/** The redo state a read carries: 0 none, 1 RedoState, 2 RedoStateV2. */
function redoVersion(request: Request): number { return redoExtras(request) ? 2 : 1; }
function pollRedo(request: Request): number { return request.headers.get(POLL_REDO_HEADER) === "1" ? redoVersion(request) : 0; }
/** What a standalone room read or turn reply carries beside the room: each part the client asked for (names and looks while their flags are on). A Story request gets none. */
function besideWanted(request: Request, env: Env, context: unknown): Beside {
  if (context !== undefined) return {};
  return { faces: endReactionsWanted(request), names: displayNamesShown(request, env), tracks: runReactionsWanted(request), looks: looksShown(request, env), packs: servedFaceVersion(request, env), packed: packedAsked(request) };
}
function roomLevel(request: Request): number { return request.headers.get("X-AfterYou-Room-Level") === "2" ? 2 : 1; }
/** 0.5.x clients send at most 8; later clients may list more rules numbers. */
export const MAX_JOIN_VERSIONS = 16;
/** `fullJourneyUntil`: a Full Journey end the provider check just reported for this player, noted with the same call (pollen/routes.ts paidUntil). */
async function reauthorize(request: Request, playerId: string, env: Env, fullJourneyUntil?: number): Promise<void> {
  // Provider I/O yields; recovery/deletion must revoke the old device before a new mutation.
  if (!await env.PLAYERS.getByName(playerId).authorize(await bearerDigest(request), false, fullJourneyUntil)) throw new ApiError(401, "identity_unavailable");
}

/**
 * Called only after the shared Player authentication/rate limiter succeeds. `memberName` is the
 * caller's display name from auth() while display names are on (null when anonymous), else
 * undefined; creating, joining and turns pass it into the room call they already make.
 * `pollen` is likewise the caller's Full Journey end while Pollen earning is on (pollen/routes.ts),
 * and `look` the look the caller wears while looks are on (pollen/looks-routes.ts). `facePacks` is the reaction
 * packs the caller owns, on a turn from a phone that sends pack faces (face-packs.ts); a turn's pack face needs its pack.
 */
export async function routeV2(request: Request, path: string, playerId: string, env: Env, safetyToken?: string, memberName?: string | null, pollen?: PollenMember, look?: Look, facePacks?: string[], platformLinked = false): Promise<Response> {
  const player = env.PLAYERS.getByName(playerId);
  if (path === "/v2/capabilities" && request.method === "GET") return json({ api_version: 2,
    mutations_enabled: true, recording_version: 2, simulation_version: 2,
    photo_uploads_enabled: flags.relayPhotos(env) && !flags.photoPurge(env),
    photos_setting_version: 1,
    photo_transfer_enabled: flags.photoTransfer(env) && !flags.photoPurge(env),
    preset_reactions_enabled: true,
    photo_delivery_enabled: true,
    replay_transfer_version: 1,
    room_leave_version: 1,
    ...(campaignProductionEnabled() ? { campaign_control_version: 2, campaign_redo_version: 1 } : {}),
    campaign_creation_enabled: flags.campaignCreation(env) && advertisedCampaigns(env).length > 0,
    campaign_mutations_enabled: campaignProductionEnabled() && flags.campaignMutations(env),
    campaign_definitions: advertisedCampaigns(env),
    chapters: advertisedChapters(env, roomLevel(request)),
    ...(roomLevel(request) >= 2 ? { room_level: 2, max_join_versions: MAX_JOIN_VERSIONS, max_stages: MAX_ROOM_STAGES } : {}),
    // Only clients that keep attempts ask; everyone else gets the same bytes as before.
    ...(request.headers.get(HISTORY_HEADER) === "1" ? { history_version: 1, history_offload_enabled: true } : {}),
    ...(pollRedo(request) ? { poll_redo_version: 1 } : {}),
    ...(redoExtras(request) ? { redo_extras_version: 1 } : {}),
    // Each version below goes only to clients that ask for it; everyone else gets the same bytes as before.
    ...(triesWanted(request) ? { turn_tries_version: 1 } : {}),
    ...(endReactionsWanted(request) ? { end_reactions_version: 1 } : {}),
    ...(runReactionsWanted(request) ? { run_reactions_version: 1 } : {}),
    // Faces beyond the everyday ones (face-packs.ts): only a phone that draws them is told which it may send.
    ...(facePacksWanted(request) ? { face_packs_version: servedFaceVersion(request, env) } : {}),
    ...(hardWanted(request) ? { hard_mode_version: 1 } : {}),
    ...liveCapability(request, env),
    ...platformCapability(request, env, playerId, platformLinked),
    ...displayNamesCapability(request, env),
    ...usernamesCapability(request, env),
    ...pollenCapability(request, env),
    ...storeCapability(request, env),
    ...looksCapability(request, env),
    ...leaderboardsCapability(request, env),
    ...profilesCapability(request, env),
    ...duelsCapability(request, env),
    ...queueCapability(request, env),
    ...compressedCapability(request, env),
    ...packedCapability(request, env),
    ...await testerSwitchCapability(playerId, env),
    ...runExportCapability(request, playerId, env),
    validation: "structural_client_replay_required" });
  if (path === "/v2/campaigns" || path.startsWith("/v2/campaigns/")) return routeCampaign(request, path, playerId, env);
  if (path === "/v2/rooms" && request.method === "GET") {
    const page = await indexedRelayRooms(playerId, env, pageOffset(request)); return withNext(json(page.body), page.next);
  }
  if (path === "/v2/rooms" && request.method === "POST") {
    const input = object(await boundedJson(request, 4096)); exact(input, ["idempotency_key", "level_id", "level_version", "definition_hash", ...(input.simulation_version === undefined ? [] : ["simulation_version"]), ...(input.mode === undefined ? [] : ["mode"]), ...(input.duel === undefined ? [] : ["duel"])]);
    const mode = parseMode(input);
    const selected = chapter(input);
    // A duel's room (duels/routes.ts): its own chapter, never hard, and only for a player who has reached it.
    const duelAsk = input.duel === undefined ? null : parseDuelAsk(input.duel);
    if (duelAsk && mode) throw new ApiError(422, "invalid_duel_room");
    const duel = duelAsk ? await prepareDuelRoom(env, playerId, duelAsk, selected.key) : undefined;
    if (duel && !chapterOpen(selected.key.level_id, openChapters(request))) throw new ApiError(403, CHAPTER_NOT_OPEN);
    if (input.simulation_version !== undefined && (!Number.isInteger(input.simulation_version) || input.simulation_version === selected.simulation_version || !(selected.supported_simulation_versions ?? []).includes(input.simulation_version as number))) throw new ApiError(422, "unsupported_simulation_version");
    const key = text(input.idempotency_key, IDEMPOTENCY_PATTERN);
    // A retained intent is already admitted. A create whose reply was lost gets
    // its room again from it, even once its chapter was switched off, and
    // without another purchase check. The intent is read only when a check
    // below would otherwise refuse or charge.
    const chapterOff = !creatable(selected, env);
    const previous = chapterOff || paid(selected) ? unwrap(await player.chapterCreation(key, selected.key, input.simulation_version as number | undefined)) : null;
    if (chapterOff && !previous) throw new ApiError(503, "chapter_creation_disabled");
    if (paid(selected) && !previous) {
      const { until } = await checkedWithEnd(onGrant => requireHostAccess(playerId, env, onGrant), pollen !== undefined);
      if (until !== undefined) pollen = { fj_until: until };
      await reauthorize(request, playerId, env, until);
    }
    const invite_code = newInvite();
    const proposed: RoomLink = { room_id: await inviteRoomId(invite_code, 2), invite_code, host: true, api_version: 2 };
    const intent = unwrap(await reserveWithinRoomLimit(env, playerId, settled => player.reserveChapterRoom(key, proposed, selected.key, input.simulation_version as number | undefined, settled), settleFromRoomIndex));
    const link = intent.link;
    // Both members of a pair may open their duel at once: the first room claimed is the pair's, and the other phone joins it.
    if (duel) {
      const claimed = await claimDuelRoom(env, playerId, duel, link.room_id, link.invite_code);
      if (!claimed.ok) { await player.removeRoom(link.room_id, 2); throw new ApiError(claimed.status, claimed.code); }
    }
    return json(unwrap(await env.ROOMS_V2.getByName(link.room_id).initialize(link.room_id, playerId, link.invite_code, intent.chapter, intent.simulation_version, mode, memberName, pollen, look, duel, packedReader(request, env))));
  }
  if (path === "/v2/rooms/join" && request.method === "POST") {
    const input = object(await boundedJson(request, 4096)); exact(input, ["invite_code", ...(input.supported_simulation_versions === undefined ? [] : ["supported_simulation_versions"])]);
    const versions = input.supported_simulation_versions;
    if (versions !== undefined && (!Array.isArray(versions) || !versions.length || versions.length > MAX_JOIN_VERSIONS || versions.some(version => !Number.isInteger(version) || version < 1) || new Set(versions).size !== versions.length)) throw new ApiError(422, "unsupported_simulation_version");
    const code = parseInvite(input.invite_code), open = openChapters(request);
    const roomId = await inviteRoomId(code, 2), room = env.ROOMS_V2.getByName(roomId);
    const alreadyLinked = (await player.listRooms()).some(link => roomLinkVersion(link) === 2 && link.room_id === roomId);
    unwrap(await reserveWithinRoomLimit(env, playerId, settled => player.addRoom({ room_id: roomId, invite_code: "", host: false, api_version: 2 }, settled), settleFromRoomIndex));
    const joined = await room.join(playerId, code, versions as number[] | undefined, hardWanted(request), memberName, pollen, look, open, packedReader(request, env));
    if (!joined.ok) { if (!alreadyLinked) await player.removeRoom(roomId, 2); return json(unwrap(joined)); }
    // A deletion that ran between link reservation and joining must not leave a
    // deleted identity newly attached to someone else's room.
    if (!await player.authorize(await bearerDigest(request))) {
      await room.eraseForPlayer(playerId); throw new ApiError(401, "identity_unavailable");
    }
    await noteMatch(env, [playerId], [joined.value.host_id]);
    return json(joined.value);
  }
  const transferMatch = path.match(/^\/v2\/rooms\/([a-zA-Z0-9_-]{22})\/replay-transfer(?:\/(manifest|ack|restore|operations)(?:\/([a-zA-Z0-9_-]{16,80}))?)?$/);
  if (transferMatch) {
    const [, roomId, action, key] = transferMatch, target = env.ROOMS_V2.getByName(roomId);
    // Standalone only. Never promote a Story room through an ordinary route.
    if (await campaignRequestContext(request, roomId) !== undefined) throw new ApiError(409, "replay_transfer_standalone_only");
    await requireInteraction(env, playerId, "relay", roomId, undefined, safetyToken);
    if (request.method === "GET" && !key && (!action || action === "manifest")) return json(unwrap(await target.replayTransfer(playerId, !action, looksShown(request, env))));
    if (request.method === "GET" && action === "operations" && key) return json(unwrap(await target.replayTransferOperation(playerId, text(key, IDEMPOTENCY_PATTERN))));
    if (request.method === "POST" && !key && (action === "ack" || action === "restore")) {
      await limitRoomTransfer(env, "replay", playerId, roomId);
      const input = await boundedJson(request, action === "restore" ? MAX_REPLAY_ARCHIVE_BYTES + 4096 : 4096);
      await reauthorize(request, playerId, env);
      if (action === "ack") return json(unwrap(await target.acknowledgeReplayTransfer(playerId, input)));
      return json(unwrap(await target.restoreReplayTransfer(playerId, input)));
    }
    throw new ApiError(405, "method_not_allowed");
  }
  // Open turns send-back (v2/turn-copies.ts; WIRE.md section 9): one room request each; the room runs the pair gate.
  const copiesMatch = path.match(/^\/v2\/rooms\/([a-zA-Z0-9_-]{22})\/turn-copies(?:\/(want|ack))?$/);
  if (copiesMatch) {
    const [, roomId, action] = copiesMatch;
    if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    if (await campaignRequestContext(request, roomId) !== undefined) throw new ApiError(409, "turn_copies_standalone_only");
    await limitRoomTransfer(env, "copies", playerId, roomId);
    // Copies go to the room unread, as a turn does (turn-wire.ts); an ask or an acknowledgement is a short list of hashes.
    const body = action ? await boundedJson(request, 16_384) : await readTurnBody(request);
    return json(unwrap(await env.ROOMS_V2.getByName(roomId).turnCopies(playerId, action === "want" || action === "ack" ? action : "send", body, safetyToken)));
  }
  const historyMatch = path.match(/^\/v2\/rooms\/([a-zA-Z0-9_-]{22})\/history(?:\/([0-9]{1,2})(?:\/(ack|want))?)?$/);
  if (historyMatch) {
    const [, roomId, item, action] = historyMatch, target = env.ROOMS_V2.getByName(roomId), support = historySupport(request);
    if (await campaignRequestContext(request, roomId) !== undefined) throw new ApiError(409, "history_standalone_only");
    await requireInteraction(env, playerId, "relay", roomId, undefined, safetyToken);
    if (request.method === "GET" && item === undefined) return json(unwrap(await target.history(playerId, support)));
    const position = item === undefined ? -1 : parsePosition(item);
    if (request.method === "GET" && !action && position >= 0) return bytes(unwrap(await target.historyAttempt(playerId, position, support)));
    if (request.method !== "POST" || position < 0) throw new ApiError(405, "method_not_allowed");
    await limitRoomTransfer(env, "history", playerId, roomId);
    if (!action) {
      const body = await boundedBytes(request, MAX_ATTEMPT_BYTES + 1);
      await reauthorize(request, playerId, env);
      return json(unwrap(await target.uploadHistory(playerId, position, body, support)));
    }
    const input = await boundedJson(request, 4096);
    await reauthorize(request, playerId, env);
    return json(unwrap(action === "ack" ? await target.acknowledgeHistory(playerId, position, input, support) : await target.wantHistory(playerId, position, input, support)));
  }
  const deliveryMatch = path.match(/^\/v2\/rooms\/([a-zA-Z0-9_-]{22})\/photos\/(t(?:[0-9]|[12][0-9]|3[01])-[0-7]-[ab])\/(delivery|ack)$/);
  if (deliveryMatch) {
    const [, roomId, turnId, action] = deliveryMatch, target = env.ROOMS_V2.getByName(roomId);
    await stageWithin(target, turnId, "not_found", 404);
    const context = await campaignRequestContext(request, roomId);
    await requireInteraction(env, playerId, "relay", roomId, context, safetyToken);
    if (action === "delivery" && request.method === "GET") return json(unwrap(await target.photoDelivery(playerId, turnId, context, false, flags.relayPhotos(env))));
    if (action === "ack" && request.method === "POST") {
      await limitRoomTransfer(env, "photo", playerId, roomId);
      return json(unwrap(await target.acknowledgePhoto(playerId, turnId, await boundedJson(request, 4096), context)));
    }
    throw new ApiError(405, "method_not_allowed");
  }
  const match = path.match(/^\/v2\/rooms\/([a-zA-Z0-9_-]{22})(?:\/(turns|fork|redo|collection|operations|pairs|photos|photo-gate|photo-operations|reactions|reaction-operations|leave|tries|end-reactions|hard-reset|hard)(?:\/([a-zA-Z0-9_-]{1,80}))?)?$/);
  if (!match) throw new ApiError(404, "not_found");
  const [, id, operation, item] = match, room = env.ROOMS_V2.getByName(id);
  // Only the caller's own standalone link; Story rooms are version 3 links and are never removed here.
  if (operation === "leave") {
    if (item || request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    return json(await leaveRoom(request, playerId, env, 2, id));
  }
  const context = await campaignRequestContext(request, id);
  if (operation === "tries") {
    if (item || request.method !== "GET") throw new ApiError(405, "method_not_allowed");
    if (context !== undefined) throw new ApiError(409, "turn_tries_standalone_only");
    await requireInteraction(env, playerId, "relay", id, context, safetyToken);
    return json(unwrap(await room.tries(playerId)));
  }
  if (operation === "end-reactions") {
    if (item || request.method !== "GET") throw new ApiError(405, "method_not_allowed");
    if (context !== undefined) throw new ApiError(409, "end_reactions_standalone_only");
    await requireInteraction(env, playerId, "relay", id, context, safetyToken);
    return json(unwrap(await room.endReactions(playerId, runReactionsWanted(request), servedFaceVersion(request, env))));
  }
  // Hard rooms (v2/hard-mode.ts): a slip's reset and the kept slips after the
  // ones a phone has seen (GET .../hard/<seen>).
  if (operation === "hard-reset" || operation === "hard") {
    // Only the read names what it has seen: GET .../hard/<n>.
    if (item && operation !== "hard") throw new ApiError(405, "method_not_allowed");
    if (context !== undefined) throw new ApiError(409, "hard_mode_standalone_only");
    if (operation === "hard" && request.method !== "GET") throw new ApiError(405, "method_not_allowed");
    if (operation === "hard-reset" && request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    await requireInteraction(env, playerId, "relay", id, context, safetyToken);
    if (operation === "hard") return json(unwrap(await room.hardFailures(playerId, parseSince(item))));
    // The slip is a turn's recording: a longer chapter's own turn bound applies, as for turns. Under open turns a slip
    // also carries the turns under its memory (hard-mode.ts chain), so it takes the widest turn body, as a posted run.
    let resetLimit = MAX_V2_BODY_BYTES;
    if (Number(request.headers.get("content-length")) > resetLimit) {
      try {
        const probe = await room.snapshot(playerId);
        if (probe.ok) { const selected = chapter(probe.value); resetLimit = selected.open_turns ? MAX_TURN_BODY_BYTES : selected.limits?.turn_body_bytes ?? resetLimit; }
      } catch { /* keep the published bound */ }
    }
    return json(unwrap(await room.hardReset(playerId, await boundedJson(request, resetLimit))));
  }
  // A standalone room's turn and reads go to the room unread; the room runs the interaction gate itself (turn-wire.ts).
  if (context === undefined && !item && operation === "turns" && request.method === "POST") return standaloneTurn(request, room, playerId, env, safetyToken, memberName, pollen, look, facePacks);
  if (context === undefined && !operation && request.method === "GET") {
    const reply = await room.snapshotReply(playerId, knownRoom(request), historySupport(request), pollRedo(request), besideWanted(request, env, context), compressedAsked(request), safetyToken);
    if (!reply.ok && reply.code === "replay_transferred" && legacyTransferredUnblock(request, context)) throw new ApiError(409, "campaign_client_required");
    return replyResponse(unwrap(reply));
  }
  if (context === undefined && operation === "operations" && item && request.method === "GET") return replyResponse(unwrap(await room.operationReply(playerId, text(item, IDEMPOTENCY_PATTERN), compressedAsked(request), safetyToken)));
  if (context === undefined && operation === "pairs" && item && request.method === "GET") { const pairId = text(item, /^p\d{1,2}-[0-7]$/); await stageWithin(room, pairId, "invalid_field"); return replyResponse(unwrap(await room.pairReply(playerId, pairId, compressedAsked(request), safetyToken))); }
  // DELETE photo bypasses the interaction gate so owners can remove media.
  // It must still negotiate before inspecting recording/photo authority.
  if (request.method === "DELETE") unwrap(await room.campaignRoomNegotiation(context !== undefined));
  // A standalone redo runs the room's own pair gate inside its one room call (membership, then blocks with the
  // caller's safety token), so it skips the separate router check. A read: auth() has just checked the device;
  // requests re-check it.
  if (operation === "redo" && !item && context === undefined) {
    if (request.method === "GET") return json(unwrap(await room.redoGated(playerId, undefined, undefined, safetyToken, redoVersion(request))));
    if (request.method === "POST") return json(unwrap(await room.redoGated(playerId, await boundedJson(request, 4096), await bearerDigest(request), safetyToken)));
    throw new ApiError(405, "method_not_allowed");
  }
  if (request.method !== "DELETE") await requireInteraction(env, playerId, "relay", id, context, safetyToken);
  if (operation === "redo" && !item) {
    if (request.method === "GET") return json(unwrap(await room.redo(playerId)));
    if (request.method === "POST") { return json(unwrap(await room.redo(playerId, await boundedJson(request, 4096), await bearerDigest(request)))); }
    throw new ApiError(405, "method_not_allowed");
  }
  if (!operation && request.method === "GET") {
    const known = context === undefined ? knownRoom(request) : undefined;
    const beside = besideWanted(request, env, context);
    const snapshot: Outcome<PolledRoomV2> = known !== undefined ? await room.snapshotIfChanged(playerId, known, historySupport(request), pollRedo(request), beside)
      : await room.snapshot(playerId, context, context === undefined ? historySupport(request) : undefined, beside);
    if (!snapshot.ok && snapshot.code === "replay_transferred" && legacyTransferredUnblock(request, context)) throw new ApiError(409, "campaign_client_required");
    return json(unwrap(snapshot));
  }
  if (!operation && request.method === "DELETE") {
    await requireInPlay(request, () => room.memberRoomState(playerId));
    const deleted = unwrap(await room.eraseForPlayer(playerId)); await player.removeRoom(id, 2); return json(deleted);
  }
  if (operation === "operations" && item && request.method === "GET") return json(unwrap(await room.operation(playerId, text(item, IDEMPOTENCY_PATTERN), context)));
  if (operation === "pairs" && item && request.method === "GET") { const pairId = text(item, /^p\d{1,2}-[0-7]$/); await stageWithin(room, pairId, "invalid_field"); return json(unwrap(await room.pairRecording(playerId, pairId, context))); }
  if (operation === "collection" && !item && request.method === "GET") return json(unwrap(await room.collection(playerId, context)));
  if (operation === "photo-operations" && item && request.method === "GET") return json(unwrap(await room.photoOperation(playerId, text(item, IDEMPOTENCY_PATTERN), context)));
  if (operation === "reaction-operations" && item && request.method === "GET") return json(unwrap(await room.reactionOperation(playerId, text(item, IDEMPOTENCY_PATTERN), context)));
  if (operation === "reactions" && item) {
    const pairId = text(item, REACTION_PAIR_PATTERN, "invalid_reaction_pair"); await stageWithin(room, pairId, "invalid_reaction_pair");
    if (request.method === "GET") return json(unwrap(await room.reactions(playerId, pairId, context)));
    if (request.method === "POST") {
      return json(unwrap(await room.react(playerId, pairId, await boundedJson(request, 4096), context)));
    }
  }
  // While photos are switched off nothing is offered or shown: the gate says no and a received photo is refused (the owner's own read and delete still work).
  if (operation === "photo-gate" && !item && request.method === "GET") return flags.relayPhotos(env) ? json(unwrap(await room.photoGate(playerId, context))) : json({ schema_version: 1, allowed: false });
  if (operation === "photos" && item) {
    const turnId = text(item, PHOTO_TURN_PATTERN, "invalid_photo_turn"); await stageWithin(room, turnId, "invalid_photo_turn");
    if (request.method === "GET") return json(unwrap(await room.photo(playerId, turnId, context, flags.relayPhotos(env))));
    if (request.method === "POST" || request.method === "DELETE") {
      // Removing a photo remains possible while new gameplay/uploads are paused.
      if (request.method === "POST") {
        if (!flags.relayPhotos(env) || flags.photoPurge(env)) throw new ApiError(503, "photo_uploads_disabled");
        await requirePhotoTerms(env, playerId);
      }
      const input = await boundedJson(request, request.method === "DELETE" ? 4096 : 224 * 1024);
      return json(unwrap(await room.updatePhoto(playerId, turnId, input, request.method === "DELETE", context)));
    }
  }
  if (request.method !== "POST" || item || (operation !== "turns" && operation !== "fork")) throw new ApiError(405, "method_not_allowed");
  // A receiver turn of a longer chapter may exceed the published body bound; only its own room may raise it.
  let bodyLimit = MAX_V2_BODY_BYTES;
  if (operation === "turns" && Number(request.headers.get("content-length")) > bodyLimit) {
    try { const probe = await room.snapshot(playerId, context); if (probe.ok) bodyLimit = chapter(probe.value).limits?.turn_body_bytes ?? bodyLimit; } catch { /* keep the published bound */ }
  }
  const input = await boundedJson(request, operation === "fork" ? 4096 : bodyLimit);
  // A face beyond the everyday ones needs owning, before any room call (face-packs.ts): refused, nothing is kept and the phone sends the turn again without it.
  if (operation === "turns") requireOwnedFaces(input, facePacks);
  if (operation === "fork" && object(input).redo_request_id !== undefined) await reauthorize(request, playerId, env);
  const snapshot = unwrap(await room.snapshot(playerId, context, context === undefined ? historySupport(request) : undefined));
  const storyGuard = context ? await room.campaignWriteAvailability() : null;
  if (paid(chapter(snapshot)) || storyGuard) {
    boundedTurnValue(input, operation === "turns" ? chapter(snapshot).limits : undefined);
    const body = object(input);
    if (operation === "fork") exact(body, ["base_revision", "idempotency_key", "branch", "stage_index", ...(body.redo_request_id === undefined ? [] : ["redo_request_id"])]);
    else exactTurnFields(body);
    const key = text(body.idempotency_key, IDEMPOTENCY_PATTERN), previous = await room.operation(playerId, key, context);
    if (previous.ok) {
      if (previous.value.receipt.request_hash !== await digest(canonicalJson({ operation, ...body }))) throw new ApiError(409, "idempotency_key_reused");
      // Hashing may yield after the first receipt projection. Campaign access
      // must still be current at the final read, including original device.
      if (context) return json(unwrap(await room.operation(playerId, key, context)));
      // A retried final turn posts its run again; the board answers "known" when the first post arrived.
      if (operation === "turns") await postFinishedRun(env, previous.value, context);
      // A duel's notes are absolute, so a repeat changes nothing; only a duel room (its snapshot says so) asks for its note, as the room is now.
      if (operation === "turns" && duelsOn(env) && previous.value.room.duel) {
        const asked = await room.duelNote(playerId);
        if (asked) await sendDuelNote(env, previous.value.room.room_id, asked.link, asked.made, playerId);
      }
      return json(previous.value);
    }
    if (previous.code !== "operation_not_found") unwrap(previous);
    if (storyGuard) unwrap(storyGuard);
    // Access belongs to the room's host even when the guest is taking this turn.
    // Only the host's own answer is theirs to note, on the call this turn already makes.
    const { until } = await checkedWithEnd(onGrant => requireRoomHostAccess(room, snapshot.host_id, env, onGrant), pollen !== undefined && playerId === snapshot.host_id);
    if (until !== undefined) pollen = { fj_until: until };
    await reauthorize(request, playerId, env, until);
  }
  if (operation === "fork") return json(unwrap(await room.fork(playerId, input, context, await bearerDigest(request), context === undefined ? safetyToken : undefined)));
  // Story rooms never earn; a standalone turn with `pollen` freezes its facts and is credited once.
  // `board_looks`, `duel_link`, `duel_progress`, `duel_looks` and `duel_partner_hint` are server only: they go to the board, the duel and the partner, never into the reply.
  const { board_looks, duel_link, duel_progress, duel_looks, duel_partner_hint, ...committed } = unwrap(await room.commit(playerId, input, context, besideWanted(request, env, context), memberName, context === undefined ? pollen : undefined, context === undefined ? look : undefined));
  // A turn that finished a together run that might place goes to its board (leaderboards/submit.ts); the reply is unchanged.
  await postFinishedRun(env, committed, context, board_looks);
  // A duel room's turn moves its duel (duels/turn-hook.ts); the reply is unchanged.
  const noted = await noteDuelTurn(env, committed.room, duel_link, duel_progress, playerId, duel_looks, duel_partner_hint?.to);
  // Its partner hears of it once, now that the duel has it: the room's hint and the duel's in one call, beside the credit.
  const [, reply] = await Promise.all([duel_partner_hint ? sendTurnHints(env, duel_partner_hint, noted) : null, creditCommitted(request, env, playerId, committed)]);
  return json(reply);
}

/**
 * A standalone room's turn: the bytes go to the room unread (turn-wire.ts), which checks, commits and writes the
 * reply (RoomV2.turnRequest). A premium turn the room could not admit from its memory of the host comes back once
 * for the host's access check and the caller's device check, as before, and goes again with `access_checked`.
 * Then, as before: the finished run to its board, the duel's note, the partner's hint and the Pollen credit.
 */
async function standaloneTurn(request: Request, room: DurableObjectStub<RoomV2>, playerId: string, env: Env, safetyToken?: string, memberName?: string | null, pollen?: PollenMember, look?: Look, facePacks?: string[]): Promise<Response> {
  const body = await readTurnBody(request);
  const ask: TurnAsk = { safety_token: safetyToken, history: historySupport(request), beside: besideWanted(request, env, undefined), name: memberName, pollen, look, face_packs: facePacks,
    device_hash: await bearerDigest(request), compressed: compressedAsked(request), post_run: flags.leaderboards(env), note_duel: duelsOn(env), run_ticks: flags.playerStats(env) };
  let answer = unwrap(await room.turnRequest(playerId, body, ask));
  if ("access" in answer) {
    const { host_id: host, age } = answer.access;
    // The room's memory as it just answered, so the check asks the room nothing more unless the provider was asked.
    const { until } = await checkedWithEnd(onGrant => requireRoomHostAccess({ hostAccessAge: async () => age, rememberHostAccess: (id, verified) => room.rememberHostAccess(id, verified) }, host, env, onGrant), pollen !== undefined && playerId === host);
    await reauthorize(request, playerId, env, until);
    answer = unwrap(await room.turnRequest(playerId, body, { ...ask, ...(until !== undefined ? { pollen: { fj_until: until } } : {}), access_checked: true }));
    if ("access" in answer) throw new ApiError(503, "entitlement_unavailable");
  }
  const { reply, hooks } = answer;
  // RPC loses the members tuple's length; the room built it as a LeaderboardRun.
  await postPreparedRun(env, hooks.run as LeaderboardRun | undefined);
  const noted = hooks.duel ? await sendDuelNote(env, hooks.duel.room_id, hooks.duel.link, hooks.duel.made, playerId, hooks.duel_partner_hint?.to) : null;
  const [, credit] = await Promise.all([hooks.duel_partner_hint ? sendTurnHints(env, hooks.duel_partner_hint, noted) : null, creditTurn(request, env, playerId, hooks.pollen_facts, hooks.members, hooks.run_ticks)]);
  return replyResponse(reply, credit);
}
