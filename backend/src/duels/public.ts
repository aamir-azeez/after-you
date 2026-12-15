import { fail, ok, type Outcome } from "../protocol";
import { shownName } from "../display-names";
import type { Look } from "../pollen/catalog";
import type { ChapterKey } from "../v2/chapter-types";
import { decide, giveUp, isFinal, knownKey, lastActivity, wearLooks, type Deadline, type Duel, type GiveUpMode, type SeatView, type Side } from "./model";
import { MAX_PUBLIC_DUEL_MS, PUBLIC_OPEN_MS, PUBLIC_STALL_MS, SEAT_ZERO_FIRST_MS } from "./rules";

/**
 * Public duels: a friend duel with players who may not know each other, made by the match queue (queue/matching.ts).
 * Pure: like model.ts, every function changes the duel in place and answers; the board's store runs each in one transaction.
 *
 * Seats are numbered 0 to 3: side 0 holds seats 0 and 1, side 1 seats 2 and 3, in `members` order. A seat is open
 * while its member is null and it is not `gone` (a player who entered the room and then left, or was erased, never
 * hands the seat on, since a room's guest can't be replaced mid-run). A seat whose player never entered the room
 * is open again when they leave. Labels are the player's shown name, kept only when they chose to show it
 * ("Show my name", leaderboards/member.ts), checked again whenever they are served; null draws as "A player".
 *
 * Give up (model.ts giveUp): whoever holds the seat beside you answers, friend or stranger, and both seats of a side
 * that gave up forfeit their held extra, as a leaver's does. A side whose seat beside is open has no Give up: it ends
 * by itself (nobody_joined). A seat never entered is still given back at once (publicLeave).
 *
 * Time rules, read lazily like every duel's (publicDeadlines): open spots stay open PUBLIC_OPEN_MS, and a duel that
 * still has one then ends as nobody_joined; a duel nobody played for PUBLIC_STALL_MS, or older than
 * MAX_PUBLIC_DUEL_MS, ends as stalled.
 *
 * The held duel extra (pollen/duel-pay.ts creditDuelExtra) is paid at the end to every seat not in the result's
 * `forfeit`, and only when both sides were fully seated at some point (`full_once`).
 *
 * Ids never leave the server: views carry ids only for the viewer and players they already know (their party, a
 * friend checked at matching).
 */
export type PublicSeat = { label: string | null; entered?: true; gone?: true };
export type PublicState = {
  posted_ms: number; open_until_ms: number;
  /** Four seats in seat order. */
  seats: PublicSeat[];
  /** Both sides were fully seated at some point: the held extra may pay. */
  full_once?: true;
  /** All four seats came with the post (the match queue made it): seat 0 of a side makes its room first (model.ts claimRoom). */
  matched?: true;
  /** Seats that forfeited their held extra while the duel ran (a leave); the result adds a stall's. */
  forfeit?: number[];
};
const sideOfSeat = (duel: Duel, seat: number): Side => duel.sides[seat >> 1]!;
/** The player in `seat`, or null (also on a ghost race, which has no second side). */
export function holder(duel: Duel, seat: number): string | null { return duel.sides[seat >> 1]?.members[seat & 1] ?? null; }
/** The seat `player` holds, or -1. */
export function seatOf(duel: Duel, player: string): number {
  for (let seat = 0; seat < 4; seat++) if (holder(duel, seat) === player) return seat;
  return -1;
}
/** Seats anyone may still take: empty, never given up after entering, on a side still playing. */
export function openSeats(duel: Duel): boolean[] {
  return [0, 1, 2, 3].map(seat => holder(duel, seat) === null && !duel.public!.seats[seat].gone && !sideOfSeat(duel, seat).left && sideOfSeat(duel, seat).finished_ms === null);
}
export function seated(duel: Duel): string[] {
  return [0, 1, 2, 3].map(seat => holder(duel, seat)).filter((id): id is string => id !== null);
}
export type PublicPost = { duel_id: string; board: string; chapter: ChapterKey; steps: number; players: string[]; labels: (string | null)[]; looks?: (Look | undefined)[]; known: string[] };
/** A posted duel: the poster (and partner) on side 0, every other seat open. Running at once: there is no challenge step. */
export function newPublicDuel(post: PublicPost, now: number): Duel {
  const blank = (): Side => ({ members: [null, null], pair_key: "", room: null, revision: 0, steps: 0, ticks: 0, turn: null, finished_ms: null, entry_id: null, check: "none", left: false, last_ms: null });
  const duel: Duel = { schema_version: 1, duel_id: post.duel_id, kind: "friend", board: post.board, chapter: post.chapter, steps: post.steps, status: "running",
    created_ms: now, accepted_ms: now, updated_ms: now, starter: post.players[0], sides: [blank(), blank()], ghost: null, known: [...new Set(post.known)].sort(),
    eligible: true, result: null, modifiers: [], public: { posted_ms: now, open_until_ms: now + PUBLIC_OPEN_MS, seats: [0, 1, 2, 3].map(() => ({ label: null })) } };
  seatPlayers(duel, 0, post.players, post.labels, post.looks);
  if (post.players.length === 4) duel.public!.matched = true;
  return duel;
}

