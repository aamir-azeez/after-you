import { ApiError } from "./protocol";
import { makeGaveUpHint, makeMatchLeftHint, notificationsConfigured } from "./notifications";
import { interactionBlocked } from "./safety";
import type { RoomEraser } from "./room-links";

/**
 * The rules every public match follows, in one place for both kinds (owner, 2026-12-15: changing one changes the other):
 * a public duel (duels/public.ts, four players from the match queue) and a public Play with a friend room (the queue's
 * two-seat room, queue/routes.ts makeRoom, v2/public-room.ts). Rooms with real friends follow none of this. Friend duels
 * share only the leave count, as they did before: a give up of any duel counts.
 *
 * - Inactivity: a match with no accepted turn or write for idle_ms, counted from the last one (never from its start), ends
 *   by itself at its next read: a duel as stalled (duels/public.ts publicDeadlines), a room as expired (v2/room.ts noteIdle).
 * - Leaves: a duel given up (duels/routes.ts giveUpRoute) or a public room closed (v2/routes.ts DELETE) counts on the
 *   leaver's own party row, one list for both (party.ts give_ups, noted by notedLeaves). max_leaves within leave_window_ms
 *   hold new duels and queue joins in either mode until the oldest one leaves the window (leaveHold, 409 give_up_capped).
 *   The leave itself always goes through. The row is the player's own, so a new party does not reset it; ghost races never
 *   count. A block is a safety action and account erasure is not a choice: neither counts.
 * - Telling the partner: one push per leave (tellPartner), keyed by the match so a retried leave is the same event; the
 *   open game says it at once too. Blocks tell nobody.
 */
const DAY = 86_400_000;
export const PUBLIC_MATCH_RULES = Object.freeze({
  /** No accepted turn or write for this long ends a public match by itself. Was 14 days for public duels and 30 for queue rooms. */
  idle_ms: 7 * DAY,
  /** Leaves within leave_window_ms that hold new games (a habit, not a bad evening). */
  max_leaves: 3,
  leave_window_ms: DAY
});

/** When a public match whose last accepted turn or write was at `lastMs` ends by itself (at its first read from then on). */
export function idleEndsAt(lastMs: number): number {
  return lastMs + PUBLIC_MATCH_RULES.idle_ms;
}

/** The match a leave belongs to: a duel (32 hex) or a queue room (22 characters). */
export type PublicMatch = { duel_id: string } | { room_id: string };
/** The key a leave is counted under on the party row: a duel's id as rows have always held it, a room's prefixed so the two never meet. */
export function leaveKey(match: PublicMatch): string {
  return "duel_id" in match ? match.duel_id : `room_${match.room_id}`;
}

export type LeaveRow = { duel_id: string; at: number };
/** The party row's leave list once `key` is counted at `at`: a repeat keeps its first time; anything past the window goes. */
export function notedLeaves(list: readonly LeaveRow[] | undefined, key: string, at: number, now: number): LeaveRow[] {
  const kept = (list ?? []).filter(item => now - item.at < PUBLIC_MATCH_RULES.leave_window_ms && item.duel_id !== key);
  const held = (list ?? []).find(item => item.duel_id === key);
  return [...kept, held ?? { duel_id: key, at }].sort((a, b) => a.at - b.at).slice(-PUBLIC_MATCH_RULES.max_leaves * 2);
}

/**
 * When a player whose leave list is in `rows` may start a game again: null while under max_leaves in the last
 * leave_window_ms, else the moment they are back under it (their oldest counted leave leaves the window).
 */
export function leaveFreeAt(rows: readonly { give_ups?: readonly LeaveRow[] }[], now: number): number | null {
  let free: number | null = null;
  for (const row of rows) {
    const times = (row.give_ups ?? []).map(item => item.at).filter(at => now - at < PUBLIC_MATCH_RULES.leave_window_ms).sort((a, b) => a - b);
    if (times.length >= PUBLIC_MATCH_RULES.max_leaves) free = Math.max(free ?? 0, times[times.length - PUBLIC_MATCH_RULES.max_leaves] + PUBLIC_MATCH_RULES.leave_window_ms);
  }
  return free;
}

/** The hold (from the party row the route already read): 409 give_up_capped with `again_in_ms` while capped. */
export function leaveHold(row: { give_ups?: readonly LeaveRow[] }, now: number): void {
  const free = leaveFreeAt([row], now);
  if (free !== null && now < free) throw new ApiError(409, "give_up_capped", { again_in_ms: free - now });
}

/** Counts one leave on the leaver's own party row (one request; a repeat writes nothing). */
export async function countLeave(env: Env, player: string, match: PublicMatch, at: number, now: number): Promise<void> {
  await env.LEADERBOARD_MEMBERS.getByName(player).partyApply(player, { kind: "give_up", duel_id: leaveKey(match), at }, now);
}

/**
 * The push that tells `partner` the match is over for them: "Your teammate gave up this duel." or "Your match left this room."
 * One Player request, only with notifications configured, best effort. Its event is the match, so a repeat is dropped.
 */
export async function tellPartner(env: Env, partner: string, match: PublicMatch): Promise<void> {
  if (!notificationsConfigured(env)) return;
  const hint = "duel_id" in match ? makeGaveUpHint(match.duel_id) : makeMatchLeftHint(match.room_id);
  await env.PLAYERS.getByName(partner).deliverPartnerLeftNotification(partner, hint).catch(() => undefined);
}

/**
 * A queue room's member went, on the request that erased the room (v2/room.ts eraseForPlayer names the partner only for a
 * live queue room): the partner is told, and a close counts on the leaver's row; an account erasure ("erased") does not
 * count. A pair with a block in either direction is a safety matter: nothing counts and nobody is told. Best effort, since
 * the room is already gone: a failure here never fails the close. Requests: 2 block reads, then 1 row write for a close
 * and 1 push.
 */
export async function publicRoomLeft(env: Env, left: { room_id: string; player: string; partner: string }, how: "closed" | "erased", now: number): Promise<void> {
  try {
    if (await interactionBlocked(env, left.player, left.partner)) return;
    const match = { room_id: left.room_id };
    if (how === "closed") await countLeave(env, left.player, match, now, now);
    await tellPartner(env, left.partner, match);
  } catch { /* the room is gone either way */ }
}

/** Account erasure's eraser for its v2 rooms (index.ts, player.ts roomDeletionDispatcher): a queue room's other player is told, with no count. */
export function erasingV2Rooms(env: Env): RoomEraser {
  return async (link, player) => {
    const erased = await env.ROOMS_V2.getByName(link.room_id).eraseForPlayer(player, link.host);
    if (erased.ok && erased.value.match_partner) await publicRoomLeft(env, { room_id: link.room_id, player, partner: erased.value.match_partner }, "erased", Date.now());
    return erased.ok ? { ok: true, value: { deleted: erased.value.deleted } } : erased;
  };
}
