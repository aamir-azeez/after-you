import { DurableObject } from "cloudflare:workers";
import { boardChapter } from "../leaderboards/boards";
import { paid } from "../v2/chapters";
import { newInvite, randomToken } from "../protocol";
import { shownName } from "../display-names";
import { QUEUE_RULES, seatsOf, type QueueMode } from "./rules";
import { bestGroup, duelSeats, pickBoard, sharedBoards, type Candidate } from "./matching";

/**
 * One mode's match queue (queue/rules.ts; two instances by name, queue-duel-v1 and queue-friend-v1). It holds the
 * entries, the matches it made until they settle, each player's recent partners and each level's recent waits. All of it
 * is read once when the object wakes and kept in memory; each change writes only the rows it touches (an entry, a
 * match, a player's recent row, a level's waits row), as JSON in one column so a change is one row.
 *
 * It never reads money or calls another object. The Worker (queue/routes.ts) does the checks that need other objects
 * (blocks, switches, the games cap) and makes the game, in two steps around a claim: claim() marks the best group
 * "proposed" under a short lease, and finish() or release() ends it. A claim the Worker never ended is taken up again
 * once its lease runs out, with the same match id, so the game it may already have made is found again, never made twice.
 *
 * Entry states: waiting -> proposed -> matched, or back to waiting; waiting or paused -> left (a leave) or expired (no
 * match in QUEUE_RULES.waiting_ms), each owing its sprout back when one was spent; matched -> done (both sides answered),
 * waiting again (the side that answered, its old joined_at kept, so it is first) or expired with nothing back (the side
 * that never answered). The app is shown waiting (proposed too), paused, matched and expired; never left or done.
 */
export type QueueState = "waiting" | "paused" | "proposed" | "matched" | "left" | "expired" | "done";
export type QueueEntry = {
  entry_id: string; players: string[]; levels: string[]; boards: string[]; fj: boolean;
  /** Its phone reads the second set of abilities (v2/ability-rooms.ts): the room made for it notes the seat at once. */
  abilities?: true;
  joined_at: number; waiting_since: number; state: QueueState;
  /** When its player last joined or read the queue (QUEUE_RULES.online_window_ms); absent on older entries, which read as not online. Reads only update the in-memory copy, never a row. */
  last_seen?: number;
  /** A sprout was spent for each player at the join, under energy_key, and none of it has been kept by a match. */
  charged: boolean; energy_key: string;
  match_id: string | null; matched_at: number | null; ended_at: number | null;
  /** Players still owed their sprout back (a leave or an expiry with no match); emptied as each refund lands. */
  refund_due: string[]; refunded: boolean;
  /** Its party split while a match was being made of it (split()): no one may be seated, and it leaves when that claim is let go. */
  split?: true;
  /** A matched entry its player left: no longer listed, and never queued again at the settle. */
  dismissed?: true;
};
export type QueueMatch = {
  match_id: string; board: string; level: string; entries: string[]; players: string[];
  invite: string; masks: string[]; created_at: number; lease_until: number; tries: number;
  /** Times it came back `exhausted`; each puts it behind the others for a lease, and past QUEUE_RULES.exhausted_looks it is let go. */
  looks?: number;
  state: "proposed" | "matched"; matched_at?: number; room_id?: string; duel_id?: string;
  /** Players who tapped Accept on the match card: they count as answered at the settle, whoever's turn it is in the room. */
  accepted?: string[];
} & MadeFacts;
/**
 * What the Worker knew of a friend room's pair when it made the room (queue/routes.ts makeRoom): `known`, the two are
 * friends, so each card names the other by id; else `labels`, each player's name as a stranger may see it (host, guest).
 */
export type MadeFacts = { known?: true; labels?: (string | null)[] };
export type Made = { room_id?: string; duel_id?: string } & MadeFacts;
/** `replayed`: the key's sprout was spent earlier (a ledger line outlives the entry), so a new entry under it is refused, never marked charged. */
export type QueueJoin = { entry_id: string; players: string[]; levels: string[]; boards: string[]; fj: boolean; energy_key: string; charged: boolean; replayed?: boolean; abilities?: true };
export type JoinAnswer = { kind: "joined" | "held" | "merged" | "limit" | "full" | "ended" | "reused"; entry_id: string; view: QueueView };
/** `exhausted`: a claim that ran out of tries, handed back for the Worker to look for the game it may have made (finish) or let go (release), never made again. */
export type QueueProposal = { match_id: string; board: string; level: string; entries: { entry_id: string; players: string[]; abilities?: true }[]; players: string[]; invite: string; masks: string[]; tries: number; exhausted?: true };
export type QueueRefund = { entry_id: string; player: string; energy_key: string };
export type QueueSettle = { match_id: string; board: string; players: string[]; room_id?: string; duel_id?: string };
export type ShownMatch = { match_id: string; level: string; board: string; room_id: string; duel_id: string; members: string[]; expires_in_ms: number; partner_name?: string };
export type ShownEntry = { entry_id: string; state: "waiting" | "paused" | "matched" | "expired"; refunded: boolean; levels: string[]; shortest_wait_s: number; party: boolean; members: string[]; match?: ShownMatch };
export type QueueView = { entries: ShownEntry[]; limit: number; paused: boolean; dirty: boolean; refunds: QueueRefund[]; settles: QueueSettle[] };
export type LeaveAnswer = { status: "left" | "gone" | "matching" | "unknown"; refunds: QueueRefund[]; entries: ShownEntry[]; limit: number };
/** `lock`: players without Full Journey now, whose queues lose their paid levels (an entry with none left ends, its sprout owed back). No note at all: the group is let go and not grouped again for QUEUE_RULES.retry_avoid_ms. */
export type ReleaseNote = { avoid?: [string, string][]; pause?: string[]; drop?: string[]; lock?: string[]; split?: string[] };

