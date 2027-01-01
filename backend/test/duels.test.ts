import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ENERGY_RULES } from "../src/pollen/energy";
import worker from "../src/index";
import { Player } from "../src/player";
import { LIVE_PATH } from "../src/live";
import { digest } from "../src/protocol";
import { CHAPTERS } from "../src/v2/chapters";
import { RELAY_KEY } from "./relay-chain";
import { JOIN_VERSIONS } from "./relay-chain-key";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { forgetReplays } from "../src/leaderboards/replays";
import { accept, blankSide, newFriendDuel, newGhostRace, type DuelView } from "../src/duels/model";
import { DuelStore } from "../src/duels/store";
import { blankParty } from "../src/duels/party";
import { PUBLIC_MATCH_RULES, leaveFreeAt } from "../src/public-match-rules";
import { MAX_BOARD_DUELS, MAX_DUEL_PROOF_CHARS, MAX_DUELS_PER_PAIR, MAX_RECENT_DUELS, MAX_SETTLED_ON_FULL, STALL_MS, UNCLAIMED_RACE_MS } from "../src/duels/rules";
import { entryId, pairKey, type LeaderboardRun } from "../src/leaderboards/run";
import { encodeProof } from "../src/leaderboards/proofs";
import type { CheckpointV2 } from "../src/v2/protocol";
import gameDuelsClient from "../../game/services/duels_client.gd?raw";
import type { LeaderboardBoard } from "../src/leaderboards/board";
import { countAllRequests, countingEnv, meterRows } from "./meter";
import { ledgerLines, walletBalance } from "../src/pollen/wallet";
import { PLATFORM_LINKS_OBJECT } from "../src/platform-links";
import { POLLEN_CLIENT, configJson as baseConfigJson, openCostly } from "./config";
const { leave_window_ms: GIVE_UP_WINDOW_MS, max_leaves: MAX_GIVE_UPS } = PUBLIC_MATCH_RULES;

// Duels end to end through the Worker: parties, challenges, limits, give ups, hints, board guards,
// pay and erasure. A duel's rooms are not made here (test/open-chapter-duels.test.ts plays them): a side's finished run reaches the board as its room would report it. Synthetic identities only: every account is made by POST /v1/identity here.
type Account = { player_id: string; device_token: string; recovery_code: string };
type Any = Record<string, unknown>;
type Lobby = { party: { partner: string | null; intact: boolean; invites_in: string[]; invite_out: string | null }; duels: DuelView[] };
/** CONFIG with every chapter's creation flag on beside `features`, so every board is one the duels may name. */
const configJson = (settings: { features?: string[] }) => baseConfigJson({ ...settings, features: [...(settings.features ?? []), ...CHAPTERS.map(row => row.flag)] });
const OPERATOR = "o".repeat(43);
const SECRET = "synthetic-pollen-secret-for-tests-only-0002";
const ON = { CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN"] }), POLLEN_SECRET: SECRET, SAFETY_OPERATOR_TOKEN: OPERATOR };
const NO_DUELS = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "POLLEN_EARN"] }) };
const RELAY = "relay-isles@3";
const DAY = 86_400_000;
/** A give up's requests (duels/routes.ts giveUpRoute): sign-in, board read, the board's act, the giver's own row. Measured below. */
const GIVE_UP_CALLS = ["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead", "LEADERBOARD_BOARDS.duelAct", "LEADERBOARD_MEMBERS.partyApply"];
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, string> = ON, headers: Record<string, string> = {}, base: Env = env): Promise<Response> {
  return worker.fetch(new Request("https://duels.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...base, ...openCostly(base) }, vars) as Env);
}
async function ok<T = Any>(response: Promise<Response>, status = 200): Promise<T> {
  const answer = await response;
  const text = await answer.text();
  expect(answer.status, text).toBe(status);
  return JSON.parse(text) as T;
}
async function create(): Promise<Account> { return ok<Account>(call("/v1/identity", "POST", undefined, {}), 201); }
async function befriend(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
}
async function partner(a: Account, b: Account): Promise<void> {
  await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
  await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
}
/** A ranked run on the Relay board to race, seeded straight onto the board (the owner has no Our run there); its entry id. */
async function rankedRun(): Promise<string> {
  const stub = env.LEADERBOARD_BOARDS.getByName(RELAY), known = (await stub.view(RELAY)).top[0];
  if (known) return known.entry_id;
  const members: [string, string] = ["x".repeat(22), "y".repeat(22)], checkpoint = { stage_index: 2, marker: 1 } as never as CheckpointV2;
  const run: LeaderboardRun = { schema_version: 1, board: RELAY, entry_id: await entryId("z".repeat(22), 0), pair_key: await pairKey(...members), members, ticks: 900, finished_at: new Date(1000).toISOString(), finished_ms: 1000,
    chapter: { ...RELAY_KEY }, simulation_version: 20, checkpoint, proof: await encodeProof(checkpoint) };
  await stub.submit(RELAY, run);
  await stub.standings(RELAY, [{ entry_id: run.entry_id, eligible: true, reason: "", members: [{ name: null, rev: 0 }, { name: null, rev: 0 }] }]);
  const work = (await stub.pendingWork()).replay.find(item => item.entry_id === run.entry_id)!;
  await stub.verdicts(RELAY, [{ entry_id: run.entry_id, proof_hash: work.proof_hash, valid: true, measured_ticks: run.ticks, reason: "" }], 1);
  await forgetViews(boardKeys());
  return run.entry_id;
}
const lobby = (account: Account, vars = ON) => ok<Lobby>(call("/v1/duels", "GET", account, undefined, vars));
/** Old enough, with turns beside two partners, as the board's account rule wants. */
async function season(account: Account): Promise<void> {
  await runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) => {
    ctx.storage.sql.exec("UPDATE identity SET data=json_set(data,'$.created_at',?) WHERE id=1", new Date(Date.now() - 8 * DAY).toISOString());
    ctx.storage.sql.exec("CREATE TABLE IF NOT EXISTS room_index (room_id TEXT PRIMARY KEY, api_version INTEGER NOT NULL, state TEXT NOT NULL, activity_ms INTEGER NOT NULL, observed_at INTEGER NOT NULL, checked_at INTEGER NOT NULL, entry TEXT)");
    for (let index = 0; index < 2; index++) {
      const entry = { ok: true, value: { membership: { host_id: account.player_id, guest_id: `partner${index}`.padEnd(22, "x"), you_are_host: true }, revision: 5 } };
      ctx.storage.sql.exec("INSERT INTO room_index VALUES (?,?,?,?,?,?,?)", `room${index}`.padEnd(22, "r"), 2, "finished", 0, 0, 0, JSON.stringify(entry));
    }
  });
}

const detail = (account: Account, duel: DuelView) => ok<{ duel: DuelView; pay?: Any; win_bonus?: Any; ghost_bonus?: Any }>(call(`/v1/duels/${duel.board}/${duel.duel_id}`, "GET", account));
/** Duel runs the Relay board keeps for the replay check. */
const proofRows = () => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) =>
  ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='duel_proofs'").toArray().length ? ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM duel_proofs").one().n : 0);

const shared = env as unknown as Record<string, unknown>;
/** Objects read their own CONFIG, which the Worker's vars never reach: what a test set there, put back after it. */
const objectConfigs = new Map<Record<string, unknown>, unknown>();
async function objectConfig(stubs: DurableObjectStub[], config: string): Promise<void> {
  for (const stub of stubs) await runInDurableObject(stub, instance => {
    const target = Reflect.get(instance, "env") as Record<string, unknown>;
    if (!objectConfigs.has(target)) objectConfigs.set(target, target.CONFIG);
    target.CONFIG = config;
  });
}
/** Duel run checks on (DUEL_RUN_CHECKS, off by default) at the Relay board, the object that reads them. */
const CHECKS = configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "DUEL_RUN_CHECKS"] });
const checksOn = (config = CHECKS) => objectConfig([env.LEADERBOARD_BOARDS.getByName(RELAY) as unknown as DurableObjectStub], config);
beforeEach(async () => { shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); forgetReplays(); });
afterEach(async () => {
  for (const [target, value] of objectConfigs) { if (value === undefined) delete target.CONFIG; else target.CONFIG = value; }
  objectConfigs.clear();
  delete shared.POLLEN_SECRET; await reset();
});

/** Four friends in two parties: A1 + A2 and B1 + B2, with A1 and B1 friends. */
async function pairs(seasoned = false) {
  const [a1, a2, b1, b2] = await Promise.all([create(), create(), create(), create()]);
  await befriend(a1, a2); await befriend(b1, b2); await befriend(a1, b1);
  await partner(a1, a2); await partner(b1, b2);
  if (seasoned) for (const account of [a1, a2, b1, b2]) await season(account);
  return { a1, a2, b1, b2 };
}
async function challenge(from: Account, to: Account, key = crypto.randomUUID()) {
  return call("/v1/duels/challenge", "POST", from, { schema_version: 1, idempotency_key: key, friend: to.player_id, board: RELAY });
}
const errorCode = async (response: Response) => (await response.json<{ error: { code: string } }>()).error.code;
/** The board key of a chapter row. */
const boardOfRow = (row: (typeof CHAPTERS)[number]) => `${row.adapter.key.level_id}@${row.adapter.key.level_version}`;
/**
 * `count` friend duels of the pair `members` against made-up pairs, straight onto the boards (`boards[i % length]`)
 * and the pair's pointers, as a busy pair's would be: running, or decided (won or lost) for the cost reads.
 */
