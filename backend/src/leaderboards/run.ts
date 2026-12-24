import { canonicalJson, digest, isObject } from "../protocol";
import { chapter } from "../v2/chapters";
import { nestedProof } from "../v2/checkpoint-chain";
import { timelineShares } from "../v2/open-turns";
import type { ChapterKey } from "../v2/chapter-types";
import type { CheckpointV2, RecordingV2 } from "../v2/protocol";
import type { EncodedProof } from "./proofs";
import type { MutationV2, RoomSnapshotV2 } from "../v2/room";
import { boardKey, knownBoard } from "./boards";
import { boardLooksOf, type PairLooks } from "./run-looks";
import type { BoardReactions } from "./run-reactions";

/** A finished together run as a board receives it. Never sent to a phone: it names both players. */
export type LeaderboardRun = {
  schema_version: 1; board: string; entry_id: string; pair_key: string; members: [string, string];
  ticks: number; finished_at: string; finished_ms: number; chapter: ChapterKey; simulation_version: number;
  /**
   * The room's final checkpoint: encoded (proofs.ts) when the room worked out the run (v2/room.ts turnRequest), so the
   * Worker never holds it, or raw, which the board encodes. Its proof nests every pair of the finishing branch, so it alone replays the run.
   */
  proof?: EncodedProof; checkpoint?: CheckpointV2;
  /** What each member wore when it finished, in `members` order, when the room handed it over while looks are on (run-looks.ts). */
  looks?: PairLooks;
  /** Both players' reactions on its turns, copied from the room when it has any (run-reactions.ts). */
  reactions?: BoardReactions;
  /** The pair's two platform accounts as one key, set by submit.ts postRun while the platform rule is on (pair-accounts.ts). */
  account_key?: string;
  /** The app the posting request named (app-status.ts clientLabel), kept only to read a failed run by. */
  app?: string;
};

const ENTRY_DOMAIN = "after-you leaderboard entry v1\n";
const PAIR_DOMAIN = "after-you leaderboard pair v1\n";

/**
 * A run's public id: a hash of its room and finishing branch. Both members can
 * work it out from their own room; nobody else learns the room from it.
 */
export async function entryId(roomId: string, branch: number): Promise<string> {
  const hex = await digest(`${ENTRY_DOMAIN}${roomId}\n${branch}`);
  return hex.slice(0, 32);
}

/** The pair's private key on a board: the same for both orders of the two players. Never published. */
export async function pairKey(a: string, b: string): Promise<string> {
  return digest(PAIR_DOMAIN + [a, b].sort().join("\n"));
}

/**
 * Every turn on the branch that reached `checkpoint`, walked back through its
 * nested proofs to the start: the ticks added up, whether any turn had catch
 * assistance, and whether every turn ran the same simulation version. Null
 * when the chain is broken or a turn's ticks are not whole. The board ranks a
 * whole unassisted run (runTicks); a duel times an unassisted run, finished
 * or not (duels/ticks.ts): `turns` holds each turn's share in play order and
 * `stages` each finished stage's time (stageShares), so a duel reads its time
 * after any number of stages.
 */
export function walkRun(checkpoint: CheckpointV2): { ticks: number; assisted: boolean; simulation_version: number; mixed: boolean; turns: number[]; stages: number[] } | null {
  let current: CheckpointV2 = checkpoint, ticks = 0, simulation = -1, assisted = false, mixed = false;
  // Walked from the last stage back: each stage's turns go in front, so `turns` and `stages` end in play order.
  const turns: number[] = [], stages: number[] = [];
  if (!Number.isSafeInteger(checkpoint.stage_index) || checkpoint.stage_index < 0) return null;
  for (let index = checkpoint.stage_index; index > 0; index--) {
    const proof = nestedProof(current);
    if (!proof || current.stage_index !== index) return null;
    for (const turn of proof.turns) {
      if (!Number.isSafeInteger(turn.duration_ticks) || turn.duration_ticks < 1) return null;
      if (turn.catch_assistance !== false) assisted = true;
      if (simulation === -1) simulation = turn.simulation_version;
      if (turn.simulation_version !== simulation) mixed = true;
    }
    const shares = stageShares(proof.turns);
    const stage = shares.reduce((sum, share) => sum + share, 0);
    ticks += stage;
    turns.unshift(...shares);
    stages.unshift(stage);
    current = proof.previous;
  }
  return current.stage_index === 0 && Number.isSafeInteger(ticks) ? { ticks, assisted, simulation_version: simulation, mixed, turns, stages } : null;
}

/**
 * Each turn's share of one stage's time, in play order. Carry-over turns overlap on one shared timeline: each counts
 * only the time it adds to it (timelineShares); turns from before open turns (no `handoff_tick`) count whole. Read by
 * walkRun from a nested proof and by an open turns room from its own stored turn headers (v2/room.ts duelProgress).
 */
