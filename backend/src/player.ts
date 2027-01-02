import { creditDuelExtra, creditDuelWin, creditGhostWin, duelRoomPay, duelWinPercent, winPercent, type CreditOptions, type DuelExtra, type DuelExtraAnswer, type DuelRoomPay, type DuelWin, type DuelWinAnswer, type GhostWin } from "./pollen/duel-pay";
import { QUEUE_MODES, queueName } from "./queue/rules";
import { erasingV2Rooms } from "./public-match-rules";
import { DurableObject } from "cloudflare:workers";
import { playerStanding, type Standing } from "./leaderboards/standing";
import { answerWhileBlank, openLazyStorage } from "./lazy-storage";
import { FLAG_VARS, LEDGER, flags, gated, type Reach } from "./flags";
import { isGift, isTester } from "./config";
import { ApiError, ID_PATTERN, equalHash, fail, isObject, ok, randomToken, type Outcome } from "./protocol";
import { emptySocial, pendingRequestCount, ownLinkCount, roomForLink, FRIEND_BLOCK_CLEAR_MS, FRIEND_BLOCK_HIDDEN_MS, FRIEND_REFRESH_SECONDS, validFriendBlockMemo, type FriendBlockMemo, FRIEND_REQUEST_TTL_MS, LARGE_FRIEND_CAP, MAX_FRIENDS, validSocial, validSharedFriendRoom, type FriendEdge, type FriendLink, type SharedFriendRoom, type SocialState } from "./friends";
import { initializeSchema } from "./storage-schema";
import { exportSnapshot, restoreSnapshot, snapshotResult } from "./snapshot";
import { ROOM_DELETION_BATCH, eraseRoomLinks, roomDeletionDispatcher, roomLinkVersion, validRoomLink, type RoomLink } from "./room-links";
import { roomLimitReached, roomLinkBound } from "./room-limit";
import { clearRoomErasure, deletionOrder, dropRoomIndex, markRoomIndexChanged, recordRoomObservation, ROOM_INDEX_ACTION_SETTLE_MS, removeRoomIndexRow, roomErasureDelay, roomErasurePending, roomIndexCount, roomIndexPage, roomIndexUnsettled, writeRoomErasure, type RoomFamily, type RoomIndexPage, type RoomObservation } from "./room-index";
import { errorCode, logWarning } from "./log";
import { PLATFORM_LINKS_OBJECT } from "./platform-links";
import { readCreation, validChapterCreation, type ChapterCreation } from "./v2/creation-intent";
import { sameChapter } from "./v2/chapters";
import type { ChapterKey } from "./v2/chapter-types";
import { BINDING_PATTERN, FcmSender, MAX_REGISTRATIONS, REGISTRATION_TTL_MS, makeFriendRoomHint, notificationsConfigured, validGaveUpHint, validMatchHint, validMatchLeftHint, validRoomHint, validSocialHint, validNotificationToken, type GaveUpHint, type IosRegistration, type MatchHint, type MatchLeftHint, type RoomHint, type SendResult, type SocialHint } from "./notifications";
import { pushPhones, sendToPhones, type FinishedPushes } from "./notification-phones";
import { clearRegistrations, initializeNotifications, pruneNotificationCategories, type DeliveryResult } from "./notification-storage";
import { checkedFriendPublication, checkedFriendSubscription, FRIEND_PUBLICATION_OPS_TABLE, FRIEND_PUBLICATION_TABLE, FRIEND_SUBSCRIPTIONS_TABLE, MAX_FRIEND_SUBSCRIPTIONS, MAX_PUBLICATION_RECEIPTS, PUBLICATION_ID_PATTERN, type FriendPublication, type FriendSubscription } from "./friend-room-event-storage";
import { FRIEND_EVENTS_CLIENT_GATE, FRIEND_ROOM_PUSH_WINDOW_MS, type FriendRoomDelivery, type FriendRoomEvent } from "./friend-room-events";
import { interactionBlocked } from "./safety";
import { validTesterGrant, type TesterGrant } from "./tester-grant";
import { entitlementFresh, type EntitlementMemo } from "./entitlement";
import { MemoryBudget } from "./limits";
import { balanceOn, noteEarn, noteLimitHit, notePurchase, noteSpend } from "./balance-events";
import { purse } from "./pollen/currency";
import type { ProfileSource } from "./profile";
import { clearPresence, initializePresence, MAX_PRESENCE_SESSIONS, PRESENCE_EXTEND_WITHIN_MS, PRESENCE_SESSION, PRESENCE_TTL_MS, presenceChangeBudget, presenceAlarmOwned, presencePolicy, prunePresence, schedulePresence, type PresencePolicy } from "./presence";
import { applyDisplayName, clearDisplayNameFields, hideNameFields, judgeName, publicName, publicUsername, restoreNameFields, MAX_CLEARED_ROOMS, type DisplayNameFields, type DisplayNameOutcome } from "./display-names";
import type { SoloFish } from "./pollen/fishing";
import { creditClear, creditRepeatPollen, creditSoloClear, creditSoloFish, creditTurn, dropWallet, keepClaimXp, stageReceipts, turnClaimKey, fullJourneyUntil, historyView, noteFullJourney, purchaseLines, payFromWallet, walletBalance, walletView, type FruitHooks, type HistoryView, type PollenReceipt, type WalletView } from "./pollen/wallet";
import { refundRetired } from "./pollen/retired";
import { dropStats, duelWinXp, duelXpGain, noteClear, noteDuel, noteJourney, noteSolo, noteTally, noteTurn, playerXp, statsView, type StatsView, type Tally } from "./player-stats";
import { PLAYER_LEVEL_RULES, type PlayerLevelView, type XpReceipt } from "./pollen/player-level";
import type { TurnFacts } from "./pollen/turn-facts";
import { addDroppedItem, dropWardrobe, equip, noteBoardRewards, ownedFaceIds, ownedItemIds, setBack, spend, wardrobeView, keepTalk, validBack, wornBack, wornTalk, wornLook, type EquipReceipt, type OpKey, type OwnedView, type SpendReceipt, type WardrobeView } from "./pollen/wardrobe";
import { dropEarned, validEarnedItems } from "./pollen/earned";
import { abilitiesOn as abilitiesFlagOn, anyBundlesOn, backItemsOn, fishPayOn, faceSinglesOn, fruitsOn, grantAlarmOn, grantOn, itemDropsOn, refundsOn, stagePayOn, type WardrobeMode } from "./pollen/features";
import { fruitHistoryView, fruitsView, type FruitsView } from "./pollen/fruits-view";
import { abilitiesView, abilityLevels, abilityRules, type AbilitiesView, type AbilityRules } from "./pollen/abilities";
import { duelMoment, settleAchievements, settleStartedAchievements, type Moment } from "./pollen/achievements";
import { spendSunshineTurn } from "./pollen/fruit-ops";
import { operatorGrant, type GrantInput, type GrantReply } from "./pollen/operator-grant";
import { NAME_TAG, addItems, itemCount, itemsView, type ItemsView } from "./pollen/items";
import { energyView, refundEnergy, spendEnergy, type EnergySpend, type EnergyView } from "./pollen/energy";
import { knownBoard } from "./leaderboards/boards";
import { paidLevels } from "./pollen/level-unlocks";
import { dropGrant, grantView, settleGrant, storedGrant, type GrantOutcome, type GrantView } from "./pollen/grant-settle";
import { grantAlarmAt, grantWake } from "./pollen/grant-alarm";
import { sendPollenPush } from "./pollen/grant-push";
import { grantDue, type GrantHint } from "./pollen/grant";
import { lookupGrantSubs, readGrant } from "./pollen/grant-provider";
import { claimBundlesFor, claimFor } from "./pollen/claims";
import { bundleCheckDue, bundlesView, dropBundles, pacedClaim, settleBundles, type BundleReply, type BundlesView } from "./pollen/bundle-settle";
import { lookupBundles, readBundles, type BundleAsk } from "./pollen/bundle-provider";
import { RATES } from "./pollen/rates";
import { countNameSet, nameTagCost, usernameTagCost, namePrice, nextNamePrice, nextNamePriceAfter, nextUsernamePrice, nextUsernamePriceAfter, renameCost } from "./pollen/name-price";
import { CLAIM_GRACE_MS, applyUsername, claimIndex, claimedKeys, clearUsernameFields, holdsUsername, planUsername, usernameIndex, usernameKey, usernamesOn, type UsernameFields, type UsernameOutcome } from "./usernames";
import { catalogFor, type Look } from "./pollen/catalog";
import type { SpendRequest } from "./pollen/spend";
import { LIVE_FRIENDS_REFRESH_SECONDS, acceptLiveSocket, liveUnauthorized, closeLiveSockets, liveClosed, liveMessage, liveMessageReceived, liveSockets, sendLive, setLiveAutoResponse, validLiveHint, type LiveHint } from "./live";
import { roomStub } from "./room-stub";
import { SafetyPause } from "./safety-pause";
import { dropSocialPushes, takeSocialPush } from "./social-push";
import { carriedToken } from "./v2/block-memo";
import { CLIENT_UPDATE_REQUIRED } from "./platform-gate";

type RecoveryReceipt = { previous_recovery_hash: string; request_hash: string };
/** `full_journey_off`: a tester's own switch (tester-switches.ts): treated as without Full Journey until switched back. Absent otherwise. */
/** `platform_linked`: a Play Games or Game Center account opens this player (platform-gate.ts); absent reads as not linked. */
type Identity = { player_id: string; device_hash: string; recovery_hash: string; state: "active" | "deleting"; created_at: string; tester_grant?: TesterGrant; full_journey_off?: true; photos?: true; recovery_receipt?: RecoveryReceipt; social?: SocialState; platform_linked?: true } & DisplayNameFields & UsernameFields;
type FriendPublicationState = { schema_version: 1; epoch_counter: number; current: FriendPublication | null };
function isPublicationState(value: unknown): value is FriendPublicationState {
  return isObject(value) && Object.keys(value).length === 3 && value.schema_version === 1 && Number.isSafeInteger(value.epoch_counter) && Number(value.epoch_counter) >= 0 &&
    (value.current === null || checkedFriendPublication(JSON.stringify(value.current)) !== null && (value.current as FriendPublication).publication_epoch <= Number(value.epoch_counter));
}
/** A publication id repeated within this long (a lost reply's retry) fans out again; later it reaches nobody again. */
const PUBLICATION_RETRY_MS = 120_000;
/** New hosted rooms an hour whose publication reaches friends' inboxes; more show on their lists only. */
const MAX_FRESH_PUBLICATIONS_PER_HOUR = 12;
/** A registration the phone repeats unchanged is written again only this long after the last write (its age counts toward REGISTRATION_TTL_MS). */
const REGISTRATION_REFRESH_MS = 86_400_000;
/** The friend cap the router read (friends.ts friendCap), kept inside the bounds a stored list may have. */
const listCap = (cap: unknown): number => typeof cap === "number" && Number.isSafeInteger(cap) ? Math.min(LARGE_FRIEND_CAP, Math.max(MAX_FRIENDS, cap)) : MAX_FRIENDS;
/** Remembered finished pushes per Player instance; a few events times five phones. */
const MAX_FINISHED_PUSHES = 64;
/** Keeps the newest 128 retained creation requests; the caller owns the write transaction. */
function pruneCreationHistory(storage: DurableObjectStorage): void {
  storage.sql.exec("DELETE FROM creations WHERE rowid NOT IN (SELECT rowid FROM creations ORDER BY rowid DESC LIMIT 128)");
}
/** The `back` slot of a profile look: the ability pack a player reported, or nothing. */
/** The worn pack as a look part, left out when none is worn or its ability is not one of `rules`. */
const backLook = (back: string, rules: AbilityRules): Record<string, string> => back && validBack(back, rules) ? { back } : {};

