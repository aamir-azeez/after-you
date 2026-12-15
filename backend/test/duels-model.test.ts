import { describe, expect, it } from "vitest";
import { accept, awaitsCheck, blankSide, claimRoom, deadlines, decide, decline, endsAt, forgetPlayer, giveUp, giveUpCounts, isOpen, keepPlaying, knownKey, leave, milestone, newFriendDuel, newsRecipients, newGhostRace, players, progress as progressWith, score, settle, sideOf, verdict, viewFor, waiveChecks, type Duel, type ProgressNote } from "../src/duels/model";
import { CHALLENGE_TTL_MS, GIVE_UP_WINDOW_MS, MAX_DUELS_PER_PAIR, MAX_GIVE_UPS, MAX_MEMBER_DUELS, MAX_PUBLIC_DUEL_MS, MAX_RECENT_DUELS, PUBLIC_OPEN_MS, PUBLIC_STALL_MS, RETRY_PENALTY_TICKS, ROOM_CLAIM_TAKEOVER_MS, STALL_MS, UNCLAIMED_DUEL_MS, UNCLAIMED_RACE_MS, UNCLAIMED_SINCE_MS } from "../src/duels/rules";
import { applyParty, blankParty, giveUpFreeAt, noteLook } from "../src/duels/party";
import { replaySplits, runProgress, stageProgress, validPenalty, validSplits } from "../src/duels/ticks";
import { stageShares } from "../src/leaderboards/run";
import { timelineShares } from "../src/v2/open-turns";
import { SEAT_ZERO_FIRST_MS } from "../src/duels/rules";
import { newPublicDuel, openSeats, publicWaitingSlot } from "../src/duels/public";
import { encodeBlob } from "../src/blob-codec";
import type { CheckpointV2 } from "../src/v2/protocol";
import { price } from "../src/pollen/earn";
import { duelPremium, validDuelLink } from "../src/duels/room-link";
import { validTurnFacts } from "../src/pollen/turn-facts";
import { isoWeek } from "../src/pollen/week";

// Synthetic ids only.
const [A1, A2, B1, B2, X] = ["a1".padEnd(22, "a"), "a2".padEnd(22, "a"), "b1".padEnd(22, "b"), "b2".padEnd(22, "b"), "xx".padEnd(22, "x")];
const CHAPTER = { level_id: "relay-isles", level_version: 3, definition_hash: "f".repeat(64) };
const T0 = 1_800_000_000_000;
/** Seats `players` in a public duel with open seats, as a rejoin once did (the queue now seats all four): `seat` for one player, else the first whole open pair. */
function claimSeats(duel: Duel, claim: { players: string[]; as: "alone" | "party"; seat: number | null; labels: (string | null)[]; avoid: string[]; known: string[] }, now: number) {
  const open = openSeats(duel), seat = claim.as === "party" ? [0, 2].find(first => open[first] && open[first + 1])! : claim.seat!;
  claim.players.forEach((player, index) => { duel.sides[(seat + index) >> 1]!.members[(seat + index) & 1] = player; duel.public!.seats[seat + index] = { label: claim.labels[index] ?? null }; });
  if (!openSeats(duel).some(Boolean)) duel.public!.full_once = true;
  duel.updated_ms = now;
  return { ok: true, value: { seat } };
}
/** A turn's note with duel run checks on (DUEL_RUN_CHECKS), as most of these cases are; "duel run checks off" below passes false. */
const progress = (duel: Duel, note: ProgressNote, now: number) => progressWith(duel, note, now, true);

function friend(now = T0): Duel {
  return newFriendDuel({ duel_id: "d".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, starter: A1,
    a: blankSide([A1, A2], "pa"), b: blankSide([B1, B2], "pb"), known: [knownKey(A1, B1)] }, now);
}
function ghost(ticks = 1000, now = T0, source: "board" | "developer" = "board"): Duel {
  return newGhostRace({ duel_id: "g".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, starter: A1, a: blankSide([A1, A2], "pa"),
    ghost: source === "board" ? { source, entry_id: "e".repeat(32), rank: 1, ticks, names: null } : { source, entry_id: null, rank: null, ticks, names: null } }, now);
}
function note(room: string, revision: number, ticks: number, complete = false, steps = complete ? 4 : 1, at = T0 + revision * 1000): ProgressNote {
  return { room_id: room, revision, steps, ticks, turn: complete ? null : A1, complete, at_ms: at, entry_id: complete ? room.padEnd(32, "0").slice(0, 32) : null };
}
function running(now = T0): Duel {
  const duel = friend(now);
  expect(accept(duel, B1, now + 1, true).ok).toBe(true);
  expect(claimRoom(duel, A1, { room_id: "ra", invite_code: "ia" }, now + 2).ok).toBe(true);
  expect(claimRoom(duel, B2, { room_id: "rb", invite_code: "ib" }, now + 3).ok).toBe(true);
  return duel;
}
function finishBoth(duel: Duel, a: number, b: number): void {
  progress(duel, note("ra", 9, a, true), T0 + 50_000);
  progress(duel, note("rb", 9, b, true), T0 + 60_000);
}

