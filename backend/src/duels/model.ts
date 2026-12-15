import { fail, ok, type Outcome } from "../protocol";
import type { ChapterKey } from "../v2/chapter-types";
import { CHALLENGE_TTL_MS, PROOF_WAIT_MS, ROOM_CLAIM_TAKEOVER_MS, STALL_MS, UNCLAIMED_DUEL_MS, UNCLAIMED_RACE_MS, UNCLAIMED_SINCE_MS } from "./rules";
import { enterSeat, forfeitSide, giveUpMode, openSeats, publicDeadlines, publicForget, publicKnown, publicLeave, publicSeatsView, publicView, publicWaitingSlot, seatZeroHold, stallForfeits, type PublicState } from "./public";
import { keptLook, servedLook } from "../leaderboards/run-looks";
import type { Look } from "../pollen/catalog";
import type { PayoutReceipt } from "./payout-receipt";
import { validPenalty, validSplits } from "./ticks";

/**
 * The duel state machine. Pure: every function takes the duel and the clock,
 * changes the duel in place and answers; nothing here reads storage or env.
 * The store (store.ts) runs each call inside one synchronous transaction and
 * saves the duel when it changed, so repeats and calls in any order are safe:
 * accepting twice answers the running duel, a turn older than the one held is
 * ignored, a second finish never moves a time, and a verdict counts only for
 * the run it names.
 *
 * Two kinds, one shape:
 * - friend: pair 0 challenged pair 1. Each pair plays the chapter in its own
 *   fresh room (`room`, claimed by whichever member opens it first). While
 *   duel run checks are on (DUEL_RUN_CHECKS, passed in as `checks`), a run
 *   counts once the replay check passed it (`check`), so a win arrives with
 *   the result; while they are off (the default) it counts as it finishes
 *   (`check` "none").
 * - ghost: pair 0 races a recorded time (`ghost`); side 1 is null. Decided the
 *   moment the pair finishes, with no check, except, while checks are on, a
 *   finish faster than Our run: that run waits for the replay
 *   check like a friend run (awaitsCheck), since its win pays a first time
 *   bonus (pollen/duel-pay.ts creditGhostWin). A run that fails it ends the
 *   race with no result. Checks turned off settle a run still waiting as
 *   passed (waiveChecks).
 *
 * Give up (giveUp, owner 2026-11-16): one pip of a side asks (`give_up`), the other agrees, and the duel ends at once:
 * the other pair wins a friend or public duel (reason "left", so no win bonus, which pays only "faster"), a ghost race
 * ends with no result. One pip never ends a side alone: a phone's old "leave" on a running duel is the ask too
 * (leave), and the only solo ways out left are a challenge's Not now or taking it back, giving back a public seat
 * before entering its room, blocking your own public partner (public.ts) and account erasure (forgetPlayer). The cap
 * (rules.ts MAX_GIVE_UPS) is the route's, on the pips' own party rows (routes.ts).
 *
 * Time rules are read lazily (settle): a challenge fades after
 * CHALLENGE_TTL_MS, and a running duel nobody has played for STALL_MS ends
 * unfinished, with no win and no loss, even when one pair finished. A running
 * duel whose rooms were never claimed ends the same way sooner: a ghost race
 * after UNCLAIMED_RACE_MS, a friend duel neither pair opened after
 * UNCLAIMED_DUEL_MS, both counted from the accept (a race's start), and never
 * from before UNCLAIMED_SINCE_MS, so throwaway duels free their board rows
 * (store.ts makeRoom).
 *
 * Looks (POLLEN_LOOKS): each side keeps what its two members wear, in
 * `members` order (`looks`), taken from data a call already holds: the party
 * rows a challenge or race reads (duels/party.ts) and, on every accepted turn,
 * the room's member looks (ProgressNote.looks). So a side wears what its pair
 * last played in, and a pair that has not played yet what they wore when the
 * duel began. A board ghost keeps its board row's looks. Only looks that are
 * not the default are kept; viewFor serves them only while looks are on.
 *
 * Extension points, unused today: `modifiers` is where a card layer's
 * effects would sit, read only by score(); `result` names the winner and the
 * reason, which is all a rating needs. Boards always take the raw time.
 */