async function seedDuels(members: [Account, Account], count: number, boards: string[] = [RELAY], end: "running" | "won" | "lost" = "running"): Promise<DuelView[]> {
  const ids = members.map(member => member.player_id) as [string, string];
  const key = await pairKey(...ids), now = Date.now(), refs: { duel_id: string; board: string; at: number }[] = [];
  for (let index = 0; index < count; index++) {
    const board = boards[index % boards.length], row = CHAPTERS.find(item => boardOfRow(item) === board)!;
    const duel_id = (await digest(`seed\n${key}\n${index}\n${end}\n${now}`)).slice(0, 32);
    const others = [`s${index}`.padEnd(22, "s"), `t${index}`.padEnd(22, "t")] as [string, string];
    const duel = newFriendDuel({ duel_id, board, chapter: { ...row.adapter.key }, steps: row.adapter.stages.length, starter: ids[0], a: blankSide(ids, key), b: blankSide(others, `other${index}`), known: [] }, now);
    Object.assign(duel, { status: "running", accepted_ms: now });
    if (end !== "running") Object.assign(duel, { status: "decided", result: { winner: end === "won" ? 0 : 1, reason: "faster", decided_ms: now, margin_ticks: 30 } });
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(board), async (target: LeaderboardBoard) => { await target.duelCreate(duel); });
    refs.push({ duel_id, board, at: now });
  }
  for (const id of ids) await env.LEADERBOARD_MEMBERS.getByName(id).partyApply(id, { kind: "add_duels", refs }, now);
  return (await lobby(members[0])).duels.filter(view => refs.some(ref => ref.duel_id === view.duel_id));
}

describe("duels while off", () => {
  it("answer nothing and advertise nothing without DUELS, or without LEADERBOARDS", async () => {
    const a = await create();
    expect((await call("/v1/duels", "GET", a, undefined, NO_DUELS)).status).toBe(404);
    expect((await call("/v1/duels", "GET", a, undefined, { ...ON, CONFIG: configJson({ features: ["DUELS"] }) })).status).toBe(404);
    const caps = await ok<Any>(call("/v2/capabilities", "GET", a, undefined, NO_DUELS, { "X-AfterYou-Duels": "1" }));
    expect(caps).not.toHaveProperty("duels_version");
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, ON, { "X-AfterYou-Duels": "1" }))).toHaveProperty("duels_version", 1);
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, ON))).not.toHaveProperty("duels_version");
    // The race ghost rides on the duels capability, only while RACE_GHOST is on, and never without duels.
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, ON, { "X-AfterYou-Duels": "1" }))).not.toHaveProperty("race_ghost_version");
    const GHOSTED = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "RACE_GHOST"] }) };
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, GHOSTED, { "X-AfterYou-Duels": "1" }))).toMatchObject({ duels_version: 1, race_ghost_version: 1 });
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "POLLEN_EARN", "RACE_GHOST"] }) }, { "X-AfterYou-Duels": "1" }))).not.toHaveProperty("race_ghost_version");
  });
});

describe("duel parties", () => {
  it("form only between friends, with the friend's consent, and a full party neither invites nor says yes until it is left", async () => {
    const [a, b, c, stranger] = await Promise.all([create(), create(), create(), create()]);
    await befriend(a, b); await befriend(a, c); await befriend(b, c);
    expect((await call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: stranger.player_id })).status).toBe(403);
    await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
    expect((await lobby(b)).party.invites_in).toEqual([a.player_id]);
    expect((await lobby(a)).party).toMatchObject({ partner: null, invite_out: b.player_id });
    await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
    // Accepting twice is safe.
    await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
    expect((await lobby(a)).party).toMatchObject({ partner: b.player_id, intact: true, invite_out: null });
    expect((await lobby(b)).party).toMatchObject({ partner: a.player_id, intact: true, invites_in: [] });
    // A full party (two) invites nobody and cannot say yes to a pending invite until it is left (party_full), on either end.
    const full = async (path: string, who: Account, fields: Record<string, string>) => {
      const answer = await call(path, "POST", who, { schema_version: 1, ...fields });
      expect([answer.status, ((await answer.json()) as { error: { code: string } }).error.code]).toEqual([409, "party_full"]);
    };
    await full("/v1/duels/party/invite", a, { friend: c.player_id });
    await full("/v1/duels/party/invite", b, { friend: c.player_id });
    await ok(call("/v1/duels/party/invite", "POST", c, { schema_version: 1, friend: a.player_id }));
    await full("/v1/duels/party/accept", a, { from: c.player_id });
    expect((await lobby(a)).party).toMatchObject({ partner: b.player_id, intact: true, invites_in: [c.player_id] });
    await ok(call("/v1/duels/party/leave", "POST", a, { schema_version: 1 }));
    await ok(call("/v1/duels/party/accept", "POST", a, { schema_version: 1, from: c.player_id }));
    expect((await lobby(a)).party).toMatchObject({ partner: c.player_id, intact: true });
    expect((await lobby(b)).party.partner).toBeNull();
    // An invite taken back can no longer be accepted.
    await ok(call("/v1/duels/party/invite", "POST", b, { schema_version: 1, friend: a.player_id }));
    await ok(call("/v1/duels/party/cancel", "POST", b, { schema_version: 1 }));
    expect((await call("/v1/duels/party/accept", "POST", a, { schema_version: 1, from: b.player_id })).status).toBe(409);
    await ok(call("/v1/duels/party/leave", "POST", c, { schema_version: 1 }));
    expect((await lobby(a)).party.partner).toBeNull();
  });

});