describe("duel state machine", () => {
  it("accepting twice answers the running duel and only the challenged pair may accept", () => {
    const duel = friend();
    expect(accept(duel, A2, T0 + 1, true)).toMatchObject({ ok: false, code: "duel_not_yours" });
    expect(accept(duel, X, T0 + 1, true)).toMatchObject({ ok: false, code: "duel_not_yours" });
    expect(accept(duel, B1, T0 + 1, true).ok).toBe(true);
    expect(duel.status).toBe("running");
    expect(accept(duel, B2, T0 + 5, true).ok).toBe(true);
    // The second accept changes nothing: the first one's time and account answer stay.
    expect(duel.accepted_ms).toBe(T0 + 1);
    expect(duel.eligible).toBe(true);
  });

  it("a challenge to a pair that dissolved closes, and stays closed", () => {
    const duel = friend();
    expect(accept(duel, B1, T0 + 1, false)).toMatchObject({ ok: false, code: "challenge_pair_gone" });
    expect(duel.status).toBe("pair_gone");
    expect(accept(duel, B2, T0 + 2, true)).toMatchObject({ ok: false, code: "challenge_pair_gone" });
  });

  it("Not now declines, the sender takes a challenge back, and both repeat safely", () => {
    const one = friend();
    expect(decline(one, B2, T0 + 1).ok).toBe(true);
    expect(one.status).toBe("declined");
    expect(decline(one, B1, T0 + 2).ok).toBe(true);
    expect(accept(one, B1, T0 + 3, true)).toMatchObject({ ok: false, code: "challenge_declined" });
    const two = friend();
    expect(decline(two, A2, T0 + 1).ok).toBe(true);
    expect(two.status).toBe("withdrawn");
    expect(decline(running(), B1, T0 + 9)).toMatchObject({ ok: false, code: "challenge_running" });
  });

  it("an unanswered challenge fades after its time, with no other effect", () => {
    const duel = friend();
    expect(settle(duel, T0 + CHALLENGE_TTL_MS - 1)).toBe(false);
    expect(settle(duel, T0 + CHALLENGE_TTL_MS)).toBe(true);
    expect(duel.status).toBe("expired");
    expect(accept(duel, B1, T0 + CHALLENGE_TTL_MS + 1, true)).toMatchObject({ ok: false, code: "challenge_expired" });
    expect(decline(duel, B1, T0 + CHALLENGE_TTL_MS + 1).ok).toBe(true);
  });

  it("the first member to open claims the side's room and the partner gets the same room", () => {
    const duel = friend();
    expect(claimRoom(duel, A1, { room_id: "ra", invite_code: "ia" }, T0)).toMatchObject({ ok: false, code: "duel_not_running" });
    accept(duel, B1, T0 + 1, true);
    expect(claimRoom(duel, A1, { room_id: "ra", invite_code: "ia" }, T0 + 2)).toMatchObject({ ok: true, value: { room_id: "ra", host: A1 } });
    // Both partners tapped at once: the second claim answers the first room.
    expect(claimRoom(duel, A2, { room_id: "ra2", invite_code: "ia2" }, T0 + 3)).toMatchObject({ ok: true, value: { room_id: "ra", host: A1 } });
    // A retried claim of the same room answers it again.
    expect(claimRoom(duel, A1, { room_id: "ra", invite_code: "ia" }, T0 + 4)).toMatchObject({ ok: true, value: { room_id: "ra" } });
    expect(claimRoom(duel, X, { room_id: "rx", invite_code: "ix" }, T0 + 4)).toMatchObject({ ok: false, code: "duel_not_yours" });
  });

  it("a room claim that never became a room passes to the partner after a while, never sooner", () => {
    const duel = friend();
    accept(duel, B1, T0, true);
    claimRoom(duel, A1, { room_id: "ra", invite_code: "ia" }, T0);
    expect(claimRoom(duel, A2, { room_id: "rb", invite_code: "ib" }, T0 + ROOM_CLAIM_TAKEOVER_MS - 1, true)).toMatchObject({ ok: true, value: { room_id: "ra" } });
    expect(claimRoom(duel, A2, { room_id: "rb", invite_code: "ib" }, T0 + ROOM_CLAIM_TAKEOVER_MS, false)).toMatchObject({ ok: true, value: { room_id: "ra" } });
    expect(claimRoom(duel, A2, { room_id: "rb", invite_code: "ib" }, T0 + ROOM_CLAIM_TAKEOVER_MS, true)).toMatchObject({ ok: true, value: { room_id: "rb", host: A2 } });
    // The claimer may take its own absent claim back too, with a new room.
    expect(claimRoom(duel, A2, { room_id: "rc", invite_code: "ic" }, T0 + 2 * ROOM_CLAIM_TAKEOVER_MS, true)).toMatchObject({ ok: true, value: { room_id: "rc", host: A2 } });
  });

  it("progress takes only newer revisions, so repeats and late notes never move a time back", () => {
    const duel = running();
    progress(duel, note("ra", 3, 400), T0 + 10);
    progress(duel, note("ra", 2, 999), T0 + 11);
    progress(duel, note("ra", 3, 999), T0 + 12);
    expect(duel.sides[0]).toMatchObject({ revision: 3, ticks: 400 });
    expect(progress(duel, note("rz", 4, 1), T0 + 13)).toMatchObject({ ok: false, code: "duel_room_unknown" });
  });

  it("both pairs finishing at once waits for both checks, then the faster run wins", () => {
    const duel = running();
    finishBoth(duel, 3000, 3100);
    expect(duel.status).toBe("running");
    expect(duel.sides.map(side => side!.check)).toEqual(["waiting", "waiting"]);
    // A finished side ignores later notes, even a redo with a better time.
    progress(duel, note("ra", 12, 10, true), T0 + 70_000);
    expect(duel.sides[0].ticks).toBe(3000);
    expect(verdict(duel, duel.sides[1]!.entry_id!, "passed", T0 + 80_000)).toBe(true);
    expect(duel.status).toBe("running");
    expect(verdict(duel, duel.sides[0].entry_id!, "passed", T0 + 90_000)).toBe(true);
    expect(duel.status).toBe("decided");
    expect(duel.result).toMatchObject({ winner: 0, reason: "faster", margin_ticks: 100 });
    // A repeated verdict is ignored.
    expect(verdict(duel, duel.sides[0].entry_id!, "failed", T0 + 91_000)).toBe(false);
    expect(viewFor(duel, A2)!.result!.outcome).toBe("won");
    expect(viewFor(duel, B1)!.result!.outcome).toBe("lost");
  });

  it("equal ticks is a draw, whoever finished first", () => {
    const duel = running();
    finishBoth(duel, 3000, 3000);
    verdict(duel, duel.sides[0].entry_id!, "passed", T0 + 1);
    verdict(duel, duel.sides[1]!.entry_id!, "passed", T0 + 2);
    expect(duel.status).toBe("decided");
    expect(duel.result).toMatchObject({ winner: null, reason: "draw", margin_ticks: 0 });
    expect(viewFor(duel, A1)!.result!.outcome).toBe("draw");
  });

  it("a run that fails the check loses, and one the job could not judge ends the duel unfinished", () => {
    const failed = running();
    finishBoth(failed, 3000, 3100);
    verdict(failed, failed.sides[0].entry_id!, "failed", T0 + 1);
    verdict(failed, failed.sides[1]!.entry_id!, "passed", T0 + 2);
    expect(failed.result).toMatchObject({ winner: 1, reason: "failed_check" });
    const unjudged = running();
    finishBoth(unjudged, 3000, 3100);
    verdict(unjudged, unjudged.sides[0].entry_id!, "passed", T0 + 1);
    verdict(unjudged, unjudged.sides[1]!.entry_id!, "error", T0 + 2);
    expect(unjudged.status).toBe("unfinished");
    expect(unjudged.result).toMatchObject({ winner: null, reason: "unchecked" });
  });

  it("give up ends a duel only once both pips agree, and the other pair wins at once", () => {
    const duel = running();
    progress(duel, note("ra", 3, 500), T0 + 10);
    expect(giveUp(duel, B2, T0 + 20, null).ok).toBe(true);
    expect(duel.status).toBe("running");
    expect(duel.sides[1]!.give_up).toEqual({ by: B2, at: T0 + 20 });
    // Asking again keeps the first ask; the other pair has no ask to answer.
    expect(giveUp(duel, B2, T0 + 21, null).ok).toBe(true);
    expect(duel.sides[1]!.give_up!.at).toBe(T0 + 20);
    expect(giveUp(duel, A1, T0 + 22, T0 + 20)).toMatchObject({ ok: false, code: "give_up_taken_back" });
    expect(duel.sides[0].give_up).toBeUndefined();
    // The other pip agrees: over now, before the winners finish, with no time to compare.
    expect(giveUp(duel, B1, T0 + 30, T0 + 20).ok).toBe(true);
    expect(duel.status).toBe("decided");
    expect(duel.result).toMatchObject({ winner: 0, reason: "left", decided_ms: T0 + 30, margin_ticks: null });
    expect(duel.sides[1]).toMatchObject({ left: true, gave_up: true, turn: null });
    expect(duel.sides[1]!.give_up).toBeUndefined();
    expect(viewFor(duel, B1)!.result).toMatchObject({ outcome: "lost", reason: "left" });
    // Again, or after the end, changes nothing.
    expect(giveUp(duel, B1, T0 + 50, null).ok).toBe(true);
    expect(leave(duel, A1, T0 + 51).ok).toBe(true);
    expect(duel.result!.winner).toBe(0);
  });

  it("an old phone's leave on a running duel is the ask, a second leave agrees, and both asking at once agree", () => {
    const duel = running();
    expect(leave(duel, B1, T0 + 1).ok).toBe(true);
    expect(duel.status).toBe("running");
    expect(duel.sides[1]).toMatchObject({ left: false, give_up: { by: B1, at: T0 + 1 } });
    // One pip alone never ends the side: its room still counts.
    expect(progress(duel, note("rb", 2, 100), T0 + 2).ok).toBe(true);
    expect(duel.sides[1]!.steps).toBe(1);
    expect(leave(duel, B2, T0 + 3).ok).toBe(true);
    expect(duel.result).toMatchObject({ winner: 0, reason: "left" });
    // A side that gave up changes nothing more, even if its room plays on.
    progress(duel, note("rb", 9, 100, true), T0 + 4);
    expect(duel.sides[1]).toMatchObject({ left: true, finished_ms: null, steps: 1 });
    const both = running();
    expect(giveUp(both, A1, T0 + 1, null).ok).toBe(true);
    expect(giveUp(both, A2, T0 + 2, null).ok).toBe(true);
    expect(both.result).toMatchObject({ winner: 1, reason: "left" });
  });

  it("keep playing takes back only the ask it names, and a pair that finished has no give up", () => {
    const duel = running();
    expect(giveUp(duel, A1, T0 + 5, null).ok).toBe(true);
    // A stale tap naming an older ask leaves this one.
    expect(keepPlaying(duel, A2, T0 + 6, T0 + 4).ok).toBe(true);
    expect(duel.sides[0].give_up).toEqual({ by: A1, at: T0 + 5 });
    expect(keepPlaying(duel, A2, T0 + 7, T0 + 5).ok).toBe(true);
    expect(duel.sides[0].give_up).toBeUndefined();
    // An agree that comes after the ask went never asks in its place.
    expect(giveUp(duel, A2, T0 + 8, T0 + 5)).toMatchObject({ ok: false, code: "give_up_taken_back" });
    expect(duel.sides[0].give_up).toBeUndefined();
    expect(giveUp(duel, A1, T0 + 9, null).ok).toBe(true);
    expect(keepPlaying(duel, A1, T0 + 10, T0 + 9).ok).toBe(true);
    expect(duel.sides[0].give_up).toBeUndefined();
    // Finishing clears an ask, and then there is no give up.
    expect(giveUp(duel, A1, T0 + 11, null).ok).toBe(true);
    progress(duel, note("ra", 9, 2000, true), T0 + 30);
    expect(duel.sides[0].give_up).toBeUndefined();
    expect(giveUp(duel, A2, T0 + 31, null)).toMatchObject({ ok: false, code: "duel_finished_for_you" });
    expect(leave(duel, A1, T0 + 31)).toMatchObject({ ok: false, code: "duel_finished_for_you" });
    expect(viewFor(duel, A1)!.sides[0].give_up).toEqual({ mode: "none", asked: null, asked_at: null });
  });

  it("forget an ask with the duel's end and with an erased asker's id", () => {
    const erased = running();
    expect(giveUp(erased, A2, T0 + 5, null).ok).toBe(true);
    expect(forgetPlayer(erased, A2, T0 + 6)).toBe(true);
    expect(erased.status).toBe("unfinished");
    expect(JSON.stringify(erased)).not.toContain(A2);
    const stalled = running();
    giveUp(stalled, B1, T0 + 5, null);
    expect(settle(stalled, T0 + 5 + STALL_MS)).toBe(true);
    expect(stalled.sides[1]!.give_up).toBeUndefined();
  });

  it("let a public seat beside an ask agree even before entering its room, ending the duel for both seats", () => {
    const duel = newPublicDuel({ duel_id: "p".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, players: [A1], labels: [null], known: [] }, T0);
    claimSeats(duel, { players: [A2], as: "alone", seat: 1, labels: [null], avoid: [], known: [] }, T0 + 1);
    claimSeats(duel, { players: [B1, B2], as: "party", seat: null, labels: [null, null], avoid: [], known: [] }, T0 + 2);
    duel.public!.seats[0].entered = true;
    // Alone in their seat, A2 would give it back; A1 asks first, so A2's Give up agrees.
    expect(viewFor(duel, A2)!.sides[0].give_up!.mode).toBe("leave");
    expect(giveUpCounts(duel, 0, A2)).toBe(false);
    expect(giveUp(duel, A1, T0 + 3, null).ok).toBe(true);
    expect(viewFor(duel, A2)!.sides[0].give_up).toEqual({ mode: "leave", asked: 0, asked_at: T0 + 3 });
    expect(giveUpCounts(duel, 0, A2)).toBe(true);
    expect(giveUp(duel, A2, T0 + 4, T0 + 3).ok).toBe(true);
    expect([duel.status, duel.result!.winner, duel.result!.reason, duel.public!.forfeit, duel.sides[0].members]).toEqual(["decided", 1, "left", [0, 1], [A1, A2]]);
  });

  it("serves the ask to its own side only, by slot", () => {
    const duel = running();
    expect(viewFor(duel, A1)!.sides[0].give_up).toEqual({ mode: "ask", asked: null, asked_at: null });
    giveUp(duel, A2, T0 + 5, null);
    expect(viewFor(duel, A1)!.sides[0].give_up).toEqual({ mode: "ask", asked: 1, asked_at: T0 + 5 });
    expect(viewFor(duel, B1)!.sides[1]!.give_up).toEqual({ mode: "ask", asked: null, asked_at: null });
    expect(viewFor(duel, B1)!.sides[0].give_up).toBeUndefined();
    // A challenge or a duel that is over has none.
    expect(viewFor(friend(), A1)!.sides[0].give_up).toBeUndefined();
  });

  it("leaving before an answer is a decline or a withdrawal", () => {
    const duel = friend();
    expect(leave(duel, B1, T0 + 1).ok).toBe(true);
    expect(duel.status).toBe("declined");
  });

  it("a stall ends the duel unfinished even when one pair finished", () => {
    const duel = running();
    progress(duel, note("ra", 9, 2000, true), T0 + 30);
    verdict(duel, duel.sides[0].entry_id!, "passed", T0 + 40);
    // The last turn was the finish, noted at its own time.
    expect(settle(duel, T0 + 9000 + STALL_MS - 1)).toBe(false);
    expect(settle(duel, T0 + 9000 + STALL_MS)).toBe(true);
    expect(duel.status).toBe("unfinished");
    expect(duel.result!.reason).toBe("stalled");
    expect(progress(duel, note("rb", 20, 10, true), T0 + STALL_MS * 2).ok).toBe(true);
    expect(duel.sides[1]!.finished_ms).toBeNull();
  });

  it("a ghost race nobody opened ends unfinished after UNCLAIMED_RACE_MS; one with a room keeps to STALL_MS", () => {
    const idle = ghost();
    expect(settle(idle, T0 + UNCLAIMED_RACE_MS - 1)).toBe(false);
    expect(settle(idle, T0 + UNCLAIMED_RACE_MS)).toBe(true);
    expect(idle).toMatchObject({ status: "unfinished", result: { winner: null, reason: "stalled" } });
    expect(claimRoom(idle, A1, { room_id: "ra", invite_code: "ia" }, T0 + UNCLAIMED_RACE_MS + 1)).toMatchObject({ ok: false, code: "duel_not_running" });
    const opened = ghost();
    expect(claimRoom(opened, A2, { room_id: "ra", invite_code: "ia" }, T0 + UNCLAIMED_RACE_MS - 1).ok).toBe(true);
    expect(settle(opened, T0 + STALL_MS - 1)).toBe(false);
    expect(opened.status).toBe("running");
  });

  it("an accepted friend duel neither pair opened ends after UNCLAIMED_DUEL_MS from the accept; one claim keeps it to STALL_MS", () => {
    const idle = friend();
    const acceptAt = T0 + 5 * 86_400_000;
    expect(accept(idle, B1, acceptAt, true).ok).toBe(true);
    expect(settle(idle, acceptAt + UNCLAIMED_DUEL_MS - 1)).toBe(false);
    expect(settle(idle, acceptAt + UNCLAIMED_DUEL_MS)).toBe(true);
    expect(idle).toMatchObject({ status: "unfinished", result: { reason: "stalled" } });
    const half = friend();
    expect(accept(half, B1, acceptAt, true).ok).toBe(true);
    expect(claimRoom(half, B2, { room_id: "rb", invite_code: "ib" }, acceptAt + 60_000).ok).toBe(true);
    expect(settle(half, acceptAt + UNCLAIMED_DUEL_MS * 3)).toBe(false);
    expect(half.status).toBe("running");
    // The stored duel keeps its shape: the same keys before and after an expiry.
    expect(Object.keys(idle).sort()).toEqual(Object.keys(friend()).sort());
  });

  it("counts no-room time only from UNCLAIMED_SINCE_MS, so duels held while duels were off do not end at the flip", () => {
    const early = UNCLAIMED_SINCE_MS - 20 * 86_400_000;
    const race = ghost(1000, early);
    expect(settle(race, UNCLAIMED_SINCE_MS + UNCLAIMED_RACE_MS - 1)).toBe(false);
    expect(settle(race, UNCLAIMED_SINCE_MS + UNCLAIMED_RACE_MS)).toBe(true);
    const duel = friend(early);
    expect(accept(duel, B1, early + 1, true).ok).toBe(true);
    expect(settle(duel, UNCLAIMED_SINCE_MS + UNCLAIMED_DUEL_MS - 1)).toBe(false);
    expect(settle(duel, UNCLAIMED_SINCE_MS + UNCLAIMED_DUEL_MS)).toBe(true);
  });

  it("a full pointer list drops pointers to settled duels before open ones", () => {
    const state = blankParty();
    const refs = Array.from({ length: MAX_MEMBER_DUELS }, (_, index) => ({ duel_id: "d" + index, board: "relay-isles@3", at: T0 + index }));
    expect(applyParty(state, A1, { kind: "add_duels", refs }, T0).ok).toBe(true);
    applyParty(state, A1, { kind: "add_duels", refs: [{ duel_id: "new", board: "relay-isles@3", at: T0 + 99 }], final: ["d5", "d9"] }, T0);
    expect(state.duels.map(ref => ref.duel_id)).toEqual([...refs.map(ref => ref.duel_id).filter(id => id !== "d5"), "new"]);
    // Without a known settled one, the oldest goes, as before.
    applyParty(state, A1, { kind: "add_duels", refs: [{ duel_id: "newer", board: "relay-isles@3", at: T0 + 100 }] }, T0);
    expect(state.duels[0].duel_id).toBe("d1");
    expect(state.duels).toHaveLength(MAX_MEMBER_DUELS);
  });

  it("a race against a board run is decided the moment the pair finishes, with no check", () => {
    const won = ghost(3000);
    claimRoom(won, A2, { room_id: "rg", invite_code: "ig" }, T0);
    progress(won, note("rg", 5, 2999, true), T0 + 10);
    expect(won.status).toBe("decided");
    expect(won.sides[0].check).toBe("none");
    expect(viewFor(won, A1)!.result).toMatchObject({ outcome: "won", margin_ticks: 1 });
    const lost = ghost(3000);
    claimRoom(lost, A1, { room_id: "rg", invite_code: "ig" }, T0);
    progress(lost, note("rg", 5, 3001, true), T0 + 10);
    expect(viewFor(lost, A2)!.result!.outcome).toBe("lost");
    expect(score(lost, 1)).toBe(3000);
    const tied = ghost(3000);
    claimRoom(tied, A1, { room_id: "rg", invite_code: "ig" }, T0);
    progress(tied, note("rg", 5, 3000, true), T0 + 10);
    expect(viewFor(tied, A2)!.result!.outcome).toBe("draw");
    const left = ghost();
    leave(left, A1, T0 + 1);
    expect(left.status).toBe("running");
    expect(giveUp(left, A2, T0 + 2, T0 + 1).ok).toBe(true);
    // A race given up ends with no result.
    expect(left.status).toBe("unfinished");
    expect(left.result).toMatchObject({ winner: null, reason: "left" });
    expect(viewFor(left, A1)!.result!.outcome).toBe("none");
    expect(decide(left, T0 + 3)).toBe(false);
  });

  it("a run faster than Our run waits for the check, which decides it; a slower one is decided at once", () => {
    const finished = (check?: "passed" | "failed" | "error", ticks = 2999) => {
      const race = ghost(3000, T0, "developer");
      claimRoom(race, A2, { room_id: "rg", invite_code: "ig" }, T0);
      progress(race, note("rg", 5, ticks, true), T0 + 10);
      if (check) expect(verdict(race, race.sides[0].entry_id!, check, T0 + 20)).toBe(true);
      return race;
    };
    const waiting = finished();
    expect(waiting).toMatchObject({ status: "running", result: null });
    expect(waiting.sides[0].check).toBe("waiting");
    expect(settle(waiting, T0 + 30)).toBe(false);
    const passed = finished("passed");
    expect(viewFor(passed, A1)!.result).toMatchObject({ outcome: "won", reason: "faster", margin_ticks: 1 });
    expect(verdict(passed, passed.sides[0].entry_id!, "failed", T0 + 40)).toBe(false);
    // A run that fails the check, or one the job could not judge, ends the race with no result.
    expect(viewFor(finished("failed"), A1)!.result).toMatchObject({ outcome: "none", reason: "failed_check" });
    expect(viewFor(finished("error"), A1)!.result).toMatchObject({ outcome: "none", reason: "unchecked" });
    for (const ticks of [3000, 3001]) {
      const slow = finished(undefined, ticks);
      expect(slow.sides[0].check).toBe("none");
      expect(slow.status).toBe("decided");
    }
    // Only Our run and friend duels ask for the check, and only while duel run checks are on.
    expect(awaitsCheck(ghost(3000), 1, true)).toBe(false);
    expect(awaitsCheck(ghost(3000, T0, "developer"), 3000, true)).toBe(false);
    expect(awaitsCheck(friend(), 999_999, true)).toBe(true);
    expect(awaitsCheck(ghost(3000, T0, "developer"), 1, false)).toBe(false);
    expect(awaitsCheck(friend(), 999_999, false)).toBe(false);
  });


  it("only the pair and checked friends see ids, and only your own side carries the room", () => {
    const duel = running();
    const forA1 = viewFor(duel, A1)!, forA2 = viewFor(duel, A2)!, forB1 = viewFor(duel, B1)!;
    expect(forA1.sides[0].members).toEqual([A1, A2]);
    expect(forA1.sides[1]!.members).toEqual([B1, null]);
    expect(forA2.sides[1]!.members).toEqual([null, null]);
    expect(forB1.sides[0].members).toEqual([A1, null]);
    expect(forA1.sides[0].room_id).toBe("ra");
    expect(forA1.sides[1]!.room_id).toBeUndefined();
    expect(forB1.mine).toBe(1);
    expect(viewFor(duel, X)).toBeNull();
  });

  it("erasing a player removes their id everywhere and ends an open duel unfinished", () => {
    const duel = running();
    expect(forgetPlayer(duel, B2, T0 + 5)).toBe(true);
    expect(players(duel)).not.toContain(B2);
    expect(duel.status).toBe("unfinished");
    expect(duel.result!.reason).toBe("erased");
    expect(forgetPlayer(friend(), X, T0)).toBe(false);
    const fresh = friend();
    forgetPlayer(fresh, A1, T0 + 1);
    expect(fresh.status).toBe("withdrawn");
    expect(fresh.starter).toBeNull();
    expect(fresh.known).toEqual([]);
  });

  it("open and side helpers", () => {
    const duel = friend();
    expect(isOpen(duel)).toBe(true);
    expect(sideOf(duel, B2)).toBe(1);
    expect(sideOf(duel, X)).toBe(-1);
    decline(duel, B1, T0);
    expect(isOpen(duel)).toBe(false);
  });
});

