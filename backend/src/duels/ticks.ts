import { decodeBlob } from "../blob-codec";
import { walkRun } from "../leaderboards/run";
import type { CheckpointV2 } from "../v2/protocol";

/**
 * A duel side's time so far, counted in finished stages. Steps are stages: a stage's turns overlap on one shared
 * timeline (open turns, v2/open-turns.ts timelineShares) and their number varies, so the time moves when a stage
 * finishes and "2 of 3 steps" means two stages done. Retries on the phone never add.
 *
 * Read two ways, the same numbers either way:
 * - from a checkpoint whose proofs nest its turns (leaderboards/run.ts walkRun), as the Fastest pair board reads a
 *   finished run and as a kept board replay is read (replaySplits);
 * - from the stage times an open turns room works out from its own stored turn headers (v2/room.ts duelProgress,
 *   with run.ts stageShares), as its checkpoints nest nothing (stageProgress).
 * Every turn is unassisted: a duel's room refuses Forgiving catches (v2/room.ts), so a chain with an assisted turn
 * is not a duel run and reads null.
 *
 * `splits`: the time after each finished stage, one per step (the last is `ticks`), so a phone can set two sides
 * side by side after the same number of stages while one is ahead (model.ts Side.splits, Ghost.splits).
 */
export type RunProgress = { steps: number; ticks: number; complete: boolean; splits: number[] };

const whole = (value: unknown): value is number => typeof value === "number" && Number.isSafeInteger(value) && value >= 1;

/** Progress from each finished stage's time in play order, on a chapter of `stages` stages, or null when one is not whole. */
export function stageProgress(times: readonly number[], stages: number): RunProgress | null {
  if (times.length > stages || !times.every(whole)) return null;
  const splits = runningTotals(times);
  const ticks = splits.at(-1) ?? 0;
  return Number.isSafeInteger(ticks) ? { steps: times.length, ticks, complete: times.length === stages, splits } : null;
}

/** Progress for a room at `checkpoint` (its proofs nested) with `stages` stages, or null when the chain is not whole or has an assisted turn. */
export function runProgress(checkpoint: CheckpointV2, stages: number): RunProgress | null {
  if (checkpoint.stage_index > stages) return null;
  const walked = walkRun(checkpoint);
  return walked && !walked.assisted ? stageProgress(walked.stages, stages) : null;
}

/** Each step's ticks, added up step by step. */
export function runningTotals(steps: readonly number[]): number[] {
  let sum = 0;
  return steps.map(ticks => sum += ticks);
}

/** Whether `splits` can stand for a run of `steps` stages timed at `ticks`: one whole, rising total per stage ending at `ticks`. */
export function validSplits(splits: unknown, steps: number, ticks: number): splits is number[] {
  return Array.isArray(splits) && splits.length === steps && (steps === 0 ? ticks === 0 : splits[steps - 1] === ticks) &&
    splits.every((value, index) => whole(value) && (index === 0 || value > splits[index - 1]));
}

/**
 * A board run's time after each stage, read from its kept replay (the tagged blob body of its final checkpoint,
 * leaderboards/proofs.ts) in the board that made the race, so no request of its own. Null unless it is a whole
 * unassisted run of `stages` stages timed at `ticks`, the ghost's own time.
 */
export async function replaySplits(body: Uint8Array, byteLength: number, stages: number, ticks: number): Promise<number[] | null> {
  try {
    const bytes = await decodeBlob(body, byteLength);
    if (!bytes) return null;
    const progress = runProgress(JSON.parse(new TextDecoder().decode(bytes)) as CheckpointV2, stages);
    return progress?.complete && validSplits(progress.splits, stages, ticks) ? progress.splits : null;
  } catch { return null; }
}
