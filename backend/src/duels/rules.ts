/**
 * The duel rules as numbers. Pure: no storage, no env.
 *
 * A duel is two pairs racing the same chapter version, each in its own fresh
 * room (duels-concepts/IDEAS.md). The faster total of game ticks wins: the
 * ticks of every turn on the finishing branch, as the Fastest pair board counts
 * them. Every turn is unassisted: a duel's room refuses Forgiving catches
 * (v2/room.ts), and the replay check fails an assisted run. A ghost race is one pair against a
 * recorded time; while duel run checks are on (DUEL_RUN_CHECKS, off by default), a run faster than
 * Our run is checked too (model.ts awaitsCheck).
 * Pay is in pollen/ (POLLEN-RULES.md "Duels and ghost races").
 */

/** The party actions, POST /v1/duels/party/<action> (routes.ts; pollen/looks-routes.ts keeps the caller's look on each). */
export const PARTY_ACTIONS = ["invite", "accept", "dismiss", "cancel", "leave"] as const;
/**
 * Duels a pair may have going at once, every kind together (owner, 2026-11-15): friend duels waiting or running
 * (challenges it sent or got count too), the public duels either player is in, and ghost races still being played (a
 * race whose run finished and waits for its check holds no slot). routes.ts openDuels counts them. The lobby reports it
 * (routes.ts `limits`, as both `friend` and `ghost` for 0.8.1 and 0.8.2 phones), so the phone's limit line follows;
 * game/services/duels_client.gd DUEL_LIMIT is only its fallback and stays in step.
 */
export const MAX_DUELS_PER_PAIR = 30;
/** A challenge nobody answers fades after this long. Every open duel's phone shows how long is left (model.ts endsAt). */
export const CHALLENGE_TTL_MS = 7 * 86_400_000;
/**
 * Duels a player gave up (model.ts giveUp) within GIVE_UP_WINDOW_MS, friend and public duels together; ghost races do not
 * count. At this many the player starts, accepts and queues no new duel until the oldest leaves the window (routes.ts
 * giveUpHold, give_up_capped with `again_in_ms`); a give up itself always ends the duel. Counted on the giver's own party row
 * (party.ts give_ups), so a new party does not reset it (owner, 2026-12-15; 3 in a day, a habit and not a bad evening).
 */
export const MAX_GIVE_UPS = 3;
/** The window those give ups are counted in: a day. */
export const GIVE_UP_WINDOW_MS = 86_400_000;
/** A running duel with no turn from anyone for this long ends unfinished: no win and no loss. Any turn starts it again. */
export const STALL_MS = 30 * 86_400_000;
/**
 * An open turns run waiting for the replay check has no proof until a member's phone posts it (duels/store.ts progress,
 * v2/room.ts postedRun); its phones post at the end card. A run still with no proof this long after it finished fails
 * its check, so a pair cannot hold a duel it lost open by never posting (owner decision pending, 2026-12-06).
 */
export const PROOF_WAIT_MS = 3 * 86_400_000;
/** A side's room claim whose room never appeared may be taken over by the partner after this long. */
export const ROOM_CLAIM_TAKEOVER_MS = 120_000;
/**
 * A queue-made duel's side room is made by its seat 0 member (the later joiner of their team, so the first pip and the first turn).
 * Seat 1 opening the duel first is told to wait this long after the match was made; after it either member may make the room,
 * so a silent seat 0 never holds the side (the duel's own settle still ends a duel nobody plays).
 */
export const SEAT_ZERO_FIRST_MS = 6 * 3_600_000;
/** A party invite fades after this long. */
export const PARTY_INVITE_TTL_MS = 7 * 86_400_000;
/** Party invites a player may hold at once; the oldest goes past it. */
export const MAX_PARTY_INVITES = 8;
/**
 * Duel pointers kept per player, the oldest going first past it: room for the open duels of every kind and a week of
 * result tiles. MAX_RECENT_DUELS keeps the open ones well inside it. At most 64: 0.8.1 and 0.8.2 phones refuse a lobby
 * listing more (game/services/duels_client.gd MAX_DUELS).
 */
export const MAX_MEMBER_DUELS = 60;
/**
 * The hard cap against spam: a player holding this many duels of any kind started in the last CHALLENGE_TTL_MS starts
 * or joins no more, and takes no new challenge (routes.ts recentStarts). Above MAX_DUELS_PER_PAIR, so a busy pair still
 * reaches its limit.
 */
