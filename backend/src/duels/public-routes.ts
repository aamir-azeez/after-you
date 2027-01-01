import { ApiError, IDEMPOTENCY_PATTERN, boundedJson, canonicalJson, digest, isObject, randomToken, unwrap } from "../protocol";
import { flags, type ServerVars } from "../flags";
import { bearerDigest } from "../http";
import { shownName } from "../display-names";
import { pairKey } from "../leaderboards/run";
import { pooled } from "../room-inbox";
import { pollenEarning } from "../pollen/routes";
import type { Look } from "../pollen/catalog";
import type { DuelExtraAnswer, DuelWinAnswer } from "../pollen/duel-pay";
import { publicDuelsChosen, publicOpenTo, type DuelBlock, type MemberState } from "../leaderboards/member";
import { termsCovered, termsVersion } from "../public-policy";
import { SAFETY_REPORT_REASONS, type SafetyReport } from "../safety";
import { OPERATOR_TARGET, resolveOperatorPlayer } from "../operator-players";
import { DUEL_REQUEST_PREFIX, requestFriend } from "../friends-routes";
import { isFinal, type Duel } from "./model";
import { lastingAnswer, type ShownHeld } from "./payout-receipt";
import { finishedPublic, heldState, holder, publicKnown, seatOf } from "./public";
import { RECENT_PARTNER_MS } from "../friend-former";
import { boardOf, duelsAt, fields, openDuels, party, splitParty } from "./routes";
import { duelsOn } from "./turn-hook";
import { announceLobby } from "./news";
import type { DuelRef, PartyState } from "./party";

/**
 * Public duels' routes, all absent while PUBLIC_DUELS is off (publicDuelsOn), after auth(). Strangers meet only through
 * the match queue (queue/routes.ts), which makes the duels these routes then serve:
 * - PUT  /v1/duels/public/me: the player's switch, {on}, on by default; turning on needs the current community rules
 *   accepted, and so does every queue join (joiners).
 * - POST /v1/duels/public/<board>/<duel_id>/{block,report,friend}: block, report or ask to be friends with the player
 *   in a seat. The seat is turned into an id here, on the server; no id reaches a phone.
 * - GET  /v1/duels/public/list/...: an empty list, kept for phones from before the list went.
 * And the lobby's `public` part (publicLobby), a public duel's settling at its end (settlePublic) and its held extra
 * on the duel page (publicDetail), which duels/routes.ts calls.
 */
const PUBLIC_PREFIX = "/v1/duels/public";
const LIST_PATH = /^\/v1\/duels\/public\/list\/(all|[a-z0-9-]{1,48}@[1-9][0-9]{0,3})\/(newest|almost_full)\/([0-9]{1,3})$/;
const SEAT_PATH = /^\/v1\/duels\/public\/([a-z0-9-]{1,48}@[1-9][0-9]{0,3})\/([a-f0-9]{32})\/(block|report|friend)$/;

/** Public duels run while PUBLIC_DUELS is on beside duels. */
export function publicDuelsOn(env: ServerVars): boolean { return duelsOn(env) && flags.publicDuels(env); }
/** `public_duels_version: 1` on /v2/capabilities for a phone that asks for duels while public duels are on. */
export function publicDuelsCapability(request: Request, env: ServerVars, header: string): { public_duels_version?: number } {
  return publicDuelsOn(env) && request.headers.get(header) === "1" ? { public_duels_version: 1 } : {};
}

export type Seated = { party: PartyState; member: MemberState };
const read = async (env: Env, id: string, now: number, look?: Look): Promise<Seated> => (await party(env, id).publicRead(now, look)) as unknown as Seated;


export type Team = { players: string[]; rows: Seated[]; looks: (Look | undefined)[];
  /** Everyone the joiners blocked or who blocked them: their own block lists and the rows' `blocked_by`. */
  avoid: Set<string> };
/**
 * The player (and partner) as a queue join needs them: switch on (on unless turned off, leaderboards/member.ts
 * publicDuelsChosen), not paused, the community rules in force accepted. Public duels are on by default, so accepting
 * the rules here, at the first join, is what lets a player meet strangers; the partner of a party is held to the same.
 * One SafetyProfile request each gives the rules and the blocks. `auto` (a duel queue join, queue/routes.ts): the party
 * when the player is in one, else alone; `alone`: always alone.
 */