export type DuelKind = "friend" | "ghost";
export type DuelStatus = "challenged" | "running" | "decided" | "declined" | "withdrawn" | "expired" | "pair_gone" | "unfinished";
export const FINAL_STATUSES: readonly DuelStatus[] = Object.freeze(["decided", "declined", "withdrawn", "expired", "pair_gone", "unfinished"]);
/** A finished friend run's replay check: waiting, passed, failed, or error (the job could not judge it). */
export type RunCheck = "none" | "waiting" | "passed" | "failed" | "error";
export type SideRoom = { room_id: string; invite_code: string; host: string | null; claimed_ms: number };
export type Side = {
  /** Null once that player's account is erased. */
  members: [string | null, string | null];
  /** leaderboards/run.ts pairKey of the two members: the same pair on the boards. */
  pair_key: string;
  /** The members' two platform accounts as one key, while the platform rule was on when the side was made (leaderboards/pair-accounts.ts). Never in a view. */
  account_key?: string;
  room: SideRoom | null;
  /** The room revision the progress below came from; older notes are ignored. */
  revision: number; steps: number; ticks: number;
  /** The time after each of those steps (duels/ticks.ts RunProgress); absent on a note from before it was sent. */
  splits?: number[];
  /** The part of `ticks` that is retries and extra turns, a second each (rules.ts RETRY_PENALTY_TICKS); absent when none. Never in the replay check's time (store.ts keepProof). */
  penalty_ticks?: number;
  /** The same after each step (ticks.ts validPenalty), so a lane that shows an earlier step shows that step's part. */
  penalty_splits?: number[];
  /** Whose turn it is in the side's room, or null. */
  turn: string | null;
  finished_ms: number | null;
  /** leaderboards/run.ts entryId of the finished run: the replay job's id for it. */
  entry_id: string | null;
  check: RunCheck; left: boolean;
  last_ms: number | null;
  /**
   * True when the finished run counted without the replay check it would have waited for, since duel run checks were
   * off (DUEL_RUN_CHECKS): its `check` reads "none", or "passed" when it was waiting as they went off (waiveChecks).
   * What tells such a win over Our run, which pays, from a race decided before that bonus existed.
   */
  waived?: true;
  /** What each member wears, in `members` order ({} for the default); absent while neither wears anything known. */
  looks?: Look[];
  /** Public duels only: the seat (0 to 3) whose player left after entering the room, which ended this side (duels/public.ts). */
  left_by?: number;
  /** A member asked to give up (giveUp) and waits for the other: who, and when (the ask an answer names). */
  give_up?: { by: string; at: number };
  /** The side ended by both its pips agreeing to give up: their party rows count it (routes.ts). */
  gave_up?: true;
  /** A finished run waiting for the replay check with no proof yet (an open turns room): when it fails for want of one (missingProof). Never in a view. */
  proof_due_ms?: number;
};
/** `looks`: a board run's pair looks as its row showed them when the race began (leaderboards/run-looks.ts). */
/** `replay_hash`: a board run's replay as its row named it when the race began (absent on races made before it was kept). */
/** `splits`: the run's time after each turn, from its kept replay (absent on races made before it, or when the replay was gone). */
export type Ghost = { source: "board" | "developer"; entry_id: string | null; rank: number | null; ticks: number; names: string[] | null; replay_hash?: string; looks?: Look[]; splits?: number[] };
export type ResultReason = "faster" | "draw" | "left" | "failed_check" | "unchecked" | "stalled" | "erased" | "nobody_joined";
/**
 * `winner`: the side index that won (1 is the ghost in a ghost race), or null for a draw or no result.
 * `forfeit`: public duels only, the seats (0 to 3) whose held duel extra is not paid: a player who left, the one whose
 * turn it was when their side stalled, an erased player (duels/public.ts; pollen/duel-pay.ts creditDuelExtra).
 */
export type DuelResult = { winner: 0 | 1 | null; reason: ResultReason; decided_ms: number; margin_ticks: number | null; forfeit?: number[] };

/** A card layer's effect on the score, later. Always empty today. */
export type Modifier = { kind: string };
export type Duel = {
  schema_version: 1; duel_id: string; kind: DuelKind; board: string; chapter: ChapterKey;
  /** Steps in a whole run: its stages. A step is a finished stage, however many turns it took (ticks.ts). */
  steps: number;
  status: DuelStatus; created_ms: number; accepted_ms: number | null; updated_ms: number;
  /** The player who sent the challenge or started the race. */
  starter: string | null;
  sides: [Side, Side | null];
  ghost: Ghost | null;
  /** Friendships checked across the two pairs ("a|b", ids sorted): only those players see each other's ids. */
  known: string[];
  /**
   * True once accepted. The win bonus once needed all four accounts to meet the board's account rule here;
   * the owner dropped that rule (2026-10-31), so nothing reads it. Kept for stored duels and older phones.
   */
  eligible: boolean | null;
  result: DuelResult | null;
  modifiers: Modifier[];
  /** A settled friend duel's rooms are queued for the board's sweep of their run copies (store.ts, their-run.ts). */
  copies_queued?: true;
  /** Once final: each seat's pay as its first paying read showed it (payout-receipt.ts). Never in a view. */
  receipts?: Record<string, PayoutReceipt>;
  /**
   * A public duel (duels/public.ts): its seats come from the match queue, so a member is null while that seat is open, and
   * its sides' `pair_key` stays "" (the Worker derives a pair's key when it needs one). Kind stays "friend", so turns,
   * results and the run copies work as in any friend duel.
   */
  public?: PublicState;
};
/** `looks`: the room's members' looks by player id, while looks are on (v2/room.ts commit `duel_looks`). */
/** `splits`: the time after each step (duels/ticks.ts); a note without them (an older Worker) leaves the side without any. */
/** `penalty_ticks`, `penalty_splits`: how much of `ticks` is retries and extra turns, in all and after each step (ticks.ts stageProgress); absent when none, or from an older Worker. */
export type ProgressNote = { room_id: string; revision: number; steps: number; ticks: number; turn: string | null; complete: boolean; at_ms: number; entry_id: string | null; looks?: Record<string, Look>; splits?: number[]; penalty_ticks?: number; penalty_splits?: number[] };

