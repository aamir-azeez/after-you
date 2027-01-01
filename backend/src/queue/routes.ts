import { ApiError, IDEMPOTENCY_PATTERN, boundedJson, digest, inviteRoomId, isObject } from "../protocol";
import { flags, type ServerVars } from "../flags";
import { clientReach } from "../app-status";
import { logWarning, errorCode } from "../log";
import { makeMatchHint, notificationsConfigured } from "../notifications";
import { pooled } from "../room-inbox";
import { reserveWithinRoomLimit, roomLimitReached, MAX_INDEXED_ROOM_LINKS, type WaitUntil } from "../room-limit";
import { settleFromRoomIndex } from "../room-index-lists";
import { noteMatch } from "../match-partners";
import { CHAPTERS, creatable, paid } from "../v2/chapters";
import { CHAPTER_NOT_OPEN, chapterOpen, openChapters } from "../v2/chapter-unlocks";
import { boardChapter, boardKey } from "../leaderboards/boards";
import { publicOpenTo } from "../leaderboards/member";
import { abilityReader } from "../v2/ability-rooms";
import { energyOn, looksOn } from "../pollen/features";
import type { EnergyView } from "../pollen/energy";
import type { PollenMember } from "../pollen/turn-facts";
import type { LiveHint } from "../live";
import { BONKS, type ChapterAdapter } from "../v2/chapter-types";
import { matchedRules } from "../v2/matched-rules";
import { joinNeeds } from "../v2/open-turns";
import { onceMore, withEnergy } from "../duels/energy-charge";
import { shownName } from "../display-names";
import { addPublicRefs, joiners, publicDuelsOn, type Seated } from "../duels/public-routes";
import { mutual } from "../duels/party";
import { duelsAt, party, recentStarts } from "../duels/routes";
import { leaveHold } from "../public-match-rules";
import { newPublicDuel } from "../duels/public";
import { knownKey, type Duel, type Side } from "../duels/model";
import { duelHintsOn } from "../duels/news";
import { MAX_MEMBER_DUELS, MAX_RECENT_DUELS } from "../duels/rules";
import { LEVEL_PRICES } from "../pollen/level-unlocks";
import { QUEUE_HEADER, QUEUE_MODES, QUEUE_RULES, queueName, type QueueMode } from "./rules";
import type { JoinAnswer, Made as MadeGame, QueueJoin, QueueProposal, QueueRefund, QueueSettle, QueueView, ReleaseNote } from "./match-queue";

/**
 * The match queue's routes (queue/match-queue.ts holds the queue; the app's side is game/services/queue_client.gd), after
 * auth(), each mode absent (404) while its CONFIG flag is off:
 * - POST   /v1/queue/<duel|friend>: join, {schema_version: 1, idempotency_key, levels: ["level_id@version", ...]}. One
 *   sprout per player at the join (duels/energy-charge.ts withEnergy, keyed by the entry), given back on a leave or an
 *   expiry with no match; a match keeps it. A retry with the same key answers the same entry and never pays twice.
 * - GET    /v1/queue/<mode>/me: the player's entries.
 * - POST   /v1/queue/friend/<entry_id>/accept: the Accept tap on a match card; it counts as answering at the settle.
 * - DELETE /v1/queue/<mode>/<entry_id>: leave. Leaving twice, or an entry that is gone, answers the list.
 * Every one of them also does the queue's due work on the way (tend): refunds owed, matches past their window settled,
 * the caller's paused queues woken, and new matches made while some entry has not been looked at yet. So an idle read
 * is auth plus one queue request, and the queue sweep (sweepQueues, its own operator action) takes up whatever no request did.
 *
 * Requests (Cloudflare Free plan): a join is auth, joiners (Member and SafetyProfile per player), the spend (one Player
 * each) and the queue, plus a match when one is due: per claim the queue twice (claim, finish; a third for a duel with a party), a Member and SafetyProfile
 * per seat, and the game (a duel: the board, the players' party rows; a room: the two Players and the room).
 */
const JOIN_PATH = /^\/v1\/queue\/(duel|friend)$/;
const ME_PATH = /^\/v1\/queue\/(duel|friend)\/me$/;
const ACCEPT_PATH = /^\/v1\/queue\/(friend)\/([A-Za-z0-9_-]{1,80})\/accept$/;
/** An entry; `/waiting` after it leaves the line only, so a match made meanwhile stays. */
const ENTRY_PATH = /^\/v1\/queue\/(duel|friend)\/([A-Za-z0-9_-]{1,80})(\/waiting)?$/;

