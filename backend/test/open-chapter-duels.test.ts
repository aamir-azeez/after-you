import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { CHAPTERS } from "../src/v2/chapters";
import type { CheckpointV2 } from "../src/v2/protocol";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import { timelineShares } from "../src/v2/open-turns";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { forgetReplays } from "../src/leaderboards/replays";
import { deriveJobToken } from "../src/leaderboards/job-token";
import { encodeProof } from "../src/leaderboards/proofs";
import { entryId, pairKey, type LeaderboardRun } from "../src/leaderboards/run";
import type { Duel, DuelView } from "../src/duels/model";
import { PUBLIC_DUELS_HEADER } from "../src/public-policy";
import { PROOF_WAIT_MS, RETRY_PENALTY_TICKS } from "../src/duels/rules";
import { POLLEN_CLIENT, configJson, openCostly } from "./config";
import { playerXp } from "../src/player-stats";
import { madePublicDuel } from "./public-duel";
import { JOIN_VERSIONS, RELAY_FLAG, RELAY_KEY, nest, unassistedRelay, type Json, type RelayStage } from "./relay-chain";

// Duels on an open turns chapter, end to end through the Worker, tested once for every chapter: Relay Isles@3 stands for
// all of them, as no chapter has duel code of its own. A friend duel's two rooms played to the end, each run checked from
// the copy a member's phone posts (as a board run is) and the other pair's run served from it; a public duel; a ghost race.
// Duel time counts finished stages (duels/ticks.ts stageProgress), each stage's turns once on its own timeline.
// Synthetic identities only: every account is made by POST /v1/identity.
type Account = { player_id: string; device_token: string; recovery_code: string };
type Any = Record<string, unknown>;
const SECRET = "synthetic-pollen-secret-for-tests-only-0004";
const OPERATOR = "o".repeat(43);
const RELAY = "relay-isles@3";
const FEATURES = ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", "DUEL_RUN_CHECKS", RELAY_FLAG];
const ON = { CONFIG: configJson({ features: FEATURES }), POLLEN_SECRET: SECRET, SAFETY_OPERATOR_TOKEN: OPERATOR };
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Any = ON, headers: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://open-duels.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env, ...openCostly(env) }, vars) as Env);
}
async function ok<T = Any>(response: Promise<Response>, status = 200): Promise<T> {
  const answer = await response;
  const text = await answer.text();
  expect(answer.status, text).toBe(status);
  return JSON.parse(text) as T;
}
const errorCode = async (response: Promise<Response>) => (await (await response).json<{ error: { code: string } }>()).error.code;
async function create(): Promise<Account> { return ok<Account>(call("/v1/identity", "POST", undefined, {}), 201); }
async function befriend(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
}
async function partner(a: Account, b: Account): Promise<void> {
  await befriend(a, b);
  await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
  await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
}
/** A player with the public duel rules accepted, as the phone's rules screen does. */
async function ruled(): Promise<Account> {
  const account = await create(), knows = { [PUBLIC_DUELS_HEADER]: "1" };
  const { terms_version } = await ok<{ terms_version: string }>(call("/v1/safety/terms", "GET", account, undefined, ON, knows));
  await ok(call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, ON, knows));
  return account;
}
/** Four friends in two parties: A1 + A2 and B1 + B2, with A1 and B1 friends. */
async function pairs() {
  const [a1, a2, b1, b2] = await Promise.all([create(), create(), create(), create()]);
  await partner(a1, a2); await partner(b1, b2); await befriend(a1, b1);
  return { a1, a2, b1, b2 };
}
const boardDuel = (id: string) => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) =>
  JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", id).one().data) as Duel);
const proofRows = () => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) =>
  ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='duel_proofs'").toArray().length ? ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM duel_proofs").one().n : 0);
const operator = async (action: string, body: unknown) =>
  call(`/operator/leaderboards/${action}`, "POST", undefined, body, ON, { Authorization: "Bearer " + await deriveJobToken(OPERATOR) });