export async function joiners(env: Env, player: string, as: "alone" | "auto", now: number, look?: Look): Promise<Team> {
  const version = termsVersion(env), gate = (id: string) => env.SAFETY_PROFILES.getByName(id).publicGate(id, version);
  const [mine, myGate] = await Promise.all([read(env, player, now, look), gate(player)]);
  if (!publicDuelsChosen(mine.member)) throw new ApiError(403, "public_duels_off");
  if (mine.member.public_paused) throw new ApiError(403, "public_paused");
  if (!myGate.accepted) throw new ApiError(403, "terms_acceptance_required");
  await healRules(env, player, mine.member, version, now);
  const avoid = (rows: readonly Seated[], lists: readonly string[][]) => new Set([...lists.flat(), ...rows.flatMap(row => row.member.blocked_by ?? [])]);
  const partner = mine.party.partner;
  const alone = (): Team => ({ players: [player], rows: [mine], looks: [mine.party.look], avoid: avoid([mine], [myGate.blocked_players]) });
  // A partner blocked either way since the party formed is queued with no more.
  if (as === "alone" || !partner || myGate.blocked_players.includes(partner) || mine.member.blocked_by?.includes(partner)) return alone();
  const [theirs, theirGate] = await Promise.all([read(env, partner, now), gate(partner)]);
  if (theirs.party.partner !== player) return alone();
  if (!publicOpenTo(theirs.member)) throw new ApiError(409, "partner_public_off");
  if (!theirGate.accepted) throw new ApiError(409, "partner_rules_required");
  await healRules(env, partner, theirs.member, version, now);
  return { players: [player, partner], rows: [mine, theirs], looks: [mine.party.look, theirs.party.look], avoid: avoid([mine, theirs], [myGate.blocked_players, theirGate.blocked_players]) };
}

/**
 * Whether the Member row says `member` accepted the rules in force (`rules_version`, kept by noteRulesAccepted): what
 * the lobby tells the phone, so a party join greys before the tap with no SafetyProfile read. The SafetyProfile stays
 * the truth for a post or join (joiners).
 */
function rulesNoted(env: ServerVars, member: MemberState): boolean { return termsCovered(member.rules_version ?? null, termsVersion(env)); }

/**
 * The player accepted the public duel rules `version` (POST /v1/safety/terms from a phone shown them): their Member row
 * keeps a copy, and their party partner, whose lobby greyed a party join, hears of it. Every accept writes it again
 * when missing, so a lost write heals on the next one. 1 Member request (1 row only when it changed), 1 hint then.
 */
export async function noteRulesAccepted(env: Env, player: string, version: string, now: number): Promise<void> {
  const noted = await party(env, player).noteRules(version);
  if (noted.partner) await announceLobby(env, [noted.partner], now).catch(() => undefined);
}

/** A gate that says accepted while the Member row has no copy (a write lost after the SafetyProfile's): written now. */
async function healRules(env: Env, player: string, member: MemberState, version: string, now: number): Promise<void> {
  if (!termsCovered(member.rules_version ?? null, version)) await noteRulesAccepted(env, player, version, now);
}

function idempotency(value: unknown): string {
  if (typeof value !== "string" || !IDEMPOTENCY_PATTERN.test(value)) throw new ApiError(400, "invalid_duel_request");
  return value;
}

/** The duel and the player in `seat` for a player in it; the seat must hold someone else. */
async function seatTarget(env: Env, player: string, board: string, duelId: string, input: unknown, extra: string[]): Promise<{ duel: Duel; seat: number; target: string; body: Record<string, unknown> }> {
  const body = fields(input, ["seat", ...extra]);
  if (!(typeof body.seat === "number" && Number.isInteger(body.seat) && body.seat >= 0 && body.seat <= 3)) throw new ApiError(400, "invalid_duel_request");
  const [duel] = await duelsAt(env, board).read([duelId], player);
  if (!duel?.public || seatOf(duel, player) < 0) throw new ApiError(404, "duel_not_found");
  const target = holder(duel, body.seat);
  if (target === null || target === player) throw new ApiError(404, "seat_empty");
  return { duel, seat: body.seat, target, body };
}