/** Each chapter as the app names it ("level_id@version"), with its board. */
const LEVELS: ReadonlyMap<string, { adapter: ChapterAdapter; board: string }> = new Map(CHAPTERS.map(row =>
  [`${row.adapter.key.level_id}@${row.adapter.key.level_version}`, { adapter: row.adapter, board: boardKey(row.adapter.key) }]));

/** A mode runs while its flag is on; duels also need public duels on. */
export function queueOn(env: ServerVars, mode: QueueMode): boolean {
  return mode === "duel" ? publicDuelsOn(env) && flags.matchQueueDuels(env) : flags.matchQueueFriends(env);
}
/** `queue_duels` / `queue_friends` on /v2/capabilities for a phone that draws the queue, only for modes that are on. */
export function queueCapability(request: Request, env: ServerVars): { queue_duels?: number; queue_friends?: number } {
  if (request.headers.get(QUEUE_HEADER) !== "1") return {};
  return { ...(queueOn(env, "duel") ? { queue_duels: 1 } : {}), ...(queueOn(env, "friend") ? { queue_friends: 1 } : {}) };
}
/** A join, whose auth() reads the caller's Full Journey end (paid levels, priority) in its one Player call. */
export function queueJoinRoute(request: Request, path: string): boolean { return request.method === "POST" && JOIN_PATH.test(path); }

const queueAt = (env: Env, mode: QueueMode) => env.MATCH_QUEUE.getByName(queueName(mode));

export async function routeQueue(request: Request, path: string, player: string, env: Env, now: number, pollen?: PollenMember, waitUntil?: WaitUntil): Promise<unknown | null> {
  const join = JOIN_PATH.exec(path), me = ME_PATH.exec(path), accept = ACCEPT_PATH.exec(path), entry = me || accept ? null : ENTRY_PATH.exec(path);
  const mode = (join ?? me ?? accept ?? entry)?.[1] as QueueMode | undefined;
  if (!mode || !queueOn(env, mode)) return null;
  if (accept) {
    if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    const status = await queueAt(env, mode).accept(player, accept[2]);
    if (status === "unknown") throw new ApiError(404, "queue_entry_not_found");
    return { schema_version: 1, accepted: status === "accepted" };
  }
  if (join) { if (request.method !== "POST") throw new ApiError(405, "method_not_allowed"); return enter(request, env, mode, player, now, pollen, waitUntil); }
  if (me) { if (request.method !== "GET") throw new ApiError(405, "method_not_allowed"); return read(env, mode, player, now, waitUntil); }
  if (request.method !== "DELETE") throw new ApiError(405, "method_not_allowed");
  return leave(env, mode, player, entry![2], now, entry![3] !== undefined);
}

const reply = (view: { entries: unknown[]; limit: number }, energy: EnergyView | null, extra: Record<string, unknown> = {}) =>
  ({ schema_version: 1, entries: view.entries, limit: view.limit, ...extra, ...(energy ? { energy } : {}) });

/** A join the queue did not take (the same queue under another key, an ended one, a refusal): carried out of withEnergy, which gives back any fresh spend. */
class NotNew extends Error { constructor(readonly answer: JoinAnswer) { super(answer.kind); } }