describe("duel splits", () => {
  it("keep each side's time after every step from its newest note, and drop splits that do not fit the note", () => {
    const duel = running();
    progress(duel, { ...note("ra", 2, 30, false, 1), splits: [30] }, T0 + 10_000);
    expect(duel.sides[0].splits).toEqual([30]);
    progress(duel, { ...note("ra", 3, 75, false, 2), splits: [30, 75] }, T0 + 11_000);
    expect(duel.sides[0].splits).toEqual([30, 75]);
    // An older note changes nothing; a note whose splits do not end at its time, or one with none (an older Worker), leaves none.
    progress(duel, { ...note("ra", 1, 30, false, 1), splits: [30] }, T0 + 12_000);
    expect(duel.sides[0].splits).toEqual([30, 75]);
    progress(duel, { ...note("ra", 4, 99, false, 3), splits: [30, 75, 98] }, T0 + 13_000);
    expect(duel.sides[0]).not.toHaveProperty("splits");
    progress(duel, { ...note("ra", 5, 120, false, 3), splits: [30, 75, 120] }, T0 + 14_000);
    expect(duel.sides[0].splits).toEqual([30, 75, 120]);
    progress(duel, note("ra", 6, 130, false, 3), T0 + 15_000);
    expect(duel.sides[0]).not.toHaveProperty("splits");
  });

  it("serve none that no longer fit the side's steps and time", () => {
    const duel = running();
    progress(duel, { ...note("ra", 2, 30, false, 1), splits: [30] }, T0 + 10_000);
    Object.assign(duel.sides[0], { steps: 2, ticks: 75 });
    expect(viewFor(duel, A1)!.sides[0]).not.toHaveProperty("splits");
  });

  it("serve a side's splits to both pairs and a ghost's with the race, and none where none were kept", () => {
    const duel = running();
    progress(duel, { ...note("ra", 2, 30, false, 1), splits: [30] }, T0 + 10_000);
    for (const viewer of [A1, B1]) {
      const view = viewFor(duel, viewer)!;
      expect(view.sides[0].splits).toEqual([30]);
      expect(view.sides[1]).not.toHaveProperty("splits");
    }
    const race = ghost(1000);
    race.ghost!.splits = [100, 400, 700, 1000];
    expect(viewFor(race, A1)!.ghost?.splits).toEqual([100, 400, 700, 1000]);
    expect(viewFor(ghost(1000), A1)!.ghost).not.toHaveProperty("splits");
  });
});