const SCHEMA = [
  "CREATE TABLE IF NOT EXISTS queue_entries (entry_id TEXT PRIMARY KEY, data TEXT NOT NULL) WITHOUT ROWID",
  "CREATE TABLE IF NOT EXISTS queue_matches (match_id TEXT PRIMARY KEY, data TEXT NOT NULL) WITHOUT ROWID",
  "CREATE TABLE IF NOT EXISTS queue_recent (player TEXT PRIMARY KEY, data TEXT NOT NULL, at INTEGER NOT NULL) WITHOUT ROWID",
  "CREATE TABLE IF NOT EXISTS queue_waits (board TEXT PRIMARY KEY, data TEXT NOT NULL) WITHOUT ROWID",
  "CREATE TABLE IF NOT EXISTS queue_avoid (pair TEXT PRIMARY KEY, until_ms INTEGER NOT NULL) WITHOUT ROWID",
  // The wake's newest-rows read and the sweep's deletes go by `at`, so they do not scan the table.
  "CREATE INDEX IF NOT EXISTS queue_recent_at ON queue_recent (at)"
];
const QUEUED: readonly QueueState[] = ["waiting", "paused", "proposed"];
const ENDED: readonly QueueState[] = ["left", "expired", "done"];
const pairOf = (a: string, b: string) => a < b ? `${a}|${b}` : `${b}|${a}`;
const hex = (bytes: number) => [...crypto.getRandomValues(new Uint8Array(bytes))].map(value => value.toString(16).padStart(2, "0")).join("");
const median = (values: readonly number[]) => { const sorted = [...values].sort((a, b) => a - b); return sorted[Math.floor((sorted.length - 1) / 2)]; };

/** The chapter key ("level_id@version") a board plays, as the app names levels. */
export function levelOf(board: string): string {
  const adapter = boardChapter(board);
  return adapter ? `${adapter.key.level_id}@${adapter.key.level_version}` : board;
}

