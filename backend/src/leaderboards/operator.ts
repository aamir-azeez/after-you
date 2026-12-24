import { ApiError, boundedJson, isObject, text } from "../protocol";
import type { WaitUntil } from "../room-limit";
import { sweepQueues } from "../queue/routes";
import { QUEUE_MODES, type QueueMode } from "../queue/rules";
import { JSON_HEADERS, json } from "../http";
import { flags } from "../flags";
import { boardKeys, developerBest, knownBoard } from "./boards";
import { MAX_REPLAY_CHARS, type PendingWork, type Verdict } from "./board";
import { leaderboardCaller } from "./job-token";
import { checkRun } from "./eligibility";
import { pooled } from "../room-inbox";
import { storeView } from "./view-cache";
import { ownerId } from "../owner";
import { MAX_REWARD_DELIVERIES, deliverRewards, type RewardBatch } from "./reward-delivery";
import { wardrobeOn } from "../pollen/features";
import { dropRunCopies } from "../duels/their-run-sweep";
import { errorCode, logWarning } from "../log";
import { flaggedListing, type FlaggedListing, type FlaggedRun } from "./flagged-runs";
import { blobBase64 } from "../blob-codec";
/** Duel run copy rooms the hourly pass tells at most (one request each); the rest wait an hour. */
const MAX_COPY_SWEEPS = 48;

/**
 * The replay job's and the owner's routes under /operator/leaderboards/, all POST:
 * - pending (job or operator): runs the account check on new runs, then hands
 *   out runs to replay with their stored final checkpoints. While POLLEN_WARDROBE
 *   is on it also delivers earned items to players whose board rewards changed
 *   (reward-delivery.ts);
 * - verdicts (job or operator): the replay results;
 * - queues (job or operator): the match queues' refunds, settles and matches no request took up (queue/routes.ts
 *   sweepQueues), one mode a call or both, in small batches. It is not part of the leaderboards, so it answers while
 *   LEADERBOARDS is off, and pays refunds even for a mode whose flag is off;
 * - review-list and review (operator only): runs waiting for a person or
 *   reported, and a person's approve, reject or strike; the list's `flagged`
 *   holds the runs that failed their replay (flagged-runs.ts);
 * - flagged-replay (operator only): one flagged run's replay.
 * While LEADERBOARDS is off (not in CONFIG) every route answers 503 leaderboards_disabled,
 * which the job reads as nothing to do.
 */
export const OPERATOR_PREFIX = "/operator/leaderboards/";
/** Replay work handed out per pending call, by checkpoint length, across all boards. */
export const MAX_PENDING_CHARS = 4_000_000;
const MAX_VERDICTS = 64;
/** Account checks per pending call, across boards, four at a time (each is up to 4 requests). */
const MAX_STANDINGS = 16;
const STANDING_CONCURRENCY = 4;
const ENTRY = /^[a-f0-9]{32}$/, HASH = /^[a-f0-9]{64}$/;

export async function routeLeaderboardOperator(request: Request, path: string, env: Env, waitUntil?: WaitUntil): Promise<Response> {
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const caller = await leaderboardCaller(request, env);
  if (path.slice(OPERATOR_PREFIX.length) === "queues") return queueSweep(request, env, waitUntil);
  if (!flags.leaderboards(env)) throw new ApiError(503, "leaderboards_disabled");
  const input = await boundedJson(request, 256 * 1024);
  if (!isObject(input) || input.schema_version !== 1) throw new ApiError(400, "invalid_leaderboard_request");
  const action = path.slice(OPERATOR_PREFIX.length);
  if (action === "pending") return new Response(`{"schema_version":1,"entries":[${(await pending(env)).join(",")}]}`, { headers: JSON_HEADERS });
  if (action === "verdicts") return json({ schema_version: 1, ...(await verdicts(env, input.verdicts)) });
  if (caller !== "operator") throw new ApiError(403, "operator_required");
  if (action === "review-list") return json({ schema_version: 1, ...(await reviewList(env)) });
  if (action === "flagged-replay") return json({ schema_version: 1, ...(await flaggedReplay(env, input)) });
  if (action === "review") return json({ schema_version: 1, ...(await review(env, input)) });
  throw new ApiError(404, "not_found");
}