describe("public waiting seat", () => {
  const post = (players: string[]) => newPublicDuel({ duel_id: "p".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, players, labels: players.map(() => null), known: [] }, T0);
  /** `host` opens their side's room and plays its first turn before anyone else is in it: the room names no turn. */
  const firstTurn = (duel: Duel, host: string, room: string, at = T0 + 10) => {
    expect(claimRoom(duel, host, { room_id: room, invite_code: "i" + room }, at).ok).toBe(true);
    expect(progress(duel, { room_id: room, revision: 2, steps: 1, ticks: 30, turn: null, complete: false, at_ms: at + 1, entry_id: null, splits: [30] }, at + 1).ok).toBe(true);
  };
  const lone = (seat: number, player: string) => ({ players: [player], as: "alone" as const, seat, labels: [null], avoid: [], known: [] });

  it("point at the seat beside the room's host, in either slot and on either side, never storing or entering it", () => {
    const duel = post([A1]);
    firstTurn(duel, A1, "r0");
    expect([publicWaitingSlot(duel, duel.sides[0]), viewFor(duel, A1)!.sides[0].turn, duel.sides[0].turn, duel.public!.seats[1].entered]).toEqual([1, 1, null, undefined]);
    // A joiner on side 1 takes seat 3 (slot 1), opens that side's room and plays first: side 1 waits on slot 0.
    expect(claimSeats(duel, lone(3, B2), T0 + 20)).toMatchObject({ ok: true, value: { seat: 3 } });
    firstTurn(duel, B2, "r1", T0 + 30);
    expect([viewFor(duel, A1)!.sides[1]!.turn, viewFor(duel, B2)!.sides[1]!.turn, duel.public!.seats[2].entered]).toEqual([0, 0, undefined]);
    // A party that posted together, the partner hosting: the poster plays next, named to both.
    const party = post([A1, A2]);
    firstTurn(party, A2, "r2");
    expect([viewFor(party, A1)!.sides[0].turn, viewFor(party, A2)!.sides[0].turn, party.public!.seats[0].entered]).toEqual([0, 0, undefined]);
  });

  it("point nowhere before a first turn, once the room names a turn, for a finished, left or hostless side, after the end, or in a friend duel", () => {
    const fresh = post([A1, A2]);
    expect(claimRoom(fresh, A1, { room_id: "r0", invite_code: "i0" }, T0 + 10).ok).toBe(true);
    expect(publicWaitingSlot(fresh, fresh.sides[0])).toBe(-1);
    const named = post([A1, A2]);
    firstTurn(named, A1, "r0");
    expect(progress(named, { room_id: "r0", revision: 3, steps: 2, ticks: 60, turn: A1, complete: false, at_ms: T0 + 40, entry_id: null }, T0 + 40).ok).toBe(true);
    expect([publicWaitingSlot(named, named.sides[0]), viewFor(named, A2)!.sides[0].turn]).toEqual([-1, 0]);
    for (const change of [(duel: Duel) => { duel.sides[0].finished_ms = T0 + 50; }, (duel: Duel) => { duel.sides[0].left = true; }, (duel: Duel) => { duel.sides[0].room!.host = null; },
      (duel: Duel) => { duel.status = "unfinished"; }]) {
      const duel = post([A1, A2]);
      firstTurn(duel, A1, "r0");
      change(duel);
      expect(publicWaitingSlot(duel, duel.sides[0])).toBe(-1);
    }
    const duel = running();
    progress(duel, { ...note("ra", 2, 30, false, 1), turn: null }, T0 + 10_000);
    expect([publicWaitingSlot(duel, duel.sides[0]), viewFor(duel, A2)!.sides[0].turn]).toEqual([-1, null]);
  });
});