export class Player extends DurableObject<Env> {
  private readonly notificationSender: FcmSender;
  /**
   * Pushes already finished per event and token, so a retry of the same event sends only to
   * the phones that failed. Memory only and bounded: after eviction a retry sends to every
   * phone again, as it always did.
   */
  private readonly finishedPushes = new Set<string>();
  private pushFinished(key: string): boolean { return this.finishedPushes.has(key); }
  private finishPush(key: string, sent: SendResult): void {
    if (sent.status !== "sent" && sent.status !== "invalid_token" && sent.status !== "rejected") return;
    this.finishedPushes.delete(key); this.finishedPushes.add(key);
    while (this.finishedPushes.size > MAX_FINISHED_PUSHES) this.finishedPushes.delete(this.finishedPushes.values().next().value!);
  }
  /** The finished-push memory as the shared phone loop (notification-phones.ts) reads it. */
  private readonly pushMemory: FinishedPushes = { finished: key => this.pushFinished(key), finish: (key, sent) => this.finishPush(key, sent) };
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.notificationSender = new FcmSender(env);
    this.ctx.blockConcurrencyWhile(async () => {
      openLazyStorage(this, this.ctx.storage, "identity", () => {
        initializeSchema(this.ctx.storage, "Player");
        initializeNotifications(this.ctx.storage, "Player");
        for (const table of [FRIEND_PUBLICATION_TABLE, FRIEND_PUBLICATION_OPS_TABLE, FRIEND_SUBSCRIPTIONS_TABLE]) this.ctx.storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
        initializePresence(this.ctx.storage);
      });
      // A deletion continuation whose alarm was lost (for example across a code
      // rollback) starts again on the object's next wake. A blank Player has no
      // marker table, so this reads nothing and writes nothing.
      if (roomErasurePending(this.ctx.storage) && await this.ctx.storage.getAlarm() === null) await this.ctx.storage.setAlarm(Date.now());
    });
    setLiveAutoResponse(this.ctx);
  }
  /** The live socket (live.ts). The router forwards only an authenticated upgrade with its device hash. */
  fetch(request: Request): Response {
    return acceptLiveSocket(this.ctx, request, this.env, deviceHash => this.authorize(deviceHash));
  }
  webSocketMessage(socket: WebSocket): void { liveMessageReceived(socket); }
  webSocketClose(socket: WebSocket, code: number): void { liveClosed(socket, code); }
  webSocketError(socket: WebSocket): void { liveClosed(socket, 1011); }
  /**
   * Binding only: a hint from the object where something changed. Sent only to
   * this player's open sockets of the current device, and only after the same
   * local checks the matching read makes; a friend hint also checks blocks,
   * paid only when a socket is open. Returns whether any socket got it.
   */
  async liveHint(owner: string, hint: LiveHint): Promise<boolean> {
    if (!flags.liveConnection(this.env) || !validLiveHint(hint)) return false;
    // The room changed after its index row was observed (a held duel hint), so the next inbox read reads it live (room-index.ts).
    if (hint.kind === "room") markRoomIndexChanged(this.ctx.storage, hint.room_id);
    return this.deliverHint(owner, hint);
  }
  /** liveHint after its row note: a hint that rode on an index push (noteRoomIndex) comes after the row it describes. */
  private async deliverHint(owner: string, hint: LiveHint): Promise<boolean> {
    if (!flags.liveConnection(this.env) || !validLiveHint(hint)) return false;
    const identity = this.identity();
    if (!identity || identity.state !== "active" || identity.player_id !== owner) { closeLiveSockets(this.ctx); return false; }
    if (!liveSockets(this.ctx, identity.device_hash).length) return false;
    if (hint.kind === "room") {
      const link = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms WHERE room_id=?", hint.room_id).toArray()[0];
      if (!link || roomLinkVersion(JSON.parse(link.data) as RoomLink) !== 2) return false;
      return sendLive(liveSockets(this.ctx, identity.device_hash), liveMessage(hint)) > 0;
    }
    // A duel hint names only a duel this player is in (duels/news.ts); the duel reads check that again. Writes nothing.
    if (hint.kind === "duels") return sendLive(liveSockets(this.ctx, identity.device_hash), liveMessage(hint)) > 0;
    // A queue hint names only the mode of one of this player's own queues (queue/routes.ts); the queue read checks it. Writes nothing.
    if (hint.kind === "queue") return sendLive(liveSockets(this.ctx, identity.device_hash), liveMessage(hint)) > 0;
    if (!this.acceptedFriend(identity, hint.from, hint.request_id)) return false;
    // A presence hint follows this player's own list read of the pair, so the block memo almost always already holds the
    // answer and the hint costs no lookup; a pair it has not checked, or found hidden, is asked like a friends hint.
    const memo = hint.kind === "presence" ? this.friendBlockState(hint.from) : "unknown";
    if (memo === "hidden" || (memo === "unknown" && await interactionBlocked(this.env, owner, hint.from))) return false;
    const current = this.identity();
    if (!current || current.state !== "active" || current.player_id !== owner || !this.acceptedFriend(current, hint.from, hint.request_id)) return false;
    // Presence names a row the phone already has and lights it; it opens no list read.
    if (hint.kind === "presence") return sendLive(liveSockets(this.ctx, current.device_hash), liveMessage(hint)) > 0;
    this.grantFriendsRefresh(current);
    return sendLive(liveSockets(this.ctx, current.device_hash), liveMessage(hint)) > 0;
  }
  /** Room, duel and queue hints in one call, in order, each as liveHint sends it (a duel room's turn, duels/news.ts sendTurnHints; a queue match, queue/routes.ts). Friends and presence hints never ride here. */
  async liveHints(owner: string, hints: LiveHint[]): Promise<boolean> {
    let sent = false;
    // Each on its own, so a failed room hint never drops the duel's.
    for (const hint of Array.isArray(hints) ? hints.slice(0, 2) : []) if (validLiveHint(hint) && hint.kind !== "friends" && hint.kind !== "presence") sent = await this.liveHint(owner, hint).catch(() => false) || sent;
    return sent;
  }
  private acceptedFriend(identity: Identity, peer: string, requestId: string): boolean {
    const link = this.social(identity).links.find(x => x.player_id === peer);
    return !!link && link.accepted && link.request_id === requestId;
  }
  /**
   * When the next friends list read may come, kept in memory so a read writes no row. The stored `next_refresh_at`
   * still counts (an older server wrote it; 0 after a friend change). A new instance starts open, as a cold read
   * already pays the full price.
   */
  private friendsRefreshAt = 0;
  private friendsFloor(social: SocialState): number { return Math.max(social.next_refresh_at, this.friendsRefreshAt); }
  /** A hint makes the next friends list read due LIVE_FRIENDS_REFRESH_SECONDS after the last one, not FRIEND_REFRESH_SECONDS. */
  private grantFriendsRefresh(identity: Identity): void {
    const social = this.social(identity), now = Date.now(), floor = this.friendsFloor(social);
    // Already open, or already granted: a second hint never shortens it again.
    if (floor - now <= LIVE_FRIENDS_REFRESH_SECONDS * 1000) return;
    const granted = Math.max(0, floor - (FRIEND_REFRESH_SECONDS - LIVE_FRIENDS_REFRESH_SECONDS) * 1000);
    this.friendsRefreshAt = granted;
    // Only a floor an older server stored still needs a write to shorten.
    if (social.next_refresh_at > granted) { social.next_refresh_at = granted; this.writeSocial(identity, social, false); }
  }
  /**
   * A friend change made in this object for this player. `accepted`: a link
   * just became a friendship (this player accepted, or a request they sent was
   * accepted). Otherwise a request arrived, was cancelled or a friend was
   * removed, which opens no early read on the phone.
   */
  private pushFriendsChanged(identity: Identity, accepted: boolean): void {
    if (flags.liveConnection(this.env)) sendLive(liveSockets(this.ctx, identity.device_hash), { type: accepted ? "friends_changed" : "friend_requests_changed" });
  }
  // Binding-only maintenance primitives; never dispatched by the public router.
  exportSnapshot(sourceCommit: string): Promise<Outcome<string>> { return snapshotResult(() => exportSnapshot(this.ctx, "Player", sourceCommit)); }
  restoreSnapshot(archive: string, expectedLogicalId: string | null): Promise<Outcome<{ restored: true; checksum: string }>> { return snapshotResult(() => restoreSnapshot(this.ctx, "Player", archive, expectedLogicalId)); }
  private identity(): Identity | null {
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM identity WHERE id=1").toArray()[0];
    return row ? JSON.parse(row.data) as Identity : null;
  }
  create(playerId: string, deviceHash: string, recoveryHash: string): Outcome<{ player_id: string }> {
    if (this.identity()) return fail(409, "identity_exists");
    this.ctx.storage.sql.exec("INSERT INTO identity VALUES (1, ?)", JSON.stringify({ player_id: playerId, device_hash: deviceHash, recovery_hash: recoveryHash, state: "active", created_at: new Date().toISOString() } satisfies Identity));
    return ok({ player_id: playerId });
  }
  /** Binding only: the platform link route's proof that the caller also holds the recovery code. */
  recoveryMatches(recoveryHash: string): boolean {
    const identity = this.identity();
    return identity?.state === "active" && equalHash(identity.recovery_hash, recoveryHash);
  }
  /**
   * `fullJourneyUntil`: the Full Journey end RevenueCat just reported for this player (0 for none), which
   * the route passes only while Pollen earning is on; an authorized call notes it (pollen/wallet.ts).
   */
  authorize(deviceHash: string, allowDeleting = false, fullJourneyUntil?: number): boolean {
    const identity = this.authorized(deviceHash, allowDeleting);
    if (identity && identity.state === "active" && fullJourneyUntil !== undefined && noteFullJourney(this.ctx.storage, fullJourneyUntil, Date.now())) this.stats(now => noteJourney(this.ctx.storage, now));
    return identity !== null;
  }
  /** authorize() plus whether a platform account opens this player (platform-gate.ts), from the same identity read. */
  authorizeAccess(deviceHash: string, allowDeleting = false): { authorized: boolean; linked: true; platform: boolean } {
    const identity = this.authorized(deviceHash, allowDeleting);
    return { authorized: identity !== null, linked: true, platform: identity?.platform_linked === true };
  }
  /** Binding only: the platform link route's mark for the REQUIRE_PLATFORM rule, written when a link is made, moved or removed. */
  notePlatformLink(linked: boolean): boolean {
    const identity = this.identity();
    if (!identity || identity.state !== "active" || (identity.platform_linked === true) === linked) return identity !== null;
    if (linked) identity.platform_linked = true;
    else delete identity.platform_linked;
    this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    return true;
  }
  /** The identity when `deviceHash` is its current device credential, read once for the check and what rides on it. */
  private authorized(deviceHash: string, allowDeleting = false): Identity | null {
    const identity = this.identity();
    return identity && (identity.state === "active" || allowDeleting) && equalHash(identity.device_hash, deviceHash) ? identity : null;
  }
  /**
   * authorize() plus the player's display name (null when anonymous), from the same identity read.
   * auth() uses it only on the routes that write the name into a room (display-names.ts namesRoomRoute).
   * `pollen`: also the player's Full Journey end (fj_until), for routes that write it into a room while Pollen earning is on.
   */
  authorizeNamed(deviceHash: string, pollen = false, looks = false): { authorized: boolean; linked: boolean; platform?: boolean; display_name?: string | null; fj_until?: number; look?: Look } {
    const identity = this.authorized(deviceHash);
    return identity ? { authorized: true, linked: true, platform: identity.platform_linked === true, display_name: publicName(identity) ?? null, ...(pollen ? { fj_until: this.roomFullJourneyUntil(identity) } : {}), ...this.lookField(looks) } : { authorized: false, linked: true };
  }
  /** Balance events (balance-events.ts): whether this player counts as paid. Only called while the events are on. */
  private readonly paidNow = (): boolean => {
    try { return fullJourneyUntil(this.ctx.storage) > Date.now() || (purchaseLines(this.ctx.storage).spent_usd_cents ?? 0) > 0; } catch { return false; }
  };
  /** Binding only: paidNow for a router's balance event (room-limit.ts). Reads only. */
  balancePaid(): boolean { return this.paidNow(); }
  /**
   * Balance events: reads both balances now and returns what notes the change since, as earnings (a rise) or spending
   * (a fall) of that currency. Off, or if anything throws, it does nothing. Measuring the change keeps a retried credit or
   * purchase, which answers its stored receipt, from being counted twice.
   */
  private markBalance(owner: string, source: string, what: { kind: string; id: string } | null): () => void {
    if (!this.env.BALANCE || !balanceOn(this.env)) return () => undefined;
    const read = () => ({ pollen: walletBalance(this.ctx.storage, Date.now()), fruits: purse(this.ctx.storage, "fruits").balance });
    let before: { pollen: number; fruits: number };
    try { before = read(); } catch { return () => undefined; }
    return () => {
      try {
        const after = read();
        for (const currency of ["pollen", "fruits"] as const) {
          const change = after[currency] - before[currency];
          if (change > 0) noteEarn(this.env, owner, this.paidNow, currency, source, change);
          else if (change < 0) noteSpend(this.env, owner, this.paidNow, currency, what?.kind ?? source, what?.id ?? source, -change);
        }
      } catch { /* never worth a failed request */ }
    };
  }
  /** The Full Journey end a room copies for its boost: none while the tester switch has this player as without Full Journey. */
  private roomFullJourneyUntil(identity: Identity): number {
    return identity.full_journey_off === true && isTester(this.env, identity.player_id) ? 0 : fullJourneyUntil(this.ctx.storage);
  }
  /** `look`: the look the player wears (pollen/wardrobe.ts), only for routes that write it into a room while looks are on. */
  private lookField(looks: boolean): { look?: Look } {
    return looks ? { look: wornLook(this.ctx.storage) } : {};
  }
  /**
   * authorize() for a request that names a room, plus whether this player may reach that room:
   * it holds a link to it.
   * An authorized answer also carries the player's current safety token (see v2/block-memo.ts), and with
   * `pollen` (a turn while Pollen earning is on) the player's Full Journey end. With `packs` (a turn from
   * a phone that sends faces beyond the everyday ones) also every face the player owns, for v2/face-packs.ts.
   */
  /** `stages`: a room read while stage pay is on (pollen/routes.ts pollenStagesRoute) also carries this member's stage receipts for the room, read in this same call. */
  authorizeRoom(deviceHash: string, roomId: string, pollen = false, looks = false, packs = false, stages = false, write = false, personality?: string): { authorized: boolean; linked: boolean; platform?: boolean; safety_token?: string; display_name?: string | null; fj_until?: number; look?: Look; owned_faces?: string[]; pollen_stages?: Record<string, PollenReceipt> } {
    const identity = this.authorized(deviceHash);
    if (!identity) return { authorized: false, linked: false };
    keepTalk(this.ctx.storage, personality);
    const linked = this.ctx.storage.sql.exec("SELECT 1 FROM rooms WHERE room_id=?", roomId).toArray().length > 0;
    // The member's own write may change their row: the inbox reads it live until the write has landed (room-index.ts).
    if (write && linked) markRoomIndexChanged(this.ctx.storage, roomId, ROOM_INDEX_ACTION_SETTLE_MS);
    return { authorized: true, linked, platform: identity.platform_linked === true, safety_token: this.carriedSafetyToken(), display_name: publicName(identity) ?? null, ...(pollen ? { fj_until: this.roomFullJourneyUntil(identity) } : {}), ...this.lookField(looks),
      ...(packs ? { owned_faces: ownedFaceIds(this.ctx.storage) } : {}), ...(stages && linked ? { pollen_stages: stageReceipts(this.ctx.storage, roomId, Date.now()) } : {}) };
  }
  /**
   * authorize() plus the wallet or its history (GET /v1/pollen and /v1/pollen/history), from one call.
   * While the wardrobe is on (`mode`) the wallet also carries it; while the shop is on, with what is sold, the next name change price and the price of the change after it.
   * While the grant is on, the wallet read first pays any monthly instalment that is due (pollen/grant-settle.ts)
   * and carries the player's `grant` ladder once they have one. `hint`: what the phone said about Full Journey
   * (pollen/routes.ts grantHint), which may start a subscriber's first read.
   */
  /** "Just bought Full Journey" wallet hints that may start a RevenueCat read (pollen/grant.ts BOUGHT_GAP_MS): at most 3 a day; later ones count as "held". Memory only. */
  private readonly boughtHints = new MemoryBudget(3, 86_400_000);
  /** The hint a wallet read settles with: "bought" counts against boughtHints only when it alone would start a read. */
  private boughtHint(hint: GrantHint, now: number): GrantHint {
    if (hint !== "bought") return hint;
    try {
      const state = storedGrant(this.ctx.storage), until = fullJourneyUntil(this.ctx.storage);
      if (grantDue(state, until, now, "bought") && !grantDue(state, until, now, "held") && !this.boughtHints.take(now)) return "held";
    } catch { /* the settle reports a malformed grant itself */ }
    return hint;
  }
  /** `reach`: the reading app (flags.ts Reach), for the release list and face fields; `withFruits` and `withEnergy` are already its answers. */
  async authorizeWallet(deviceHash: string, view: "wallet" | "history", mode: WardrobeMode = "off", hint: GrantHint = "none", withFruits = false, withEnergy = false, reach: Reach = null, withLevels = false, withAbilities = false, withItems = false, personality?: string): Promise<{ authorized: boolean; linked: boolean; pollen?: WalletView | HistoryView | (WalletView & { grant?: GrantView }) | (WalletView & { grant?: GrantView; wardrobe: OwnedView }) | (WalletView & { grant?: GrantView; wardrobe: WardrobeView; name_price: number; name_price_next: number; bundles?: BundlesView; abilities?: AbilitiesView; items?: ItemsView }) }> {
    const identity = this.authorized(deviceHash);
    if (!identity) return { authorized: false, linked: true };
    keepTalk(this.ctx.storage, personality);
    // Fruits ride the shop's read (an app offered the shop), with their own history lines.
    const fruits = mode === "shop" && withFruits;
    if (view === "history") return { authorized: true, linked: true, pollen: { ...historyView(this.ctx.storage, Date.now()), ...(fruits ? fruitHistoryView(this.ctx.storage) : {}) } };
    const grant = grantOn(this.env), refunds = refundsOn(this.env), bundles = mode === "shop" && anyBundlesOn(this.env);
    if (grant) {
      const said = this.boughtHint(hint, Date.now());
      // A read that saved the grant also sets its alarm to the next instalment (pollen/grant-alarm.ts).
      if (await this.settleGrant(identity.player_id, said) === "settled" || grantAlarmOn(this.env) && this.grantAlarmMissing()) await this.armGrantAlarm();
      // A recovery may have replaced the device while the provider answered.
      if (!this.authorized(deviceHash)) return { authorized: false, linked: true };
    }
    // At most once a day, for a player who bought a bundle: refunds are taken back (and a purchase never claimed is paid).
    if (refunds && bundleCheckDue(this.ctx.storage, Date.now())) {
      await this.checkBundles(identity.player_id);
      if (!this.authorized(deviceHash)) return { authorized: false, linked: true };
    }
    // A retired item the player owns is paid back once, before the balance is read (pollen/retired.ts).
    this.refundRetired();
    const now = Date.now(), wallet = walletView(this.ctx.storage, now), ladder = grant ? grantView(this.ctx.storage) : undefined;
    // Duel energy rides the wallet read while ENERGY is on (pollen/energy.ts): reads only, no row.
    const read = { ...wallet, ...(ladder ? { grant: ladder } : {}), ...(withEnergy ? { energy: energyView(this.ctx.storage, now) } : {}) };
    if (mode === "off") return { authorized: true, linked: true, pollen: read };
    const wardrobe = wardrobeView(this.ctx.storage, mode === "shop", catalogFor(this.env, reach), fruits, faceSinglesOn(this.env, reach));
    // The Fruits part reads in one transaction: its first read may pay what the player's records already earned (achievements.ts).
    const fruitPart = fruits ? this.fruitsPart(now, withLevels) : undefined;
    // The pack other players see, so the phone notices one it has to report again (a reinstall, or a row an older server rewrote).
    const worn = withAbilities ? { ...wardrobe, back: wornBack(this.ctx.storage) } : wardrobe;
    return { authorized: true, linked: true, pollen: mode === "shop" ? { ...read, wardrobe: worn, name_price: nextNamePrice(identity, now), name_price_next: nextNamePriceAfter(identity, now), ...(bundles ? { bundles: bundlesView(this.ctx.storage) } : {}),
      ...(fruitPart ? { fruits: fruitPart } : {}), ...(withItems ? { items: { ...itemsView(this.ctx.storage), name_tag_cost: nameTagCost(identity, "", now) } } : {}), ...(withAbilities ? { abilities: abilitiesView(this.ctx.storage, abilityRules(backItemsOn(this.env)), this.levelsOn() ? { ...this.playerLevelView(), ...(this.gatesWaived(identity) ? { gates_waived: true as const } : {}) } : undefined) } : {}) } : { ...read, wardrobe } };
  }
  /** Pays back each retired item the player owns, once; a failure never stops the read it rides on (the next read tries again). */
  private refundRetired(): void {
    try { this.ctx.storage.transactionSync(() => refundRetired(this.ctx.storage, Date.now())); }
    catch (error) { logWarning("retired_refund_failed", { reason: errorCode(error) }); }
  }
  /** The wallet read's Fruits part; a failure never stops the read it rides on (the phone keeps its last copy). */
  private fruitsPart(now: number, levels: boolean): FruitsView | undefined {
    try { return this.ctx.storage.transactionSync(() => fruitsView(this.ctx.storage, now, undefined, levels)); }
    catch (error) { logWarning("fruits_read_failed", { reason: errorCode(error) }); return undefined; }
  }
  /**
   * What a credit gets while Fruits are on (pollen/wallet.ts FruitHooks): Sunshine on bank turns, only for an app Fruits are
   * on for (`reach`, the app that sent the turn; a bought turn is spent where it shows), and achievements at their moments.
   * A moment no Fruits app asked for is bookkeeping (ledgerAchievements); pollen/routes.ts keeps its receipt from an older app.
   */
  private fruitHooks(reach: Reach): FruitHooks | undefined {
    if (!fruitsOn(this.env, LEDGER)) return undefined;
    const shown = fruitsOn(this.env, reach);
    return { sunshine: shown ? spendSunshineTurn : () => null, achievements: shown ? (storage, now, moment) => settleAchievements(storage, now, moment) : this.ledgerAchievements() };
  }
  /**
   * Achievements no Fruits app asked for (a partner's clear, duel results, board rewards, an older app's turn): while FRUITS
   * is gated, only for a player whose first Fruits read swept already (achievements.ts settleStartedAchievements), so a
   * player who has only used older apps writes nothing; that sweep later counts what their records hold. Not gated, as before.
   */
  private ledgerAchievements(): (storage: DurableObjectStorage, now: number, moment?: Moment) => ReturnType<typeof settleAchievements> {
    return gated(this.env, FLAG_VARS.fruits) ? settleStartedAchievements : (storage, now, moment) => settleAchievements(storage, now, moment);
  }
  /** The duel credits' achievement moment (achievements.ts duelMoment), while Fruits are on for any app (bookkeeping: no app sees it). */
  private fruitMoment(moment: Moment): CreditOptions {
    const settle = this.ledgerAchievements();
    return fruitsOn(this.env, LEDGER) ? { fresh: (storage, paid, counts) => { settle(storage, Date.now(), duelMoment(moment, paid, counts)); } } : {};
  }
  /** The daily bundle refund check (pollen/bundle-settle.ts); a failure never stops the wallet read it rides on. */
  private async checkBundles(owner: string): Promise<void> {
    try {
      const outcome = await this.settleBundles(owner, true);
      if (outcome.status === "unavailable") logWarning("pollen_bundle_check_failed", { reason: outcome.reason });
      else if (outcome.status === "settled" && outcome.lookup_failed) logWarning("pollen_bundle_lookup_failed", { reason: outcome.lookup_failed });
    } catch (error) { logWarning("pollen_bundle_check_failed", { reason: errorCode(error) }); }
  }
  /** Balance events: the money each bundle this settling paid out (bundle-settle.ts BundleReply.credited, which lists only what this call credited). */
  private noteBundles(owner: string, reply: BundleReply): void {
    for (const credit of reply.credited) notePurchase(this.env, owner, credit.bundle, "pollen", credit.usd_cents, credit.pollen);
    for (const credit of reply.fruit_credited ?? []) notePurchase(this.env, owner, credit.bundle, "fruits", credit.usd_cents, credit.fruits);
  }
  /** `daily`: the refund check, which also looks up paid bundles a restore moved off this player's list. */
  private settleBundles(owner: string, daily = false) {
    const now = Date.now();
    return settleBundles(this.ctx.storage, now, this.pollenActive(owner), {
      read: () => readBundles(owner, this.env),
      claim: purchases => claimBundlesFor(this.env, owner, purchases, now),
      fruits: fruitsOn(this.env, LEDGER),
      ...(daily ? { lookup: (asks: BundleAsk[]) => lookupBundles(asks, this.env) } : {})
    }).then(outcome => { if (outcome.status === "settled") this.noteBundles(owner, outcome.reply); return outcome; });
  }
  /**
   * Binding only: credits the player's Play and App Store bundle purchases that RevenueCat lists, and takes back refunded
   * ones (POST /v1/pollen/bundle-claims, pollen/bundle-settle.ts). The device is checked again here. Paced per player (bundle-settle.ts pacedClaim): a claim too soon answers 429.
   */
  async pollenBundleClaim(owner: string, deviceHash: string): Promise<Outcome<BundleReply>> {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    const outcome = await pacedClaim(this.ctx.storage, Date.now(), () => this.settleBundles(owner));
    if (outcome === "busy") return fail(429, "rate_limited");
    if (outcome.status === "unavailable") return fail(503, "pollen_bundles_unavailable");
    if (outcome.status === "absent" || !this.authorized(deviceHash)) return fail(401, "invalid_auth");
    return ok(outcome.reply);
  }
  /**
   * The monthly grant check (pollen/grant-settle.ts); a failure never stops the wallet read or the alarm it rides on.
   * `paid`: told what this settle newly paid (the alarm's push).
   */
  private async settleGrant(owner: string, hint: GrantHint, paid?: (lines: readonly { key: string; amount: number }[]) => void): Promise<GrantOutcome | "failed"> {
    const now = Date.now();
    try {
      return await settleGrant(this.ctx.storage, now, this.pollenActive(owner), {
        read: lifetime => readGrant(owner, this.env, lifetime),
        claim: keys => claimFor(this.env, owner, keys, now),
        lookup: ids => lookupGrantSubs(ids, owner, this.env),
        fruits: fruitsOn(this.env, LEDGER),
        ...(paid ? { paid } : {})
      }, hint);
    } catch (error) { logWarning("pollen_grant_failed", { reason: errorCode(error) }); return "failed"; }
  }
  /**
   * The monthly grant's part of the Player's one alarm (presence.ts schedulePresence): the next wake for the
   * stored grant (pollen/grant-alarm.ts), only with POLLEN_GRANT_ALARM and an active identity, else none.
   */
  private grantAlarm(now: number): number | null {
    if (!grantAlarmOn(this.env) || this.identity()?.state !== "active") return null;
    try { return grantAlarmAt(storedGrant(this.ctx.storage), fullJourneyUntil(this.ctx.storage), now); }
    catch (error) { logWarning("pollen_grant_alarm_failed", { reason: errorCode(error) }); return null; }
  }
  /** Sets the one alarm from the presence leases and the grant. The caller holds the transaction and checked the alarm is owned. */
  private scheduleAlarm(): Promise<void> { return schedulePresence(this.ctx.storage, this.grantAlarm(Date.now())); }
  /** After a settle that saved the grant: the alarm moves to its next wake, or stops for a grant with none. Writes only on a change. */
  private async armGrantAlarm(): Promise<void> {
    if (!grantAlarmOn(this.env)) return;
    try {
      await this.ctx.storage.transaction(async () => {
        // An identity deletion owns the alarm until it finishes.
        if (roomErasurePending(this.ctx.storage)) return;
        if (!presenceAlarmOwned(this.ctx.storage, await this.ctx.storage.getAlarm())) throw new Error("unowned_presence_alarm");
        await this.scheduleAlarm();
      });
    } catch (error) { logWarning("pollen_grant_alarm_failed", { reason: errorCode(error) }); }
  }
  /** The player whose grant wake has come, for the alarm to settle; null otherwise (presence wakes the alarm far more often). */
  private grantWakeOwner(): string | null {
    const identity = this.identity();
    if (!grantAlarmOn(this.env) || identity?.state !== "active") return null;
    try { return grantWake(storedGrant(this.ctx.storage), fullJourneyUntil(this.ctx.storage), Date.now())?.run ? identity.player_id : null; }
    catch (error) { logWarning("pollen_grant_alarm_failed", { reason: errorCode(error) }); return null; }
  }
  /**
   * Whether a wallet read that settled nothing should still set the grant's wake: one is due and no alarm the marker
   * names comes at or before it (a subscriber paid before POLLEN_GRANT_ALARM went on, or after older code dropped it).
   * One marker row read; the arming writes only then.
   */
  private grantAlarmMissing(): boolean {
    const wake = this.grantAlarm(Date.now());
    if (wake === null) return false;
    const marker = this.ctx.storage.sql.exec<{ due_at: number }>("SELECT due_at FROM presence_alarm WHERE id=1").toArray()[0]?.due_at ?? null;
    return marker === null || marker > wake;
  }
  /** Prunes presence and sets the one alarm again; the alarm handler's own step, so it accepts the alarm it consumed. */
  private async resetAlarm(): Promise<void> {
    await this.ctx.storage.transaction(async () => {
      const actual = await this.ctx.storage.getAlarm();
      if (!presenceAlarmOwned(this.ctx.storage, actual, true)) throw new Error("unowned_presence_alarm");
      prunePresence(this.ctx.storage); await this.scheduleAlarm();
    });
  }
  /** The monthly Pollen push for what the alarm paid (pollen/grant-push.ts); best effort, never thrown. */
  private async pushPollen(lines: readonly { key: string; amount: number }[]): Promise<void> {
    const identity = this.identity();
    if (!identity || identity.state !== "active") return;
    try {
      await sendPollenPush(this.ctx.storage, this.env, this.notificationSender, identity.device_hash, hash => this.authorize(hash), lines, this.pushMemory);
    } catch (error) { logWarning("pollen_push_failed", { reason: errorCode(error) }); }
  }
  /**
   * Binding only: one purchase (POST /v1/pollen/spend, pollen/wardrobe.ts spend). The device is checked
   * again here, in the call that spends, so a recovery that replaced it can never be spent through.
   */
  pollenSpend(owner: string, deviceHash: string, op: OpKey, request: SpendRequest, expected: number, fruits = false, reach: Reach = null, levelsOn = false, abilitiesOn = false): Outcome<SpendReceipt> {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    const now = Date.now();
    // A level unlock (pollen/level-unlocks.ts) is free with Full Journey, as a room counts it (a tester's switch included).
    // PLAYER_LEVELS: the player's level for the gates; a tester (CONFIG list or a redeemed grant) is never blocked, so they carry none.
    const gate = (request.kind === "ability" || request.kind === "level") && this.levelsOn() && !this.gatesWaived(identity) ? { player_level: this.playerLevelView().level } : {};
    const levels = request.kind === "level" && levelsOn ? { fullJourney: this.roomFullJourneyUntil(identity) > now, ...gate } : null;
    const done = this.markBalance(owner, request.kind, { kind: request.kind, id: request.id });
    const outcome = spend(this.ctx.storage, op, request, expected, now, this.pollenActive(owner), catalogFor(this.env, reach), fruits, levels, request.kind === "ability" && abilitiesOn ? { ...gate, rules: abilityRules(backItemsOn(this.env)) } : null);
    done();
    return outcome;
  }
  /** Binding only: spends 1 duel energy for a start or join (pollen/energy.ts), once per duel (duels/energy-charge.ts). `started`: only from a meter already used. */
  spendEnergy(owner: string, duelId: string, started = false): Outcome<EnergySpend> {
    const active = this.pollenActive(owner);
    if (!active()) return fail(404, "identity_absent");
    return this.ctx.storage.transactionSync(() => active() ? spendEnergy(this.ctx.storage, duelId, Date.now(), started) : fail(404, "identity_absent"));
  }
  /** Binding only: gives back a start or join's energy that the board refused at once (duels/energy-charge.ts). */
  refundEnergy(owner: string, duelId: string): Outcome<EnergyView> {
    const active = this.pollenActive(owner);
    if (!active()) return fail(404, "identity_absent");
    return ok(this.ctx.storage.transactionSync(() => refundEnergy(this.ctx.storage, duelId, Date.now())));
  }
  /**
   * Binding only (the match queue, queue/routes.ts): whether this player has Full Journey now as last noted, or is a tester (a tester's switch counts) and the
   * priced levels they opened with Fruits. No provider call. Null for a player who is not active.
   */
  queueAccess(owner: string): { fj: boolean; levels: string[] } | null {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return null;
    let levels: string[] = [];
    try { levels = paidLevels(this.ctx.storage); } catch { levels = []; }
    return { fj: this.queueFullJourney(identity, Date.now()), levels };
  }
  /**
   * Full Journey for the match queue and a solo clear, the one definition their checks share: a noted end still ahead, a gift id, or a
   * tester (CONFIG list or a redeemed grant) who has no purchase to note. A tester who switched Full Journey off holds none.
   */
  private queueFullJourney(identity: Identity, now: number): boolean {
    if (this.roomFullJourneyUntil(identity) > now) return true;
    if (isGift(this.env, identity.player_id)) return true;
    return identity.full_journey_off !== true && (isTester(this.env, identity.player_id) || identity.tester_grant !== undefined);
  }
  /** Binding only: wears a look (POST /v1/pollen/equip, pollen/wardrobe.ts equip). */
  pollenEquip(owner: string, deviceHash: string, op: OpKey, look: unknown, revision: number, reactions?: unknown, reach: Reach = null): Outcome<EquipReceipt> {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    return equip(this.ctx.storage, op, look, revision, Date.now(), this.pollenActive(owner), undefined, reactions, faceSinglesOn(this.env, reach));
  }
  /** Binding only: reports the ability worn on the pip's back (POST /v1/pollen/back, pollen/wardrobe.ts setBack). */
  pollenBack(owner: string, deviceHash: string, back: unknown, revision: unknown): Outcome<{ schema_version: 1; back: string; revision: number }> {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    return setBack(this.ctx.storage, back, revision, Date.now(), this.pollenActive(owner), abilityRules(backItemsOn(this.env)));
  }
  /**
   * Binding only: what one leaderboard gives the player now (pollen/wardrobe.ts noteBoardRewards), from the
   * replay job (leaderboards/operator.ts). `items` are earned-only catalogue items; `seq` orders deliveries.
   */
  noteBoardRewards(owner: string, board: string, items: string[], seq: number): Outcome<{ changed: boolean }> {
    if (knownBoard(board) === null || !validEarnedItems(items) || !Number.isSafeInteger(seq) || seq < 1) return fail(400, "invalid_board_rewards");
    if (!this.pollenActive(owner)()) return fail(404, "identity_absent");
    const noted = noteBoardRewards(this.ctx.storage, board, items, seq, Date.now(), this.pollenActive(owner));
    // A Top 10 ribbon or Gold leaf may complete an achievement.
    if (noted.ok && noted.value.changed && fruitsOn(this.env, LEDGER)) {
      try { const settle = this.ledgerAchievements(); this.ctx.storage.transactionSync(() => settle(this.ctx.storage, Date.now())); }
      catch (error) { logWarning("fruits_achievements_failed", { reason: errorCode(error) }); }
    }
    return noted;
  }
  private pollenActive(owner: string): () => boolean {
    return () => { const identity = this.identity(); return identity?.state === "active" && identity.player_id === owner; };
  }
  /** Runs a stats note while PLAYER_STATS is on. A failure is logged and never stops the credit or read it rides on. */
  private stats<T = void>(note: (now: number) => T): T | null {
    if (!flags.playerStats(this.env)) return null;
    try { return note(Date.now()); } catch (error) { logWarning("player_stats_failed", { reason: errorCode(error) }); return null; }
  }
  /** A tester (CONFIG list or a redeemed grant) is never blocked by the level gates. */
  private gatesWaived(identity: { player_id: string; tester_grant?: unknown }): boolean { return isTester(this.env, identity.player_id) || identity.tester_grant !== undefined; }
  /** PLAYER_LEVELS with the stats row its XP lives in. */
  private levelsOn(): boolean { return flags.playerStats(this.env) && flags.playerLevels(this.env); }
  /** The receipt with the XP the credit gave (PLAYER_LEVELS), or as it was. */
  private withXp(credited: Outcome<PollenReceipt>, xp: XpReceipt | null): Outcome<PollenReceipt> {
    return credited.ok && xp ? ok({ ...credited.value, xp }) : credited;
  }
  /** The wallet read's player level part: the rules and this player's XP and level. A row that cannot be read reads as no XP. */
  private playerLevelView(): PlayerLevelView {
    try { return { rules: PLAYER_LEVEL_RULES, ...playerXp(this.ctx.storage) }; } catch (error) { logWarning("player_stats_failed", { reason: errorCode(error) }); return { rules: PLAYER_LEVEL_RULES, xp: 0, level: 1 }; }
  }
  /**
   * Binding only: this player's stats with the lifetime figures the wallet and the purse already hold (Pollen and Fruits earned,
   * money spent). Null while PLAYER_STATS is off or for a player with no active identity. Reads only.
   */
  playerStats(owner: string): (StatsView & { pollen_earned: number; fruits_earned: number; spent_usd_cents: number }) | null {
    if (!flags.playerStats(this.env) || !this.pollenActive(owner)()) return null;
    const storage = this.ctx.storage, now = Date.now(), safe = <T>(read: () => T, none: T): T => { try { return read(); } catch { return none; } };
    return { ...statsView(storage), pollen_earned: safe(() => walletView(storage, now).earned, 0), fruits_earned: safe(() => purse(storage, "fruits").earned, 0),
      spent_usd_cents: safe(() => purchaseLines(storage).spent_usd_cents ?? 0, 0) };
  }
  /** The room prices a turn's catches without knowing who owns the Fishing rod: only its owner sells them, as in solo. */
  private ownCatches(facts: unknown): unknown {
    if (!isObject(facts) || facts.fish === undefined || abilityLevels(this.ctx.storage).fishingrod) return facts;
    const { fish: _, ...rest } = facts;
    return rest;
  }
  /**
   * Binding only: credits one accepted turn from the facts its room froze (pollen/wallet.ts creditTurn).
   * While item blooms are on, the credit may also drop an item into the wardrobe (pollen/item-blooms.ts), when
   * `drops` says the app that sent the turn is offered the shop (pollen/routes.ts pollenShopClient).
   */
  async creditTurn(owner: string, facts: unknown, drops = false, reach: Reach = null, runTicks?: number): Promise<Outcome<PollenReceipt>> {
    if (!this.pollenActive(owner)()) return fail(404, "identity_absent");
    const done = this.markBalance(owner, "turn", null);
    const credited = await creditTurn(this.ctx.storage, this.env, owner, this.ownCatches(facts), Date.now(), this.pollenActive(owner), RATES,
      itemDropsOn(this.env, drops) ? { owned: ownedItemIds, give: addDroppedItem, catalog: catalogFor(this.env, reach) } : undefined, this.fruitHooks(reach)).finally(done);
    // A credit that answered ok had valid facts (wallet.ts validTurnFacts); a turn made alone counts for nothing here.
    const turn = facts as TurnFacts;
    const xp = credited.ok && turn.together ? this.stats(now => noteTurn(this.ctx.storage, turn, now, turn.complete ? { level_id: turn.level_id, ...(runTicks !== undefined ? { run_ticks: runTicks } : {}) } : undefined, this.levelsOn())) : null;
    // The partner's phone reads this stage's receipt later (stageReceipts), so the XP is kept with the Pollen.
    return this.withXp(credited, credited.ok && xp && turn.stage === true ? keepClaimXp(this.ctx.storage, turnClaimKey(turn.room_id, turn.recording_hash), xp) : xp);
  }
  /**
   * Binding only: a first clear made together, from the facts of the turn that finished the chapter.
   * The room's boost is the same for both members, so the partner's clear uses the frozen percent.
   * `roomId`: that room, so the partner's later clear claim from it answers what it paid (`paid_clears`).
   */
  creditTogetherClear(owner: string, levelId: string, hard: boolean, boost: number, roomId?: string, reach: Reach = null, runTicks?: number): Outcome<PollenReceipt> {
    const done = this.markBalance(owner, "clear", null);
    const credited = creditClear(this.ctx.storage, { level_id: levelId, hard, boost_percent: boost, ...(roomId ? { room_id: roomId } : {}), together: true }, Date.now(), this.pollenActive(owner), RATES, this.fruitHooks(reach));
    done();
    const xp = credited.ok && roomId ? this.stats(now => noteClear(this.ctx.storage, { room_id: roomId, level_id: levelId, ...(hard ? { hard } : {}), ...(runTicks !== undefined ? { run_ticks: runTicks } : {}) }, now, this.levelsOn())) : null;
    return this.withXp(credited, xp);
  }
  /**
   * Binding only: a solo first clear the app claims. A paid chapter needs Full Journey (queueFullJourney;
   * no provider call) or a level opened with Fruits, and a subscriber's room of one gets one subscriber's boost. `finish`: the phone's run id (player-stats.ts noteSolo). `fish`: the run's catches (FISH_POLLEN), sold with it to a player who owns the Fishing rod.
   */
  creditSoloClear(owner: string, levelId: string, premium: boolean, ticks?: number, finish?: string, fish?: SoloFish): Outcome<PollenReceipt> {
    const done = this.markBalance(owner, "solo_clear", null);
    const now = Date.now(), identity = this.identity();
    // A paid level counts for whoever may play it: Full Journey, a gift, a tester or a level opened with Fruits.
    const open = premium && identity !== null && (this.queueFullJourney(identity, now) || paidLevels(this.ctx.storage).includes(levelId));
    const credited = creditSoloClear(this.ctx.storage, levelId, premium, now, this.pollenActive(owner), RATES, open);
    // Catches sell only to a player who has the rod; the run's history line is then theirs to write (creditSoloFish).
    const selling = credited.ok && fish && finish !== undefined && fishPayOn(this.env) && abilityLevels(this.ctx.storage).fishingrod ? { fish, finish } : null;
    // A repeat's Pollen (SOLO_REPEAT_XP) is credited in the same transaction as the stats row that counted its finish id, so one never lands without the other.
    let balance = 0;
    const xp = credited.ok ? this.stats(now => this.ctx.storage.transactionSync(() => {
      const noted = noteSolo(this.ctx.storage, { level_id: levelId, ...(ticks !== undefined ? { ticks } : {}), ...(finish !== undefined ? { finish } : {}) }, now, this.levelsOn(), flags.soloRepeatXp(this.env));
      if (noted?.pollen) {
        const paid = creditRepeatPollen(this.ctx.storage, noted.pollen, now, this.pollenActive(owner), selling || finish === undefined ? undefined : { run: finish, level_id: levelId });
        if (!paid.ok) throw new Error(paid.code);
        balance = paid.value;
      }
      return noted;
    })) : null;
    const sold = selling ? creditSoloFish(this.ctx.storage, selling.fish, selling.finish, { level_id: levelId, repeat: xp?.pollen ?? 0 }, now, this.pollenActive(owner)) : null;
    done();
    const out = this.withXp(credited, xp);
    if (!out.ok) return out;
    const paid = xp?.pollen ? { ...out.value, earned: out.value.earned + xp.pollen, balance } : out.value;
    return ok(sold?.ok ? { ...paid, earned: paid.earned + sold.value.fish.earned, balance: sold.value.balance, fish: sold.value.fish } : paid);
  }
  /** Binding only: the phone's solo tally (player-stats.ts noteTally), counted once per seq. Nothing is paid; PLAYER_STATS off ignores it. */
  creditSoloTally(owner: string, tally: Tally): boolean {
    if (!this.pollenActive(owner)()) return false;
    this.stats(now => noteTally(this.ctx.storage, tally, now));
    return true;
  }
  /** Binding only: a friend duel's win bonus, once per duel (pollen/duel-pay.ts). */
  creditDuelWin(owner: string, win: DuelWin): Outcome<DuelWinAnswer> {
    const done = this.markBalance(owner, "duel_win", null);
    const credited = creditDuelWin(this.ctx.storage, win, Date.now(), this.pollenActive(owner), RATES, { ...this.fruitMoment({ duel_win: true }), taper: stagePayOn(this.env) });
    done();
    // The win XP follows the share the bonus paid (a repeat win over the pair pays less; none past the weekly limit).
    if (credited.ok) this.stats(now => noteDuel(this.ctx.storage, { duel_id: win.duel_id, won: true }, now, this.levelsOn(), winPercent(credited.value.amount)));
    return credited;
  }
  /** Binding only: the first win over Our run on a board, once per board (pollen/duel-pay.ts). */
  creditGhostWin(owner: string, win: GhostWin): Outcome<DuelWinAnswer> {
    const done = this.markBalance(owner, "ghost_win", null);
    const outcome = creditGhostWin(this.ctx.storage, win, Date.now(), this.pollenActive(owner), RATES, this.fruitMoment({}));
    done(); return outcome;
  }
  /** Binding only: what the player's turns in a duel's room paid, for its result card. Reads only. */
  duelRoomPay(roomId: string, ended?: { duel_id: string; won: boolean }, shownDuel?: string): DuelRoomPay {
    // `ended`: the duel is over and this player's side had a room, so it counts in their stats (once per duel); the read itself writes nothing.
    if (ended && this.identity()?.state === "active") this.stats(now => noteDuel(this.ctx.storage, ended, now, this.levelsOn()));
    const pay = duelRoomPay(this.ctx.storage, roomId), over = ended?.duel_id ?? shownDuel;
    // The duel's XP for the result page (played plus the win share the win bonus paid, so the caller asks it after the bonus); the total is theirs now.
    if (over && this.levelsOn() && this.identity()?.state === "active") {
      const percent = duelWinPercent(this.ctx.storage, over), gain = duelXpGain(percent), win = duelWinXp(percent), total = playerXp(this.ctx.storage);
      return { ...pay, xp: { gain, total: Math.max(total.xp, gain), level: total.level, ...(win > 0 ? { win } : {}) } };
    }
    return pay;
  }
  /**
   * Binding only: a public duel's end for this player, in one request: the held extra, and the win bonus when `win`
   * is given (pollen/duel-pay.ts). Each pays once; a repeat answers the same.
   */
  settlePublicDuel(owner: string, extra: DuelExtra, win?: DuelWin): { extra: Outcome<DuelExtraAnswer>; win?: Outcome<DuelWinAnswer> } {
    const active = this.pollenActive(owner), now = Date.now(), done = this.markBalance(owner, "public_duel", null);
    // A public duel's win never counts as a friend duel win: it counts toward the public wins, and finishing one is its own goal.
    const answer = { extra: creditDuelExtra(this.ctx.storage, extra, now, active, RATES, this.fruitMoment({ public_duel: true })),
      ...(win ? { win: creditDuelWin(this.ctx.storage, win, now, active, RATES, { ...this.fruitMoment({ public_win: true }), public: true, trusted: isTester(this.env, owner), taper: stagePayOn(this.env) }) } : {}) };
    done();
    // A public duel's end counts for a player whose side played in a room; `win` is given only for a win on time. Noted after the credits so the win XP follows the share the win paid (a win not on time is no win here, and pays none).
    if (extra.room_id !== null && active()) {
      const paid = answer.win?.ok ? answer.win.value.amount : undefined;
      this.stats(at => noteDuel(this.ctx.storage, { duel_id: extra.duel_id, won: win !== undefined }, at, this.levelsOn(), paid === undefined ? undefined : winPercent(paid)));
    }
    return answer;
  }
  /**
   * Changes whenever this player blocks or is blocked, so no room keeps treating the pair as unblocked. Memory only and
   * random: a new instance, after eviction, a restore or a change of Worker version, starts with a value no room has seen.
   * Storing it would let a block written by an older Worker, which rotates nothing stored, go unseen.
   */
  private safetyToken = randomToken(16);
  private readonly safetyPause = new SafetyPause(this.ctx.storage);
  /** The token as this answer carries it; none while a block is being stored, so every room checks. */
  private carriedSafetyToken(): string | undefined { return this.safetyPause.active() ? undefined : carriedToken(this.safetyToken); }
  private forgetBlockChecks(): void {
    this.onlinePushed.clear();
    this.safetyToken = randomToken(16); this.friendBlocks = { generation: randomToken(16), clear: new Map(), hidden: new Map() };
  }
  /** Called by SafetyProfile before it stores a block that involves this player (safety-pause.ts). A Player with no identity has nothing to remember. */
  pauseSafety(pause: string): void {
    if (!this.identity()) return;
    this.safetyPause.begin(pause); this.forgetBlockChecks();
  }
  /** Called by SafetyProfile after it stored the block; `pause` is the one it asked for. */
  rotateSafetyToken(pause?: string): void {
    this.forgetBlockChecks();
    if (pause !== undefined) this.safetyPause.end(pause);
    // A block changes this player's list (a name, dot and Join go away), so a cached page is stale: a content-free,
    // non-granting hint, to this player's own open sockets only. The phone reads the list on its own floor.
    const identity = this.identity();
    if (identity && identity.state === "active" && flags.liveConnection(this.env)) sendLive(liveSockets(this.ctx, identity.device_hash), { type: "friend_requests_changed" });
  }
  /**
   * The friends list's block checks (friends-routes.ts) this instance already made: the friends neither of the pair has
   * blocked, and those one of them has, each with when it was checked. A new block involving this player always comes
   * with a new generation (forgetBlockChecks), so a clear pair stays clear until then (FRIEND_BLOCK_CLEAR_MS at most).
   * An unblock changes nothing here, so a hidden pair is checked again after FRIEND_BLOCK_HIDDEN_MS. While a block is
   * being stored nothing is known or kept. Memory only: a new instance checks every friend once, under a new random
   * generation, so a read that began on an evicted instance keeps nothing.
   */
  private friendBlocks: { generation: string; clear: Map<string, number>; hidden: Map<string, number> } = { generation: randomToken(16), clear: new Map(), hidden: new Map() };
  /** What the list read's block memo says of one friend now: "clear", "hidden" (one of the pair blocked the other), or "unknown". */
  private friendBlockState(peer: string): "clear" | "hidden" | "unknown" {
    if (this.safetyPause.active()) return "unknown";
    const now = Date.now(), memo = this.friendBlocks;
    if (now - (memo.hidden.get(peer) ?? -Infinity) < FRIEND_BLOCK_HIDDEN_MS) return "hidden";
    return now - (memo.clear.get(peer) ?? -Infinity) < FRIEND_BLOCK_CLEAR_MS ? "clear" : "unknown";
  }
  private friendBlocksKnown(links: readonly FriendLink[]): FriendBlockMemo {
    // A generation never seen again: a read that spans the pause checks its rows afresh at the end and keeps nothing.
    if (this.safetyPause.active()) return { generation: randomToken(16), clear: [], hidden: [] };
    const now = Date.now(), memo = this.friendBlocks, linked = links.map(link => link.player_id);
    return { generation: memo.generation, clear: linked.filter(id => now - (memo.clear.get(id) ?? -Infinity) < FRIEND_BLOCK_CLEAR_MS),
      hidden: linked.filter(id => now - (memo.hidden.get(id) ?? -Infinity) < FRIEND_BLOCK_HIDDEN_MS) };
  }
  /** Keeps checks made under `seen.generation` for friends still on the list; checks from before a block are dropped. */
  private noteFriendBlocks(seen: FriendBlockMemo, links: readonly FriendLink[]): void {
    const memo = this.friendBlocks;
    if (seen.generation !== memo.generation) return;
    const now = Date.now(), linked = new Set(links.map(link => link.player_id));
    for (const map of [memo.clear, memo.hidden]) for (const id of map.keys()) if (!linked.has(id)) map.delete(id);
    for (const id of seen.clear) if (linked.has(id)) { memo.hidden.delete(id); memo.clear.set(id, now); }
    for (const id of seen.hidden) if (linked.has(id)) { memo.clear.delete(id); memo.hidden.set(id, now); }
  }
  private social(identity: Identity): SocialState {
    if (identity.social !== undefined && !validSocial(identity.social, identity.player_id)) throw new Error("unsupported_friend_state");
    return identity.social ?? emptySocial();
  }
  private writeSocial(identity: Identity, social: SocialState, invalidate = true): void {
    if (invalidate) { social.next_refresh_at = 0; this.friendsRefreshAt = 0; }
    identity.social = social;
    this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
  }
  /**
   * `withName`: the answer is a copy that also carries the owner's display name (never stored with the social state); `withUsername` the same for the username.
   * `blocks` (the friends list read): `true` adds the block checks this instance already holds (`block_memo`); a memo the
   * read filled in is kept, unless a block came in between.
   */
  friendList(owner: string, deviceHash: string, refresh = true, withName = false, withUsername = false, blocks?: true | FriendBlockMemo): Outcome<SocialState & { display_name?: string | null; username?: string | null; block_memo?: FriendBlockMemo; presence_until?: number }> {
    const identity = this.identity();
    if (!identity || identity.state !== "active" || !equalHash(identity.device_hash, deviceHash) || identity.player_id !== owner) return fail(401, "invalid_auth");
    const social = this.social(identity), now = Date.now();
    if (!refresh) {
      const memo = blocks !== undefined && blocks !== true && validFriendBlockMemo(blocks) ? blocks : null;
      if (memo) this.noteFriendBlocks(memo, social.links);
      return ok({ ...social, ...(withName ? { display_name: identity.display_name ?? null } : {}), ...(withUsername ? { username: identity.username ?? null } : {}), ...(memo ? { block_memo: this.friendBlocksKnown(social.links) } : {}) });
    }
    if (this.friendsFloor(social) > now) return fail(429, "friends_refresh_limited");
    this.friendsRefreshAt = now + FRIEND_REFRESH_SECONDS * 1000;
    // The identity row is written only when an expired request actually drops off; the floor lives in memory.
    const kept = social.links.filter(link => link.accepted || link.created_at + FRIEND_REQUEST_TTL_MS > now);
    if (kept.length !== social.links.length) { social.links = kept; this.writeSocial(identity, social, false); }
    return ok(blocks === true ? { ...social, block_memo: this.friendBlocksKnown(social.links), presence_until: this.presenceExpiryForIdentity(identity) } : social);
  }
  /** Binding only; list callers must also check the opposite edge and blocks. */
  /** `withLook`: also this player's worn look. `readerLeaseEnd` (the friends list read only): when `peer`'s own presence lease ends, 0 if none. This read proves `peer` is online now, so a phone of this player with a socket open is told (announceReader). `withName`: also this player's display name; the friends list shows it only on an accepted row. `withUsername`: their username, shown on every row. */
  friendEdge(owner: string, peer: string, withName = false, withUsername = false, withLook = false, readerLeaseEnd = 0): FriendEdge | null {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return null;
    const social = this.social(identity), link = social.links.find(x => x.player_id === peer);
    if (!link || !link.accepted && link.created_at + FRIEND_REQUEST_TTL_MS <= Date.now()) return null;
    if (readerLeaseEnd > Date.now() && link.accepted && flags.liveConnection(this.env)) this.announceReader(identity, peer, link.request_id, readerLeaseEnd);
    return { link, shared_room: social.shared_room, presence_expires_at: link.accepted ? this.presenceExpiryForIdentity(identity) : 0,
      ...(withName ? { display_name: publicName(identity) ?? null } : {}), ...(withUsername ? { username: publicUsername(identity) ?? null } : {}),
      ...(withLook ? { look: wornLook(this.ctx.storage) } : {}) };
  }
  /**
   * Binding only: what GET /v1/profile/<ref> shows of this player, read from their own storage with no other Player call
   * (profile.ts decides who sees which part). Null unless `owner` is this active player. The earnings are read only for
   * the player's own view; money spent is never read. Stats are null while PLAYER_STATS is off.
   */
  profileSource(owner: string, own: boolean): ProfileSource | null {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return null;
    const storage = this.ctx.storage, safe = <T>(read: () => T, none: T): T => { try { return read(); } catch { return none; } };
    const personality = wornTalk(storage);
    return { ...(personality === undefined ? {} : { personality }), display_name: (own ? identity.display_name : publicName(identity)) ?? null, username: (own ? identity.username : publicUsername(identity)) ?? null, look: { ...wornLook(storage), ...(abilitiesFlagOn(this.env) ? backLook(wornBack(storage), abilityRules(backItemsOn(this.env))) : {}) },
      stats: flags.playerStats(this.env) ? safe(() => statsView(storage), null) : null,
      ...(this.levelsOn() ? { xp: safe(() => playerXp(storage).xp, 0) } : {}),
      ...(own ? { pollen_earned: safe(() => walletView(storage, Date.now()).earned, 0), fruits_earned: safe(() => purse(storage, "fruits").earned, 0) } : {}) };
  }
  /**
   * PUT /v1/profile/name after the router cleaned the name (display-names.ts applyDisplayName). One row write, only on a change.
   * `pricing` (only while the shop is on): a change may cost Pollen (pollen/name-price.ts), charged in the same transaction
   * as the change. `shown` is the price the phone showed; one that differs is refused, and a phone that never shows a price
   * (an older app) is refused a paid change with display_name_locked, a code it already settles on.
   * `tags` (an app that pays with name tags, pollen/items.ts): the count it showed; a rename then takes one tag in
   * place of Pollen, and a count that differs is refused, so a late repeat never takes a second.
   */
  setDisplayName(owner: string, deviceHash: string, name: string | null, revision: number, pricing?: { shown?: number }, tags?: number): DisplayNameOutcome {
    return this.ctx.storage.transactionSync((): DisplayNameOutcome => {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    // While usernames are on, a player with one shows it as their display name: an older app's change is refused
    // with the code it already settles on, and the name it already shows answers the state as before.
    if (identity.username !== undefined && usernamesOn(this.env) && name !== (identity.display_name ?? null)) return fail(403, "display_name_locked");
    const named = identity.display_name !== undefined, now = Date.now(), before = { ...identity };
    // A repeated or older revision only answers the state (applyDisplayName), so it is never charged.
    const fresh = revision > (identity.display_name_rev ?? 0);
    const cost = pricing && tags === undefined && fresh ? namePrice(identity, name, now) : 0;
    const tag = tags !== undefined && fresh ? nameTagCost(identity, name, now) : 0;
    if (tag > 0) {
      const trial = applyDisplayName({ ...identity }, name, revision, now);
      if (!trial.outcome.ok) return trial.outcome;
      const refused = this.tagRefusal(tags!);
      if (refused) return refused;
    }
    if (cost > 0) {
      // A change the rules refuse anyway (a lock, the daily limit) answers that refusal, never a price one.
      const trial = applyDisplayName({ ...identity }, name, revision, now);
      if (!trial.outcome.ok) return trial.outcome;
      if (pricing!.shown === undefined) return fail(403, "display_name_locked");
      if (pricing!.shown !== cost) return fail(409, "name_change_price");
      if (walletBalance(this.ctx.storage, now) < cost) return fail(402, "pollen_short");
    }
    const { outcome, changed } = applyDisplayName(identity, name, revision, now);
    const renamed = changed && outcome.ok && name !== null && name !== (before.display_name ?? null);
    if (renamed && (pricing || tags !== undefined)) countNameSet(identity, before);
    if (renamed && tag > 0 && !addItems(this.ctx.storage, NAME_TAG, -tag)) throw new Error("name_tag_charge_failed");
    if (renamed && cost > 0 && payFromWallet(this.ctx.storage, cost, now) === null) throw new Error("pollen_name_charge_failed");
    if (renamed && cost > 0) noteSpend(this.env, identity.player_id, this.paidNow, "pollen", "name", "display_name", cost);
    if (changed) this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    // A name that just went: the v2 rooms that may hold a copy, for the route to clear.
    if (changed && named && identity.display_name === undefined && outcome.ok) return { ...outcome, cleared_rooms: this.listRooms().filter(link => roomLinkVersion(link) === 2).slice(0, MAX_CLEARED_ROOMS).map(link => link.room_id) };
    return outcome;
    });
  }
  /** Binding only (the friend link page): the active identity's stored name, or null. Nothing else leaves. With `username`, only while this player holds that name. */
  /**
   * Binding only: what the match queue needs of this player for a match (queue/routes.ts matchFacts), in one call:
   * which of `peers` are their accepted friends, and their stored name. Null unless `owner` is this active player.
   */
  matchFacts(owner: string, peers: string[]): { friends: string[]; display_name: string | null } | null {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return null;
    const links = this.social(identity).links;
    return { friends: peers.filter(peer => peer !== owner && links.some(link => link.player_id === peer && link.accepted)), display_name: publicName(identity) ?? null };
  }
  publicDisplayName(owner: string, username?: string): string | null {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active" || (username !== undefined && !holdsUsername(identity, username, Date.now()))) return null;
    return publicName(identity) ?? null;
  }
  /** Binding only: whether this active player holds `key` (their username, or an old one still held for them). */
  usernameHolds(owner: string, key: string): boolean {
    const identity = this.identity();
    return identity?.state === "active" && identity.player_id === owner && holdsUsername(identity, key, Date.now());
  }
  /**
   * GET /v1/profile/username (usernames.ts routeUsername): the username, the display name the route may suggest,
   * while the shop is on the next change's price and the one after it, and with `tags` the name tags held and what each name's change takes. Reads only.
   */
  usernameView(owner: string, deviceHash: string, shop: boolean, tags = false): Outcome<{ username: string | null; display_name: string | null; price?: number; price_next?: number; name_price?: number; name_price_next?: number; name_tags?: number; name_tag_cost?: number; display_name_tag_cost?: number }> {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    const now = Date.now();
    return ok({ username: identity.username ?? null, display_name: identity.display_name ?? null, ...(shop ? { price: nextUsernamePrice(identity, now), price_next: nextUsernamePriceAfter(identity, now), name_price: nextNamePrice(identity, now), name_price_next: nextNamePriceAfter(identity, now) } : {}),
      ...(tags ? { name_tags: itemCount(this.ctx.storage, NAME_TAG), name_tag_cost: usernameTagCost(identity, now), display_name_tag_cost: nameTagCost(identity, "", now) } : {}) });
  }
  /** Why a rename for a name tag can not go through: none held, or a count that is not the one the phone showed. */
  private tagRefusal(shown: number): { ok: false; status: number; code: string } | null {
    const held = itemCount(this.ctx.storage, NAME_TAG);
    if (held < 1) return fail(402, "items_short") as { ok: false; status: number; code: string };
    return shown !== held ? fail(409, "name_change_price") as { ok: false; status: number; code: string } : null;
  }
  /**
   * PUT /v1/profile/username after the route checked the names' rules (usernames.ts). The checks run, then a new
   * username is claimed in the index (one request; claimIndex), then everything is checked again and written in one
   * transaction: the username, the display name, the old username's hold and the price. A repeat of the names held and
   * a change of capitals alone need no index request and are free. `shown`: the price the phone showed beside Save,
   * which must match while the shop is on and the change costs. `display`: the display name the names page sends; with
   * none (an app with one field) the display name stays the username's unless the player has set the two apart.
   * `tags` (an app that pays with name tags): the count it showed; one Save takes one tag, for one name or both.
   */
  async claimUsername(owner: string, deviceHash: string, name: string, shown: number | undefined, shop: boolean, display?: string, tags?: number): Promise<UsernameOutcome> {
    const key = usernameKey(name);
    type Plan = { cost: number; tag: number; same: boolean; index: boolean; after: Identity; dropped: string[] };
    const check = (now: number): UsernameOutcome | Plan => {
      const identity = this.authorized(deviceHash);
      if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
      const plan = planUsername(identity, name, now);
      if (!plan.ok) return plan;
      const named = display !== undefined && display !== identity.display_name;
      // The change on a copy, before anything is claimed or priced.
      const after = { ...identity }, revision = Math.max((identity.display_name_rev ?? 0) + 1, now);
      if (named) {
        // The display name's own lock and daily limit.
        const trial = applyDisplayName(after, display, revision, now, false).outcome;
        if (!trial.ok) return trial as UsernameOutcome;
      }
      // An app with one field moves both names, but never a display name the player set apart.
      else if (display === undefined && (identity.username === undefined || identity.display_name === undefined || identity.display_name.toLowerCase() === identity.username.toLowerCase())) {
        after.display_name = name;
        after.display_name_rev = revision;
      }
      const dropped = applyUsername(after, name, plan.index, now);
      // Judged once, with both names as they now are: judging between the two would count a new name as a left one.
      judgeName(identity, after, now);
      if ((plan.index || named) && after.name_hidden === true) {
        // Never charged or claimed for a change nobody would see. A player who is not hidden asked for a reported name back.
        if (identity.name_hidden === true) return fail(409, "names_hidden");
        return fail(422, named && after.hidden_names?.includes(display.toLowerCase()) ? "display_name_refused" : "username_refused");
      }
      if (named && (shop || tags !== undefined)) countNameSet(after, identity);
      if ((after.display_name_locked_until ?? Infinity) <= now) delete after.display_name_locked_until;
      const price = renameCost(identity, plan.index, named ? display : null, now, tags !== undefined);
      const cost = shop && tags === undefined ? price : 0, tag = tags !== undefined ? price : 0;
      if (tag > 0) {
        const refused = this.tagRefusal(tags!);
        if (refused) return refused;
      }
      if (cost > 0) {
        if (shown !== cost) return fail(409, "name_change_price");
        if (walletBalance(this.ctx.storage, now) < cost) return fail(402, "pollen_short");
      }
      return { cost, tag, same: plan.same && !named, index: plan.index, after, dropped };
    };
    const first = check(Date.now());
    if ("ok" in first) return first;
    if (first.same) return ok({ schema_version: 1, username: name });
    // Other requests may run while the index is asked, so the transaction checks everything again.
    if (first.index && !await claimIndex(this.env, key, owner, Date.now())) return fail(409, "username_taken");
    let dropped: string[] = [];
    const result = this.ctx.storage.transactionSync((): UsernameOutcome => {
      const now = Date.now(), plan = check(now);
      if ("ok" in plan) return plan;
      if (plan.same) return ok({ schema_version: 1, username: name });
      dropped = plan.dropped;
      if (plan.tag > 0 && !addItems(this.ctx.storage, NAME_TAG, -plan.tag)) throw new Error("name_tag_charge_failed");
      if (plan.cost > 0 && payFromWallet(this.ctx.storage, plan.cost, now) === null) throw new Error("pollen_name_charge_failed");
      if (plan.cost > 0) noteSpend(this.env, owner, this.paidNow, "pollen", "name", plan.index ? "username" : "display_name", plan.cost);
      this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(plan.after));
      return ok({ schema_version: 1, username: name });
    });
    // A name claimed but then refused here is let go at once, unless this player holds it after all.
    const current = this.identity();
    if (!result.ok && first.index && !(current && holdsUsername(current, key, Date.now()))) await usernameIndex(this.env, key).release(key, owner).catch(() => undefined);
    // The oldest name past MAX_HELD_USERNAMES is held no more, so the index lets it go, unless it was claimed again just now.
    for (const old of dropped) await usernameIndex(this.env, old).release(old, owner, Date.now() - CLAIM_GRACE_MS).catch(() => undefined);
    return result;
  }
  /** Binding only (leaderboards/standing.ts): account age, shown name and partners for the ranking check. Reads only. */
  leaderboardStanding(): Standing | null { return playerStanding(this.ctx.storage, this.identity()); }
  /** Binding only (operator-players.ts): the active player's username as shown, or null for none; 404 for a player nobody made. */
  operatorUsername(owner: string): Outcome<{ username: string | null }> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return fail(404, "identity_absent");
    return ok({ username: identity.username ?? null });
  }
  /** Binding only: pays a gift of Pollen and Fruits once per grant_id (pollen/operator-grant.ts); 404 for a player nobody made. */
  operatorGrant(owner: string, input: GrantInput): Outcome<GrantReply> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return fail(404, "identity_absent");
    return ok(this.ctx.storage.transactionSync(() => operatorGrant(this.ctx.storage, input, Date.now())));
  }
  /**
   * Binding only (display-names.ts hideName): marks this player's name hidden (name_hidden) and lists the v2 rooms
   * that may hold a copy of it. `hidden` is true while the mark is set, newly or already, so a repeat finishes the room
   * and board steps a failed one left; false for a player with no name or username to hide, or one newer than
   * `reportedAt` (hideNameFields). `marked`: this call set it. Writes only when it marks.
   */
  hideName(owner: string, reportedAt: number): Outcome<{ rooms: string[]; hidden: boolean; marked: boolean }> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return fail(404, "identity_absent");
    const marked = identity.name_hidden !== true;
    if (!hideNameFields(identity, reportedAt)) return ok({ rooms: [], hidden: false, marked: false });
    if (marked) this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    return ok({ marked, hidden: true, rooms: this.listRooms().filter(link => roomLinkVersion(link) === 2).slice(0, MAX_CLEARED_ROOMS).map(link => link.room_id) });
  }
  /** Binding only (operator restore-name): shows a hidden name again. `restored` is false when none was hidden. */
  restoreName(owner: string): Outcome<{ restored: boolean }> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner) return fail(404, "identity_absent");
    if (!restoreNameFields(identity, Date.now())) return ok({ restored: false });
    this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    return ok({ restored: true });
  }
  /**
   * Binding only (operator clear-name): clears the name and the username, locks new ones, and returns the v2 rooms
   * that may hold a copy and the username's key for the index to retire (null for none). The key stays noted, so a
   * repeat after a failed retire retires it again.
   */
  operatorClearDisplayName(owner: string): Outcome<{ rooms: string[]; username: string | null }> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner) return fail(404, "identity_absent");
    const before = { ...identity }, now = Date.now();
    clearDisplayNameFields(identity, now);
    clearUsernameFields(identity);
    judgeName(before, identity, now);
    this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    return ok({ rooms: this.listRooms().filter(link => roomLinkVersion(link) === 2).slice(0, MAX_CLEARED_ROOMS).map(link => link.room_id), username: identity.username_cleared ?? null });
  }
  /**
   * This player's Add. Incoming requests do not count against the friend cap, so strangers' requests never stop a
   * player adding; only a list of friends and sent requests at the cap refuses. `evicted`: the oldest pending incoming
   * request a list at LARGE_FRIEND_CAP links gave up (for the router to clear on its sender's side).
   */
  friendPropose(owner: string, deviceHash: string, peer: string, requestId: string, cap = MAX_FRIENDS): Outcome<{ link: FriendLink; evicted: FriendLink | null }> {
    if (!this.authorize(deviceHash) || this.identity()?.player_id !== owner) return fail(401, "invalid_auth");
    if (!ID_PATTERN.test(peer) || peer === owner || !ID_PATTERN.test(requestId)) return fail(400, "invalid_friend_request");
    const identity = this.identity()!, social = this.social(identity), before = social.links.length;
    social.links = social.links.filter(link => link.accepted || link.created_at + FRIEND_REQUEST_TTL_MS > Date.now());
    const old = social.links.find(x => x.player_id === peer);
    // An existing link answers as it is: only expired requests dropped here are written, and the list's refresh floor stays.
    if (old) { if (social.links.length !== before) this.writeSocial(identity, social, false); return ok({ link: old, evicted: null }); }
    const room = roomForLink(social.links, listCap(cap), false);
    if (room === "full") { noteLimitHit(this.env, owner, this.paidNow, "friends"); return fail(409, "friend_list_full"); }
    const evicted = room.evict;
    if (evicted) social.links = social.links.filter(link => link !== evicted);
    const link: FriendLink = { player_id: peer, request_id: requestId, requested_by: owner, accepted: false, created_at: Date.now() };
    social.links.push(link); this.writeSocial(identity, social); return ok({ link, evicted });
  }
  /**
   * Binding only: router retains the sender's durable proposal across this hop. `consented`: this player chose Add
   * too (the router then accepts at once): it then counts against the friend cap like any friend, and a full list
   * refuses it. A request that is only received needs no friend-cap room; past MAX_INCOMING_REQUESTS (or
   * LARGE_FRIEND_CAP links) it takes the place of the oldest pending incoming request (`evicted`, for the router to
   * clear on its sender's side). A stranger's request leaves the
   * list's refresh floor alone, so it can never make an open Friends page read again; the next read shows it.
   */
  friendReceive(owner: string, peer: string, requestId: string, createdAt: number, consented = false, cap = MAX_FRIENDS): Outcome<{ link: FriendLink; evicted: FriendLink | null }> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return fail(404, "friend_unavailable");
    if (!ID_PATTERN.test(peer) || peer === owner || !ID_PATTERN.test(requestId) || !Number.isSafeInteger(createdAt) || createdAt <= 0) return fail(400, "invalid_friend_request");
    const social = this.social(identity), now = Date.now();
    social.links = social.links.filter(link => link.accepted || link.created_at + FRIEND_REQUEST_TTL_MS > now);
    const old = social.links.find(x => x.player_id === peer);
    if (old) return old.request_id === requestId && old.requested_by === peer ? ok({ link: old, evicted: null }) : fail(409, "friend_request_changed");
    const room = roomForLink(social.links, listCap(cap), !consented);
    if (room === "full") { noteLimitHit(this.env, owner, this.paidNow, "friends"); return fail(409, "friend_list_full"); }
    const evicted = room.evict;
    if (evicted) social.links = social.links.filter(link => link !== evicted);
    const link: FriendLink = { player_id: peer, request_id: requestId, requested_by: peer, accepted: false, created_at: createdAt };
    social.links.push(link); this.writeSocial(identity, social, consented); this.pushFriendsChanged(identity, false); return ok({ link, evicted });
  }
  /** Accepting a request makes a friend, which needs room under the friend cap (friend_list_full when there is none). */
  friendApprove(owner: string, deviceHash: string, peer: string, requestId: string, cap = MAX_FRIENDS): Outcome<FriendLink> {
    if (!this.authorize(deviceHash) || this.identity()?.player_id !== owner) return fail(401, "invalid_auth");
    const identity = this.identity()!, social = this.social(identity), link = social.links.find(x => x.player_id === peer);
    if (!link || link.request_id !== requestId || link.requested_by !== peer || !link.accepted && link.created_at + FRIEND_REQUEST_TTL_MS <= Date.now()) return fail(409, "friend_request_changed");
    // The accepter's own phones read the list early: only an accepted row carries the new friend's name, and the reply has none.
    // A repeat of an acceptance already made writes nothing and leaves the list's refresh floor alone.
    if (link.accepted) return ok(link);
    if (ownLinkCount(social.links) >= listCap(cap)) { noteLimitHit(this.env, owner, this.paidNow, "friends"); return fail(409, "friend_list_full"); }
    link.accepted = true; this.writeSocial(identity, social); this.pushFriendsChanged(identity, true); return ok(link);
  }
  /** Binding only, after the recipient's matching approval is read. */
  friendConfirm(owner: string, peer: string, requestId: string): Outcome<FriendLink> {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return fail(404, "friend_unavailable");
    const social = this.social(identity), link = social.links.find(x => x.player_id === peer);
    if (!link || link.request_id !== requestId || link.requested_by !== owner) return fail(409, "friend_request_changed");
    if (link.accepted) return ok(link);
    link.accepted = true; this.writeSocial(identity, social); this.pushFriendsChanged(identity, true); return ok(link);
  }
  /**
   * Exact-token removal cannot erase a newer request after a lost reply. `changed`: whether a link went. A removal
   * of nothing writes nothing, sends no hint and leaves the list's refresh floor alone, since any player id can be named.
   * `declined`: the link that went was a pending request from `peer` (the router then notes the decline, friend-declines.ts).
   */
  friendForget(owner: string, peer: string, requestId: string, deviceHash?: string): Outcome<{ removed: true; changed: boolean; declined?: true; accepted?: true }> {
    const identity = this.identity();
    if (deviceHash !== undefined && (!this.authorize(deviceHash) || identity?.player_id !== owner)) return fail(401, "invalid_auth");
    if (!identity || identity.player_id !== owner) return ok({ removed: true, changed: false });
    const social = this.social(identity), gone = social.links.find(x => x.player_id === peer && x.request_id === requestId);
    if (!gone) return ok({ removed: true, changed: false });
    social.links = social.links.filter(x => x !== gone);
    this.ctx.storage.sql.exec("DELETE FROM friend_room_subscriptions WHERE host_id=? AND json_extract(data,'$.request_id')=?", peer, requestId);
    this.writeSocial(identity, social);
    // A peer's removal (no device hash) reaches this player's open Friends page.
    if (deviceHash === undefined && identity.state === "active") this.pushFriendsChanged(identity, false);
    return ok({ removed: true, changed: true, ...(!gone.accepted && gone.requested_by === peer ? { declined: true as const } : {}), ...(gone.accepted ? { accepted: true as const } : {}) });
  }
  /** `quiet`: the change is past this hour's shareNews, so the router tells no friend (their next read and the events' own checks still see it). */
  friendShare(owner: string, deviceHash: string, room: SharedFriendRoom | null): Outcome<{ shared_room: SharedFriendRoom | null; quiet?: true }> {
    if (!this.authorize(deviceHash) || this.identity()?.player_id !== owner) return fail(401, "invalid_auth");
    if (room !== null && (!validSharedFriendRoom(room) || !this.listRooms().some(x => x.host && x.room_id === room.room_id && roomLinkVersion(x) === room.api_version))) return fail(404, "room_not_found");
    return this.ctx.storage.transactionSync(() => {
      const identity = this.identity()!, social = this.social(identity), old = social.shared_room;
      const changed = old?.room_id !== room?.room_id || old?.api_version !== room?.api_version;
      // The same room again writes nothing and leaves the list's refresh floor alone.
      if (!changed) return ok({ shared_room: room });
      const row = changed ? this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM friend_room_publication WHERE id=1").toArray()[0] : undefined;
      let publicationState: FriendPublicationState | null = null;
      if (row) {
        try { const parsed: unknown = JSON.parse(row.data); if (!isPublicationState(parsed)) return fail(409, "unsupported_friend_publication"); publicationState = parsed; }
        catch { return fail(409, "unsupported_friend_publication"); }
      }
      social.shared_room = room; this.writeSocial(identity, social);
      if (publicationState?.current) this.ctx.storage.sql.exec("UPDATE friend_room_publication SET data=? WHERE id=1", JSON.stringify({ ...publicationState, current: null }));
      return ok({ shared_room: room, ...(this.shareNews.take(Date.now()) ? {} : { quiet: true as const }) });
    });
  }
  /** Separate from SocialState so its exact persisted validator and API shape stay frozen. */
  friendPublication(owner: string): FriendPublication | null {
    const identity = this.identity(); if (!identity || identity.player_id !== owner || identity.state !== "active") return null;
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM friend_room_publication WHERE id=1").toArray()[0];
    if (!row) return null;
    try {
      const parsed: unknown = JSON.parse(row.data);
      if (!isPublicationState(parsed)) throw new Error("unsupported_friend_publication");
      const social = this.social(identity);
      return parsed.current && social.shared_room?.room_id === parsed.current.room.room_id && social.shared_room.api_version === parsed.current.room.api_version ? parsed.current : null;
    } catch { throw new Error("unsupported_friend_publication"); }
  }
  /**
   * `fresh`: whether friends should hear of it. A republish of the room already published inside the push window
   * (friend-room-events.ts FRIEND_ROOM_PUSH_WINDOW_MS) answers that publication, with no new epoch and no write.
   */
  publishFriendRoom(owner: string, deviceHash: string, publicationId: string, room: SharedFriendRoom): Outcome<{ publication: FriendPublication; fresh: boolean }> {
    if (!this.authorize(deviceHash) || this.identity()?.player_id !== owner) return fail(401, "invalid_auth");
    if (!PUBLICATION_ID_PATTERN.test(publicationId) || !validSharedFriendRoom(room)) return fail(400, "invalid_friend_publication");
    const identity = this.identity()!, social = this.social(identity);
    if (!social.shared_room || social.shared_room.api_version !== room.api_version || social.shared_room.room_id !== room.room_id) return fail(409, "friend_room_not_shared");
    return this.ctx.storage.transactionSync(() => {
      const existingReceipt = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM friend_room_publication_ops WHERE publication_id=?", publicationId).toArray()[0];
      if (existingReceipt) {
        const receipt = checkedFriendPublication(existingReceipt.data);
        if (!receipt || receipt.room.api_version !== room.api_version || receipt.room.room_id !== room.room_id) return fail(409, "friend_publication_changed");
        // A lost reply's retry finishes the fan-out of a publication that was fresh when made; any other repeat reaches nobody again.
        const current = this.friendPublication(owner);
        return ok({ publication: receipt, fresh: current?.publication_epoch === receipt.publication_epoch && Date.now() - receipt.published_at < PUBLICATION_RETRY_MS && this.withinPublicationCap(receipt.published_at) });
      }
      const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM friend_room_publication WHERE id=1").toArray()[0];
      let state = { schema_version: 1 as const, epoch_counter: 0, current: null as FriendPublication | null };
      if (row) {
        try { const parsed: unknown = JSON.parse(row.data); if (!isPublicationState(parsed)) return fail(409, "unsupported_friend_publication"); state = parsed; }
        catch { return fail(409, "unsupported_friend_publication"); }
      }
      const current = state.current;
      if (current && current.room.room_id === room.room_id && current.room.api_version === room.api_version && Date.now() - current.published_at < FRIEND_ROOM_PUSH_WINDOW_MS) return ok({ publication: current, fresh: false });
      if (state.epoch_counter >= Number.MAX_SAFE_INTEGER) return fail(409, "friend_publication_epoch_exhausted");
      const publication: FriendPublication = { schema_version: 1, publication_epoch: state.epoch_counter + 1, publication_id: publicationId, room, published_at: Date.now() };
      state = { schema_version: 1, epoch_counter: publication.publication_epoch, current: publication };
      this.ctx.storage.sql.exec("INSERT OR REPLACE INTO friend_room_publication VALUES (1,?)", JSON.stringify(state));
      this.ctx.storage.sql.exec("INSERT INTO friend_room_publication_ops VALUES (?,?)", publicationId, JSON.stringify(publication));
      this.ctx.storage.sql.exec("DELETE FROM friend_room_publication_ops WHERE publication_id IN (SELECT publication_id FROM friend_room_publication_ops ORDER BY json_extract(data,'$.published_at') DESC LIMIT -1 OFFSET ?)", MAX_PUBLICATION_RECEIPTS);
      return ok({ publication, fresh: this.withinPublicationCap(publication.published_at) });
    });
  }
  /** Whether a publication made at `at` was within MAX_FRESH_PUBLICATIONS_PER_HOUR (the receipts in the hour up to it); past it, friends see the room on their list but get no new event. */
  private withinPublicationCap(at: number): boolean {
    return this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM friend_room_publication_ops WHERE json_extract(data,'$.published_at')>? AND json_extract(data,'$.published_at')<=?", at - 3_600_000, at).one().n <= MAX_FRESH_PUBLICATIONS_PER_HOUR;
  }
  /** Shared-room changes whose hints and revokes reach friends: MAX_FRESH_PUBLICATIONS_PER_HOUR an hour; later ones change only this list (memory only). */
  private readonly shareNews = new MemoryBudget(MAX_FRESH_PUBLICATIONS_PER_HOUR, 3_600_000);
  friendSubscription(owner: string, host: string): FriendSubscription | null {
    const identity = this.identity(); if (!identity || identity.player_id !== owner || identity.state !== "active") return null;
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM friend_room_subscriptions WHERE host_id=?", host).toArray()[0];
    if (!row) return null;
    const subscription = checkedFriendSubscription(row.data); if (!subscription) throw new Error("unsupported_friend_subscription");
    return subscription;
  }
  friendSubscriptions(owner: string): Array<{ player_id: string; request_id: string; enabled: boolean }> {
    const identity = this.identity(); if (!identity || identity.player_id !== owner || identity.state !== "active") return [];
    return this.ctx.storage.sql.exec<{ host_id: string; data: string }>("SELECT host_id,data FROM friend_room_subscriptions ORDER BY host_id LIMIT 21").toArray().flatMap(row => {
      const sub = checkedFriendSubscription(row.data); if (!sub) throw new Error("unsupported_friend_subscription");
      return [{ player_id: row.host_id, request_id: sub.request_id, enabled: sub.enabled }];
    });
  }
  /** `changed`: whether anything was written; the same choice again writes nothing. */
  setFriendSubscription(owner: string, host: string, requestId: string, enabled: boolean): Outcome<{ subscribed: boolean; changed: boolean }> {
    const identity = this.identity(); if (!identity || identity.player_id !== owner || identity.state !== "active") return fail(404, "friend_unavailable");
    if (!ID_PATTERN.test(host) || !ID_PATTERN.test(requestId) || typeof enabled !== "boolean") return fail(400, "invalid_friend_notification");
    return this.ctx.storage.transactionSync(() => {
      const old = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM friend_room_subscriptions WHERE host_id=?", host).toArray()[0];
      const current = old ? checkedFriendSubscription(old.data) : null, held = current?.enabled === true && current.request_id === requestId;
      if (!old && enabled && this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM friend_room_subscriptions").one().n >= MAX_FRIEND_SUBSCRIPTIONS) return fail(409, "friend_subscription_limit");
      if (enabled && held) return ok({ subscribed: true, changed: false });
      if (enabled) this.ctx.storage.sql.exec("INSERT OR REPLACE INTO friend_room_subscriptions VALUES (?,?)", host, JSON.stringify({ schema_version: 1, request_id: requestId, enabled, updated_at: Date.now() } satisfies FriendSubscription));
      else if (current?.request_id === requestId) this.ctx.storage.sql.exec("DELETE FROM friend_room_subscriptions WHERE host_id=? AND json_extract(data,'$.request_id')=?", host, requestId);
      else return ok({ subscribed: false, changed: false });
      return ok({ subscribed: enabled, changed: true });
    });
  }
  /** Called only by the recipient-keyed event DO after the in-app row is durable. */
  async deliverFriendRoomNotification(event: FriendRoomEvent): Promise<FriendRoomDelivery> {
    const identity = this.identity(); if (!identity || identity.state !== "active" || identity.player_id !== event.recipient_id) return { status: "cancelled" };
    const hostPlayer = this.env.PLAYERS.getByName(event.host_id);
    const [recipientEdge, hostEdge, publication, subscription, pending] = await Promise.all([this.friendEdge(event.recipient_id, event.host_id), hostPlayer.friendEdge(event.host_id, event.recipient_id),
      hostPlayer.friendPublication(event.host_id), this.friendSubscription(event.recipient_id, event.host_id), this.env.FRIEND_ROOM_EVENTS.getByName(event.recipient_id).isPending(event.recipient_id, event.event_id)]);
    if (!recipientEdge || !hostEdge || !recipientEdge.link.accepted || !hostEdge.link.accepted || recipientEdge.link.request_id !== event.request_id || hostEdge.link.request_id !== event.request_id ||
      !subscription?.enabled || subscription.request_id !== event.request_id || !pending || !publication || publication.publication_epoch !== event.publication_epoch || publication.room.room_id !== event.room.room_id || publication.room.api_version !== event.room.api_version ||
      await interactionBlocked(this.env, event.recipient_id, event.host_id)) return { status: "cancelled" };
    const available = await roomStub(this.env, event.room.api_version, event.room.room_id).friendInvite(event.host_id, event.recipient_id);
    if (!available.ok) return { status: "cancelled" };
    // Only a phone whose registration came from a client that reads hosting
    // events (0.6.1+) gets the push; an older one could never acknowledge it.
    // No device or age rule here: a row past REGISTRATION_TTL_MS is chosen and then cancelled by its current check.
    const gated = FRIEND_EVENTS_CLIENT_GATE(this.env);
    const registrations = pushPhones(this.ctx.storage, this.env, "friend_room_available", { optIn: "all", include: data => !gated || data.friend_events === 2 });
    if (registrations === null) return { status: "retry" };
    if (!registrations.length || !notificationsConfigured(this.env)) return { status: "done" };
    const outcomes = await sendToPhones(this.ctx.storage, this.notificationSender, registrations, this.pushMemory, {
      family: "friend", hint: makeFriendRoomHint(event.host_id, event.room, event.publication_epoch, event.event_id), authorized: hash => this.authorize(hash),
      stillCurrent: phone => Date.now() - phone.registration.updated_at < REGISTRATION_TTL_MS,
      confirm: async current => {
        if (!current()) return false;
        const recipientEdge = this.friendEdge(event.recipient_id, event.host_id), hostPlayer = this.env.PLAYERS.getByName(event.host_id);
        const [hostEdge, publication, subscription, pending] = await Promise.all([hostPlayer.friendEdge(event.host_id, event.recipient_id), hostPlayer.friendPublication(event.host_id), this.friendSubscription(event.recipient_id, event.host_id), this.env.FRIEND_ROOM_EVENTS.getByName(event.recipient_id).isPending(event.recipient_id, event.event_id)]);
        if (!recipientEdge || !hostEdge || !recipientEdge.link.accepted || !hostEdge.link.accepted || recipientEdge.link.request_id !== event.request_id || hostEdge.link.request_id !== event.request_id ||
          !subscription?.enabled || subscription.request_id !== event.request_id || !pending || !publication || publication.publication_epoch !== event.publication_epoch || publication.room.room_id !== event.room.room_id || publication.room.api_version !== event.room.api_version) return false;
        if (await interactionBlocked(this.env, event.recipient_id, event.host_id) || !current()) return false;
        const room = await roomStub(this.env, event.room.api_version, event.room.room_id).friendInvite(event.host_id, event.recipient_id);
        return room.ok && current();
      }
    });
    if (outcomes.some(value => value.status === "retry" || value.status === "unconfigured")) return { status: "retry", retry_after_ms: Math.max(0, ...outcomes.map(value => value.retry_after_ms ?? 0)) };
    if (outcomes.length > 0 && outcomes.every(value => value.status === "cancelled")) return { status: "cancelled" };
    return { status: "done" };
  }
  /** Friends this player's socket was last told about, and the lease end it was told (memory only; a lost entry only repeats a hint). */
  private readonly onlinePushed = new Map<string, number>();
  /**
   * `peer`'s list read just looked at this player's presence and `peer` has a live lease. If this player has a socket open
   * (their Friends page is up) it is told once per lease, in this same call: no request, no row, no timer. Runs the friend
   * hint's own checks (accepted link, blocks, memo first) on this player's side; nothing reaches a socket a list read would not show.
   */
  private announceReader(identity: Identity, peer: string, requestId: string, leaseEnd: number): void {
    const now = Date.now(), seconds = Math.min(90, Math.ceil((leaseEnd - now) / 1000));
    if (seconds < 1 || (this.onlinePushed.get(peer) ?? 0) > now) return;
    if (!liveSockets(this.ctx, identity.device_hash).length) return;
    this.onlinePushed.delete(peer);
    if (this.onlinePushed.size >= MAX_FRIENDS) this.onlinePushed.delete(this.onlinePushed.keys().next().value!);
    this.onlinePushed.set(peer, now + seconds * 1000);
    this.ctx.waitUntil(this.liveHint(identity.player_id, { kind: "presence", from: peer, request_id: requestId, seconds }).catch(() => false));
  }
  /** Lease rows added or removed lately (presence.ts PRESENCE_CHANGES_PER_MINUTE); memory only. */
  private readonly presenceChanges = presenceChangeBudget();
  /**
   * POST /v1/presence. Writes only when the lease changes: a heartbeat for a lease with more than half its time left
   * answers without writing, and new sessions and offlines past PRESENCE_CHANGES_PER_MINUTE answer the same way.
   */
  async updatePresence(owner: string, deviceHash: string, session: string, online: boolean, platformRefusal: string | null = null): Promise<Outcome<PresencePolicy>> {
    if (!PRESENCE_SESSION.test(session) || typeof online !== "boolean") return fail(400, "invalid_presence_request");
    return this.ctx.storage.transaction(async () => {
      const alarm = await this.ctx.storage.getAlarm();
      const identity = this.authorized(deviceHash);
      if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
      // The platform account rule (platform-gate.ts), checked here because this call is the heartbeat's only identity read.
      if (platformRefusal && (platformRefusal === CLIENT_UPDATE_REQUIRED || identity.platform_linked !== true)) return fail(403, platformRefusal);
      if (!presenceAlarmOwned(this.ctx.storage, alarm, false, identity)) return fail(503, "presence_unavailable");
      prunePresence(this.ctx.storage);
      const now = Date.now();
      const lease = this.ctx.storage.sql.exec<{ device_hash: string; expires_at: number }>("SELECT device_hash,expires_at FROM presence_leases WHERE session_id=?", session).toArray()[0];
      if (online) {
        if (lease && lease.device_hash === deviceHash && lease.expires_at - now > PRESENCE_EXTEND_WITHIN_MS) return ok(presencePolicy());
        if (!lease && this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM presence_leases").one().n >= MAX_PRESENCE_SESSIONS) return fail(409, "presence_session_limit");
        if (!lease && !this.presenceChanges.take(now)) return ok(presencePolicy());
        this.ctx.storage.sql.exec("INSERT OR REPLACE INTO presence_leases VALUES (?,?,?)", session, deviceHash, now + PRESENCE_TTL_MS);
      } else {
        if (!lease || !this.presenceChanges.take(now)) return ok(presencePolicy());
        this.ctx.storage.sql.exec("DELETE FROM presence_leases WHERE session_id=?", session);
      }
      await this.scheduleAlarm();
      return ok(presencePolicy());
    });
  }
  /** Binding only: never expose a per-player presence lookup over HTTP. */
  presenceExpiry(owner: string): number {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return 0;
    return this.presenceExpiryForIdentity(identity);
  }
  /** Reuse only an owner-validated active identity within the same synchronous call. */
  private presenceExpiryForIdentity(identity: Identity): number {
    prunePresence(this.ctx.storage);
    return this.ctx.storage.sql.exec<{ expires_at: number | null }>("SELECT MAX(expires_at) AS expires_at FROM presence_leases WHERE device_hash=?", identity.device_hash).one().expires_at ?? 0;
  }
  /**
   * The one alarm: an identity deletion's batches while one runs; otherwise presence lease pruning and, once its wake
   * has come, the monthly grant (pollen/grant-alarm.ts; its provider calls run outside any transaction), then the next
   * wake for both. The push for what the grant paid goes last, after the alarm is set again.
   */
  async alarm(): Promise<void> {
    if (roomErasurePending(this.ctx.storage)) return this.continueRoomErasure();
    const owner = this.grantWakeOwner();
    // Set first, so while the settle waits on RevenueCat the alarm matches its marker (presence and the other owned
    // checks keep working) and a settle cut short still wakes again; a due wake moves to its backoff time.
    await this.resetAlarm();
    if (owner === null) return;
    const paid: { key: string; amount: number }[] = [];
    await this.settleGrant(owner, "none", lines => paid.push(...lines));
    // A deletion that began during the settle took the alarm over.
    if (roomErasurePending(this.ctx.storage)) return;
    await this.resetAlarm();
    if (paid.length) await this.pushPollen(paid);
  }
  /** Binding-only host lookup; the logical owner and active identity must match. */
  storedTesterGrant(owner: string): TesterGrant | null {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active" || !Object.hasOwn(identity, "tester_grant")) return null;
    if (!validTesterGrant(identity.tester_grant)) throw new Error("unsupported_tester_grant");
    return { ...identity.tester_grant };
  }
  /** The last verified Full Journey check (entitlement.ts EntitlementMemo); memory only, never stored. */
  private entitlementMemo: EntitlementMemo | null = null;
  /**
   * Binding only, for the Full Journey check (entitlement.ts): the stored tester grant and the tester switch,
   * from one identity read, so the check makes no more Player calls than before, and the memo of a recent check
   * that found Full Journey while it is still fresh (entitlementFresh).
   */
  storedAccess(owner: string): { grant: TesterGrant | null; full_journey_off: boolean; memo?: EntitlementMemo } {
    const grant = this.storedTesterGrant(owner);
    const identity = this.identity();
    const active = !!identity && identity.player_id === owner && identity.state === "active";
    const memo = active && this.entitlementMemo && entitlementFresh(this.entitlementMemo, Date.now()) ? { memo: this.entitlementMemo } : {};
    return { grant, full_journey_off: active && identity.full_journey_off === true, ...memo };
  }
  /** Binding only (entitlement.ts): remembers a verified check, or forgets the memo with null. Writes nothing. */
  noteEntitlement(owner: string, memo: EntitlementMemo | null): void {
    const identity = this.identity();
    this.entitlementMemo = memo && identity?.player_id === owner && identity.state === "active" ? memo : null;
  }
  /**
   * Binding only, after the route checked the player is a tester (tester-switches.ts): sets the switch in one
   * synchronous identity write, only on a change, and answers where it now stands. Setting it twice is harmless.
   */
  setFullJourneyOff(owner: string, deviceHash: string, off: boolean): Outcome<{ full_journey_off: boolean }> {
    if (!this.authorize(deviceHash) || this.identity()?.player_id !== owner) return fail(401, "invalid_auth");
    const identity = this.identity()!;
    if ((identity.full_journey_off === true) !== off) {
      if (off) identity.full_journey_off = true; else delete identity.full_journey_off;
      this.entitlementMemo = null;
      this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    }
    return ok({ full_journey_off: off });
  }
  /**
   * GET and PUT /v1/profile/photos: the Settings switch for sharing photos, off by default (an older phone never sets it, so it counts as
   * off). `on` undefined reads it. One identity write, only on a change. A photo is sent and shown only when both room members have it on.
   */
  photosSetting(owner: string, deviceHash: string, on?: boolean): Outcome<{ schema_version: 1; on: boolean }> {
    const identity = this.authorized(deviceHash);
    if (!identity || identity.player_id !== owner) return fail(401, "invalid_auth");
    if (on !== undefined && (identity.photos === true) !== on) {
      if (on) identity.photos = true; else delete identity.photos;
      this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    }
    return ok({ schema_version: 1, on: identity.photos === true });
  }
  /** Binding only (v2/photo-gate.ts): whether `peer` is an accepted friend of this player, and whether this player has Photos on. */
  photoConsent(owner: string, peer: string): { friend: boolean; on: boolean } {
    const identity = this.identity();
    if (!identity || identity.player_id !== owner || identity.state !== "active") return { friend: false, on: false };
    return { friend: this.social(identity).links.some(link => link.player_id === peer && link.accepted), on: identity.photos === true };
  }
  registerNotifications(deviceHash: string, token: string, epoch: string, friendEvents = false, ios: IosRegistration | null = null, friendAlerts = false): Outcome<{ registered: true; binding_epoch: string }> {
    if (!this.authorize(deviceHash)) return fail(401, "invalid_auth");
    if (!validNotificationToken(token) || !BINDING_PATTERN.test(epoch)) return fail(400, "invalid_notification_registration");
    if (!notificationsConfigured(this.env)) return fail(503, "notifications_unavailable");
    const now = Date.now();
    return this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("DELETE FROM notification_registrations WHERE json_extract(data,'$.device_hash')!=? OR json_extract(data,'$.updated_at')<? OR (json_extract(data,'$.token')=? AND binding_epoch!=?)", deviceHash, now - REGISTRATION_TTL_MS, token, epoch);
      const old = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM notification_registrations WHERE binding_epoch=?", epoch).toArray();
      if (!old.length && this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM notification_registrations").one().n >= MAX_REGISTRATIONS) return fail(409, "notification_registration_limit");
      const fields = { token, device_hash: deviceHash, ...(friendEvents ? { friend_events: 2 } : {}), ...(friendAlerts ? { friend_alerts: 1 } : {}), ...(ios ? { platform: ios.platform, categories: ios.categories } : {}) };
      // The phone registers on every cold start: the same registration writes again only to refresh its age once a day.
      const held = old.length ? JSON.parse(old[0].data) as Record<string, unknown> : null;
      const same = held !== null && typeof held.updated_at === "number" && now - held.updated_at < REGISTRATION_REFRESH_MS &&
        Object.keys(held).length === Object.keys(fields).length + 1 && Object.entries(fields).every(([key, value]) => JSON.stringify(held[key]) === JSON.stringify(value));
      if (!same) this.ctx.storage.sql.exec("INSERT OR REPLACE INTO notification_registrations VALUES (?,?)", epoch, JSON.stringify({ ...fields, updated_at: now }));
      pruneNotificationCategories(this.ctx.storage);
      return ok({ registered: true, binding_epoch: epoch });
    });
  }
  unregisterNotifications(deviceHash: string, epoch: string): Outcome<{ unregistered: true }> {
    if (!this.authorize(deviceHash)) return fail(401, "invalid_auth");
    if (!BINDING_PATTERN.test(epoch)) return fail(400, "invalid_notification_registration");
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("DELETE FROM notification_registrations WHERE binding_epoch=?", epoch);
      pruneNotificationCategories(this.ctx.storage);
    });
    return ok({ unregistered: true });
  }
  /** Optional push categories for one current registration. Only redo requests exist; a row is kept only while on. */
  setNotificationCategories(deviceHash: string, epoch: string, redoRequests: boolean): Outcome<{ schema_version: 1; binding_epoch: string; redo_requests: boolean }> {
    if (!this.authorize(deviceHash)) return fail(401, "invalid_auth");
    if (!BINDING_PATTERN.test(epoch) || typeof redoRequests !== "boolean") return fail(400, "invalid_notification_categories");
    if (redoRequests && !notificationsConfigured(this.env)) return fail(503, "notifications_unavailable");
    const now = Date.now();
    return this.ctx.storage.transactionSync(() => {
      const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM notification_registrations WHERE binding_epoch=?", epoch).toArray()[0];
      const registration = row ? JSON.parse(row.data) as { device_hash: string; updated_at: number } : null;
      if (!registration || registration.device_hash !== deviceHash || now - registration.updated_at >= REGISTRATION_TTL_MS) return fail(404, "notification_registration_missing");
      pruneNotificationCategories(this.ctx.storage);
      // Writes only on a change: the phone repeats its choice on every cold start.
      const held = this.ctx.storage.sql.exec("SELECT 1 FROM notification_categories WHERE binding_epoch=?", epoch).toArray().length > 0;
      if (redoRequests && !held) this.ctx.storage.sql.exec("INSERT OR REPLACE INTO notification_categories VALUES (?,?)", epoch, JSON.stringify({ schema_version: 1, redo_requests: true, updated_at: now }));
      else if (!redoRequests && held) this.ctx.storage.sql.exec("DELETE FROM notification_categories WHERE binding_epoch=?", epoch);
      return ok({ schema_version: 1 as const, binding_epoch: epoch, redo_requests: redoRequests });
    });
  }
  /** Binding only. The router never accepts caller-authored notification events. */
  async deliverTurnNotification(hint: RoomHint): Promise<DeliveryResult> {
    if (!validRoomHint(hint)) return { delivered: true };
    // Every redo push (a request and its answers) rides the redo opt in.
    const redo = hint.kind !== "turn_ready";
    const identity = this.identity(); if (!identity || identity.state !== "active") return { delivered: true };
    const link = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms WHERE room_id=?", hint.room_id).toArray()[0];
    if (!link || roomLinkVersion(JSON.parse(link.data)) !== (hint.room_family === "legacy" ? 1 : 2)) return { delivered: true };
    this.ctx.storage.sql.exec("DELETE FROM notification_registrations WHERE json_extract(data,'$.device_hash')!=? OR json_extract(data,'$.updated_at')<?", identity.device_hash, Date.now() - REGISTRATION_TTL_MS);
    pruneNotificationCategories(this.ctx.storage);
    // Redo requests go only to registrations that opted in; older clients never do.
    // No further rule: the erase above already left only this device's rows within REGISTRATION_TTL_MS.
    const phones = pushPhones(this.ctx.storage, this.env, hint.kind, { optIn: redo ? "redo" : "all", include: () => true });
    if (phones === null) return { delivered: false };
    const outcomes = await sendToPhones(this.ctx.storage, this.notificationSender, phones, this.pushMemory, {
      family: "room", hint, authorized: hash => this.authorize(hash),
      stillCurrent: phone => this.ctx.storage.sql.exec("SELECT room_id FROM rooms WHERE room_id=?", hint.room_id).toArray().length === 1 &&
        (!redo || this.ctx.storage.sql.exec("SELECT binding_epoch FROM notification_categories WHERE binding_epoch=?", phone.binding_epoch).toArray().length === 1),
      confirm: async current => {
        if (!current()) return false;
        // Another member may have deleted the room while our OAuth request ran;
        // their partner's stale room link is not sufficient membership authority.
        // A Relay room answers in one call: still due, a member, and its pair gate with this player's safety token.
        if (hint.room_family !== "legacy") return await this.env.ROOMS_V2.getByName(hint.room_id).notificationConfirm(identity.player_id, hint, this.carriedSafetyToken()) && current();
        const pending = await this.env.ROOMS.getByName(hint.room_id).notificationEligible(identity.player_id, hint);
        if (!pending || !current()) return false;
        const members = await this.env.ROOMS.getByName(hint.room_id).safetyMembers(identity.player_id);
        return members.ok && !await interactionBlocked(this.env, members.value.host_id, members.value.guest_id) && current();
      }
    });
    return { delivered: outcomes.every(value => value.status === "sent" || value.status === "invalid_token" || value.status === "rejected" || value.status === "cancelled"), retry_after_ms: Math.max(0, ...outcomes.map(value => value.retry_after_ms ?? 0)) };
  }
  /**
   * Binding only (queue/routes.ts, once per matched player, right after the match finished): the "Match found!" push to this
   * player's own phones of the current device, registered in the last REGISTRATION_TTL_MS. It rides the main notification
   * setting like the turn push (an iOS row needs "turns"; the Android app checks its own switch). Best effort: one try
   * per phone, no row written, never retried; a repeat of the same match is dropped by the finished-push memory.
   */
  async deliverMatchNotification(owner: string, hint: MatchHint): Promise<void> {
    if (!validMatchHint(hint) || !notificationsConfigured(this.env)) return;
    const identity = this.identity(); if (!identity || identity.state !== "active" || identity.player_id !== owner) return;
    const now = Date.now();
    const phones = pushPhones(this.ctx.storage, this.env, hint.kind, { optIn: "all", include: data => data.device_hash === identity.device_hash && now - data.updated_at < REGISTRATION_TTL_MS });
    if (!phones?.length) return;
    await sendToPhones(this.ctx.storage, this.notificationSender, phones, this.pushMemory, { family: "match", hint, authorized: hash => this.authorize(hash) });
  }
  /**
   * Binding only (public-match-rules.ts tellPartner, once, on the request that ended the match): a public match partner's leave
   * pushed to this player's own phones of the current device, as deliverMatchNotification sends the found-match one: "Your
   * teammate gave up this duel." for a duel, "Your match left this room." for a queue room. The main notification setting,
   * best effort, one try per phone, never retried; the event is the duel or room, so a retry is dropped by the finished-push memory.
   */
  async deliverPartnerLeftNotification(owner: string, hint: GaveUpHint | MatchLeftHint): Promise<void> {
    if (!(validGaveUpHint(hint) || validMatchLeftHint(hint)) || !notificationsConfigured(this.env)) return;
    const identity = this.identity(); if (!identity || identity.state !== "active" || identity.player_id !== owner) return;
    const now = Date.now();
    const phones = pushPhones(this.ctx.storage, this.env, hint.kind, { optIn: "all", include: data => data.device_hash === identity.device_hash && now - data.updated_at < REGISTRATION_TTL_MS });
    if (!phones?.length) return;
    await sendToPhones(this.ctx.storage, this.notificationSender, phones, this.pushMemory, { family: hint.kind === "duel_partner_gave_up" ? "gaveup" : "left", hint, authorized: hash => this.authorize(hash) });
  }
  /**
   * Binding only (friends-routes.ts, duels/routes.ts, duels/news.ts, once per event): a friend request, its acceptance, a duel
   * team invite or a duel result pushed to this player's own phones of the current device, as deliverMatchNotification sends a found
   * match: best effort, one try per phone, never retried. Only a registration that opted into these (`friend_alerts`, sent by an
   * app whose player said yes to them) gets one: an older app, and any registration without it, keeps to turns. A repeat of the
   * same event is dropped by the finished-push memory; a burst of one kind is held by takeSocialPush (social-push.ts), so a flood
   * of requests never floods a phone. Whoever blocked the sender never gets here: every caller checks blocks first.
   */
  async deliverSocialNotification(owner: string, hint: SocialHint): Promise<void> {
    if (!validSocialHint(hint) || !notificationsConfigured(this.env)) return;
    const identity = this.identity(); if (!identity || identity.state !== "active" || identity.player_id !== owner) return;
    const now = Date.now();
    const phones = pushPhones(this.ctx.storage, this.env, hint.kind, { optIn: "all", include: data => data.friend_alerts === 1 && data.device_hash === identity.device_hash && now - data.updated_at < REGISTRATION_TTL_MS });
    if (!phones?.length || phones.every(phone => this.pushMemory.finished(`social:${hint.event_id}:${phone.binding_epoch}:${phone.registration.token}`))) return;
    if (!takeSocialPush(this.ctx.storage, hint.kind, now)) return;
    await sendToPhones(this.ctx.storage, this.notificationSender, phones, this.pushMemory, { family: "social", hint, authorized: hash => this.authorize(hash) });
  }
  recover(recoveryHash: string, nextDeviceHash: string, nextRecoveryHash: string, requestHash: string): Outcome<{ player_id: string; recovered: true }> {
    const identity = this.identity();
    if (!identity || identity.state !== "active") return fail(401, "invalid_recovery");
    const receipt = identity.recovery_receipt;
    if (receipt && equalHash(receipt.previous_recovery_hash, recoveryHash)) {
      // The client secured the proposed secrets before its first request. A lost
      // acknowledgement may be retried, but a different proposal cannot reuse
      // the consumed recovery code. Only the current rotation has a receipt.
      if (!equalHash(receipt.request_hash, requestHash) || !equalHash(identity.device_hash, nextDeviceHash) || !equalHash(identity.recovery_hash, nextRecoveryHash)) return fail(409, "recovery_request_mismatch");
      return ok({ player_id: identity.player_id, recovered: true });
    }
    if (!equalHash(identity.recovery_hash, recoveryHash)) return fail(401, "invalid_recovery");
    if (equalHash(nextDeviceHash, nextRecoveryHash) || equalHash(nextDeviceHash, identity.device_hash) || equalHash(nextRecoveryHash, identity.device_hash) || equalHash(nextDeviceHash, recoveryHash) || equalHash(nextRecoveryHash, recoveryHash)) return fail(400, "invalid_rotation");
    identity.device_hash = nextDeviceHash; identity.recovery_hash = nextRecoveryHash;
    if (identity.social) { identity.social.shared_room = null; identity.social.next_refresh_at = 0; } this.friendsRefreshAt = 0;
    identity.recovery_receipt = { previous_recovery_hash: recoveryHash, request_hash: requestHash };
    // One SQLite write atomically commits both credential hashes and the receipt.
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
      clearRegistrations(this.ctx.storage);
      clearPresence(this.ctx.storage);
    });
    closeLiveSockets(this.ctx);
    return ok({ player_id: identity.player_id, recovered: true });
  }
  /**
   * Binding only: a verified platform games link (platform-routes.ts) stands in for the recovery code.
   * Same rotation and receipt as recover(): the device proposed both next secrets, and a lost reply
   * may be retried with the same proposal, which answers the same without rotating again.
   */
  restoreLinked(nextDeviceHash: string, nextRecoveryHash: string, requestHash: string): Outcome<{ player_id: string; restored: true }> {
    const identity = this.identity();
    if (!identity) return fail(404, "identity_absent");
    if (identity.state !== "active") return fail(404, "platform_link_not_found");
    const receipt = identity.recovery_receipt;
    if (receipt && equalHash(receipt.request_hash, requestHash) && equalHash(identity.device_hash, nextDeviceHash) && equalHash(identity.recovery_hash, nextRecoveryHash)) return ok({ player_id: identity.player_id, restored: true });
    if (equalHash(nextDeviceHash, nextRecoveryHash) || equalHash(nextDeviceHash, identity.device_hash) || equalHash(nextRecoveryHash, identity.device_hash) || equalHash(nextDeviceHash, identity.recovery_hash) || equalHash(nextRecoveryHash, identity.recovery_hash)) return fail(400, "invalid_rotation");
    const previous = identity.recovery_hash;
    identity.device_hash = nextDeviceHash; identity.recovery_hash = nextRecoveryHash;
    if (identity.social) { identity.social.shared_room = null; identity.social.next_refresh_at = 0; } this.friendsRefreshAt = 0;
    identity.recovery_receipt = { previous_recovery_hash: previous, request_hash: requestHash };
    // Restored through its platform account, so that account opens it (platform-gate.ts).
    identity.platform_linked = true;
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
      clearRegistrations(this.ctx.storage);
      clearPresence(this.ctx.storage);
    });
    closeLiveSockets(this.ctx);
    return ok({ player_id: identity.player_id, restored: true });
  }
  reserveRoom(key: string, link: RoomLink, settled: readonly string[] = []): Outcome<RoomLink> {
    if (this.identity()?.state !== "active") return fail(401, "identity_unavailable");
    if (!validRoomLink(link)) return fail(400, "invalid_room_link");
    const old = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM creations WHERE request_key=?", key).toArray()[0];
    if (old) {
      const data: unknown = JSON.parse(old.data);
      const intent = readCreation(data);
      if (intent && !validRoomLink(data)) return fail(409, "idempotency_version_mismatch");
      if (!validRoomLink(data)) return fail(409, "unsupported_creation_intent");
      const previous = data;
      return roomLinkVersion(previous) === roomLinkVersion(link) ? ok(previous) : fail(409, "idempotency_version_mismatch");
    }
    const existing = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms WHERE room_id=?", link.room_id).toArray()[0];
    if (existing && roomLinkVersion(JSON.parse(existing.data) as RoomLink) !== roomLinkVersion(link)) return fail(409, "room_version_conflict");
    if (this.roomsFull(settled)) return fail(409, "room_limit_reached");
    try { this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("INSERT INTO creations VALUES (?,?)", key, JSON.stringify(link));
      this.ctx.storage.sql.exec("INSERT OR IGNORE INTO rooms VALUES (?,?)", link.room_id, JSON.stringify(link));
      pruneCreationHistory(this.ctx.storage);
    }); } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
    return ok(link);
  }
  /** Read a retained creation before checking access for a genuinely new room. */
  chapterCreation(key: string, chapter: ChapterKey, simulationVersion?: number): Outcome<ChapterCreation | null> {
    if (this.identity()?.state !== "active") return fail(401, "identity_unavailable");
    const old = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM creations WHERE request_key=?", key).toArray()[0];
    if (old) {
      const data: unknown = JSON.parse(old.data), previous = readCreation(data);
      if (!previous) return validRoomLink(data) ? fail(409, "idempotency_version_mismatch") : fail(409, "unsupported_creation_intent");
      if (!sameChapter(previous.chapter, chapter)) return fail(409, "idempotency_chapter_mismatch");
      return previous.simulation_version === simulationVersion ? ok(previous) : fail(409, "idempotency_simulation_mismatch");
    }
    return ok(null);
  }
  reserveChapterRoom(key: string, link: RoomLink, chapter: ChapterKey, simulationVersion?: number, settled: readonly string[] = []): Outcome<ChapterCreation> {
    if (this.identity()?.state !== "active") return fail(401, "identity_unavailable");
    const proposed: ChapterCreation = { creation_schema: 1, link, chapter, ...(simulationVersion === undefined ? {} : { simulation_version: simulationVersion }) };
    if (!validChapterCreation(proposed)) return fail(400, "invalid_chapter_creation");
    const previous = this.chapterCreation(key, chapter, simulationVersion);
    if (!previous.ok) return previous;
    if (previous.value) return ok(previous.value);
    const existing = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms WHERE room_id=?", link.room_id).toArray()[0];
    if (existing && roomLinkVersion(JSON.parse(existing.data) as RoomLink) !== 2) return fail(409, "room_version_conflict");
    if (this.roomsFull(settled)) return fail(409, "room_limit_reached");
    try { this.ctx.storage.transactionSync(() => {
      // Persist the complete variable creation intent and ordinary room link in
      // the same transaction before the router initializes the other object.
      this.ctx.storage.sql.exec("INSERT INTO creations VALUES (?,?)", key, JSON.stringify(proposed));
      this.ctx.storage.sql.exec("INSERT OR IGNORE INTO rooms VALUES (?,?)", link.room_id, JSON.stringify(link));
      pruneCreationHistory(this.ctx.storage);
    }); } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
    return ok(proposed);
  }
  addRoom(link: RoomLink, settled: readonly string[] = []): Outcome<RoomLink> {
    if (this.identity()?.state !== "active") return fail(401, "identity_unavailable");
    if (!validRoomLink(link)) return fail(400, "invalid_room_link");
    const existing = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms WHERE room_id=?", link.room_id).toArray()[0];
    if (existing && roomLinkVersion(JSON.parse(existing.data) as RoomLink) !== roomLinkVersion(link)) return fail(409, "room_version_conflict");
    if (!existing && this.roomsFull(settled)) return fail(409, "room_limit_reached");
    this.ctx.storage.sql.exec("INSERT OR IGNORE INTO rooms VALUES (?,?)", link.room_id, JSON.stringify(link));
    return ok(link);
  }
  /**
   * `settled` comes from the router's reserveWithinRoomLimit (room-limit.ts).
   * Rows the room index holds as finished, closed or unavailable are settled
   * too, and the bound may rise (roomLinkBound).
   */
  private roomsFull(settled: readonly string[]): boolean {
    const linked = this.ctx.storage.sql.exec<{ room_id: string }>("SELECT room_id FROM rooms").toArray().map(row => row.room_id);
    const index = roomIndexCount(this.ctx.storage);
    return roomLimitReached(linked, [...settled, ...index.settled], roomLinkBound(index.unindexed === 0));
  }
  listRooms(): RoomLink[] {
    return this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms ORDER BY rowid DESC").toArray().map(row => JSON.parse(row.data) as RoomLink);
  }
  removeRoom(roomId: string, expectedVersion = 1): void {
    const existing = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM rooms WHERE room_id=?", roomId).toArray()[0];
    if (existing && roomLinkVersion(JSON.parse(existing.data) as RoomLink) === expectedVersion) {
      this.ctx.storage.sql.exec("DELETE FROM rooms WHERE room_id=?", roomId);
      removeRoomIndexRow(this.ctx.storage, roomId);
    }
  }
  // Binding-only room index (room-index.ts). The router and the rooms call these; a row never grants access to a room.
  /** A room's push after a change: what it now says about this member. */
  noteRoomIndex(owner: string, roomId: string, version: number, observation: RoomObservation, hint?: LiveHint): void {
    const identity = this.identity();
    if (identity?.state === "active" && identity.player_id === owner) recordRoomObservation(this.ctx.storage, roomId, version, observation);
    // A live hint that rode on this push (room-index-sync.ts).
    if (hint) this.ctx.waitUntil(this.deliverHint(owner, hint).catch(() => false));
  }
  /** The router's live reads from an indexed list; null marks a read that failed. */
  recordRoomIndex(owner: string, observations: { room_id: string; api_version: number; observation: RoomObservation | null }[]): void {
    const identity = this.identity();
    if (identity?.state !== "active" || identity.player_id !== owner) return;
    this.ctx.storage.transactionSync(() => { for (const item of observations) recordRoomObservation(this.ctx.storage, item.room_id, item.api_version, item.observation); });
  }
  /** Linked rooms the index holds as finished or gone. */
  roomIndexSettled(): string[] { return roomIndexCount(this.ctx.storage).settled; }
  /** `withRequests`: the answer also counts the friend requests waiting (Home's badge), read from the identity row in this same call: no extra request. */
  roomIndexPage(family: RoomFamily, offset: number, withRequests = false): RoomIndexPage & { friend_requests?: number } {
    const page = roomIndexPage(this.ctx.storage, family, offset);
    if (!withRequests) return page;
    const identity = this.identity();
    return { ...page, friend_requests: identity?.state === "active" ? pendingRequestCount(this.social(identity).links, identity.player_id, Date.now()) : 0 };
  }
  /** v1 and v2 links the index cannot vouch for as settled, for a refused reservation to read. */
  roomIndexUnsettled(limit: number): RoomLink[] { return roomIndexUnsettled(this.ctx.storage, limit); }
  beginDelete(supportedVersions: number[] = [1], deviceHash?: string): Outcome<RoomLink[]> {
    // Public deletion carries the original request hash across rate limiting
    // and other awaits. Check it in this same synchronous state transition.
    // Omission is reserved for authenticated binding-only maintenance.
    if (deviceHash !== undefined && !this.authorize(deviceHash, true)) return fail(401, "invalid_auth");
    const identity = this.identity();
    if (!identity) return ok([]);
    const links = this.listRooms();
    // Preflight and the state change are synchronous in this object. A newer
    // unsupported link cannot strand an active identity after partial erasure.
    for (const link of links) {
      const version = roomLinkVersion(link);
      if (!supportedVersions.includes(version)) return version === 2 ? fail(503, "room_service_unavailable") : fail(409, "unsupported_room_version");
    }
    identity.state = "deleting";
    this.entitlementMemo = null;
    if (identity.social) identity.social.shared_room = null;
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
      clearRegistrations(this.ctx.storage);
      clearPresence(this.ctx.storage);
    });
    closeLiveSockets(this.ctx);
    // Above one deletion batch, hosted rooms still in play (waiting ones included) go first.
    return ok(links.length > ROOM_DELETION_BATCH ? deletionOrder(this.ctx.storage, links) : links);
  }
  /**
   * Binding only: hands the rest of a started identity deletion to this
   * object's alarm. Presence leases were cleared by beginDelete, so the
   * presence alarm marker goes too and the alarm belongs to the deletion.
   * `failed` are rooms the request could not erase; the next batch takes them last.
   */
  async continueDeletion(failed: string[] = []): Promise<void> {
    if (this.identity()?.state !== "deleting") return;
    const pending = roomErasurePending(this.ctx.storage), next = pending?.next_at ?? Date.now() + roomErasureDelay(0);
    this.ctx.storage.transactionSync(() => {
      writeRoomErasure(this.ctx.storage, { attempts: pending?.attempts ?? 0, next_at: next, failed: [...new Set([...(pending?.failed ?? []), ...failed])] });
      this.ctx.storage.sql.exec("DELETE FROM presence_alarm");
    });
    await this.ctx.storage.setAlarm(next);
  }
  /**
   * One deletion batch: up to ROOM_DELETION_BATCH v1 and v2 links, through the
   * same dispatcher the router uses, past any room that fails. Hosted rooms
   * still in play go first (deletionOrder); rooms that failed last time go to
   * the back, so they can never hold up the rest. When
   * no link is left it finishes the deletion as the router would. It never
   * throws; while links remain it runs again a second later, or with a
   * doubling delay up to an hour while rooms keep failing, with no attempt
   * limit. Only v3 links left (they need the request's device hash) end it,
   * and a client retry takes them.
   */
  private async continueRoomErasure(): Promise<void> {
    const storage = this.ctx.storage, pending = roomErasurePending(storage)!;
    const failed: string[] = [];
    let problem: string | null = null;
    try {
      const identity = this.identity();
      if (identity?.state !== "deleting") { clearRoomErasure(storage); return; }
      const dispatcher = roomDeletionDispatcher(this.env.ROOMS, erasingV2Rooms(this.env));
      const before = new Set(pending.failed);
      const rooms = deletionOrder(storage, this.listRooms().filter(link => roomLinkVersion(link) === 1 || roomLinkVersion(link) === 2));
      const batch = [...rooms.filter(link => !before.has(link.room_id)), ...rooms.filter(link => before.has(link.room_id))].slice(0, ROOM_DELETION_BATCH);
      const erased = await eraseRoomLinks(identity.player_id, batch, this, dispatcher, false, failed);
      if (!erased.ok) problem = erased.code;
      const remaining = this.listRooms();
      if (remaining.length === 0) {
        const finished = await this.finishDelete();
        if (finished.ok || finished.code === "provider_deletion_pending") { clearRoomErasure(storage); return; }
        problem = finished.code;
      } else if (!remaining.some(link => roomLinkVersion(link) === 1 || roomLinkVersion(link) === 2)) { clearRoomErasure(storage); return; }
    } catch (error) { problem = errorCode(error); }
    if (!roomErasurePending(storage) || this.identity()?.state !== "deleting") return;
    const attempts = problem === null ? 0 : pending.attempts + 1, next = Date.now() + roomErasureDelay(attempts);
    if (problem !== null) logWarning("room_erasure_batch_failed", { reason: problem, attempts, rooms_failed: failed.length });
    writeRoomErasure(storage, { attempts, next_at: next, failed });
    await storage.setAlarm(next);
  }
  /** Binding only: whether this deviceHash belongs to this owner's identity while its deletion is still running. */
  deletingWith(owner: string, deviceHash: string): boolean {
    const identity = this.identity();
    return identity?.state === "deleting" && identity.player_id === owner && equalHash(identity.device_hash, deviceHash);
  }
  deletionInProgress(owner: string): boolean { const identity = this.identity(); return identity?.state === "deleting" && identity.player_id === owner; }
  /** With `username`: also only while this player holds that name (a friend code that named it; friends-routes.ts). */
  safetyIdentityActive(owner: string, username?: string): boolean {
    const identity = this.identity();
    return identity?.state === "active" && identity.player_id === owner && (username === undefined || holdsUsername(identity, username, Date.now()));
  }
  async finishDelete(): Promise<Outcome<{ deleted: true }>> {
    if (this.identity()?.state !== "deleting" || this.listRooms().length !== 0) return fail(409, "deletion_not_ready");
    const identity = this.identity()!;
    if (!await this.env.SAFETY_PROFILES.getByName(identity.player_id).ensureErasure(identity.player_id, identity.device_hash, this.ctx.id.toString())) return fail(503, "provider_deletion_pending");
    return this.finalizeErasure(identity.player_id, identity.device_hash);
  }
  /** Binding only: erasure alarm completes an already authorized deletion. */
  async finalizeErasure(owner: string, deviceHash: string): Promise<Outcome<{ deleted: true }>> {
    const identity = this.identity();
    if (!identity) { await this.env.SAFETY_PROFILES.getByName(owner).markErasureComplete(owner); return ok({ deleted: true }); }
    if (identity.player_id !== owner || identity.state !== "deleting" || !equalHash(identity.device_hash, deviceHash) || this.listRooms().length !== 0) return fail(409, "deletion_not_ready");
    for (const link of this.social(identity).links) {
      await this.env.PLAYERS.getByName(link.player_id).friendForget(link.player_id, owner, link.request_id);
      await this.env.FRIEND_ROOM_EVENTS.getByName(link.player_id).revoke(owner);
      await this.env.FRIEND_ROOM_EVENTS.getByName(owner).revoke(link.player_id);
    }
    await this.env.FRIEND_ROOM_EVENTS.getByName(owner).clearRecipient(owner);
    await this.env.PHOTO_TRANSFERS.getByName(owner).eraseOwner(owner, this.ctx.id.toString());
    if (!(await this.env.SAFETY_INBOX.getByName("moderation-v1").eraseReporter(owner)).ok) return fail(503, "safety_cleanup_unavailable");
    // Platform games links (Play Games, Game Center) for this player; a repeat deletes nothing.
    await this.env.PLATFORM_LINKS.getByName(PLATFORM_LINKS_OBJECT).eraseOwner(owner);
    // Match queue rows naming this player, in both modes; a repeat changes nothing.
    for (const mode of QUEUE_MODES) await this.env.MATCH_QUEUE.getByName(queueName(mode)).erase(owner, Date.now());
    await this.env.SAFETY_PROFILES.getByName(owner).eraseOwner(owner);
    // The index forgets every name this player claimed (a retired one stays retired); a repeat deletes nothing.
    for (const key of claimedKeys(identity)) await usernameIndex(this.env, key).release(key, owner);
    if (this.identity()?.state !== "deleting" || this.listRooms().length !== 0) return fail(409, "deletion_not_ready");
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("DELETE FROM identity");
      this.ctx.storage.sql.exec("DELETE FROM rooms");
      this.ctx.storage.sql.exec("DELETE FROM creations");
      this.ctx.storage.sql.exec("DELETE FROM friend_room_publication");
      this.ctx.storage.sql.exec("DELETE FROM friend_room_publication_ops");
      this.ctx.storage.sql.exec("DELETE FROM friend_room_subscriptions");
      clearRegistrations(this.ctx.storage);
      clearPresence(this.ctx.storage);
      dropRoomIndex(this.ctx.storage);
      dropWallet(this.ctx.storage);
      dropStats(this.ctx.storage);
      dropWardrobe(this.ctx.storage);
      dropEarned(this.ctx.storage);
      dropGrant(this.ctx.storage);
      dropBundles(this.ctx.storage);
      this.safetyPause.drop();
      dropSocialPushes(this.ctx.storage);
      // The one alarm's marker may name a grant wake a month away; nothing is left to wake for.
      this.ctx.storage.sql.exec("DELETE FROM presence_alarm");
    });
    if (!roomErasurePending(this.ctx.storage)) await this.ctx.storage.deleteAlarm();
    await this.env.SAFETY_PROFILES.getByName(owner).markErasureComplete(owner);
    return ok({ deleted: true });
  }
}