/** A handle for a stranger's block: stable per blocker and blocked, never the id. */
async function blockHandle(owner: string, target: string): Promise<string> { return (await digest(`after-you duel block v1\n${owner}\n${target}`)).slice(0, 22); }

/**
 * Blocks the player in a seat (PLAN 7): the SafetyProfile block as any block, the blocked player's row notes it so
 * the queue never pairs them again, and a stranger's block is listed by its handle. Blocking your own
 * partner leaves the duel, a leave that costs neither of you the held extra.
 */
async function block(env: Env, request: Request, player: string, board: string, duelId: string, input: unknown, now: number): Promise<unknown> {
  const { duel, seat, target } = await seatTarget(env, player, board, duelId, input, []);
  await blockPlayer(env, player, await bearerDigest(request), target, publicKnown(duel, player, target) ? undefined : duel.public!.seats[seat].label, now);
  const left = seat >> 1 === seatOf(duel, player) >> 1 && await leaveForBlock(env, player, board, duelId);
  return { schema_version: 1, blocked: true, left };
}

/**
 * Blocking your own partner leaves the duel, a leave that costs neither of you the held extra (PLAN 7). A duel already
 * over, or a side already finished, leaves nothing; the block stands either way. Answers whether this left the duel.
 */
export async function leaveForBlock(env: Env, player: string, board: string, duelId: string): Promise<boolean> {
  const answer = await duelsAt(env, board).act(duelId, { kind: "leave", player, blocked: true });
  if (!answer.ok) return false;
  // Their side ended by this leave, entered or not.
  const seat = seatOf(answer.value.duel, player);
  return answer.value.duel.sides.some(side => side?.left_by === seat);
}

/**
 * The block itself, shared with a public duel room's block (safety-routes.ts): `label` null for a player whose id the
 * blocker knows (an ordinary block), else the stranger's label for their handle entry. Answers the handle or the id.
 */
export async function blockPlayer(env: Env, owner: string, deviceHash: string, target: string, label: string | null | undefined, now: number): Promise<string> {
  // The handle first, so a block list never shows a stranger's block by id, even when a later step fails.
  const handle = label === undefined ? null : await blockHandle(owner, target);
  if (handle !== null) await party(env, owner).addDuelBlock({ handle, id: target, label: label ?? null, at: now } satisfies DuelBlock);
  unwrap(await env.SAFETY_PROFILES.getByName(owner).setBlock(owner, deviceHash, target, true));
  await party(env, target).noteBlockedBy(owner, true);
  await splitParty(env, owner, target, now);
  return handle ?? target;
}

/** DELETE /v1/safety/blocks/duel/<handle>: undoes a stranger's block by its handle. */
export async function unblockHandle(env: Env, request: Request, owner: string, handle: string): Promise<unknown> {
  const entry = ((await party(env, owner).read()) as unknown as MemberState).duel_blocks?.find(item => item.handle === handle);
  // The block goes before its handle, so a failure in between never leaves the id in the plain list.
  if (entry) {
    unwrap(await env.SAFETY_PROFILES.getByName(owner).setBlock(owner, await bearerDigest(request), entry.id, false));
    await party(env, entry.id).noteBlockedBy(owner, false);
    await party(env, owner).removeDuelBlock(handle);
  }
  return { schema_version: 1, blocked: false };
}

/** The stranger blocks a block list shows (GET /v1/safety/blocks): handles and labels only, and the ids to leave out of the plain list. */
export async function duelBlocks(env: Env, owner: string): Promise<{ ids: Set<string>; shown: { handle: string; label: string | null }[] }> {
  const member = await party(env, owner).read();
  const entries = member.duel_blocks ?? [];
  return { ids: new Set(entries.map(entry => entry.id)), shown: entries.map(entry => ({ handle: entry.handle, label: entry.label === null ? null : shownName(entry.label) })) };
}

/**
 * Reports the player in a seat with one of the usual reasons (PLAN 8), into the same inbox, and counts it toward their
 * pause: PUBLIC_REPORTS_TO_PAUSE different reporters in a week stop their queue joins for PUBLIC_PAUSE_LADDER_MS, longer each repeat, unless an operator holds or clears it.
 */