async function enter(request: Request, env: Env, mode: QueueMode, player: string, now: number, pollen?: PollenMember, waitUntil?: WaitUntil): Promise<unknown> {
  const input = await boundedJson(request, 4096);
  if (!isObject(input) || input.schema_version !== 1 || Object.keys(input).length !== 3 || !Object.hasOwn(input, "idempotency_key") || !Object.hasOwn(input, "levels")) throw new ApiError(400, "invalid_queue_request");
  const key = input.idempotency_key, levels = input.levels;
  if (typeof key !== "string" || !IDEMPOTENCY_PATTERN.test(key)) throw new ApiError(400, "invalid_queue_request");
  if (!Array.isArray(levels) || !levels.length || levels.length > QUEUE_RULES.max_levels || levels.some(level => typeof level !== "string") || new Set(levels).size !== levels.length) throw new ApiError(400, "invalid_queue_request");
  const rows = (levels as string[]).map(level => LEVELS.get(level));
  if (rows.some(row => !row)) throw new ApiError(422, "unknown_queue_level");
  const open = openChapters(request), fj = (pollen?.fj_until ?? 0) > now;
  // A paid level needs Full Journey as the Player holds it (queueAccess, which also counts a tester): the noted end the route already read, else one read.
  let held = fj;
  const holdsFullJourney = async () => held ||= (await env.PLAYERS.getByName(player).queueAccess(player))?.fj === true;
  for (const row of rows as { adapter: ChapterAdapter }[]) {
    if (!creatable(row.adapter, env)) throw new ApiError(503, "chapter_creation_disabled");
    if (!chapterOpen(row.adapter.key.level_id, open)) throw new ApiError(403, CHAPTER_NOT_OPEN);
    if (paid(row.adapter) && !await holdsFullJourney()) throw new ApiError(403, "full_journey_required");
  }
  const entryId = (await digest(`after-you queue v1\n${mode}\n${player}\n${key}`)).slice(0, 32);
  // A party queues duels together, as one entry counting against both; a friend room seats one player per entry.
  const team = await joiners(env, player, mode === "duel" ? "auto" : "alone", now);
  // A player who left too many public games lately (duels given up, public rooms closed) queues in neither mode for the
  // rest of the window (public-match-rules.ts leaveHold), from the party row joiners already read.
  leaveHold(team.rows[0].party, now);
  await partnersMayQueue(env, team.players.filter(id => id !== player), rows as { adapter: ChapterAdapter }[], open !== undefined);
  const reach = clientReach(request), q = queueAt(env, mode);
  const asked: QueueJoin = { entry_id: entryId, players: team.players, levels: levels as string[], boards: (rows as { board: string }[]).map(row => row.board), fj,
    energy_key: `q${mode[0]}-${entryId}`, charged: energyOn(env, reach), ...(abilityReader(request, env) ? { abilities: true as const } : {}) };
  let answer: JoinAnswer, energy: EnergyView | null = null;
  try {
    ({ value: answer, energy } = await withEnergy(env, reach, player, team.players, asked.energy_key, async spent => {
      // A spend line already on the books under this key (it outlives the entry) is no new spend: such a key makes no new entry.
      const replayed = spent.some(each => !each.fresh && !each.skipped);
      // A lost reply after the entry was stored must not refund its energy: the call is repeated, and the stored entry answers (energy-charge.ts onceMore).
      const answer = await onceMore(async () => await q.enter(mode, replayed ? { ...asked, replayed } : asked, now) as JoinAnswer);
      // Held: this key's own entry, which keeps the spend made under the same key (a retry spends nothing new).
      if (answer.kind !== "joined" && answer.kind !== "held") throw new NotNew(answer);
      return answer;
    }));
  } catch (error) { if (!(error instanceof NotNew)) throw error; answer = error.answer; }
  if (answer.kind === "limit") throw new ApiError(409, "queue_limit_reached", { limit: QUEUE_RULES.limit });
  if (answer.kind === "full") throw new ApiError(503, "queue_full");
  // The key belongs to a join for other levels: not a retry, and nothing new was spent.
  if (answer.kind === "reused") throw new ApiError(409, "idempotency_key_reused");
  const tended = await tend(env, mode, player, answer.view, now, waitUntil);
  return reply(tended.view, tended.energy ?? energy, { entry_id: answer.entry_id });
}

/**
 * A party's partner is held to what the caller is: a paid level needs their Full Journey, and a level opened with Fruits
 * their Fruit unlock or Full Journey (their Player's own record, no provider call), the latter only from a phone that
 * enforces unlocks (`unlocks`: it sent its open chapters). Their phone's own list is not known here. Costs no request for
 * a join of levels everyone has.
 */