export class MatchQueue extends DurableObject<Env> {
  private entries = new Map<string, QueueEntry>();
  private matches = new Map<string, QueueMatch>();
  private recent = new Map<string, Record<string, number>>();
  private waits = new Map<string, number[]>();
  private avoided = new Map<string, number>();
  /** Waiting entries by level, for the candidates an anchor looks at. */
  private byBoard = new Map<string, Set<string>>();
  /** Waiting entries not yet looked at for a match since they began waiting (a join, a release, a requeue, a wake). */
  private fresh = new Set<string>();
  /** When the recent partners were last swept (the first call after a wake sweeps). */
  private recentSwept = -Infinity;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.blockConcurrencyWhile(async () => this.load());
  }

  private load(): void {
    for (const statement of SCHEMA) this.ctx.storage.sql.exec(statement);
    for (const row of this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM queue_entries")) {
      const entry = JSON.parse(row.data) as QueueEntry;
      this.entries.set(entry.entry_id, entry);
      if (entry.state === "waiting") { this.index(entry); this.fresh.add(entry.entry_id); }
    }
    for (const row of this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM queue_matches")) { const match = JSON.parse(row.data) as QueueMatch; this.matches.set(match.match_id, match); }
    // Only the newest rows, and none older than their keep (tidy deletes those): a wake's reads stay bounded.
    for (const row of this.ctx.storage.sql.exec<{ player: string; data: string }>("SELECT player, data FROM queue_recent ORDER BY at DESC LIMIT ?", QUEUE_RULES.max_recent)) this.recent.set(row.player, JSON.parse(row.data) as Record<string, number>);
    for (const row of this.ctx.storage.sql.exec<{ board: string; data: string }>("SELECT board, data FROM queue_waits")) this.waits.set(row.board, JSON.parse(row.data) as number[]);
    for (const row of this.ctx.storage.sql.exec<{ pair: string; until_ms: number }>("SELECT pair, until_ms FROM queue_avoid")) this.avoided.set(row.pair, row.until_ms);
  }

  // --- Rows and the in-memory copy ---

  private index(entry: QueueEntry): void {
    for (const board of entry.boards) { let set = this.byBoard.get(board); if (!set) this.byBoard.set(board, set = new Set()); set.add(entry.entry_id); }
  }
  private unindex(entry: QueueEntry): void {
    for (const board of entry.boards) this.byBoard.get(board)?.delete(entry.entry_id);
    this.fresh.delete(entry.entry_id);
  }
  /** Writes an entry and keeps the waiting index in step with its state. */
  private put(entry: QueueEntry, wasWaiting: boolean): void {
    this.entries.set(entry.entry_id, entry);
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO queue_entries VALUES (?,?)", entry.entry_id, JSON.stringify(entry));
    if (entry.state === "waiting" && !wasWaiting) { this.index(entry); this.fresh.add(entry.entry_id); }
    if (entry.state !== "waiting" && wasWaiting) this.unindex(entry);
  }
  private change(entry: QueueEntry, update: Partial<QueueEntry>): void {
    const wasWaiting = entry.state === "waiting";
    this.put({ ...entry, ...update }, wasWaiting);
  }
  private putMatch(match: QueueMatch): void {
    this.matches.set(match.match_id, match);
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO queue_matches VALUES (?,?)", match.match_id, JSON.stringify(match));
  }
  private dropMatch(matchId: string): void {
    this.matches.delete(matchId);
    this.ctx.storage.sql.exec("DELETE FROM queue_matches WHERE match_id=?", matchId);
  }

  /** Queued entries (waiting, paused or in a claimed group) holding `player`. */
  private queuedCount(player: string): number {
    let count = 0;
    for (const entry of this.entries.values()) if (QUEUED.includes(entry.state) && entry.players.includes(player)) count++;
    return count;
  }
  private waitingCount(): number {
    let count = 0;
    for (const entry of this.entries.values()) if (entry.state === "waiting" || entry.state === "proposed") count++;
    return count;
  }

  // --- Housekeeping, on every call ---

  /** Ends queues past their wait (their sprout owed back) and forgets ended entries past their keep. */
  private tidy(now: number): void {
    for (const entry of [...this.entries.values()]) {
      if ((entry.state === "waiting" || entry.state === "paused") && now - entry.waiting_since >= QUEUE_RULES.waiting_ms) {
        this.change(entry, { state: "expired", ended_at: now, refund_due: entry.charged ? [...entry.players] : [], refunded: false });
      } else if (ENDED.includes(entry.state) && entry.ended_at !== null && now - entry.ended_at >= QUEUE_RULES.kept_ms && !entry.refund_due.length) {
        this.forget(entry.entry_id);
      }
    }
    if (this.entries.size > QUEUE_RULES.max_entries) {
      const ended = [...this.entries.values()].filter(entry => ENDED.includes(entry.state) && !entry.refund_due.length).sort((a, b) => (a.ended_at ?? 0) - (b.ended_at ?? 0));
      for (const entry of ended.slice(0, this.entries.size - QUEUE_RULES.max_entries)) this.forget(entry.entry_id);
    }
    // A pair let go is looked at again once its avoid is over: the waiting entries of its players are fresh again.
    const freed = new Set<string>();
    for (const [pair, until] of this.avoided) if (until <= now) { this.avoided.delete(pair); this.ctx.storage.sql.exec("DELETE FROM queue_avoid WHERE pair=?", pair); pair.split("|").forEach(id => freed.add(id)); }
    if (freed.size) for (const entry of this.entries.values()) if (entry.state === "waiting" && entry.players.some(id => freed.has(id))) this.fresh.add(entry.entry_id);
    this.sweepRecent(now);
  }
  /** Partners met longer ago than QUEUE_RULES.recent_ms count for nothing: their rows go, and the table keeps at most max_recent players. */
  private sweepRecent(now: number): void {
    if (now - this.recentSwept < QUEUE_RULES.recent_sweep_ms) return;
    this.recentSwept = now;
    this.ctx.storage.sql.exec("DELETE FROM queue_recent WHERE at <= ?", now - QUEUE_RULES.recent_ms);
    this.ctx.storage.sql.exec("DELETE FROM queue_recent WHERE player IN (SELECT player FROM queue_recent ORDER BY at DESC LIMIT -1 OFFSET ?)", QUEUE_RULES.max_recent);
    for (const [player, row] of this.recent) if (!Object.values(row).some(at => now - at < QUEUE_RULES.recent_ms)) this.recent.delete(player);
    while (this.recent.size > QUEUE_RULES.max_recent) this.recent.delete(this.recent.keys().next().value!);
  }
  private forget(entryId: string): void {
    const entry = this.entries.get(entryId);
    if (entry) this.unindex(entry);
    this.entries.delete(entryId);
    this.ctx.storage.sql.exec("DELETE FROM queue_entries WHERE entry_id=?", entryId);
  }

  // --- Calls from queue/routes.ts ---

  /**
   * A join: a new entry, or the one this idempotency key made already (held), or the waiting entry with the same players
   * and levels (merged), or a refusal past the limit or the mode's size. `ended`: the key's entry has since been left or
   * ended, so a late retry does not queue again.
   */
  enter(mode: QueueMode, join: QueueJoin, now: number): JoinAnswer {
    this.tidy(now);
    const answer = (kind: JoinAnswer["kind"], entryId: string): JoinAnswer => ({ kind, entry_id: entryId, view: this.view(join.players[0], now) });
    const held = this.entries.get(join.entry_id);
    if (held) {
      // The same key for other levels is a different request, not a retry.
      if ([...held.levels].sort().join(",") !== [...join.levels].sort().join(",")) return answer("reused", held.entry_id);
      return answer(ENDED.includes(held.state) ? "ended" : "held", held.entry_id);
    }
    const players = [...join.players].sort().join(","), boards = [...join.boards].sort().join(",");
    for (const entry of this.entries.values()) {
      if (QUEUED.includes(entry.state) && [...entry.players].sort().join(",") === players && [...entry.boards].sort().join(",") === boards) return answer("merged", entry.entry_id);
    }
    if (join.replayed) return answer("reused", join.entry_id);
    if (join.players.length < 1 || join.players.length > Math.min(2, seatsOf(mode) - 1)) return answer("full", join.entry_id);
    if (join.players.some(player => this.queuedCount(player) >= QUEUE_RULES.limit)) return answer("limit", join.entry_id);
    if (this.waitingCount() >= QUEUE_RULES.max_waiting) return answer("full", join.entry_id);
    this.put({ entry_id: join.entry_id, players: [...join.players], levels: [...join.levels], boards: [...join.boards], fj: join.fj, ...(join.abilities ? { abilities: true as const } : {}), joined_at: now, waiting_since: now, last_seen: now,
      state: "waiting", charged: join.charged, energy_key: join.energy_key, match_id: null, matched_at: null, ended_at: null, refund_due: [], refunded: false }, false);
    return answer("joined", join.entry_id);
  }

  /** `player`'s entries as the app shows them, and the work this call found due: refunds owed and matches to settle. */
  view(player: string, now: number, refunds: number = QUEUE_RULES.refund_batch, settles: number = QUEUE_RULES.settle_batch): QueueView {
    this.tidy(now);
    const mine = [...this.entries.values()].filter(entry => entry.players.includes(player));
    // The poll the app already makes says its player is online; kept in memory only (no row written, no extra request). An evicted object forgets it and the entry reads offline until the next read.
    for (const entry of mine) if (entry.state === "waiting") entry.last_seen = now;
    return { entries: this.shown(mine, player, now), limit: QUEUE_RULES.limit, paused: mine.some(entry => entry.state === "paused"), dirty: this.dirty(now),
      refunds: this.refundsDue(player, refunds), settles: this.settlesDue(now, settles) };
  }

  /** Something to claim: an entry not looked at yet, or a claim whose lease ran out (its entries can't be left until it is taken up). */
  private dirty(now: number): boolean {
    if (this.fresh.size > 0) return true;
    for (const match of this.matches.values()) if (match.state === "proposed" && match.lease_until <= now) return true;
    return false;
  }

  /** The queue sweep's share (leaderboards/operator.ts): more refunds and settles than a request takes. */
  sweep(now: number, share = 1): { refunds: QueueRefund[]; settles: QueueSettle[]; dirty: boolean } {
    this.tidy(now);
    // `share`: modes swept in the same Worker request, each taking its part of the batches.
    return { refunds: this.refundsDue(null, Math.ceil(QUEUE_RULES.sweep_refunds / share)), settles: this.settlesDue(now, Math.ceil(QUEUE_RULES.sweep_settles / share)), dirty: this.dirty(now) };
  }

  /**
   * A leave: a queued entry ends with its sprout owed back; a matched one is no longer listed; anything ended answers gone.
   * `queuedOnly` (a Save levels, which only means to leave the line): a match made meanwhile stays listed for its player to open.
   */
  leave(player: string, entryId: string, now: number, queuedOnly = false): LeaveAnswer {
    this.tidy(now);
    const answer = (status: LeaveAnswer["status"], refunds: QueueRefund[] = []): LeaveAnswer =>
      ({ status, refunds, entries: this.shown([...this.entries.values()].filter(entry => entry.players.includes(player)), player, now), limit: QUEUE_RULES.limit });
    const entry = this.entries.get(entryId);
    if (!entry || !entry.players.includes(player)) return answer("unknown");
    if (entry.state === "proposed") return answer("matching");
    if (entry.state === "waiting" || entry.state === "paused") {
      return answer("left", this.end(entry, now));
    }
    if (entry.state === "matched" && !entry.dismissed && !queuedOnly) this.change(entry, { dismissed: true });
    return answer("gone", entry.refund_due.map(id => ({ entry_id: entryId, player: id, energy_key: entry.energy_key })));
  }

  /** A queued entry ends with its sprouts owed back. */
  private end(entry: QueueEntry, now: number): QueueRefund[] {
    const due = entry.charged ? [...entry.players] : [];
    this.change(entry, { state: "left", match_id: null, ended_at: now, refund_due: due, refunded: false });
    return due.map(id => ({ entry_id: entry.entry_id, player: id, energy_key: entry.energy_key }));
  }

  /** The two are no party any more (left, unfriended or blocked): their queued entry ends like a leave. A proposed one is marked, as its match may have read the party already. */
  split(a: string, b: string, now: number): QueueRefund[] {
    this.tidy(now);
    return [...this.entries.values()].filter(entry => QUEUED.includes(entry.state) && entry.players.includes(a) && entry.players.includes(b)).flatMap(entry => {
      if (entry.state !== "proposed") return this.end(entry, now);
      this.change(entry, { split: true });
      return [];
    });
  }

  /** The entries of a claimed match whose party split since the claim: asked last, before anyone is seated. */
  splitEntries(matchId: string): string[] {
    return this.matches.get(matchId)?.entries.filter(id => this.entries.get(id)?.split) ?? [];
  }

  /** Accept on a matched entry's card: the player counts as having answered at the settle. Repeats change nothing. */
  accept(player: string, entryId: string): "accepted" | "gone" | "unknown" {
    const entry = this.entries.get(entryId);
    if (!entry || !entry.players.includes(player)) return "unknown";
    const match = entry.state === "matched" && !entry.dismissed && entry.match_id ? this.matches.get(entry.match_id) : undefined;
    if (!match) return "gone";
    if (!(match.accepted ?? []).includes(player)) this.putMatch({ ...match, accepted: [...(match.accepted ?? []), player] });
    return "accepted";
  }

  /** Refunds that landed: each player comes off its entry's list, and the entry reads refunded once the last one is in. Repeats change nothing. */
  refunded(landed: { entry_id: string; player: string }[]): void {
    for (const { entry_id, player } of landed) {
      const entry = this.entries.get(entry_id);
      if (!entry?.refund_due.includes(player)) continue;
      const rest = entry.refund_due.filter(id => id !== player);
      this.change(entry, { refund_due: rest, refunded: rest.length === 0 });
    }
  }

  /**
   * The best group for the freshest look, claimed under a lease, or null when nobody can meet. A claim whose lease ran
   * out comes first, again with its own id (tries counted; past QUEUE_RULES.tries it comes back `exhausted`).
   */
  claim(mode: QueueMode, now: number, shut: readonly string[] = []): QueueProposal | null {
    this.tidy(now);
    for (const match of this.matches.values()) {
      if (match.state !== "proposed" || match.lease_until > now) continue;
      // Out of tries: the Worker looks for the game it may have made and finishes the match, or lets it go (never refunded and made again).
      if (match.tries >= QUEUE_RULES.tries) {
        // Bounded: each look backs it off by a lease (so it leaves the head of the line), and past the cap the group is let go.
        if ((match.looks ?? 0) >= QUEUE_RULES.exhausted_looks) { this.abandon(match, now); continue; }
        const looked = { ...match, lease_until: now + QUEUE_RULES.lease_ms, looks: (match.looks ?? 0) + 1 };
        this.putMatch(looked);
        return { ...this.proposal(looked), exhausted: true };
      }
      const resumed = { ...match, lease_until: now + QUEUE_RULES.lease_ms, tries: match.tries + 1 };
      this.putMatch(resumed);
      return this.proposal(resumed);
    }
    const score = (entry: QueueEntry) => now - entry.joined_at + (entry.fj ? QUEUE_RULES.fj_bonus_ms : 0)
      + (entry.last_seen !== undefined && now - entry.last_seen < QUEUE_RULES.online_window_ms ? QUEUE_RULES.online_bonus_ms : 0);
    // A level that cannot be created now (`shut`) is matched by nobody; its entries wait, or meet on another.
    const candidate = (entry: QueueEntry): Candidate => ({ entry_id: entry.entry_id, players: entry.players, boards: entry.boards.filter(board => !shut.includes(board)), score: score(entry) });
    const cost = (a: readonly string[], b: readonly string[]) => {
      let total = 0;
      for (const one of a) for (const other of b) if ((this.recent.get(one)?.[other] ?? 0) > now - QUEUE_RULES.recent_ms) total += QUEUE_RULES.recent_penalty_ms;
      return total;
    };
    const blocked = (a: readonly string[], b: readonly string[]) => a.some(one => b.some(other => (this.avoided.get(pairOf(one, other)) ?? 0) > now));
    const anchors = [...this.fresh].map(id => this.entries.get(id)).filter((entry): entry is QueueEntry => entry?.state === "waiting")
      .sort((a, b) => score(b) - score(a) || (a.entry_id < b.entry_id ? -1 : 1)).slice(0, QUEUE_RULES.scan);
    for (const anchor of anchors) {
      const pool = new Set<string>();
      for (const board of anchor.boards) for (const id of this.byBoard.get(board) ?? []) pool.add(id);
      const candidates = [...pool].map(id => this.entries.get(id)).filter((entry): entry is QueueEntry => entry?.state === "waiting").map(candidate);
      const group = bestGroup(candidate(anchor), candidates, seatsOf(mode), cost, blocked, QUEUE_RULES.candidates);
      if (!group) { this.fresh.delete(anchor.entry_id); continue; }
      const chosen = group.map(each => this.entries.get(each.entry_id)!);
      const matchId = hex(16), board = pickBoard(sharedBoards(group), matchId);
      if (!board) { this.fresh.delete(anchor.entry_id); continue; }
      // Friend rooms: the newest join (whose queue tap made the match, so is online now) hosts and plays first. Duels: two sides of two.
      const players = mode === "duel" ? duelSeats(chosen) : [...chosen].sort((a, b) => b.joined_at - a.joined_at || (a.entry_id < b.entry_id ? -1 : 1)).flatMap(entry => entry.players);
      if (!players || players.length !== seatsOf(mode)) { this.fresh.delete(anchor.entry_id); continue; }
      const match: QueueMatch = { match_id: matchId, board, level: levelOf(board), entries: chosen.map(entry => entry.entry_id), players, invite: newInvite(),
        masks: [randomToken(16), randomToken(16)], created_at: now, lease_until: now + QUEUE_RULES.lease_ms, tries: 1, state: "proposed" };
      this.ctx.storage.transactionSync(() => {
        this.putMatch(match);
        for (const entry of chosen) this.change(entry, { state: "proposed", match_id: matchId });
      });
      return this.proposal(match);
    }
    return null;
  }

  /** A claim that stayed exhausted: its entries end like an expiry with no match, each sprout owed back, and the match goes. No game is made. */
  private abandon(match: QueueMatch, now: number): void {
    this.ctx.storage.transactionSync(() => {
      for (const id of match.entries) {
        const entry = this.entries.get(id);
        if (entry?.state === "proposed") this.change(entry, { state: "expired", match_id: null, ended_at: now, refund_due: entry.charged ? [...entry.players] : [], refunded: false });
      }
      this.dropMatch(match.match_id);
    });
  }

  /** The group's game is made: its entries are matched and their sprouts kept; partners and waits are noted. */
  finish(matchId: string, made: Made, now: number): boolean | "again" {
    const match = this.matches.get(matchId);
    if (!match) return false;
    // A repeat for a match already finished (a retry taking up the same claim) is "again": true, but nothing new to tell the players.
    if (match.state === "matched") return "again";
    const chosen = match.entries.map(id => this.entries.get(id)).filter((entry): entry is QueueEntry => !!entry);
    this.ctx.storage.transactionSync(() => {
      this.putMatch({ ...match, state: "matched", matched_at: now, ...made });
      for (const entry of chosen) {
        // A leave can't reach a proposed entry (409 queue_matching), so each is still proposed here.
        this.change(entry, { state: "matched", matched_at: now, charged: false });
        const others = match.players.filter(id => !entry.players.includes(id));
        for (const player of entry.players) this.noteRecent(player, others, now);
        this.noteWait(match.board, now - entry.joined_at);
      }
    });
    return true;
  }

  /**
   * The group can't be made now: blocked pairs are noted (and not grouped again), players at a games cap have their
   * queues paused, players who are gone lose theirs, a party that no longer counts (`split`) leaves with its sprouts
   * owed back, and everyone else waits again, looked at afresh.
   */
  release(matchId: string, note: ReleaseNote, now: number): boolean {
    const match = this.matches.get(matchId);
    if (!match || match.state !== "proposed") return false;
    const pause = new Set(note.pause ?? []), drop = new Set(note.drop ?? []), lock = new Set(note.lock ?? []), split = new Set(note.split ?? []);
    const avoid: [string, string, number][] = (note.avoid ?? []).map(([a, b]) => [a, b, now + QUEUE_RULES.avoid_ms]);
    // No cause named: the group's own pairs sit out a while, so the next request does not claim the same group again.
    if (!avoid.length && !pause.size && !drop.size && !lock.size && !split.size) {
      const sides = match.entries.map(id => this.entries.get(id)?.players ?? []);
      sides.forEach((one, index) => sides.slice(index + 1).forEach(other => one.forEach(a => other.forEach(b => avoid.push([a, b, now + QUEUE_RULES.retry_avoid_ms])))));
    }
    this.ctx.storage.transactionSync(() => {
      for (const [a, b, until] of avoid) {
        const pair = pairOf(a, b), kept = Math.max(until, this.avoided.get(pair) ?? 0);
        this.avoided.set(pair, kept);
        this.ctx.storage.sql.exec("INSERT OR REPLACE INTO queue_avoid VALUES (?,?)", pair, kept);
      }
      if (this.avoided.size > QUEUE_RULES.max_avoid) {
        const oldest = [...this.avoided].sort((a, b) => a[1] - b[1]).slice(0, this.avoided.size - QUEUE_RULES.max_avoid);
        for (const [pair] of oldest) { this.avoided.delete(pair); this.ctx.storage.sql.exec("DELETE FROM queue_avoid WHERE pair=?", pair); }
      }
      for (const id of match.entries) {
        const entry = this.entries.get(id);
        if (!entry || entry.state !== "proposed") continue;
        if (entry.players.some(player => drop.has(player))) {
          this.change(entry, { state: "left", match_id: null, ended_at: now, refund_due: [], refunded: false });
          // Dropped players are deleted accounts: their ids go too.
          for (const player of entry.players) if (drop.has(player)) this.strip(this.entries.get(id)!, player, now);
        }
        else if (split.has(id) || entry.split) this.end(entry, now);
        else if (entry.players.some(player => lock.has(player))) this.unlock(entry, now);
        else this.change(entry, { state: entry.players.some(player => pause.has(player)) ? "paused" : "waiting", match_id: null });
      }
      // A player at a cap: every other waiting queue of theirs in this mode waits paused too, keeping its place.
      for (const entry of [...this.entries.values()]) if (entry.state === "waiting" && entry.players.some(player => pause.has(player))) this.change(entry, { state: "paused" });
      this.dropMatch(matchId);
    });
    return true;
  }

  /** An entry whose player lost Full Journey: its paid levels go; with none left it ends like a leave, its sprout owed back. */
  private unlock(entry: QueueEntry, now: number): void {
    const keep = entry.boards.map((_, index) => index).filter(index => { const adapter = boardChapter(entry.boards[index]); return !adapter || !paid(adapter); });
    if (keep.length) this.change(entry, { state: "waiting", match_id: null, boards: keep.map(index => entry.boards[index]), levels: keep.map(index => entry.levels[index]) });
    else this.end(entry, now);
  }

  /** `player` is under the cap again: their paused queues wait again. */
  unpause(player: string): number {
    let count = 0;
    for (const entry of [...this.entries.values()]) if (entry.state === "paused" && entry.players.includes(player)) { this.change(entry, { state: "waiting" }); count++; }
    return count;
  }

  /**
   * A match past QUEUE_RULES.match_ms, settled from who answered (`answered`: players who played their part, plus whoever tapped Accept). Everyone
   * answered: done. Otherwise whoever answered waits again first (old joined_at) while under the limit, and the silent
   * side's queues end with nothing given back. A dismissed entry is never queued again.
   */
  settle(matchId: string, answered: string[], now: number): boolean {
    const match = this.matches.get(matchId);
    if (!match || match.state !== "matched" || now - (match.matched_at ?? match.created_at) < QUEUE_RULES.match_ms) return false;
    const chosen = match.entries.map(id => this.entries.get(id)).filter((entry): entry is QueueEntry => !!entry && entry.match_id === matchId && entry.state === "matched");
    const said = [...answered, ...(match.accepted ?? [])];
    const answeredBy = (entry: QueueEntry) => entry.players.every(player => said.includes(player));
    // An entry a deletion took out (erase) counts as silent, so whoever answered still waits again.
    const everyone = chosen.length === match.entries.length && chosen.every(answeredBy);
    this.ctx.storage.transactionSync(() => {
      for (const entry of chosen) {
        if (everyone) this.change(entry, { state: "done", ended_at: now });
        else if (answeredBy(entry) && !entry.dismissed && entry.players.every(player => this.queuedCount(player) < QUEUE_RULES.limit)) {
          this.change(entry, { state: "waiting", waiting_since: now, match_id: null, matched_at: null, dismissed: undefined });
        } else this.change(entry, { state: answeredBy(entry) ? "done" : "expired", ended_at: now, refund_due: [], refunded: false });
      }
      this.dropMatch(matchId);
    });
    return true;
  }

  // --- Account deletion ---

  /** A name gone from view (display-names.ts clearRooms): matches already made drop the copy their card shows. */
  unname(player: string): void {
    for (const match of this.matches.values()) {
      const seat = match.players.indexOf(player);
      if (match.state === "matched" && seat >= 0 && match.labels?.[seat]) this.putMatch({ ...match, labels: match.labels.map((label, index) => index === seat ? null : label) });
    }
  }

  /**
   * A deleted account (Player.finalizeErasure): its id leaves every row. A claim still proposed is left to release(),
   * which drops the player and lets everyone else wait again. A made match stays for the others until it settles.
   * A partner in a party entry that was still queued is owed their sprout. Safe to repeat.
   */
  erase(player: string, now: number): void {
    this.ctx.storage.transactionSync(() => {
      for (const entry of [...this.entries.values()]) if (entry.state !== "proposed" && entry.players.includes(player)) this.strip(entry, player, now);
      for (const match of [...this.matches.values()]) {
        if (match.state !== "matched" || !match.players.includes(player)) continue;
        // The seat stays, empty; without `known` and `labels` the others' cards show neither its id nor its name.
        this.putMatch({ ...match, players: match.players.map(id => id === player ? "" : id), accepted: match.accepted?.filter(id => id !== player), known: undefined, labels: undefined });
      }
      for (const pair of [...this.avoided.keys()]) {
        if (!pair.split("|").includes(player)) continue;
        this.avoided.delete(pair);
        this.ctx.storage.sql.exec("DELETE FROM queue_avoid WHERE pair=?", pair);
      }
      this.recent.delete(player);
      this.ctx.storage.sql.exec("DELETE FROM queue_recent WHERE player=?", player);
      // From the table, not the in-memory copy, which holds only the newest rows.
      for (const row of this.ctx.storage.sql.exec<{ player: string; data: string }>("SELECT player, data FROM queue_recent WHERE instr(data, ?) > 0", player).toArray()) {
        const partners = JSON.parse(row.data) as Record<string, number>;
        delete partners[player];
        if (this.recent.has(row.player)) this.recent.set(row.player, partners);
        this.ctx.storage.sql.exec("UPDATE queue_recent SET data=? WHERE player=?", JSON.stringify(partners), row.player);
      }
    });
  }

  /** Takes `player` out of an entry: alone on it, the entry goes; else the partner keeps it, a queued one ending with their sprout owed back. */
  private strip(entry: QueueEntry, player: string, now: number): void {
    const others = entry.players.filter(id => id !== player);
    if (!others.length) return this.forget(entry.entry_id);
    const queued = entry.state === "waiting" || entry.state === "paused";
    this.change(entry, { players: others, ...(queued
      ? { state: "left", ended_at: now, refund_due: entry.charged ? others : [], refunded: false }
      : { refund_due: entry.refund_due.filter(id => id !== player) }) });
  }

  // --- Shapes ---

  private proposal(match: QueueMatch): QueueProposal {
    return { match_id: match.match_id, board: match.board, level: match.level, players: [...match.players], invite: match.invite, masks: [...match.masks], tries: match.tries,
      entries: match.entries.map(id => { const entry = this.entries.get(id); return { entry_id: id, players: [...(entry?.players ?? [])], ...(entry?.abilities ? { abilities: true as const } : {}) }; }) };
  }

  private refundsDue(player: string | null, limit: number): QueueRefund[] {
    const due: QueueRefund[] = [];
    const add = (entry: QueueEntry, ids: readonly string[]) => { for (const id of ids) if (due.length < limit) due.push({ entry_id: entry.entry_id, player: id, energy_key: entry.energy_key }); };
    const owing = [...this.entries.values()].filter(entry => entry.refund_due.length > 0);
    if (player) for (const entry of owing) if (entry.refund_due.includes(player)) add(entry, [player]);
    for (const entry of owing) add(entry, entry.refund_due.filter(id => id !== player));
    return due;
  }

  private settlesDue(now: number, limit: number): QueueSettle[] {
    return [...this.matches.values()].filter(match => match.state === "matched" && now - (match.matched_at ?? match.created_at) >= QUEUE_RULES.match_ms).slice(0, limit)
      .map(match => ({ match_id: match.match_id, board: match.board, players: [...match.players], ...(match.room_id ? { room_id: match.room_id } : {}), ...(match.duel_id ? { duel_id: match.duel_id } : {}) }));
  }

  private shortestWait(boards: readonly string[]): number {
    let best = -1;
    for (const board of boards) {
      const ring = this.waits.get(board);
      if (!ring?.length) continue;
      const seconds = Math.round(median(ring) / 1000);
      if (best < 0 || seconds < best) best = seconds;
    }
    return best;
  }

  private shown(mine: QueueEntry[], player: string, now: number): ShownEntry[] {
    const rank = (entry: QueueEntry) => QUEUED.includes(entry.state) ? 0 : entry.state === "matched" ? 1 : 2;
    const listed = mine.filter(entry => QUEUED.includes(entry.state) || (entry.state === "matched" && !entry.dismissed)
      || (entry.state === "expired" && entry.ended_at !== null && now - entry.ended_at < QUEUE_RULES.shown_ms));
    listed.sort((a, b) => rank(a) - rank(b) || b.joined_at - a.joined_at || (a.entry_id < b.entry_id ? -1 : 1));
    return listed.slice(0, QUEUE_RULES.max_shown).map(entry => {
      const state = entry.state === "proposed" ? "waiting" : entry.state as ShownEntry["state"];
      const shown: ShownEntry = { entry_id: entry.entry_id, state, refunded: entry.refunded, levels: [...entry.levels], shortest_wait_s: this.shortestWait(entry.boards),
        party: entry.players.length === 2, members: [...entry.players] };
      const match = entry.state === "matched" && entry.match_id ? this.matches.get(entry.match_id) : undefined;
      if (match) shown.match = { match_id: match.match_id, level: match.level, board: match.board, room_id: match.room_id ?? "", duel_id: match.duel_id ?? "",
        members: this.membersFor(match, entry, player), expires_in_ms: Math.max(0, (match.matched_at ?? match.created_at) + QUEUE_RULES.match_ms - now), ...this.partnerName(match, player) };
      return shown;
    });
  }

  /**
   * Who a match card shows: the player's own entry, and in a friend room the partner as the room names them (its
   * stand-in, v2/public-room.ts, or a friend's own id), so no stranger's id reaches a phone. A duel's other players show on the duel itself.
   */
  private membersFor(match: QueueMatch, entry: QueueEntry, player: string): string[] {
    if (!match.room_id) return [...entry.players];
    const host = match.players[0] === player;
    // Two friends see each other as friends do: by id, so the card names them as the friends list does.
    return [player, match.known ? match.players[host ? 1 : 0] : match.masks[host ? 1 : 0]];
  }

  /** A friend room's partner's name as a stranger may see it (shownName again, so a block list update hides it), or nothing. */
  private partnerName(match: QueueMatch, player: string): { partner_name?: string } {
    if (!match.room_id || match.known || !match.labels) return {};
    const name = shownName(match.labels[match.players[0] === player ? 1 : 0]);
    return name === null ? {} : { partner_name: name };
  }

  private noteRecent(player: string, partners: readonly string[], now: number): void {
    const kept = { ...(this.recent.get(player) ?? {}) };
    for (const partner of partners) kept[partner] = now;
    const newest = Object.entries(kept).filter(([, at]) => now - at < QUEUE_RULES.recent_ms).sort((a, b) => b[1] - a[1]).slice(0, QUEUE_RULES.recent_keep);
    const row = Object.fromEntries(newest);
    this.recent.set(player, row);
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO queue_recent VALUES (?,?,?)", player, JSON.stringify(row), now);
  }

  private noteWait(board: string, waited: number): void {
    const ring = [...(this.waits.get(board) ?? []), Math.max(0, waited)].slice(-QUEUE_RULES.waits_keep);
    this.waits.set(board, ring);
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO queue_waits VALUES (?,?)", board, JSON.stringify(ring));
  }
}