async function report(env: Env, request: Request, player: string, board: string, duelId: string, input: unknown, now: number): Promise<unknown> {
  const { seat, target, body } = await seatTarget(env, player, board, duelId, input, ["idempotency_key", "reason"]);
  const key = idempotency(body.idempotency_key);
  if (!SAFETY_REPORT_REASONS.includes(body.reason as SafetyReport["reason"])) throw new ApiError(400, "invalid_safety_request");
  const inbox = env.SAFETY_INBOX.getByName("moderation-v1"), deviceHash = await bearerDigest(request);
  const reportBody = { schema_version: 1 as const, idempotency_key: key, room_family: "duel" as const, room_id: duelId.slice(0, 22), reason: body.reason as SafetyReport["reason"], photo: null, duel: { board, duel_id: duelId, seat } };
  const hash = await digest(canonicalJson({ operation: "safety_report", reporter_id: player, ...reportBody }));
  const previous = await inbox.reportReceipt(player, key);
  if (previous.ok) { if (previous.value.request_hash !== hash) throw new ApiError(409, "idempotency_key_reused"); return previous.value; }
  const receipt = unwrap(await inbox.submit({ ...reportBody, reporter_id: player, target_id: target, request_hash: hash, report_id: await digest(player + ":" + key), created_at: now, resolved_at: null }, deviceHash));
  await countReport(env, player, target, now);
  return receipt;
}

/**
 * The player in `seat` of a public duel, for the profile Report from a duel's result page (POST /v1/safety/report with
 * room_family "duel"): the reporter must have sat in that duel and it must have last changed within the 30-day window
 * (the same as a match partner, friend-former.ts), else report_needs_match. One read of the board; the id never goes back.
 */
export async function reportedSeat(env: Env, reporter: string, board: string, duelId: string, seat: number, now: number): Promise<string> {
  const [duel] = await duelsAt(env, boardOf(board)).read([duelId], reporter);
  if (!duel?.public || seatOf(duel, reporter) < 0 || now - duel.updated_ms > RECENT_PARTNER_MS) throw new ApiError(403, "report_needs_match");
  const target = holder(duel, seat);
  if (target === null || target === reporter) throw new ApiError(404, "seat_empty");
  return target;
}

/** A public duel report counts toward the target's pause (their next queue join is refused while it lasts). */
export async function countReport(env: Env, reporter: string, target: string, now: number): Promise<void> {
  await party(env, target).publicReport(reporter, now);
}

/** A changed name reaches the labels on the player's public duels (leaderboards/members.ts syncMemberName). */
export async function relabelPlayer(env: Env, player: string, label: string | null, now: number): Promise<void> {
  const refs = (await party(env, player).partyRead(now)).duels.filter(ref => ref.public);
  await byBoard(refs, (board, ids) => duelsAt(env, board).publicPlayer(player, ids, label));
}

async function byBoard(refs: readonly DuelRef[], run: (board: string, ids: string[]) => Promise<unknown>): Promise<void> {
  const boards = new Map<string, string[]>();
  for (const ref of refs) boards.set(ref.board, [...(boards.get(ref.board) ?? []), ref.duel_id]);
  await pooled([...boards], 4, ([board, ids]) => run(board, ids));
}

/**
 * Asks the player in a seat to be friends, once the duel is over (owner, 2026-11-03): an ordinary friend request
 * from the asker, through the friend request path, so the other player sees the asker's code and name as with any
 * request. The asker's phone never gets the other id: the reply says only that it was sent, and their own list
 * hides the request until it is accepted (DUEL_REQUEST_PREFIX).
 */
async function friend(env: Env, request: Request, player: string, board: string, duelId: string, input: unknown): Promise<unknown> {
  const { duel, target } = await seatTarget(env, player, board, duelId, input, []);
  if (!isFinal(duel)) throw new ApiError(409, "duel_not_over");
  try { await requestFriend(env, player, await bearerDigest(request), target, DUEL_REQUEST_PREFIX + randomToken(13).slice(0, 17)); }
  catch (error) {
    // Blocked, gone or full answers the same, so nothing about the other player shows.
    if (error instanceof ApiError && error.status < 500 && error.code !== "invalid_auth") throw new ApiError(409, "friend_unavailable");
    throw error;
  }
  return { schema_version: 1, sent: true };
}