async function queueSweep(request: Request, env: Env, waitUntil?: WaitUntil): Promise<Response> {
  const input = await boundedJson(request, 1024);
  if (!isObject(input) || input.schema_version !== 1 || Object.keys(input).length > 2 || (input.mode !== undefined && !QUEUE_MODES.includes(input.mode as QueueMode))) throw new ApiError(400, "invalid_queue_request");
  await sweepQueues(env, Date.now(), input.mode === undefined ? QUEUE_MODES : [input.mode as QueueMode], waitUntil);
  return json({ schema_version: 1, done: true });
}

/**
 * One request per board, plus up to MAX_STANDINGS account checks (eligibility.ts)
 * and one more request for each board that had any. While the wardrobe is on, up to
 * MAX_REWARD_DELIVERIES Player requests more, and one board request for each board that delivered any. The boards are visited
 * from a starting point that moves each hour, so a board with large proofs
 * never starves the rest. Each entry is written as JSON text around its stored
 * checkpoint text, which is never parsed here: a Worker on the Free plan has
 * 10 ms of CPU per request.
 */
async function pending(env: Env): Promise<string[]> {
  const entries: string[] = [];
  const keys = boardKeys(), start = Math.floor(Date.now() / 3_600_000) % keys.length;
  let budget = MAX_PENDING_CHARS, checks = MAX_STANDINGS, deliveries = wardrobeOn(env) ? MAX_REWARD_DELIVERIES : 0, sweeps = MAX_COPY_SWEEPS;
  const batches: RewardBatch[] = [];
  for (let step = 0; step < keys.length; step++) {
    const board = keys[(start + step) % keys.length];
    const stub = env.LEADERBOARD_BOARDS.getByName(board);
    let work: PendingWork = await stub.pendingWork(Math.max(0, Math.min(budget, MAX_REPLAY_CHARS)), deliveries);
    if (work.rewards?.length) { deliveries -= work.rewards.length; batches.push({ board, stub, rewards: work.rewards }); }
    // Duel run copies whose keep is over, or that hear of an erasure (duels/their-run-sweep.ts), within one budget for the pass.
    const copies = (work.copies ?? []).slice(0, sweeps);
    if (copies.length) {
      sweeps -= copies.length;
      try { await dropRunCopies(env, board, copies); } catch (error) { logWarning("duel_run_copy_sweep_failed", { code: errorCode(error) }); }
    }
    const due = work.standing.slice(0, checks);
    if (due.length) {
      checks -= due.length;
      const results = await pooled(due, STANDING_CONCURRENCY, item => checkRun(env, board, item.entry_id, item.members, item.finished_ms));
      const checked = await stub.standings(board, results, Math.max(0, Math.min(budget, MAX_REPLAY_CHARS)));
      await storeView(checked.view);
      work = checked.work;
    }
    for (const item of work.replay) {
      // Each run arrives as a tagged blob body in base64 (proofs.ts, duels/store.ts), which needs no escaping.
      const { body, ...facts } = item;
      entries.push(JSON.stringify({ board, ...facts }).slice(0, -1) + `,"body":"${body}"}`);
      budget -= item.byte_length;
    }
  }
  // One pass once every board's replay work is in hand: a delivery never costs the job its work.
  await deliverRewards(env, batches);
  return entries;
}