export function stageShares(turns: readonly { duration_ticks: number; handoff_tick?: unknown }[]): number[] {
  const lengths = turns.map(turn => turn.duration_ticks);
  return turns.every(turn => Object.hasOwn(turn, "handoff_tick")) ? timelineShares(lengths) : lengths;
}

/** Ticks of every turn on the finishing branch, or null when the chain is not a whole, unassisted run. */
export function runTicks(checkpoint: CheckpointV2, stages: number): { ticks: number; simulation_version: number } | null {
  if (checkpoint.stage_index !== stages) return null;
  const walked = walkRun(checkpoint);
  return walked && !walked.assisted && !walked.mixed ? { ticks: walked.ticks, simulation_version: walked.simulation_version } : null;
}

/**
 * The run a turn reply finished, or null. Only a standalone room's final turn
 * with two players and no assisted turn finishes a run that can rank. The
 * receipt must still be the room's latest change: a retry answered with a room
 * that has moved on since says nothing about when this run finished.
 * `handed`: the pair's looks from the finishing commit; kept only when it is a whole pair.
 */
/** `encode`: the room's own encoder (v2/room.ts turnHooks), so the run carries `proof`; without it the run carries `checkpoint`. */
export async function finishedRun(mutation: MutationV2, handed?: unknown, encode?: (checkpoint: CheckpointV2) => Promise<EncodedProof>): Promise<LeaderboardRun | null> {
  const { receipt, room } = mutation;
  if (receipt.operation !== "turns") return null;
  if (receipt.accepted_revision !== room.revision || receipt.branch !== room.branch) return null;
  return roomRun(room, handed, encode);
}

/**
 * The run a finished standalone room holds, read from the room alone, or null. A finished room changes only by a
 * turn, a fork or a join (v2/room.ts write), so while it is still complete its `updated_at` is when its final turn
 * was accepted. Used by finishedRun and by a member posting the room's run again (routes.ts POST_PATH).
 */
/**
 * `posted`: an open turns room's run, its checkpoint nested again from a phone's own copy and checked by the room
 * (openRoomRun; v2/room.ts postedRun). The room alone holds only fingerprints of an open turns run, so it never posts
 * one from a turn; only a phone's post does, and only to a board this server knows.
 */
export async function roomRun(room: RoomSnapshotV2, handed?: unknown, encode?: (checkpoint: CheckpointV2) => Promise<EncodedProof>, posted = false): Promise<LeaderboardRun | null> {
  if (room.active_role !== "complete") return null;
  const host = room.host_id, guest = room.guest_id;
  if (!guest || guest === host) return null;
  let stages: number;
  try { const selected = chapter(room); if (!!selected.open_turns !== posted || (posted && !knownBoard(boardKey(room)))) return null; stages = selected.stages.length; } catch { return null; }
  const timed = runTicks(room.checkpoint, stages);
  const finished_ms = Date.parse(room.updated_at);
  if (!timed || !Number.isFinite(finished_ms)) return null;
  const looks = boardLooksOf(handed);
  return {
    schema_version: 1, board: boardKey(room), entry_id: await entryId(room.room_id, room.branch), pair_key: await pairKey(host, guest),
    members: [host, guest], ticks: timed.ticks, finished_at: room.updated_at, finished_ms,
    chapter: { level_id: room.level_id, level_version: room.level_version, definition_hash: room.definition_hash },
    simulation_version: timed.simulation_version, ...(encode ? { proof: await encode(room.checkpoint) } : { checkpoint: room.checkpoint }), ...(looks ? { looks } : {})
  };
}

/**
 * An open turns run as a phone posts it (WIRE.md section 10): `value`, the room's final checkpoint with every stage's
 * turns nested again (`proof: { checkpoint, turns }`), is a run only when each stage's checkpoint, less its proof, is
 * exactly the room's stored one (`lineage`, its pair rows in stage order), each turn passes `parse` (a whole packed turn
 * whose hash is its own) and hashes to that checkpoint's turn_hashes in order, and the chain ends at the chapter's
 * `initial` checkpoint. Answers the nested checkpoint, or null.
 */
export async function openRoomRun(value: unknown, lineage: readonly CheckpointV2[], initial: CheckpointV2, parse: (turn: unknown) => Promise<RecordingV2>): Promise<CheckpointV2 | null> {
  if (!lineage.length) return null;
  let current: unknown = value;
  for (let index = lineage.length; index > 0; index--) {
    if (!isObject(current)) return null;
    const { proof, ...flat } = current, stored = lineage[index - 1], hashes = stored.turn_hashes ?? [];
    if (canonicalJson(flat) !== canonicalJson(stored) || !isObject(proof) || Object.keys(proof).length !== 2 || !Array.isArray(proof.turns) || proof.turns.length !== hashes.length) return null;
    for (const [at, turn] of proof.turns.entries()) if ((await parse(turn)).recording_hash !== hashes[at]) return null;
    current = proof.checkpoint;
  }
  return canonicalJson(current) === canonicalJson(initial) ? value as CheckpointV2 : null;
}