async function partnersMayQueue(env: Env, partners: readonly string[], rows: { adapter: ChapterAdapter }[], unlocks: boolean): Promise<void> {
  const priced = (index: number) => unlocks && Object.hasOwn(LEVEL_PRICES, rows[index].adapter.key.level_id);
  if (!partners.length || !rows.some((row, index) => paid(row.adapter) || priced(index))) return;
  const access = await Promise.all(partners.map(id => env.PLAYERS.getByName(id).queueAccess(id)));
  for (const held of access) {
    rows.forEach((row, index) => {
      if (paid(row.adapter) && !held?.fj) throw new ApiError(403, "full_journey_required");
      if (priced(index) && !held?.fj && !held?.levels.includes(row.adapter.key.level_id)) throw new ApiError(403, CHAPTER_NOT_OPEN);
    });
  }
}

async function read(env: Env, mode: QueueMode, player: string, now: number, waitUntil?: WaitUntil): Promise<unknown> {
  const tended = await tend(env, mode, player, await queueAt(env, mode).view(player, now) as QueueView, now, waitUntil);
  return reply(tended.view, tended.energy);
}

async function leave(env: Env, mode: QueueMode, player: string, entryId: string, now: number, queuedOnly: boolean): Promise<unknown> {
  const q = queueAt(env, mode), answer = await q.leave(player, entryId, now, queuedOnly);
  if (answer.status === "unknown") throw new ApiError(404, "queue_entry_not_found");
  if (answer.status === "matching") throw new ApiError(409, "queue_matching");
  const paidBack = answer.refunds.length ? await payRefunds(env, mode, answer.refunds, player) : null;
  // Refunded only once the sprout is back: a refund that did not land stays owed and the next read pays it.
  const refunded = answer.refunds.some(refund => refund.player === player && paidBack?.landed.some(each => each.entry_id === refund.entry_id && each.player === player));
  return reply(answer, paidBack?.energy ?? null, { refunded });
}

/**
 * The queue's due work, riding on a request: refunds owed (the caller's first), matches past their window settled, the
 * caller's paused queues woken once they are under the cap again, and matches made while some entry is fresh. The view
 * is read again only when something changed.
 */
async function tend(env: Env, mode: QueueMode, player: string, view: QueueView, now: number, waitUntil?: WaitUntil): Promise<{ view: QueueView; energy: EnergyView | null }> {
  const q = queueAt(env, mode);
  let changed = false, energy: EnergyView | null = null;
  try {
    if (view.refunds.length) { energy = (await payRefunds(env, mode, view.refunds, player)).energy; changed = true; }
    for (const settle of view.settles) if (await q.settle(settle.match_id, await answered(env, settle), now)) changed = true;
    if (view.paused && await ready(env, mode, player, now) && await q.unpause(player) > 0) changed = true;
    if (view.dirty || changed) changed = await matchAll(env, mode, now, QUEUE_RULES.tries, waitUntil) || changed;
  } catch (error) {
    // The join or leave itself stands; what did not get done stays due for the next request or the hourly job.
    logWarning("queue_tend_failed", { mode, code: errorCode(error) });
  }
  return { view: changed ? await q.view(player, now) as QueueView : view, energy };
}

/** Gives each sprout owed back (energy.ts refundEnergy never goes past the top, and a repeat gives nothing). Answers `player`'s meter when theirs was among them, and the refunds that landed. */
async function payRefunds(env: Env, mode: QueueMode, refunds: readonly QueueRefund[], player: string | null): Promise<{ energy: EnergyView | null; landed: { entry_id: string; player: string }[] }> {
  let mine: EnergyView | null = null;
  const landed = await pooled(refunds, 4, async refund => {
    try {
      const outcome = await env.PLAYERS.getByName(refund.player).refundEnergy(refund.player, refund.energy_key);
      if (outcome.ok && refund.player === player) mine = outcome.value as EnergyView;
      // A player who is gone has nothing to give back to.
      return outcome.ok || outcome.code === "identity_absent" ? { entry_id: refund.entry_id, player: refund.player } : null;
    } catch { return null; }
  });
  const done = landed.filter((each): each is { entry_id: string; player: string } => each !== null);
  if (done.length) { await queueAt(env, mode).refunded(done); }
  return { energy: mine, landed: done };
}

/** A party that ended takes its queued duel entry with it, the sprouts paid back at once (one that does not land stays owed). */
export async function splitQueued(env: Env, a: string, b: string, now: number): Promise<void> {
  if (!queueOn(env, "duel")) return;
  const refunds = await queueAt(env, "duel").split(a, b, now) as QueueRefund[];
  if (refunds.length) await payRefunds(env, "duel", refunds, null);
}