function parseVerdicts(value: unknown): Map<string, Verdict[]> {
  if (!Array.isArray(value) || value.length > MAX_VERDICTS) throw new ApiError(400, "invalid_leaderboard_request");
  const byBoard = new Map<string, Verdict[]>();
  for (const item of value) {
    if (!isObject(item) || Object.keys(item).length !== 6 || typeof item.valid !== "boolean" || !Number.isSafeInteger(item.measured_ticks) || typeof item.reason !== "string" || item.reason.length > 120) throw new ApiError(400, "invalid_leaderboard_request");
    const board = knownBoard(item.board);
    if (!board) throw new ApiError(400, "invalid_leaderboard_request");
    const verdict: Verdict = { entry_id: text(item.entry_id, ENTRY), proof_hash: text(item.proof_hash, HASH), valid: item.valid, measured_ticks: item.measured_ticks as number, reason: item.reason };
    byBoard.set(board, [...(byBoard.get(board) ?? []), verdict]);
  }
  return byBoard;
}

/**
 * One request per board named; each run that ranked is reported back by id only. While the wardrobe is
 * on, each board's answer also carries its changed rewards, handed out in one pass once every board's
 * verdicts are applied (reward-delivery.ts), so a pair the celebration promised a Gold leaf can wear it
 * at once rather than after the next hourly pull.
 */
async function verdicts(env: Env, value: unknown): Promise<{ ranked: string[] }> {
  const ranked: string[] = [], batches: RewardBatch[] = [];
  let deliveries = wardrobeOn(env) ? MAX_REWARD_DELIVERIES : 0;
  for (const [board, list] of parseVerdicts(value)) {
    const stub = env.LEADERBOARD_BOARDS.getByName(board);
    const answer = await stub.verdicts(board, list, developerBest(board), deliveries, ownerId(env));
    await storeView(answer.view);
    ranked.push(...answer.ranked.map(note => note.entry_id));
    if (answer.rewards?.length) { deliveries -= answer.rewards.length; batches.push({ board, stub, rewards: answer.rewards }); }
  }
  await deliverRewards(env, batches);
  return { ranked };
}

async function reviewList(env: Env): Promise<{ boards: { board: string; entries: unknown[] }[]; flagged: FlaggedListing[] }> {
  const boards: { board: string; entries: unknown[] }[] = [], failed: { board: string; flagged: FlaggedRun[] }[] = [];
  for (const board of boardKeys()) {
    const { entries, flagged } = await env.LEADERBOARD_BOARDS.getByName(board).reviewList();
    if (entries.length) boards.push({ board, entries });
    failed.push({ board, flagged: flagged as FlaggedRun[] });
  }
  return { boards, flagged: flaggedListing(failed) };
}

/** A flagged run's replay as the replay job reads one (`body` the tagged blob in base64), so it can be checked or watched again. */
async function flaggedReplay(env: Env, input: Record<string, unknown>): Promise<Record<string, unknown>> {
  if (Object.keys(input).length !== 3) throw new ApiError(400, "invalid_leaderboard_request");
  const board = knownBoard(input.board), entry = text(input.entry_id, ENTRY);
  if (!board) throw new ApiError(400, "invalid_leaderboard_request");
  const kept = await env.LEADERBOARD_BOARDS.getByName(board).flaggedReplay(entry);
  if (!kept) throw new ApiError(404, "entry_not_found");
  const { body, ...facts } = kept;
  return { board, entry_id: entry, ...facts, body: blobBase64(body) };
}

async function review(env: Env, input: Record<string, unknown>): Promise<{ done: boolean }> {
  if (Object.keys(input).length !== 4 || !["approve", "reject", "strike"].includes(String(input.action))) throw new ApiError(400, "invalid_leaderboard_request");
  const board = knownBoard(input.board), entry = text(input.entry_id, ENTRY);
  if (!board) throw new ApiError(400, "invalid_leaderboard_request");
  const stub = env.LEADERBOARD_BOARDS.getByName(board);
  const deliveries = wardrobeOn(env) ? MAX_REWARD_DELIVERIES : 0;
  const answer = input.action === "strike" ? await stub.strike(board, entry, deliveries) : await stub.review(board, entry, input.action === "approve", deliveries);
  await storeView(answer.view);
  if (answer.rewards?.length) await deliverRewards(env, [{ board, stub, rewards: answer.rewards }]);
  return { done: answer.done };
}