// A Player nobody created answers the identity check as one without an identity row, and stores nothing.
answerWhileBlank(Player, { authorize: () => false, authorizeAccess: () => ({ authorized: false, linked: true, platform: false }), notePlatformLink: () => false,
  authorizeRoom: () => ({ authorized: false, linked: false }), pauseSafety: () => undefined, rotateSafetyToken: () => undefined, updatePresence: async () => fail(401, "invalid_auth"), friendList: () => fail(401, "invalid_auth"),
  authorizeNamed: () => ({ authorized: false, linked: true }), authorizeWallet: async () => ({ authorized: false, linked: true }),
  creditTurn: async () => fail(404, "identity_absent"), playerStats: () => null, profileSource: () => null, creditTogetherClear: () => fail(404, "identity_absent"), creditSoloClear: () => fail(404, "identity_absent"), creditSoloTally: () => false, creditDuelWin: () => fail(404, "identity_absent"), creditGhostWin: () => fail(404, "identity_absent"), duelRoomPay: () => ({ turns: 0, plain: 0, blooms: 0, duel: 0, duel_percent: 0, boost: 0, boost_percent: 0, total: 0, held: 0 }), settlePublicDuel: () => ({ extra: fail(404, "identity_absent") }), spendEnergy: () => fail(404, "identity_absent"), refundEnergy: () => fail(404, "identity_absent"), queueAccess: () => null, setDisplayName: () => fail(401, "invalid_auth"), pollenSpend: () => fail(401, "invalid_auth"), pollenEquip: () => fail(401, "invalid_auth"), pollenBack: () => fail(401, "invalid_auth"), pollenBundleClaim: async () => fail(401, "invalid_auth"), noteBoardRewards: () => fail(404, "identity_absent"), operatorClearDisplayName: () => fail(404, "identity_absent"), operatorGrant: () => fail(404, "identity_absent"), hideName: () => fail(404, "identity_absent"), restoreName: () => fail(404, "identity_absent"), publicDisplayName: () => null, matchFacts: () => null,
  operatorUsername: () => fail(404, "identity_absent"), usernameHolds: () => false, usernameView: () => fail(401, "invalid_auth"), claimUsername: async () => fail(401, "invalid_auth"),
  deletingWith: () => false, noteRoomIndex: () => undefined, leaderboardStanding: () => null,
  // Friend calls can name any player id: one nobody made answers as an empty identity and stores nothing.
  friendEdge: () => null, safetyIdentityActive: () => false, friendReceive: () => fail(404, "friend_unavailable"),
  friendForget: (_owner, _peer, _request, deviceHash) => deviceHash !== undefined ? fail(401, "invalid_auth") : ok({ removed: true as const, changed: false }),
  // A link that outlived its player: the restore route drops it.
  restoreLinked: () => fail(404, "identity_absent"), recoveryMatches: () => false,
  storedAccess: () => ({ grant: null, full_journey_off: false }), noteEntitlement: () => undefined,
  // No identity, so no socket: a hint is dropped and an upgrade (unreachable past auth()) is refused.
  liveHint: async () => false, liveHints: async () => false, fetch: () => liveUnauthorized() });