/** `looks`: what the members wear, in `members` order, when known (while looks are on). */
export function blankSide(members: [string, string], pairKey: string, looks?: readonly (Look | undefined)[], accountKey?: string): Side {
  const side: Side = { members, pair_key: pairKey, room: null, revision: 0, steps: 0, ticks: 0, turn: null, finished_ms: null, entry_id: null, check: "none", left: false, last_ms: null };
  if (accountKey !== undefined) side.account_key = accountKey;
  if (looks) wearLooks(side, id => looks[side.members.indexOf(id)]);
  return side;
}

/**
 * Sets each member's look from `lookOf` (undefined keeps the one held). Only looks that are not the
 * default are stored, and a side with none keeps no `looks` at all, so a duel nobody dresses up reads
 * byte for byte as before.
 */
export function wearLooks(side: Side, lookOf: (member: string) => Look | undefined): void {
  const looks = side.members.map((id, index) => {
    const fresh = id === null ? undefined : lookOf(id);
    return fresh === undefined ? keptLook(side.looks?.[index]) : keptLook(fresh);
  });
  if (looks.some(look => look !== undefined)) side.looks = looks.map(look => look ?? {});
  else delete side.looks;
}

export type FriendDuelInput = { duel_id: string; board: string; chapter: ChapterKey; steps: number; starter: string; a: Side; b: Side; known: string[] };
export function newFriendDuel(input: FriendDuelInput, now: number): Duel {
  return { schema_version: 1, duel_id: input.duel_id, kind: "friend", board: input.board, chapter: input.chapter, steps: input.steps, status: "challenged",
    created_ms: now, accepted_ms: null, updated_ms: now, starter: input.starter, sides: [input.a, input.b], ghost: null, known: [...new Set(input.known)].sort(),
    eligible: null, result: null, modifiers: [] };
}

export type GhostRaceInput = { duel_id: string; board: string; chapter: ChapterKey; steps: number; starter: string; a: Side; ghost: Ghost };
export function newGhostRace(input: GhostRaceInput, now: number): Duel {
  return { schema_version: 1, duel_id: input.duel_id, kind: "ghost", board: input.board, chapter: input.chapter, steps: input.steps, status: "running",
    created_ms: now, accepted_ms: now, updated_ms: now, starter: input.starter, sides: [input.a, null], ghost: input.ghost, known: [], eligible: false, result: null, modifiers: [] };
}

export const knownKey = (a: string, b: string): string => [a, b].sort().join("|");
export const isFinal = (duel: Duel): boolean => FINAL_STATUSES.includes(duel.status);
/** Waiting or running: what counts against a pair's limits and shows on its lobby. */
export const isOpen = (duel: Duel): boolean => duel.status === "challenged" || duel.status === "running";

/** The side `player` is on, or -1. */
export function sideOf(duel: Duel, player: string): 0 | 1 | -1 {
  if (duel.sides[0].members.includes(player)) return 0;
  return duel.sides[1]?.members.includes(player) ? 1 : -1;
}

/** Every player still named in the duel. */
export function players(duel: Duel): string[] {
  return [...duel.sides[0].members, ...(duel.sides[1]?.members ?? [])].filter((id): id is string => id !== null);
}

/**
 * Whether a side's finished run waits for the replay check before the duel is decided: only while duel run
 * checks are on (`checks`, the DUEL_RUN_CHECKS flag), every friend run and a run faster than Our run, the
 * only ghost win that pays.
 */
export function awaitsCheck(duel: Duel, ticks: number, checks: boolean): boolean {
  return checks && (duel.kind === "friend" || (duel.ghost?.source === "developer" && ticks < duel.ghost.ticks));
}

/** A side's score: its ticks, retries and extra turns included (penalty_ticks). The one place a card layer's modifiers would apply; boards never read it. */
export function score(duel: Duel, index: 0 | 1): number {
  if (index === 1 && duel.kind === "ghost") return duel.ghost!.ticks;
  return duel.sides[index]!.ticks;
}

/** A time rule's moment, and how the duel ends then: a challenge fades, a running duel ends with no result. */
export type Deadline = { at: number; ends: "expired" | "stalled" | "nobody_joined" };
/**
 * The time rules of an open duel, the one place they are worked out: settle applies the first that has passed (in
 * this order), and the phone is shown the earliest (endsAt). Empty once the duel is over. A challenge fades
 * CHALLENGE_TTL_MS after it was sent; a running duel ends STALL_MS after the last turn by anyone, or, while no room was
 * claimed, the unclaimed limits after the accept; a public duel has its own (public.ts publicDeadlines).
 */
