import { DurableObject } from "cloudflare:workers";
import { answerWhileBlank, openLazyStorage } from "../lazy-storage";
import type { ChapterKey } from "../v2/chapter-types";
import { BoardRewardLedger, REWARD_LEDGER_SCHEMA, openRewardSync, type RewardDelivery, type RewardGrant, type RewardSink } from "./rewards";
import { KEPT_RANKED, MAX_CHECKED, MAX_REPLAY_BYTES, MAX_REPORTERS, MAX_REVIEW, MAX_UNCHECKED, MAX_WAITING_PER_MEMBER, REVIEW_REASONS, TOP_PLACES, compareRuns, holdsFor, strictlyFirst } from "./rules";
import type { LeaderboardRun } from "./run";
import { samePair, type PairKeys } from "./pair-accounts";
import { keptLook, servedLook, type PairLooks } from "./run-looks";
import { keptReactions, type BoardReactions } from "./run-reactions";
import type { Look } from "../pollen/catalog";
import { emptyView, type BoardRow, type BoardView } from "./view";
import { FLAGGED_TABLE, FlaggedRuns, type FlaggedReplay, type FlaggedRun } from "./flagged-runs";
import { fail, type Outcome } from "../protocol";
import { DuelStore, type DuelAction, type DuelReplayWork, type FinishProof, type RunCopyWork } from "../duels/store";
import type { PayoutShown } from "../duels/payout-receipt";
import { announceDuelNews } from "../duels/news";
import { duelRunChecksOn } from "../duels/turn-hook";
import { replaySplits } from "../duels/ticks";
import { beatsOurRun, type OurRunView } from "./our-run";
/** Run copy rooms one board hands the sweep at a time (duels/their-run-sweep.ts). */
const MAX_COPY_SWEEP = 32;
import { BoardProofs, LEGACY_PROOF_TABLE, PROOF_TABLE, encodeProof, sentProof } from "./proofs";
import type { Duel, Ghost, ProgressNote, SideRoom } from "../duels/model";

/**
 * One chapter version's board, one Durable Object named by its board key.
 *
 * An entry is a finished together run, at most one live entry per pair (pair-accounts.ts samePair: the same two
 * players, or the same two platform accounts while the platform rule keyed it), in one state:
 * - "checking": waits for the account check (eligible null), then the replay check;
 * - "review": passed the replay and waits for a person (`holds` says why);
 * - "ranked": counts. Only ranked runs push anyone down or earn anything.
 * The room's final checkpoint is kept raw beside a run waiting for its replay
 * in the shared blob format (proofs.ts, lb_proof_blobs), where the replay job reads it. Once the replay passes it moves
 * to lb_replays in the shared blob format (blob-codec.ts) and stays only while
 * the run waits for a person or ranks in the top 10; every other way out
 * deletes it (rank, drop, forget). Settled runs leave a short tombstone
 * (lb_outcomes) so a retried submission of the same run never comes back; a run
 * pushed out of the full checked pool was never judged and leaves none, so its
 * retry may enter again.
 *
 * A run that fails the replay check is dropped like any other and also kept,
 * with its replay, for a person to look at (flagged-runs.ts).
 *
 * Every write is one synchronous transaction, so out-of-order and repeated
 * calls are safe: a verdict names the proof hash it checked and is ignored
 * when the entry has moved on.
 *
 * The chapter version's duels live here too, in their own tables
 * (duels/store.ts). While duel run checks are on (DUEL_RUN_CHECKS), their
 * finished runs go to the same replay job: pending
 * work lists them after the board's own (once each, when a run is both), and
 * every verdict is offered to both.
 */
export type SubmitStatus = "checking" | "known" | "not_placed" | "busy" | "crowded" | "ineligible";
/**
 * `rev`: the member's settings revision (member.ts) the name came from; an older one never overwrites it. A row stored before every name showed may still hold `show`, which nothing reads.
 * `look`: what the member wore when the run finished (run-looks.ts), kept only when not the default.
 */
export type Member = { id: string | null; name: string | null; rev?: number; look?: Look };
export type MemberChoice = { name: string | null; rev: number };
type EntryData = {
  finished_at: string; chapter: ChapterKey; simulation_version: number; members: [Member, Member];
  eligible: boolean | null; holds: string[]; reports: string[]; gold: boolean; submitted_at: number;
  /** The pair's platform accounts as one key (pair-accounts.ts), from a post while the platform rule was on. Kept in the JSON, not a column, so older code reads the row as before. */
  account_key?: string;
  /** The app the posting request named ("<version> <channel>"), for a failed run's listing. In the JSON as `account_key` is. */
  app?: string;
  /** Both players' reactions on the run (run-reactions.ts), served beside its replay. In the JSON as `account_key` is. */
  reactions?: BoardReactions;
};
type EntryRow = { entry_id: string; pair_key: string; state: "checking" | "review" | "ranked"; ticks: number; finished_ms: number; data: string };
type Entry = Omit<EntryRow, "data"> & { data: EntryData };
/** Our run's row without its body. */
type OurRunRow = Pick<OurRunView, "entry_id" | "ticks" | "replay_hash"> & { members: [Member, Member] };
export type StandingWork = { entry_id: string; members: (string | null)[]; finished_ms: number };
/** `checkpoint` is the stored JSON text, passed on unparsed so the Worker spends no CPU on it. */
export type ReplayWork = { entry_id: string; chapter: ChapterKey; simulation_version: number; ticks: number; proof_hash: string; byte_length: number; body: string };
/** `rewards`: players whose earned items this board changed, only when asked for (rewards.ts). */
/** `copies`: rooms whose duel run copy is due to go or to hear of an erasure (duels/store.ts), present only when there are some. */
export type PendingWork = { standing: StandingWork[]; replay: (ReplayWork | DuelReplayWork)[]; rewards?: RewardDelivery[]; copies?: RunCopyWork[] };
export type StandingResult = { entry_id: string; eligible: boolean; reason: string; members: MemberChoice[] };
export type Verdict = { entry_id: string; proof_hash: string; valid: boolean; measured_ticks: number; reason: string };
export type RankedNote = { entry_id: string; members: string[] };
export type ReviewItem = { entry_id: string; state: string; rank: number | null; ticks: number; finished_at: string; holds: string[]; reports: number };
/** A kept replay: the tagged body (blob-codec.ts), the canonical checkpoint's length and its SHA-256 (the proof hash the replay job checked). */
export type KeptReplay = { proof_hash: string; byte_length: number; body: Uint8Array };

