/**
 * The match queue's numbers (queue/match-queue.ts, queue/routes.ts), kept together so a balance change is one line here.
 * Two modes, each its own MatchQueue instance with its own entries and limits, never shared: "duel" (Duels, four seats)
 * and "friend" (public Play with a friend, two seats). The app reads the limit and the match window from every reply
 * (game/services/queue_client.gd LIMIT, MAX_ENTRIES, MATCH_DAYS), so these and the app agree.
 */
export type QueueMode = "duel" | "friend";
export const QUEUE_MODES: readonly QueueMode[] = Object.freeze(["duel", "friend"]);

const MINUTE = 60_000, DAY = 86_400_000;
export const QUEUE_RULES = Object.freeze({
  /** Queues one player holds in one mode; a party's entry counts against both. All levels picked in one join are one queue. */
  limit: 5,
  /** Waiting entries one mode holds; a join past it is 503 queue_full. */
  max_waiting: 2_000,
  /** Levels one join may name (the app's MAX_LEVELS). */
  max_levels: 64,
  /** A match nobody answers ends this long after it was made; whoever answered goes back in line first. */
  match_ms: 2 * DAY,
  /** A queue with no match ends this long after it started waiting, its sprout given back. */
  waiting_ms: 2 * DAY,
  /** Priority for a Full Journey player, added to the time waited. Money is never read. */
  fj_bonus_ms: 10 * MINUTE,
  /** A partner met this recently counts against a match by recent_penalty_ms; each player keeps the newest recent_keep. */
  recent_ms: 7 * DAY,
  recent_penalty_ms: DAY,
  recent_keep: 20,
  /** Recent waits kept per level, for the shortest wait an entry shows. */
  waits_keep: 32,
  /** An ended queue (expired) stays on its player's list this long, so the app hears its refund. */
  shown_ms: 7 * DAY,
  /** Ended entries are kept this long, so a late retry of a join or leave answers as it did. */
  kept_ms: 14 * DAY,
  /** Entries one reply lists (the app refuses a longer list). */
  max_shown: 12,
  /** Match attempts one request makes (a block swaps in the next best group). */
  tries: 3,
  /** A claimed group not made into a game within this long is taken up again by the next request. */
  lease_ms: MINUTE,
  /** Best candidates one anchor looks at for a group. */
  candidates: 16,
  /** Fresh entries one request looks at for a match. */
  scan: 50,
  /** A pair found blocked is not grouped again for this long. */
  avoid_ms: 30 * DAY,
  max_avoid: 5_000,
  /** Settles and refunds one request carries out; the hourly job takes up to the sweep sizes. */
  settle_batch: 2,
  refund_batch: 8,
  sweep_settles: 40,
  sweep_refunds: 100,
  /** Entries kept in all; past it the oldest ended ones go first. */
  max_entries: 10_000
});

/** The capability header a phone that draws the queue sends on /v2/capabilities. */
export const QUEUE_HEADER = "X-AfterYou-Queue";
export const queueName = (mode: QueueMode): string => `queue-${mode}-v1`;
export const seatsOf = (mode: QueueMode): number => mode === "duel" ? 4 : 2;
