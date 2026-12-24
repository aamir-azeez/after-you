import { ApiError, ID_PATTERN, boundedJson, digest, isObject, text, unwrap } from "../protocol";
import { flags } from "../flags";
import { json } from "../http";
import { knownBoard } from "./boards";
import { cachedView, storeView } from "./view-cache";
import { serveReplay } from "./replays";
import { publicView } from "./view";
import { clientLabel } from "../app-status";
import { looksOn } from "../pollen/features";
import { platformRequiredOn } from "./platform-rule";
import { roomRun, type LeaderboardRun } from "./run";
import { readTurnBody, type TurnBody } from "../v2/turn-wire";
import { postRun } from "./submit";
import { limitBoardRead } from "../limits";
import { duelRunChecksOn, sendDuelNote } from "../duels/turn-hook";

/**
 * The phone's leaderboard routes, all absent (falling through to 404) while
 * LEADERBOARDS is off (not in CONFIG):
 * - GET /v1/leaderboards/<board>: the board anyone sees, before auth() so a
 *   cached answer costs no Durable Object request at all. Rows carry the
 *   pair's looks only while POLLEN_LOOKS is on (run-looks.ts);
 * - GET /v1/leaderboards/<board>/replay/<entry>: a top 10 run's replay
 *   (replays.ts), before auth() for the same reason;
 * - GET and PUT /v1/leaderboards/me: kept for phones before 0.9.1 (the old name switch; every name shows now);
 * - POST /v1/leaderboards/<board>/entries/<entry>/report;
 * - POST /v1/leaderboards/post, only while the platform rule is on
 *   (platform-rule.ts): a member of a finished together room posts its run,
 *   or learns who still needs a platform account (postRoomRun);
 * - POST /v1/leaderboards/post/<room id>: a member of a finished open turns
 *   room posts its run from the phone's own copy (postOpenRun), whatever the
 *   platform rule says, since no turn of such a room posts one.
 */
export const LEADERBOARDS_PREFIX = "/v1/leaderboards/";
export const LEADERBOARDS_HEADER = "X-AfterYou-Leaderboards";
const BOARD_PATH = /^\/v1\/leaderboards\/([a-z0-9-]{1,48}@[1-9][0-9]{0,3})$/;
const REPLAY_PATH = /^\/v1\/leaderboards\/([a-z0-9-]{1,48}@[1-9][0-9]{0,3})\/replay\/([a-f0-9]{32})$/;
const REPORT_PATH = /^\/v1\/leaderboards\/([a-z0-9-]{1,48}@[1-9][0-9]{0,3})\/entries\/([a-f0-9]{32})\/report$/;
const ME_PATH = "/v1/leaderboards/me";
export const POST_PATH = "/v1/leaderboards/post";
const POST_ROOM_PATH = /^\/v1\/leaderboards\/post\/([a-zA-Z0-9_-]{22})$/;

/**
 * `leaderboards_version: 1` on /v2/capabilities for a phone that asks while the flag is on, with
 * `leaderboards_platform_required: 1` while posts need platform accounts (platform-rule.ts).
 */
export function leaderboardsCapability(request: Request, env: Env): { leaderboards_version?: number; leaderboards_platform_required?: number } {
  if (!flags.leaderboards(env) || request.headers.get(LEADERBOARDS_HEADER) !== "1") return {};
  return { leaderboards_version: 1, ...(platformRequiredOn(env) ? { leaderboards_platform_required: 1 } : {}) };
}

/** The public board and replay reads, or null for any other request. Limited per address like the other public reads. */
export async function routeLeaderboardRead(request: Request, path: string, env: Env): Promise<Response | null> {
  if (!flags.leaderboards(env) || request.method !== "GET") return null;
  const replay = REPLAY_PATH.exec(path);
  const board = knownBoard((replay ?? BOARD_PATH.exec(path))?.[1]);
  if (!board) return null;
  await limitBoardRead(request, env);
  if (replay) return serveReplay(env, board, replay[2]);
  const cached = await cachedView(board);
  if (cached) return json(publicView(cached, looksOn(env)));
  const view = await env.LEADERBOARD_BOARDS.getByName(board).view(board);
  await storeView(view);
  return json(publicView(view, looksOn(env)));
}