export function deadlines(duel: Duel): Deadline[] {
  if (duel.public) return publicDeadlines(duel);
  if (duel.status === "challenged") return [{ at: duel.created_ms + CHALLENGE_TTL_MS, ends: "expired" }];
  if (duel.status !== "running") return [];
  const unclaimed = duel.sides.every(side => side === null || side.room === null);
  const limit = !unclaimed ? STALL_MS : duel.kind === "ghost" ? UNCLAIMED_RACE_MS : UNCLAIMED_DUEL_MS;
  return [{ at: (unclaimed ? Math.max(lastActivity(duel), UNCLAIMED_SINCE_MS) : lastActivity(duel)) + limit, ends: "stalled" }];
}
/** When the open duel ends by itself if nothing changes, or null once it is over. */
export function endsAt(duel: Duel): number | null {
  const all = deadlines(duel);
  return all.length ? Math.min(...all.map(item => item.at)) : null;
}

/** Applies the time rules. Returns whether the duel changed. */
export function settle(duel: Duel, now: number): boolean {
  if (duel.status === "running" && (overdueProofs(duel, now) || decide(duel, now))) return true;
  const due = deadlines(duel).find(item => now >= item.at);
  if (!due) return false;
  if (due.ends === "expired") { duel.status = "expired"; duel.updated_ms = now; return true; }
  return conclude(duel, null, due.ends, now, null);
}

/** Starts the wait for a finished run's proof (PROOF_WAIT_MS); one already started keeps its moment. */
export function missingProof(side: Side, now: number): void {
  if (side.check === "waiting" && side.proof_due_ms === undefined) side.proof_due_ms = now + PROOF_WAIT_MS;
}
/** A waiting run whose proof never came by its moment fails its check, and the duel is decided if it can be. */
function overdueProofs(duel: Duel, now: number): boolean {
  let changed = false;
  for (const side of duel.sides) if (side?.check === "waiting" && side.proof_due_ms !== undefined && now >= side.proof_due_ms) { side.check = "failed"; changed = true; }
  if (!changed) return false;
  duel.updated_ms = now;
  decide(duel, now);
  return true;
}

export function lastActivity(duel: Duel): number {
  const sides = duel.sides.filter((side): side is Side => side !== null);
  return Math.max(duel.accepted_ms ?? duel.created_ms, ...sides.map(side => side.last_ms ?? 0));
}

export function conclude(duel: Duel, winner: 0 | 1 | null, reason: ResultReason, now: number, margin: number | null): boolean {
  // A public duel's held extra: who forfeits it is fixed as the duel ends (duels/public.ts), before turns are cleared.
  const forfeit = duel.public ? [...new Set([...(duel.public.forfeit ?? []), ...(reason === "stalled" ? stallForfeits(duel) : [])])].sort() : [];
  duel.status = winner !== null || reason === "draw" ? "decided" : "unfinished";
  duel.result = { winner, reason, decided_ms: now, margin_ticks: margin, ...(forfeit.length ? { forfeit } : {}) };
  // An ask to give up means nothing once the duel is over, and it names a player: it goes.
  for (const side of duel.sides) if (side) { side.turn = null; delete side.give_up; }
  duel.updated_ms = now;
  return true;
}

type Settled = "passed" | "failed" | "error" | "left" | "open";
function sideSettled(side: Side): Settled {
  if (side.finished_ms === null) return side.left ? "left" : "open";
  // A run no check waits on ("none", duel run checks off) counts as it finished.
  if (side.check === "none") return "passed";
  return side.check === "passed" || side.check === "failed" || side.check === "error" ? side.check : "open";
}

/** Decides a running duel whose outcome is known. Returns whether it changed. */
export function decide(duel: Duel, now: number): boolean {
  if (duel.status !== "running") return false;
  if (duel.kind === "ghost") {
    const side = duel.sides[0];
    const state = sideSettled(side);
    if (state === "left") return conclude(duel, null, "left", now, null);
    if (state === "failed") return conclude(duel, null, "failed_check", now, null);
    if (state === "error") return conclude(duel, null, "unchecked", now, null);
    // A run with no check ("none") counts at once; one waiting for it stays open.
    if (side.finished_ms === null || side.check === "waiting") return false;
    return compare(duel, now);
  }
  const states = [sideSettled(duel.sides[0]), sideSettled(duel.sides[1]!)];
  if (states.includes("open")) return false;
  if (states[0] === "passed" && states[1] === "passed") return compare(duel, now);
  if (states.includes("error")) return conclude(duel, null, "unchecked", now, null);
  const passed = states.indexOf("passed");
  if (passed >= 0) return conclude(duel, passed as 0 | 1, states[1 - passed] === "left" ? "left" : "failed_check", now, null);
  return conclude(duel, null, states.includes("failed") ? "failed_check" : "left", now, null);
}

function compare(duel: Duel, now: number): boolean {
  const a = score(duel, 0), b = score(duel, 1);
  if (a === b) return conclude(duel, null, "draw", now, 0);
  return conclude(duel, a < b ? 0 : 1, "faster", now, Math.abs(a - b));
}

/**
 * Pair 1 accepts. `intact`: both its members still have each other as their
 * party; a pair that dissolved closes the challenge.
 */