/** Who played their part of a match: a room's host by starting it and its guest by taking a turn; a duel side's members by starting or finishing its run, each by their own part when the side is only seated. */
async function answered(env: Env, settle: QueueSettle): Promise<string[]> {
  if (settle.room_id) {
    const played = await env.ROOMS_V2.getByName(settle.room_id).queuePlayed();
    if (!played) return [];
    return [...(played.host ? [played.host_id] : []), ...(played.guest && played.guest_id ? [played.guest_id] : [])];
  }
  if (!settle.duel_id) return [];
  const [duel] = await duelsAt(env, settle.board).read([settle.duel_id]);
  if (!duel) return [];
  const answers = await Promise.all(duel.sides.map(async side => sideAnswered(side, side && !playedWhole(side) && side.room !== null ? await env.ROOMS_V2.getByName(side.room.room_id).queuePlayed() : null)));
  return answers.flat();
}

/** A side that finished, scored a step or has a turn under way: both its members played it. */
const playedWhole = (side: Side): boolean => side.steps > 0 || side.finished_ms !== null || side.turn !== null;

/**
 * Who of a duel side played. A finished or running side counts both members; a side only seated in a room (two solo strangers
 * made one side) counts each member by their own part there (`played`: the room's host started, its guest took a turn), so one
 * of the two playing answers for no one but themselves.
 */
export function sideAnswered(side: Side | null | undefined, played: { host_id: string; guest_id: string | null; host: boolean; guest: boolean } | null): string[] {
  if (!side) return [];
  const members = side.members.filter((id): id is string => typeof id === "string");
  if (playedWhole(side)) return members;
  if (side.room === null) return [];
  if (!played) return members.length === 1 ? members : [];
  const who = [...(played.host ? [played.host_id] : []), ...(played.guest && played.guest_id ? [played.guest_id] : [])];
  return members.filter(id => who.includes(id));
}

/** A player at a duel cap: too many started lately (MAX_RECENT_DUELS) or too many held at all (MAX_MEMBER_DUELS, the lobby's own bound). */
const duelsFull = (seated: Seated, now: number) => recentStarts(seated.party.duels, now) >= MAX_RECENT_DUELS || seated.party.duels.length >= MAX_MEMBER_DUELS;

/** Whether `player` is under the cap that paused their queues: open to strangers again, and room for one more game. */
async function ready(env: Env, mode: QueueMode, player: string, now: number): Promise<boolean> {
  const seated = await party(env, player).publicRead(now) as unknown as Seated;
  if (seated.member.erased || !publicOpenTo(seated.member)) return false;
  if (mode === "duel") return !duelsFull(seated, now);
  const linked = (await env.PLAYERS.getByName(player).listRooms()).map(link => link.room_id);
  if (!roomLimitReached(linked)) return true;
  return !roomLimitReached(linked, await settleFromRoomIndex(env, player), MAX_INDEXED_ROOM_LINKS);
}

type Made = { kind: "made"; made: MadeGame; at: number } | { kind: "release"; note: ReleaseNote } | { kind: "hold" };

