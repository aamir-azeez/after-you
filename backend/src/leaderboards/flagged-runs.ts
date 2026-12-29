import { FLAGGED_ALIKE_MS, FLAGGED_KEEP_MS, MAX_FLAGGED, MAX_REPLAY_BYTES } from "./rules";
import type { ChapterKey } from "../v2/chapter-types";
import type { EncodedProof } from "./proofs";

/**
 * Runs that failed the replay check, kept for a person to look at (table lb_flagged, one row a run, in the
 * board's object). Nothing here ranks, bans, strikes or tells the player anything: the run is dropped as ever.
 * At most MAX_FLAGGED a board (the oldest go first), gone after FLAGGED_KEEP_MS, and gone with either player's
 * account. A table of its own, so it never takes a place among the runs waiting for review and older code
 * simply leaves it alone. The replay is the run's stored proof as it was (proofs.ts).
 */
export const FLAGGED_TABLE = "CREATE TABLE IF NOT EXISTS lb_flagged (entry_id TEXT PRIMARY KEY, at INTEGER NOT NULL, player_a TEXT NOT NULL, player_b TEXT NOT NULL, data TEXT NOT NULL, proof_hash TEXT NOT NULL, byte_length INTEGER NOT NULL, body BLOB) WITHOUT ROWID";

/**
 * How a run failed, for the person reading (never a judgement): the claimed time is not the measured one; the
 * recording is edited or broken; or the replay job played it and disagreed.
 */
export type FailureKind = "claimed_time" | "recording" | "replay";
const RECORDING_REASONS = ["broken_chain", "malformed_checkpoint", "unfinished_run", "assisted_run"];
/** A reason is a code, then maybe the place it went wrong (leaderboard_replay_check.gd). */
export function failureKind(reason: string): FailureKind {
  const code = reason.split(" ")[0];
  return code === "time_mismatch" ? "claimed_time" : RECORDING_REASONS.includes(code) ? "recording" : "replay";
}

export type FlaggedFacts = {
  pair: [{ id: string; name: string | null }, { id: string; name: string | null }];
  chapter: ChapterKey; simulation_version: number; app: string | null;
  finished_at: string; ticks: number; measured_ticks: number; reason: string;
};
export type FlaggedRun = FlaggedFacts & { entry_id: string; failed_at: number; kind: FailureKind; has_replay: boolean };
export type FlaggedReplay = { chapter: ChapterKey; simulation_version: number; ticks: number; proof_hash: string; byte_length: number; body: Uint8Array };

export class FlaggedRuns {
  constructor(private readonly storage: DurableObjectStorage) {}

  /** Inside the caller's transaction. One row written, and one more deleted only when the board is at its cap. */
  keep(entryId: string, facts: FlaggedFacts, proof: EncodedProof, now = Date.now()): void {
    this.expire(now);
    this.storage.sql.exec("INSERT OR REPLACE INTO lb_flagged VALUES (?,?,?,?,?,?,?,?)", entryId, now, facts.pair[0].id, facts.pair[1].id,
      JSON.stringify(facts), proof.proof_hash, proof.byte_length, proof.body.byteLength <= MAX_REPLAY_BYTES ? proof.body : null);
    this.storage.sql.exec("DELETE FROM lb_flagged WHERE entry_id IN (SELECT entry_id FROM lb_flagged ORDER BY at DESC, entry_id LIMIT -1 OFFSET ?)", MAX_FLAGGED);
  }

  list(now = Date.now()): FlaggedRun[] {
    this.expire(now);
    return this.storage.sql.exec<{ entry_id: string; at: number; data: string; has_replay: number }>("SELECT entry_id,at,data,body IS NOT NULL AS has_replay FROM lb_flagged ORDER BY at DESC, entry_id").toArray()
      .map(row => { const facts = JSON.parse(row.data) as FlaggedFacts; return { entry_id: row.entry_id, failed_at: row.at, kind: failureKind(facts.reason), has_replay: row.has_replay === 1, ...facts }; });
  }

  replay(entryId: string, now = Date.now()): FlaggedReplay | null {
    this.expire(now);
    const row = this.storage.sql.exec<{ data: string; proof_hash: string; byte_length: number; body: ArrayBuffer | null }>("SELECT data,proof_hash,byte_length,body FROM lb_flagged WHERE entry_id=?", entryId).toArray()[0];
    if (!row?.body) return null;
    const { chapter, simulation_version, ticks } = JSON.parse(row.data) as FlaggedFacts;
    return { chapter, simulation_version, ticks, proof_hash: row.proof_hash, byte_length: row.byte_length, body: new Uint8Array(row.body) };
  }

  /** Account erasure: every flagged run the player was in goes whole. */
  forgetPlayer(player: string): void { this.storage.sql.exec("DELETE FROM lb_flagged WHERE player_a=? OR player_b=?", player, player); }

  expire(now: number): void { this.storage.sql.exec("DELETE FROM lb_flagged WHERE at<=?", now - FLAGGED_KEEP_MS); }
}

export type FlaggedListing = FlaggedRun & {
  board: string;
  /** Kept failed runs, on every board, naming the player of this pair who has most. */
  player_failures: number;
  /** Other pairs who failed the same way on this level and app version at about the same time: our bug is likely. */
  others_same_way: number;
};

/** Every board's flagged runs as a person reads them: repeat players first, then newest. */
export function flaggedListing(boards: readonly { board: string; flagged: readonly FlaggedRun[] }[]): FlaggedListing[] {
  const all = boards.flatMap(({ board, flagged }) => flagged.map(run => ({ board, ...run })));
  const failures = new Map<string, number>();
  for (const run of all) for (const player of run.pair) failures.set(player.id, (failures.get(player.id) ?? 0) + 1);
  const version = (app: string | null) => app?.split(" ")[0] ?? null;
  return all.map(run => {
    const mine = run.pair.map(player => player.id);
    const others = new Set(all.filter(other => other.board === run.board && other.kind === run.kind && other.simulation_version === run.simulation_version
      && version(other.app) === version(run.app) && Math.abs(other.failed_at - run.failed_at) <= FLAGGED_ALIKE_MS && !other.pair.some(player => mine.includes(player.id)))
      .map(other => other.pair.map(player => player.id).sort().join()));
    return { ...run, player_failures: Math.max(...mine.map(id => failures.get(id)!)), others_same_way: others.size };
  }).sort((a, b) => b.player_failures - a.player_failures || b.failed_at - a.failed_at);
}