export const MAX_RECENT_DUELS = 40;
/** A decided duel stays on the lobby this long, as a result tile. */
export const RESULT_SHOWN_MS = 7 * 86_400_000;
/** Raw duel runs waiting for the replay check, per board, while duel run checks are on (DUEL_RUN_CHECKS): a friend duel's run, or a ghost race's beating Our run, is checked before its win counts. */
export const MAX_DUEL_PROOFS = 64;
/** Duel records kept per board, newest first; settled ones go first past it. */
export const MAX_BOARD_DUELS = 512;
/** A stored duel run's final checkpoint is at most this long (as the board's own proofs). */
export const MAX_DUEL_PROOF_CHARS = 1_900_000;
/** Ticks per second, as every recording's tick_rate. */
export const TICK_RATE = 30;
/**
 * Added to a pair's duel time for every retry (a turn's tries after the first, as the phone sends them with the turn:
 * v2/turn-tries.ts) and for every extra turn (each turn of a stage after its second, so a clean stage costs nothing): one second (owner, 2026-12-06).
 * Lifesaver saves are not retries. game/services/duel_penalty.gd mirrors it for the phone's chips.
 */
export const RETRY_PENALTY_TICKS = TICK_RATE;
/**
 * A ghost race whose pair never opened its room (no claim) ends unfinished this long after it started. The phone
 * opens the race's page with Play the moment it starts (presentation/duels/duels_flow.gd _race), and its first tap
 * on Play claims the room, so a race nobody claimed in two days was never going to be played.
 */
export const UNCLAIMED_RACE_MS = 2 * 86_400_000;
/**
 * An accepted friend duel in which neither pair opened its room ends unfinished this long after the accept. The
 * accepting player taps it on the lobby, whose tile then offers Play (duels_flow.gd _on_duel_action), and the sending
 * pair hears of it within a minute (lobby read, or a hint), but nothing pushes it, so three days
 * leave room for a pair that accepts on Friday to play on Sunday. Once either pair taps Play the duel runs to STALL_MS.
 */
export const UNCLAIMED_DUEL_MS = 3 * 86_400_000;
/**
 * The no-room timers above count from this date at the earliest: while duels are off nobody can open a room, so a duel
 * accepted or a race started before duels came back on must not end the moment they do. Set it to the DUELS flip date.
 */
export const UNCLAIMED_SINCE_MS = Date.UTC(2026, 10, 3);
/** A full board settles at most this many of its open duels (those past a time rule) before it refuses a new one (store.ts makeRoom). */
export const MAX_SETTLED_ON_FULL = 32;

// ---- Public duels (duels/public.ts), owner decisions 2026-11-03 ----
/** A public duel's open seat (a leaver's, given back) stays open this long after the duel began; a seat still open then ends the duel as nobody_joined. */
export const PUBLIC_OPEN_MS = 7 * 86_400_000;
/** A public duel with no turn from anyone for this long ends unfinished (friend duels keep STALL_MS). */
export const PUBLIC_STALL_MS = 14 * 86_400_000;
/** The longest a public duel runs, from posting, before it ends as stalled: its held turn claims must outlive it (pollen/wallet.ts prune). */
export const MAX_PUBLIC_DUEL_MS = 90 * 86_400_000;
/** Different reporters within PUBLIC_REPORT_WINDOW_MS that pause a player's public duels (for PUBLIC_PAUSE_LADDER_MS, unless an operator holds or clears it). */
export const PUBLIC_REPORTS_TO_PAUSE = 3;
export const PUBLIC_REPORT_WINDOW_MS = 7 * 86_400_000;
/** What the 1st, 2nd, ... strike costs (owner, 2026-12-13): the first is a warning (0, no pause), then each repeat pauses longer; every strike past the last step lasts as long as the last. */
export const PUBLIC_PAUSE_LADDER_MS = [0, 3, 7, 14, 30, 180, 365].map(days => days * 86_400_000);
/** Clean time (no new strike, counted from the last warning or the end of the last pause) that drops the strike count by one, and that resets it to zero (owner, 2026-12-13). */
export const PUBLIC_STRIKE_DROP_MS = 183 * 86_400_000;
export const PUBLIC_STRIKE_RESET_MS = 365 * 86_400_000;
/** Players who blocked a player, kept on that player's member row for the list (leaderboards/member.ts). As SafetyProfile's own cap. */
export const MAX_BLOCKED_BY = 128;