const UNPAUSE_PATH = new RegExp(`^/operator/safety/players/(${OPERATOR_TARGET})/public-unpause$`);
/**
 * POST /operator/safety/players/<id>/public-unpause, after requireOperator: clears a public duels pause and the reports
 * behind it (or, with hold: true, keeps it with no end). Safe to repeat. Null for any other path.
 */
export async function routePublicPauseOperator(request: Request, path: string, env: Env): Promise<unknown | null> {
  const match = UNPAUSE_PATH.exec(path);
  if (!match) return null;
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const body = await boundedJson(request, 1024);
  if (!isObject(body) || body.schema_version !== 1 || Object.keys(body).some(key => key !== "schema_version" && key !== "hold") || (body.hold !== undefined && body.hold !== true)) throw new ApiError(400, "invalid_safety_request");
  const player = await resolveOperatorPlayer(env, match[1]);
  // `hold: true` keeps the pause with no end instead of lifting it.
  if (body.hold) {
    const held = (await party(env, player).holdPublicPause()) as unknown as MemberState;
    return { schema_version: 1, held: !!held.public_held };
  }
  await party(env, player).clearPublicPause();
  return { schema_version: 1, unpaused: true };
}

/**
 * PUT /v1/duels/public/me {on}: the switch, on by default (leaderboards/member.ts publicDuelsChosen). Turning it on
 * needs the current community rules accepted. The queue refuses a player whose switch is off (joiners).
 */
async function setSwitch(env: Env, player: string, input: unknown): Promise<unknown> {
  const body = fields(input, ["on"]);
  if (typeof body.on !== "boolean") throw new ApiError(400, "invalid_duel_request");
  if (body.on && !(await env.SAFETY_PROFILES.getByName(player).terms(player, termsVersion(env))).accepted) throw new ApiError(403, "terms_acceptance_required");
  const state = (await party(env, player).setPublicDuels(body.on)) as unknown as MemberState;
  // `show_name: true`: phones before 0.9.1 require the field (their old name switch); nothing reads it now.
  return { schema_version: 1, on: publicDuelsChosen(state), show_name: true, paused: !!state.public_paused, ...(state.public_warned_at ? { warned_at: state.public_warned_at } : {}) };
}

/** The players' pointers to a public duel the queue just made (as addRefs, one Member request each). */
export async function addPublicRefs(env: Env, players: readonly string[], ref: DuelRef, now: number): Promise<void> {
  await pooled([...new Set(players)], 2, id => party(env, id).addPublicRef(id, ref, now));
}

/**
 * The signed-in routes under /v1/duels/public; null for any other path. The caller checked publicDuelsOn. The list
 * read answers an empty list, for phones from before the list went (their Duels screen keeps drawing it); posting
 * and taking a spot are gone (not_found).
 */
export async function routePublicDuels(request: Request, path: string, player: string, env: Env, now: number, input: unknown): Promise<unknown | null> {
  if (path !== PUBLIC_PREFIX && !path.startsWith(PUBLIC_PREFIX + "/")) return null;
  if (request.method === "GET") {
    const match = LIST_PATH.exec(path);
    if (!match) throw new ApiError(404, "not_found");
    return { schema_version: 1, page: Number(match[3]), rows: [], next: null };
  }
  if (path === PUBLIC_PREFIX + "/me") {
    if (request.method !== "PUT") throw new ApiError(405, "method_not_allowed");
    return setSwitch(env, player, input);
  }
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const match = SEAT_PATH.exec(path);
  if (!match) throw new ApiError(404, "not_found");
  const [, board, duelId, action] = match;
  boardOf(board);
  if (action === "block") return block(env, request, player, board, duelId, input, now);
  if (action === "report") return report(env, request, player, board, duelId, input, now);
  return friend(env, request, player, board, duelId, input);
}

/**
 * The lobby's `public` part while public duels are on: the switches, whether the player and their partner accepted the
 * rules in force (`rules`, `partner_rules`, from the Member rows the party read brings: no request added) and the count
 * toward the one limit, every kind (routes.ts openDuels). Older phones read only the keys they know, and grey public
 * rows on `running` against `limits.friend`, which now carries that one limit.
 */