/** Objects read their own CONFIG, which the Worker's vars never reach: the Relay board gets ON's (duel run checks on) for each test. */
const shared = env as unknown as Any;
let boardEnv: Any | null = null, boardConfig: unknown;
beforeEach(async () => {
  shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); forgetReplays();
  await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), instance => {
    boardEnv = Reflect.get(instance, "env") as Any; boardConfig = boardEnv.CONFIG; boardEnv.CONFIG = ON.CONFIG;
  });
});
afterEach(async () => {
  if (boardEnv) { if (boardConfig === undefined) delete boardEnv.CONFIG; else boardEnv.CONFIG = boardConfig; }
  boardEnv = null; delete shared.POLLEN_SECRET; await reset();
});

let chain: RelayStage[];
/**
 * Each stage's time on its own timeline (v2/open-turns.ts timelineShares), the board's rule for an open turns run, and
 * nothing more: the chain's two turns a stage are a clean stage, and it sends no retry counts (duels/rules.ts RETRY_PENALTY_TICKS).
 */
const stageTimes = () => chain.map(stage => timelineShares([stage.a.duration_ticks, stage.b.duration_ticks]).reduce((sum, share) => sum + share, 0));
const total = () => stageTimes().reduce((sum, time) => sum + time, 0);
beforeEach(async () => { chain ??= await unassistedRelay(); });

/**
 * One side of `duel` plays its room to the end: `host` opens the duel's room, `guest` joins it with its invite code, and
 * they play the Relay chain, the host first in each stage. The board's side is checked as each stage closes. `post` is a
 * member's phone posting the finished run from its own copy (leaderboards/routes.ts postOpenRun).
 */