function seatPlayers(duel: Duel, first: number, players: readonly string[], labels: readonly (string | null)[], looks?: readonly (Look | undefined)[]): void {
  players.forEach((player, index) => {
    const seat = first + index, side = sideOfSeat(duel, seat);
    side.members[seat & 1] = player;
    duel.public!.seats[seat] = { label: labels[index] ?? null };
    if (looks) wearLooks(side, id => id === player ? looks[index] : undefined);
  });
  if (!openSeats(duel).some(Boolean)) duel.public!.full_once = true;
}

/** A side's room met a player: the room's claim (its host) or a guest the room asks the board about. Marks the seat entered. */
export function enterSeat(duel: Duel, side: 0 | 1, player: string, now: number): Outcome<true> {
  const seat = seatOf(duel, player);
  if (!duel.public || seat < 0 || seat >> 1 !== side) return fail(403, "duel_pair_only");
  if (duel.status !== "running") return fail(409, "duel_not_running");
  if (!duel.public.seats[seat].entered) { duel.public.seats[seat].entered = true; duel.updated_ms = now; }
  return ok(true);
}

/** Takes `player`'s id out of the duel: their seat, look, room claim, turn, known pairs and starter. */
function dropPlayer(duel: Duel, seat: number, now: number): void {
  const side = sideOfSeat(duel, seat), player = side.members[seat & 1]!;
  if (side.looks) wearLooks(side, id => id === player ? {} : undefined);
  side.members[seat & 1] = null;
  if (side.turn === player) side.turn = null;
  if (side.room?.host === player) side.room.host = null;
  // The seat beside changes hands: an ask either of them made has nobody to answer it now.
  delete side.give_up;
  duel.known = duel.known.filter(key => !key.split("|").includes(player));
  if (duel.starter === player) duel.starter = null;
  duel.updated_ms = now;
}

/** Frees a seat whose player never entered the room (never the last player's: they withdraw it instead). */
function freeSeat(duel: Duel, seat: number, now: number): void {
  dropPlayer(duel, seat, now);
  duel.public!.seats[seat] = { label: null };
}

/** Ends the side of a seat whose player entered and is gone: the side has left, and the seat forfeits unless `blocked`. */
function endSide(duel: Duel, seat: number, now: number, blocked: boolean): void {
  const side = sideOfSeat(duel, seat), state = duel.public!;
  if (!side.left) { side.left = true; side.left_by = seat; side.turn = null; }
  state.seats[seat].gone = true;
  if (!blocked) state.forfeit = [...new Set([...(state.forfeit ?? []), seat])].sort();
  duel.updated_ms = now;
}

/**
 * Leave, by seat (PLAN 5). A seat whose player never entered the room is given back, or, held by the last
 * player in the duel, withdraws it. After entering, only a block of your own partner (`blocked`) ends the side alone,
 * costing neither of you the held extra; any other leave is the ask to give up (model.ts giveUp).
 */