export function publicLobby(env: Env, player: string, members: readonly (MemberState | null)[] | undefined, intact: boolean, duels: readonly Duel[]): { public?: Record<string, unknown> } {
  if (!publicDuelsOn(env) || !members?.[0]) return {};
  const [mine, theirs] = [members[0], intact ? members[1] ?? null : null];
  // `show_name: true` as in setSwitch.
  return { public: { version: 1, on: publicDuelsChosen(mine), show_name: true, partner_on: theirs ? publicOpenTo(theirs) : null, paused: !!mine.public_paused, ...(mine.public_warned_at ? { warned_at: mine.public_warned_at } : {}),
    running: openDuels(duels, [player]), rules: rulesNoted(env, mine), partner_rules: theirs ? rulesNoted(env, theirs) : null } };
}

/** `final`: every answer is one the wallet will give again (paid, or refused for good), so a read may keep it (payout-receipt.ts). */
export type PublicSettle = { extra: DuelExtraAnswer | null; win: DuelWinAnswer | null; final: boolean };
/** Whether a public duel has pay to ask for `player`: final, Pollen on, their seat in it, and not settled before unless `force`. */
export function publicPayDue(env: Env, player: string, duel: Duel, settled: readonly string[], force = false): boolean {
  return !!duel.public && isFinal(duel) && pollenEarning(env) && (force || !settled.includes(duel.duel_id)) && seatOf(duel, player) >= 0;
}
/**
 * A final public duel's pay for `player`, once (their party row's `settled`, as a win today, or the receipt on the duel's
 * row): the held extra, paid or forfeited by the duel's rules (public.ts heldState), and the win bonus on a win on time,
 * in one wallet request. Null while there is nothing to ask: not final, Pollen off, or settled before unless `force`.
 */
export async function settlePublic(env: Env, player: string, duel: Duel, settled: readonly string[], force = false): Promise<PublicSettle | null> {
  if (!publicPayDue(env, player, duel, settled, force)) return null;
  const seat = seatOf(duel, player);
  const mine = seat >> 1, state = heldState(duel, seat), decided = duel.result?.decided_ms ?? duel.updated_ms;
  const won = duel.status === "decided" && duel.result?.winner === mine && duel.result.reason === "faster";
  let win;
  if (won) {
    const other = duel.sides[1 - mine]!.members;
    win = { duel_id: duel.duel_id, opponent: other[0] && other[1] ? await pairKey(other[0], other[1]) : `public:${duel.duel_id}`, decided_ms: decided };
  }
  try {
    const answer = await env.PLAYERS.getByName(player).settlePublicDuel(player, { duel_id: duel.duel_id, room_id: duel.sides[mine]!.room?.room_id ?? null, decided_ms: decided, paid: state.paid, ...(state.reason ? { reason: state.reason } : {}), finished: finishedPublic(duel) }, win);
    const extra = answer.extra.ok ? answer.extra.value : null, paid = answer.win?.ok ? answer.win.value : null;
    // A final refusal (an old end, no identity) is settled too, so it is never asked again.
    if (!answer.extra.ok && answer.extra.status >= 500) return null;
    // An extra paid with nothing held wrote no line, so a held turn whose credit lands late (a turn claim) is summed only
    // by a later ask: such an answer is not final while the side has a room. A forfeit stays unpaid either way.
    const unsummed = extra !== null && extra.paid && extra.held === 0 && duel.sides[mine]!.room !== null;
    return { extra, win: paid, final: lastingAnswer(answer.extra) && lastingAnswer(answer.win) && !unsummed };
  } catch { return null; }
}

/**
 * The duel page's held extra for a public duel: while it runs, what the player's turns in their room hold (1 Player
 * read); once over, what the settle paid or why not.
 */
export async function publicDetail(env: Env, player: string, duel: Duel, settledNow: PublicSettle | null): Promise<{ held?: ShownHeld }> {
  if (!duel.public || !pollenEarning(env)) return {};
  const seat = seatOf(duel, player);
  if (seat < 0) return {};
  if (!isFinal(duel)) {
    const room = duel.sides[seat >> 1]!.room;
    const amount = room ? (await env.PLAYERS.getByName(player).duelRoomPay(room.room_id)).held : 0;
    return { held: { amount, state: "running" } };
  }
  const extra = settledNow?.extra, state = heldState(duel, seat);
  return { held: { amount: extra ? (extra.paid ? extra.amount : extra.held) : 0, state: state.paid ? "paid" : "forfeit", ...(state.reason ? { reason: state.reason } : {}) } };
}