async function play(host: Account, guest: Account, duel: { duel_id: string }, tries: number[] = []) {
  const made = await ok<RoomSnapshotV2>(call("/v2/rooms", "POST", host, { ...RELAY_KEY, idempotency_key: crypto.randomUUID(), duel: { duel_id: duel.duel_id, board: RELAY } }));
  let room = await ok<RoomSnapshotV2>(call("/v2/rooms/join", "POST", guest, { invite_code: made.invite_code, supported_simulation_versions: JOIN_VERSIONS }));
  const final = nest(room.checkpoint, chain), times = stageTimes();
  const side = async () => (await boardDuel(duel.duel_id)).sides.find(item => item?.room?.room_id === room.room_id)!;
  for (const [index, stage] of chain.entries()) {
    for (const [who, recording, checkpoint] of [[host, stage.a], [guest, stage.b, stage.checkpoint]] as [Account, Json, Json?][]) {
      const sent = tries[index * 2 + (checkpoint ? 1 : 0)];
      const body = { base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording, ...(checkpoint ? { checkpoint } : {}), ...(sent ? { tries: sent } : {}) };
      room = (await ok<MutationV2>(call(`/v2/rooms/${room.room_id}/turns`, "POST", who, body))).room;
      // Time moves only as a stage closes: a stage's first turn leaves it where the last stage left it.
      const done = checkpoint ? index + 1 : index, retries = tries.slice(0, done * 2).reduce((sum, count) => sum + (count ? count - 1 : 0), 0);
      const ticks = times.slice(0, done).reduce((sum, time) => sum + time, 0) + retries * RETRY_PENALTY_TICKS;
      expect(await side()).toMatchObject({ steps: done, ticks, finished_ms: done === chain.length ? expect.any(Number) : null });
      // The phone still learns the pair has played, though no stage has closed.
      if (index === 0 && !checkpoint) expect((await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${duel.duel_id}`, "GET", host))).duel.sides.find(item => item?.you)).toMatchObject({ steps: 0, played: true });
    }
  }
  const post = (who = host) => call(`/v1/leaderboards/post/${room.room_id}`, "POST", who, { schema_version: 1, checkpoint: final });
  return { room, final, side, post };
}
/** Runs every duel run the replay job is handed for `entries` as it played (measured as claimed). */
async function checkRuns(entries: string[]): Promise<void> {
  const { entries: work } = await ok<{ entries: { board: string; entry_id: string; ticks: number; proof_hash: string }[] }>(operator("pending", { schema_version: 1 }));
  const mine = work.filter(item => entries.includes(item.entry_id));
  expect(mine.map(item => item.entry_id).sort()).toEqual([...entries].sort());
  const verdicts = mine.map(item => ({ board: item.board, entry_id: item.entry_id, proof_hash: item.proof_hash, valid: true, measured_ticks: item.ticks, reason: "" }));
  await ok(operator("verdicts", { schema_version: 1, verdicts }));
}

describe("duels on an open turns chapter", () => {
  it("time a friend duel per stage, check each run from the copy a member posts, and serve it as the other pair's run", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    const duel = (await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY }))).duel;
    expect(duel.steps).toBe(chain.length);
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    const a = await play(a1, a2, duel), b = await play(b1, b2, duel);
    const splits = stageTimes().map((_, index) => stageTimes().slice(0, index + 1).reduce((sum, time) => sum + time, 0));
    for (const side of [await a.side(), await b.side()]) expect(side).toMatchObject({ steps: chain.length, ticks: total(), check: "waiting", splits });
    // No run is held yet: the turns nest nothing, so the duel waits for a member's post, and so does the other pair's copy.
    expect(await proofRows()).toBe(0);
    expect((await boardDuel(duel.duel_id)).status).toBe("running");
    expect(await errorCode(call(`/v1/duels/${RELAY}/${duel.duel_id}/their-run`, "GET", b1))).toBe("their_run_unavailable");
    // A player of the other pair cannot post this pair's run; a member can, and a repeat holds nothing more.
    expect((await a.post(b1)).status).not.toBe(200);
    expect(await proofRows()).toBe(0);
    for (let tries = 0; tries < 2; tries++) expect((await a.post(a2)).status).toBe(200);
    expect(await proofRows()).toBe(1);
    const proof = await encodeProof(a.final as unknown as CheckpointV2);
    const theirs = await ok<{ digest: string; byte_length: number }>(call(`/v1/duels/${RELAY}/${duel.duel_id}/their-run`, "GET", b1));
    expect(theirs).toMatchObject({ digest: proof.proof_hash, byte_length: proof.byte_length });
    // A run that does not match the room's own turns is refused, and holds nothing.
    const forged = structuredClone(b.final) as Json;
    forged.proof.turns[0].duration_ticks -= 10;
    expect((await call(`/v1/leaderboards/post/${b.room.room_id}`, "POST", b1, { schema_version: 1, checkpoint: forged })).status).toBe(422);
    expect(await proofRows()).toBe(1);
    expect((await b.post()).status).toBe(200);
    expect(await proofRows()).toBe(2);
    await checkRuns([(await a.side()).entry_id!, (await b.side()).entry_id!]);
    // Both pairs played the same run, so it ends level once both checks pass.
    expect((await boardDuel(duel.duel_id))).toMatchObject({ status: "decided", result: { winner: null, reason: "draw", margin_ticks: 0 } });
    expect(await proofRows()).toBe(0);
  }, 120_000);

  it("add a second to a pair's time for each retry its phones told and each extra turn, in the duel's result and both pairs' views", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    const duel = (await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY }))).duel;
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    // Pair A's phones tell 3 tries on one turn and 2 on another: three retries. Pair B tells nothing.
    const a = await play(a1, a2, duel, [3, 0, 0, 2]), b = await play(b1, b2, duel);
    const extras = 0;
    expect(await a.side()).toMatchObject({ ticks: total() + 3 * RETRY_PENALTY_TICKS, penalty_ticks: extras + 3 * RETRY_PENALTY_TICKS });
    const clean = await b.side();
    expect(clean).toMatchObject({ ticks: total() });
    expect(clean.penalty_ticks).toBeUndefined();
    // The replay check measures the run itself, so what it is handed leaves the penalty out.
    expect((await a.post(a2)).status).toBe(200);
    expect(await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => ctx.storage.sql.exec<{ ticks: number }>("SELECT ticks FROM duel_proofs").one().ticks)).toBe(total() - extras);
    expect((await b.post()).status).toBe(200);
    await checkRuns([(await a.side()).entry_id!, (await b.side()).entry_id!]);
    const seen = (await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${duel.duel_id}`, "GET", a1))).duel;
    expect(seen).toMatchObject({ status: "decided", result: { outcome: "lost", reason: "faster", margin_ticks: 3 * RETRY_PENALTY_TICKS } });
    expect(seen.sides.map(side => side?.penalty_ticks)).toEqual([extras + 3 * RETRY_PENALTY_TICKS, undefined]);
  }, 120_000);

  it("never let a pair hold a finished duel open: its room cannot go back, and a run never posted fails its check", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    const duel = (await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY }))).duel;
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    const a = await play(a1, a2, duel), b = await play(b1, b2, duel);
    // Going back to a stage would leave the finished run with nothing to post as its proof.
    const fork = { base_revision: a.room.revision, branch: a.room.branch, stage_index: 0, idempotency_key: crypto.randomUUID() };
    expect(await errorCode(call(`/v2/rooms/${a.room.room_id}/fork`, "POST", a1, fork))).toBe("nothing_to_fork");
    // Pair B posts and passes; pair A never posts, and once its wait is over its run fails, so B wins.
    expect((await b.post()).status).toBe(200);
    await checkRuns([(await b.side()).entry_id!]);
    const held = await boardDuel(duel.duel_id), mine = held.sides.find(item => item?.room?.room_id === a.room.room_id)!;
    expect(mine).toMatchObject({ check: "waiting", proof_due_ms: expect.any(Number) });
    expect(mine.proof_due_ms! - mine.finished_ms!).toBeGreaterThanOrEqual(PROOF_WAIT_MS - 60_000);
    expect(held.status).toBe("running");
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => {
      held.sides.find(item => item?.room?.room_id === a.room.room_id)!.proof_due_ms = Date.now() - 1;
      ctx.storage.sql.exec("UPDATE duels SET data=? WHERE duel_id=?", JSON.stringify(held), duel.duel_id);
    });
    const seen = (await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${duel.duel_id}`, "GET", b1))).duel;
    expect(seen.status).toBe("decided");
    expect(await boardDuel(duel.duel_id)).toMatchObject({ status: "decided", result: { winner: held.sides[0]!.room!.room_id === b.room.room_id ? 0 : 1, reason: "failed_check" } });
  }, 120_000);

  it("give the losing pair its played XP at its lobby, and keep a result first paid after its week for that one read", async () => {
    const stats = { ...ON, CONFIG: configJson({ features: [...FEATURES, "PLAYER_STATS", "PLAYER_LEVELS"] }) };
    const xp = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (instance, ctx) => {
      Reflect.get(instance, "env").CONFIG = stats.CONFIG;
      return playerXp(ctx.storage).xp;
    });
    const lobby = async (account: Account) => (await ok<{ duels: DuelView[] }>(call("/v1/duels", "GET", account, undefined, stats))).duels.map(view => view.duel_id);
    const { a1, a2, b1, b2 } = await pairs();
    const duel = (await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY }))).duel;
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    const a = await play(a1, a2, duel), b = await play(b1, b2, duel, [3]);
    await a.post(); await b.post();
    await checkRuns([(await a.side()).entry_id!, (await b.side()).entry_id!]);
    expect((await boardDuel(duel.duel_id)).result).toMatchObject({ winner: 0, reason: "faster" });
    const before = await xp(b1);
    for (let read = 0; read < 2; read++) expect(await lobby(b1)).toContain(duel.duel_id);
    expect(await xp(b1)).toBe(before + 25);
    // The partner stayed away past the week: the first read still shows the result, the next drops it.
    const partnerBefore = await xp(b2);
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE duels SET data=json_set(data,'$.result.decided_ms',?) WHERE duel_id=?", Date.now() - 8 * 86_400_000, duel.duel_id);
    });
    expect(await lobby(b2)).toContain(duel.duel_id);
    expect(await xp(b2)).toBe(partnerBefore + 25);
    expect(await lobby(b2)).not.toContain(duel.duel_id);
    expect(await xp(b2)).toBe(partnerBefore + 25);
  }, 120_000);

  it("time a public duel per stage, and decide it once both runs are checked", async () => {
    const [poster, lone, p1, p2] = await Promise.all([ruled(), ruled(), ruled(), ruled()]);
    await partner(p1, p2);
    const posted = await madePublicDuel([poster, lone, p1, p2].map(account => account.player_id), RELAY);
    expect(posted.steps).toBe(chain.length);
    const a = await play(poster, lone, posted), b = await play(p1, p2, posted);
    expect((await a.post(lone)).status).toBe(200);
    expect((await b.post(p2)).status).toBe(200);
    await checkRuns([(await a.side()).entry_id!, (await b.side()).entry_id!]);
    expect((await boardDuel(posted.duel_id))).toMatchObject({ status: "decided", result: { reason: "draw" } });
  }, 120_000);

  it("time a ghost race per stage and decide it as the run finishes", async () => {
    const { a1, a2 } = await pairs();
    // A ranked run on the Relay board to race, seeded straight onto it.
    const stub = env.LEADERBOARD_BOARDS.getByName(RELAY), members: [string, string] = ["x".repeat(22), "y".repeat(22)], checkpoint = { stage_index: 2, marker: 1 } as never as CheckpointV2;
    const ranked: LeaderboardRun = { schema_version: 1, board: RELAY, entry_id: await entryId("z".repeat(22), 0), pair_key: await pairKey(...members), members, ticks: total() + 40,
      finished_at: new Date(1000).toISOString(), finished_ms: 1000, chapter: { ...RELAY_KEY }, simulation_version: 20, checkpoint, proof: await encodeProof(checkpoint) };
    await stub.submit(RELAY, ranked);
    await stub.standings(RELAY, [{ entry_id: ranked.entry_id, eligible: true, reason: "", members: [{ name: null, rev: 0 }, { name: null, rev: 0 }] }]);
    const work = (await stub.pendingWork()).replay.find(item => item.entry_id === ranked.entry_id)!;
    await stub.verdicts(RELAY, [{ entry_id: ranked.entry_id, proof_hash: work.proof_hash, valid: true, measured_ticks: ranked.ticks, reason: "" }], 1);
    await forgetViews(boardKeys());
    const race = (await ok<{ duel: DuelView }>(call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: ranked.entry_id }))).duel;
    expect(race.steps).toBe(chain.length);
    await play(a1, a2, race);
    expect(await boardDuel(race.duel_id)).toMatchObject({ status: "decided", result: { winner: 0, reason: "faster", margin_ticks: 40 } });
  }, 120_000);

  it("make friend duels and their rooms on Fog Marsh and The Falls while their flags are on", async () => {
    const { a1, b1 } = await pairs();
    for (const flag of ["FOG_MARSH_CHAPTER_ENABLED", "THE_FALLS_CHAPTER_ENABLED"]) {
      const row = CHAPTERS.find(item => item.flag === flag)!, board = `${row.adapter.key.level_id}@${row.adapter.key.level_version}`;
      expect(row.adapter.open_turns).toBeTruthy();
      const challenge = (vars: Any) => call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board }, vars);
      expect((await challenge(ON)).status).not.toBe(200);
      const on = { ...ON, CONFIG: configJson({ features: [...FEATURES, flag] }) };
      const duel = (await ok<{ duel: DuelView }>(challenge(on))).duel;
      expect(duel.steps).toBe(row.adapter.stages.length);
      await ok(call(`/v1/duels/${board}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }, on));
      await ok(call("/v2/rooms", "POST", a1, { ...row.adapter.key, idempotency_key: crypto.randomUUID(), duel: { duel_id: duel.duel_id, board } }, on));
    }
  }, 60_000);
});