describe("friend duels", () => {

  it("refuse a challenge to a pair that dissolved", async () => {
    const { a1, b1, b2 } = await pairs();
    const sent = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    await ok(call("/v1/duels/party/leave", "POST", b2, { schema_version: 1 }));
    expect((await call(`/v1/duels/${RELAY}/${sent.duel_id}/accept`, "POST", b1, { schema_version: 1 })).status).toBe(409);
    expect((await lobby(a1)).duels[0].status).toBe("pair_gone");
    expect((await challenge(a1, b1)).status).toBe(409);
  });

  it("decline with Not now, keep to the limit at once, and need a party on both sides", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    // A stranger's party is never asked about.
    const stranger = await create();
    expect((await challenge(a1, stranger)).status).toBe(403);
    const lone = await create();
    await befriend(a1, lone);
    expect((await challenge(a1, lone)).status).toBe(409);
    const sent = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    const declined = await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${sent.duel_id}/decline`, "POST", b2, { schema_version: 1 }));
    expect(declined.duel.status).toBe("declined");
    expect((await call(`/v1/duels/${RELAY}/${sent.duel_id}/accept`, "POST", b1, { schema_version: 1 })).status).toBe(409);
    // The pair already has all but two of its duels going: two more go out, and the next is refused.
    expect(MAX_DUELS_PER_PAIR).toBe(30);
    await seedDuels([a1, a2], MAX_DUELS_PER_PAIR - 2);
    const boards = CHAPTERS.slice(1, 4).map(boardOfRow);
    const answers: Response[] = [];
    for (const key of boards) answers.push(await call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: key }));
    expect(answers.map(answer => answer.status)).toEqual([200, 200, 409]);
    expect(await errorCode(answers[2])).toBe("duel_limit_reached");
    // The lobby says the number, so the phone's limit line follows the server.
    const read = await ok<Lobby & { limits: Any }>(call("/v1/duels", "GET", a1));
    expect(read.limits).toEqual({ friend: MAX_DUELS_PER_PAIR, ghost: MAX_DUELS_PER_PAIR });
    expect(read.duels.filter(duel => duel.status === "running" || duel.status === "challenged")).toHaveLength(MAX_DUELS_PER_PAIR);
  });

  it("count friend duels and ghost races against one limit, and refuse the next of either kind", async () => {
    const { a1, a2, b1 } = await pairs();
    const members = [a1.player_id, a2.player_id] as [string, string], key = await pairKey(...members), now = Date.now();
    await seedDuels([a1, a2], MAX_DUELS_PER_PAIR - 10);
    // Nine races still being played, and one whose run finished and waits for its check, which holds no slot.
    const refs = Array.from({ length: 10 }, (_, index) => ({ duel_id: (index + 1).toString(16).padStart(32, "e"), board: RELAY, at: now }));
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (board: LeaderboardBoard) => {
      for (const [index, ref] of refs.entries()) {
        const race = newGhostRace({ duel_id: ref.duel_id, board: RELAY, chapter: RELAY_KEY, steps: 2, starter: members[0], a: blankSide(members, key),
          ghost: { source: "board", entry_id: "e".repeat(32), rank: 1, ticks: 9_000, names: null } }, now);
        if (index === 0) Object.assign(race.sides[0], { finished_ms: now, check: "waiting" });
        await board.duelCreate(race);
      }
    });
    for (const id of members) await env.LEADERBOARD_MEMBERS.getByName(id).partyApply(id, { kind: "add_duels", refs }, now);
    const race = async () => call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: await rankedRun() });
    expect((await race()).status).toBe(200);
    expect(await errorCode(await race())).toBe("duel_limit_reached");
    expect(await errorCode(await call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: boardOfRow(CHAPTERS[1]) }))).toBe("duel_limit_reached");
  });

  it("refuse a player who started the most duels this week another duel of any kind", async () => {
    const { a1, b1 } = await pairs();
    const now = Date.now();
    const refs = Array.from({ length: MAX_RECENT_DUELS }, (_, index) => ({ duel_id: index.toString(16).padStart(32, "c"), board: RELAY, at: now }));
    await env.LEADERBOARD_MEMBERS.getByName(a1.player_id).partyApply(a1.player_id, { kind: "add_duels", refs }, now);
    expect(await errorCode(await call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: await rankedRun() }))).toBe("duel_limit_reached");
    expect(await errorCode(await call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY }))).toBe("duel_limit_reached");
  });

  it("take an accept up to the limit of running duels and refuse the one past it", async () => {
    const { a1, b1, b2 } = await pairs();
    const sent = await Promise.all(CHAPTERS.slice(1, 3).map(async row => (await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: boardOfRow(row) }))).duel));
    await seedDuels([b1, b2], MAX_DUELS_PER_PAIR - 1);
    const first = await call(`/v1/duels/${sent[0].board}/${sent[0].duel_id}/accept`, "POST", b1, { schema_version: 1 });
    expect(first.status).toBe(200);
    const second = await call(`/v1/duels/${sent[1].board}/${sent[1].duel_id}/accept`, "POST", b2, { schema_version: 1 });
    expect(second.status).toBe(409);
    expect(await errorCode(second)).toBe("duel_limit_reached");
  });

  it("refuse a challenge to a player who started the most duels this week, which stays above the limit", async () => {
    const { a1, b1 } = await pairs();
    expect(MAX_RECENT_DUELS).toBe(40);
    const now = Date.now();
    const refs = Array.from({ length: MAX_RECENT_DUELS - 1 }, (_, index) => ({ duel_id: index.toString(16).padStart(32, "a"), board: RELAY, at: now }));
    await env.LEADERBOARD_MEMBERS.getByName(b1.player_id).partyApply(b1.player_id, { kind: "add_duels", refs }, now);
    const boards = CHAPTERS.slice(1, 3).map(boardOfRow);
    const answers: Response[] = [];
    for (const key of boards) answers.push(await call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: key }));
    expect(answers[0].status).toBe(200);
    expect(answers[1].status).toBe(409);
    expect(await errorCode(answers[1])).toBe("opponent_busy");
  });

  it("keep the phone's fallback limit in step with the server's", () => {
    expect(Number(/^const DUEL_LIMIT := (\d+)\s*$/m.exec(gameDuelsClient)?.[1])).toBe(MAX_DUELS_PER_PAIR);
  });

  it("take an old phone's leave on a running duel as a give up, and end at erasure", async () => {
    const { a1, a2, b1, b2 } = await pairs(true);
    const sent = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    await ok(call(`/v1/duels/${RELAY}/${sent.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    const gone = (await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${sent.duel_id}/leave`, "POST", b2, { schema_version: 1 }))).duel;
    expect(gone).toMatchObject({ status: "decided", result: { outcome: "lost", reason: "left" }, sides: [{}, { left: true, gave_up_by: 1 }] });
    expect((await call("/v1/identity", "DELETE", a2)).status).toBe(200);
    const after = (await lobby(a1));
    expect(after.party).toMatchObject({ partner: null });
    expect(after.duels[0]).toMatchObject({ status: "decided", result: { outcome: "won", reason: "left" } });
  });
});

describe("give up", () => {
  const giveUp = (account: Account, duel: DuelView, vars = ON, target: Env = env, body: Record<string, unknown> = { schema_version: 1 }) =>
    call(`/v1/duels/${RELAY}/${duel.duel_id}/give-up`, "POST", account, body, vars, {}, target);
  const giveUps = async (account: Account) => (await env.LEADERBOARD_MEMBERS.getByName(account.player_id).partyRead(Date.now())).give_ups ?? [];
  async function accepted(a1: Account, b1: Account): Promise<DuelView> {
    const duel = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    return duel;
  }

  it("end a friend duel at once on one pip's give up, with no win bonus, counted on the giver's row only, at a measured cost", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    const duel = await accepted(a1, b1);
    // One tap: the board read and act, the giver's party row, no partner answer needed (the partner's hint is not a request here).
    const gone = await countAllRequests(env, target => ok<{ duel: DuelView }>(giveUp(b1, duel, ON, target)));
    expect(gone.value.duel).toMatchObject({ status: "decided", result: { outcome: "lost", reason: "left" }, sides: [{}, { left: true, gave_up_by: 0 }] });
    expect(gone.value.duel.ends_in_ms).toBeUndefined();
    expect(gone.calls).toEqual(GIVE_UP_CALLS);
    // The partner reads that their teammate gave up, and so does the other pair.
    const partnerView = (await lobby(b2)).duels.find(view => view.duel_id === duel.duel_id)!;
    expect(partnerView).toMatchObject({ status: "decided", result: { outcome: "lost", reason: "left" }, sides: [{}, { gave_up_by: 0 }] });
    expect((await lobby(a1)).duels.find(view => view.duel_id === duel.duel_id)!.sides[1]).toMatchObject({ gave_up_by: 0 });
    // Only the giver's own row counts it, once.
    expect((await giveUps(b1)).map(item => item.duel_id)).toEqual([duel.duel_id]);
    expect(await giveUps(b2)).toEqual([]);
    expect(await giveUps(a1)).toEqual([]);
    // A repeat, and a 0.8.x phone's body, answer the same and count nothing more.
    await ok(giveUp(b1, duel));
    await ok(giveUp(b2, duel, ON, env, { schema_version: 1, answering: null }));
    expect(await giveUps(b1)).toHaveLength(1);
    // The winners' read pays no win bonus and never asks the wallet for one.
    const won = await countAllRequests(env, target => ok<{ duel: DuelView; win_bonus?: Any }>(call(`/v1/duels/${RELAY}/${duel.duel_id}`, "GET", a1, undefined, ON, {}, target)));
    expect(won.value.duel.result).toMatchObject({ outcome: "won", reason: "left" });
    expect(won.value.win_bonus).toBeUndefined();
    expect(won.calls.filter(name => /creditDuelWin|creditGhostWin/.test(name))).toEqual([]);
    expect((await lobby(a2)).duels.find(view => view.duel_id === duel.duel_id)!.result).toMatchObject({ outcome: "won", reason: "left" });
    // The old ask and keep-playing routes are gone.
    expect((await call(`/v1/duels/${RELAY}/${duel.duel_id}/keep-playing`, "POST", b1, { schema_version: 1, answering: 1 })).status).toBe(404);
  }, 60_000);

  it("never offer a duel's room to friends, and refuse anyone outside the pair in words every app has", async () => {
    const { a1, a2, b1 } = await pairs();
    const duel = await accepted(a1, b1);
    const chapter = CHAPTERS.find(row => boardOfRow(row) === RELAY)!.adapter.key;
    const room = await ok<{ room_id: string; invite_code: string }>(call("/v2/rooms", "POST", a1, { ...chapter, idempotency_key: crypto.randomUUID(), duel: { duel_id: duel.duel_id, board: RELAY } }));
    // The Friends join, the friends list and the hosting alerts all ask the room this.
    for (const visitor of [a1, a2, b1]) expect(await env.ROOMS_V2.getByName(room.room_id).friendInvite(a1.player_id, visitor.player_id)).toMatchObject({ ok: false, code: "room_full" });
    // An old app's Share current room on a duel's room.
    const shared = await call("/v1/friends/share", "POST", a1, { schema_version: 1, room: { api_version: 2, room_id: room.room_id } });
    expect([shared.status, await errorCode(shared)]).toEqual([409, "room_full"]);
    const join = (who: Account) => call("/v2/rooms/join", "POST", who, { invite_code: room.invite_code, supported_simulation_versions: JOIN_VERSIONS });
    const outsider = await join(b1);
    expect([outsider.status, await errorCode(outsider)]).toEqual([409, "room_full"]);
    expect((await join(a2)).status).toBe(200);
  }, 60_000);

  it("keep a duel's room from being closed while its run is not done, and mark it on an inbox that asks", async () => {
    const { a1, b1 } = await pairs();
    const duel = await accepted(a1, b1);
    const chapter = CHAPTERS.find(row => boardOfRow(row) === RELAY)!.adapter.key;
    const room = await ok<{ room_id: string }>(call("/v2/rooms", "POST", a1, { ...chapter, idempotency_key: crypto.randomUUID(), duel: { duel_id: duel.duel_id, board: RELAY } }));
    const rows = async (headers: Record<string, string>) => (await ok<{ rooms: Any[] }>(call("/v1/room-inbox", "GET", a1, undefined, ON, headers))).rooms.filter(row => row.room_id === room.room_id);
    expect(await rows({ "X-AfterYou-Room-Duel": "1" })).toEqual([expect.objectContaining({ duel: true })]);
    expect((await rows({}))[0]).not.toHaveProperty("duel");
    // A rolled back Worker sends every stored value field to apps: each must be one the live one (4e154af54) knows.
    const kept = await runInDurableObject(env.PLAYERS.getByName(a1.player_id), async (_, ctx) =>
      JSON.parse(ctx.storage.sql.exec<{ entry: string }>("SELECT entry FROM room_index WHERE room_id=?", room.room_id).one().entry) as { duel?: true; value: Any });
    expect(kept.duel).toBe(true);
    const live = ["room_id", "chapter", "membership", "status", "revision", "remote_activity_sequence", "activity_at", "partner_left", "partner_reaction", "partner_line", "partner_name", "redo", "open_turns", "hard", "expired", "match_left", "duel_masks"];
    expect(Object.keys(kept.value).filter(key => !live.includes(key))).toEqual([]);
    const close = () => call(`/v2/rooms/${room.room_id}`, "DELETE", a1);
    const refused = await close();
    expect([refused.status, await errorCode(refused)]).toEqual([409, "duel_room_open"]);
    // Duels switched off: the run is only paused, so its room stays.
    const off = await call(`/v2/rooms/${room.room_id}`, "DELETE", a1, undefined, NO_DUELS);
    expect([off.status, await errorCode(off)]).toEqual([409, "duel_room_open"]);
    // The duel over (the other pip gives up), the room closes as any other.
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/give-up`, "POST", b1, { schema_version: 1 }));
    await ok(close());
  }, 60_000);

  it("hold a player who gave up three duels in a day from starting, accepting or queueing, until the oldest leaves the window", async () => {
    const { a1, b1 } = await pairs();
    for (let index = 0; index < MAX_GIVE_UPS; index++) await ok(giveUp(b1, await accepted(a1, b1)));
    expect(await giveUps(b1)).toHaveLength(MAX_GIVE_UPS);
    // The give up that made the third was allowed; the next duel is not: a challenge b1 sends, one b1 would accept, a queue.
    const refused = await challenge(b1, a1);
    expect(refused.status).toBe(409);
    const body = await refused.json<{ error: { code: string; again_in_ms: number } }>();
    expect(body.error.code).toBe("give_up_capped");
    expect(body.error.again_in_ms).toBeGreaterThan(GIVE_UP_WINDOW_MS - 60_000);
    expect(body.error.again_in_ms).toBeLessThanOrEqual(GIVE_UP_WINDOW_MS);
    const sent = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    const accept = await call(`/v1/duels/${RELAY}/${sent.duel_id}/accept`, "POST", b1, { schema_version: 1 });
    expect([accept.status, await errorCode(accept)]).toEqual([409, "give_up_capped"]);
  }, 120_000);

  it("count give ups only inside the window, so the hold ends when the oldest one is a day old", () => {
    const now = 10 * GIVE_UP_WINDOW_MS;
    const row = (...ages: number[]) => ({ ...blankParty(), give_ups: ages.map((age, index) => ({ duel_id: String(index), at: now - age })) });
    expect(leaveFreeAt([row(1000, 2000)], now)).toBeNull();
    // Three in the window: free when the oldest of the last three is a window old.
    expect(leaveFreeAt([row(1000, 2000, 3000)], now)).toBe(now - 3000 + GIVE_UP_WINDOW_MS);
    expect(leaveFreeAt([row(1000, 2000, 3000)], now + GIVE_UP_WINDOW_MS - 3000)).toBeNull();
    // One a window old no longer counts: the window resets for it.
    expect(leaveFreeAt([row(1000, 2000, GIVE_UP_WINDOW_MS + 1)], now)).toBeNull();
  });
});