export function publicLeave(duel: Duel, player: string, now: number, blocked: boolean): Outcome<Duel> {
  if (isFinal(duel)) return ok(duel);
  const seat = seatOf(duel, player), side = sideOfSeat(duel, seat), state = duel.public!;
  if (side.finished_ms !== null) return fail(409, "duel_finished_for_you");
  if (!state.seats[seat].entered) {
    // The last player in it withdraws it and keeps their seat, so the duel still reads as theirs.
    if (seated(duel).length === 1) { duel.status = "withdrawn"; duel.updated_ms = now; }
    else freeSeat(duel, seat, now);
    return ok(duel);
  }
  if (side.left) return ok(duel);
  if (!blocked) return giveUp(duel, player, now, null);
  endSide(duel, seat, now, blocked);
  decide(duel, now);
  return ok(duel);
}

/** A public seat's Give up (model.ts giveUpModeOf): given back at once before entering, else asked of the seat beside, while someone holds it. */
export function giveUpMode(duel: Duel, player: string): GiveUpMode {
  const seat = seatOf(duel, player);
  if (seat < 0) return "none";
  if (!duel.public!.seats[seat].entered) return "leave";
  return holder(duel, seat ^ 1) === null ? "none" : "ask";
}

/** A side whose pips agreed to give up: both its seats forfeit their held extra (heldState says "left"). */
export function forfeitSide(duel: Duel, index: 0 | 1): void {
  const state = duel.public!;
  state.forfeit = [...new Set([...(state.forfeit ?? []), index * 2, index * 2 + 1])].sort();
}

/**
 * Account erasure in a public duel (PLAN 12): the player's id goes and the duel carries on for everyone else. Running,
 * the last player in it withdraws it; a seat never entered is given back; otherwise their side ends as if they
 * left, and their held extra is forfeit. Final, their seat forfeits. Answers true: model.ts forgetPlayer has nothing to add.
 */
export function publicForget(duel: Duel, player: string, now: number): boolean {
  const seat = seatOf(duel, player), state = duel.public!;
  if (seat < 0) return false;
  if (duel.status === "running") {
    if (seated(duel).length === 1) { duel.status = "withdrawn"; dropPlayer(duel, seat, now); state.seats[seat] = { label: null, gone: true }; return true; }
    if (!state.seats[seat].entered) { freeSeat(duel, seat, now); return true; }
    endSide(duel, seat, now, false);
    dropPlayer(duel, seat, now);
    state.seats[seat] = { label: null, gone: true };
    decide(duel, now);
    return true;
  }
  dropPlayer(duel, seat, now);
  state.seats[seat] = { label: null, gone: true };
  state.forfeit = [...new Set([...(state.forfeit ?? []), seat])].sort();
  if (duel.result) duel.result.forfeit = [...new Set([...(duel.result.forfeit ?? []), seat])].sort();
  return true;
}

/** The time rules of a public duel (model.ts deadlines), first to apply first: a spot still open, no turn for a while, too old. */
export function publicDeadlines(duel: Duel): Deadline[] {
  if (duel.status !== "running") return [];
  const state = duel.public!;
  return [...(openSeats(duel).some(Boolean) ? [{ at: state.open_until_ms, ends: "nobody_joined" as const }] : []),
    { at: lastActivity(duel) + PUBLIC_STALL_MS, ends: "stalled" }, { at: state.posted_ms + MAX_PUBLIC_DUEL_MS, ends: "stalled" }];
}

/** On a stall: the seat whose turn it was on each side still playing, who stopped (PLAN 10). */
export function stallForfeits(duel: Duel): number[] {
  return duel.sides.flatMap((side, index) => side && !side.left && side.finished_ms === null && side.turn !== null ? [index * 2 + side.members.indexOf(side.turn)] : []);
}

/**
 * The slot a public side waits on when its room's host played the first turn before anyone else was in the room:
 * the room has no guest to name, so its note leaves the turn empty, yet the next move is the other seat's. A view
 * points at that seat, open ("Waiting for a partner") or held by someone who has not entered yet (their turn). Only
 * views read it: the stored turn stays empty, so the seat is never marked entered (enterSeat), a player who never
 * entered still gives the seat back when they leave, and stallForfeits, openSeats read the duel as
 * before. -1 when the side's turn is anything else.
 */