/** A stored final checkpoint is at most this long (SQLite keeps a value under 2 MB). */
export const MAX_PROOF_CHARS = 1_900_000;
/** Replay work handed out per call, by checkpoint length. */
export const MAX_REPLAY_CHARS = 4_000_000;
/** Tombstones kept, newest first. */
const MAX_OUTCOMES = 512;

const SCHEMA = [
  "CREATE TABLE IF NOT EXISTS lb_entries (entry_id TEXT PRIMARY KEY, pair_key TEXT NOT NULL, state TEXT NOT NULL, ticks INTEGER NOT NULL, finished_ms INTEGER NOT NULL, data TEXT NOT NULL)",
  LEGACY_PROOF_TABLE,
  PROOF_TABLE,
  "CREATE TABLE IF NOT EXISTS lb_outcomes (entry_id TEXT PRIMARY KEY, outcome TEXT NOT NULL, at INTEGER NOT NULL)",
  "CREATE TABLE IF NOT EXISTS lb_replays (entry_id TEXT PRIMARY KEY, proof_hash TEXT NOT NULL, byte_length INTEGER NOT NULL, body BLOB NOT NULL)",
  // Our run (our-run.ts): at most one row (slot 1), the owner's run with its replay as a tagged blob body and both members as its entry keeps them (ids for erasure, names, looks).
  "CREATE TABLE IF NOT EXISTS lb_our_run (slot INTEGER PRIMARY KEY, entry_id TEXT NOT NULL, ticks INTEGER NOT NULL, members TEXT NOT NULL, proof_hash TEXT NOT NULL, byte_length INTEGER NOT NULL, body BLOB NOT NULL)",
  // Our run's reactions, when it has any: its entry row may go while Our run stays. A table of its own so older code writes lb_our_run as before.
  "CREATE TABLE IF NOT EXISTS lb_our_run_reactions (slot INTEGER PRIMARY KEY, entry_id TEXT NOT NULL, data TEXT NOT NULL)",
  REWARD_LEDGER_SCHEMA,
  FLAGGED_TABLE
];