describe("duel erasure", () => {
  it("reaches a party even while duels and leaderboards are off", async () => {
    const [a, b] = await Promise.all([create(), create()]);
    await befriend(a, b);
    await partner(a, b);
    expect((await call("/v1/identity", "DELETE", a, undefined, { CONFIG: configJson({}) })).status).toBe(200);
    const left = await env.LEADERBOARD_MEMBERS.getByName(b.player_id).partyRead(Date.now());
    expect(left.partner).toBeNull();
  });
});

describe("ghost races", () => {
  it("offer no race against Our run while the owner has no run on the board, and refuse one", async () => {
    const { a1, a2 } = await pairs();
    const ghosts = await ok<{ boards: { board: string; developer: number | null }[] }>(call("/v1/duels/ghosts", "GET", a1));
    expect(ghosts.boards.every(item => item.developer === null)).toBe(true);
    const refused = await call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "developer", entry_id: null });
    expect(refused.status).toBe(404);
    expect(await errorCode(refused)).toBe("ghost_not_found");
    expect((await lobby(a1)).duels).toEqual([]);
    expect((await lobby(a2)).duels).toEqual([]);
  });

});

describe("the first win over Our run", () => {
  // Our run's time on a board where the owner has a run: a run this build never checked, or one that cannot be kept, never pays.
  const OURS = 400;
  /** The player's ghost win lines: [board, amount, duel] each. */
  const lines = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) =>
    !ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='pollen_claims'").toArray().length ? [] : ctx.storage.sql.exec<{ claim_key: string; amount: number; data: string }>("SELECT claim_key,amount,data FROM pollen_claims WHERE kind='ghostwin'").toArray()
      .map(row => [row.claim_key, row.amount, (JSON.parse(row.data) as { detail: { duel_id: string } }).detail.duel_id]));
  it("never pays a win over Our run decided before the check, or one whose run could not be kept for it", async () => {
    await checksOn();
    const { a1, a2 } = await pairs();
    const now = Date.now(), members: [string, string] = [a1.player_id, a2.player_id];
    // The owner's ranked run is Our run; a race against it takes its entry and time when the board makes the race.
    const owner = "o".repeat(22), checkpoint = { stage_index: 2, marker: 7 } as never as CheckpointV2, mine = ["p".repeat(22), owner] as [string, string];
    const ourRun: LeaderboardRun = { schema_version: 1, board: RELAY, entry_id: await entryId("w".repeat(22), 0), pair_key: await pairKey(...mine), members: mine, ticks: OURS, finished_at: new Date(1000).toISOString(), finished_ms: 1000,
      chapter: { ...RELAY_KEY }, simulation_version: 20, checkpoint, proof: await encodeProof(checkpoint) };
    const stub = env.LEADERBOARD_BOARDS.getByName(RELAY);
    await stub.submit(RELAY, ourRun, undefined, owner);
    await stub.standings(RELAY, [{ entry_id: ourRun.entry_id, eligible: true, reason: "", members: [{ name: null, rev: 0 }, { name: null, rev: 0 }] }]);
    const work = (await stub.pendingWork()).replay.find(item => item.entry_id === ourRun.entry_id)!;
    await stub.verdicts(RELAY, [{ entry_id: ourRun.entry_id, proof_hash: work.proof_hash, valid: true, measured_ticks: OURS, reason: "" }], 1, 0, owner);
    const ours = { source: "developer" as const, entry_id: null, rank: null, ticks: OURS, names: null };
    // A race this build never checked, decided as a win the moment the pair finished.
    const old = newGhostRace({ duel_id: "c".repeat(32), board: RELAY, chapter: RELAY_KEY, steps: 2, starter: a1.player_id, a: blankSide(members, "pair"), ghost: ours }, now);
    Object.assign(old.sides[0], { finished_ms: now, ticks: OURS - 5, steps: 2, check: "none" });
    Object.assign(old, { status: "decided", result: { winner: 0, reason: "faster", decided_ms: now, margin_ticks: 5 } });
    // A fast finish whose run came too big to keep: the check cannot run, so the race ends unchecked. Before any proof
    // comes (an open turns room's run comes later, from a member's post), the race waits for one.
    const lost = newGhostRace({ duel_id: "f".repeat(32), board: RELAY, chapter: RELAY_KEY, steps: 2, starter: a1.player_id, a: blankSide(members, "pair"), ghost: ours }, now);
    const boards = env.LEADERBOARD_BOARDS.getByName(RELAY);
    for (const duel of [old, lost]) await runInDurableObject(boards, async (board: LeaderboardBoard) => { await board.duelCreate(duel); });
    for (const id of members) await env.LEADERBOARD_MEMBERS.getByName(id).partyApply(id, { kind: "add_duels", refs: [old, lost].map(duel => ({ duel_id: duel.duel_id, board: RELAY, at: now })) }, now);
    await boards.duelAct(lost.duel_id, { kind: "claim", player: a1.player_id, room_id: "r".repeat(22), invite_code: "i".repeat(20), room_absent: false });
    const finish = { room_id: "r".repeat(22), revision: 4, steps: 2, ticks: OURS - 5, turn: null, complete: true, at_ms: now, entry_id: "e".repeat(32) };
    const waiting = await boards.duelProgress(lost.duel_id, finish);
    expect(waiting.ok && waiting.value.status).toBe("running");
    expect(waiting.ok && waiting.value.sides[0]!.check).toBe("waiting");
    const tooBig = { proof: { ...await encodeProof(checkpoint), byte_length: MAX_DUEL_PROOF_CHARS + 1 }, simulation_version: 20 };
    const noted = await boards.duelProgress(lost.duel_id, { ...finish, revision: 5 }, tooBig);
    expect(noted.ok && noted.value.result).toMatchObject({ reason: "unchecked", winner: null });
    const views = (await lobby(a1)).duels;
    expect(views.find(duel => duel.duel_id === old.duel_id)!.result).toMatchObject({ outcome: "won" });
    for (const duel of [old, lost]) expect((await detail(a1, views.find(view => view.duel_id === duel.duel_id)!)).ghost_bonus).toBeUndefined();
    await lobby(a2);
    for (const account of [a1, a2]) expect(await lines(account)).toEqual([]);
    expect(await proofRows()).toBe(0);
  }, 60_000);
});

describe("duel lobby reads", () => {
  /** The calls one GET makes, through the counting env. */
  async function calls(account: Account, path: string): Promise<string[]> {
    const meter = countingEnv(Object.assign({ ...env }, ON) as Env);
    const answer = await call(path, "GET", account, undefined, ON, {}, meter.env);
    expect(answer.status, await answer.text()).toBe(200);
    return meter.calls;
  }
  // Measured 2026-11-02, for the hint reads on the phone (game/services/duel_hint_reads.gd): a lobby read is the sign-in, both
  // party rows and one board per chapter holding a duel; one running duel's read is the sign-in and its board.
  it("cost 3 requests plus one per chapter for the lobby, and 2 for one running duel", async () => {
    const { a1, a2 } = await pairs();
    const keys = [...new Set(CHAPTERS.map(boardOfRow))].filter(key => boardKeys().includes(key));
    expect(keys.length).toBeGreaterThanOrEqual(10);
    let held: DuelView[] = [];
    for (const [count, added] of [[1, 1], [5, 4], [10, 5]] as const) {
      held = [...held, ...await seedDuels([a1, a2], added, keys.slice(held.length, held.length + added))];
      const lobbyCalls = await calls(a1, "/v1/duels");
      expect(lobbyCalls).toEqual(["PLAYERS.authorize", "LEADERBOARD_MEMBERS.partyRead", "LEADERBOARD_MEMBERS.partyRead", ...Array(count).fill("LEADERBOARD_BOARDS.duelRead")]);
    }
    expect(held).toHaveLength(10);
    expect(await calls(a1, `/v1/duels/${held[0].board}/${held[0].duel_id}`)).toEqual(["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead"]);
  }, 60_000);

  it("cost an ended duel's read the win bonus once when won, and nothing more when lost", async () => {
    const { a1, a2 } = await pairs();
    const [won] = await seedDuels([a1, a2], 1, [RELAY], "won");
    const [lost] = await seedDuels([a1, a2], 1, [RELAY], "lost");
    // The seeding lobby read already paid the win, so the first read asks the wallet once more (it answers the same, once-only
    // line) and keeps its receipt on the duel row; every read after is the sign-in and the board read only.
    expect(await calls(a1, `/v1/duels/${won.board}/${won.duel_id}`)).toEqual(["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead", "PLAYERS.creditDuelWin", "LEADERBOARD_BOARDS.duelReceipt"]);
    expect(await calls(a1, `/v1/duels/${won.board}/${won.duel_id}`)).toEqual(["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead"]);
    // A loss with no room asks nothing, so it keeps nothing either.
    expect(await calls(a1, `/v1/duels/${lost.board}/${lost.duel_id}`)).toEqual(["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead"]);
  }, 60_000);
});