export function accept(duel: Duel, player: string, now: number, intact: boolean): Outcome<Duel> {
  if (duel.kind !== "friend") return fail(409, "not_a_challenge");
  if (sideOf(duel, player) !== 1) return fail(403, "duel_not_yours");
  settle(duel, now);
  if (duel.status === "running" || duel.status === "decided" || duel.status === "unfinished") return ok(duel);
  if (duel.status !== "challenged") return fail(409, "challenge_" + duel.status);
  if (!intact) {
    duel.status = "pair_gone";
    duel.updated_ms = now;
    return fail(409, "challenge_pair_gone");
  }
  duel.status = "running";
  duel.accepted_ms = now;
  duel.eligible = true;
  duel.updated_ms = now;
  return ok(duel);
}

/** "Not now" from pair 1 declines; pair 0 takes its challenge back. Repeats answer the same. */
export function decline(duel: Duel, player: string, now: number): Outcome<Duel> {
  const side = sideOf(duel, player);
  if (side < 0) return fail(403, "duel_not_yours");
  settle(duel, now);
  const closed: DuelStatus = side === 1 ? "declined" : "withdrawn";
  if (duel.status === closed || duel.status === "expired") return ok(duel);
  if (duel.status !== "challenged") return fail(409, "challenge_" + duel.status);
  duel.status = closed;
  duel.updated_ms = now;
  return ok(duel);
}

/**
 * The first member of a side to open the duel claims its room with the room
 * they are about to create; everyone after gets that room, to join. A claim
 * whose room never appeared (`roomAbsent`, checked by the caller) passes to
 * either member after ROOM_CLAIM_TAKEOVER_MS. In a duel the match queue made, seat 0 claims first: seat 1 is refused (duel_host_first)
 * until seat 0 has claimed or SEAT_ZERO_FIRST_MS passed. Answers the side's room.
 */
export function claimRoom(duel: Duel, player: string, proposal: { room_id: string; invite_code: string }, now: number, roomAbsent = false): Outcome<SideRoom> {
  const index = sideOf(duel, player);
  if (index < 0) return fail(403, "duel_not_yours");
  settle(duel, now);
  if (duel.status !== "running") return fail(409, "duel_not_running");
  const side = duel.sides[index as 0 | 1]!;
  if (side.left) return fail(409, "duel_left");
  // A queue-made duel's seat 0 makes the room (the later joiner plays first): seat 1 waits for them, for a while.
  if (seatZeroHold(duel, side, now) && side.members[0] !== player) return fail(409, "duel_host_first");
  const stale = side.room !== null && side.room.room_id !== proposal.room_id && side.revision === 0 && roomAbsent && now - side.room.claimed_ms >= ROOM_CLAIM_TAKEOVER_MS;
  if (side.room === null || stale) {
    side.room = { room_id: proposal.room_id, invite_code: proposal.invite_code, host: player, claimed_ms: now };
    duel.updated_ms = now;
  }
  return ok(side.room);
}

/**
 * A turn accepted in a side's room. Notes carry the room's whole state at
 * that revision, so a lost or repeated note is healed by the next one. A
 * side's first finish is final: a later redo in its room changes nothing here.
 */
export function progress(duel: Duel, note: ProgressNote, now: number, checks: boolean): Outcome<{ finished: boolean }> {
  settle(duel, now);
  const index = duel.sides.findIndex(side => side?.room?.room_id === note.room_id);
  if (index < 0) return fail(404, "duel_room_unknown");
  const side = duel.sides[index]!;
  // A pair that left hands the duel over: its room's later turns change nothing here.
  if (duel.status !== "running" || side.left || side.finished_ms !== null || note.revision <= side.revision) return ok({ finished: false });
  Object.assign(side, { revision: note.revision, steps: Math.min(note.steps, duel.steps), ticks: note.ticks, turn: note.complete ? null : note.turn, last_ms: note.at_ms });
  if (validSplits(note.splits, side.steps, side.ticks)) side.splits = [...note.splits]; else delete side.splits;
  if (validPenalty(note.penalty_splits, note.penalty_ticks, side.steps, side.ticks)) { side.penalty_ticks = note.penalty_ticks; side.penalty_splits = [...note.penalty_splits]; } else { delete side.penalty_ticks; delete side.penalty_splits; }
  // A public seat whose player the room names is in the room, whatever became of the room's own word (public.ts).
  if (duel.public && side.turn !== null) enterSeat(duel, index as 0 | 1, side.turn, now);
  // The pair's looks as their room holds them at this turn; a member the note leaves out keeps theirs.
  const looks = note.looks;
  if (looks) wearLooks(side, id => Object.hasOwn(looks, id) ? looks[id] : undefined);
  if (note.complete) {
    // A pair that finished has nothing left to give up.
    delete side.give_up;
    side.finished_ms = note.at_ms;
    side.entry_id = note.entry_id;
    side.check = awaitsCheck(duel, side.ticks, checks) ? "waiting" : "none";
    if (!checks && awaitsCheck(duel, side.ticks, true)) side.waived = true;
  }
  duel.updated_ms = now;
  decide(duel, now);
  return ok({ finished: note.complete });
}

/**
 * Duel run checks are off: a running duel's runs still waiting for the replay check count as passed, and the
 * duel is decided if it can be. Returns whether it changed. A run finished while checks were on is never left
 * waiting for a check nobody will make.
 */
