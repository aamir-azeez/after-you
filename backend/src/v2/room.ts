import { isPacked } from "./recording-codec";
import { noteReader, packedRoom } from "./packed-rooms";
import { chatRoom, noteChatReader, noteChatSeat } from "./chat-rooms";
import { BACK_ITEMS_SET, abilityRoom, noteAbilityReader, noteAbilitySeat, wearsBackItem } from "./ability-rooms";
import { forgetSeatReaders } from "./seat-readers";
import { stageFish } from "../pollen/fishing";
import { clearTypedChat, eraseTypedChatOf, forgetSeat, hideForReport, noteSeat, recentTexts, sentBefore, typedLevels, storeMessage, storedTier, typedChatView, type Place, type Seat, type Tier, type TypedChatView, type TypedMessage } from "./typed-chat";
import { phoneLike, strictHit, type StrictHit } from "../chat-filter";
import { CHAT_KEY } from "./protocol-physical-recording";
import { acknowledgePhoto, photoDelivery, clearDelivery } from "./photo-delivery";
import { flags } from "../flags";
import { DurableObject } from "cloudflare:workers";
import { interactionBlocked } from "../safety";
import { friendRoomInvite } from "../friends";
import { clearTurnHints, deliverTurnHints, initializeNotifications, queueRedoHint, queueTurnHint, redoHintCurrent, scheduleGameplayNotifications, scheduleNotifications, turnHintEligible } from "../notification-storage";
import type { RoomHint } from "../notifications";
import { ApiError, IDEMPOTENCY_PATTERN, canonicalJson, digest, equalHash, fail, integer, object, ok, text, type Outcome } from "../protocol";
import { MAX_V2_BODY_BYTES, acceptedRecording, chapter, boundedTurnValue, checkpointV2, exact, initialCheckpoint, recordingV2, type CheckpointV2, type RecordingV2, type Slot } from "./protocol";
import { paid, replaced, sameChapter } from "./chapters";
import { checkpointAt } from "./checkpoint-chain";
import { MAX_ROOM_PAIRS, MAX_ROOM_TURNS } from "./row-bound";
import { carryFits, fingerprint, firstSlot, isFingerprint, joinNeeds, LET_GO_JOIN, mustFinish, turnId, turnSlot } from "./open-turns";
import { isStub } from "./history-blob";
import { clearAttempts, clearHistory, noteHistorySupport, storedAttempts, type AttemptRecord, type HistorySupport } from "./history";
import { v1Transferred, offloadedCount, stubReleased, acknowledgeAttempt, archived, attemptDownload, checkedUpload, historyView, loadChain, parseAck, parseWant, restoreAttempt, wantAttempt, type HistoryRoom, type HistoryView } from "./history-room";
import type { ChapterKey } from "./chapter-types";
import { initializeRoomV2Schema } from "./storage-schema";
import { compressRows, parseRoom, parseRow, storedRoom, storedRow, storedTurn, type RowData } from "./row-codec";
import { MAX_TURN_BODY_BYTES, decodeTurnBody, encodeReply, exactTurnFields, type RoomReply, type TurnBody } from "./turn-wire";
import { requireOwnedFaces } from "./face-packs";
import { isTester } from "../config";
import { finishedRun, openRoomRun, roomRun, stageShares, type LeaderboardRun } from "../leaderboards/run";
import { runProgress, stageProgress, type RunProgress } from "../duels/ticks";
import { encodeProof, type EncodedProof } from "../leaderboards/proofs";
import { ownProof, roomNote, type DuelNote } from "../duels/turn-hook";
import { clearTurnTries, copyTries, parseTries, recordTries, retriesOf, stageTries, turnTriesView, type TurnTriesView } from "./turn-tries";
import { acknowledgeCopies, askCopies, clearTurnCopies, dropDeliveredCopies, keepCopies, parseAsked, parseSent, wantedBy } from "./turn-copies";
import { clearEndReactions, copyEndReaction, endReactionsList, endReactionsView, eraseEndReactionsOf, parseEndLine, parseEndReaction, recordEndReaction, type EndReactionsList, type EndReactionsView, type FaceVersion } from "./end-reactions";
import { clearRunReactions, copyRunReactions, eraseRunReactionsOf, parseRunReactions, partnerTrack, recordRunReactions, runReactionsView, withinTurn, type RunReactionsView } from "./run-reactions";
import { HardMemo, clearHard, failuresView, initializeHard, parseReset, priorReset, recordFailure, type Failure, type HardFailures, type HardRun, type Slip } from "./hard-mode";
import { exportRoomV2, restoreRoomV2 } from "./snapshot";
import { snapshotResult } from "../snapshot";
import { hasLivePhotos, noPhotos, photoCensus, retirePhotos } from "./photo-purge";
import { PHOTOS_OFF, photosBetween, roomClosed } from "./photo-gate";
import { erasePlayerPhotos, getPhoto, readPhoto, getPhotoOperation, mutatePhoto, parsePhotoMutation, PHOTO_TURN_PATTERN, type PhotoMutation } from "./photos";
import { clearPairReactions, erasePlayerReactions, getPairReactions, getReactionOperation, mutateReaction, parseReaction, type ReactionMutation } from "./reactions";
import { acceptedRedo, clearRedoRequests, consentToRedo, initializeRedo, isStartOver, mutateRedo, noteTurnSeen, parseRedoMutation, redoState, redoStateV2, resetRedo, startOverConsent, startOverRequest, startOverSource, turnSeen, type RedoSource, type RedoState, type RedoStateV2, type RoomPosition } from "../redo-control";
import { acknowledgeReplay, captureReplay, checkedRestore, clearReplayTransfer, factsForArchive, matchingTransfer, parseTransferKey, prepareReplayTransfer, readReplayTransfer, restoreReplay, transferredRoom, type ReplayArchive, type ReplayTransfer, type TransferredRoom } from "./replay-transfer";
import { clearRoomInboxActivity, initializeRoomInboxActivity, recordRemoteRoomActivity, remoteRoomActivity } from "../room-inbox-storage";
import { balanceOn, noteRoomDead, noteStageTry, noteTurnGap } from "../balance-events";
import { relayInboxProjection } from "../room-inbox";
import { memberStateOf, type MemberRoomState } from "../room-leave";
import { anyDeparture, clearDepartures, departed, isMember, recordDeparture } from "../room-departure";
import { HostAccessMemo, HOST_ACCESS_FRESH_MS } from "./host-access";
import { answerWhileBlank, openLazyStorage } from "../lazy-storage";
import { UnblockedPairMemo, freshToken } from "./block-memo";
import { partnerLease, type PartnerLease, type RoomPair } from "../presence";
import { observeRoom, pushRoomIndex } from "../room-index-sync";
import { liveRecipient, liveRoomHint, type LiveHint, type LiveRoomMembers, type PartnerHint } from "../live";
import { clearMemberNames, eraseMemberName, memberName, recordMemberName } from "../display-names";
import { erasePersonality, partnerPersonalityField, recordPersonality } from "../member-personality";
import { clearPollenRoom, completionFacts, memberUntil, partnerFacts, recordMember, recordTurnFacts, stagePaid, turnFacts, type PollenMember, type TurnFacts } from "../pollen/turn-facts";
import { backItemsOn, fishPayOn, stagePayOn } from "../pollen/features";
import { clearLooks, eraseMemberLook, eraseTurnLooksOf, memberLook, recordMemberLook, recordTurnLook, turnLooks } from "../pollen/room-looks";
import type { Look } from "../pollen/catalog";
import { pairLooks, type PairLooks } from "../leaderboards/run-looks";
import { roomReactions, type BoardReactions } from "../leaderboards/run-reactions";
import { CHAPTER_NOT_OPEN, chapterOpen } from "./chapter-unlocks";
import { admitToDuelLink, clearDuelLink, duelHeld, duelJoinAllowed, duelLink, duelPremium, markDuelDone, needsAdmission, recordDuelLink, sameDuelLink, type DuelLink } from "../duels/room-link";
import { clearPublicRoom, publicRoomMasks, recordPublicRoom, roomMasks, samePublicRoom, strangersRoom, type PublicRoomFacts } from "./public-room";
import { idleEndsAt } from "../public-match-rules";
import { admitSeat } from "../duels/public-rooms";
import { setTheirRunViewers } from "../duels/their-run";
import { unmaskRedo, type DuelMasks } from "../duels/public-mask";
import { acknowledgeTheirRun, dropTheirRun, encodeTheirRun, fillTheirRun, keepTheirRun, serveTheirRun, type TheirRun } from "../duels/their-run";
import { errorCode as logCode, logWarning } from "../log";
import { armable, armReplayExpiry, clearReplayExpiry, finishedRoom, REPLAY_KEEP_MS, replayExpiryDue, runReplayExpiry } from "./replay-expiry";

export type RoomStateV2 = {
  schema_version: 2; room_id: string; revision: number; branch: number; stage_index: number;
  level_id: string; level_version: number; definition_hash: string; host_id: string; guest_id: string | null;
  checkpoint: CheckpointV2; a_turn_id: string | null; completed_pair_ids: string[];
  invite_code: string; invite_expires_at: string; created_at: string; updated_at: string;
  simulation_version?: number;
  /** Open turns (open-turns.ts), only while a stage of an open turns chapter has its first turn: the passes after it. */
  open_stage?: OpenStage;
};
/** The current stage's passes in order (turn 2 on). */
export type OpenStage = { passes: { turn_id: string; recording_hash: string }[] };
/**
 * What a member of an open turns room reads beside it (claude-20261011/open-turns-fingerprints/WIRE.md): the next
 * turn's number (0 once the chapter is complete), the stage's cap, whether that turn must close the stage, the bytes a
 * pass may take (the widest turn), every turn of the stage by hash, the stage's latest turn in full (the memory the next
 * turn plays over), and the last closing turn in full while the member who did not play it has not acknowledged it.
 */
export type OpenTurnsView = { turn: number; cap: number; must_finish: boolean; pass_bytes: number; turn_hashes: string[]; newest: RecordingV2 | null; closing: RecordingV2 | null; wanted: string[] };
export type RoomSnapshotV2 = Omit<RoomStateV2, "invite_code"> & {
  api_version: 2; invite_code?: string; hard?: HardRun; active_role: "a" | "b" | "complete";
  /** Only in a duel's room (duels/room-link.ts): its turns never use Forgiving catches, so the phone records none. */
  duel?: true;
  /**
   * Only in a public duel's room: the stand-ins a phone sees in place of the other member's id (duels/public-mask.ts).
   * Server side every reply keeps the real ids; the Worker swaps them on the way out.
   */
  duel_masks?: DuelMasks;
  first_player_id: string | null; active_player_id: string | null; player_slot: Slot;
  stage_id: string; recording_a: RecordingV2 | null; validation: "structural_client_replay_required";
  /** Only in an open turns room (open-turns.ts). */
  open_turns?: OpenTurnsView;
  /** Only beside a read for a member that asked for end reactions (end-reactions.ts). */
  end_reactions?: EndReactionsView;
  /** Only beside a full read for a member that asked for names while they are on (display-names.ts): the other member's name or null. */
  partner_name?: string | null;
  /** Only beside a read for a member that asked for run reactions (run-reactions.ts): the track of the partner's latest turn, when it has one. */
  run_reactions?: RunReactionsView;
  /** Only beside a read for a member that asked for looks while they are on (pollen/room-looks.ts): the partner's look and the looks of their turns. */
  partner_look?: Look;
  turn_looks?: Record<string, Look>;
};
export type RoomLobbyV2 = RoomSnapshotV2 | (Omit<TransferredRoom, "invite_code"> & {
  api_version: 2; active_role: "complete";
});
export type ReceiptV2 = {
  schema_version: 2; room_id: string; idempotency_key: string; request_hash: string; operation: "turns" | "fork";
  accepted_revision: number; branch: number; stage_index: number; stage_id: string;
  turn_id: string | null; recording_hash: string | null; pair_id: string | null; checkpoint_hash: string;
};
/** `end_reactions` only for a standalone member that asked for them (end-reactions.ts). */
/** `partner_name` likewise for display names (display-names.ts), and `run_reactions` for run reactions (run-reactions.ts). */
export type MutationV2 = { receipt: ReceiptV2; room: RoomSnapshotV2 } & BesideFields;
/**
 * A standalone turn committed with a PollenMember also returns its frozen facts; the Worker takes them out before replying (pollen/routes.ts).
 * A standalone turn that finishes the room while looks are on returns both members' looks for its leaderboard post (leaderboards/run-looks.ts), also taken out.
 * A duel room's turn also returns its duel (duels/room-link.ts) and its time (`duel_progress`, RoomV2 duelProgress), which the Worker takes out likewise (duels/turn-hook.ts).
 */
/** `duel_partner_hint` (server only, like `duel_link`): a duel room's turn still in play holds its partner's live hint for the route to send with the duel's (duels/news.ts sendTurnHints). */
export type CommittedV2 = MutationV2 & { pollen_facts?: TurnFacts; board_looks?: PairLooks; duel_link?: DuelLink; duel_progress?: RunProgress | null; duel_looks?: PairLooks; duel_partner_hint?: PartnerHint };
/**
 * What a standalone member's read or turn reply carries beside the room, each
 * only when the member asked for it (names and looks also while their flags are on): the room's end reactions
 * (`faces`), the partner's name (`names`) and the run reactions on the partner's latest turn (`tracks`).
 * `packs`: the member's phone draws pack faces; without it, faces and tracks carry each pack face's
 * everyday stand-in (end-reactions.ts shownFace). It adds no field of its own.
 */
export type Beside = { faces?: boolean; names?: boolean; tracks?: boolean; looks?: boolean; packs?: FaceVersion; packed?: boolean; chat?: boolean; typed?: number; abilities?: boolean; personality?: boolean };
type BesideFields = { end_reactions?: EndReactionsView; partner_name?: string | null; run_reactions?: RunReactionsView; partner_look?: Look; turn_looks?: Record<string, Look>; packed_recordings?: true; chat_room?: true; typed_chat?: TypedChatView; ability_set?: 2; partner_personality?: string };
/**
 * What the Worker learnt of a typed message before the room (typed-chat-routes.ts): the sender's age answer, the strict
 * filter's answer, and the meaning check's (`checked`), with `checkWanted` when a check could run now.
 */
export type TypedGate = { under13: boolean; strict: StrictHit | null; checked: boolean; checkWanted: boolean; unsafe: boolean };
/** How long a room trusts that its pair are not friends for typed chat before asking their Players again. */
export const TYPED_STRANGER_MEMO_MS = 5 * 60_000;
/** The earlier messages of a seat the strict filter reads with a new one to a stranger: up to 3, within 10 minutes. */
export const TYPED_JOIN_MESSAGES = 3, TYPED_JOIN_MS = 10 * 60_000;
/** Short numbers that add up to a phone number: this seat's last 2 messages within a minute, with the new one. */
export const TYPED_NUMBER_MESSAGES = 2, TYPED_NUMBER_MS = 60_000;
/** The revision and branch a polling member already holds (X-AfterYou-Known-Room). */
export type KnownRoom = { revision: number; branch: number };
/** The small poll reply when nothing changed since the member's known revision and branch; `wanted` (open turns only, when any): open_turns.wanted. */
export type RoomUnchangedV2 = { schema_version: 1; unchanged: true; revision: number; branch: number; updated_at: string; wanted?: string[]; typed_chat?: TypedChatView; chat_room?: true };
/** A conditional poll's reply; `redo` only for a client that asked for it (X-AfterYou-Poll-Redo). */
export type PolledRoomV2 = (RoomSnapshotV2 | RoomUnchangedV2) & { redo?: RedoState | RedoStateV2 };
export type PairV2 = { pair_id: string; branch: number; stage_index: number; a: RecordingV2; b: RecordingV2; checkpoint: CheckpointV2 };
/**
 * What a standalone turn needs beside its body (turnRequest), all from the route: the caller's safety token, history
 * support and Beside; `name`, `pollen`, `look` and `face_packs` as commit and requireOwnedFaces take them; the digest of the
 * caller's bearer token, for the device check a premium turn admitted from the room's memory makes; and whether the
 * phone reads compressed replies. `access_checked`: the route has checked the host's access and the caller's device.
 * `post_run`, `note_duel` and `run_ticks`: the route's leaderboards, duels and PLAYER_STATS switches, so the room makes only the hooks the route will send.
 */
export type TurnAsk = {
  safety_token?: string; history?: HistorySupport; beside: Beside; name?: string | null; pollen?: PollenMember; look?: Look; personality?: string; face_packs?: string[];
  device_hash: string; compressed: boolean; access_checked?: boolean; post_run: boolean; note_duel: boolean; run_ticks?: boolean;
};
/**
 * After a turn, what the route still does, in small facts: credit the frozen Pollen facts (pollen/routes.ts creditTurn)
 * to the members, post the finished run to its board (leaderboards/submit.ts postPreparedRun), note the duel
 * (duels/turn-hook.ts sendDuelNote) and pass the partner's hint (duels/news.ts sendTurnHints).
 */
export type TurnHooks = {
  members: { host_id: string; guest_id: string | null }; pollen_facts?: TurnFacts; run?: LeaderboardRun;
  /** The finished chapter's time as a board times it (stageShares, retries and extra turns not added), for the members' best times (player-stats.ts); only on the turn that finished a chapter together. */
  run_ticks?: number;
  duel?: { link: DuelLink; room_id: string; made: DuelNote | null }; duel_partner_hint?: PartnerHint;
};
/** A turn's reply, already written, with its hooks; or, for a premium turn the room could not admit, the host the route must check (`age`: the room's memory of it). */
export type TurnAnswer = { reply: RoomReply; hooks: TurnHooks } | { access: { host_id: string; age: number | null } };
type StoredTurn = { data: RowData; player_id: string; accepted_revision: number };
const MAX_TURNS = MAX_ROOM_TURNS, MAX_PAIRS = MAX_ROOM_PAIRS, MAX_BRANCHES = 32, MAX_OPERATIONS = 256;