describe("duel hints", () => {
  // The live socket and duels on, at the Worker and in every object (objects read their own CONFIG).
  const LIVE = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "LIVE_CONNECTION_ENABLED"] }) };
  const LIVE_OFF = ON;
  type Socket = { messages: Any[] };
  const objectsLive = (stubs: DurableObjectStub[], on = true) => objectConfig(stubs, on ? LIVE.CONFIG : ON.CONFIG);
  afterEach(() => { vi.restoreAllMocks(); });
  async function connect(who: Account): Promise<Socket> {
    const answer = await call(LIVE_PATH, "GET", who, undefined, LIVE, { Upgrade: "websocket" });
    expect(answer.status).toBe(101);
    const ws = answer.webSocket!; ws.accept();
    const socket: Socket = { messages: [] };
    ws.addEventListener("message", event => { const text = String(event.data); if (text !== "pong") socket.messages.push(JSON.parse(text) as Any); });
    return socket;
  }
  const duelEvents = (socket: Socket) => socket.messages.filter(message => message.type === "duels_changed");
  async function until(condition: () => boolean, ms = 8000): Promise<void> {
    const end = Date.now() + ms;
    while (!condition()) { if (Date.now() > end) throw new Error("timed out"); await new Promise(resolve => setTimeout(resolve, 5)); }
  }
  const pause = () => new Promise(resolve => setTimeout(resolve, 80));
  /** Runs one change and checks how many duel hints each socket got for it. */
  async function step(sockets: Record<string, Socket>, change: () => Promise<unknown>, expected: Record<string, number>): Promise<Record<string, Any[]>> {
    const before = Object.fromEntries(Object.entries(sockets).map(([name, socket]) => [name, duelEvents(socket).length]));
    await change();
    await until(() => Object.entries(expected).every(([name, count]) => duelEvents(sockets[name]).length >= before[name] + count));
    await pause();
    const got = Object.fromEntries(Object.entries(sockets).map(([name, socket]) => [name, duelEvents(socket).slice(before[name])]));
    expect(Object.fromEntries(Object.entries(got).map(([name, list]) => [name, list.length]))).toEqual(expected);
    return got;
  }
  const players = (...accounts: Account[]) => accounts.map(account => env.PLAYERS.getByName(account.player_id) as unknown as DurableObjectStub);
  const board = () => env.LEADERBOARD_BOARDS.getByName(RELAY) as unknown as DurableObjectStub;

  it("are said to be on in every duel read while duels and the live socket are both on, so a rolled back server slows nobody", async () => {
    const { a1 } = await pairs();
    const race = (await ok<{ duel: DuelView }>(call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: await rankedRun() }, LIVE))).duel;
    const read = (vars: typeof LIVE) => Promise.all([ok<Any>(call("/v1/duels", "GET", a1, undefined, vars)), ok<Any>(call("/v1/duels/" + RELAY + "/" + race.duel_id, "GET", a1, undefined, vars))]);
    for (const answer of await read(LIVE)) expect(answer).toHaveProperty("duel_hints_version", 1);
    for (const answer of await read(LIVE_OFF)) expect(answer).not.toHaveProperty("duel_hints_version");
    // The capability answer keeps its bytes: the pace follows the latest read, never a capability read once per session.
    expect(await ok<Any>(call("/v2/capabilities", "GET", a1, undefined, LIVE, { "X-AfterYou-Duels": "1" }))).not.toHaveProperty("duel_hints_version");
  });

  it("tell only the player whose party row changed: an invite, an accept, a cancel and a leave, never a dismiss", async () => {
    const [a, b, c] = await Promise.all([create(), create(), create()]);
    await befriend(a, b); await befriend(a, c); await befriend(b, c);
    await objectsLive(players(a, b, c));
    const sockets = { a: await connect(a), b: await connect(b), c: await connect(c) };
    const party = (who: Account, action: string, body: Any = {}) => ok(call("/v1/duels/party/" + action, "POST", who, { schema_version: 1, ...body }, LIVE));
    const [invite] = (await step(sockets, () => party(a, "invite", { friend: b.player_id }), { a: 0, b: 1, c: 0 })).b;
    // A party hint names no duel: the lobby reads once.
    expect(invite).toEqual({ type: "duels_changed", at: expect.any(Number) });
    await step(sockets, () => party(b, "accept", { from: a.player_id }), { a: 1, b: 0, c: 0 });
    await step(sockets, () => party(c, "invite", { friend: a.player_id }), { a: 1, b: 0, c: 0 });
    await step(sockets, () => party(a, "dismiss", { from: c.player_id }), { a: 0, b: 0, c: 0 });
    // Asking b takes back c's invite to a (already dismissed there), so a's row is told too.
    await step(sockets, () => party(c, "invite", { friend: b.player_id }), { a: 1, b: 1, c: 0 });
    await step(sockets, () => party(c, "cancel"), { a: 0, b: 1, c: 0 });
    await step(sockets, () => party(b, "leave"), { a: 1, b: 0, c: 0 });
  });

  it("say a duel is over when a give up ends it, so a phone reads it wherever its player is", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    const duel = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    await objectsLive([...players(a1, a2, b1, b2), board()]);
    const sockets = { a1: await connect(a1), a2: await connect(a2) };
    const got = await step(sockets, () => ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/give-up`, "POST", a1, { schema_version: 1 }, LIVE)), { a1: 0, a2: 1 });
    expect(got.a2[0]).toEqual({ type: "duels_changed", duel: duel.duel_id, at: expect.any(Number), over: true });
  });

  it("tell the partner of a new ghost race, and cost one Player request per player told, writing no row", async () => {
    const { a1, a2 } = await pairs();
    await objectsLive([...players(a1, a2), board()]);
    const sockets = { a1: await connect(a1), a2: await connect(a2) };
    const hints = vi.spyOn(Player.prototype, "liveHint");
    const race = async (vars: typeof LIVE) => ok<{ duel: DuelView }>(call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: await rankedRun() }, vars));
    const stubs = { a1: players(a1)[0], a2: players(a2)[0] };
    const told = await meterRows(stubs, () => step(sockets, () => race(LIVE), { a1: 0, a2: 1 }));
    expect(hints).toHaveBeenCalledTimes(1);
    // The same race with hints off writes the same rows: a hint stores nothing.
    await objectsLive(players(a1, a2), false);
    const quiet = await meterRows(stubs, () => race(LIVE_OFF));
    expect(hints).toHaveBeenCalledTimes(1);
    expect(told.rows.a2.written).toBe(quiet.rows.a2.written);
    expect(told.rows.a1.written).toBe(quiet.rows.a1.written);
  });
});

describe("pair keys by platform account in duels (PAIR-KEYS.md)", () => {
  const PLATFORM = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "LEADERBOARD_REQUIRE_PLATFORM"] }) };
  const links = () => env.PLATFORM_LINKS.getByName(PLATFORM_LINKS_OBJECT);
  const linkAs = async (account: Account, provider: "play_games" | "game_center", letter: string, replace = false) =>
    expect((await links().link(provider, letter.repeat(64), account.player_id, replace)).status).toBe("linked");
  const send = (from: Account, to: Account, vars: Record<string, string>, base: Env = env) =>
    call("/v1/duels/challenge", "POST", from, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: to.player_id, board: RELAY }, vars, {}, base);

  it("treats identity pairs behind the same two accounts as one opposing pair, for one more read, and only while the rule is on", async () => {
    const { a1, b1, b2 } = await pairs();
    await linkAs(b1, "play_games", "1"); await linkAs(b2, "game_center", "2");
    const meter = countingEnv(Object.assign({ ...env }, PLATFORM) as Env);
    await ok(send(a1, b1, PLATFORM, meter.env));
    expect(meter.calls.filter(name => name.startsWith("PLATFORM"))).toEqual(["PLATFORM_LINKS.accountsAmong"]);
    // The same two people on new identities, their links moved with "Keep this phone".
    const [b3, b4] = await Promise.all([create(), create()]);
    await befriend(b3, b4); await befriend(a1, b3); await partner(b3, b4);
    await linkAs(b3, "play_games", "1", true); await linkAs(b4, "game_center", "2", true);
    const again = await send(a1, b3, PLATFORM);
    expect(again.status).toBe(409);
    expect(await errorCode(again)).toBe("duel_already_open");
    // Rule off: no read, and they are another pair.
    const off = countingEnv(Object.assign({ ...env }, ON) as Env);
    await ok(send(a1, b3, ON, off.env));
    expect(off.calls.filter(name => name.startsWith("PLATFORM"))).toEqual([]);
    // No view carries either key.
    const shown = JSON.stringify(await lobby(a1, PLATFORM)) + JSON.stringify(await lobby(b3, PLATFORM));
    expect(shown).not.toContain("account_key");
    expect(shown).not.toContain("pair_key");
  }, 60_000);

  it("caps the win bonus once a week per opposing pair by either key, before and after the rule", async () => {
    const { a1, a2 } = await pairs();
    const ids = [a1.player_id, a2.player_id] as [string, string];
    const key = await pairKey(...ids), now = Date.now(), refs: { duel_id: string; board: string; at: number }[] = [];
    // Before the rule (id key P), the same pair after it (P with account K), other identities behind K (Q with K), and another pair (R).
    const opponents: [string, string | undefined][] = [["P", undefined], ["P", "K"], ["Q", "K"], ["R", undefined]];
    for (const [index, [pair, account]] of opponents.entries()) {
      const duel_id = (await digest(`won\n${key}\n${index}\n${now}`)).slice(0, 32);
      const others = [`s${index}`.padEnd(22, "s"), `t${index}`.padEnd(22, "t")] as [string, string];
      const duel = newFriendDuel({ duel_id, board: RELAY, chapter: { ...RELAY_KEY }, steps: CHAPTERS[0].adapter.stages.length, starter: ids[0], a: blankSide(ids, key),
        b: blankSide(others, pair.repeat(64), undefined, account?.repeat(64)), known: [] }, now);
      Object.assign(duel, { status: "decided", accepted_ms: now, result: { winner: 0, reason: "faster", decided_ms: now, margin_ticks: 30 } });
      await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (target: LeaderboardBoard) => { await target.duelCreate(duel); });
      refs.push({ duel_id, board: RELAY, at: now });
    }
    for (const id of ids) await env.LEADERBOARD_MEMBERS.getByName(id).partyApply(id, { kind: "add_duels", refs }, now);
    await lobby(a1);
    const lines = await runInDurableObject(env.PLAYERS.getByName(a1.player_id), async (_, ctx) => ledgerLines(ctx.storage, "duelwin:", 16));
    expect(lines).toHaveLength(4);
    const paid = lines.filter(line => line.amount > 0).map(line => String(line.detail.opponent)).sort();
    // One of the three wins over the same people counts and the other pair's win counts. The ids-only and accounts-only wins meet through the line naming both, so a payment order where that line comes last can still count two.
    expect(paid).toHaveLength(2);
    expect(paid).toContain("R".repeat(64));
    expect(lines.filter(line => line.detail.reason === "same_pair")).toHaveLength(2);
  }, 60_000);
});

describe("duel board guards", () => {
  const T0 = 1_900_000_000_000;
  const side = (n: number) => blankSide(["p" + n + "a".padEnd(20, "a"), "p" + n + "b".padEnd(20, "b")], "pk" + n);
  const race = (n: number, now: number) => newGhostRace({ duel_id: n.toString(16).padStart(32, "0"), board: RELAY, chapter: RELAY_KEY, steps: 2, starter: side(n).members[0]!, a: side(n),
    ghost: { source: "developer", entry_id: null, rank: null, ticks: 900, names: null } }, now);
  it("a board full of races nobody opened refuses until they expire, then settles the oldest and takes the new one", async () => {
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName("guards-" + RELAY), async (_, ctx) => {
      const store = new DuelStore(ctx.storage);
      for (let n = 0; n < MAX_BOARD_DUELS; n++) expect(store.create(race(n, T0 + n), T0 + n)).not.toBeNull();
      const count = () => ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM duels").one().n;
      expect(store.create(race(MAX_BOARD_DUELS, T0 + 3_600_000), T0 + 3_600_000)).toBeNull();
      // Two days on, the oldest unclaimed races have expired: one row goes and the new race fits.
      const later = T0 + UNCLAIMED_RACE_MS + 1_000;
      expect(store.create(race(MAX_BOARD_DUELS + 1, later), later)).not.toBeNull();
      expect(count()).toBe(MAX_BOARD_DUELS);
      expect(ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM duels WHERE status='unfinished'").one().n).toBe(31);
    });
  }, 120_000);
  it("settles expired races however many claimed ones are older, and keeps a decided duel over other settled ones", async () => {
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName("guards-pinned-" + RELAY), async (_, ctx) => {
      const store = new DuelStore(ctx.storage);
      const claim = (n: number, at: number) => { const duel = race(n, at); store.create(duel, at);
        expect(store.act(duel.duel_id, { kind: "claim", player: duel.sides[0].members[0]!, room_id: "room" + n, invite_code: "code" + n, room_absent: false }, at).ok).toBe(true); return duel; };
      // The oldest rows: a race that was decided, then MAX_SETTLED_ON_FULL claimed races that are still running.
      const won = claim(0, T0);
      expect((await store.progress(won.duel_id, { room_id: "room0", revision: 1, steps: 2, ticks: 500, turn: null, complete: true, at_ms: T0 + 1, entry_id: "e".repeat(32) }, T0 + 1)).ok).toBe(true);
      for (let n = 1; n <= MAX_SETTLED_ON_FULL; n++) claim(n, T0 + 10 + n);
      // One race that ended unfinished long after, then roomless races fill the board.
      const stalled = race(MAX_SETTLED_ON_FULL + 1, T0 + 100);
      store.create(stalled, T0 + 100);
      store.read([stalled.duel_id], T0 + 100 + UNCLAIMED_RACE_MS);
      for (let n = MAX_SETTLED_ON_FULL + 2; n < MAX_BOARD_DUELS; n++) store.create(race(n, T0 + UNCLAIMED_RACE_MS + n), T0 + UNCLAIMED_RACE_MS + n);
      const statusOf = (id: string) => ctx.storage.sql.exec<{ status: string }>("SELECT status FROM duels WHERE duel_id=?", id).toArray()[0]?.status;
      expect(statusOf(won.duel_id)).toBe("decided");
      // Full: the unfinished race goes first, though the decided one is older.
      const next = T0 + UNCLAIMED_RACE_MS + 1_000;
      expect(store.create(race(MAX_BOARD_DUELS, next), next)).not.toBeNull();
      expect(statusOf(stalled.duel_id)).toBeUndefined();
      expect(statusOf(won.duel_id)).toBe("decided");
      // Then the decided one goes before any open race; after that, expired roomless races free rows past the claimed ones.
      expect(store.create(race(MAX_BOARD_DUELS + 1, next), next)).not.toBeNull();
      expect(statusOf(won.duel_id)).toBeUndefined();
      expect(store.create(race(MAX_BOARD_DUELS + 2, next), next)).toBeNull();
      const later = T0 + 2 * UNCLAIMED_RACE_MS + MAX_BOARD_DUELS + 1_000;
      expect(later).toBeLessThan(T0 + STALL_MS);
      expect(store.create(race(MAX_BOARD_DUELS + 3, later), later)).not.toBeNull();
      expect(ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM duels WHERE status='running' AND json_extract(data,'$.sides[0].room') IS NOT NULL").one().n).toBe(MAX_SETTLED_ON_FULL);
    });
  }, 120_000);
  it("a claimed race keeps its board row past the unclaimed limit", async () => {
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName("guards-claimed-" + RELAY), async (_, ctx) => {
      const store = new DuelStore(ctx.storage);
      for (let n = 0; n < MAX_BOARD_DUELS; n++) {
        const duel = race(n, T0 + n);
        store.create(duel, T0 + n);
        expect(store.act(duel.duel_id, { kind: "claim", player: duel.sides[0].members[0]!, room_id: "room" + n, invite_code: "code" + n, room_absent: false }, T0 + n).ok).toBe(true);
      }
      const later = T0 + UNCLAIMED_RACE_MS + 1_000;
      expect(store.create(race(MAX_BOARD_DUELS, later), later)).toBeNull();
    });
  }, 120_000);
  it("queues a run copy row only for the room a claim made the side's own", async () => {
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName("guards-copies-" + RELAY), async (_, ctx) => {
      const store = new DuelStore(ctx.storage);
      const [a, b] = [side(1), side(2)];
      const duel = newFriendDuel({ duel_id: "f".repeat(32), board: RELAY, chapter: RELAY_KEY, steps: 2, starter: a.members[0]!, a, b, known: [] }, T0);
      accept(duel, b.members[0]!, T0 + 1, true);
      store.create(duel, T0 + 1);
      const claim = (player: string, room: string) => store.act(duel.duel_id, { kind: "claim", player, room_id: room, invite_code: "i" + room, room_absent: false }, T0 + 2);
      expect(claim(a.members[0]!, "won")).toMatchObject({ ok: true, value: { room: { room_id: "won" } } });
      // The partner's own room lost the race: the side's room is the first one, and no row names the loser.
      expect(claim(a.members[1]!, "lost")).toMatchObject({ ok: true, value: { room: { room_id: "won" } } });
      const rooms = ctx.storage.sql.exec<{ room_id: string }>("SELECT room_id FROM duel_run_copies").toArray().map(row => row.room_id);
      expect(rooms).toEqual(["won"]);
    });
  });
});

describe("payout receipts on an ended duel", () => {
  type Detail = Awaited<ReturnType<typeof detail>>;
  const FIRST_WIN = ["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead", "PLAYERS.creditDuelWin", "PLAYERS.duelRoomPay", "LEADERBOARD_BOARDS.duelReceipt"];
  const LATER = ["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead"];
  const NO_POLLEN = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS"] }) };
  /** The board's stored row of a duel, as text and as its receipts by seat. */
  const row = (id: string) => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => ctx.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", id).one().data);
  const receipts = async (id: string) => (JSON.parse(await row(id)) as { receipts?: Record<string, unknown> }).receipts ?? {};
  /** A player's duel and ghost win lines. */
  const lines = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) =>
    [...ledgerLines(ctx.storage, "duelwin:"), ...ledgerLines(ctx.storage, "ghostwin:")].map(line => [line.key, line.amount]));
  const balanceOf = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) => walletBalance(ctx.storage, Date.now()));
  /** One duel read with its Durable Object calls counted, through `base` (a faulty env, say) and `vars`. */
  async function counted(account: Account, duel: DuelView, base: Env = env, vars = ON): Promise<{ answer: Detail; calls: string[] }> {
    const meter = countingEnv(Object.assign({ ...base }, vars) as Env);
    const answer = await ok<Detail>(call(`/v1/duels/${duel.board}/${duel.duel_id}`, "GET", account, undefined, vars, {}, meter.env));
    return { answer, calls: meter.calls };
  }
  type Real = (...args: unknown[]) => Promise<unknown>;
  /** `base` with one RPC on `name`'s stubs replaced: `fault` gets the real call and the arguments. */
  function faulty(base: Env, name: "PLAYERS" | "LEADERBOARD_BOARDS", method: string, fault: (real: Real, ...args: unknown[]) => Promise<unknown>): Env {
    const namespace = base[name] as unknown as DurableObjectNamespace;
    const wrapped = new Proxy(namespace, { get(target, key) {
      if (key !== "getByName") { const value = Reflect.get(target, key); return typeof value === "function" ? value.bind(target) : value; }
      return (id: string) => {
        const stub = target.getByName(id) as unknown as Record<string, Real>;
        return new Proxy(stub, { get(inner, prop) {
          const value = Reflect.get(inner, prop);
          if (typeof prop !== "string" || typeof value !== "function") return value;
          const real: Real = (...args) => inner[prop](...args);
          return prop === method ? (...args: unknown[]) => fault(real, ...args) : real;
        } });
      };
    } });
    return { ...base, [name]: wrapped } as Env;
  }
  /**
   * A friend duel played to its end with duel run checks off: pair A wins by 40 ticks. Each side's first pip claims a room
   * and the room reports its finished run to the board, as its final turn does.
   */
  async function ended() {
    await checksOn(ON.CONFIG);
    const { a1, a2, b1, b2 } = await pairs();
    const duel = (await ok<{ duel: DuelView }>(challenge(a1, b1))).duel;
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
    const board = env.LEADERBOARD_BOARDS.getByName(RELAY), now = Date.now();
    for (const [host, ticks, letter] of [[a1, 1000, "a"], [b1, 1040, "b"]] as [Account, number, string][]) {
      const room_id = letter.repeat(22);
      await board.duelAct(duel.duel_id, { kind: "claim", player: host.player_id, room_id, invite_code: letter.repeat(20), room_absent: false });
      await board.duelProgress(duel.duel_id, { room_id, revision: 4, steps: 2, ticks, turn: null, complete: true, at_ms: now, entry_id: letter.repeat(32) });
    }
    return { a1, a2, b1, b2, duel };
  }

  it("are kept by the board only on a final duel that seats the player, once, moving no time and telling nobody", async () => {
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName("receipts-" + RELAY), async (_, ctx) => {
      const told: unknown[] = [];
      const store = new DuelStore(ctx.storage, news => told.push(...news), () => false);
      const T0 = 1_900_000_000_000, ids = ["ra", "rb", "rc", "rd"].map(id => id.padEnd(22, "x"));
      const make = (n: number, end: boolean) => {
        const duel = newFriendDuel({ duel_id: n.toString(16).padStart(32, "0"), board: RELAY, chapter: RELAY_KEY, steps: 2, starter: ids[0], a: blankSide([ids[0], ids[1]], "pa"), b: blankSide([ids[2], ids[3]], "pb"), known: [] }, T0);
        Object.assign(duel, { status: "running", accepted_ms: T0 });
        if (end) Object.assign(duel, { status: "decided", result: { winner: 0, reason: "faster", decided_ms: T0, margin_ticks: 30 } });
        store.create(duel, T0);
        return duel.duel_id;
      };
      const rowOf = (id: string) => ctx.storage.sql.exec<{ data: string; updated_ms: number }>("SELECT data,updated_ms FROM duels WHERE duel_id=?", id).one();
      const running = make(1, false), ended = make(2, true);
      const shown = { win_bonus: { amount: 250, counted: true } };
      told.length = 0;
      // A running duel keeps none: a read that saw it running asked nothing.
      expect(store.receipt(running, ids[0], shown)).toBe(false);
      const before = rowOf(ended);
      expect(store.receipt(ended, ids[3], { pay: { turns: 2, plain: 1, blooms: 0, duel: 0, duel_percent: 50, boost: 0, boost_percent: 0, total: 1, held: 0 } })).toBe(true);
      expect(store.receipt(ended, ids[0], shown)).toBe(true);
      // The first receipt for a seat stays; a stranger, or an id no longer seated, keeps none.
      expect(store.receipt(ended, ids[0], { win_bonus: { amount: 0, counted: false } })).toBe(false);
      expect(store.receipt(ended, "zz".padEnd(22, "z"), shown)).toBe(false);
      const after = rowOf(ended);
      expect(after.updated_ms).toBe(before.updated_ms);
      expect((JSON.parse(after.data) as { updated_ms: number }).updated_ms).toBe((JSON.parse(before.data) as { updated_ms: number }).updated_ms);
      expect(Object.keys((JSON.parse(after.data) as { receipts: Record<string, unknown> }).receipts).sort()).toEqual(["0", "3"]);
      expect((JSON.parse(after.data) as { receipts: Record<string, unknown> }).receipts["0"]).toEqual({ v: 1, shown });
      expect(told).toEqual([]);
      // Erasure drops the player's receipt with their id.
      expect(store.forgetPlayer(ids[0], T0 + 1)).toBe(2);
      const erased = rowOf(ended).data;
      expect(erased).not.toContain(ids[0]);
      expect(Object.keys((JSON.parse(erased) as { receipts: Record<string, unknown> }).receipts)).toEqual(["3"]);
    });
  });

  it("pay a won friend duel once and answer every later read from the duel row, two requests, with the same pay", async () => {
    const { a1, b1, duel } = await ended();
    const before = await balanceOf(a1);
    const first = await counted(a1, duel);
    expect(first.answer.win_bonus).toEqual({ amount: 250, counted: true });
    expect(first.calls).toEqual(FIRST_WIN);
    expect(await balanceOf(a1)).toBe(before + 250);
    for (let read = 0; read < 3; read++) {
      const later = await counted(a1, duel);
      expect(later.calls).toEqual(LATER);
      expect({ pay: later.answer.pay, win_bonus: later.answer.win_bonus }).toEqual({ pay: first.answer.pay, win_bonus: first.answer.win_bonus });
    }
    expect(await balanceOf(a1)).toBe(before + 250);
    expect(await lines(a1)).toEqual([["duelwin:" + duel.duel_id, 250]]);
    // The loser's read asks only the room pay, keeps it, and is two requests after.
    const lost = await counted(b1, duel);
    expect(lost.calls).toEqual(["PLAYERS.authorize", "LEADERBOARD_BOARDS.duelRead", "PLAYERS.duelRoomPay", "LEADERBOARD_BOARDS.duelReceipt"]);
    expect(lost.answer.win_bonus).toBeUndefined();
    const again = await counted(b1, duel);
    expect(again.calls).toEqual(LATER);
    expect(again.answer.pay).toEqual(lost.answer.pay);
    // Kept by seat, never by id: the row names no more ids than before.
    const kept = await receipts(duel.duel_id);
    expect(Object.keys(kept).sort()).toEqual(["0", "2"]);
    expect(JSON.stringify(kept)).not.toMatch(new RegExp([a1, b1].map(account => account.player_id).join("|")));
    // No view shows a receipt to anyone.
    expect(JSON.stringify(first.answer.duel)).not.toContain("receipt");
  }, 60_000);

  it("let the lobby skip a duel the read already paid, though the party row was never told", async () => {
    const { a1, duel } = await ended();
    await counted(a1, duel);
    expect((await env.LEADERBOARD_MEMBERS.getByName(a1.player_id).partyRead(Date.now())).settled).not.toContain(duel.duel_id);
    const meter = countingEnv(Object.assign({ ...env }, ON) as Env);
    await ok(call("/v1/duels", "GET", a1, undefined, ON, {}, meter.env));
    expect(meter.calls).toEqual(["PLAYERS.authorize", "LEADERBOARD_MEMBERS.partyRead", "LEADERBOARD_MEMBERS.partyRead", "LEADERBOARD_BOARDS.duelRead"]);
    expect(await lines(a1)).toEqual([["duelwin:" + duel.duel_id, 250]]);
  }, 60_000);

  it("pay once when two phones of each winner and the lobby read at the same moment", async () => {
    const { a1, a2, duel } = await ended();
    const before = [await balanceOf(a1), await balanceOf(a2)];
    const answers = await Promise.all([detail(a1, duel), detail(a1, duel), detail(a2, duel), detail(a2, duel), lobby(a1), lobby(a2)]);
    for (const answer of answers.slice(0, 4) as Detail[]) expect(answer.win_bonus).toEqual({ amount: 250, counted: true });
    expect([await balanceOf(a1), await balanceOf(a2)]).toEqual(before.map(value => value + 250));
    for (const account of [a1, a2]) expect(await lines(account)).toEqual([["duelwin:" + duel.duel_id, 250]]);
    for (const account of [a1, a2]) expect((await counted(account, duel)).calls).toEqual(LATER);
  }, 60_000);

  it("pay nothing twice when the receipt is lost after the wallet paid, and keep it on the next read", async () => {
    const { a1, duel } = await ended();
    const before = await balanceOf(a1);
    const lost = faulty(env, "LEADERBOARD_BOARDS", "duelReceipt", async () => { throw new Error("lost before the receipt"); });
    expect((await counted(a1, duel, lost)).answer.win_bonus).toEqual({ amount: 250, counted: true });
    expect(await receipts(duel.duel_id)).toEqual({});
    const next = await counted(a1, duel);
    expect(next.answer.win_bonus).toEqual({ amount: 250, counted: true });
    expect(next.calls).toEqual(FIRST_WIN);
    expect((await counted(a1, duel)).calls).toEqual(LATER);
    expect(await balanceOf(a1)).toBe(before + 250);
    expect(await lines(a1)).toEqual([["duelwin:" + duel.duel_id, 250]]);
  }, 60_000);

  it("keep an unpaid win past its shown time until a lobby read pays it, once", async () => {
    const { a1, duel } = await ended();
    const before = await balanceOf(a1);
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(duel.board), async (_, ctx) => {
      const data = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", duel.duel_id).one().data) as { result: { decided_ms: number } };
      data.result.decided_ms -= 8 * DAY;
      ctx.storage.sql.exec("UPDATE duels SET data=? WHERE duel_id=?", JSON.stringify(data), duel.duel_id);
    });
    const down = faulty(env, "PLAYERS", "creditDuelWin", async () => { throw new Error("wallet unreachable"); });
    await ok(call("/v1/duels", "GET", a1, undefined, ON, {}, down));
    expect(await balanceOf(a1)).toBe(before);
    expect((await lobby(a1)).duels.map(view => view.duel_id)).toContain(duel.duel_id);
    expect(await balanceOf(a1)).toBe(before + 250);
    expect((await lobby(a1)).duels.map(view => view.duel_id)).not.toContain(duel.duel_id);
    expect(await balanceOf(a1)).toBe(before + 250);
  }, 60_000);

  it("keep no receipt when the wallet failed, so the next read pays", async () => {
    const { a1, duel } = await ended();
    const before = await balanceOf(a1);
    const down = faulty(env, "PLAYERS", "creditDuelWin", async () => { throw new Error("wallet unreachable"); });
    expect((await counted(a1, duel, down)).answer.win_bonus).toBeUndefined();
    expect(await receipts(duel.duel_id)).toEqual({});
    expect(await balanceOf(a1)).toBe(before);
    expect((await counted(a1, duel)).answer.win_bonus).toEqual({ amount: 250, counted: true });
    expect(await balanceOf(a1)).toBe(before + 250);
    expect((await counted(a1, duel)).calls).toEqual(LATER);
  }, 60_000);

  it("keep no receipt and no id for a player erased mid payout, before or after the wallet answered", async () => {
    const { a1, a2, duel } = await ended();
    const erase = (account: Account) => async (real: Real, ...args: unknown[]) => {
      expect((await call("/v1/identity", "DELETE", account)).status).toBe(200);
      return real(...args);
    };
    // Erased after the wallet paid, before the receipt: the board no longer seats them, so nothing is kept.
    await counted(a1, duel, faulty(env, "LEADERBOARD_BOARDS", "duelReceipt", erase(a1)));
    // Erased before the wallet: it refuses, and nothing is kept either.
    await (await call(`/v1/duels/${duel.board}/${duel.duel_id}`, "GET", a2, undefined, ON, {}, faulty(env, "PLAYERS", "creditDuelWin", erase(a2)))).text();
    const text = await row(duel.duel_id);
    for (const account of [a1, a2]) expect(text).not.toContain(account.player_id);
    expect(await receipts(duel.duel_id)).toEqual({});
  }, 60_000);

  it("drop a player's receipt when their account is erased after it was kept", async () => {
    const { a1, b1, duel } = await ended();
    await counted(a1, duel);
    await counted(b1, duel);
    expect(Object.keys(await receipts(duel.duel_id)).sort()).toEqual(["0", "2"]);
    expect((await call("/v1/identity", "DELETE", a1)).status).toBe(200);
    expect(Object.keys(await receipts(duel.duel_id))).toEqual(["2"]);
    expect((await counted(b1, duel)).calls).toEqual(LATER);
  }, 60_000);

  it("keep nothing while Pollen is off, and pay once it is on", async () => {
    const { a1, duel } = await ended();
    const before = await balanceOf(a1);
    const off = await counted(a1, duel, env, NO_POLLEN);
    expect([off.answer.pay, off.answer.win_bonus]).toEqual([undefined, undefined]);
    expect(off.calls).toEqual(LATER);
    expect(await receipts(duel.duel_id)).toEqual({});
    expect((await counted(a1, duel)).calls).toEqual(FIRST_WIN);
    expect(await balanceOf(a1)).toBe(before + 250);
  }, 60_000);

  it("stay safe for older code, which asks the wallet again and gets the same once only line, and for a receipt it does not know", async () => {
    const { a1, b1, duel } = await ended();
    const first = await counted(a1, duel);
    const before = await balanceOf(a1);
    // Older code's read and lobby ask the wallet again whatever the row keeps: the same line answers, nothing more is paid.
    const stored = JSON.parse(await row(duel.duel_id)) as { sides: { pair_key: string }[]; result: { decided_ms: number } };
    const again = await env.PLAYERS.getByName(a1.player_id).creditDuelWin(a1.player_id, { duel_id: duel.duel_id, opponent: stored.sides[1].pair_key, decided_ms: stored.result.decided_ms });
    expect(again).toMatchObject({ ok: true, value: { amount: 250, counted: true } });
    expect(await balanceOf(a1)).toBe(before);
    // A receipt in a shape this code does not know is left alone and the pay asked again, once only.
    await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE duels SET data=json_set(data,'$.receipts.\"0\"',json('{\"v\":99}')) WHERE duel_id=?", duel.duel_id);
    });
    const unknown = await counted(a1, duel);
    expect(unknown.answer.win_bonus).toEqual(first.answer.win_bonus);
    expect(unknown.calls).toEqual(FIRST_WIN);
    expect((await receipts(duel.duel_id))["0"]).toEqual({ v: 99 });
    expect(await balanceOf(a1)).toBe(before);
    // Reads and actions on the board keep the receipts.
    await counted(b1, duel);
    await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/leave`, "POST", b1, { schema_version: 1 }));
    expect(Object.keys(await receipts(duel.duel_id)).sort()).toEqual(["0", "2"]);
  }, 60_000);

});