export function waiveChecks(duel: Duel, now: number): boolean {
  if (duel.status !== "running") return false;
  let changed = false;
  for (const side of duel.sides) if (side?.check === "waiting") { side.check = "passed"; side.waived = true; changed = true; }
  if (!changed) return false;
  duel.updated_ms = now;
  decide(duel, now);
  return true;
}

/** The replay check's answer on a waiting run (awaitsCheck). Returns whether it counted. */
export function verdict(duel: Duel, entryId: string, check: "passed" | "failed" | "error", now: number): boolean {
  if (duel.status !== "running") return false;
  const side = duel.sides.find(item => item?.entry_id === entryId && item.check === "waiting");
  if (!side) return false;
  side.check = check;
  duel.updated_ms = now;
  decide(duel, now);
  return true;
}

/**
 * A member's "leave" (a 0.8.1 or 0.8.2 phone's Leave duel, a public block): before an answer it is a decline (or
 * taking a challenge back); a public seat goes as public.ts publicLeave says; any other running duel is the ask to give
 * up (giveUp), or the agreement when the other pip asked, so one pip never ends a side alone.
 */
export function leave(duel: Duel, player: string, now: number, blocked = false): Outcome<Duel> {
  const index = sideOf(duel, player);
  if (index < 0) return fail(403, "duel_not_yours");
  settle(duel, now);
  if (duel.public) return publicLeave(duel, player, now, blocked);
  if (duel.status === "challenged") return decline(duel, player, now);
  return giveUp(duel, player, now, null);
}

/**
 * What a side's Give up does for its own pips (served on the view, viewFor): "ask" the other pip; "leave" at once (a
 * public seat whose player never entered its room, given back); or "none" (over, finished, or a public side
 * whose seat beside is open: it ends by itself, public.ts publicDeadlines).
 */
export type GiveUpMode = "ask" | "leave" | "none";
export function giveUpModeOf(duel: Duel, index: 0 | 1, player: string): GiveUpMode {
  const side = duel.sides[index];
  if (duel.status !== "running" || !side || side.left || side.finished_ms !== null) return "none";
  return duel.public ? giveUpMode(duel, player) : "ask";
}

/**
 * Whether `player`'s Give up now would count toward the cap (rules.ts MAX_GIVE_UPS): a friend or public duel (never a
 * ghost race) where it asks the other pip or agrees with their ask; not a public seat given back before entering.
 */
export function giveUpCounts(duel: Duel, index: 0 | 1, player: string): boolean {
  const side = duel.sides[index];
  if (duel.kind !== "friend" || duel.status !== "running" || !side || side.left || side.finished_ms !== null) return false;
  return giveUpModeOf(duel, index, player) === "ask" || (side.give_up !== undefined && side.give_up.by !== player);
}

/**
 * Give up, by one pip of a running side. With nothing asked yet (or the ask its own), it asks; when the other pip
 * asked, it agrees and the duel ends at once (endByGiveUp). `answering`: the ask a phone's agree names (its `at`), or
 * null for an ask, which also agrees with one the other pip made meanwhile: both asked. An agree whose ask was taken
 * back is refused (give_up_taken_back), so a stale tap never asks in its place. Repeats answer the same. A public
 * seat never entered is given back (publicLeave).
 */
export function giveUp(duel: Duel, player: string, now: number, answering: number | null): Outcome<Duel> {
  const index = sideOf(duel, player);
  if (index < 0) return fail(403, "duel_not_yours");
  settle(duel, now);
  if (isFinal(duel)) return ok(duel);
  if (duel.status !== "running") return fail(409, "challenge_" + duel.status);
  const side = duel.sides[index as 0 | 1]!;
  if (side.finished_ms !== null) return fail(409, "duel_finished_for_you");
  // The other pip asked: this agrees, whoever holds the seat beside them (a public seat never entered too).
  const asked = side.give_up;
  if (asked && asked.by !== player) { endByGiveUp(duel, index as 0 | 1, now); return ok(duel); }
  const mode = giveUpModeOf(duel, index as 0 | 1, player);
  if (mode === "leave") return publicLeave(duel, player, now, false);
  if (mode === "none") return fail(409, "give_up_alone");
  if (answering !== null) return fail(409, "give_up_taken_back");
  if (!asked) { side.give_up = { by: player, at: now }; duel.updated_ms = now; }
  return ok(duel);
}

/**
 * Keep playing: the asker takes their ask back, or the other pip says no. Only the ask it names (`answering`, its
 * `at`) goes, so a stale tap never clears a later ask. Repeats answer the same.
 */
export function keepPlaying(duel: Duel, player: string, now: number, answering: number): Outcome<Duel> {
  const index = sideOf(duel, player);
  if (index < 0) return fail(403, "duel_not_yours");
  settle(duel, now);
  const side = duel.sides[index as 0 | 1]!;
  if (duel.status === "running" && side.give_up?.at === answering) { delete side.give_up; duel.updated_ms = now; }
  return ok(duel);
}

/**
 * Both pips agreed: the side has left. A friend or public duel goes to the other pair at once (reason "left", which
 * pays no win bonus: routes.ts winBonus and public-routes.ts settlePublic pay only "faster"), and a public side's two
 * seats forfeit their held extra; a ghost race ends with no result.
 */