/** Up to `attempts` groups claimed and made into games; a group that can't be made is let go and the next best tried. */
async function matchAll(env: Env, mode: QueueMode, now: number, attempts: number = QUEUE_RULES.tries, waitUntil?: WaitUntil): Promise<boolean> {
  const q = queueAt(env, mode);
  let changed = false;
  for (let attempt = 0; attempt < attempts; attempt++) {
    const proposal = await q.claim(mode, now, [...LEVELS.values()].filter(level => !creatable(level.adapter, env)).map(level => level.board)) as QueueProposal | null;
    if (!proposal) break;
    let made: Made;
    try { made = proposal.exhausted ? await existing(env, mode, proposal, now) : await make(env, mode, proposal, now, waitUntil); } catch (error) { logWarning("queue_match_failed", { mode, code: errorCode(error) }); made = { kind: "hold" }; }
    // Held: the lease runs out and a later request takes the same match up again, finding any game it made.
    if (made.kind === "hold") break;
    if (made.kind === "release") {
      await q.release(proposal.match_id, made.note, now);
      changed = true;
      continue;
    }
    const finished = await q.finish(proposal.match_id, made.made, now);
    if (!finished) {
      // The claim was let go while this try ran past its lease: its entries are free again, so the game just made is taken back (a room; a duel stays a lobby row) and nothing counts as matched.
      logWarning("queue_finish_lost", { mode });
      if (mode === "friend") await undoRoom(env, proposal).catch(() => undefined);
      changed = true;
      continue;
    }
    changed = true;
    // One "Match found!" push per matched player, only for a match finished just now (a repeat finish is "again").
    const target = mode === "duel" ? made.made.duel_id : made.made.room_id;
    if (finished === true && target && notificationsConfigured(env)) {
      const push = makeMatchHint(proposal.match_id, mode, target);
      await Promise.all(proposal.players.map(id => env.PLAYERS.getByName(id).deliverMatchNotification(id, push).catch(() => undefined)));
    }
    if (flags.liveConnection(env)) {
      const hints: LiveHint[] = [...(made.made.duel_id && duelHintsOn(env) ? [{ kind: "duels", duel_id: made.made.duel_id, at: made.at } as LiveHint] : []), { kind: "queue", mode, at: now }];
      await Promise.all(proposal.players.map(id => env.PLAYERS.getByName(id).liveHints(id, hints).catch(() => false)));
    }
  }
  return changed;
}

/**
 * A claim that ran out of tries: its game may exist already (a finish that never landed), so it is looked for, never made
 * again. Found: the match finishes with it. Not found: whatever a failed try left is cleaned away and the group is let go.
 */
async function existing(env: Env, mode: QueueMode, proposal: QueueProposal, now: number): Promise<Made> {
  if (mode === "duel") {
    const [duel] = await duelsAt(env, proposal.board).read([proposal.match_id]);
    if (!duel) return { kind: "release", note: {} };
    await addPublicRefs(env, proposal.players, { duel_id: proposal.match_id, board: proposal.board, at: now, public: true }, now);
    return { kind: "made", made: { duel_id: proposal.match_id }, at: duel.updated_ms };
  }
  const [, guest] = proposal.players, roomId = await inviteRoomId(proposal.invite, 2);
  const played = await env.ROOMS_V2.getByName(roomId).queuePlayed();
  if (played?.guest_id === guest) return { kind: "made", made: { room_id: roomId }, at: now };
  await undoRoom(env, proposal);
  return { kind: "release", note: {} };
}

/** Takes back the room a claim made: the room itself and both players' links to it. */
async function undoRoom(env: Env, proposal: QueueProposal): Promise<void> {
  const [host, guest] = proposal.players, roomId = await inviteRoomId(proposal.invite, 2), room = env.ROOMS_V2.getByName(roomId);
  if (await room.queuePlayed()) await room.eraseForPlayer(host);
  await Promise.all([env.PLAYERS.getByName(host).removeRoom(roomId, 2), env.PLAYERS.getByName(guest).removeRoom(roomId, 2)]);
}

/**
 * The game for a claimed group, after the checks that need other objects: a player who is gone loses the queue, one
 * no longer open to strangers or at the games cap has it paused, and a pair where one blocked the other is let go and
 * never grouped again. Then a duel (four seats, both sides full, running at once) or a friend room (the newest join hosts).
 */