describe("a public duel side's room", () => {
  const make = () => newPublicDuel({ duel_id: "p".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, players: [A1, A2, B1, B2], labels: [null, null, null, null], known: [] }, T0);
  it("shows seat 1 their teammate's turn while seat 0 has no room, until seat 0 opens or the window ends", () => {
    const duel = make(), turnOf = (viewer: string, side: 0 | 1, at: number) => viewFor(duel, viewer, false, at)!.sides[side]!.turn;
    // Both of the side's players read seat 0's turn; the other side reads its own seat 0 the same way.
    expect([turnOf(A1, 0, T0 + 5), turnOf(A2, 0, T0 + 5), turnOf(B1, 1, T0 + 5)]).toEqual([0, 0, 0]);
    expect(claimRoom(duel, A1, { room_id: "r1", invite_code: "i1" }, T0 + 6).ok).toBe(true);
    expect([turnOf(A1, 0, T0 + 7), turnOf(A2, 0, T0 + 7), turnOf(B2, 1, T0 + 7)]).toEqual([null, null, 0]);
    expect(turnOf(B1, 1, T0 + SEAT_ZERO_FIRST_MS)).toBeNull();
  });
  it("is made by seat 0 first: seat 1 waits, then joins its room, and is let through when seat 0 never comes", () => {
    const duel = make();
    expect(claimRoom(duel, A2, { room_id: "r2", invite_code: "i2" }, T0 + 1)).toMatchObject({ ok: false, code: "duel_host_first" });
    expect(duel.sides[0]!.room).toBeNull();
    // Seat 0 opens: its room is the side's, and seat 1 then gets it to join.
    expect(claimRoom(duel, A1, { room_id: "r1", invite_code: "i1" }, T0 + 2)).toMatchObject({ ok: true, value: { room_id: "r1", host: A1 } });
    expect(claimRoom(duel, A2, { room_id: "r2", invite_code: "i2" }, T0 + 3)).toMatchObject({ ok: true, value: { room_id: "r1", host: A1 } });
    // The other side is its own: seat 1 there waits too, and nobody is held forever when seat 0 stays away.
    expect(claimRoom(duel, B2, { room_id: "rb2", invite_code: "ib2" }, T0 + 4)).toMatchObject({ ok: false, code: "duel_host_first" });
    expect(claimRoom(duel, B2, { room_id: "rb2", invite_code: "ib2" }, T0 + SEAT_ZERO_FIRST_MS)).toMatchObject({ ok: true, value: { room_id: "rb2", host: B2 } });
  });
});