/** The signed-in routes under /v1/leaderboards/, after auth(); null for any other path. */
export async function routeLeaderboards(request: Request, path: string, playerId: string, env: Env): Promise<unknown | null> {
  if (!path.startsWith(LEADERBOARDS_PREFIX) || !flags.leaderboards(env)) return null;
  if (path === ME_PATH) {
    // Answered for phones before 0.9.1, which still read and send the old name switch: every name shows now, so the answer is
    // always on and a sent choice is checked and dropped.
    if (request.method === "GET") return { schema_version: 1, show_name: true };
    if (request.method !== "PUT") throw new ApiError(405, "method_not_allowed");
    const input = await boundedJson(request, 1024);
    if (!isObject(input) || Object.keys(input).length !== 2 || input.schema_version !== 1 || typeof input.show_name !== "boolean") throw new ApiError(400, "invalid_leaderboard_request");
    return { schema_version: 1, show_name: true };
  }
  if (path === POST_PATH) {
    if (!platformRequiredOn(env)) return null;
    if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    const input = await boundedJson(request, 1024);
    if (!isObject(input) || Object.keys(input).length !== 2 || input.schema_version !== 1) throw new ApiError(400, "invalid_leaderboard_request");
    return postRoomRun(env, playerId, text(input.room_id, ID_PATTERN), clientLabel(request));
  }
  const posted = POST_ROOM_PATH.exec(path);
  if (posted) {
    if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    return postOpenRun(env, playerId, posted[1], await readTurnBody(request), clientLabel(request));
  }
  const report = REPORT_PATH.exec(path);
  if (report) {
    if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
    const board = knownBoard(report[1]);
    if (!board) throw new ApiError(404, "not_found");
    const input = await boundedJson(request, 1024);
    if (!isObject(input) || Object.keys(input).length !== 1 || input.schema_version !== 1) throw new ApiError(400, "invalid_leaderboard_request");
    const entry = text(report[2], /^[a-f0-9]{32}$/);
    // The board keeps a hash per reporter, never the player id.
    const reporters = await env.LEADERBOARD_BOARDS.getByName(board).report(entry, await digest(`after-you leaderboard reporter v1\n${board}\n${playerId}`));
    if (reporters === null) throw new ApiError(404, "entry_not_found");
    return { schema_version: 1, reported: true };
  }
  return null;
}

/**
 * POST_PATH: the run of a finished together room this player is in, posted
 * again now (after a member linked a platform account), or why not:
 * - "posted": on its board or just sent there (checking, known or listed);
 * - "platform_required", with `you` and `partner` saying who has a link;
 * - "not_placed": ten faster runs, the pair's own faster run, or the board's checks;
 * - "not_postable": not a finished, whole, unassisted run with two players.
 * The pair's looks come from the room as the finishing commit hands them over
 * (run-looks.ts), so a run posted late shows what each wore.
 * Requests (beside auth): 1 room read, 1 PlatformLinks read, and the board
 * only when both are linked, the run might place and the cached board does
 * not list it yet (submit.ts postRun). Nothing is written while one is missing.
 */
async function postRoomRun(env: Env, playerId: string, roomId: string, app?: string): Promise<unknown> {
  const { board_looks, board_reactions, ...room } = unwrap(await env.ROOMS_V2.getByName(roomId).boardSnapshot(playerId, looksOn(env)));
  const run = await roomRun(room, board_looks);
  if (run) run.reactions = board_reactions;
  return answerPost(env, playerId, run && { ...run, app });
}
/**
 * POST_ROOM_PATH (claude-20261011/open-turns-fingerprints/WIRE.md section 10): the body (a turn body, turn-wire.ts,
 * so the Worker never parses it) holds `{ schema_version: 1, checkpoint }`, the room's final checkpoint with every
 * stage's turns nested again from the phone's copy. The room checks it against its own stored fingerprints and pair
 * checkpoints and encodes it (RoomV2.postedRun); then it is posted as any run, with the same answers as postRoomRun.
 * Requests (beside auth): 1 room request, then as postRoomRun. Retried posts answer "posted" from the board.
 * A duel room's run is its duel's proof too (v2/room.ts postedRun): while duel run checks are on, the room hands back
 * the duel's note with it, and it goes to the duel's board (1 request more), whatever the run's own board answers.
 */
async function postOpenRun(env: Env, playerId: string, roomId: string, body: TurnBody, app?: string): Promise<unknown> {
  const posted = unwrap(await env.ROOMS_V2.getByName(roomId).postedRun(playerId, body, looksOn(env), duelRunChecksOn(env)));
  if (posted.duel) await sendDuelNote(env, roomId, posted.duel.link, posted.duel.made, playerId);
  // RPC loses the members tuple's length; the room built it as a LeaderboardRun.
  return answerPost(env, playerId, posted.run && { ...posted.run as LeaderboardRun, app });
}
async function answerPost(env: Env, playerId: string, run: LeaderboardRun | null): Promise<unknown> {
  if (!run) return { schema_version: 1, status: "not_postable" };
  const outcome = await postRun(env, run);
  if (outcome.status === "platform_required") {
    const partner = run.members[0] === playerId ? run.members[1] : run.members[0];
    return { schema_version: 1, status: "platform_required", you: !outcome.unlinked.includes(playerId), partner: !outcome.unlinked.includes(partner) };
  }
  return { schema_version: 1, status: ["checking", "known", "listed"].includes(outcome.status) ? "posted" : "not_placed" };
}