export class LeaderboardBoard extends DurableObject<Env> {
  private readonly rewards: RewardSink & BoardRewardLedger;
  private readonly duels: DuelStore;
  private readonly proofs: BoardProofs;
  private readonly flagged: FlaggedRuns;
  /** Our run's row as last read (null: none kept), undefined until read; every write forgets it, so a rolled back write never lingers. */
  private ourRunRow: OurRunRow | null | undefined;
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.rewards = new BoardRewardLedger(ctx.storage);
    // A duel that moved past a milestone tells its other players over the live socket (duels/news.ts), after the reply.
    // Duel run checks are read from this object's own CONFIG at each call (duels/turn-hook.ts duelRunChecksOn).
    this.duels = new DuelStore(ctx.storage, news => ctx.waitUntil(announceDuelNews(env, news)), () => duelRunChecksOn(env));
    this.proofs = new BoardProofs(ctx.storage);
    this.flagged = new FlaggedRuns(ctx.storage);
    ctx.blockConcurrencyWhile(async () => openLazyStorage(this, ctx.storage, "lb_entries", () => { for (const sql of SCHEMA) ctx.storage.sql.exec(sql); openRewardSync(ctx.storage); }));
  }

  /**
   * Takes a finished run that might place. Returns what became of it and the
   * board as anyone sees it now. `checked`: the account check, run by the
   * poster only after this board answered "crowded" (submit.ts).
   */
  /**
   * `owner`: the owner's player id (owner.ts), or null. An owner run that would become Our run (our-run.ts) enters even
   * when ten ranked runs beat it, so the replay check sees it; and the owner's fastest ranked run here, when it beats
   * Our run (one checked before Our run could move), becomes Our run now. The new run is judged as ever.
   */
  async submit(board: string, run: LeaderboardRun, checked?: StandingResult, owner: string | null = null): Promise<{ status: SubmitStatus; view: BoardView }> {
    // Encoded where the room was read when it came from a turn (run.ts roomRun); a run posted again brings it raw.
    // Compression is async, so outside the transaction.
    const proof = run.proof ?? await encodeProof(run.checkpoint!);
    const status = this.ctx.storage.transactionSync((): SubmitStatus => {
      if (owner !== null && run.members.includes(owner)) this.ourRunFromRanked(owner);
      if (this.outcome(run.entry_id) || this.entry(run.entry_id)) return "known";
      if (proof.byte_length > MAX_PROOF_CHARS) return "not_placed";
      const timed = { ticks: run.ticks, finished_ms: run.finished_ms, entry_id: run.entry_id };
      const all = this.entries();
      const ranked = all.filter(entry => entry.state === "ranked").sort(compareRuns);
      const mine = all.filter(entry => samePair(keysOf(entry), run));
      // One entry per pair: a run no better than the pair's own ranked or waiting run never enters.
      if (mine.some(entry => compareRuns(entry, timed) <= 0)) return "not_placed";
      const others = ranked.filter(entry => !samePair(keysOf(entry), run));
      if (others.length >= TOP_PLACES && compareRuns(timed, others[TOP_PLACES - 1]) > 0 && !beatsOurRun(owner, run.members, run.ticks, this.ourRun()?.ticks ?? null)) return "not_placed";
      if (checked && (!checked.eligible || checked.entry_id !== run.entry_id)) return "ineligible";
      const waiting = all.filter(entry => entry.state === "checking" && !samePair(keysOf(entry), run));
      // A player already waiting in MAX_WAITING_PER_MEMBER other pairs' runs posts no more until those are checked.
      if (run.members.some(id => waiting.filter(entry => entry.data.members.some(member => member.id === id)).length >= MAX_WAITING_PER_MEMBER)) return "busy";
      if (!checked) {
        // Unchecked runs never push anyone out; the poster checks the accounts and posts again.
        if (waiting.filter(entry => entry.data.eligible === null).length >= MAX_UNCHECKED) return "crowded";
      } else {
        const pool = waiting.filter(entry => entry.data.eligible === true).sort(compareRuns);
        if (pool.length >= MAX_CHECKED) {
          if (compareRuns(timed, pool[pool.length - 1]) > 0) return "busy";
          // No tombstone: the pushed out run was never judged, so its retry may come back.
          this.drop(pool[pool.length - 1].entry_id, null);
        }
      }
      for (const older of mine) if (older.state !== "ranked") this.drop(older.entry_id, "superseded");
      const members: [Member, Member] = [withLook({ id: run.members[0], name: null }, run.looks?.[0]), withLook({ id: run.members[1], name: null }, run.looks?.[1])];
      if (checked) members.forEach((member, index) => choose(member, checked.members[index]));
      const reactions = keptReactions(run.reactions);
      const data: EntryData = { ...(reactions ? { reactions } : {}), finished_at: run.finished_at, chapter: run.chapter, simulation_version: run.simulation_version, members,
        eligible: checked ? true : null, holds: [], reports: [], gold: false, submitted_at: Date.now(), ...(run.account_key ? { account_key: run.account_key } : {}), ...(run.app ? { app: run.app } : {}) };
      this.ctx.storage.sql.exec("INSERT INTO lb_entries VALUES (?,?,?,?,?,?)", run.entry_id, run.pair_key, "checking", run.ticks, run.finished_ms, JSON.stringify(data));
      this.proofs.put(run.entry_id, proof);
      return "checking";
    });
    return { status, view: this.view(board) };
  }

  /** The board as anyone sees it. */
  view(board: string): BoardView {
    const ranked = this.ranked().slice(0, TOP_PLACES), replays = this.replayHashes(ranked.map(entry => entry.entry_id));
    const top: BoardRow[] = ranked.map((entry, index) => ({
      rank: index + 1, entry_id: entry.entry_id, ticks: entry.ticks, finished_on: entry.data.finished_at.slice(0, 10),
      names: shownNames(entry.data.members), gold_leaf: index === 0 && entry.data.gold, replay_hash: replays.get(entry.entry_id) ?? null, looks: shownLooks(entry.data.members) }));
    const checking = this.entries().filter(entry => entry.state !== "ranked").map(entry => entry.entry_id).sort();
    const our = this.ourRun();
    return { schema_version: 1, board, top, checking, ...(our ? { our_run: { entry_id: our.entry_id, ticks: our.ticks, replay_hash: our.replay_hash, names: shownNames(our.members), looks: shownLooks(our.members) } } : {}) };
  }

  /** A top 10 run's kept replay, or Our run's (our-run.ts), or null for any other run, with the board as anyone sees it now. Reads only. */
  replay(board: string, entryId: string): { replay: KeptReplay | null; view: BoardView; reactions?: BoardReactions } {
    const view = this.view(board);
    const row = view.top.find(item => item.entry_id === entryId);
    let kept = row?.replay_hash ? this.ctx.storage.sql.exec<{ proof_hash: string; byte_length: number; body: ArrayBuffer }>("SELECT proof_hash,byte_length,body FROM lb_replays WHERE entry_id=?", entryId).toArray()[0] : undefined;
    if (!kept && view.our_run?.entry_id === entryId) kept = this.ourRunBody();
    const reactions = kept ? this.reactionsOf(entryId) : undefined;
    return { replay: kept ? { proof_hash: kept.proof_hash, byte_length: kept.byte_length, body: new Uint8Array(kept.body) } : null, view, ...(reactions ? { reactions } : {}) };
  }

  /** A run's reactions, from its entry row or, for Our run once that row is gone, Our run's own. */
  private reactionsOf(entryId: string): BoardReactions | undefined {
    const entry = this.entry(entryId);
    if (entry) return entry.data.reactions;
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_our_run_reactions WHERE entry_id=?", entryId).toArray()[0];
    return row ? JSON.parse(row.data) as BoardReactions : undefined;
  }

  /**
   * What the replay job still has to do here: account checks first, then replays of eligible runs, and with
   * `rewardLimit` up to that many players whose earned items to deliver (rewards.ts deliveries).
   */
  async pendingWork(maxChars = MAX_REPLAY_CHARS, rewardLimit = 0, now = Date.now()): Promise<PendingWork> {
    // Raw runs from before the blob format are encoded once, so only the blob form is ever sent.
    this.dropBroken(await this.proofs.convertLegacy());
    // Old flagged runs go here too, so an unread list still empties.
    this.flagged.expire(now);
    const standing: StandingWork[] = [], replay: (ReplayWork | DuelReplayWork)[] = [];
    let chars = 0;
    for (const entry of this.entries().filter(item => item.state === "checking").sort(compareRuns)) {
      if (entry.data.eligible === null) { standing.push({ entry_id: entry.entry_id, members: [entry.data.members[0].id, entry.data.members[1].id], finished_ms: entry.finished_ms }); continue; }
      const size = this.proofs.size(entry.entry_id);
      if (size === null || chars + size > maxChars) continue;
      const proof = this.proofs.get(entry.entry_id)!;
      chars += size;
      replay.push({ entry_id: entry.entry_id, chapter: entry.data.chapter, simulation_version: entry.data.simulation_version, ticks: entry.ticks, ...sentProof(proof) });
    }
    // A duel run the board hands out too goes once; its verdict reaches both.
    replay.push(...this.duels.pending(Math.max(0, maxChars - chars), new Set(replay.map(item => item.entry_id))));
    const copies = this.duels.copiesDue(now, MAX_COPY_SWEEP);
    return { standing, replay, ...(rewardLimit > 0 ? { rewards: this.rewards.deliveries(rewardLimit) } : {}), ...(copies.length ? { copies } : {}) };
  }

  /** With `rewardLimit`, up to that many marked players and their items (rewards.ts deliveries), so a call that changed rewards hands them out with no request of its own. */
  private rewardsAsked(rewardLimit: number): { rewards?: RewardDelivery[] } {
    return rewardLimit > 0 ? { rewards: this.rewards.deliveries(rewardLimit) } : {};
  }

  /** How the players' own Players answered: each answered mark goes and each failed one moves back, unless a newer change came since (rewards.ts delivered). */
  rewardsDelivered(done: { player_id: string; seq: number }[], failed: { player_id: string; seq: number }[] = []): void {
    this.ctx.storage.transactionSync(() => this.rewards.delivered(done, failed));
  }

  /** Account check results. An ineligible run is dropped; an eligible one keeps each member's name. Returns the work left and the board now. */
  async standings(board: string, results: StandingResult[], maxChars = MAX_REPLAY_CHARS): Promise<{ work: PendingWork; view: BoardView }> {
    this.ctx.storage.transactionSync(() => {
      for (const result of results) {
        const entry = this.entry(result.entry_id);
        if (!entry || entry.state !== "checking" || entry.data.eligible !== null) continue;
        if (!result.eligible) { this.drop(entry.entry_id, "ineligible"); continue; }
        entry.data.eligible = true;
        entry.data.members.forEach((member, index) => choose(member, result.members[index]));
        this.save(entry);
      }
    });
    return { work: await this.pendingWork(maxChars), view: this.view(board) };
  }

  /**
   * Replay verdicts. A verdict counts only for a checking, eligible entry whose
   * stored proof it checked. A failed replay or a measured time other than the
   * claimed one drops the run, which is also
   * kept for a person (flagged-runs.ts). A passed run waits for a person when it holds
   * (rules.ts holdsFor, against `developerBest`, null when unknown), else ranks
   * at once. Returns the runs that ranked.
   *
   * The stored proof of a run that may rank or wait for a person is already
   * in the blob format, so the same body becomes its replay, kept only once
   * the run ranks or waits, and only when it is still the proof the verdict
   * checked.
   *
   * `owner`: the owner's player id (owner.ts), or null. A passed run of the owner's pair, at its claimed time, that
   * beats Our run becomes Our run (our-run.ts) before it ranks or waits, with its own copy of the replay.
   */
  async verdicts(board: string, verdicts: Verdict[], developerBest: number | null, rewardLimit = 0, owner: string | null = null): Promise<{ ranked: RankedNote[]; view: BoardView; rewards?: RewardDelivery[]; duels?: string[] }> {
    const ranked: RankedNote[] = [], replays = await this.encodeKeepable(verdicts, owner);
    this.ctx.storage.transactionSync(() => {
      for (const verdict of verdicts) {
        const entry = this.entry(verdict.entry_id);
        const proofHash = this.proofs.hash(verdict.entry_id);
        if (!entry || entry.state !== "checking" || entry.data.eligible !== true || proofHash === null || proofHash !== verdict.proof_hash) continue;
        const encoded = replays.get(entry.entry_id), replay = encoded?.proof_hash === proofHash ? encoded : undefined;
        // The job could not judge it (its build lacks the chapter, or the check broke): a person looks.
        if (!verdict.valid && REVIEW_REASONS.includes(verdict.reason)) { this.toReview(entry, [verdict.reason], replay); continue; }
        if (!verdict.valid || verdict.measured_ticks !== entry.ticks) { this.flag(entry, verdict); this.drop(entry.entry_id, "failed"); continue; }
        if (replay) this.offerOurRun(entry, replay, owner);
        const first = this.ranked().find(item => !samePair(keysOf(item), keysOf(entry)));
        const holds = holdsFor(entry.ticks, developerBest, first ? first.ticks : null);
        if (holds.length) { this.toReview(entry, holds, replay); continue; }
        const note = this.rank(board, entry, replay);
        if (note) ranked.push(note);
      }
    });
    const duels = this.duels.verdicts(verdicts, Date.now());
    return { ranked, view: this.view(board), ...this.rewardsAsked(rewardLimit), ...(duels.length ? { duels } : {}) };
  }

  /**
   * A new duel or ghost race on this chapter version (duels/store.ts create); null while the board is full of open ones.
   * A race against a run on this board gets the run's time after each turn from its kept replay here (Ghost.splits).
   */
  /** A new race against Our run races the owner's run kept here, or is refused ("ghost_not_found") while there is none. */
  async duelCreate(duel: Duel): Promise<Duel | null | "ghost_not_found"> {
    if (duel.kind === "ghost" && duel.ghost?.source === "developer" && !this.duels.holds(duel.duel_id)) {
      const ours = await this.ourRunGhost(duel);
      return ours ? this.duels.create({ ...duel, ghost: ours }, Date.now()) : "ghost_not_found";
    }
    const splits = await this.ghostSplits(duel);
    return this.duels.create(splits ? { ...duel, ghost: { ...duel.ghost!, splits } } : duel, Date.now());
  }
  /** The duels named, settled to now. Unknown ids are left out. `reader`: whose read it is, left out of the news. */
  duelRead(ids: string[], reader?: string): Duel[] { return this.duels.read(ids, Date.now(), reader ?? null); }
  /** A player's accept, Not now, leave or room claim on one duel. */
  duelAct(duelId: string, action: DuelAction): Outcome<{ duel: Duel; room?: SideRoom }> { return this.duels.act(duelId, action, Date.now()); }
  /** A turn accepted in one of the duel's rooms; the finishing turn of a friend run brings its final checkpoint. `actor`: whose turn it was. */
  /** `covered`: the turn's partner, told by the room's own hint (duels/news.ts sendTurnHints), so left out of the news here. */
  duelProgress(duelId: string, note: ProgressNote, proof?: FinishProof, actor?: string, covered?: string): Promise<Outcome<Duel>> { return this.duels.progress(duelId, note, Date.now(), proof, actor ?? null, covered ?? null); }
  /** A player's label or list pause on the public duels named here (duels/public-routes.ts). Returns how many changed. */
  /**
   * The player in `slot` of a top-10 run, for a profile read (profile.ts board ref): only a member the row names
   * (the same rule that puts names on the row) and only a run the board lists. Null for any other run or slot. Reads only.
   */
  profileMember(entryId: string, slot: number): string | null {
    const entry = this.ranked().slice(0, TOP_PLACES).find(item => item.entry_id === entryId);
    const member = entry && (slot === 0 || slot === 1) ? entry.data.members[slot] : null;
    return member && member.name && member.id !== null && shownNames(entry!.data.members) !== null ? member.id : null;
  }
  duelPublicPlayer(player: string, ids: string[], label: string | null): number { return this.duels.publicPlayer(player, ids, label, Date.now()); }
  /** Keeps a final duel's pay as one player's read showed it, once (duels/payout-receipt.ts). Returns whether it was kept. */
  duelReceipt(duelId: string, player: string, shown: PayoutShown): boolean { return this.duels.receipt(duelId, player, shown); }
  /** The rooms that answered the run copy sweep (duels/their-run-sweep.ts). */
  runCopiesDone(done: RunCopyWork[]): void { this.duels.copiesDone(done); }

  /** A person's answer on a run waiting for review: approve ranks it, reject drops it. */
  review(board: string, entryId: string, approve: boolean, rewardLimit = 0): { done: boolean; ranked: RankedNote | null; view: BoardView; rewards?: RewardDelivery[] } {
    let done = false, ranked: RankedNote | null = null;
    this.ctx.storage.transactionSync(() => {
      const entry = this.entry(entryId);
      if (!entry || entry.state !== "review") return;
      done = true;
      if (approve) { entry.data.holds = []; ranked = this.rank(board, entry); }
      else this.drop(entryId, "rejected");
    });
    return { done, ranked, view: this.view(board), ...this.rewardsAsked(rewardLimit) };
  }

  /**
   * A run found fake, in any state: it goes, with every reward it earned. Players
   * it pushed down keep theirs; runs that move up into the top 10, or to a
   * strict first place, earn what that place earns.
   */
  strike(board: string, entryId: string, rewardLimit = 0): { done: boolean; promoted: RankedNote[]; view: BoardView; rewards?: RewardDelivery[] } {
    let done = false;
    const promoted: RankedNote[] = [];
    this.ctx.storage.transactionSync(() => {
      // A run already gone (superseded, pushed out) still loses what it earned.
      const revoked = this.rewards.revokeEntry(entryId) > 0, present = this.entry(entryId) !== null;
      done = revoked || present || this.outcome(entryId);
      if (!done) return;
      this.drop(entryId, "struck");
      if (this.ourRun()?.entry_id === entryId) this.dropOurRun();
      const ranked = this.ranked();
      ranked.slice(0, TOP_PLACES).forEach((entry, index) => { if (this.award(board, entry, index, ranked)) promoted.push(noteOf(entry)); });
    });
    return { done, promoted, view: this.view(board), ...this.rewardsAsked(rewardLimit) };
  }

  /** A player's report of a ranked or reviewed run; each player counts once. Returns the number of reporters. */
  report(entryId: string, reporter: string): number | null {
    return this.ctx.storage.transactionSync(() => {
      const entry = this.entry(entryId);
      if (!entry || entry.state === "checking") return null;
      if (!entry.data.reports.includes(reporter) && entry.data.reports.length < MAX_REPORTERS) { entry.data.reports.push(reporter); this.save(entry); }
      return entry.data.reports.length;
    });
  }

  /** The runs a person should look at: waiting for review, or reported; and `flagged`, the runs that failed their replay. */
  reviewList(): { entries: ReviewItem[]; flagged: FlaggedRun[] } {
    const ranked = this.ranked();
    const entries = this.entries().filter(entry => entry.state === "review" || entry.data.reports.length > 0).map(entry => ({
      entry_id: entry.entry_id, state: entry.state, rank: entry.state === "ranked" ? ranked.findIndex(item => item.entry_id === entry.entry_id) + 1 : null,
      ticks: entry.ticks, finished_at: entry.data.finished_at, holds: entry.data.holds, reports: entry.data.reports.length }));
    return { entries, flagged: this.flagged.list() };
  }

  /** A flagged run's replay, for a person to watch, or null. */
  flaggedReplay(entryId: string): FlaggedReplay | null { return this.flagged.replay(entryId); }

  /** A player's current display name, on every run of theirs here. Returns how many runs changed and the board now. */
  setMember(board: string, player: string, name: string | null, rev: number): { changed: number; view: BoardView } {
    const changed = this.ctx.storage.transactionSync(() => {
      let count = 0;
      for (const entry of this.entries()) {
        let touched = false;
        for (const member of entry.data.members) {
          if (member.id === player && choose(member, { name, rev })) touched = true;
        }
        if (touched) { this.save(entry); count++; }
      }
      // Our run shows names by the same rule, so it follows the same name.
      const our = this.ourRun();
      if (our && our.members.reduce((touched, member) => (member.id === player && choose(member, { name, rev })) || touched, false)) {
        this.ctx.storage.sql.exec("UPDATE lb_our_run SET members=? WHERE slot=1", JSON.stringify(our.members));
        this.ourRunRow = undefined;
        count++;
      }
      return count;
    });
    return { changed, view: this.view(board) };
  }

  /** Account erasure: the player's waiting runs go, their ranked runs keep only the pair's time ("A pair") with no replay and without the player's look (the partner keeps theirs), and their rewards here go. */
  forget(board: string, player: string): { changed: number; view: BoardView; copies: RunCopyWork[] } {
    const changed = this.ctx.storage.transactionSync(() => {
      let count = 0;
      for (const entry of this.entries()) {
        if (!entry.data.members.some(member => member.id === player)) continue;
        count++;
        if (entry.state !== "ranked") { this.drop(entry.entry_id, "forgotten"); continue; }
        for (const member of entry.data.members) if (member.id === player) { member.id = null; member.name = null; delete member.look; }
        // The account key came from the player's platform link: it goes with their id.
        delete entry.data.account_key;
        // The replay goes, so its reactions do too.
        delete entry.data.reactions;
        this.save(entry);
        this.ctx.storage.sql.exec("DELETE FROM lb_replays WHERE entry_id=?", entry.entry_id);
        // The pair key was a hash of both ids; a random one keeps the row without them.
        this.ctx.storage.sql.exec("UPDATE lb_entries SET pair_key=? WHERE entry_id=?", crypto.randomUUID(), entry.entry_id);
      }
      this.rewards.forgetPlayer(player);
      this.flagged.forgetPlayer(player);
      // Our run goes with either player's account: the board has none until the owner's next run here.
      if (this.ourRun()?.members.some(member => member.id === player)) { this.dropOurRun(); count++; }
      return count + this.duels.forgetPlayer(player, Date.now());
    });
    // The rooms of this player's friend duels, told of the erasure now (duels/their-run-sweep.ts); the hourly sweep retries any left.
    return { changed, view: this.view(board), copies: this.duels.copiesFor(player, MAX_COPY_SWEEP) };
  }

  /** What a player earned here (rewards.ts). */
  rewardsFor(player: string): RewardGrant[] { return this.rewards.rewardsFor(player); }

  /** Ranks a run that passed every check, inside the caller's transaction, keeping `replay` when given. Null when it no longer reaches the top 10. */
  private rank(board: string, entry: Entry, replay?: KeptReplay): RankedNote | null {
    this.proofs.remove(entry.entry_id);
    const older = this.ranked().filter(item => samePair(keysOf(item), keysOf(entry)));
    const place = [...this.ranked().filter(item => !samePair(keysOf(item), keysOf(entry))), entry].sort(compareRuns).findIndex(item => item.entry_id === entry.entry_id);
    // Out of the top 10 now: it goes, and the pair keeps any run it already had.
    if (place >= TOP_PLACES) { this.drop(entry.entry_id, "not_placed"); return null; }
    entry.state = "ranked";
    this.save(entry);
    if (replay) this.keepReplay(entry.entry_id, replay);
    // The pair's older ranked run gives way; it keeps what it earned.
    for (const item of older) this.drop(item.entry_id, "superseded");
    const ranked = this.ranked();
    const index = ranked.findIndex(item => item.entry_id === entry.entry_id);
    this.award(board, entry, index, ranked);
    for (const below of ranked.slice(KEPT_RANKED)) this.drop(below.entry_id, "pushed_out");
    // Only a ranking moves runs down, so this is where a run below place 10 loses its replay.
    for (const below of ranked.slice(TOP_PLACES, KEPT_RANKED)) this.ctx.storage.sql.exec("DELETE FROM lb_replays WHERE entry_id=?", below.entry_id);
    return noteOf(entry);
  }

  /** Grants what place `index` earns, once. Returns whether the entry is in the top 10. */
  private award(board: string, entry: Entry, index: number, ranked: Entry[]): boolean {
    if (index >= TOP_PLACES) return false;
    const members = entry.data.members.filter(member => member.id !== null).map(member => member.id!);
    for (const member of members) this.rewards.grant(member, "top10_ribbon", board, entry.entry_id);
    if (index === 0 && !entry.data.gold && strictlyFirst(entry.ticks, ranked.slice(1))) {
      entry.data.gold = true;
      this.save(entry);
      for (const member of members) this.rewards.grant(member, "gold_leaf", board, entry.entry_id);
    }
    return true;
  }

  /** Keeps a run that failed its replay, before it is dropped. Inside the caller's transaction. */
  private flag(entry: Entry, verdict: Verdict): void {
    const proof = this.proofs.get(entry.entry_id), [a, b] = entry.data.members;
    if (!proof || a.id === null || b.id === null) return;
    this.flagged.keep(entry.entry_id, { pair: [{ id: a.id, name: a.name }, { id: b.id, name: b.name }], chapter: entry.data.chapter, simulation_version: entry.data.simulation_version,
      app: entry.data.app ?? null, finished_at: entry.data.finished_at, ticks: entry.ticks, measured_ticks: verdict.measured_ticks, reason: verdict.valid ? "time_mismatch" : verdict.reason }, proof);
  }

  /** Sends a run to a person, its waiting proof dropped and `replay`, when given, kept until their answer. A full review list gives up its slowest run for a faster one. */
  private toReview(entry: Entry, holds: string[], replay?: KeptReplay): void {
    this.proofs.remove(entry.entry_id);
    const pool = this.entries().filter(item => item.state === "review").sort(compareRuns);
    if (pool.length >= MAX_REVIEW) {
      if (compareRuns(entry, pool[pool.length - 1]) > 0) { this.drop(entry.entry_id, "review_full"); return; }
      this.drop(pool[pool.length - 1].entry_id, "review_full");
    }
    entry.state = "review";
    entry.data.holds = holds;
    this.save(entry);
    if (replay) this.keepReplay(entry.entry_id, replay);
  }

  /**
   * The tagged replay, at most MAX_REPLAY_BYTES, of each verdict that may keep
   * one: a waiting run whose stored proof it checked, that passed with its
   * claimed time or goes to a person, and that ten ranked runs do not all beat.
   * The stored proof is the replay's body as it is. Read before the
   * transaction, which checks all of it again.
   */
  /** A run that would become Our run (our-run.ts) keeps one even when ten ranked runs beat it. */
  private async encodeKeepable(verdicts: Verdict[], owner: string | null): Promise<Map<string, KeptReplay>> {
    // A verdict on a raw run from before the blob format (handed out before it was converted) finds it encoded.
    this.dropBroken(await this.proofs.convertLegacy(verdicts.map(verdict => verdict.entry_id)));
    const result = new Map<string, KeptReplay>(), ranked = this.ranked();
    for (const verdict of verdicts) {
      const entry = this.entry(verdict.entry_id);
      if (!entry || entry.state !== "checking" || entry.data.eligible !== true) continue;
      if (verdict.valid ? verdict.measured_ticks !== entry.ticks : !REVIEW_REASONS.includes(verdict.reason)) continue;
      const others = ranked.filter(item => !samePair(keysOf(item), keysOf(entry)));
      if (others.length >= TOP_PLACES && compareRuns(entry, others[TOP_PLACES - 1]) > 0 && !this.beatsOurRun(entry, owner)) continue;
      const proof = this.proofs.get(verdict.entry_id);
      if (!proof || proof.proof_hash !== verdict.proof_hash) continue;
      if (proof.body.byteLength <= MAX_REPLAY_BYTES) result.set(verdict.entry_id, proof);
    }
    return result;
  }
  /** Runs whose old raw proof no longer matched its hash: they can never be checked, so they go. */
  private dropBroken(ids: string[]): void {
    if (ids.length) this.ctx.storage.transactionSync(() => { for (const id of ids) this.drop(id, "failed"); });
  }
  private keepReplay(entryId: string, replay: KeptReplay): void {
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO lb_replays VALUES (?,?,?,?)", entryId, replay.proof_hash, replay.byte_length, replay.body);
  }
  /** A board ghost's time after each turn, read from the replay this board keeps for it, or null (none kept, or another run's). */
  private async ghostSplits(duel: Duel): Promise<number[] | null> {
    const ghost = duel.ghost;
    if (duel.kind !== "ghost" || ghost?.source !== "board" || !ghost.entry_id || !ghost.replay_hash || ghost.splits || this.duels.holds(duel.duel_id)) return null;
    let kept: { proof_hash: string; byte_length: number; body: ArrayBuffer } | undefined;
    try { kept = this.ctx.storage.sql.exec<{ proof_hash: string; byte_length: number; body: ArrayBuffer }>("SELECT proof_hash,byte_length,body FROM lb_replays WHERE entry_id=?", ghost.entry_id).toArray()[0]; }
    catch { return null; }
    return kept && kept.proof_hash === ghost.replay_hash ? replaySplits(new Uint8Array(kept.body), kept.byte_length, duel.steps, ghost.ticks) : null;
  }
  /** Our run's row without its body, read once per object and again after each write (our-run.ts). */
  private ourRun(): OurRunRow | null {
    if (this.ourRunRow === undefined) {
      const row = this.ctx.storage.sql.exec<{ entry_id: string; ticks: number; members: string; proof_hash: string }>("SELECT entry_id,ticks,members,proof_hash FROM lb_our_run WHERE slot=1").toArray()[0];
      this.ourRunRow = row ? { entry_id: row.entry_id, ticks: row.ticks, replay_hash: row.proof_hash, members: JSON.parse(row.members) as [Member, Member] } : null;
    }
    return this.ourRunRow;
  }
  private ourRunBody(): { proof_hash: string; byte_length: number; body: ArrayBuffer } | undefined {
    return this.ctx.storage.sql.exec<{ proof_hash: string; byte_length: number; body: ArrayBuffer }>("SELECT proof_hash,byte_length,body FROM lb_our_run WHERE slot=1").toArray()[0];
  }
  private beatsOurRun(entry: Entry, owner: string | null): boolean {
    return beatsOurRun(owner, entry.data.members.map(member => member.id), entry.ticks, this.ourRun()?.ticks ?? null);
  }
  /**
   * Keeps `entry`, with `replay`, as Our run when it is the owner's pair's and beats it. Inside the caller's transaction.
   * The one row is replaced whole, so the older Our run's replay copy goes in the same write (our-run.ts).
   */
  private offerOurRun(entry: Entry, replay: KeptReplay, owner: string | null): void {
    if (!this.beatsOurRun(entry, owner)) return;
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO lb_our_run VALUES (1,?,?,?,?,?,?)", entry.entry_id, entry.ticks, JSON.stringify(entry.data.members), replay.proof_hash, replay.byte_length, replay.body);
    if (entry.data.reactions) this.ctx.storage.sql.exec("INSERT OR REPLACE INTO lb_our_run_reactions VALUES (1,?,?)", entry.entry_id, JSON.stringify(entry.data.reactions));
    else this.ctx.storage.sql.exec("DELETE FROM lb_our_run_reactions");
    this.ourRunRow = undefined;
  }
  /** The owner's fastest ranked run here, with a kept replay, becomes Our run when it beats it. Inside the caller's transaction. */
  private ourRunFromRanked(owner: string): void {
    const best = this.ranked().find(entry => entry.data.members.some(member => member.id === owner));
    if (!best || !this.beatsOurRun(best, owner)) return;
    const kept = this.ctx.storage.sql.exec<{ proof_hash: string; byte_length: number; body: ArrayBuffer }>("SELECT proof_hash,byte_length,body FROM lb_replays WHERE entry_id=?", best.entry_id).toArray()[0];
    if (kept) this.offerOurRun(best, { proof_hash: kept.proof_hash, byte_length: kept.byte_length, body: new Uint8Array(kept.body) }, owner);
  }
  private dropOurRun(): void {
    this.ctx.storage.sql.exec("DELETE FROM lb_our_run");
    this.ctx.storage.sql.exec("DELETE FROM lb_our_run_reactions");
    this.ourRunRow = undefined;
  }
  /**
   * A race against Our run gets the owner's run kept here: its time, replay hash and entry id (so a phone fetches its
   * replay as it does a board run's), and its time after each turn from that replay. Null when none is kept.
   */
  private async ourRunGhost(duel: Duel): Promise<Ghost | null> {
    const our = this.ourRun(), kept = our ? this.ourRunBody() : undefined;
    if (!our || !kept || kept.proof_hash !== our.replay_hash) return null;
    const splits = await replaySplits(new Uint8Array(kept.body), kept.byte_length, duel.steps, our.ticks);
    // Its looks as the run finished (a view leaves them out while looks are off, model.ts ghostView); its names stay on the
    // board, where a name change and erasure reach them, as a board run's do.
    return { source: "developer", entry_id: our.entry_id, rank: null, ticks: our.ticks, names: null, replay_hash: our.replay_hash, looks: shownLooks(our.members), ...(splits ? { splits } : {}) };
  }
  /** Proof hash of each listed run that has a kept replay. */
  private replayHashes(ids: string[]): Map<string, string> {
    if (!ids.length) return new Map();
    const rows = this.ctx.storage.sql.exec<{ entry_id: string; proof_hash: string }>("SELECT entry_id,proof_hash FROM lb_replays WHERE entry_id IN (SELECT value FROM json_each(?))", JSON.stringify(ids)).toArray();
    return new Map(rows.map(row => [row.entry_id, row.proof_hash]));
  }

  private entries(): Entry[] {
    return this.ctx.storage.sql.exec<EntryRow>("SELECT entry_id,pair_key,state,ticks,finished_ms,data FROM lb_entries").toArray().map(row => ({ ...row, data: JSON.parse(row.data) as EntryData }));
  }
  private ranked(): Entry[] { return this.entries().filter(entry => entry.state === "ranked").sort(compareRuns); }
  private entry(id: string): Entry | null {
    const row = this.ctx.storage.sql.exec<EntryRow>("SELECT entry_id,pair_key,state,ticks,finished_ms,data FROM lb_entries WHERE entry_id=?", id).toArray()[0];
    return row ? { ...row, data: JSON.parse(row.data) as EntryData } : null;
  }
  private outcome(id: string): boolean { return this.ctx.storage.sql.exec("SELECT 1 FROM lb_outcomes WHERE entry_id=?", id).toArray().length > 0; }
  private save(entry: Entry): void {
    this.ctx.storage.sql.exec("UPDATE lb_entries SET state=?,data=? WHERE entry_id=?", entry.state, JSON.stringify(entry.data), entry.entry_id);
  }
  /** Removes a run, its proof and its replay, and leaves its tombstone (none for a null `outcome`). */
  private drop(id: string, outcome: string | null): void {
    this.ctx.storage.sql.exec("DELETE FROM lb_entries WHERE entry_id=?", id);
    this.proofs.remove(id);
    this.ctx.storage.sql.exec("DELETE FROM lb_replays WHERE entry_id=?", id);
    if (outcome === null) return;
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO lb_outcomes VALUES (?,?,?)", id, outcome, Date.now());
    this.ctx.storage.sql.exec("DELETE FROM lb_outcomes WHERE entry_id IN (SELECT entry_id FROM lb_outcomes ORDER BY at DESC, entry_id LIMIT -1 OFFSET ?)", MAX_OUTCOMES);
  }
}