function endByGiveUp(duel: Duel, index: 0 | 1, now: number): void {
  const side = duel.sides[index]!;
  side.left = true;
  side.gave_up = true;
  side.turn = null;
  delete side.give_up;
  if (duel.public) forfeitSide(duel, index);
  conclude(duel, duel.kind === "ghost" ? null : (1 - index) as 0 | 1, "left", now, null);
}

/** Account erasure: the player's id goes everywhere; an open duel ends unfinished. Returns whether it changed. */
export function forgetPlayer(duel: Duel, player: string, now: number): boolean {
  if (sideOf(duel, player) < 0 && duel.starter !== player) return false;
  if (duel.public && publicForget(duel, player, now)) return true;
  for (const side of duel.sides) {
    if (!side) continue;
    // An erased member's look goes with their id.
    if (side.looks) wearLooks(side, id => id === player ? {} : undefined);
    // The account key came from their platform link: it goes with their id.
    if (side.members.includes(player)) delete side.account_key;
    side.members = side.members.map(id => id === player ? null : id) as [string | null, string | null];
    if (side.room?.host === player) side.room.host = null;
    if (side.turn === player) side.turn = null;
    if (side.give_up?.by === player) delete side.give_up;
  }
  if (duel.starter === player) duel.starter = null;
  duel.known = duel.known.filter(key => !key.split("|").includes(player));
  if (duel.status === "challenged") { duel.status = "withdrawn"; duel.updated_ms = now; }
  else if (duel.status === "running") conclude(duel, null, "erased", now, null);
  duel.updated_ms = now;
  return true;
}

/**
 * What a duel's players are told of (duels/news.ts): the changes that matter to them. `shared` goes to both
 * pairs (an answer, every accepted turn, a finish, a leave, a check result, an end): a turn moves the steps,
 * time and whose turn it is that both duel pages show. `rooms[i]` goes only to side i, whose members open or
 * join that room. A repeated or older turn moves nothing, so it tells nobody.
 */
export type Milestone = { shared: string; rooms: (string | null)[]; asks: (number | null)[] };
export function milestone(duel: Duel): Milestone {
  return {
    // A public duel's seats are news too (one taken or given back), told to everyone in it; a friend duel's milestone is as before.
    shared: JSON.stringify([duel.status, duel.accepted_ms, duel.sides.map(side => side && [side.finished_ms !== null, side.left, side.check, side.steps, side.ticks, side.turn]),
      ...(duel.public ? [openSeats(duel)] : [])]),
    rooms: duel.sides.map(side => side?.room?.room_id ?? null),
    // A give up asked or taken back is news to that side only: the other pair never hears of it.
    asks: duel.sides.map(side => side?.give_up?.at ?? null)
  };
}

/**
 * The players to tell that `duel` moved from `before` (null: not seen before, so everyone), leaving out
 * `actor`, whose own reply already shows it, and `covered`, who hears of it another way (a duel room turn's partner,
 * news.ts sendTurnHints). Empty when nothing that matters changed.
 */
export function newsRecipients(before: Milestone | null, duel: Duel, actor: string | null, covered: string | null = null): string[] {
  const now = milestone(duel), told = new Set<string>();
  const members = (side: Side | null): string[] => ((side?.members ?? []) as (string | null)[]).filter((id): id is string => id !== null);
  if (!before || before.shared !== now.shared) for (const id of players(duel)) told.add(id);
  else duel.sides.forEach((side, index) => { if (before.rooms[index] !== now.rooms[index] || before.asks[index] !== now.asks[index]) for (const id of members(side)) told.add(id); });
  if (actor) told.delete(actor);
  if (covered) told.delete(covered);
  return [...told];
}

/** What one player's phone sees of a duel. Ids on the other pair show only where a friendship was checked. */
export type SideView = {
  members: (string | null)[]; you: boolean; steps: number; ticks: number;
  /** Whether the side has played a turn: a step is a whole stage, so steps stay 0 through its first turns. */
  played: boolean;
  /** Index into `members` of whose turn it is, or null. */
  turn: number | null;
  finished: boolean; left: boolean; check: RunCheck;
  /** Own side only: the room to open or join, and whether this player claimed it. */
  room_id?: string | null; invite_code?: string | null; hosting?: boolean;
  /** While looks are on: what each member wears, in `members` order, {} for the default; also for a member whose id is hidden. */
  looks?: Look[];
  /** Public duels only: each seat open or taken, the viewer's or not, and its label (duels/public.ts). */
  seats?: SeatView[];
  /** The time after each step played, when the side's notes brought them (Side.splits). */
  splits?: number[];
  /** The part of `ticks` that is retries and extra turns, a second each, in all and after each step (Side.penalty_ticks); absent when none. */
  penalty_ticks?: number; penalty_splits?: number[];
  /**
   * Own side of a running duel only: what Give up does (GiveUpMode), the slot of the pip who asked and their ask's
   * `at` (an answer names it), or nulls. `again_in_ms`: while the pair is at its give up cap, how long until it may
   * give up again (only on the lobby, which already reads the pips' party rows: routes.ts withGiveUpCap).
   */
  give_up?: { mode: GiveUpMode; asked: number | null; asked_at: number | null; again_in_ms?: number };
};
export type SeatView = { open: boolean; you: boolean; label: string | null };
export type DuelView = {
  schema_version: 1; duel_id: string; kind: DuelKind; board: string; status: DuelStatus; steps: number;
  created_ms: number; accepted_ms: number | null; updated_ms: number;
  mine: 0 | 1; sides: [SideView, SideView | null]; ghost: Ghost | null;
  result: { outcome: "won" | "lost" | "draw" | "none"; reason: ResultReason; margin_ticks: number | null; decided_ms: number } | null;
  eligible: boolean | null;
  public?: { posted_ms: number; open_until_ms: number; seats_open: number };
  /** While open, with the server's clock (`now`): how long until it ends by itself if nothing changes (endsAt). */
  ends_in_ms?: number;
};