async function make(env: Env, mode: QueueMode, proposal: QueueProposal, now: number, waitUntil?: WaitUntil): Promise<Made> {
  const ids = proposal.players;
  const rows = await pooled(ids, 4, async id => {
    const [seated, blocks] = await Promise.all([party(env, id).publicRead(now) as unknown as Promise<Seated>, env.SAFETY_PROFILES.getByName(id).blocks(id)]);
    return { id, seated, blocked: new Set([...blocks.blocked_players, ...(seated.member.blocked_by ?? [])]) };
  });
  const drop = rows.filter(row => row.seated.member.erased).map(row => row.id);
  const pause = rows.filter(row => !row.seated.member.erased && (!publicOpenTo(row.seated.member) || (mode === "duel" && duelsFull(row.seated, now)))).map(row => row.id);
  const entryOf = (id: string) => proposal.entries.find(entry => entry.players.includes(id))?.entry_id;
  const avoid: [string, string][] = [];
  for (const row of rows) for (const other of rows) if (row.id < other.id && entryOf(row.id) !== entryOf(other.id) && (row.blocked.has(other.id) || other.blocked.has(row.id))) avoid.push([row.id, other.id]);
  // A party entry whose two are no party any more, or one blocked the other since they joined: it leaves the queue.
  const split = proposal.entries.filter(entry => {
    const [a, b] = entry.players.map(id => rows.find(row => row.id === id)!);
    return b !== undefined && (!mutual(a.id, a.seated.party, b.id, b.seated.party) || a.blocked.has(b.id) || b.blocked.has(a.id));
  }).map(entry => entry.entry_id);
  if (drop.length || pause.length || avoid.length || split.length) return { kind: "release", note: { drop, pause, avoid, split } };
  const adapter = boardChapter(proposal.board);
  if (!adapter) return { kind: "release", note: {} };
  // Full Journey can lapse while a queue waits: a paid level needs every player to hold it now.
  if (paid(adapter)) {
    const access = await pooled(ids, 4, id => env.PLAYERS.getByName(id).queueAccess(id));
    const lock = ids.filter((_, index) => !access[index]?.fj);
    if (lock.length) return { kind: "release", note: { lock } };
  }
  const seated = rows.map(row => row.seated), facts = await matchFacts(env, ids);
  return mode === "duel" ? makeDuel(env, proposal, adapter, seated, facts, now) : makeRoom(env, proposal, adapter, facts, waitUntil);
}

type MatchFacts = { friends: (a: string, b: string) => boolean; names: (string | null)[] };
/**
 * Who of a match's players are friends (accepted both ways) and each one's stored name, in the order of `ids`: one
 * Player request per player (Player.matchFacts), which also stands in for a name read.
 * A read that fails counts as no one's friend and no name, so it can only show less.
 */
async function matchFacts(env: Env, ids: readonly string[]): Promise<MatchFacts> {
  const facts = await pooled([...ids], 4, async id => {
    try { return await env.PLAYERS.getByName(id).matchFacts(id, ids.filter(other => other !== id)); } catch { return null; }
  });
  const listed = (a: string, b: string) => facts[ids.indexOf(a)]?.friends.includes(b) === true;
  return { friends: (a, b) => a !== b && listed(a, b) && listed(b, a), names: facts.map(fact => fact?.display_name ?? null) };
}

async function makeDuel(env: Env, proposal: QueueProposal, adapter: ChapterAdapter, seated: Seated[], facts: MatchFacts, now: number): Promise<Made> {
  const ids = proposal.players, duelId = proposal.match_id;
  // Seat labels are what strangers see; a friend sees a friend by id (known), as in a friend duel (duels/routes.ts knownAcross).
  const labels = ids.map((_, index) => shownName(facts.names[index]));
  const parties = proposal.entries.filter(entry => entry.players.length === 2).map(entry => knownKey(entry.players[0], entry.players[1]));
  const friends = ids.flatMap((a, i) => ids.slice(i + 1).filter(b => facts.friends(a, b)).map(b => knownKey(a, b)));
  const duel: Duel = newPublicDuel({ duel_id: duelId, board: proposal.board, chapter: { ...adapter.key }, simulation_version: matchedRules(env, adapter), steps: adapter.stages.length, players: ids, labels,
    looks: looksOn(env) ? seated.map(row => row.party.look) : undefined, known: [...parties, ...friends] }, now);
  // The last look before anyone is seated: a party that split while this was being made told the queue, not the rows read above.
  if (parties.length) {
    const split = await queueAt(env, "duel").splitEntries(duelId) as string[];
    if (split.length) return { kind: "release", note: { split } };
  }
  // A retried claim finds the duel its first try made (the board answers the one it holds).
  const made = await duelsAt(env, proposal.board).create(duel);
  // The board has no room for it (full of unsettled duels): let the group go for a while rather than hold it.
  if (!made) return { kind: "release", note: {} };
  await addPublicRefs(env, ids, { duel_id: duelId, board: proposal.board, at: now, public: true }, now);
  await noteMatch(env, ids);
  return { kind: "made", made: { duel_id: duelId }, at: made.updated_ms };
}