/** Applies a name unless the member already holds a newer one. Returns whether anything changed. */
function choose(member: Member, choice: MemberChoice): boolean {
  if (member.rev !== undefined && choice.rev < member.rev) return false;
  const changed = member.name !== choice.name || member.rev !== choice.rev;
  Object.assign(member, choice);
  return changed;
}

/** Both names, when both players have one. */
function shownNames(members: [Member, Member]): string[] | null {
  const [a, b] = members;
  return a.name && b.name ? [a.name, b.name] : null;
}
/** A new member with the look they finished in, when it is one the board keeps. */
function withLook(member: Member, look: unknown): Member {
  const kept = keptLook(look);
  return kept ? { ...member, look: kept } : member;
}
/** Both looks in slot order, the default for a member with none; also on a hidden-name row. */
function shownLooks(members: [Member, Member]): PairLooks {
  return [servedLook(members[0].look), servedLook(members[1].look)];
}
/** The keys that say which pair an entry is (pair-accounts.ts samePair). */
function keysOf(entry: Entry): PairKeys {
  return entry.data.account_key ? { pair_key: entry.pair_key, account_key: entry.data.account_key } : { pair_key: entry.pair_key };
}
function noteOf(entry: Entry): RankedNote {
  return { entry_id: entry.entry_id, members: entry.data.members.filter(member => member.id !== null).map(member => member.id!) };
}

// A board nobody posted to answers reads as an empty board and stores nothing.
answerWhileBlank(LeaderboardBoard, {
  view: (board: string) => emptyView(board), replay: (board: string) => ({ replay: null, view: emptyView(board) }), pendingWork: async () => ({ standing: [], replay: [] }), standings: async (board: string) => ({ work: { standing: [], replay: [] }, view: emptyView(board) }),
  verdicts: async (board: string) => ({ ranked: [], view: emptyView(board) }), review: (board: string) => ({ done: false, ranked: null, view: emptyView(board) }),
  strike: (board: string) => ({ done: false, promoted: [], view: emptyView(board) }), report: () => null, reviewList: () => ({ entries: [], flagged: [] }), flaggedReplay: () => null, rewardsDelivered: () => undefined,
  setMember: (board: string) => ({ changed: 0, view: emptyView(board) }), forget: (board: string) => ({ changed: 0, view: emptyView(board), copies: [] }), rewardsFor: () => [],
  duelRead: () => [], duelAct: () => fail(404, "duel_not_found"), duelProgress: async () => fail(404, "duel_not_found"), runCopiesDone: () => undefined, duelPublicPlayer: () => 0, profileMember: () => null
});