export function publicWaitingSlot(duel: Duel, side: Side): number {
  const host = side.room?.host ?? null;
  if (!duel.public || duel.status !== "running" || side.turn !== null || side.last_ms === null || side.finished_ms !== null || side.left || host === null) return -1;
  const slot = side.members.indexOf(host);
  return slot < 0 ? -1 : 1 - slot;
}

/**
 * A queue-made duel's side whose room seat 0 has not made yet, inside SEAT_ZERO_FIRST_MS of the match: seat 0 is the one to
 * open it. Seat 1's claim is refused meanwhile (model.ts claimRoom) and the view names seat 0's turn (viewFor), so seat 1
 * sees their teammate's turn instead of a Play button. Seat 0's own phone reads the same turn as its own.
 */
export function seatZeroHold(duel: Duel, side: Side, now: number): boolean {
  return duel.public?.matched === true && duel.status === "running" && side.room === null && !side.left && side.finished_ms === null && side.members[0] !== null && now - duel.created_ms < SEAT_ZERO_FIRST_MS;
}

/** What this seat's held extra came to: paid, or why not. */
export type HeldState = { paid: boolean; reason?: "left" | "stopped" | "nobody_joined" | "erased" | "withdrawn" };
export function heldState(duel: Duel, seat: number): HeldState {
  if (duel.status === "withdrawn") return { paid: false, reason: "withdrawn" };
  const state = duel.public!, result = duel.result;
  if (result?.forfeit?.includes(seat) || state.forfeit?.includes(seat)) {
    if (duel.sides.some(side => side?.left_by === seat) || duel.sides[seat >> 1]?.gave_up) return { paid: false, reason: "left" };
    return { paid: false, reason: result?.reason === "stalled" ? "stopped" : "erased" };
  }
  return state.full_once ? { paid: true } : { paid: false, reason: "nobody_joined" };
}

/**
 * Whether a public duel was played to its end with neither side giving up (the Fruits goal public_duel_first,
 * pollen/achievements.ts): both runs finished and compared ("faster" or "draw"). A give up, a stall, a blocked partner's
 * leave, a failed check or an empty spot ends it some other way.
 */
export function finishedPublic(duel: Duel): boolean {
  return !!duel.public && duel.status === "decided" && (duel.result?.reason === "faster" || duel.result?.reason === "draw") && !duel.sides.some(side => side?.gave_up);
}

/** Whether `viewer` may see `id`: their own, or one they already know (their party, a friend). */
export function publicKnown(duel: Duel, viewer: string, id: string): boolean {
  return id === viewer || duel.known.includes(knownKey(viewer, id));
}

/** A label as it may be served: the stored name if it still passes every name rule. */
const servedLabel = (label: string | null): string | null => label === null ? null : shownName(label);

export function publicSeatsView(duel: Duel, index: 0 | 1, viewer: string): SeatView[] {
  return [0, 1].map(slot => {
    const seat = index * 2 + slot, id = holder(duel, seat);
    return { open: id === null && !duel.public!.seats[seat].gone, you: id === viewer, label: id === null ? null : servedLabel(duel.public!.seats[seat].label) };
  });
}
export function publicView(duel: Duel): { posted_ms: number; open_until_ms: number; seats_open: number } {
  const state = duel.public!;
  return { posted_ms: state.posted_ms, open_until_ms: state.open_until_ms, seats_open: openSeats(duel).filter(Boolean).length };
}

/** Sets `player`'s label on every seat they hold (a changed name or name choice). Returns whether it changed. */
export function relabel(duel: Duel, player: string, label: string | null, now: number): boolean {
  const seat = duel.public ? seatOf(duel, player) : -1;
  if (seat < 0 || duel.public!.seats[seat].label === label) return false;
  duel.public!.seats[seat].label = label;
  duel.updated_ms = now;
  return true;
}