describe("duel time", () => {
  const stages = 2;
  // A run as a phone posts it: each stage's checkpoint nests that stage's turns (leaderboards/run.ts walkRun). The first
  // stage's turns are from before open turns (no hand-off tick: each counts whole); the second's are open turns, three
  // overlapping on one timeline, timed by the board's rule (v2/open-turns.ts timelineShares).
  const turn = (duration_ticks: number, catch_assistance = false) => ({ duration_ticks, catch_assistance, simulation_version: 20 });
  const open = (duration_ticks: number, handoff_tick: number, catch_assistance = false) => ({ ...turn(duration_ticks, catch_assistance), handoff_tick });
  const link = (stage_index: number, turns: object[], checkpoint: unknown) => ({ stage_index, proof: { checkpoint, turns } }) as unknown as CheckpointV2;
  const [first, second] = [130, 466];
  const lengths = [119, 425, 300];
  const openStage = timelineShares(lengths).reduce((sum, share) => sum + share, 0);
  const start = { stage_index: 0 } as unknown as CheckpointV2;
  const middle = link(1, [turn(first), turn(second)], start), final = link(2, lengths.map((length, at) => open(length, at === 0 ? 0 : 60)), middle);
  const assisted = link(2, lengths.map((length, at) => open(length, at === 0 ? 0 : 60, at === 1)), middle);

  it("counts finished stages: each stage's time once, however many turns it took", () => {
    expect(openStage).toBe(stageShares(lengths.map((length, at) => open(length, at === 0 ? 0 : 60))).reduce((sum, share) => sum + share, 0));
    expect(runProgress(final, stages)).toEqual({ steps: 2, ticks: first + second + openStage, complete: true, splits: [first + second, first + second + openStage], penalty: 0, penalty_splits: [0, 0] });
    expect(runProgress(middle, stages)).toEqual({ steps: 1, ticks: first + second, complete: false, splits: [first + second], penalty: 0, penalty_splits: [0] });
    expect(runProgress(start, stages)).toEqual({ steps: 0, ticks: 0, complete: false, splits: [], penalty: 0, penalty_splits: [] });
    // The same numbers from stage times an open turns room works out itself (v2/room.ts duelProgress).
    expect(stageProgress([first + second, openStage], stages)).toEqual(runProgress(final, stages));
    expect(stageProgress([first + second, 0], stages)).toBeNull();
    expect(stageProgress([1, 2, 3], stages)).toBeNull();
  });

  it("adds a second for each retry and each extra turn, inside the splits and the time, for either pair", () => {
    const second_ticks = RETRY_PENALTY_TICKS;
    expect(second_ticks).toBe(30);
    // Stage 1: two retries and one extra turn; stage 2: nothing.
    expect(stageProgress([100, 200], stages, [3, 0])).toEqual({ steps: 2, ticks: 390, complete: true, splits: [190, 390], penalty: 90, penalty_splits: [90, 90] });
    // A stage with no entry has none; no extras at all is the time as before.
    expect(stageProgress([100, 200], stages, [1])).toEqual({ steps: 2, ticks: 330, complete: true, splits: [130, 330], penalty: 30, penalty_splits: [30, 30] });
    expect(stageProgress([100, 200], stages)).toEqual({ steps: 2, ticks: 300, complete: true, splits: [100, 300], penalty: 0, penalty_splits: [0, 0] });
    // Two pairs with the same raw run: the one that retried is slower by exactly its seconds, so it loses the race.
    const clean = stageProgress([100, 200], stages, [1, 1])!, retried = stageProgress([100, 200], stages, [1, 3])!;
    expect(retried.ticks - clean.ticks).toBe(2 * RETRY_PENALTY_TICKS);
    // A stage in play is not counted yet, and a bad extra count is no run.
    expect(stageProgress([100], stages, [2])).toEqual({ steps: 1, ticks: 160, complete: false, splits: [160], penalty: 60, penalty_splits: [60] });
    for (const bad of [[-1], [0.5], [0, 0, 1]]) expect(stageProgress([100, 200], stages, bad)).toBeNull();
    // The side keeps the part the penalty is, the replay check's time is the rest, and a note that cannot be right is dropped.
    const duel = running();
    progress(duel, { ...note("ra", 2, 390, false, 2), splits: [190, 390], penalty_ticks: 90, penalty_splits: [60, 90] }, T0 + 10_000);
    expect(duel.sides[0].penalty_ticks).toBe(90);
    expect(viewFor(duel, A1)!.sides[0]).toMatchObject({ ticks: 390, penalty_ticks: 90, penalty_splits: [60, 90] });
    expect(validPenalty([60, 90], 90, 2, 390)).toBe(true);
    for (const [splits, total, steps, ticks] of [[[60, 90], 400, 2, 390], [[60, 90], 90, 3, 390], [[90, 60], 60, 2, 390], [[60, 90], 90, 2, 90], [[0, 0], 0, 2, 390], "60,90"] as unknown as [unknown, unknown, number, number][]) expect(validPenalty(splits, total, steps, ticks)).toBe(false);
    progress(duel, { ...note("ra", 3, 400, false, 2), penalty_ticks: 400, penalty_splits: [200, 400] }, T0 + 11_000);
    expect(duel.sides[0].penalty_ticks).toBeUndefined();
    expect(viewFor(duel, A1)!.sides[0].penalty_ticks).toBeUndefined();
  });

  it("checks splits as one rising whole total per step that ends at the time", () => {
    expect(validSplits([10, 25, 40], 3, 40)).toBe(true);
    expect(validSplits([], 0, 0)).toBe(true);
    for (const bad of [[10, 25], [10, 25, 39], [10, 10, 40], [0, 25, 40], [10.5, 25, 40], "10,25,40", null]) expect(validSplits(bad, 3, 40)).toBe(false);
  });

  it("reads a kept replay's splits only for the ghost's own whole run", async () => {
    const run = final, bytes = new TextEncoder().encode(JSON.stringify(run)), body = await encodeBlob(bytes);
    const splits = runProgress(run, stages)!.splits;
    expect(await replaySplits(body, bytes.byteLength, stages, splits[1])).toEqual(splits);
    expect(await replaySplits(body, bytes.byteLength, stages, splits[1] + 1)).toBeNull();
    expect(await replaySplits(body, bytes.byteLength, 3, splits[1])).toBeNull();
    expect(await replaySplits(body, bytes.byteLength + 1, stages, splits[1])).toBeNull();
    const assistedBytes = new TextEncoder().encode(JSON.stringify(assisted));
    expect(await replaySplits(await encodeBlob(assistedBytes), assistedBytes.byteLength, stages, splits[1])).toBeNull();
  });

  it("reads no duel time from a run with an assisted turn, as the board refuses it too", () => {
    expect(runProgress(assisted, stages)).toBeNull();
  });

  it("refuses a broken chain", () => {
    const broken = structuredClone(final) as CheckpointV2 & { proof?: unknown };
    delete broken.proof;
    expect(runProgress(broken, stages)).toBeNull();
    expect(runProgress({ ...final, stage_index: 9 }, stages)).toBeNull();
  });
});

describe("duel pay", () => {
  it("pays the premium in a friend duel's room until its run first finishes, never in a ghost race", () => {
    const link = { schema_version: 1 as const, duel_id: "d".repeat(32), board: "relay-isles@3", kind: "friend" as const, side: 0 as const, members: [A1, A2] };
    expect(duelPremium(link)).toBe(true);
    expect(duelPremium({ ...link, done: true })).toBe(false);
    expect(duelPremium({ ...link, kind: "ghost" })).toBe(false);
    expect(duelPremium(null)).toBe(false);
    expect(validDuelLink({ ...link, done: true })).toBe(true);
    expect(validDuelLink({ ...link, done: false })).toBe(false);
  });
  // POLLEN-RULES.md's worked example: a short-chapter bank turn of base 89 with a first try (111).
  const facts = { level_id: "first-steps", stage_id: "s1", role: "a" as const, ticks: 10, tries: 1, premium: false, hard: false, host: true, subscriber: false };
  it("adds half again on base and bonuses, worked out with the room boost and rounded once", () => {
    expect(price({ facts: { ...facts, boost_percent: 0, duel: true }, bank: true, tail_index: 0, bloom: 1 })).toMatchObject({ amount: 111, boost: 0, duel: 56, duel_percent: 50, total: 167 });
    expect(price({ facts: { ...facts, boost_percent: 10, duel: true }, bank: true, tail_index: 0, bloom: 1 })).toMatchObject({ amount: 111, boost: 11, duel: 56, total: 178 });
  });
  it("leaves blooms on the plain amount, the after-bank tail and ordinary turns as they were", () => {
    expect(price({ facts: { ...facts, boost_percent: 0, duel: true }, bank: true, tail_index: 0, bloom: 2 })).toMatchObject({ bloom_extra: 111, duel: 56, total: 278 });
    expect(price({ facts: { ...facts, boost_percent: 0, duel: true }, bank: false, tail_index: 0, bloom: 1 })).not.toHaveProperty("duel");
    expect(price({ facts: { ...facts, boost_percent: 0 }, bank: true, tail_index: 0, bloom: 1 })).not.toHaveProperty("duel");
  });
  it("accepts facts frozen before duels, and only true for the duel key", () => {
    const base = { schema_version: 1, room_id: "r".repeat(22), recording_hash: "a".repeat(64), turn_id: "t0-0-a", player_id: "p".repeat(22), accepted_at: T0, week: isoWeek(T0),
      level_id: "first-steps", stage_id: "s1", role: "a", ticks: 10, tries: 1, premium: false, hard: false, host: true, together: true, complete: false, subscriber: false, partner_subscriber: false, boost_percent: 0 };
    expect(validTurnFacts(base)).toBe(true);
    expect(validTurnFacts({ ...base, duel: true })).toBe(true);
    expect(validTurnFacts({ ...base, duel: false })).toBe(false);
  });
});