/**
 * `looks`: whether looks are on (POLLEN_LOOKS); off, a view carries none, as before looks. `now`: the server's clock,
 * for an open duel's `ends_in_ms` (left out without it).
 */
export function viewFor(duel: Duel, viewer: string, looks = false, now?: number): DuelView | null {
  const mine = sideOf(duel, viewer);
  if (mine < 0) return null;
  const known = new Set(duel.known);
  const sideView = (side: Side, index: 0 | 1): SideView => {
    const own = index === mine;
    // A public duel shows an id only to its own player and to a player who already knows it (duels/public.ts publicKnown).
    const members = side.members.map(id => id !== null && (duel.public ? publicKnown(duel, viewer, id) : own || known.has(knownKey(viewer, id))) ? id : null);
    // A queue-made side whose room seat 0 has not made yet: seat 0's turn (the client shows "<teammate>'s turn", no Play, for seat 1).
    const turn = side.turn === null ? (now !== undefined && seatZeroHold(duel, side, now) ? 0 : publicWaitingSlot(duel, side)) : side.members.indexOf(side.turn);
    // A run that counted without its check (waived) shows none, so no phone says it waits for one.
    return { members, you: own, steps: side.steps, ticks: side.ticks, played: side.last_ms !== null, turn: turn < 0 ? null : turn, finished: side.finished_ms !== null, left: side.left, check: side.waived ? "none" : side.check,
      ...(own ? { room_id: side.room?.room_id ?? null, invite_code: side.room?.invite_code ?? null, hosting: side.room?.host === viewer } : {}),
      ...(looks ? { looks: pairShown(side.looks) } : {}), ...(duel.public ? { seats: publicSeatsView(duel, index, viewer) } : {}),
      // Only splits that still fit the side's steps and time (a side last noted by older code may hold stale ones).
      ...(validSplits(side.splits, side.steps, side.ticks) ? { splits: [...side.splits] } : {}),
      ...(validPenalty(side.penalty_splits, side.penalty_ticks, side.steps, side.ticks) ? { penalty_ticks: side.penalty_ticks, penalty_splits: [...side.penalty_splits] } : {}),
      ...(own && duel.status === "running" ? { give_up: giveUpView(duel, side, index, viewer) } : {}) };
  };
  const ends = now === undefined ? null : endsAt(duel);
  const result = duel.result;
  const outcome = !result ? null : result.winner === null ? (result.reason === "draw" ? "draw" : "none") : result.winner === mine ? "won" : "lost";
  return {
    schema_version: 1, duel_id: duel.duel_id, kind: duel.kind, board: duel.board, status: duel.status, steps: duel.steps,
    created_ms: duel.created_ms, accepted_ms: duel.accepted_ms, updated_ms: duel.updated_ms, mine: mine as 0 | 1,
    sides: [sideView(duel.sides[0], 0), duel.sides[1] ? sideView(duel.sides[1], 1) : null], ghost: ghostView(duel.ghost, looks),
    result: result && outcome ? { outcome, reason: result.reason, margin_ticks: result.margin_ticks, decided_ms: result.decided_ms } : null,
    eligible: duel.eligible, ...(duel.public ? { public: publicView(duel) } : {}), ...(ends !== null ? { ends_in_ms: Math.max(0, ends - now!) } : {})
  };
}

/** The viewer's own side's Give up, by slot: never an id, so a stranger beside you stays one. */
function giveUpView(duel: Duel, side: Side, index: 0 | 1, viewer: string): NonNullable<SideView["give_up"]> {
  const ask = side.give_up, slot = ask ? side.members.indexOf(ask.by) : -1;
  return { mode: giveUpModeOf(duel, index, viewer), asked: slot < 0 ? null : slot, asked_at: slot < 0 ? null : ask!.at };
}

/** Two looks as a view serves them, each checked again on the way out ({} for the default or anything else). */
function pairShown(looks: readonly unknown[] | undefined): Look[] {
  return [servedLook(looks?.[0]), servedLook(looks?.[1])];
}
/** The ghost as a view serves it: its looks only while looks are on. */
function ghostView(ghost: Ghost | null, looks: boolean): Ghost | null {
  if (!ghost) return null;
  const { looks: kept, ...rest } = ghost;
  return looks ? { ...rest, looks: pairShown(kept) } : rest;
}