async function makeRoom(env: Env, proposal: QueueProposal, adapter: ChapterAdapter, facts: MatchFacts, waitUntil?: WaitUntil): Promise<Made> {
  const [host, guest] = proposal.players, roomId = await inviteRoomId(proposal.invite, 2);
  // Friends play it as a friend room; a stranger sees the other's name too.
  const known = facts.friends(host, guest);
  const labels = [0, 1].map(index => shownName(facts.names[index]));
  // Whose phone said at the queue join that it reads the second set of abilities: noted now, so the host's first turn has it.
  const reads = (id: string) => proposal.entries.some(entry => entry.abilities && entry.players.includes(id));
  // The room's copy of each name the partner sees, from the start (later turns keep it current).
  const nameFor = (index: number): string | undefined => flags.displayNames(env) ? labels[index] ?? undefined : undefined;
  const hostPlayer = env.PLAYERS.getByName(host), guestPlayer = env.PLAYERS.getByName(guest);
  const capped = (id: string, code: string): Made => ({ kind: "release", note: code === "room_limit_reached" ? { pause: [id] } : code === "identity_unavailable" ? { drop: [id] } : {} });
  const guestLink = await reserveWithinRoomLimit(env, guest, settled => guestPlayer.addRoom({ room_id: roomId, invite_code: "", host: false, api_version: 2 }, settled), settleFromRoomIndex, waitUntil);
  if (!guestLink.ok) return capped(guest, guestLink.code);
  // Keyed by the match, so a retried claim reserves the same room again.
  const reserve = (rules?: number) => reserveWithinRoomLimit(env, host, settled => hostPlayer.reserveChapterRoom(`queue-${proposal.match_id}`, { room_id: roomId, invite_code: proposal.invite, host: true, api_version: 2 }, { ...adapter.key }, rules, settled), settleFromRoomIndex, waitUntil);
  const rules = matchedRules(env, adapter);
  let intent = await reserve(rules);
  // The minimum app version moved between two tries of this claim: the room keeps the rules its first try picked.
  if (!intent.ok && intent.code === "idempotency_simulation_mismatch") intent = await reserve(rules === undefined ? BONKS[adapter.simulation_version] : undefined);
  if (!intent.ok) { await guestPlayer.removeRoom(roomId, 2); return capped(host, intent.code); }
  const room = env.ROOMS_V2.getByName(roomId);
  const made = await room.initialize(roomId, host, proposal.invite, intent.value.chapter, intent.value.simulation_version, undefined, nameFor(0), undefined, undefined, undefined, false, proposal.masks, { known }, false, reads(host));
  // The guest picked this level from the ones their app plays, so they meet what a join asks for.
  const joined = made.ok ? await room.join(guest, proposal.invite, joinNeeds(adapter, intent.value.simulation_version), false, nameFor(1), undefined, undefined, undefined, false, false, reads(guest)) : made;
  if (!joined.ok) {
    if (made.ok) await room.eraseForPlayer(host);
    await Promise.all([hostPlayer.removeRoom(roomId, 2), guestPlayer.removeRoom(roomId, 2)]);
    return { kind: "release", note: { avoid: [[host, guest]] } };
  }
  await noteMatch(env, [host, guest]);
  return { kind: "made", made: { room_id: roomId, ...(known ? { known: true as const } : { labels }) }, at: Date.now() };
}

/**
 * The queue sweep (its own operator action, leaderboards/operator.ts) for each mode named: refunds owed, settles and matches
 * no request took up, in small batches that fit one Worker request. A mode whose flag is off still pays its refunds (an
 * expiry or a leave owes the sprout whatever the flag says, and the energy ledger prunes its lines), but settles and matches nothing.
 */
export async function sweepQueues(env: Env, now: number, modes: readonly QueueMode[] = QUEUE_MODES, waitUntil?: WaitUntil): Promise<void> {
  for (const mode of modes) {
    try {
      const due = await queueAt(env, mode).sweep(now, modes.length);
      if (due.refunds.length) await payRefunds(env, mode, due.refunds, null);
      if (!queueOn(env, mode)) continue;
      for (const settle of due.settles) {
        const players = await answered(env, settle);
        await queueAt(env, mode).settle(settle.match_id, players, now);
      }
      // Claims whose lease ran out and entries nobody's request looked at yet.
      if (due.dirty || due.settles.length) await matchAll(env, mode, now, 1, waitUntil);
    } catch (error) { logWarning("queue_sweep_failed", { mode, code: errorCode(error) }); }
  }
}