// Duel energy through the real routes (pollen/energy.ts, duels/energy-charge.ts), ENERGY on.
describe("duel energy on starts and accepts", () => {
  const ENERGY_ON = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "ENERGY"] }) };
  const spends = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) => ledgerLines(ctx.storage, "energy:", 64).length);
  const drain = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) => {
    const { spendEnergy } = await import("../src/pollen/energy");
    for (let n = 0; n < ENERGY_RULES.max; n++) spendEnergy(ctx.storage, "drain-" + n, Date.now());
  });
  const send = (from: Account, to: Account, key: string) => call("/v1/duels/challenge", "POST", from, { schema_version: 1, idempotency_key: key, friend: to.player_id, board: RELAY }, ENERGY_ON);
  it("charges each of the starting pair once, a retry nothing more, and the accepting pair once each", async () => {
    const { a1, a2, b1, b2 } = await pairs();
    const key = crypto.randomUUID();
    const sent = await ok<{ duel: DuelView; energy: { energy: number } }>(send(a1, b1, key));
    expect(sent.energy).toMatchObject({ energy: ENERGY_RULES.max - 1 });
    await ok(send(a1, b1, key));
    expect([await spends(a1), await spends(a2), await spends(b1), await spends(b2)]).toEqual([1, 1, 0, 0]);
    const accepted = await ok<{ duel: DuelView; energy: { energy: number } }>(call(`/v1/duels/${RELAY}/${sent.duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }, ENERGY_ON));
    expect(accepted.energy).toMatchObject({ energy: ENERGY_RULES.max - 1 });
    // Accepting again answers the running duel and charges nothing.
    await ok(call(`/v1/duels/${RELAY}/${sent.duel.duel_id}/accept`, "POST", b2, { schema_version: 1 }, ENERGY_ON));
    expect([await spends(b1), await spends(b2)]).toEqual([1, 1]);
  });
  it("refuses a start whose partner has none before the board is asked, and nobody keeps a spend", async () => {
    const { a1, a2, b1 } = await pairs();
    await drain(a2);
    const key = crypto.randomUUID();
    const refused = await send(a1, b1, key);
    expect([refused.status, await errorCode(refused)]).toEqual([409, "partner_energy_empty"]);
    expect(await spends(a1)).toBe(0);
    expect((await lobby(a1, ENERGY_ON)).duels).toEqual([]);
    // Nothing on the board either: the board is asked only after the charge.
    const { duelsAt } = await import("../src/duels/routes");
    const duelId = (await digest(`after-you duel v1\n${a1.player_id}\n${key}`)).slice(0, 32);
    expect(await duelsAt(Object.assign({ ...env, ...openCostly(env) }, ENERGY_ON) as Env, RELAY).read([duelId], a1.player_id)).toEqual([]);
  });
});
describe("the duel partner's personality", () => {
  const PROFILED = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PROFILES"] }) };
  const read = async (account: Account, said?: string, vars = PROFILED) =>
    ok<{ party: Any }>(call("/v1/duels", "GET", account, undefined, vars, said === undefined ? {} : { "X-AfterYou-Personality": said }));

  it("is carried in the other's lobby once their phone has said it, with no request added", async () => {
    const { a1, a2 } = await pairs();
    expect((await read(a1, "calm")).party).not.toHaveProperty("partner_personality");
    expect((await read(a2, "grumbly")).party).toMatchObject({ partner_personality: "calm" });
    expect((await read(a1)).party).toMatchObject({ partner_personality: "grumbly" });
    // An app that says nothing, or nothing listed, leaves what was there.
    await read(a2, "loud");
    expect((await read(a1)).party).toMatchObject({ partner_personality: "grumbly" });
    await read(a2, "cheery");
    expect((await read(a1)).party).toMatchObject({ partner_personality: "cheery" });
    const calls = async (headers: Record<string, string>) => {
      const meter = countingEnv(Object.assign({ ...env }, PROFILED) as Env);
      expect((await call("/v1/duels", "GET", a1, undefined, PROFILED, headers, meter.env)).status).toBe(200);
      return meter.calls;
    };
    const silent = await calls({});
    expect(silent.length).toBeGreaterThan(1);
    expect(await calls({ "X-AfterYou-Personality": "calm" })).toEqual(silent);
  });

  it("stays out while profiles are off", async () => {
    const { a1, a2 } = await pairs();
    await read(a1, "calm", ON);
    expect((await read(a2, "grumbly", ON)).party).not.toHaveProperty("partner_personality");
  });
});
