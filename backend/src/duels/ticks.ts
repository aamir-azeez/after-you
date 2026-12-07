import { decodeBlob } from "../blob-codec";
import { walkRun } from "../leaderboards/run";
import { RETRY_PENALTY_TICKS } from "./rules";
import type { CheckpointV2 } from "../v2/protocol";

/**
 * A duel side's time so far, counted in finished stages. Steps are stages: a stage's turns overlap on one shared
 * timeline (open turns, v2/open-turns.ts timelineShares) and their number varies, so the time moves when a stage
 * finishes and "2 of 3 steps" means two stages done. An open turns room adds a second for each retry and each extra
 * turn (stageProgress); a board run, a ghost and a published rules room carry none.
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
export type RunProgress = { steps: number; ticks: number; complete: boolean; splits: number[]; penalty: number; penalty_splits: number[] };

const whole = (value: unknown): value is number => typeof value === "number" && Number.isSafeInteger(value) && value >= 1;

/**
 * A stage's retries and extra turns, each one second on the pair's duel time (rules.ts RETRY_PENALTY_TICKS), all inside
 * `ticks`, the time that ranks and decides; `penalty` is how much of it they are, so the phone can show them apart and
 * the replay check can measure the run itself (store.ts keepProof). `extras[i]`: stage i's retries plus its turns
 * after the first; a stage without an entry has none.
 *
 * Retries on the phone are told by the phone (turn tries, never part of a recording), so a pair can hide them by not
 * sending the count; extra turns are read from the stage's own turns and cannot be hidden.
 */
export function stageProgress(times: readonly number[], stages: number, extras: readonly number[] = []): RunProgress | null {
  if (times.length > stages || !times.every(whole) || extras.length > times.length || !extras.every(count => Number.isSafeInteger(count) && count >= 0)) return null;
  const added = times.map((_time, at) => (extras[at] ?? 0) * RETRY_PENALTY_TICKS);
  const splits = runningTotals(times.map((time, at) => time + added[at]));
  const penalty_splits = runningTotals(added), ticks = splits.at(-1) ?? 0, penalty = penalty_splits.at(-1) ?? 0;
  return Number.isSafeInteger(ticks) ? { steps: times.length, ticks, complete: times.length === stages, splits, penalty, penalty_splits } : null;
}

/**
 * Whether `penalty` can stand for a side of `steps` stages timed at `ticks`: one whole, never falling total per stage
 * ending at `penalty`, which is more than nothing and less than the time. The phone shows the part of the time that
 * the stages it compares hold from these.
 */
export function validPenalty(penalty_splits: unknown, penalty: unknown, steps: number, ticks: number): penalty_splits is number[] {
  return Array.isArray(penalty_splits) && typeof penalty === "number" && Number.isSafeInteger(penalty) && penalty > 0 && penalty < ticks && penalty_splits.length === steps && penalty_splits[steps - 1] === penalty &&
    penalty_splits.every((value, index) => typeof value === "number" && Number.isSafeInteger(value) && value >= 0 && (index === 0 || value >= penalty_splits[index - 1]));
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