describe("duel run checks off", () => {
  const off = (duel: Duel, item: ProgressNote, now: number) => progressWith(duel, item, now, false);
  it("decide a friend duel the moment both runs finish, or one finishes and the other pair left", () => {
    const duel = running();
    expect(off(duel, note("ra", 9, 2000, true), T0 + 30).ok).toBe(true);
    expect(duel.sides[0]).toMatchObject({ check: "none", waived: true });
    expect(duel.status).toBe("running");
    expect(off(duel, note("rb", 9, 2100, true), T0 + 40).ok).toBe(true);
    expect(viewFor(duel, A1)!.result).toMatchObject({ outcome: "won", reason: "faster", margin_ticks: 100 });
    const left = running();
    off(left, note("ra", 9, 2000, true), T0 + 30);
    expect(leave(left, B1, T0 + 40).ok).toBe(true);
    expect(leave(left, B2, T0 + 41).ok).toBe(true);
    expect(viewFor(left, A1)!.result).toMatchObject({ outcome: "won", reason: "left" });
  });

  it("decide a race faster than Our run at once, marked as counted without its check; other races as before", () => {
    const race = ghost(3000, T0, "developer");
    claimRoom(race, A2, { room_id: "rg", invite_code: "ig" }, T0);
    off(race, note("rg", 5, 2999, true), T0 + 10);
    expect(race.sides[0]).toMatchObject({ check: "none", waived: true });
    expect(viewFor(race, A1)!.result).toMatchObject({ outcome: "won", reason: "faster", margin_ticks: 1 });
    // A slower run, or one against a board run, never would have waited: nothing is waived.
    for (const [made, ticks] of [[ghost(3000, T0, "developer"), 3001], [ghost(3000), 1]] as const) {
      claimRoom(made, A2, { room_id: "rg", invite_code: "ig" }, T0);
      off(made, note("rg", 5, ticks, true), T0 + 10);
      expect(made.status).toBe("decided");
      expect(made.sides[0].waived).toBeUndefined();
    }
  });

  it("settle runs still waiting for a check as passed, once, and leave other duels alone", () => {
    const duel = running();
    progress(duel, note("ra", 9, 2000, true), T0 + 30);
    progress(duel, note("rb", 9, 2100, true), T0 + 40);
    expect(duel.sides.map(side => side!.check)).toEqual(["waiting", "waiting"]);
    expect(waiveChecks(duel, T0 + 50)).toBe(true);
    expect(duel.sides[0]).toMatchObject({ check: "passed", waived: true });
    expect(viewFor(duel, A1)!.result).toMatchObject({ outcome: "won", reason: "faster" });
    expect(duel.updated_ms).toBe(T0 + 50);
    expect(waiveChecks(duel, T0 + 60)).toBe(false);
    // One pair still playing: its finished rival counts as passed, and the duel waits for the other run.
    const half = running();
    progress(half, note("ra", 9, 2000, true), T0 + 30);
    expect(waiveChecks(half, T0 + 50)).toBe(true);
    expect(half).toMatchObject({ status: "running", result: null });
    expect(half.sides[0]!.check).toBe("passed");
    // Phones see a run that counted without its check as having none, so none says it waits for one.
    expect(viewFor(half, A1)!.sides[0].check).toBe("none");
    // A check already given stands, and a duel nobody waits on is not touched.
    const failed = running();
    progress(failed, note("ra", 9, 2000, true), T0 + 30);
    verdict(failed, failed.sides[0].entry_id!, "failed", T0 + 35);
    expect(waiveChecks(failed, T0 + 50)).toBe(false);
    expect(waiveChecks(running(), T0 + 50)).toBe(false);
    const race = ghost(3000, T0, "developer");
    claimRoom(race, A2, { room_id: "rg", invite_code: "ig" }, T0);
    progress(race, note("rg", 5, 2999, true), T0 + 10);
    expect(waiveChecks(race, T0 + 20)).toBe(true);
    expect(viewFor(race, A1)!.result).toMatchObject({ outcome: "won", reason: "faster" });
  });
});

describe("duel news", () => {
  it("tells both pairs of an answer, every turn, a finish, a leave, a check result and an end, never the player who acted", () => {
    const duel = friend();
    expect(newsRecipients(null, duel, A1).sort()).toEqual([A2, B1, B2].sort());
    let before = milestone(duel);
    expect(accept(duel, B1, T0 + 1, true).ok).toBe(true);
    expect(newsRecipients(before, duel, B1).sort()).toEqual([A1, A2, B2].sort());
    before = milestone(duel);
    expect(claimRoom(duel, A1, { room_id: "ra", invite_code: "ia" }, T0 + 2).ok).toBe(true);
    // A room claimed is news to its own pair only.
    expect(newsRecipients(before, duel, A1)).toEqual([A2]);
    expect(claimRoom(duel, B2, { room_id: "rb", invite_code: "ib" }, T0 + 3).ok).toBe(true);
    before = milestone(duel);
    // A mid-run turn moves the steps, time and whose turn it is that both pages show: the other pair and the partner hear it.
    expect(progress(duel, note("ra", 1, 100), T0 + 4).ok).toBe(true);
    expect(newsRecipients(before, duel, A1).sort()).toEqual([A2, B1, B2].sort());
    before = milestone(duel);
    // A repeated or older note moves nothing, so it tells nobody.
    expect(progress(duel, note("ra", 1, 100), T0 + 4).ok).toBe(true);
    expect(newsRecipients(before, duel, A1)).toEqual([]);
    expect(progress(duel, note("rb", 1, 90), T0 + 5).ok).toBe(true);
    expect(newsRecipients(before, duel, B2).sort()).toEqual([A1, A2, B1].sort());
    // Whose turn alone is news too: the partner's pill turns to "Your turn".
    before = milestone(duel);
    expect(progress(duel, { ...note("rb", 2, 90), turn: B2 }, T0 + 5).ok).toBe(true);
    expect(newsRecipients(before, duel, B1).sort()).toEqual([A1, A2, B2].sort());
    before = milestone(duel);
    expect(progress(duel, note("ra", 4, 400, true), T0 + 6).ok).toBe(true);
    expect(newsRecipients(before, duel, A1).sort()).toEqual([A2, B1, B2].sort());
    before = milestone(duel);
    // An ask to give up is news to the asker's partner only; taking it back too.
    expect(giveUp(duel, B1, T0 + 7, null).ok).toBe(true);
    expect(newsRecipients(before, duel, B1)).toEqual([B2]);
    before = milestone(duel);
    expect(keepPlaying(duel, B1, T0 + 7, T0 + 7).ok).toBe(true);
    expect(newsRecipients(before, duel, B1)).toEqual([B2]);
    expect(giveUp(duel, B1, T0 + 8, null).ok).toBe(true);
    before = milestone(duel);
    // The agree ends the duel: everyone hears it.
    expect(giveUp(duel, B2, T0 + 9, T0 + 8).ok).toBe(true);
    expect(duel.status).toBe("decided");
    expect(newsRecipients(before, duel, B2).sort()).toEqual([A1, A2, B1].sort());
    expect(newsRecipients(milestone(duel), duel, null)).toEqual([]);
    const checked = running();
    expect(progress(checked, note("ra", 4, 400, true), T0 + 6).ok).toBe(true);
    before = milestone(checked);
    expect(verdict(checked, checked.sides[0].entry_id!, "passed", T0 + 8)).toBe(true);
    // A check result has no actor: everyone hears it.
    expect(newsRecipients(before, checked, null).sort()).toEqual([A1, A2, B1, B2].sort());
  });

  it("tells a ghost race's pair of its turns and check result and an expired challenge's players, and nobody erased", () => {
    const race = ghost(1000, T0, "developer");
    expect(claimRoom(race, A1, { room_id: "ra", invite_code: "ia" }, T0 + 1).ok).toBe(true);
    const claimed = milestone(race);
    expect(progress(race, note("ra", 1, 100), T0 + 2).ok).toBe(true);
    // A ghost race's turn has only the partner to tell.
    expect(newsRecipients(claimed, race, A1)).toEqual([A2]);
    expect(progress(race, note("ra", 4, 900, true), T0 + 2).ok).toBe(true);
    const waiting = milestone(race);
    expect(verdict(race, race.sides[0].entry_id!, "passed", T0 + 3)).toBe(true);
    expect(newsRecipients(waiting, race, null).sort()).toEqual([A1, A2].sort());
    const challenge = friend();
    const sent = milestone(challenge);
    expect(settle(challenge, T0 + CHALLENGE_TTL_MS)).toBe(true);
    expect(newsRecipients(sent, challenge, null).sort()).toEqual([A1, A2, B1, B2].sort());
    const open = friend(), asked = milestone(open);
    expect(forgetPlayer(open, B2, T0 + 1)).toBe(true);
    expect(newsRecipients(asked, open, null).sort()).toEqual([A1, A2, B1].sort());
  });
});