/** A separate SQLite namespace. This coordinator does not execute game physics. */
export class RoomV2 extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.ctx.blockConcurrencyWhile(async () => openLazyStorage(this, this.ctx.storage, "room", () => {
      initializeRoomV2Schema(this.ctx.storage);
      initializeNotifications(this.ctx.storage, "RoomV2");
      initializeRedo(this.ctx.storage);
      initializeRoomInboxActivity(this.ctx.storage);
    }));
  }
  // Binding-only maintenance methods; never exposed by the public router.
  exportSnapshot(sourceCommit: string): Promise<Outcome<string>> { return snapshotResult(() => exportRoomV2(this.ctx, sourceCommit)); }
  async restoreSnapshot(archive: string, expectedLogicalId: string | null): Promise<Outcome<{ restored: true; checksum: string }>> {
    this.hard.forget(); this.fingerprinted.clear(); this.copiesAbsent = false;
    try { return await snapshotResult(() => restoreRoomV2(this.ctx, archive, expectedLogicalId)); }
    finally { this.hard.forget(); this.fingerprinted.clear(); forgetSeatReaders(this.ctx.storage); }
  }
  /** Whether this object holds a hard room (v2/hard-mode.ts); read at most once per object. */
  private readonly hard = new HardMemo();
  /** Binding-only, read-only: this room's photo rows and bytes (photo-purge.ts). */
  photoPurgeCensus() { return photoCensus(this.ctx.storage); }
  /** Binding-only: retires every live photo as its owner's own removal. Safe to repeat. */
  async photoPurge() { return this.retireLivePhotos(); }
  private async retireLivePhotos() {
    if (!hasLivePhotos(this.ctx.storage)) return { retired: 0, failed: 0, failures: [] as string[] };
    const raw = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM room WHERE id=1").toArray()[0];
    if (!raw) return { retired: 0, failed: 1, failures: ["room_missing"] };
    const room = JSON.parse(raw.data) as { room_id: string; host_id: string; guest_id: string | null };
    return retirePhotos(this.ctx.storage, { room_id: room.room_id, host_id: room.host_id, guest_id: room.guest_id });
  }
  /** While photos are retired (PHOTO_PURGE_ENABLED) a room retires its own on its next photo read, so a read never shows a photo. */
  private async retireIfPurging() { if (flags.photoPurge(this.env)) await this.retireLivePhotos(); }
  private readonly unblocked = new UnblockedPairMemo();
  /**
   * The one pair gate: membership as safetyMembers answers it, then blocks. With the requester's safety token the
   * pair's "not blocked" is remembered until a block changes a token. Answers the pair it checked.
   */
  private async pairGate(player: string, safetyToken: string | undefined): Promise<Outcome<RoomPair>> {
    const members = await this.safetyMembers(player); if (!members.ok) return members;
    return await this.pairBlocked(player, members.value.host_id, members.value.guest_id, safetyToken) ? fail(403, "player_blocked") : members;
  }
  /** Whether the pair blocks either way; with `player`'s safety token, a pair seen unblocked under it is not asked again (UnblockedPairMemo). */
  private pairBlocked(player: string, host: string, guest: string | null, safetyToken: string | undefined): Promise<boolean> {
    const check = () => interactionBlocked(this.env, host, guest);
    const token = freshToken(safetyToken);
    return token === undefined ? check() : this.unblocked.blocked(player, token, host, guest, check);
  }
  /**
   * Binding only: the push alarm's one room call before a send (Player.deliverTurnNotification): the hint is still
   * due for this member, and the pair gate passes, remembered under the recipient's own safety token.
   */
  async notificationConfirm(player: string, hint: RoomHint, safetyToken?: string): Promise<boolean> {
    if (!this.notificationEligible(player, hint)) return false;
    return (await this.pairGate(player, safetyToken)).ok;
  }
  /** The router's check before a room request (pairGate). */
  async interactionAllowed(player: string, safetyToken?: string): Promise<Outcome<true>> {
    const gate = await this.pairGate(player, safetyToken);
    return gate.ok ? ok(true) : gate;
  }
  /** The small unchanged reply's chat word: a queue-made room notes its seats as each phone reads, so the second seat can land with no revision change; the first member must still hear it. */
  private chatWord(state: { host_id: string }, player: string, beside: Beside): { chat_room?: true } {
    if (!beside.chat || !flags.chatEnabled(this.env)) return {};
    noteChatSeat(this.ctx.storage, this.seatOf(state, player));
    return this.chatOn() ? { chat_room: true } : {};
  }
  /** The abilities this room takes, for a phone that asked (v2/ability-rooms.ts), noting its seat first; on the small unchanged reply too, as chatWord. */
  private abilityWord(state: { host_id: string }, player: string, beside: Beside): { ability_set?: 2 } {
    if (!beside.abilities) return {};
    if (backItemsOn(this.env)) noteAbilitySeat(this.ctx.storage, this.seatOf(state, player));
    return abilityRoom(this.ctx.storage) ? { ability_set: BACK_ITEMS_SET } : {};
  }
  /** The small unchanged poll reply's typed chat: only messages newer than the phone holds, and nothing when there are none. */
  private newTyped(state: { host_id: string }, player: string, beside: Beside): { typed_chat?: TypedChatView } {
    if (beside.typed === undefined || !flags.typedChat(this.env)) return {};
    const view = typedChatView(this.ctx.storage, this.seatOf(state, player), beside.typed, Date.now(), true);
    return view ? { typed_chat: view } : {};
  }
  private strangerMemo: { pair: string; until: number } | null = null;
  /**
   * Typed chat's tier for this pair now (v2/typed-chat.ts): "strangers" in a public or queue room (strangersRoom), else
   * "friends" only while both players' Players hold an accepted link to each other (one side alone may be a removal
   * half done). "friends" is read fresh on every send, so a removed friend is a stranger at once; only "strangers", the
   * stricter answer, is trusted TYPED_STRANGER_MEMO_MS. A failed read is "strangers".
   */
  private async typedTier(player: string, partner: string): Promise<Tier> {
    if (strangersRoom(this.ctx.storage)) return "strangers";
    const pair = player < partner ? `${player}:${partner}` : `${partner}:${player}`, now = Date.now();
    if (this.strangerMemo?.pair === pair && now < this.strangerMemo.until) return "strangers";
    let friends = false;
    try {
      const [mine, theirs] = await Promise.all([this.env.PLAYERS.getByName(player).friendEdge(player, partner), this.env.PLAYERS.getByName(partner).friendEdge(partner, player)]);
      friends = mine?.link.accepted === true && theirs?.link.accepted === true;
    } catch { friends = false; }
    this.strangerMemo = friends ? null : { pair, until: now + TYPED_STRANGER_MEMO_MS };
    return friends ? "friends" : "strangers";
  }
  /**
   * POST /v2/rooms/<id>/chat after the Worker's gate (typed-chat-routes.ts): the pair gate (membership, then blocks), the
   * same client id answered as first stored (a retry or a double tap), then the tier's rules, then one row. Refusals:
   * 403 chat_quick_only (an under-13 sender to a player who is not a friend: their own status only), 422 chat_filtered
   * (numbers or asks to a stranger), 422 chat_filtered_contact (contact to a stranger: the Worker strikes it), 409
   * chat_check_needed (the meaning check could run and did not: the Worker runs it and sends again), 422 chat_unsafe (the
   * meaning check said no: the Worker strikes it with the tier named here, and the phone reads chat_filtered).
   */
  async typedChatPost(player: string, message: { client_id: string; text: string; place?: Place }, gate: TypedGate, safetyToken?: string): Promise<Outcome<{ message: TypedMessage; tier: Tier }>> {
    if (!flags.typedChat(this.env)) return fail(404, "not_found");
    const pair = await this.pairGate(player, safetyToken); if (!pair.ok) return pair;
    const state = this.read();
    if (!state || !this.member(state, player)) return fail(404, "room_not_found");
    const seat = this.seatOf(state, player), storage = this.ctx.storage;
    const before = sentBefore(storage, seat, message.client_id);
    if (before) return before.text === message.text ? ok({ message: before.message, tier: storedTier(storage) ?? "strangers" }) : fail(409, "idempotency_key_reused");
    const partner = this.partnerOf(state, player);
    if (partner === null || departed(storage, partner)) return fail(409, "room_partner_required");
    const tier = await this.typedTier(player, partner);
    const strangers = tier === "strangers";
    if (strangers && gate.under13 && !gate.unsafe) return fail(403, "chat_quick_only");
    // The partner's seat level for the suspicion record: "friends" reads as under 13 (or not yet answered), "all" as 13 or over.
    const target = typedLevels(storage)[seat === "host" ? "guest" : "host"];
    const refuse = (code: string) => ({ ...fail(422, code), stranger: strangers, ...(target === undefined ? {} : { target_under13: target !== "all" }) }) as unknown as Outcome<never>;
    if (gate.unsafe) return refuse("chat_unsafe");
    // Contact (links, apps, handles, 4 or more digits) is refused in every chat; asks only to strangers.
    if (gate.strict === "contact") return refuse("chat_filtered_contact");
    if (strangers && gate.strict !== null) return refuse("chat_filtered");
    // The same filter over this seat's last few messages with the new one: a handle sent in pieces, and short numbers
    // that add up to a phone number within a minute.
    const now = Date.now();
    const joined = strictHit([...recentTexts(storage, seat, now - TYPED_JOIN_MS, TYPED_JOIN_MESSAGES), message.text].join(" "), tier, false);
    if (joined === "contact" || phoneLike([...recentTexts(storage, seat, now - TYPED_NUMBER_MS, TYPED_NUMBER_MESSAGES), message.text].join(" "))) return refuse("chat_filtered_contact");
    if (strangers && joined !== null) return refuse("chat_filtered");
    // Friends too: every typed message is checked while a layer can (typed-chat-routes.ts).
    if (gate.checkWanted && !gate.checked) return fail(409, "chat_check_needed");
    return storage.transactionSync(() => {
      // The await above let another request in: the same message sent twice at once lands once.
      const raced = sentBefore(storage, seat, message.client_id);
      if (raced) return raced.text === message.text ? ok({ message: raced.message, tier }) : fail(409, "idempotency_key_reused");
      noteSeat(storage, seat, gate.under13 ? "friends" : "all", tier);
      return ok({ message: storeMessage(storage, seat, message.client_id, tier, message.text, Date.now(), message.place), tier });
    });
  }
  /**
   * POST /v2/rooms/<id>/chat/ready: marks the caller's seat as a typed chat reader ("all" once they answered 13 or over),
   * and answers every message they may see.
   */
  async typedChatReady(player: string, under13: boolean | null, safetyToken?: string): Promise<Outcome<TypedChatView>> {
    if (!flags.typedChat(this.env)) return fail(404, "not_found");
    const pair = await this.pairGate(player, safetyToken); if (!pair.ok) return pair;
    const state = this.read();
    if (!state || !this.member(state, player)) return fail(404, "room_not_found");
    const partner = this.partnerOf(state, player), storage = this.ctx.storage;
    const tier = partner === null ? storedTier(storage) ?? "strangers" : await this.typedTier(player, partner);
    const seat = this.seatOf(state, player);
    storage.transactionSync(() => noteSeat(storage, seat, under13 === false ? "all" : "friends", tier));
    return ok(typedChatView(storage, seat, 0, Date.now())!);
  }
  /** Operator, after a support age reset (typed-chat-routes.ts): the member's seat reads as friends only until they are ready again. */
  typedChatForget(player: string): boolean {
    const state = this.read();
    if (!state || !this.member(state, player)) return false;
    const storage = this.ctx.storage, seat = this.seatOf(state, player);
    storage.transactionSync(() => forgetSeat(storage, seat));
    return true;
  }
  /**
   * A typed chat report's room part (typed-chat-routes.ts): the partner's message, as the reporter may see it, is hidden
   * for the reporter at once, and its author and text come back for the report. Never answered to a phone.
   */
  async typedChatReport(player: string, id: number, safetyToken?: string): Promise<Outcome<{ author: string; text: string; at: number }>> {
    if (!flags.typedChat(this.env)) return fail(404, "not_found");
    const pair = await this.pairGate(player, safetyToken); if (!pair.ok) return pair;
    const state = this.read();
    if (!state || !this.member(state, player)) return fail(404, "room_not_found");
    const storage = this.ctx.storage;
    const hidden = storage.transactionSync(() => hideForReport(storage, this.seatOf(state, player), id, Date.now()));
    const author = hidden ? (hidden.seat === "host" ? state.host_id : state.guest_id) : null;
    return hidden && author ? ok({ author, text: hidden.text, at: hidden.at }) : fail(404, "chat_message_not_found");
  }
  /** GET /v2/rooms/<id>/presence for an ordinary room: the pair gate, then the partner's lease (presence.ts partnerLease). */
  async partnerPresence(player: string, safetyToken?: string): Promise<Outcome<PartnerLease>> {
    const gate = await this.pairGate(player, safetyToken); if (!gate.ok) return gate;
    return partnerLease(this.env, player, gate.value, () => this.safetyMembers(player));
  }
  // Premium turn admission memo; the policy lives in v2/host-access.ts.
  private readonly hostAccess = new HostAccessMemo();
  hostAccessAge(host: string): number | null { return this.hostAccess.age(host); }
  rememberHostAccess(host: string, verified: boolean): void { this.hostAccess.remember(host, verified); }
  private async project<T>(read: () => Outcome<T>): Promise<Outcome<T>> {
    try {
      return read();
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /** The live hint a change makes (live.ts), or null: the flag is off,. */
  private liveHintFrom(room: LiveRoomMembers): LiveHint | null {
    return flags.liveConnection(this.env) ? liveRoomHint(room) : null;
  }
  /**
   * After a committed change indexed() does not cover (a join, a redo request): the other member's room index gets
   * the room's new projection, with the live hint riding on it while the live socket is on (one call either way).
   */
  private announce(actor: string, room?: LiveRoomMembers | null): void {
    const members = room === undefined ? this.read() : room;
    const partner = members ? liveRecipient(members, actor) : null;
    if (members && partner) this.pushPartner(members, partner, this.liveHintFrom(members));
  }
  /** The partner's index row follows a change they did not make, so a row waiting on this member stays fresh without a live read (room-index.ts waitingFresh). */
  private pushPartner(room: LiveRoomMembers, partner: string, hint: LiveHint | null): void {
    pushRoomIndex(this.ctx, this.env, room.room_id, 2, [partner], member => this.projection(member), hint ? { to: partner, hint } : undefined);
  }
  async alarm(): Promise<void> {
    // The replay clock first (v2/replay-expiry.ts); the hints' final schedule then sets the next alarm.
    this.expiryKnown = false;
    try { await runReplayExpiry(this.ctx.storage, () => this.storedOrNull(), !flags.replayExpiryPaused(this.env), Date.now()); }
    catch (error) {
      // Never stuck: the clock tries again in an hour, and the hints still run and schedule it.
      logWarning("replay_expiry_failed", { code: logCode(error) });
      try { this.ctx.storage.transactionSync(() => { if (replayExpiryDue(this.ctx.storage) !== null) armReplayExpiry(this.ctx.storage, Date.now() + 3_600_000, true); }); } catch { /* the hints' schedule below still owns the alarm */ }
    }
    return deliverTurnHints(this.ctx.storage, this.env, () => this.read());
  }
  /** The live room or its replay-transfer record, null once erased. */
  private storedOrNull(): RoomStateV2 | TransferredRoom | null { return this.stored(); }
  /**
   * With the replay time limit on, a finished standalone room arms its clock the first time a member
   * reads it, polls it or reads its history after the run finished (the finishing turn's own reply is
   * followed by one); after the read, never in its way, and it never deletes. A room that is redone and
   * finishes again keeps the clock it had.
   */
  /**
   * `state` is the live room the read already holds, so an unfinished room's poll reads nothing more; a
   * finished one checks its clock once per instance (expiryKnown), so later polls read nothing more either.
   */
  private armOnRead(state?: RoomStateV2): void {
    if (this.expiryKnown || (state !== undefined && !finishedRoom(state)) || flags.replayExpiryPaused(this.env)) return;
    if (replayExpiryDue(this.ctx.storage) !== null) { this.expiryKnown = true; return; }
    if (!armable(this.ctx.storage, state ?? this.stored())) return;
    this.expiryKnown = true;
    this.ctx.waitUntil(this.ctx.storage.transaction(async () => {
      if (!armable(this.ctx.storage, this.stored())) return;
      if (armReplayExpiry(this.ctx.storage, Date.now() + REPLAY_KEEP_MS)) await scheduleNotifications(this.ctx.storage);
    }).catch(() => { this.expiryKnown = false; }));
  }
  /** This instance already knows the room's replay clock is armed (armOnRead); the alarm forgets it. */
  private expiryKnown = false;
  notificationEligible(player: string, hint: RoomHint): boolean {
    const state = this.read();
    if (!state || !turnHintEligible(this.ctx.storage, state, player, hint)) return false;
    if (hint.kind === "redo_accepted" || hint.kind === "redo_declined") return redoHintCurrent(this.ctx.storage, null, player, hint);
    if (hint.kind !== "redo_requested") return true;
    // A redo request's hint, or a start over's (the same push and opt in).
    try { return redoHintCurrent(this.ctx.storage, this.redoSource(state), player, hint) || redoHintCurrent(this.ctx.storage, startOverRequest(this.ctx.storage, this.position(state))?.source ?? null, player, hint); } catch { return false; }
  }
  inboxProjection(player: string) { return this.projection(player); }
  /** Binding only: the member's inbox projection with this room's clock, for their room index. */
  indexEntry(player: string) { return observeRoom(() => this.projection(player)); }
  /** A member's inbox projection; it carries the partner's name only while display names are on. */
  private projection(player: string) { return relayInboxProjection(this.ctx.storage, player, flags.displayNames(this.env), this.hard.run(this.ctx.storage) !== null); }
  /**
   * After a committed change, sends each member's projection to their room
   * index (room-index-sync.ts) when the room is now settled for its members
   * (finished, replay-transferred) or `reopened` says it may have been before
   * (a fork). A change in play with an `actor` pushes only the member who did
   * not act, whose row may be waiting on this change (room-index.ts
   * waitingFresh); the actor's own row reads live, as it is their turn there.
   *
   * With `actor`, the member who did not act also gets one live hint
   * (live.ts), riding on their index push; a held hint (`hold`) goes later and
   * marks their row changed when it lands (player.ts liveHint).
   */
  /** `hold`: takes the partner's live hint instead of sending it, for a change still in play (a duel room's turn, commit). */
  private indexed<T>(outcome: Outcome<T>, reopened = false, actor?: string, hold?: (held: PartnerHint) => void): Outcome<T> {
    const live = actor !== undefined && flags.liveConnection(this.env);
    if (!outcome.ok) return outcome;
    const state = this.stored();
    if (!state) return outcome;
    const partner = actor === undefined ? null : liveRecipient(state, actor);
    const hint = live && partner ? this.liveHintFrom(state) : null;
    const project = (player: string) => this.projection(player);
    if (reopened || memberStateOf(project(state.host_id)) !== "in_play") {
      pushRoomIndex(this.ctx, this.env, state.room_id, 2, [state.host_id, state.guest_id], project, hint && partner ? { to: partner, hint } : undefined);
    } else if (hint && hold && partner) hold({ to: partner, hint });
    else if (partner) this.pushPartner(state, partner, hint);
    return outcome;
  }
  /** Whether this member's chapter has a stage left (or waits for a friend), is finished (archived replays too), or is gone. */
  memberRoomState(player: string): MemberRoomState { return memberStateOf(relayInboxProjection(this.ctx.storage, player)); }
  resolvesInvitation(inviteCode: string): boolean {
    return this.ctx.storage.sql.exec("SELECT 1 AS found FROM room WHERE id=1 AND (json_extract(data,'$.invite_code')=? OR json_extract(data,'$.deleted') IS 1 OR json_extract(data,'$.replay_transfer_version') IN (1,2))", inviteCode).toArray().length > 0;
  }
  /** Stage count of this room's chapter (2 when absent or unknown); used only to keep stage-digit errors unchanged. */
  stageCount(): number { const state = this.stored(); if (!state) return 2; try { return chapter(state).stages.length; } catch { return 2; } }
  private read(): RoomStateV2 | null {
    const raw = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM room WHERE id=1").toArray()[0];
    if (!raw) return null;
    const value = parseRoom(raw.data);
    return value.deleted || value.replay_transfer_version === 1 || value.replay_transfer_version === 2 ? null : value as RoomStateV2;
  }
  private member(state: Pick<RoomStateV2, "host_id" | "guest_id">, player: string): boolean { return isMember(this.ctx.storage, state, player); }
  /** The live room or its replay-transfer record, for anyone; not a membership check. */
  private stored(): RoomStateV2 | TransferredRoom | null { return this.read() ?? transferredRoom(this.ctx.storage); }
  /** The stored room as `player` may see it: null unless they are a member (room-departure.ts isMember). */
  private memberView(player: string): RoomStateV2 | TransferredRoom | null {
    const state = this.stored();
    return state && this.member(state, player) ? state : null;
  }
  private unavailable(player: string): Outcome<never> {
    const archived = transferredRoom(this.ctx.storage);
    return archived && this.member(archived, player) ? fail(410, "replay_transferred") : fail(404, "room_not_found");
  }
  /**
   * The redo source names the stage's latest turn: its hash, the member who played it (asked to agree) and the member
   * whose turn is next (who asks). Before open turns the latest is always the first turn, played by the stage's first player.
   */
  private redoSource(state: RoomStateV2): RedoSource | null {
    const stage = chapter(state).stages[state.stage_index];
    if (!state.guest_id || !state.a_turn_id || !stage) return null;
    const latest = this.latestTurn(state)!, next = this.nextPlayer(state, state.guest_id);
    return { room_id: state.room_id, revision: state.revision, branch: state.branch, stage_index: state.stage_index,
      a_hash: latest.recording_hash, first_player_id: next === state.host_id ? state.guest_id : state.host_id, second_player_id: next! };
  }
  /** Open turns (open-turns.ts): the current stage's accepted turns, ids and hashes, turn 1 first; reads one row for turn 1 only. */
  private stageTurns(state: RoomStateV2): { turn_id: string; recording_hash: string }[] {
    if (!state.a_turn_id) return [];
    return [{ turn_id: state.a_turn_id, recording_hash: this.turn(state.a_turn_id).recording_hash }, ...(state.open_stage?.passes ?? [])];
  }
  /** The stage's latest accepted turn (id and hash), or null before its first. */
  private latestTurn(state: RoomStateV2): { turn_id: string; recording_hash: string } | null {
    const pass = state.open_stage?.passes.at(-1);
    return pass ?? (state.a_turn_id ? { turn_id: state.a_turn_id, recording_hash: this.turn(state.a_turn_id).recording_hash } : null);
  }
  /** The number of the stage's next turn (1 based). */
  private nextTurn(state: RoomStateV2): number { return state.a_turn_id ? 2 + (state.open_stage?.passes.length ?? 0) : 1; }
  /** Whose turn is next: odd turns the stage's first player's, even turns the other member's (`guest` may stand in for a missing guest). */
  private nextPlayer(state: RoomStateV2, guest: string | null = state.guest_id): string | null {
    const stage = chapter(state).stages[state.stage_index]; if (!stage) return null;
    return turnSlot(firstSlot(chapter(state).open_turns, stage, state.checkpoint), this.nextTurn(state)) === "p0" ? state.host_id : guest;
  }
  /** What an open turns member reads beside the room (OpenTurnsView); `first` is the stage's turn 1 as stored, already read. */
  private openView(state: RoomStateV2, first: RecordingV2 | null, player?: string): OpenTurnsView | undefined {
    const open = chapter(state).open_turns; if (!open) return undefined;
    const stage = state.stage_index, complete = stage >= open.caps.length, turn = complete ? 0 : this.nextTurn(state);
    const passes = state.open_stage?.passes ?? [], latest = passes.at(-1);
    const closing = this.closingTurn(state);
    return { turn, cap: complete ? 0 : open.caps[stage], must_finish: !complete && mustFinish(open, stage, turn), pass_bytes: complete ? 0 : open.recording_bytes,
      turn_hashes: first ? [first.recording_hash, ...passes.map(pass => pass.recording_hash)] : [], newest: latest ? this.turn(latest.turn_id) : first,
      closing: closing ? this.turn(closing.turn_id) : null, wanted: player === undefined ? [] : this.wanted(state, player) };
  }
  /** The unchanged poll's `wanted`: only on open turns, only when the other member asked for turns this phone may hold. */
  private wantedField(state: RoomStateV2, player: string): { wanted?: string[] } {
    if (!chapter(state).open_turns) return {};
    const wanted = this.wanted(state, player);
    return wanted.length ? { wanted } : {};
  }
  /** Whether this instance knows the room has no turn send-back tables (turn-copies.ts), so a poll reads nothing for them. */
  private copiesAbsent = false;
  /** The turns the other member asked for that `player`'s phone may send back (turn-copies.ts wantedBy); [] almost always. */
  private wanted(state: RoomStateV2, player: string): string[] {
    if (this.copiesAbsent) return [];
    const wanted = wantedBy(this.ctx.storage, this.partnerOf(state, player));
    if (wanted === null) { this.copiesAbsent = true; return []; }
    return wanted;
  }
  /**
   * Turn send-back (turn-copies.ts; WIRE.md section 9), one request each, after the pair gate: "want" asks for turns
   * by hash, "send" brings the other member's wanted turns back from this phone (a turn body, turn-wire.ts), "ack" says
   * this phone holds them again. Open turns rooms only, standalone only; no revision moves.
   */
  async turnCopies(player: string, action: "want" | "send" | "ack", body: unknown, safetyToken?: string): Promise<Outcome<unknown>> {
    try {
      const gate = await this.pairGate(player, safetyToken); if (!gate.ok) return gate;
      const state = this.read();
      if (!state || !this.member(state, player)) return this.unavailable(player);
      if (!chapter(state).open_turns) return fail(409, "open_turns_only");
      const other = this.partnerOf(state, player);
      if (action === "send") {
        const sent = parseSent(await decodeTurnBody(body as TurnBody, MAX_TURN_BODY_BYTES)), records: RecordingV2[] = [];
        // Each a whole packed turn of this chapter whose hash it carries; anything else refuses the whole request.
        for (const value of sent) records.push(await recordingV2(value, state));
        return ok(this.ctx.storage.transactionSync(() => keepCopies(this.ctx.storage, other, records, this.compress())));
      }
      const hashes = parseAsked(body);
      const answer = this.ctx.storage.transactionSync(() => action === "want" ? askCopies(this.ctx.storage, player, hashes) : acknowledgeCopies(this.ctx.storage, player, other, hashes));
      if (action === "want") this.copiesAbsent = false;
      return ok(answer);
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /**
   * A finished open turns room's run as `player`'s phone sends it from its own copy (WIRE.md section 10): a turn body
   * holding `{ schema_version: 1, checkpoint }`, the final checkpoint with every stage's turns nested again. It is a run
   * only when it is exactly this room's: each stage's checkpoint is its pair row's, each turn hashes to that checkpoint's
   * turn_hashes (every turn checked whole), and the chain ends at the chapter's start (leaderboards/run.ts openRoomRun).
   * Null when it is not a run a board takes. Reads the lineage's pair rows.
   * A duel room's run is also its duel's (duels/turn-hook.ts roomNote): the checked run fills the other pair's empty
   * copy (duels/their-run.ts fillTheirRun), and with `duel` (the route's DUEL_RUN_CHECKS) the answer carries the duel's
   * note at the room as it is, with this run as its proof for the replay check, for the route to send to the board.
   */
  async postedRun(player: string, body: TurnBody, looks: boolean, duel = false): Promise<Outcome<{ run: LeaderboardRun | null; duel?: { link: DuelLink; made: DuelNote } }>> {
    try {
      const state = this.read();
      if (!state || !this.member(state, player)) return this.unavailable(player);
      const selected = chapter(state);
      if (!selected.open_turns) return fail(409, "open_turns_only");
      if (state.stage_index !== selected.stages.length || !state.guest_id) return ok({ run: null });
      const input = object(await decodeTurnBody(body, MAX_TURN_BODY_BYTES)); exact(input, ["schema_version", "checkpoint"]);
      if (input.schema_version !== 1) return fail(422, "invalid_run");
      const lineage = state.completed_pair_ids.map(id => this.pairCheckpoint(id));
      const nested = await openRoomRun(input.checkpoint, lineage, initialCheckpoint(state), value => recordingV2(value, state));
      if (!nested) return fail(422, "run_mismatch");
      // Encoded once, for the board and the duel alike.
      const proof = await encodeProof(nested), room = this.view(state, player, false);
      const run = await roomRun({ ...room, checkpoint: nested }, looks ? pairLooks(this.ctx.storage, state.host_id, state.guest_id) : undefined, async () => proof, true);
      if (run) run.reactions = roomReactions(this.ctx.storage, nested);
      const link = duelLink(this.ctx.storage);
      if (!link) return ok({ run });
      fillTheirRun(this.ctx.storage, state.branch, proof);
      const made = duel ? await roomNote(room, link, this.duelProgress(state), undefined, async () => ({ proof })) : null;
      return ok({ run, ...(made?.proof ? { duel: { link, made } } : {}) });
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /** Closing turns this instance already knows are fingerprints (`<turn id>:<hash>`): a fingerprint never turns full again, so polls skip the row. */
  private readonly fingerprinted = new Set<string>();
  /**
   * Open turns: the lineage's last closing turn while its row is still full (the member who did not play it has not
   * acknowledged it), with who played it and when; null otherwise. Reads one row's small columns, once per instance
   * after the room learns it is a fingerprint. A fingerprint is always stored as text, so the row's own type says.
   */
  private closingTurn(state: RoomStateV2): { turn_id: string; player_id: string; accepted_revision: number; memo: string } | null {
    if (!state.completed_pair_ids.length || !chapter(state).open_turns) return null;
    const [branch, stage] = state.completed_pair_ids.at(-1)!.slice(1).split("-").map(Number), hashes = state.checkpoint.turn_hashes ?? [];
    if (hashes.length < 2) return null;
    const turn_id = turnId(branch, stage, hashes.length), memo = `${turn_id}:${hashes.at(-1)}`;
    if (this.fingerprinted.has(memo)) return null;
    const row = this.ctx.storage.sql.exec<{ player_id: string; accepted_revision: number; full: number }>(
      "SELECT player_id,accepted_revision,(typeof(data)='blob' OR instr(data,'\"packed\":')>0) AS full FROM turns WHERE turn_id=?", turn_id).toArray()[0];
    if (!row?.full) { this.fingerprinted.add(memo); return null; }
    return { turn_id, player_id: row.player_id, accepted_revision: row.accepted_revision, memo };
  }
  /**
   * The member who did not play the lineage's last closing turn holds it once they name a revision at or past it (their
   * poll's known room, or their next turn's base revision): its row becomes its fingerprint. One row write, no revision.
   */
  private acknowledgeClosing(state: RoomStateV2, player: string, revision: number): void {
    const closing = this.closingTurn(state);
    if (!closing || closing.player_id === player || revision < closing.accepted_revision) return;
    this.toFingerprint(closing.turn_id, this.turn(closing.turn_id));
    this.fingerprinted.add(closing.memo);
  }
  /** A stored turn becomes its fingerprint (open-turns.ts), kept as text. */
  private toFingerprint(id: string, recording: RecordingV2): void {
    if (!isFingerprint(recording)) this.ctx.storage.sql.exec("UPDATE turns SET data=? WHERE turn_id=?", storedTurn(fingerprint(recording), false), id);
  }
  /** The checkpoint a lineage pair reached, read from its row: open turns checkpoints nest nothing, so an earlier stage's comes from its pair. */
  private pairCheckpoint(pairId: string): CheckpointV2 {
    const row = this.ctx.storage.sql.exec<{ data: RowData }>("SELECT data FROM pairs WHERE pair_id=?", pairId).toArray()[0];
    if (!row || isStub(row.data)) throw new ApiError(500, "checkpoint_chain_broken");
    return parseRow<PairV2>(row.data).checkpoint;
  }
  /** Each finished stage's time this instance already worked out, by pair id: a lineage pair's row and turns never change. */
  private readonly stageTimes = new Map<string, { time: number; extras: number } | null>();
  /**
   * A duel room's time at `room` (duels/ticks.ts), from the room alone. A published rules checkpoint nests its turns,
   * so it is walked as a board run is. An open turns room's checkpoints nest nothing: each finished stage's time comes
   * from its stored turn headers (fingerprints keep duration, catch assistance and hand-off tick), each turn found by
   * its id and matched to the hash its pair's checkpoint names, timed by the board's own rule (leaderboards/run.ts
   * stageShares), so the time is the one the board gives the same run. Reads each stage's turn rows once per instance,
   * and nothing for a stage it already timed. Null when a row is missing or a turn is assisted.
   */
  private duelProgress(room: Pick<RoomStateV2, "level_id" | "level_version" | "definition_hash" | "checkpoint" | "completed_pair_ids">): RunProgress | null {
    try {
      const selected = chapter(room);
      if (!selected.open_turns) return runProgress(room.checkpoint, selected.stages.length);
      const times: number[] = [], extras: number[] = [];
      for (const [index, pairId] of room.completed_pair_ids.entries()) {
        let stage = this.stageTimes.get(pairId);
        if (stage === undefined) { stage = this.stageTime(pairId, index); this.stageTimes.set(pairId, stage); }
        if (stage === null) return null;
        times.push(stage.time); extras.push(stage.extras);
      }
      return stageProgress(times, selected.stages.length, extras);
    } catch { return null; }
  }
  /**
   * A completed stage's time and tries for stage pay (pollen/turn-facts.ts `stage`): its turns' shares of the open turns
   * timeline (stageShares, assisted turns included, as catch assistance counts everywhere else) and the restarts the phones
   * told; with FISH_POLLEN also what each member's catches in it sell for (pollen/fishing.ts; nothing when no rod was worn).
   * `closing` is the turn being committed, already inserted; the earlier ones are read from their rows, once. Never throws.
   */
  private stageFacts(ids: readonly string[], closing: RecordingV2): { stage: { ticks: number; tries: number | null }; fish?: number; partner_fish?: number } {
    let ticks = closing.duration_ticks, fish = 0, partner_fish = 0;
    try {
      const turns = [...ids.slice(0, -1).map(id => this.turn(id)), closing];
      if (fishPayOn(this.env)) {
        const worth = (own: boolean) => stageFish(turns.filter(turn => (turn.player_slot === closing.player_slot) === own));
        fish = worth(true); partner_fish = worth(false);
      }
      const total = stageShares(turns).reduce((sum, share) => sum + share, 0);
      if (Number.isSafeInteger(total) && total >= 0) ticks = total;
    } catch { /* the closing turn's own time, and no catches */ }
    return { stage: { ticks, tries: stageTries(this.ctx.storage, ids) }, ...(fish > 0 ? { fish } : {}), ...(partner_fish > 0 ? { partner_fish } : {}) };
  }
  /** One finished open turns stage's time and its extras (retries and extra turns, duels/ticks.ts stageProgress), or null when its turns are not the ones its pair names or one is assisted. */
  private stageTime(pairId: string, index: number): { time: number; extras: number } | null {
    const [branch, stage] = pairId.slice(1).split("-").map(Number), hashes = this.pairCheckpoint(pairId).turn_hashes ?? [];
    if (stage !== index || !hashes.length) return null;
    const turns = hashes.map((_hash, at) => this.turn(turnId(branch, stage, at + 1))).filter((turn, at) => turn.recording_hash === hashes[at]);
    if (turns.length !== hashes.length || turns.some(turn => turn.catch_assistance !== false || !Number.isSafeInteger(turn.duration_ticks) || turn.duration_ticks < 1)) return null;
    // A second each (duels/rules.ts RETRY_PENALTY_TICKS) for every turn after the stage's second (a clean stage has two) and every retry the phones told.
    const ids = hashes.map((_hash, at) => turnId(branch, stage, at + 1));
    return { time: stageShares(turns).reduce((sum, share) => sum + share, 0), extras: Math.max(0, turns.length - 2) + retriesOf(this.ctx.storage, ids) };
  }
  redo(player: string, value?: unknown, deviceHash?: string): Promise<Outcome<RedoState>> { return this.redoInternal(player, value, deviceHash); }
  /**
   * GET and POST /v2/rooms/<id>/redo for a standalone request: the router's pair gate runs here, in this one
   * call with the caller's safety token.
   */
  /** `version` 2 (POLL_REDO_HEADER "2"): a read answers RedoStateV2, with the room's start over request and Play my turn again. */
  redoGated(player: string, value: unknown, deviceHash: string | undefined, safetyToken: string | undefined, version = 1, namesRefusal = false): Promise<Outcome<RedoState | RedoStateV2>> { return this.redoInternal(player, value, deviceHash, { token: safetyToken }, version, namesRefusal); }
  private async redoInternal(player: string, value?: unknown, deviceHash?: string, gated?: { token?: string }, version = 1, namesRefusal = false): Promise<Outcome<RedoState>> {
    try {
      if (gated) { const gate = await this.pairGate(player, gated.token); if (!gate.ok) return gate; }
      const observed = this.read();
      if (!observed || !this.member(observed, player)) return this.unavailable(player);
      if (!gated && await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      // A public duel's phone names its partner by a stand-in (duels/public-mask.ts); the redo source holds the ids.
      const shown = value === undefined ? value : unmaskRedo(value, roomMasks(this.ctx.storage, observed).duel_masks ?? null);
      const input = value === undefined ? null : await parseRedoMutation(shown);
      if (deviceHash !== undefined && !await this.env.PLAYERS.getByName(player).authorize(deviceHash)) return fail(401, "invalid_auth");
      // Only a change reaches the partner live; a retried or repeated request sends nothing.
      let changed = false;
      const outcome = await this.ctx.storage.transaction(async () => {
        const state = this.read();
        if (!state || !this.member(state, player)) return this.unavailable(player);
        const source = this.redoSource(state);
        // A public duel's redo reply carries its masks too, so the Worker shows the partner's stand-in in it.
        if (!input) return ok({ ...(version >= 2 ? redoStateV2(this.ctx.storage, source, this.position(state), this.replaceOpen(state, player, source)) as unknown as RedoState : redoState(this.ctx.storage, source)),
          ...roomMasks(this.ctx.storage, state) });
        if (this.hard.run(this.ctx.storage)) return fail(409, "hard_run_no_redo");
        // A start over names the live checkpoint where a redo names the first turn (redo-control.ts startOverSource).
        const over = isStartOver(input.source, state.checkpoint);
        if (over && input.action === "request") { const refused = this.startOverRefused(state); if (refused) return refused; }
        // The asker hears it at once, rather than the friend who would agree (fork).
        const stuck = !over && source && input.action === "request" ? this.goBackRefused(state, namesRefusal) : null;
        if (stuck) return stuck;
        const target = over ? startOverSource(this.position(state), input.source.second_player_id) : source;
        // Only a first request reaches the partner.
        const before = target === null ? null : redoState(this.ctx.storage, target).request;
        const first = input.action === "request" && target !== null && before === null;
        const mutated = mutateRedo(this.ctx.storage, target, player, input);
        changed = mutated.ok && canonicalJson(mutated.value.request) !== canonicalJson(before);
        const result = mutated.ok ? ok({ ...mutated.value, ...roomMasks(this.ctx.storage, state) }) : mutated;
        if (first && result.ok && result.value.request?.status === "pending" &&
          queueRedoHint(this.ctx.storage, this.env, "relay", state, target.first_player_id, result.value.request.request_id)) await scheduleGameplayNotifications(this.ctx.storage);
        // A redo kept (declined) tells the asker once, in the app and as a push; a start over's answer shows in the room.
        if (!over && target !== null && input.action === "decline" && before?.status === "pending" && result.ok && result.value.request?.status === "declined" &&
          queueRedoHint(this.ctx.storage, this.env, "relay", state, target.second_player_id, result.value.request.request_id, "redo_declined")) await scheduleGameplayNotifications(this.ctx.storage);
        return result;
      });
      if (input && outcome.ok && changed) this.announce(player);
      return outcome;
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /** A start over may be asked in a standalone room still in play with something to undo; never in a duel. */
  private startOverRefused(state: RoomStateV2): Outcome<never> | null {
    if (duelLink(this.ctx.storage) || state.stage_index >= chapter(state).stages.length) return fail(409, "start_over_unavailable");
    if (state.stage_index === 0 && !state.a_turn_id) return fail(409, "nothing_to_fork");
    return anyDeparture(this.ctx.storage) ? fail(409, "room_member_left") : null;
  }
  private unsupported(state: RoomStateV2): Outcome<never> | null {
    try { chapter(state); return null; } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  private turn(id: string): RecordingV2 {
    return parseRow<RecordingV2>(this.ctx.storage.sql.exec<StoredTurn>("SELECT data,player_id,accepted_revision FROM turns WHERE turn_id=?", id).one().data);
  }
  /** Whether this room writes its rows deflated now (row-codec.ts). */
  private compress(): boolean { return compressRows(this.env); }
  /** `note`: false for a commit's own check, which hands nothing to the phone (noteSeen). */
  private view(state: RoomStateV2, player: string, note = true): RoomSnapshotV2 {
    // The open stage's own record stays inside; its reader's view is open_turns.
    const { invite_code, open_stage: _openStage, ...safe } = state; void _openStage;
    const stage = chapter(state).stages[state.stage_index];
    // Open turns: the stage's first pip is the one its checkpoint names (open-turns.ts firstSlot).
    const firstPip = stage ? firstSlot(chapter(state).open_turns, stage, state.checkpoint) : null;
    const first = !stage ? null : firstPip === "p0" ? state.host_id : state.guest_id;
    const second = !stage ? null : firstPip === "p0" ? state.guest_id : state.host_id;
    const hard = this.hard.run(this.ctx.storage), link = duelLink(this.ctx.storage);
    const recordingA = state.a_turn_id ? this.turn(state.a_turn_id) : null;
    // A commit's own check reads no open turns view: it hands nothing to the phone, and the view reads the full turns.
    const open = note ? this.openView(state, recordingA, player) : undefined;
    // Odd turns are the first player's, even turns the other's; before open turns that is a then b.
    const active = !stage ? null : this.nextTurn(state) % 2 === 1 ? first : second;
    // Every read that hands the latest turn to the member who plays next passes here: from then on it is never replaced (replaceLatestTurn).
    const latest = state.open_stage?.passes.at(-1) ?? (recordingA ? { turn_id: state.a_turn_id!, recording_hash: recordingA.recording_hash } : null);
    if (note && latest && player === active && !hard && !link) this.noteSeen(latest.turn_id, latest.recording_hash);
    return { ...safe, ...(player === state.host_id ? { invite_code } : {}), ...(hard ? { hard } : {}), ...(link ? { duel: true as const } : {}),
      ...roomMasks(this.ctx.storage, state), api_version: 2,
      active_role: !stage ? "complete" : state.a_turn_id ? "b" : "a", first_player_id: first,
      active_player_id: active,
      player_slot: player === state.host_id ? "p0" : "p1", stage_id: stage?.id ?? "",
      // Open turns: turn 1 only as its fingerprint; the full turns are open_turns.newest and open_turns.closing.
      recording_a: open && recordingA ? fingerprint(recordingA) : recordingA, validation: "structural_client_replay_required", ...(open ? { open_turns: open } : {}) };
  }
  /** The seen note for a standalone room's first turn (redo-control.ts noteTurnSeen). */
  private noteSeen(turnId: string, aHash: string): void {
    if (turnSeen(this.ctx.storage, turnId, aHash)) return;
    noteTurnSeen(this.ctx.storage, turnId, aHash);
  }
  /** The room's place for a start over request (redo-control.ts startOverSource). */
  private position(state: RoomStateV2): RoomPosition {
    return { room_id: state.room_id, revision: state.revision, branch: state.branch, stage_index: state.stage_index, checkpoint_hash: state.checkpoint.checkpoint_hash, host_id: state.host_id, guest_id: state.guest_id };
  }
  /**
   * Room for one more branch: the fork's own limit (MAX_BRANCHES, the chapter's max_branches, offloaded attempts not
   * counted). `quick` (a poll's answer) reads no rows: the branch numbers only, and the save checks the rest.
   */
  private branchRoom(state: RoomStateV2, quick = false): boolean {
    const limit = Math.min(MAX_BRANCHES, chapter(state).max_branches ?? MAX_BRANCHES);
    if (state.branch + 1 >= MAX_BRANCHES) return false;
    if (quick) return state.branch + 2 <= limit || state.branch + 2 - this.firstHeldBranch(state) <= limit;
    return this.capacity() && state.branch + 2 - offloadedCount(this.ctx.storage) - this.firstHeldBranch(state) <= limit;
  }
  /** The oldest branch with a turn: 0 in any room never started over (wipeRun), else the branch the run began again on. */
  private firstHeldBranch(state: RoomStateV2): number {
    const first = this.ctx.storage.sql.exec<{ b: number | null }>("SELECT MIN(CAST(substr(turn_id,2,instr(turn_id,'-')-2) AS INTEGER)) AS b FROM turns").one().b;
    return first ?? state.branch;
  }
  /**
   * Start over, agreed: everything of the run goes, inside the fork's one transaction, so a crash or a retry finds the old
   * run or a clean room, never a mix. Gone: every turn, pair, branch's attempt record, receipt, photo, photo delivery,
   * pair reaction, try count, face and run reaction, and the redo and start over requests. Kept: the room and its two
   * members, the member names and looks, and the Pollen facts of turns already paid (pollen/turn-facts.ts), so a turn
   * played again never pays twice. The caller then rewinds to the first stage and saves the fork's receipt.
   */
  private wipeRun(runFrom: number): void {
    const storage = this.ctx.storage;
    storage.sql.exec("DELETE FROM turns"); storage.sql.exec("DELETE FROM pairs"); storage.sql.exec("DELETE FROM operations");
    storage.sql.exec("DELETE FROM photos"); storage.sql.exec("DELETE FROM photo_operations"); clearDelivery(storage);
    clearPairReactions(storage);
    clearAttempts(storage);
    clearTurnTries(storage); clearEndReactions(storage); clearRunReactions(storage); clearTurnCopies(storage); this.copiesAbsent = true;
    clearRedoRequests(storage, runFrom);
  }
  /** Goes back to `stageIndex` on a new branch, keeping every earlier attempt; the caller moves the revision. */
  private rewind(state: RoomStateV2, stageIndex: number): void {
    // Every checkpoint nests its predecessor exactly, so the fork point comes from the live checkpoint; an open turns
    // checkpoint nests nothing, so it comes from the lineage's pair row.
    state.checkpoint = stageIndex === 0 ? initialCheckpoint(state) : chapter(state).open_turns ? this.pairCheckpoint(state.completed_pair_ids[stageIndex - 1]) : checkpointAt(state.checkpoint, stageIndex);
    state.completed_pair_ids = state.completed_pair_ids.slice(0, stageIndex); state.a_turn_id = null; delete state.open_stage;
    state.stage_index = stageIndex; state.branch++;
  }
  /**
   * Whether `player` may play their saved first turn again now (read by every waiting poll, so its cheapest checks go
   * first): a room in play (not hard, not a duel), they
   * played its first turn, the friend's phone has not fetched it, nobody left, and the room has a branch to spare.
   */
  private replaceOpen(state: RoomStateV2, player: string, source: RedoSource | null): boolean {
    return source !== null && source.first_player_id === player && !turnSeen(this.ctx.storage, this.latestTurn(state)!.turn_id, source.a_hash) && !this.hard.run(this.ctx.storage) &&
      !duelLink(this.ctx.storage) && !anyDeparture(this.ctx.storage) && this.branchRoom(state, true) && this.copyRoom(state, true);
  }
  /**
   * Play my turn again, at its save (commitTurn with `replaces`): the room goes back to the start of this stage on a
   * new branch, as a fork does, in the same transaction that takes the new turn, so the old turn stays until the new
   * one is accepted and stays in the room's history after. Refused once the friend's phone has the old turn.
   * Open turns: the turns before the replaced one come along, copied onto the new branch, so each branch holds every
   * turn it plays and its history stands alone.
   */
  private replaceLatestTurn(state: RoomStateV2, player: string, replaces: string): Outcome<never> | null {
    if (this.hard.run(this.ctx.storage)) return fail(409, "hard_run_no_redo");
    if (duelLink(this.ctx.storage)) return fail(409, "self_redo_unavailable");
    if (anyDeparture(this.ctx.storage)) return fail(409, "room_member_left");
    const source = this.redoSource(state), latest = this.latestTurn(state);
    if (!source || !latest || source.first_player_id !== player || source.a_hash !== replaces) return fail(409, "redo_source_changed");
    if (turnSeen(this.ctx.storage, latest.turn_id, source.a_hash)) return fail(409, "turn_already_seen");
    if (!this.branchRoom(state) || !this.copyRoom(state)) return fail(409, "room_history_full");
    this.takeBackLatest(state);
    stubReleased(this.ctx.storage, state);
    return null;
  }
  /** The stage's latest turn goes, on a new branch, and the turns before it come along: Play my turn again at its save, and a redo the friend agreed to. */
  private takeBackLatest(state: RoomStateV2): void {
    const kept = this.stageTurns(state).slice(0, -1);
    this.rewind(state, state.stage_index);
    this.copyTurns(state, kept);
  }
  /**
   * Why a redo cannot take the latest turn back, or null when it can. The room needs a branch and rows to spare, and the
   * turn before it, which becomes the newest and which every phone reads in full, must still be full here. It is, but for
   * one played before rooms kept two (commitTurn) or one a redo uncovered: `namesRefusal` (v2/routes.ts
   * REDO_REFUSALS_HEADER) says that turn cannot be played again, else the room's history reads as full, as ever.
   * Asked at the request, so the asker hears a refusal, and again at the fork.
   */
  private goBackRefused(state: RoomStateV2, namesRefusal: boolean): Outcome<never> | null {
    if (!this.branchRoom(state) || !this.copyRoom(state)) return fail(409, "room_history_full");
    const before = this.stageTurns(state).at(-2);
    return before && isFingerprint(this.turn(before.turn_id)) ? fail(409, namesRefusal ? "turn_not_replayable" : "room_history_full") : null;
  }
  /** One accepted turn's row, in its stored form (row-codec.ts; a fingerprint always as text); one past MAX_ROW_BYTES throws turn_too_large. */
  private insertTurn(id: string, player: string, revision: number, recording: RecordingV2): void {
    this.ctx.storage.sql.exec("INSERT INTO turns VALUES (?,?,?,?)", id, player, revision, storedTurn(recording, this.compress()));
  }
  /** Room in the turns table for the turns a replacement copies onto its new branch (`quick`: the poll's answer, no row read). */
  private copyRoom(state: RoomStateV2, quick = false): boolean {
    const copies = state.open_stage?.passes.length ?? 0;
    return copies === 0 || quick || this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM turns").one().n + copies + 1 <= MAX_TURNS;
  }
  /**
   * Open turns: `kept` (the stage's turns before the one that goes) again on the new branch, same records and members, as its
   * turns 1 on, each with its tries and reactions. A full turn moves: the branch left behind keeps its fingerprint.
   */
  private copyTurns(state: RoomStateV2, kept: { turn_id: string; recording_hash: string }[]): void {
    if (!kept.length) return;
    const passes: OpenStage["passes"] = [];
    kept.forEach((turn, index) => {
      const row = this.ctx.storage.sql.exec<StoredTurn>("SELECT data,player_id,accepted_revision FROM turns WHERE turn_id=?", turn.turn_id).one();
      const id = turnId(state.branch, state.stage_index, index + 1), recording = parseRow<RecordingV2>(row.data);
      this.insertTurn(id, row.player_id, row.accepted_revision, recording);
      this.toFingerprint(turn.turn_id, recording);
      for (const copy of [copyTries, copyEndReaction, copyRunReactions]) copy(this.ctx.storage, turn.turn_id, id);
      if (index === 0) state.a_turn_id = id; else passes.push({ turn_id: id, recording_hash: turn.recording_hash });
    });
    state.open_stage = { passes };
  }
  /** Whether this room takes quick chat now: both seats noted it (v2/chat-rooms.ts) and the flag is on. */
  private chatOn(): boolean { return flags.chatEnabled(this.env) && chatRoom(this.ctx.storage); }
  private seatOf(state: { host_id: string }, player: string): Seat { return player === state.host_id ? "host" : "guest"; }
  private partnerOf(state: { host_id: string; guest_id: string | null }, player: string): string | null {
    return player === state.host_id ? state.guest_id : state.host_id;
  }
  /** A room view with what the member asked for beside it (Beside). */
  private withBeside(view: RoomSnapshotV2, state: RoomStateV2, player: string, wanted: Beside): RoomSnapshotV2 {
    return wanted.faces || wanted.names || wanted.tracks || wanted.looks || wanted.packed || wanted.chat || wanted.abilities || wanted.personality || wanted.typed !== undefined ? { ...view, ...this.beside(state, player, wanted) } : view;
  }
  /** The optional fields a room read or a turn reply carries beside the room. */
  private beside(state: { host_id: string; guest_id: string | null }, player: string, wanted: Beside): BesideFields {
    const partner = this.partnerOf(state, player);
    const packs = wanted.packs ?? 0;
    if (wanted.chat && flags.chatEnabled(this.env)) noteChatSeat(this.ctx.storage, player === state.host_id ? "host" : "guest");
    return { ...(wanted.faces ? { end_reactions: endReactionsView(this.ctx.storage, partner, packs, wanted.chat) } : {}), ...(wanted.names ? { partner_name: memberName(this.ctx.storage, partner) } : {}),
      ...(wanted.tracks ? { run_reactions: partnerTrack(this.ctx.storage, partner, packs) } : {}),
      ...(wanted.looks ? { partner_look: memberLook(this.ctx.storage, partner), turn_looks: turnLooks(this.ctx.storage, partner) } : {}),
      ...(wanted.packed && packedRoom(this.ctx.storage) ? { packed_recordings: true as const } : {}),
      ...(wanted.chat && this.chatOn() ? { chat_room: true as const } : {}),
      ...this.abilityWord(state, player, wanted),
      ...(wanted.personality && partner !== null ? partnerPersonalityField(this.ctx.storage, this.seatOf(state, partner)) : {}),
      ...(wanted.typed !== undefined && flags.typedChat(this.env) ? { typed_chat: typedChatView(this.ctx.storage, this.seatOf(state, player), wanted.typed, Date.now())! } : {}) };
  }
  private write(state: RoomStateV2): void {
    state.updated_at = new Date().toISOString();
    this.ctx.storage.sql.exec("UPDATE room SET data=? WHERE id=1", storedRoom(state, this.compress()));
  }
  /**
   * `name`: the host's display name while names are on (display-names.ts recordMemberName); undefined writes nothing.
   * `pollen`: the host's Full Journey end while Pollen earning is on (pollen/turn-facts.ts recordMember); undefined writes nothing.
   * `look`: the host's look while looks are on (pollen/room-looks.ts recordMemberLook); undefined writes nothing.
   * `duel`: the duel this room is made for (duels/room-link.ts); a retry must name the same one.
   * `packedReader`: the host's phone reads packed recordings (v2/packed-rooms.ts).
   * `abilityReader`: the host's phone reads the second set of abilities (v2/ability-rooms.ts).
   * `masks`, `publicFacts`: a match queue room's stand-ins and what the queue knew of the pair (v2/public-room.ts).
   * `personality`: the host's header as sent (member-personality.ts recordPersonality).
   */
  initialize(roomId: string, host: string, invite: string, requestedChapter: ChapterKey, simulationVersion?: number, mode?: "hard", name?: string | null, pollen?: PollenMember, look?: Look, duel?: DuelLink, packedReader = false, masks?: string[], publicFacts?: PublicRoomFacts, chatReader = false, abilityReader = false, personality?: string): Outcome<RoomSnapshotV2> {
    let selected;
    try { selected = chapter(requestedChapter); } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
    if (simulationVersion !== undefined && (!Number.isInteger(simulationVersion) || simulationVersion === selected.simulation_version || !(selected.supported_simulation_versions ?? []).includes(simulationVersion))) return fail(422, "unsupported_simulation_version");
    const existing = this.read();
    if (existing && !sameChapter(existing, selected.key)) return fail(409, "idempotency_chapter_mismatch");
    if (existing && existing.simulation_version !== simulationVersion) return fail(409, "idempotency_simulation_mismatch");
    if (existing && (this.hard.run(this.ctx.storage) !== null) !== (mode === "hard")) return fail(409, "idempotency_mode_mismatch");
    if (duel && (mode === "hard" || !duel.members.includes(host))) return fail(422, "invalid_duel_room");
    if (existing && !sameDuelLink(duelLink(this.ctx.storage), duel)) return fail(409, "idempotency_duel_mismatch");
    // A match queue room (queue/routes.ts): its members may be strangers, so it keeps their stand-ins (v2/public-room.ts).
    if (masks && (duel || mode === "hard")) return fail(422, "invalid_public_room");
    if (existing && !samePublicRoom(this.ctx.storage, masks)) return fail(409, "idempotency_public_mismatch");
    if (existing && (existing.host_id !== host || !equalHash(existing.invite_code, invite))) return fail(409, "room_exists");
    // A host who left reads the room as gone, even through their own create retry.
    if (existing) return this.member(existing, host) ? ok(this.view(existing, host)) : fail(410, "room_deleted");
    const archived = transferredRoom(this.ctx.storage);
    if (archived && archived.host_id === host && equalHash(archived.invite_code, invite)) return this.unavailable(host);
    if (this.ctx.storage.sql.exec("SELECT id FROM room WHERE id=1").toArray().length) return fail(410, "room_deleted");
    const now = new Date().toISOString();
    const state: RoomStateV2 = { schema_version: 2, room_id: roomId, revision: 0, branch: 0, stage_index: 0,
      ...selected.key, ...(simulationVersion === undefined ? {} : { simulation_version: simulationVersion }), host_id: host, guest_id: null,
      checkpoint: selected.initial(), a_turn_id: null, completed_pair_ids: [], invite_code: invite,
      invite_expires_at: new Date(Date.now() + 7 * 86_400_000).toISOString(), created_at: now, updated_at: now };
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("INSERT INTO room VALUES (1,?)", storedRoom(state, this.compress()));
      if (mode === "hard") initializeHard(this.ctx.storage, this.hard);
      if (duel) recordDuelLink(this.ctx.storage, duel);
      if (masks) recordPublicRoom(this.ctx.storage, masks, publicFacts);
      if (packedReader) noteReader(this.ctx.storage, "host");
      if (chatReader) noteChatReader(this.ctx.storage, "host");
      if (abilityReader) noteAbilityReader(this.ctx.storage, "host");
      recordMemberName(this.ctx.storage, host, name);
      recordMember(this.ctx.storage, host, pollen);
      recordMemberLook(this.ctx.storage, host, look);
      recordPersonality(this.ctx.storage, "host", personality);
    });
    return ok(this.view(state, host));
  }
  /** `history` is what the member's request said about keeping attempts (the router passes it for standalone reads). */
  /** `beside`: what a standalone member read asked for beside the room (Beside). */
  snapshot(player: string, history?: HistorySupport, beside: Beside = {}): Promise<Outcome<RoomSnapshotV2>> {
    return this.expiring(() => this.project(() => {
      const state = this.polledState(player, history);
      if (state.ok) this.armOnRead(state.value);
      return state.ok ? ok(this.withBeside(this.view(state.value, player), state.value, player, beside)) : state;
    }));
  }
  /**
   * A finished standalone room as its member sees it, for posting its run again (leaderboards/routes.ts POST_PATH),
   * with what the finishing commit hands over when the room is complete: both members' looks (`board_looks`, when
   * `looks`) and the run's reactions (`board_reactions`, when it has any). Reads only: no history note, no alarm.
   */
  boardSnapshot(player: string, looks: boolean): Promise<Outcome<RoomSnapshotV2 & { board_looks?: PairLooks; board_reactions?: BoardReactions }>> {
    return this.project(() => {
      const state = this.polledState(player, undefined);
      if (!state.ok) return state;
      const view = this.view(state.value, player);
      if (view.active_role !== "complete") return ok(view);
      const reactions = roomReactions(this.ctx.storage, view.checkpoint);
      return ok({ ...view, ...(looks ? { board_looks: pairLooks(this.ctx.storage, view.host_id, view.guest_id) } : {}), ...(reactions ? { board_reactions: reactions } : {}) });
    });
  }
  /**
   * A standalone room poll from a member that already holds `known`. Every check
   * runs exactly as in `snapshot`, history support is still noted, and only then
   * an unchanged room answers with a small reply instead of the full view.
   * With `redoVersion` 1 or 2, either reply ends with `redo`: the same state GET /redo reads (RedoStateV2 for 2).
   */
  snapshotIfChanged(player: string, known: KnownRoom, history?: HistorySupport, redoVersion = 0, beside: Beside = {}): Promise<Outcome<PolledRoomV2>> {
    return this.expiring(() => this.project<PolledRoomV2>(() => {
      const state = this.polledState(player, history);
      if (!state.ok) return state;
      this.armOnRead(state.value);
      // Open turns: a member that names this branch at or past the last closing turn holds it (acknowledgeClosing).
      if (known.branch === state.value.branch && chapter(state.value).open_turns) this.ctx.storage.transactionSync(() => this.acknowledgeClosing(state.value, player, known.revision));
      // Faces and tracks only move with a turn, which moves the revision, so the small reply never needs them; names are left out of it too.
      const reply: RoomSnapshotV2 | RoomUnchangedV2 = state.value.revision === known.revision && state.value.branch === known.branch
        ? { schema_version: 1, unchanged: true, revision: state.value.revision, branch: state.value.branch, updated_at: state.value.updated_at, ...this.wantedField(state.value, player), ...this.newTyped(state.value, player, beside), ...this.chatWord(state.value, player, beside), ...this.abilityWord(state.value, player, beside) }
        : this.withBeside(this.view(state.value, player), state.value, player, beside);
      if (!redoVersion) return ok(reply);
      const source = this.redoSource(state.value);
      // The masks go beside it too, so the small unchanged reply's redo shows the partner by their stand-in like
      // every other reply (encodeReply masks and drops them): never the real id, and the phone can check it.
      return ok({ ...reply, redo: redoVersion >= 2 ? redoStateV2(this.ctx.storage, source, this.position(state.value), this.replaceOpen(state.value, player, source)) : redoState(this.ctx.storage, source),
        ...roomMasks(this.ctx.storage, state.value) });
    }));
  }
  /**
   * A queue match room (public Play with a friend, never a duel's) that no turn has touched for the public match idle time
   * (public-match-rules.ts idleEndsAt, shared with public duels) ends for both players, lazily on the next read of it (no alarm, no timer): the room is erased as a trash tap does and
   * both lists show it as expired (each player removes the row themselves). `updated_at` moves with the room's accepted writes: the match joining, each turn or pass, a hard reset.
   * A finished room is a kept replay and never expires.
   */
  private idleDue: RoomStateV2 | null = null;
  /**
   * Runs a read that loads the room; when that read saw the room idle past the limit (noteIdle), expires it and runs the read again.
   * The check uses the state the read already loaded, so a fresh room costs no storage read, row or call beyond the read itself.
   */
  private async expiring<T>(run: () => Promise<Outcome<T>>): Promise<Outcome<T>> {
    this.idleDue = null;
    const first = await run();
    const due = this.idleDue as RoomStateV2 | null;
    if (!due) return first;
    this.idleDue = null;
    await this.expireIdle(due);
    return run();
  }
  /** Marks `state` for expiry; the time test comes first and is in memory, so only a stale room reads anything more. */
  private noteIdle(state: RoomStateV2): void {
    if (state.guest_id === null || Date.now() < idleEndsAt(Date.parse(state.updated_at))) return;
    if (!publicRoomMasks(this.ctx.storage) || duelLink(this.ctx.storage) || this.memberRoomState(state.host_id) === "finished") return;
    this.idleDue = state;
  }
  private async expireIdle(state: RoomStateV2): Promise<void> {
    const members = [state.host_id, state.guest_id as string];
    // The tombstone says it ended by itself, so both lists read the room as expired (room-inbox.ts) rather than closed by a member.
    await this.ctx.storage.transaction(() => this.eraseRoom("expired"));
    pushRoomIndex(this.ctx, this.env, state.room_id, 2, members, member => this.projection(member));
  }
  /** The checks every member poll shares; a standalone poll also notes the member's history support. */
  private polledState(player: string, history: HistorySupport | undefined): Outcome<RoomStateV2> {
    const state = this.read();
    if (!state || !this.member(state, player)) return this.unavailable(player);
    this.noteIdle(state);
    const unsupported = this.unsupported(state); if (unsupported) return unsupported;
    if (history !== undefined) noteHistorySupport(this.ctx.storage, player, history);
    return ok(state);
  }
  /** List metadata only: transferred rooms remain discoverable without restoring gameplay. */
  lobbySnapshot(player: string): Promise<Outcome<RoomLobbyV2>> {
    return this.expiring(() => this.project<RoomLobbyV2>(() => {
      const state = this.read();
      if (state) {
        this.noteIdle(state);
        if (!this.member(state, player)) return fail(404, "room_not_found");
        return this.unsupported(state) ?? ok(this.view(state, player));
      }
      const archived = transferredRoom(this.ctx.storage);
      if (!archived || !this.member(archived, player)) return fail(404, "room_not_found");
      const { invite_code: _invite, ...metadata } = archived; void _invite;
      // Every client knows a finished room whose replays left the server as version 1.
      return ok<RoomLobbyV2>({ ...metadata, replay_transfer_version: 1, api_version: 2, active_role: "complete" });
    }));
  }
  /** `public_duel`: a public duel's room, whose members may be strangers (presence and the block route treat it so). */
  safetyMembers(player: string): Promise<Outcome<RoomPair>> {
    return this.project(() => {
      const state = this.memberView(player); if (!state) return fail(404, "room_not_found");
      return ok({ host_id: state.host_id, guest_id: state.guest_id, ...(strangersRoom(this.ctx.storage) ? { public_duel: true as const } : {}) });
    });
  }
  /** Binding only. */
  friendInvite(host: string, visitor: string) {
    const archived = transferredRoom(this.ctx.storage);
    if (archived) return archived.host_id === host && this.member(archived, visitor) ? fail(410, "replay_transferred") : fail(404, "room_not_found");
    return friendRoomInvite(this.ctx.storage, host, visitor);
  }
  /** `hardClient`: the joining phone plays hard rooms (X-AfterYou-Hard-Mode). `name`, `pollen` and `look`: as in initialize, for a member who joins or returns.
   * `open`: the level ids the joining phone has open (chapter-unlocks.ts); a new guest whose list leaves out this room's chapter is refused. */
  async join(player: string, invite: string, supportedVersions?: number[], hardClient = false, name?: string | null, pollen?: PollenMember, look?: Look, open?: string[], packedReader = false, chatReader = false, abilityReader = false, personality?: string): Promise<Outcome<RoomSnapshotV2>> {
    const observed = this.stored();
    if (observed && equalHash(observed.invite_code, invite) && player !== observed.host_id && await interactionBlocked(this.env, observed.host_id, player)) return fail(403, "player_blocked");
    // A public duel side's second player: its board marks their seat entered first (duels/public-rooms.ts), asked once, before the transaction.
    const pending = duelLink(this.ctx.storage);
    const admission = observed && equalHash(observed.invite_code, invite) && needsAdmission(pending, player) ? await admitSeat(this.env, pending!, player) : null;
    let joined = false;
    const outcome = await this.ctx.storage.transaction(async () => {
    const state = this.read();
    const archived = transferredRoom(this.ctx.storage);
    if (!state && archived && equalHash(archived.invite_code, invite) && this.member(archived, player)) return this.unavailable(player);
    if (!state || !equalHash(state.invite_code, invite)) return fail(404, "invite_not_found");
    const unsupported = this.unsupported(state); if (unsupported) return unsupported;
    const selected = chapter(state);
    if (joinNeeds(selected, state.simulation_version).some(needed => !supportedVersions?.includes(needed))) return fail(422, "unsupported_simulation_version");
    // A phone that would offer retries never joins a hard room.
    if (!hardClient && this.hard.run(this.ctx.storage)) return fail(409, "hard_mode_client_required");
    if (this.member(state, player)) { recordMemberName(this.ctx.storage, player, name); recordMember(this.ctx.storage, player, pollen); recordMemberLook(this.ctx.storage, player, look); recordPersonality(this.ctx.storage, this.seatOf(state, player), personality); return ok(this.view(state, player)); }
    if (Date.parse(state.invite_expires_at) < Date.now()) return fail(410, "invite_expired");
    if (state.guest_id) return fail(409, "room_full");
    // An app that came with the level in its place has no way to open this one: refused before it takes the seat.
    if (replaced(selected) && supportedVersions?.includes(LET_GO_JOIN)) return fail(422, "unsupported_chapter");
    if (!chapterOpen(state.level_id, open)) return fail(403, CHAPTER_NOT_OPEN);
    if (admission) admitToDuelLink(this.ctx.storage, player, admission.known);
    // Anyone outside the pair gets a refusal every app has words for. A public duel's open seat answers as a gone duel,
    // which is also what a player whose seat the board took back is told.
    const link = duelLink(this.ctx.storage);
    if (!duelJoinAllowed(link, player)) return needsAdmission(link, player) ? fail(404, "duel_not_found") : fail(409, "room_full");
    state.guest_id = player; state.revision++; this.write(state);
    if (packedReader) noteReader(this.ctx.storage, "guest");
    if (chatReader) noteChatReader(this.ctx.storage, "guest");
    if (abilityReader) noteAbilityReader(this.ctx.storage, "guest");
    recordMemberName(this.ctx.storage, player, name);
    recordMember(this.ctx.storage, player, pollen);
    recordMemberLook(this.ctx.storage, player, look);
    recordPersonality(this.ctx.storage, "guest", personality);
    recordRemoteRoomActivity(this.ctx.storage, player, state.host_id, state.guest_id);
    if (state.a_turn_id) queueTurnHint(this.ctx.storage, this.env, "relay", state, state.host_id, player);
    await scheduleGameplayNotifications(this.ctx.storage);
    joined = true;
    return ok(this.view(state, player));
    });
    if (joined && outcome.ok) this.announce(player, outcome.value);
    return outcome;
  }
  operation(player: string, key: string): Promise<Outcome<MutationV2>> {
    return this.project(() => {
      const state = this.read();
      if (!state || !this.member(state, player)) return this.unavailable(player);
      const unsupported = this.unsupported(state); if (unsupported) return unsupported;
      const row = this.ctx.storage.sql.exec<{ receipt: string }>("SELECT receipt FROM operations WHERE request_key=?", player + ":" + key).toArray()[0];
      return row ? ok({ receipt: JSON.parse(row.receipt) as ReceiptV2, room: this.view(state, player) }) : fail(404, "operation_not_found");
    });
  }
  private retry(state: RoomStateV2, player: string, key: string, hash: string): Outcome<MutationV2> | null {
    const row = this.ctx.storage.sql.exec<{ request_hash: string; receipt: string }>("SELECT request_hash,receipt FROM operations WHERE request_key=?", player + ":" + key).toArray()[0];
    return !row ? null : equalHash(row.request_hash, hash) ? ok({ receipt: JSON.parse(row.receipt) as ReceiptV2, room: this.view(state, player) }) : fail(409, "idempotency_key_reused");
  }
  private saveReceipt(state: RoomStateV2, player: string, receipt: ReceiptV2): MutationV2 {
    this.write(state);
    this.ctx.storage.sql.exec("INSERT INTO operations VALUES (?,?,?)", player + ":" + receipt.idempotency_key, receipt.request_hash, JSON.stringify(receipt));
    return { receipt, room: this.view(state, player) };
  }
  private capacity(): boolean {
    return this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM operations").one().n < MAX_OPERATIONS;
  }
  /** `looks`: also every turn's look by recording hash, beside the archive and never in it (the archive's hash is unchanged; pollen/room-looks.ts). */
  async replayTransfer(player: string, includeArchive = true, looks = false): Promise<Outcome<ReplayTransfer & { archive: ReplayArchive | null; turn_looks?: Record<string, Look> }>> {
    const closed = this.strangersTransfer(); if (closed) return closed;
    try {
      // A v1 archive needs every row; once attempt history has offloaded one, only history can bring it back.
      if (offloadedCount(this.ctx.storage)) return fail(409, "history_offload_active");
      const observed = this.memberView(player); if (!observed) return fail(404, "room_not_found");
      if (await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      const state = this.read();
      if (!state) {
        const archived = transferredRoom(this.ctx.storage), value = readReplayTransfer(this.ctx.storage);
        return archived && this.member(archived, player) && value?.transferred ? ok({ ...value, archive: null, ...this.transferLooks(looks) }) : this.unavailable(player);
      }
      if (!this.member(state, player)) return fail(404, "room_not_found");
      const archive = this.ctx.storage.transactionSync(() => captureReplay(this.ctx.storage, state));
      const fingerprint = canonicalJson(archive), archiveHash = await digest(fingerprint);
      return this.ctx.storage.transactionSync(() => {
        const current = this.read(); if (!current || !this.member(current, player)) return this.unavailable(player);
        if (canonicalJson(captureReplay(this.ctx.storage, current)) !== fingerprint) return fail(409, "replay_source_changed");
        const value = prepareReplayTransfer(this.ctx.storage, archive, archiveHash);
        return ok({ ...value, archive: includeArchive ? archive : null, ...this.transferLooks(looks) });
      });
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  private transferLooks(looks: boolean): { turn_looks?: Record<string, Look> } {
    return looks ? { turn_looks: turnLooks(this.ctx.storage) } : {};
  }
  async acknowledgeReplayTransfer(player: string, input: unknown): Promise<Outcome<ReplayTransfer>> {
    const closed = this.strangersTransfer(); if (closed) return closed;
    try {
      // A v1 archive needs every row; once attempt history has offloaded one, only history can bring it back.
      if (offloadedCount(this.ctx.storage)) return fail(409, "history_offload_active");
      const key = parseTransferKey(input), observed = this.memberView(player);
      if (!observed) return fail(404, "room_not_found");
      if (await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      const prior = matchingTransfer(this.ctx.storage, key), state = this.read();
      if (!state) return prior.transferred && transferredRoom(this.ctx.storage) ? ok(prior) : this.unavailable(player);
      if (state.stage_index !== chapter(state).stages.length) return fail(409, "stale_replay_ack");
      const archive = this.ctx.storage.transactionSync(() => captureReplay(this.ctx.storage, state));
      const fingerprint = canonicalJson(archive);
      if (await digest(fingerprint) !== key.archive_hash) return fail(409, "stale_replay_ack");
      return this.indexed(this.ctx.storage.transactionSync(() => {
        const current = this.read(), transfer = matchingTransfer(this.ctx.storage, key);
        if (!current || !this.member(current, player)) return this.unavailable(player);
        if (canonicalJson(captureReplay(this.ctx.storage, current)) !== fingerprint) return fail(409, "stale_replay_ack");
        if (canonicalJson(factsForArchive(archive, key.epoch, key.archive_hash)) !== canonicalJson(transfer.manifest)) return fail(409, "replay_manifest_mismatch");
        return ok(acknowledgeReplay(this.ctx.storage, current, player, transfer));
      }));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  async restoreReplayTransfer(player: string, input: unknown): Promise<Outcome<{ restored: true; transfer: ReplayTransfer }>> {
    const closed = this.strangersTransfer(); if (closed) return closed;
    try {
      // A v1 archive needs every row; once attempt history has offloaded one, only history can bring it back.
      if (offloadedCount(this.ctx.storage)) return fail(409, "history_offload_active");
      const observed = this.memberView(player); if (!observed) return fail(404, "room_not_found");
      if (await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      const { key, archive } = await checkedRestore(input);
      return this.indexed(this.ctx.storage.transactionSync(() => {
        const current = this.memberView(player); if (!current) return fail(404, "room_not_found");
        const transfer = readReplayTransfer(this.ctx.storage);
        if (!transfer || transfer.manifest.archive_hash !== key.archive_hash) return fail(409, "replay_archive_mismatch");
        const live = this.read();
        if (live) {
          // A lost restore response is retryable only while its exact restored
          // payload is still current. Never hide a fork accepted in between.
          if (live.stage_index === chapter(live).stages.length && !transfer.transferred && transfer.manifest.epoch === key.epoch + 1 && canonicalJson(captureReplay(this.ctx.storage, live)) === canonicalJson(archive)) return ok({ restored: true, transfer });
          return fail(409, "stale_replay_restore");
        }
        if (transfer.manifest.epoch !== key.epoch) return fail(409, "stale_replay_restore");
        return ok({ restored: true, transfer: restoreReplay(this.ctx.storage, current as TransferredRoom, transfer, archive, this.compress()) });
      }));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  replayTransferOperation(player: string, key: string): Promise<Outcome<{ schema_version: 1; receipt: ReceiptV2; transfer: ReplayTransfer }>> {
    return this.project(() => {
      const state = this.memberView(player); if (!state) return fail(404, "room_not_found");
      const transfer = readReplayTransfer(this.ctx.storage); if (!transfer) return fail(404, "replay_transfer_not_found");
      const row = this.ctx.storage.sql.exec<{ receipt: string }>("SELECT receipt FROM operations WHERE request_key=?", player + ":" + key).toArray()[0];
      return row ? ok({ schema_version: 1, receipt: JSON.parse(row.receipt) as ReceiptV2, transfer }) : fail(404, "operation_not_found");
    });
  }
  /** Standalone member access for attempt history; also records what the request said about support. */
  private async historyAccess(player: string, support?: HistorySupport): Promise<HistoryRoom> {
    const room = this.memberView(player); if (!room) throw new ApiError(404, "room_not_found");
    if (await interactionBlocked(this.env, room.host_id, room.guest_id)) throw new ApiError(403, "player_blocked");
    if (!archived(room)) { const unsupported = this.unsupported(room); if (unsupported && !unsupported.ok) throw new ApiError(unsupported.status, unsupported.code); }
    if (support !== undefined) noteHistorySupport(this.ctx.storage, player, support);
    return this.stored()!;
  }
  private async historyRecord(player: string, position: number, support: HistorySupport | undefined, promote: boolean): Promise<{ room: HistoryRoom; record: AttemptRecord; records: AttemptRecord[] }> {
    const room = await this.historyAccess(player, support);
    if (archived(room) && room.replay_transfer_version === 1) throw new ApiError(409, "history_v1_transferred");
    const records = await loadChain(this.ctx.storage, room, promote), record = records[position];
    if (!record) throw new ApiError(404, "history_not_found");
    return { room, record, records };
  }
  /** Re-reads the room and the stored record inside the writing transaction. */
  private historyCurrent(player: string, record: AttemptRecord): { room: HistoryRoom; record: AttemptRecord } {
    const room = this.memberView(player); if (!room) throw new ApiError(404, "room_not_found");
    const stored = storedAttempts(this.ctx.storage)[record.position];
    if (!stored || stored.link !== record.link) throw new ApiError(409, "history_changed");
    return { room, record: stored };
  }
  async history(player: string, support?: HistorySupport): Promise<Outcome<HistoryView>> {
    try {
      const room = await this.historyAccess(player, support);
      this.armOnRead();
      if (archived(room) && room.replay_transfer_version === 1) return ok(v1Transferred(this.ctx.storage, room, player));
      return ok(historyView(this.ctx.storage, room, await loadChain(this.ctx.storage, room, false), player));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /**
   * A strangers' room (public-room.ts) takes no whole-room replay transfer: its archive is hash-committed with both real ids in it,
   * and a phone must never learn the other player's id. Its members keep its replays through attempt history instead (history-blob.ts roleNames).
   */
  private strangersTransfer(): Outcome<never> | null { return strangersRoom(this.ctx.storage) ? fail(409, "public_duel_history_off") : null; }
  async historyAttempt(player: string, position: number, support?: HistorySupport): Promise<Outcome<Uint8Array>> {
    try {
      const { room, record } = await this.historyRecord(player, position, support, false);
      return ok(await attemptDownload(this.ctx.storage, room, record));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  async acknowledgeHistory(player: string, position: number, input: unknown, support?: HistorySupport): Promise<Outcome<HistoryView>> {
    try {
      const link = parseAck(input), { record } = await this.historyRecord(player, position, support, true);
      if (record.link !== link) return fail(409, "history_mismatch");
      return this.indexed(this.ctx.storage.transactionSync(() => {
        const current = this.historyCurrent(player, record);
        acknowledgeAttempt(this.ctx.storage, current.room, current.record, player);
        return ok(historyView(this.ctx.storage, current.room, storedAttempts(this.ctx.storage), player));
      }));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  async uploadHistory(player: string, position: number, body: Uint8Array, support?: HistorySupport): Promise<Outcome<HistoryView>> {
    try {
      const { room, record, records } = await this.historyRecord(player, position, support, false);
      const blob = await checkedUpload(records, position, body, room);
      return this.indexed(this.ctx.storage.transactionSync(() => {
        const current = this.historyCurrent(player, record);
        restoreAttempt(this.ctx.storage, current.room, current.record, blob, player, this.compress());
        return ok(historyView(this.ctx.storage, this.stored()!, storedAttempts(this.ctx.storage), player));
      }));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  async wantHistory(player: string, position: number, input: unknown, support?: HistorySupport): Promise<Outcome<HistoryView>> {
    try {
      parseWant(input);
      const { room, record } = await this.historyRecord(player, position, support, false);
      if (record.state === "held") return ok(historyView(this.ctx.storage, room, await loadChain(this.ctx.storage, room, false), player));
      return this.ctx.storage.transactionSync(() => {
        const current = this.historyCurrent(player, record);
        wantAttempt(this.ctx.storage, current.room, current.record, player);
        return ok(historyView(this.ctx.storage, current.room, storedAttempts(this.ctx.storage), player));
      });
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /**
   * `beside`: what the reply carries beside the room for a standalone member (Beside).
   * `name`: the member's own display name, stored with an accepted standalone turn (display-names.ts).
   * `pollen`: the member's Full Journey end while Pollen earning is on. An accepted standalone turn then
   * freezes its facts (pollen/turn-facts.ts), and the outcome carries them as `pollen_facts`, for a
   * retried commit too. Undefined writes and returns nothing more.
   * `look`: the member's look while looks are on, kept as theirs and as this turn's own look (pollen/room-looks.ts).
   */
  async commit(player: string, value: unknown, beside: Beside = {}, name?: string | null, pollen?: PollenMember, look?: Look, personality?: string): Promise<Outcome<CommittedV2>> {
    // A duel room's turn tells the partner once, after the duel has it (duels/news.ts sendTurnHints).
    let held: PartnerHint | null = null;
    const hold = duelLink(this.ctx.storage) ? (hint: PartnerHint) => { held = hint; } : undefined;
    const outcome = await this.commitTurn(player, value, name, pollen, look, hold, beside.chat === true, personality);
    if (!outcome.ok) return outcome;
    const facts = pollen !== undefined && outcome.value.receipt.recording_hash ? turnFacts(this.ctx.storage, outcome.value.receipt.recording_hash) : null;
    const finished = outcome.value.room;
    const link = duelLink(this.ctx.storage);
    const extra = { ...(facts?.player_id === player ? { pollen_facts: facts } : {}),
      ...(held ? { duel_partner_hint: held as PartnerHint } : {}),
      ...(look !== undefined && finished.active_role === "complete" ? { board_looks: pairLooks(this.ctx.storage, finished.host_id, finished.guest_id) } : {}),
      ...(link ? { duel_link: link, duel_progress: this.duelProgress(finished) } : {}),
      // A duel room's turn while looks are on: both members' looks now, host first, for the duel's side (duels/model.ts).
      ...(link && look !== undefined ? { duel_looks: pairLooks(this.ctx.storage, finished.host_id, finished.guest_id) } : {}) };
    if (!(beside.faces || beside.names || beside.tracks || beside.looks || beside.packed || beside.chat || beside.personality || beside.typed !== undefined)) return Object.keys(extra).length ? ok<CommittedV2>({ ...outcome.value, ...extra }) : outcome;
    const state = this.stored();
    return state ? ok<CommittedV2>({ ...outcome.value, ...this.beside(state, player, beside), ...extra }) : outcome;
  }
  /**
   * A standalone turn as the phone sent it (turn-wire.ts), handled here so the Worker never reads it: the
   * route's checks in the route's order (the pair gate, the body's size against this chapter's bound and its
   * JSON, pack faces, the member read), then for a premium chapter a stored receipt answers before any access
   * check, and the host's access this room remembers (host-access.ts) admits the turn after the caller's device
   * is checked again, as the route's reauthorize did. Otherwise the route checks the host and asks once more with
   * `access_checked`. The reply comes back written, with the facts the route still passes on.
   */
  async turnRequest(player: string, body: TurnBody, ask: TurnAsk): Promise<Outcome<TurnAnswer>> {
    try {
      const gate = await this.pairGate(player, ask.safety_token); if (!gate.ok) return gate;
      const stored = this.read();
      let limits; try { limits = stored ? chapter(stored).limits : undefined; } catch { limits = undefined; }
      const input = await decodeTurnBody(body, limits?.turn_body_bytes ?? MAX_V2_BODY_BYTES);
      requireOwnedFaces(input, ask.face_packs);
      const snapshot = await this.snapshot(player, ask.history);
      if (!snapshot.ok) return snapshot;
      if (paid(chapter(snapshot.value)) && !ask.access_checked) {
        boundedTurnValue(input, chapter(snapshot.value).limits);
        const value = object(input);
        exactTurnFields(value);
        const previous = await this.operation(player, text(value.idempotency_key, IDEMPOTENCY_PATTERN));
        if (previous.ok) {
          if (previous.value.receipt.request_hash !== await digest(canonicalJson({ operation: "turns", ...value }))) return fail(409, "idempotency_key_reused");
          // As before: the stored receipt and room, posted again to the board and the duel, with no credit.
          return ok({ reply: await encodeReply(previous.value, player, ask.compressed), hooks: await this.turnHooks(ask, previous.value, previous.value.room.duel ? duelLink(this.ctx.storage) : null) });
        }
        if (previous.code !== "operation_not_found") return previous;
        const host = snapshot.value.host_id, age = isTester(this.env, host) ? null : this.hostAccess.age(host);
        if (age === null || age >= HOST_ACCESS_FRESH_MS) return ok({ access: { host_id: host, age } });
        if (!await this.env.PLAYERS.getByName(player).authorize(ask.device_hash, false, undefined)) return fail(401, "identity_unavailable");
      }
      const committed = await this.commit(player, input, ask.beside, ask.name, ask.pollen, ask.look, ask.personality);
      if (!committed.ok) return committed;
      const { pollen_facts, board_looks, duel_link, duel_progress, duel_looks, duel_partner_hint, ...reply } = committed.value;
      const hooks = await this.turnHooks(ask, reply, duel_link ?? null, board_looks, duel_looks, duel_progress);
      return ok({ reply: await encodeReply(reply, player, ask.compressed),
        hooks: { ...hooks, ...(pollen_facts ? { pollen_facts } : {}), ...(duel_partner_hint ? { duel_partner_hint } : {}), ...this.finishedTicks(ask, reply, pollen_facts) } });
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /** `run_ticks` for a turn that finished a chapter together while the route asks (PLAYER_STATS): the run's time without the duel's penalties, or nothing for an assisted run. Never throws. */
  private finishedTicks(ask: TurnAsk, mutation: MutationV2, facts?: TurnFacts): { run_ticks?: number } {
    if (!ask.run_ticks || !facts?.complete || !facts.together) return {};
    const progress = this.duelProgress(mutation.room);
    return progress?.complete && progress.ticks > progress.penalty ? { run_ticks: progress.ticks - progress.penalty } : {};
  }
  /** What the route passes on after a turn: the finished run for its board and the duel's note, each with its checkpoint already encoded, never thrown. */
  /** `progress`: the duel room's time at `mutation`, when its commit already worked it out. */
  private async turnHooks(ask: TurnAsk, mutation: MutationV2, link: DuelLink | null, boardLooks?: PairLooks, duelLooks?: PairLooks, progress?: RunProgress | null): Promise<TurnHooks> {
    const members = { host_id: mutation.room.host_id, guest_id: mutation.room.guest_id };
    let run: LeaderboardRun | null = null, duel: TurnHooks["duel"], encoded: Promise<EncodedProof> | null = null;
    // The final checkpoint is encoded once, here, for the board and the duel alike.
    const encode = (checkpoint: CheckpointV2) => encoded ??= encodeProof(checkpoint);
    if (ask.post_run) {
      try {
        run = await finishedRun(mutation, boardLooks, encode);
        if (run) run.reactions = roomReactions(this.ctx.storage, mutation.room.checkpoint);
      } catch (error) { logWarning("leaderboard_post_failed", { code: logCode(error) }); }
    }
    if (link && ask.note_duel) {
      try {
        const made = await roomNote(mutation.room, link, progress === undefined ? this.duelProgress(mutation.room) : progress, duelLooks, ownProof(mutation.room, encode));
        duel = { link, room_id: mutation.room.room_id, made };
      } catch (error) { logWarning("duel_note_failed", { code: logCode(error) }); }
    }
    return { members, ...(run ? { run } : {}), ...(duel ? { duel } : {}) };
  }
  /** A room read (snapshot, or snapshotIfChanged with `known`) written here (turn-wire.ts), deflated for a phone that asks, after the route's pair gate. */
  async snapshotReply(player: string, known: KnownRoom | undefined, history: HistorySupport | undefined, redoVersion: number, beside: Beside, compressed: boolean, safetyToken?: string): Promise<Outcome<RoomReply>> {
    const gate = await this.pairGate(player, safetyToken); if (!gate.ok) return gate;
    const read: Outcome<PolledRoomV2> = known ? await this.snapshotIfChanged(player, known, history, redoVersion, beside) : await this.snapshot(player, history, beside);
    return read.ok ? ok(await encodeReply(read.value, player, compressed)) : read;
  }
  /** operation(), written here for a standalone member. */
  async operationReply(player: string, key: string, compressed: boolean, safetyToken?: string): Promise<Outcome<RoomReply>> {
    const gate = await this.pairGate(player, safetyToken); if (!gate.ok) return gate;
    const read = await this.operation(player, key);
    return read.ok ? ok(await encodeReply(read.value, player, compressed)) : read;
  }
  /** pairRecording(), written here for a standalone member. */
  async pairReply(player: string, id: string, compressed: boolean, safetyToken?: string): Promise<Outcome<RoomReply>> {
    const gate = await this.pairGate(player, safetyToken); if (!gate.ok) return gate;
    const read = await this.pairRecording(player, id);
    return read.ok ? ok(await encodeReply(read.value, player, compressed)) : read;
  }
  private async commitTurn(player: string, value: unknown, name?: string | null, pollen?: PollenMember, look?: Look, hold?: (held: PartnerHint) => void, chatAsked = false, personality?: string): Promise<Outcome<MutationV2>> {
    try {
      const input = object(value);
      const raw = object(input.recording);
      exactTurnFields(input);
      // Play my turn again: the hash of the saved turn this one replaces, the stage's latest (replaceLatestTurn).
      const replaces = input.replaces === undefined ? undefined : text(input.replaces, /^[a-f0-9]{64}$/);
      const tries = parseTries(input), face = parseEndReaction(input), track = parseRunReactions(input), sentLine = parseEndLine(input);
      const revision = integer(input.base_revision, 0, Number.MAX_SAFE_INTEGER), branch = integer(input.branch, 0, MAX_BRANCHES - 1);
      const key = text(input.idempotency_key, IDEMPOTENCY_PATTERN);
      const bounded = this.read();
      let limits; try { limits = bounded ? chapter(bounded).limits : undefined; } catch { limits = undefined; }
      boundedTurnValue(input, limits);
      const observed = this.read();
      if (!observed || !this.member(observed, player)) return fail(404, "room_not_found");
      // Quick chat (v2/quick-chat.ts): the record's "chat" key and the end line belong to a chat room alone; the line is dropped elsewhere.
      // The flag only stops new lines: a turn recorded with some before it went off still lands, since both apps read the key.
      if (CHAT_KEY in raw && !chatRoom(this.ctx.storage)) return fail(422, "chat_not_allowed");
      const line = chatAsked && this.chatOn() ? sentLine : undefined;
      // Only open turns take a later turn without a checkpoint (exactTurnFields); elsewhere it is the missing field it always was.
      if (raw.role === "b" && input.checkpoint === undefined && !chapter(observed).open_turns) return fail(400, "unexpected_fields");
      const recording = await recordingV2(raw, observed), hash = await digest(canonicalJson({ operation: "turns", ...input }));
      // Open turns rooms take only packed turns (open-turns.ts); elsewhere a packed turn needs a packed room.
      if (isPacked(recording) && !packedRoom(this.ctx.storage) && !chapter(observed).open_turns) return fail(422, "packed_recording_not_allowed");
      // An ability the partner's app cannot read would refuse their every read of this turn (v2/ability-rooms.ts).
      if (wearsBackItem(recording) && !abilityRoom(this.ctx.storage)) return fail(422, "ability_not_allowed");
      if (recording.simulation_version !== (observed.simulation_version ?? chapter(observed).simulation_version)) return fail(422, "unsupported_simulation_version");
      const open = chapter(observed).open_turns;
      if (replaces !== undefined && (recording.role !== "a" && !open)) return fail(409, "self_redo_unavailable");
      // Open turns: a later turn that does not finish the stage is a pass, sent without a checkpoint.
      const pass = open !== undefined && recording.role === "b" && !recording.completed;
      if (pass && input.checkpoint !== undefined) return fail(422, "pass_with_checkpoint");
      withinTurn(track, recording.duration_ticks);
      const currentRetry = this.read();
      if (!currentRetry || !this.member(currentRetry, player)) return fail(404, "room_not_found");
      const retried = this.retry(currentRetry, player, key, hash); if (retried) return retried;
      // A duel's room never takes a turn with Forgiving catches, whatever the phone's setting (written once at create, so read here; after the retry, so a stored receipt always answers).
      if (duelLink(this.ctx.storage) && recording.catch_assistance !== false) return fail(422, "duel_turn_assisted");
      if (observed.revision !== revision || observed.branch !== branch) return fail(409, "stale_revision");
      let checkpoint: CheckpointV2 | null = null;
      if (recording.role === "b" && !pass) {
        if (!observed.a_turn_id) return fail(409, "wrong_turn");
        // Open turns: every turn of the stage before this one (less the one a replacement replaces) is in its proof.
        const before = this.stageTurns(observed).slice(1, replaces === undefined ? undefined : -1).map(turn => this.turn(turn.turn_id));
        checkpoint = await checkpointV2(input.checkpoint, observed.checkpoint, this.turn(observed.a_turn_id), recording, before);
      }
      // Hashing/validation may yield. Re-read every authority value in the same
      // transaction that persists turn/checkpoint/receipt and the delivery alarm.
      // Its only await is storage; no provider request participates in acceptance.
      if (await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      // Set in the commit that first finishes a friend duel's run: its copy for the other pair is encoded after it (duels/their-run.ts).
      let theirRun = false;
      // Balance events (balance-events.ts), set in the commit and written once it has gone through.
      let balance: (() => void) | undefined;
      const outcome = this.indexed(await this.ctx.storage.transaction(async txn => {
        // A refusal returns normally and so commits; with a replacement it must undo the rewind and copied rows, or every retry hits them.
        const result = await (async (): Promise<Outcome<MutationV2>> => {
        const state = this.read();
        if (!state || !this.member(state, player)) return fail(404, "room_not_found");
        const prior = this.retry(state, player, key, hash); if (prior) return prior;
        if (state.revision !== revision || state.branch !== branch) return fail(409, "stale_revision");
        // Open turns: the partner's turn names a revision past the last closing turn, so their phone holds it.
        if (open) this.acknowledgeClosing(state, player, revision);
        // A replacement first goes back to the start of this stage on a new branch (with the turns before it); the turn below takes its place.
        let turnBranch = branch;
        if (replaces !== undefined) { const refused = this.replaceLatestTurn(state, player, replaces); if (refused) return refused; turnBranch = state.branch; }
        if (recording.simulation_version !== (state.simulation_version ?? chapter(state).simulation_version)) return fail(422, "unsupported_simulation_version");
        const current = this.view(state, player, false);
        if (current.active_player_id !== player || current.active_role !== recording.role) return fail(409, "wrong_turn");
        let memory: { turn_id: string; recording: RecordingV2 } | null = null, beneath: { turn_id: string; recording: RecordingV2 } | null = null;
        // A hard room takes only first tries, and nothing once its run is over.
        if (current.hard?.over) return fail(409, "hard_run_over");
        if (current.hard && tries !== undefined && tries > 1) return fail(409, "hard_run_retry");
        if (recording.stage_id !== current.stage_id || recording.checkpoint_hash !== state.checkpoint.checkpoint_hash) return fail(409, "recording_context_mismatch");
        if (!this.capacity() || this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM turns").one().n >= MAX_TURNS) return fail(409, "room_history_full");
        if (recording.role === "a") {
          if (!acceptedRecording(recording)) return fail(422, "incomplete_first_turn");
          // Open turns: a stage's first turn may be either pip's, so it must be the one the checkpoint names.
          if (open && recording.player_slot !== current.player_slot) return fail(409, "wrong_turn");
        } else {
          // The memory: the stage's latest turn (before open turns, always its first).
          const turns = this.stageTurns(state);
          memory = { turn_id: turns.at(-1)!.turn_id, recording: this.turn(turns.at(-1)!.turn_id) };
          const { recording: memoryRecording } = memory, below = open ? turns.at(-2) : undefined;
          if (below) beneath = { turn_id: below.turn_id, recording: this.turn(below.turn_id) };
          // Open turns: it starts from the memory's hand-off world at its hand-off tick and, as a pass, outlasts the rest of it (open-turns.ts carryFits).
          // Turn k-2 is read only then, and only from turn 3 on. Published rules: never shorter than its memory.
          if (recording.source_recording_hash !== memoryRecording.recording_hash || (open ? !carryFits(recording, memoryRecording, beneath?.recording ?? null) :
            recording.duration_ticks < memoryRecording.duration_ticks)) return fail(409, "source_recording_mismatch");
          if (open && recording.player_slot !== current.player_slot) return fail(409, "wrong_turn");
          if (pass) {
            if (!acceptedRecording(recording)) return fail(422, "incomplete_second_turn");
            // The cap's turn must finish the stage.
            if (mustFinish(open!, state.stage_index, turns.length + 1)) return fail(409, "turn_must_finish");
          } else {
            const hashes = open ? checkpoint?.turn_hashes ?? [] : [checkpoint?.a_recording_hash];
            if (!acceptedRecording(recording) || !checkpoint || checkpoint.previous_checkpoint_hash !== state.checkpoint.checkpoint_hash ||
              canonicalJson(hashes) !== canonicalJson(open ? [...turns.map(turn => turn.recording_hash), recording.recording_hash] : [turns[0].recording_hash])) return fail(422, "incomplete_second_turn");
            if (this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM pairs").one().n >= MAX_PAIRS) return fail(409, "room_history_full");
          }
        }
        // Open turns name a turn by its number's letter; the first two are a and b, as before.
        const stage_index = state.stage_index, stage_id = current.stage_id, turn_id = open ? turnId(turnBranch, stage_index, this.nextTurn(state)) : `t${turnBranch}-${stage_index}-${recording.role}`;
        const pair_id = recording.role === "b" && !pass ? `p${turnBranch}-${stage_index}` : null;
        // Stage pay: the turns of the stage this closing turn completes, read before the stage moves on. A stage this
        // room already paid (on an earlier branch, before a redo or start over) pays nothing more (stagePaid).
        const stagePay = pollen !== undefined && stagePayOn(this.env), stageIds = stagePay && pair_id !== null && !stagePaid(this.ctx.storage, stage_id, Boolean(current.hard)) ? [...this.stageTurns(state).map(turn => turn.turn_id), turn_id] : null;
        state.revision++;
        // Each row is written in its stored form and measured; one past MAX_ROW_BYTES throws turn_too_large and the transaction keeps nothing.
        const compress = this.compress();
        this.insertTurn(turn_id, player, state.revision, recording);
        // Open turns: both phones hold every turn under this one, so each keeps only its fingerprint, but for the memory while
        // the stage goes on: a redo of this turn makes it the newest again (takeBackLatest).
        if (beneath) this.toFingerprint(beneath.turn_id, beneath.recording);
        if (open && memory && !pass) this.toFingerprint(memory.turn_id, memory.recording);
        // Copies sent back and already handed over go too (turn-copies.ts).
        if (open && !this.copiesAbsent) dropDeliveredCopies(this.ctx.storage);
        recordTries(this.ctx.storage, turn_id, recording.recording_hash, tries);
        recordEndReaction(this.ctx.storage, turn_id, recording.recording_hash, player, face, line);
        recordRunReactions(this.ctx.storage, turn_id, recording.recording_hash, player, track);
        recordMemberName(this.ctx.storage, player, name);
        { recordMemberLook(this.ctx.storage, player, look); recordTurnLook(this.ctx.storage, recording.recording_hash, player, look); }
        recordPersonality(this.ctx.storage, this.seatOf(state, player), personality);
        if (recording.role === "a") {
          state.a_turn_id = turn_id;
          if (open) state.open_stage = { passes: [] };
        } else if (pass) {
          state.open_stage = { passes: [...(state.open_stage?.passes ?? []), { turn_id, recording_hash: recording.recording_hash }] };
        } else {
          // Open turns: the pair holds its first and closing turns as fingerprints; the closing turn's row stays full until acknowledged.
          const first = this.turn(state.a_turn_id!);
          const pair: PairV2 = { pair_id: pair_id!, branch: turnBranch, stage_index, a: open ? fingerprint(first) : first, b: open ? fingerprint(recording) : recording, checkpoint: checkpoint! };
          this.ctx.storage.sql.exec("INSERT INTO pairs VALUES (?,?)", pair_id, storedRow(pair, compress));
          state.completed_pair_ids.push(pair_id!); state.checkpoint = checkpoint!; state.stage_index++; state.a_turn_id = null; delete state.open_stage;
        }
        if (pollen !== undefined) recordMember(this.ctx.storage, player, pollen);
        // A replaced turn was already paid for, so its replacement earns nothing more; an open turns pass earns nothing, so a stage pays as two turns do.
        // Stage pay: only the closing turn freezes facts, once for the stage and both members (a replacement too, as no earlier turn of the stage was paid).
        const partner = this.partnerOf(state, player);
        if (pollen !== undefined && !pass && (stagePay ? stageIds !== null && partner !== null : replaces === undefined)) {
          recordTurnFacts(this.ctx.storage, { room_id: state.room_id, recording_hash: recording.recording_hash, turn_id, player, partner,
            host: player === state.host_id, level_id: state.level_id, stage_id, role: recording.role, ticks: recording.duration_ticks, tries,
            premium: paid(chapter(state)), hard: Boolean(current.hard), complete: recording.role === "b" && state.stage_index >= chapter(state).stages.length, accepted_at: Date.now(),
            duel: duelPremium(duelLink(this.ctx.storage)), duel_held: duelHeld(duelLink(this.ctx.storage)), ...(stageIds ? this.stageFacts(stageIds, recording) : {}) });
        }
        // A duel room's run is over for the duel once it first finishes (duels/room-link.ts).
        if (recording.role === "b" && !pass && state.stage_index >= chapter(state).stages.length) {
          // Open turns: the checkpoint nests nothing, so the copy waits for the run a phone posts (postedRun).
          theirRun = keepTheirRun(this.ctx.storage, open ? null : state.checkpoint, Date.now(), turnBranch);
          markDuelDone(this.ctx.storage);
        }
        const receipt: ReceiptV2 = { schema_version: 2, room_id: state.room_id, idempotency_key: key, request_hash: hash, operation: "turns",
          accepted_revision: state.revision, branch: turnBranch, stage_index, stage_id, turn_id, recording_hash: recording.recording_hash, pair_id, checkpoint_hash: state.checkpoint.checkpoint_hash };
        const saved = this.saveReceipt(state, player, receipt);
        if (balanceOn(this.env)) {
          // The partner's last move reached this player at `at` (room_inbox_activity), so now is how long the reply took.
          const at = remoteRoomActivity(this.ctx.storage, player).at, gap = at === null ? NaN : Date.now() - Date.parse(at), fj = pollen?.fj_until ?? 0, level = state.level_id;
          balance = () => {
            const paidNow = fj > Date.now();
            if (Number.isFinite(gap) && gap >= 0) noteTurnGap(this.env, player, paidNow, level, gap);
            if (tries !== undefined) noteStageTry(this.env, player, paidNow, level, stage_id, tries, false);
          };
        }
        recordRemoteRoomActivity(this.ctx.storage, player, state.host_id, state.guest_id);
        queueTurnHint(this.ctx.storage, this.env, "relay", state, player);
        await scheduleGameplayNotifications(this.ctx.storage);
        return ok(saved);
        })();
        if (!result.ok && replaces !== undefined) txn.rollback();
        return result;
      }), false, player, hold);
      if (theirRun && outcome.ok) this.ctx.waitUntil(encodeTheirRun(this.ctx.storage));
      if (balance && outcome.ok) balance();
      return outcome;
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /** `safetyToken`: the caller's, so the block check reuses the pair gate's memo (pairBlocked). */
  async fork(player: string, value: unknown, redoDeviceHash?: string, safetyToken?: string, namesRefusal = false): Promise<Outcome<MutationV2>> {
    try {
      const input = object(value); exact(input, ["base_revision", "idempotency_key", "branch", "stage_index", ...(input.redo_request_id === undefined ? [] : ["redo_request_id"])]);
      const redoRequestId = input.redo_request_id === undefined ? undefined : text(input.redo_request_id, /^[a-f0-9]{64}$/);
      const revision = integer(input.base_revision, 0, Number.MAX_SAFE_INTEGER), branch = integer(input.branch, 0, MAX_BRANCHES - 1);
      const observed = this.read();
      if (!observed || !this.member(observed, player)) return fail(404, "room_not_found");
      const stageIndex = integer(input.stage_index, 0, chapter(observed).stages.length - 1), key = text(input.idempotency_key, IDEMPOTENCY_PATTERN);
      const hash = await digest(canonicalJson({ operation: "fork", ...input }));
      if (await this.pairBlocked(player, observed.host_id, observed.guest_id, safetyToken)) return fail(403, "player_blocked");
      if (redoRequestId !== undefined && redoDeviceHash !== undefined && !await this.env.PLAYERS.getByName(player).authorize(redoDeviceHash)) return fail(401, "invalid_auth");
      return this.indexed(await this.ctx.storage.transaction(async () => {
        const state = this.read();
        if (!state || !this.member(state, player)) return fail(404, "room_not_found");
        const prior = this.retry(state, player, key, hash); if (prior) return prior;
        if (state.revision !== revision || state.branch !== branch) return fail(409, "stale_revision");
        if (anyDeparture(this.ctx.storage)) return fail(409, "room_member_left");
        // A duel run counts as it first finished: going back would leave nothing the members could post as its proof.
        if (duelLink(this.ctx.storage)?.done) return fail(409, "nothing_to_fork");
        // A hard room goes back only through its own reset.
        if (this.hard.run(this.ctx.storage)) return fail(409, "hard_run_no_redo");
        // A start over's friend agrees by forking to the first stage (redo-control.ts startOverConsent); the run goes (wipeRun).
        const over = redoRequestId !== undefined && startOverConsent(this.ctx.storage, this.position(state), player, redoRequestId);
        if (redoRequestId !== undefined) {
          if (over) {
            if (stageIndex !== 0 || duelLink(this.ctx.storage)) return fail(409, "redo_source_changed");
          } else {
            if (stageIndex !== state.stage_index) return fail(409, "redo_source_changed");
            const consent = consentToRedo(this.ctx.storage, this.redoSource(state), player, redoRequestId); if (!consent.ok) return consent;
          }
        }
        if (stageIndex > state.stage_index || (stageIndex === state.stage_index && !state.a_turn_id)) return fail(409, "nothing_to_fork");
        // A chapter's branch limit counts only attempts the server holds in full; offloaded ones are hashes. A start over
        // holds nothing after it, so only the branch number's own limit applies.
        const redo = redoRequestId !== undefined && !over;
        if (redo) { const stuck = this.goBackRefused(state, namesRefusal); if (stuck) return stuck; }
        else if (over ? state.branch + 1 >= MAX_BRANCHES : !this.branchRoom(state)) return fail(409, "room_history_full");
        // The friend who asked for this redo hears that it was agreed (redo_accepted), after the fork clears the outbox.
        const asker = redo ? this.redoSource(state)?.second_player_id ?? null : null;
        if (over) this.wipeRun(state.branch + 1);
        // A redo takes back only the turn it asks about; any other fork goes to the start of its stage.
        if (redo) this.takeBackLatest(state); else this.rewind(state, stageIndex);
        state.revision++;
        if (redoRequestId !== undefined) acceptedRedo(this.ctx.storage);
        const receipt: ReceiptV2 = { schema_version: 2, room_id: state.room_id, idempotency_key: key, request_hash: hash, operation: "fork",
          accepted_revision: state.revision, branch: state.branch, stage_index: stageIndex, stage_id: chapter(state).stages[stageIndex].id,
          turn_id: null, recording_hash: null, pair_id: null, checkpoint_hash: state.checkpoint.checkpoint_hash };
        const saved = this.saveReceipt(state, player, receipt);
        stubReleased(this.ctx.storage, state);
        if (redoRequestId !== undefined) recordRemoteRoomActivity(this.ctx.storage, player, state.host_id, state.guest_id);
        clearTurnHints(this.ctx.storage);
        if (asker !== null && redoRequestId !== undefined) queueRedoHint(this.ctx.storage, this.env, "relay", state, asker, redoRequestId, "redo_accepted");
        await scheduleGameplayNotifications(this.ctx.storage);
        return ok(saved);
      }), true, player);
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /**
   * A hard room's slip (v2/hard-mode.ts): one request, one transaction. The
   * slipping player, on their turn, sends the room they played on; the room
   * goes back to its first stage on a new branch (a fork) when it has
   * anything to undo, or only moves its revision when the slip was the first
   * turn, and records who slipped with the slip's recording, checkpoint and
   * memory (under open turns with the turns under it, which the phone sends:
   * a chain that does not match drops the slip). When the room has no space left for a whole new run it keeps
   * the slip and ends the run (over) instead. A resend answers the same.
   */
  async hardReset(player: string, value: unknown): Promise<Outcome<{ room: RoomSnapshotV2; failure: Failure }>> {
    try {
      const observed = this.read();
      if (!observed || !this.member(observed, player)) return this.unavailable(player);
      if (!this.hard.run(this.ctx.storage)) return fail(409, "not_hard_room");
      const stages = chapter(observed).stages.length;
      const input = parseReset(value, stages);
      const hash = await digest(canonicalJson({ operation: "hard-reset", ...input }));
      // A slip that does not check is dropped, never the reset: the room must start again.
      let slipRecording: RecordingV2 | null = null;
      if (input.slip !== undefined) { try { slipRecording = await recordingV2(input.slip, observed); } catch { slipRecording = null; } }
      // Open turns rooms take only packed turns, so their slips are packed too.
      if (slipRecording && isPacked(slipRecording) && !packedRoom(this.ctx.storage) && !chapter(observed).open_turns) slipRecording = null;
      // Open turns: the turns under the slip's memory, from the phone's copy (the room holds them as fingerprints),
      // each a whole packed turn whose hash is its own; matched to the stage's turns below.
      let chainRecordings: RecordingV2[] = [];
      if (slipRecording && input.chain !== undefined) {
        try { for (const turn of input.chain) chainRecordings.push(await recordingV2(turn, observed)); } catch { slipRecording = null; chainRecordings = []; }
      }
      if (await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      return this.indexed(await this.ctx.storage.transaction(async () => {
        const state = this.read();
        if (!state || !this.member(state, player)) return this.unavailable(player);
        const done = priorReset(this.ctx.storage, player, input.idempotency_key, hash);
        if (done) return ok({ room: this.view(state, player), failure: done });
        if (state.revision !== input.base_revision || state.branch !== input.branch) return fail(409, "stale_revision");
        if (anyDeparture(this.ctx.storage)) return fail(409, "room_member_left");
        const current = this.view(state, player);
        if (current.active_role === "complete") return fail(409, "hard_run_complete");
        if (current.hard?.over) return fail(409, "hard_run_over");
        if (current.active_player_id !== player) return fail(409, "hard_not_your_turn");
        if (input.stage_index !== state.stage_index || input.role !== current.active_role) return fail(409, "stale_revision");
        // The slip's memory is the stage's latest turn, held in full; under open turns a later one also keeps the turns
        // before it (chain), which the phone sent: they must be exactly the stage's turns under the memory, in order.
        const stageTurns = input.role === "b" ? this.stageTurns(state) : [];
        const prior = stageTurns.length ? this.turn(stageTurns.at(-1)!.turn_id) : null;
        const under = stageTurns.slice(0, -1).map(turn => turn.recording_hash);
        const chained = chainRecordings.length === under.length && chainRecordings.every((turn, i) => turn.recording_hash === under[i]);
        const slip: Slip | null = slipRecording && chained && !(prior && isFingerprint(prior)) && slipRecording.stage_id === current.stage_id && slipRecording.role === input.role && slipRecording.checkpoint_hash === state.checkpoint.checkpoint_hash
          ? { recording: slipRecording, checkpoint: state.checkpoint, prior, ...(chainRecordings.length ? { chain: chainRecordings } : {}) } : null;
        const failure: Failure = { by: player, stage_index: state.stage_index, role: input.role, reason: input.reason, at: new Date().toISOString() };
        const progress = state.stage_index > 0 || state.a_turn_id !== null;
        // Only a reset with progress to undo needs a branch; a first-turn slip always fits.
        const room = !progress || this.hardRunSpace(state);
        if (progress && room) {
          state.checkpoint = initialCheckpoint(state);
          state.completed_pair_ids = []; state.a_turn_id = null; delete state.open_stage; state.stage_index = 0; state.branch++;
        }
        state.revision++;
        this.write(state);
        recordFailure(this.ctx.storage, this.hard, player, input.idempotency_key, hash, failure, slip, progress && !room);
        if (progress && room) stubReleased(this.ctx.storage, state);
        recordRemoteRoomActivity(this.ctx.storage, player, state.host_id, state.guest_id);
        clearTurnHints(this.ctx.storage);
        queueTurnHint(this.ctx.storage, this.env, "relay", state, player);
        await scheduleGameplayNotifications(this.ctx.storage);
        return ok({ room: this.view(state, player), failure });
      // A reset never reopens a settled room, so the index needs no push (as a turn).
      }), false, player);
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /**
   * Whether a hard room can hold one more whole run after this one: a branch
   * to fork to under the room's and chapter's limits, and turns, pairs and
   * receipts for every stage of it (two turns a stage, or under open turns
   * each stage's cap, the most a stage can take).
   */
  private hardRunSpace(state: RoomStateV2): boolean {
    const count = (table: string) => this.ctx.storage.sql.exec<{ n: number }>(`SELECT COUNT(*) AS n FROM ${table}`).one().n;
    const stages = chapter(state).stages.length, open = chapter(state).open_turns;
    const turns = open ? open.caps.reduce((sum, cap) => sum + cap, 0) : 2 * stages;
    const held = state.branch + 2 - offloadedCount(this.ctx.storage);
    return state.branch + 1 < MAX_BRANCHES && held <= Math.min(MAX_BRANCHES, chapter(state).max_branches ?? MAX_BRANCHES) &&
      count("turns") + turns <= MAX_TURNS && count("pairs") + stages <= MAX_PAIRS && count("operations") + turns <= MAX_OPERATIONS;
  }
  /** A hard room's kept slips for its members (GET .../hard). */
  hardFailures(player: string, since = 0): Promise<Outcome<HardFailures>> {
    return this.project(() => {
      if (!this.memberView(player)) return fail(404, "room_not_found");
      const view = failuresView(this.ctx.storage, this.hard, since);
      if (!view) return fail(409, "not_hard_room");
      const state = this.read();
      return ok(state ? { ...view, ...roomMasks(this.ctx.storage, state) } : view);
    });
  }
  collection(player: string, typed?: number): Promise<Outcome<{ pairs: { pair_id: string; branch: number; stage_index: number; a_hash: string; b_hash: string; checkpoint_hash: string }[]; active_pair_ids: string[]; typed_chat?: TypedChatView }>> {
    return this.project(() => {
      const state = this.read();
      if (!state || !this.member(state, player)) return this.unavailable(player);
      // A text row (stubs, and rows from before COMPRESSED_ROOMS) is read in SQL; a deflated one is read here, one row at a time.
      type Facts = { pair_id: string; branch: number; stage_index: number; a_hash: string; b_hash: string; checkpoint_hash: string };
      const pairs: Facts[] = [];
      for (const row of this.ctx.storage.sql.exec<Facts & { packed: ArrayBuffer | null }>(
        "SELECT pair_id,CASE WHEN typeof(data)='blob' THEN data END AS packed,CASE WHEN typeof(data)='text' THEN json_extract(data,'$.branch') END AS branch,CASE WHEN typeof(data)='text' THEN json_extract(data,'$.stage_index') END AS stage_index,CASE WHEN typeof(data)='text' THEN json_extract(data,'$.a.recording_hash') END AS a_hash,CASE WHEN typeof(data)='text' THEN json_extract(data,'$.b.recording_hash') END AS b_hash,CASE WHEN typeof(data)='text' THEN json_extract(data,'$.checkpoint.checkpoint_hash') END AS checkpoint_hash FROM pairs ORDER BY rowid"
      )) {
        const { packed, ...facts } = row;
        if (packed === null) { pairs.push(facts); continue; }
        const pair = parseRow<PairV2>(packed);
        pairs.push({ pair_id: row.pair_id, branch: pair.branch, stage_index: pair.stage_index, a_hash: pair.a.recording_hash, b_hash: pair.b.recording_hash, checkpoint_hash: pair.checkpoint.checkpoint_hash });
      }
      // The replay list also carries the typed chat the phone lacks, so its own copy is filled with no extra request.
      return ok({ pairs, active_pair_ids: state.completed_pair_ids, ...this.newTyped(state, player, { typed }) });
    });
  }
  /**
   * Standalone rooms: every turn's sent face, live, offloaded or replay-transferred alike, and with `tracks` every turn's run reactions beside them.
   * Without `packs` a pack face reads as its everyday stand-in (end-reactions.ts shownFace).
   */
  endReactions(player: string, tracks = false, packs: FaceVersion = 0): Promise<Outcome<EndReactionsList & { run_reactions?: RunReactionsView }>> {
    return this.project(() => this.memberView(player)
      ? ok({ ...endReactionsList(this.ctx.storage, packs), ...(tracks ? { run_reactions: runReactionsView(this.ctx.storage, packs) } : {}) }) : fail(404, "room_not_found"));
  }
  /** Standalone rooms: every turn's sent try count, live, offloaded or replay-transferred alike. */
  tries(player: string): Promise<Outcome<TurnTriesView>> {
    return this.project(() => this.memberView(player) ? ok(turnTriesView(this.ctx.storage)) : fail(404, "room_not_found"));
  }
  pairRecording(player: string, id: string): Promise<Outcome<PairV2>> {
    return this.project(() => {
      const state = this.read();
      if (!state || !this.member(state, player)) return this.unavailable(player);
      const row = this.ctx.storage.sql.exec<{ data: RowData }>("SELECT data FROM pairs WHERE pair_id=?", id).toArray()[0];
      if (!row) return fail(404, "pair_not_found");
      if (isStub(row.data)) return fail(410, "history_offloaded");
      return ok(parseRow<PairV2>(row.data));
    });
  }
  /** Pair reactions name their author by real id, and strangers never use them (the game has no such call): a stand-in room refuses them. */
  reactions(player: string, pairId: string) { return this.project(() => strangersRoom(this.ctx.storage) ? fail(409, "public_duel_reactions_off") : getPairReactions(this.ctx.storage, this.memberView(player), player, pairId)); }
  reactionOperation(player: string, key: string) { return this.project(() => strangersRoom(this.ctx.storage) ? fail(409, "public_duel_reactions_off") : getReactionOperation(this.ctx.storage, this.memberView(player), player, key)); }
  async react(player: string, pairId: string, value: unknown): Promise<Outcome<ReactionMutation>> {
    try {
      const available = await this.reactions(player, pairId); if (!available.ok) return available;
      const input = await parseReaction(pairId, value);
      const observed = this.stored();
      if (observed && await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
      return this.ctx.storage.transactionSync(() => mutateReaction(this.ctx.storage, this.memberView(player), player, input));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); return fail(500, "reaction_storage_error"); }
  }
  /**
   * Why a member may not read this turn's photo now, or null (photo-gate.ts): only a photo that exists is checked, and,
   * while photos are on, never for its owner. `on`: photos are switched on by the server (the router passes it). `report`: a report on the photo looks at it whatever the rules now say.
   */
  private async photoReadBlock(player: string, turn: string, report: boolean, on = true): Promise<Outcome<never> | null> {
    const room = this.memberView(player), state = room ? readPhoto(this.ctx.storage, turn) : null;
    if (!room || !state?.sha256 || report) return null;
    // Switched off: a stored photo is read by nobody, its owner included; it stays stored and its owner may still delete it.
    if (!on) return fail(403, PHOTOS_OFF);
    if (state.owner_player_id === player) return null;
    if (state.hidden_for?.includes(player)) return fail(403, "photo_hidden");
    if (roomClosed(this.ctx.storage) || !await photosBetween(this.env, room.host_id, room.guest_id)) return fail(403, PHOTOS_OFF);
    return null;
  }
  /** GET /v2/rooms/<id>/photo-gate: whether this room takes photos between its two members now, for the phone's button and prompt. */
  async photoGate(player: string): Promise<Outcome<{ schema_version: 1; allowed: boolean }>> {
    const room = this.memberView(player);
    const allowed = room !== null && !roomClosed(this.ctx.storage) && await photosBetween(this.env, room.host_id, room.guest_id);
    return this.project(() => ok({ schema_version: 1 as const, allowed }));
  }
  /** After a report on this photo: it is hidden from the reporter from now on (safety-routes.ts). */
  hidePhoto(player: string, turn: string, revision: number, hash: string): Outcome<{ hidden: boolean }> {
    if (!this.memberView(player)) return fail(404, "room_not_found");
    const state = readPhoto(this.ctx.storage, turn);
    if (!state || state.owner_player_id === player || state.photo_revision !== revision || state.sha256 !== hash) return ok({ hidden: false });
    if (!state.hidden_for?.includes(player)) this.ctx.storage.sql.exec("UPDATE photos SET data=? WHERE turn_id=?", JSON.stringify({ ...state, hidden_for: [...(state.hidden_for ?? []), player] }), turn);
    return ok({ hidden: true });
  }
  /** A delivery names both members by real id, and a stand-in room takes no photos (photos.ts mutatePhoto): it refuses the read and the ack. */
  async photoDelivery(player: string, turn: string, report = false, on = true) { if (strangersRoom(this.ctx.storage)) return fail(403, "public_duel_photos_off"); await this.retireIfPurging(); return await this.photoReadBlock(player, turn, report, on) ?? this.project(() => photoDelivery(this.ctx.storage, this.memberView(player), player, turn)); }
  async acknowledgePhoto(player: string, turn: string, value: unknown) {
    if (strangersRoom(this.ctx.storage)) return fail(403, "public_duel_photos_off");
    await this.retireIfPurging();
    try { return this.ctx.storage.transactionSync(() => acknowledgePhoto(this.ctx.storage, this.memberView(player), player, turn, value)); }
    catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  async photo(player: string, turnId: string, on = true) { await this.retireIfPurging(); return await this.photoReadBlock(player, turnId, false, on) ?? this.project(() => getPhoto(this.ctx.storage, this.memberView(player), player, turnId)); }
  photoOperation(player: string, key: string) { return this.project(() => getPhotoOperation(this.ctx.storage, this.memberView(player), player, key)); }
  async updatePhoto(player: string, turnId: string, value: unknown, remove = false): Promise<Outcome<PhotoMutation>> {
    try {
      const observed = this.memberView(player);
      if (!observed) return fail(404, "room_not_found");
      text(turnId, PHOTO_TURN_PATTERN, "invalid_photo_turn");
      const hash = text(object(value).recording_hash, /^[a-f0-9]{64}$/);
      const accepted = this.ctx.storage.sql.exec<{ player_id: string; data: RowData }>("SELECT player_id,data FROM turns WHERE turn_id=?", turnId).toArray()[0];
      if (!accepted || accepted.player_id !== player) return fail(404, "turn_not_found");
      if (parseRow<RecordingV2>(accepted.data).recording_hash !== hash) return fail(409, "photo_recording_mismatch");
      const input = await parsePhotoMutation(turnId, value, remove);
      if (!remove) {
        if (await interactionBlocked(this.env, observed.host_id, observed.guest_id)) return fail(403, "player_blocked");
        if (!(await this.env.SAFETY_PROFILES.getByName(player).terms(player)).accepted) return fail(403, "terms_acceptance_required");
      }
      // Friends now with Photos on both sides: asked before the transaction, only for an upload into an open room.
      const between = !remove && !roomClosed(this.ctx.storage) && await photosBetween(this.env, observed.host_id, observed.guest_id);
      return this.ctx.storage.transactionSync(() => mutatePhoto(this.ctx.storage, this.memberView(player), player, input, between));
    } catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); return fail(500, "photo_storage_error"); }
  }
  /**
   * The erase always tells the other member's room index, so no index row
   * keeps the erased member's id (room-index-sync.ts). A queue match room still in play
   * (public Play with a friend, never a duel's) names its other player as `match_partner`, and its tombstone says a member
   * left it, so the partner's list reads it so (room-inbox.ts); the caller tells them (public-match-rules.ts publicRoomLeft)
   * and never passes the field on. One already idle past the public match limit reads expired instead, as its next read
   * would have made it, and names nobody.
   */
  /** `retire` (retired-rooms.ts): the room's level version is no longer offered, so its tombstone reads "retired" and the lists leave it out instead of showing it closed. */
  async eraseForPlayer(player: string, pendingCreation = false, retire = false, keepDuel = false): Promise<Outcome<{ deleted: boolean; match_partner?: string }>> {
    let erased: { room_id: string; partner: string | null; hint: LiveHint | null } | null = null;
    // Balance events: a room closed while still in play.
    let dead: (() => void) | undefined;
    let matchPartner: string | null = null;
    const result = await this.ctx.storage.transaction(async () => {
    const state = this.stored();
    if (!state && pendingCreation) {
      this.ctx.storage.sql.exec("INSERT OR IGNORE INTO room VALUES (1,?)", '{"deleted":true}'); return ok({ deleted: true });
    }
    if (!state || !this.member(state, player)) return fail(404, "room_not_found");
      // A duel's room with its run not done closes only once the duel says it is over (duels/routes.ts duelRoomOpen).
      const duel = keepDuel ? duelLink(this.ctx.storage) : null;
      if (duel && !duel.done) return fail(409, "duel_room_open");
      erased = { room_id: state.room_id, partner: player === state.host_id ? state.guest_id : state.host_id, hint: this.liveHintFrom(state) };
      const inPlay = this.memberRoomState(player) === "in_play";
      if (balanceOn(this.env) && inPlay) {
        const level = state.level_id, index = state.stage_index, stages = chapter(state).stages, stage = stages[index]?.id ?? "", fj = memberUntil(this.ctx.storage, player);
        dead = () => { const paidNow = fj > Date.now(); noteRoomDead(this.env, player, paidNow, level, index, stages.length); noteStageTry(this.env, player, paidNow, level, stage, 0, true); };
      }
      // A queue room already idle past the public match limit ended by itself (noteIdle): closing it is no leave.
      const queueRoom = inPlay && erased.partner !== null && publicRoomMasks(this.ctx.storage) !== null && !duelLink(this.ctx.storage);
      const idle = queueRoom && Date.now() >= idleEndsAt(Date.parse(state.updated_at));
      if (queueRoom && !idle) matchPartner = erased.partner;
    await this.eraseRoom(retire ? "retired" : idle ? "expired" : matchPartner ? "left" : "closed");
    return ok({ deleted: true });
    });
    const done = erased as { room_id: string; partner: string | null; hint: LiveHint | null } | null;
    // The erase push always reaches the partner; a live hint rides on it.
    if (result.ok && dead) dead();
    if (result.ok && done?.partner) pushRoomIndex(this.ctx, this.env, done.room_id, 2, [done.partner], member => this.projection(member), done.hint ? { to: done.partner, hint: done.hint } : undefined);
    return result.ok && matchPartner ? ok({ ...result.value, match_partner: matchPartner }) : result;
  }
  /** Erases the whole room for both members; the caller owns the transaction and has checked membership. */
  /** `tombstone`: what the members' lists read (room-inbox.ts): closed by a member, a queue room that ended by itself, or one its other player left. */
  private async eraseRoom(tombstone: "closed" | "expired" | "left" | "retired" = "closed"): Promise<void> {
    this.ctx.storage.sql.exec("UPDATE room SET data=? WHERE id=1", tombstone === "closed" ? '{"deleted":true}' : `{"deleted":true,"${tombstone}":true}`);
    clearRoomInboxActivity(this.ctx.storage);
    this.ctx.storage.sql.exec("DELETE FROM turns"); this.ctx.storage.sql.exec("DELETE FROM pairs"); this.ctx.storage.sql.exec("DELETE FROM operations");
    this.ctx.storage.sql.exec("DELETE FROM photos"); this.ctx.storage.sql.exec("DELETE FROM photo_operations"); clearDelivery(this.ctx.storage);
    clearPairReactions(this.ctx.storage);
    clearReplayTransfer(this.ctx.storage);
    clearHistory(this.ctx.storage);
    clearTurnTries(this.ctx.storage);
    clearTurnCopies(this.ctx.storage); this.copiesAbsent = true;
    clearEndReactions(this.ctx.storage);
    clearRunReactions(this.ctx.storage);
    clearTypedChat(this.ctx.storage);
    clearMemberNames(this.ctx.storage);
    clearPollenRoom(this.ctx.storage);
    clearLooks(this.ctx.storage);
    clearDuelLink(this.ctx.storage);
    clearPublicRoom(this.ctx.storage);
    clearHard(this.ctx.storage, this.hard);
    resetRedo(this.ctx.storage);
    clearReplayExpiry(this.ctx.storage);
    clearTurnHints(this.ctx.storage); await scheduleNotifications(this.ctx.storage);
    // Last, so nothing after it can roll back the drop under the cached answer in room-departure.ts.
    clearDepartures(this.ctx.storage);
  }
  /**
   * A member leaves a room that is finished for them: their photos, photo
   * deliveries and reactions are erased and they stop being a member, while the
   * partner keeps the room, its replay and both players' turns. The last member
   * out erases the whole room. 404 means the caller is no longer a member.
   */
  async leaveFinished(player: string): Promise<Outcome<{ left: true }>> {
    // The partner's index row picks up partner_left; a leave is not an erasure, so the push stays flag-gated.
    return this.indexed(await this.ctx.storage.transaction(async () => {
      const state = this.memberView(player);
      if (!state) return fail(404, "room_not_found");
      if (this.memberRoomState(player) !== "finished") return fail(409, "room_not_closed");
      const partner = player === state.host_id ? state.guest_id : state.host_id;
      // The partner is waiting for an attempt only a member's phone still holds.
      if (partner !== null && storedAttempts(this.ctx.storage).some(record => record.state === "offloaded" && record.wanted.includes(partner))) return fail(409, "history_offload_active");
      if (partner === null || departed(this.ctx.storage, partner)) { await this.eraseRoom(); return ok({ left: true }); }
      for (const turn of erasePlayerPhotos(this.ctx.storage, player)) clearDelivery(this.ctx.storage, turn);
      erasePlayerReactions(this.ctx.storage, player);
      eraseEndReactionsOf(this.ctx.storage, player);
      eraseRunReactionsOf(this.ctx.storage, player);
      eraseTypedChatOf(this.ctx.storage, this.seatOf(state, player));
      eraseMemberName(this.ctx.storage, player);
      erasePersonality(this.ctx.storage, this.seatOf(state, player));
      eraseMemberLook(this.ctx.storage, player);
      eraseTurnLooksOf(this.ctx.storage, player);
      recordDeparture(this.ctx.storage, player);
      return ok({ left: true });
    }), true, player);
  }
  /**
   * Binding only (POST /v1/pollen/turn-claims): the frozen facts of one of `player`'s accepted turns.
   * Read only; facts outlive replay transfer and history offload, which never touch them.
   */
  /** The duel this room plays for, or null (duels/room-link.ts); a retried premium turn's hook asks it. */
  duelLinkOf(): DuelLink | null { return duelLink(this.ctx.storage); }
  /**
   * Binding only, for the match queue's 2-day check (queue/routes.ts): whether each member has played a turn here. The
   * host's pip starts the first stage, so a turn waiting for its pair, an open stage, or any finished pair means the host played;
   * the guest played once a pair finished or a pass of theirs is in. Null for a room that is gone.
   */
  queuePlayed(): { host_id: string; guest_id: string | null; host: boolean; guest: boolean } | null {
    const state = this.read();
    if (!state) return null;
    const passes = state.open_stage?.passes.length ?? 0, paired = state.stage_index > 0 || state.completed_pair_ids.length > 0;
    return { host_id: state.host_id, guest_id: state.guest_id, host: paired || state.open_stage !== undefined || state.a_turn_id !== null, guest: state.guest_id !== null && (paired || passes > 0) };
  }
  /**
   * A duel room's note for its duel at the room as it is now (duels/turn-hook.ts roomNote), for one of its members:
   * a turn's retry (v2/routes.ts) and a phone's sync (duels/routes.ts) note the room in this one request. Null for a
   * room with no duel or a reader who is not a member; `made` null when the room's time cannot be read.
   */
  async duelNote(player: string): Promise<{ link: DuelLink; made: DuelNote | null } | null> {
    const link = duelLink(this.ctx.storage), state = link ? this.read() : null;
    if (!link || !state || !this.member(state, player)) return null;
    const room = this.view(state, player, false);
    try { return { link, made: await roomNote(room, link, this.duelProgress(state), undefined, ownProof(room, encodeProof)) }; } catch (error) {
      logWarning("duel_note_failed", { code: logCode(error) });
      return { link, made: null };
    }
  }
  /** A public duel's other pair, from its board once this room's run finished: who may watch the run (duels/their-run.ts). */
  duelTheirRunViewers(ids: string[]): boolean { return setTheirRunViewers(this.ctx.storage, ids); }
  /** Binding only: a friend duel's run for one of the other pair (duels/their-run.ts), in the blob format. */
  /** `looks` (POLLEN_LOOKS on): also each turn's look by recording hash (pollen/room-looks.ts), so the run plays in the looks it was played in. */
  async theirRun(viewer: string, now: number = Date.now(), looks = false): Promise<Outcome<TheirRun & { turn_looks?: Record<string, Look> }>> {
    const run = await serveTheirRun(this.ctx.storage, viewer, now);
    return run.ok && looks ? ok({ ...run.value, turn_looks: turnLooks(this.ctx.storage) }) : run;
  }
  /** Binding only: one of the other pair keeps the run named by `digest`; the copy goes once both do. */
  acknowledgeTheirRun(viewer: string, digest: string): Outcome<{ kept: boolean }> { return acknowledgeTheirRun(this.ctx.storage, viewer, digest); }
  /** Binding only: the board's sweep drops the copy (keep over) or an erased player from it. */
  dropTheirRun(duelId: string, player: string | null): boolean { return dropTheirRun(this.ctx.storage, duelId, player); }
  /** A stage's facts (stage pay) answer either member, each from their own side (partnerFacts). */
  pollenTurnFacts(player: string, recordingHash: string): Outcome<TurnFacts> {
    const facts = turnFacts(this.ctx.storage, recordingHash);
    if (facts?.stage && facts.partner_id === player) return ok(partnerFacts(facts));
    return facts && facts.player_id === player ? ok(facts) : fail(404, "pollen_turn_not_found");
  }
  /**
   * Binding only (POST /v1/pollen/clear-claims): the facts of the turn that finished this room's chapter,
   * for a member of the room. Read only.
   */
  pollenClearFacts(player: string): Outcome<TurnFacts> {
    const state = this.stored() ?? transferredRoom(this.ctx.storage);
    const facts = state && this.member(state, player) ? completionFacts(this.ctx.storage) : null;
    return facts ? ok(facts) : fail(404, "pollen_clear_not_found");
  }
  /**
   * Binding only (operator clear-name): deletes `player`'s stored name. When a row went, the other
   * member's room index row is pushed again so it stops showing the name.
   */
  clearMemberName(player: string): boolean {
    const cleared = this.ctx.storage.transactionSync(() => eraseMemberName(this.ctx.storage, player));
    const state = cleared ? this.stored() : null;
    const partner = state ? this.partnerOf(state, player) : null;
    if (state && partner) pushRoomIndex(this.ctx, this.env, state.room_id, 2, [partner], member => this.projection(member));
    return cleared;
  }
}

// A RoomV2 nobody has written to answers these reads as an empty room did, and stores nothing.
const roomNotFound = () => fail(404, "room_not_found");
answerWhileBlank(RoomV2, {
  join: async () => fail(404, "invite_not_found"), resolvesInvitation: () => false, memberRoomState: () => "gone", notificationEligible: () => false,
  stageCount: () => 2, friendInvite: roomNotFound, inboxProjection: roomNotFound, indexEntry: () => observeRoom(roomNotFound),
  safetyMembers: async () => roomNotFound(), snapshot: async () => roomNotFound(), snapshotIfChanged: async () => roomNotFound(), lobbySnapshot: async () => roomNotFound(),
  operation: async () => roomNotFound(), collection: async () => roomNotFound(), pairRecording: async () => roomNotFound(), reactions: async () => roomNotFound(),
  reactionOperation: async () => roomNotFound(), photo: async () => roomNotFound(), photoGate: async () => roomNotFound(), hidePhoto: () => roomNotFound(), photoOperation: async () => roomNotFound(), photoDelivery: async () => roomNotFound(),
  redo: async () => roomNotFound(), redoGated: async () => roomNotFound(), history: async () => roomNotFound(), tries: async () => roomNotFound(), endReactions: async () => roomNotFound(), interactionAllowed: async () => roomNotFound(), partnerPresence: async () => roomNotFound(),
  hardReset: async () => roomNotFound(), hardFailures: async () => roomNotFound(), clearMemberName: () => false, duelLinkOf: () => null, queuePlayed: () => null,
  typedChatPost: async () => roomNotFound(), typedChatReady: async () => roomNotFound(), typedChatReport: async () => roomNotFound(), typedChatForget: () => false,
  // As a room with no duel answers them (duels/their-run.ts), without making tables first.
  theirRun: async () => fail(410, "their_run_gone"), acknowledgeTheirRun: () => fail(404, "their_run_not_found"), dropTheirRun: () => false,
  pollenTurnFacts: () => fail(404, "pollen_turn_not_found"), pollenClearFacts: () => fail(404, "pollen_clear_not_found"),
  photoPurgeCensus: () => noPhotos(), photoPurge: async () => ({ retired: 0, failed: 0, failures: [] })
});