describe("duel looks", () => {
  const DAISY = { hat: "daisy" }, TIDE = { body: "tide" };
  it("keep only looks that are not the default, in members order, and nothing for a pair in the default", () => {
    expect(blankSide([A1, A2], "pa", [DAISY, undefined]).looks).toEqual([DAISY, {}]);
    expect(blankSide([A1, A2], "pa", [{}, undefined])).not.toHaveProperty("looks");
    expect(blankSide([A1, A2], "pa", [{ hat: "no_such_item" }, {}])).not.toHaveProperty("looks");
    expect(blankSide([A1, A2], "pa")).not.toHaveProperty("looks");
  });

  it("take each turn's room looks by member id, keep a look the note leaves out, and ignore an older note", () => {
    const duel = running();
    duel.sides[0].looks = [DAISY, {}];
    progress(duel, { ...note("ra", 2, 100), looks: { [A2]: TIDE } }, T0 + 10_000);
    expect(duel.sides[0].looks).toEqual([DAISY, TIDE]);
    progress(duel, { ...note("ra", 3, 120), looks: { [A1]: {}, [A2]: TIDE } }, T0 + 11_000);
    expect(duel.sides[0].looks).toEqual([{}, TIDE]);
    progress(duel, { ...note("ra", 1, 90), looks: { [A2]: DAISY } }, T0 + 12_000);
    expect(duel.sides[0].looks).toEqual([{}, TIDE]);
    progress(duel, { ...note("ra", 4, 130), looks: { [A2]: {} } }, T0 + 13_000);
    expect(duel.sides[0]).not.toHaveProperty("looks");
    // A note for one side never dresses the other.
    expect(duel.sides[1]).not.toHaveProperty("looks");
  });

  it("serve two looks per side, and the ghost's, only while looks are on, also for a member whose id is hidden", () => {
    const duel = running();
    duel.sides[0].looks = [DAISY, TIDE];
    const forB1 = viewFor(duel, B1, true)!;
    expect(forB1.sides[0].members).toEqual([A1, null]);
    expect(forB1.sides[0].looks).toEqual([DAISY, TIDE]);
    expect(forB1.sides[1]!.looks).toEqual([{}, {}]);
    expect(viewFor(duel, B1)!.sides[0]).not.toHaveProperty("looks");
    const race = ghost();
    race.ghost!.looks = [DAISY, {}];
    expect(viewFor(race, A1, true)!.ghost!.looks).toEqual([DAISY, {}]);
    expect(viewFor(race, A1)!.ghost).not.toHaveProperty("looks");
    // A stored look the catalogue no longer knows is served as the default.
    duel.sides[0].looks = [{ hat: "gone_item" }, TIDE];
    expect(viewFor(duel, A1, true)!.sides[0].looks).toEqual([{}, TIDE]);
  });

  it("keep a party row's look only when it changed, the default as no look at all", () => {
    const row = blankParty();
    expect(noteLook(row, {})).toBe(false);
    expect(row).not.toHaveProperty("look");
    expect(noteLook(row, DAISY)).toBe(true);
    expect(noteLook(row, { hat: "daisy" })).toBe(false);
    expect(noteLook(row, {})).toBe(true);
    expect(row).not.toHaveProperty("look");
  });

  it("erasing a player takes their look with their id", () => {
    const duel = running();
    duel.sides[0].looks = [DAISY, TIDE];
    duel.sides[1]!.looks = [{}, TIDE];
    forgetPlayer(duel, A1, T0 + 5);
    expect(duel.sides[0].looks).toEqual([{}, TIDE]);
    forgetPlayer(duel, B2, T0 + 6);
    expect(duel.sides[1]).not.toHaveProperty("looks");
  });
});

describe("duel limits", () => {
  it("let a pair have 30 duels going, under the week's cap and the pointers each player keeps", () => {
    expect(MAX_DUELS_PER_PAIR).toBe(30);
    expect(MAX_RECENT_DUELS).toBeGreaterThan(MAX_DUELS_PER_PAIR);
    expect(MAX_RECENT_DUELS).toBeLessThan(MAX_MEMBER_DUELS);
    // Every open duel of any kind, with room left for a week of result tiles.
    expect(MAX_MEMBER_DUELS).toBeGreaterThanOrEqual(MAX_DUELS_PER_PAIR + 20);
    // 0.8.1 and 0.8.2 phones refuse a lobby listing more than 64 duels (game/services/duels_client.gd MAX_DUELS).
    expect(MAX_MEMBER_DUELS).toBeLessThanOrEqual(64);
  });

  it("keep the newest MAX_MEMBER_DUELS pointers, dropping the oldest", () => {
    const refs = Array.from({ length: MAX_MEMBER_DUELS + 5 }, (_, index) => ({ duel_id: index.toString(16).padStart(32, "0"), board: "relay-isles@3", at: index }));
    const answer = applyParty(blankParty(), "o".repeat(22), { kind: "add_duels", refs }, 0);
    expect(answer.ok && answer.value.state.duels.map(ref => ref.at)).toEqual(refs.slice(5).map(ref => ref.at));
  });
});

describe("duel deadlines", () => {
  /** Settles a copy at `now`: whether it changed. */
  const settledAt = (duel: Duel, now: number) => settle(structuredClone(duel), now);
  const cases = (): [string, Duel][] => {
    const unclaimed = friend();
    accept(unclaimed, B1, T0 + 10, true);
    const played = running();
    progress(played, note("ra", 3, 500), T0 + 5_000);
    const race = ghost();
    const listed = newPublicDuel({ duel_id: "p".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, players: [A1], labels: [null], known: [] }, T0);
    const full = newPublicDuel({ duel_id: "q".repeat(32), board: "relay-isles@3", chapter: CHAPTER, steps: 4, players: [A1, A2], labels: [null, null], known: [] }, T0);
    claimSeats(full, { players: [B1, B2], as: "party", seat: null, labels: [null, null], avoid: [], known: [] }, T0 + 1);
    return [["challenge", friend()], ["unclaimed duel", unclaimed], ["played duel", played], ["race", race], ["listed public", listed], ["full public", full]];
  };

  it("settle ends an open duel exactly when its earliest deadline comes, and endsAt is that moment", () => {
    for (const [name, duel] of cases()) {
      const end = endsAt(duel);
      expect(end, name).not.toBeNull();
      expect(settledAt(duel, end! - 1), name).toBe(false);
      expect(settledAt(duel, end!), name).toBe(true);
    }
  });

  it("names each rule's moment: a challenge's week, a stall, the unclaimed limits, a public duel's open spots, stall and age", () => {
    const [[, challenge], [, unclaimed], [, played], [, race], [, listed], [, full]] = cases();
    expect(endsAt(challenge)).toBe(T0 + CHALLENGE_TTL_MS);
    expect(endsAt(unclaimed)).toBe(T0 + 10 + UNCLAIMED_DUEL_MS);
    expect(endsAt(played)).toBe(T0 + 3_000 + STALL_MS);
    expect(endsAt(race)).toBe(T0 + UNCLAIMED_RACE_MS);
    expect(endsAt(listed)).toBe(T0 + PUBLIC_OPEN_MS);
    expect(endsAt(full)).toBe(Math.min(T0 + PUBLIC_STALL_MS, T0 + MAX_PUBLIC_DUEL_MS));
    expect(deadlines(listed).map(item => item.ends)).toEqual(["nobody_joined", "stalled", "stalled"]);
    expect(viewFor(played, A1, false, T0 + 6_000)!.ends_in_ms).toBe(STALL_MS - 3_000);
    // Without the server's clock, and once over, a view says nothing of it.
    expect(viewFor(played, A1)!.ends_in_ms).toBeUndefined();
    finishBoth(played, 3000, 3100);
    for (const side of played.sides) verdict(played, side!.entry_id!, "passed", T0 + 61_000);
    expect(endsAt(played)).toBeNull();
    expect(viewFor(played, A1, false, T0 + 70_000)!.ends_in_ms).toBeUndefined();
  });
});

describe("give up cap", () => {
  const gaveUp = (times: number[]) => times.reduce((state, at, index) => { applyParty(state, A1, { kind: "give_up", duel_id: String(index).padStart(32, "0"), at }, at); return state; }, blankParty());

  it("counts each pip's give ups in the window, once per duel, and frees the pair when its last capped pip is back under", () => {
    const now = T0 + GIVE_UP_WINDOW_MS;
    const under = gaveUp([T0 + 1, T0 + 2]);
    expect(giveUpFreeAt([under, blankParty()], now)).toBeNull();
    const capped = gaveUp([T0 + 100, T0 + 200, T0 + 300]);
    expect(MAX_GIVE_UPS).toBe(3);
    expect(giveUpFreeAt([blankParty(), capped], T0 + 400)).toBe(T0 + 100 + GIVE_UP_WINDOW_MS);
    // The oldest leaving the window frees it.
    expect(giveUpFreeAt([capped], T0 + 100 + GIVE_UP_WINDOW_MS)).toBeNull();
    const later = gaveUp([T0 + 500, T0 + 600, T0 + 700]);
    expect(giveUpFreeAt([capped, later], T0 + 800)).toBe(T0 + 500 + GIVE_UP_WINDOW_MS);
    // The same duel again counts once.
    const repeated = gaveUp([T0 + 1]);
    applyParty(repeated, A1, { kind: "give_up", duel_id: "0".repeat(32), at: T0 + 9 }, T0 + 9);
    expect(repeated.give_ups).toEqual([{ duel_id: "0".repeat(32), at: T0 + 1 }]);
    // Give ups older than the window go from the row at the next one.
    const old = gaveUp([T0, T0 + GIVE_UP_WINDOW_MS + 1]);
    expect(old.give_ups!.map(item => item.at)).toEqual([T0 + GIVE_UP_WINDOW_MS + 1]);
  });
});
