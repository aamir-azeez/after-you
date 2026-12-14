import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { configJson, POLLEN_CLIENT, withConfig } from "./config";
import { POLLEN_HEADER } from "../src/pollen/routes";
import { noteFullJourney } from "../src/pollen/wallet";
import { digest, fail, ok, randomToken } from "../src/protocol";

import { MAX_FRIENDS } from "../src/friends";
import { balanceOn, note, SAMPLE_RATE, WEIGHT_SLOT, noteEarn, noteLimitHit, notePurchase, noteQueueNone, noteQueueWait, noteRoomDead, noteSpend, noteStageTry, noteTurnGap, type BalanceEnv } from "../src/balance-events";
import { reserveWithinRoomLimit } from "../src/room-limit";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";

// Internal balancing events (balance-events.ts), against a fake Analytics Engine binding. Synthetic ids only.
type Point = { indexes?: string[]; blobs?: string[]; doubles?: number[] };
/** The doubles a point carries: the kind's own values, zero-padded to the weight slot, then its weight. */
const weighted = (values: number[], weight = 1) => [...values, ...Array(WEIGHT_SLOT - values.length).fill(0), weight];
/** The routine kinds are sampled 1 in 10; the layout tests pin them to every event and put the rate back after. */
const unsampled = () => { SAMPLE_RATE.turn_gap = 1; SAMPLE_RATE.stage_try = 1; };
const resample = () => { SAMPLE_RATE.turn_gap = 10; SAMPLE_RATE.stage_try = 10; };
const SECRET = "synthetic-pollen-secret-for-tests-only-0001";
const ON = { features: ["BALANCE_EVENTS"] };
const configured = (features: string[]) => configJson({ features });
function fake(): { points: Point[]; dataset: { writeDataPoint(point: Point): void } } {
  const points: Point[] = [];
  return { points, dataset: { writeDataPoint: point => { points.push(point); } } };
}
const withOn = (dataset: unknown, features = ["BALANCE_EVENTS"]) => ({ CONFIG: configured(features), BALANCE: dataset }) as unknown as BalanceEnv;

describe("the writer", () => {
  beforeEach(unsampled);
  afterEach(resample);
  it("writes nothing while BALANCE_EVENTS is off, the default", () => {
    const { points, dataset } = fake();
    note({ BALANCE: dataset } as unknown as BalanceEnv, "earn", "p-1", true);
    note(withOn(dataset, ["POLLEN_EARN"]), "earn", "p-1", true);
    expect(balanceOn(withOn(dataset, []))).toBe(false);
    expect(points).toEqual([]);
  });

  it("is a no-op without the binding, and never throws when the binding does", () => {
    expect(() => note({ CONFIG: configured(["BALANCE_EVENTS"]) }, "earn", "p-1", true)).not.toThrow();
    const broken = { writeDataPoint: () => { throw new Error("dataset down"); } };
    expect(() => note(withOn(broken), "earn", "p-1", true)).not.toThrow();
    expect(() => note(withOn(broken), "earn", "p-1", () => { throw new Error("storage down"); })).not.toThrow();
    expect(() => note(withOn({ writeDataPoint: 7 }), "earn", "p-1", () => Promise.reject(new Error("rpc down")))).not.toThrow();
  });

  it("cuts every point to the dataset's field limits and writes exactly one point per call", () => {
    const { points, dataset } = fake();
    note(withOn(dataset), "earn", "p-1", true, Array.from({ length: 40 }, () => "x".repeat(5000)), [...Array.from({ length: 30 }, () => 1), NaN]);
    expect(points).toHaveLength(1);
    expect(points[0]!.blobs).toHaveLength(20);
    expect(points[0]!.blobs!.every(blob => blob.length <= 128)).toBe(true);
    expect(points[0]!.doubles).toHaveLength(20);
    note(withOn(dataset), "earn", "p-1", true, [], [Infinity, NaN]);
    expect(points[1]!.doubles).toEqual(weighted([0, 0]));
  });

  it("indexes by a salted hash, never the id, and tags each point paid or free", () => {
    const { points, dataset } = fake(), vars = { ...withOn(dataset), POLLEN_SECRET: SECRET } as BalanceEnv;
    noteEarn(vars, "synthetic-player-1", true, "pollen", "turn", 30);
    noteEarn(vars, "synthetic-player-1", false, "fruits", "clear", 2);
    noteEarn({ ...vars, POLLEN_SECRET: "another-synthetic-secret-for-tests-0002-x" }, "synthetic-player-1", false, "pollen", "turn", 1);
    expect(points[0]).toEqual({ indexes: [points[0].indexes![0]], blobs: ["earn", "paid", "pollen", "turn"], doubles: weighted([30]) });
    expect(points[1].blobs).toEqual(["earn", "free", "fruits", "clear"]);
    expect(points[0].indexes![0]).toMatch(/^[0-9a-f]{32}$/);
    expect(points[1].indexes).toEqual(points[0].indexes);
    expect(points[2].indexes).not.toEqual(points[0].indexes);
    expect(JSON.stringify(points)).not.toContain("synthetic-player-1");
  });

  it("waits for a paid tag that is still being worked out, off the caller", async () => {
    const { points, dataset } = fake();
    note(withOn(dataset), "limit_hit", "p-2", () => Promise.resolve(true), ["open_games"]);
    expect(points).toEqual([]);
    await Promise.resolve(); await Promise.resolve();
    expect(points.map(point => point.blobs)).toEqual([["limit_hit", "paid", "open_games"]]);
    note(withOn(dataset), "limit_hit", "p-2", () => Promise.reject(new Error("rpc down")), ["open_games"]);
    await Promise.resolve(); await Promise.resolve();
    expect(points[1].blobs).toEqual(["limit_hit", "free", "open_games"]);
  });

  it("lays out every kind, the queue stubs included", () => {
    const { points, dataset } = fake(), vars = withOn(dataset);
    noteSpend(vars, "p-3", false, "pollen", "item", "daisy", 1000);
    notePurchase(vars, "p-3", "pollen_small", "pollen", 499, 600);
    noteLimitHit(vars, "p-3", false, "duel_queue");
    noteLimitHit(vars, "p-3", true, "friend_queue");
    noteLimitHit(vars, "p-3", true, "friends");
    noteTurnGap(vars, "p-3", true, "first-steps", 90_000);
    noteRoomDead(vars, "p-3", false, "first-steps", 2, 5);
    noteStageTry(vars, "p-3", false, "first-steps", "s2", 3, false);
    noteQueueWait(vars, "p-3", false, "duels", 12_000);
    noteQueueNone(vars, "p-3", true, "friends", 600_000);
    expect(points.map(({ blobs, doubles }) => [blobs, doubles])).toEqual([
      [["spend", "free", "pollen", "item", "daisy"], weighted([1000])],
      [["purchase", "paid", "pollen_small", "pollen"], weighted([499, 600])],
      [["limit_hit", "free", "duel_queue"], weighted([])], [["limit_hit", "paid", "friend_queue"], weighted([])], [["limit_hit", "paid", "friends"], weighted([])],
      [["turn_gap", "paid", "first-steps"], weighted([90_000])],
      [["room_dead", "free", "first-steps"], weighted([2, 5])],
      [["stage_try", "free", "first-steps", "s2"], weighted([3, 0])],
      [["queue_wait", "free", "duels"], weighted([12_000])],
      [["queue_none", "paid", "friends"], weighted([600_000])]
    ]);
  });

});

describe("sampling", () => {
  it("writes every rate-1 kind each time, and a rate-10 kind about a tenth of a fixed set of keys, each point weighted", () => {
    const { points, dataset } = fake();
    const vars = withOn(dataset);
    expect(SAMPLE_RATE.turn_gap).toBe(10);
    expect(SAMPLE_RATE.stage_try).toBe(10);
    expect(SAMPLE_RATE.limit_hit ?? 1).toBe(1);
    for (let i = 0; i < 40; i++) noteEarn(vars, "s-" + i, false, "pollen", "turn", 5);
    expect(points).toHaveLength(40);
    expect(points.every(point => point.doubles?.length === WEIGHT_SLOT + 1 && point.doubles[WEIGHT_SLOT] === 1)).toBe(true);
    const before = points.length;
    for (let i = 0; i < 1000; i++) note(vars, "stage_try", "t-" + i, false, ["level-a", "stage-1"], [1, 0]);
    const written = points.slice(before);
    expect(written.length).toBeGreaterThan(60);
    expect(written.length).toBeLessThan(140);
    expect(written.every(point => point.doubles?.[WEIGHT_SLOT] === 10)).toBe(true);
    // A retry of the same call makes the same choice: one key is all in or all out.
    const retry = points.length;
    for (let i = 0; i < 3; i++) note(vars, "stage_try", "t-7", false, ["level-a", "stage-1"], [1, 0]);
    expect([0, 3]).toContain(points.length - retry);
  });
});

describe("the open games cap", () => {
  it("notes a refusal that stands once, with the paid tag asked of the player, and nothing for a retry that passes", async () => {
    const { points, dataset } = fake();
    const asked: string[] = [];
    const vars = { ...withOn(dataset), PLAYERS: { getByName: (id: string) => ({ balancePaid: async () => { asked.push(id); return true; } }) } } as unknown as Env;
    const refuse = async () => fail(409, "room_limit_reached");
    const held: Promise<unknown>[] = [];
    expect((await reserveWithinRoomLimit(vars, "p-4", refuse, async () => [], work => held.push(work))).ok).toBe(false);
    // The paid-tag read is held by waitUntil, so it finishes after the response and before the isolate can drop it.
    expect(held).toHaveLength(1);
    await Promise.all(held);
    expect(points.map(point => point.blobs)).toEqual([["limit_hit", "paid", "open_games"]]);
    let calls = 0;
    const passed: Promise<unknown>[] = [];
    expect((await reserveWithinRoomLimit(vars, "p-4", async () => (calls++ === 0 ? fail(409, "room_limit_reached") : ok({})), async () => ["room-1"], work => passed.push(work))).ok).toBe(true);
    expect(passed).toHaveLength(0);
    expect(points).toHaveLength(1);
    expect(asked).toEqual(["p-4"]);
  });
});

// Through the real Player object: the flag and the binding sit on the shared env the Durable Object reads.
type Account = { player_id: string; device_token: string; recovery_code: string };
const ASK = { [POLLEN_HEADER]: "1", ...POLLEN_CLIENT };
const DAY = 86_400_000, RETRY = crypto.randomUUID();
const shared = env as unknown as Record<string, unknown>;
let address = 0, recorded: ReturnType<typeof fake>;
const base = () => { const { CONFIG: _config, ...rest } = shared; return rest; };
async function call(path: string, method: string, account?: Account, body?: unknown): Promise<Response> {
  return worker.fetch(new Request("https://balance.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.93." + (++address % 250), ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...ASK },
    body: body === undefined ? undefined : JSON.stringify(body) }),
  withConfig({ ...base(), features: ["POLLEN_EARN", "POLLEN_WARDROBE", "POLLEN_SHOP", "BALANCE_EVENTS"], POLLEN_SECRET: SECRET, DISPLAY_NAMES_ENABLED: "true" }) as unknown as Env);
}
async function create(): Promise<Account> { const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201); return made.json<Account>(); }
async function fund(account: Account, balance: number, paid = false): Promise<void> {
  await runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => {
    noteFullJourney(state.storage, Date.now() + DAY, Date.now());
    if (!paid) noteFullJourney(state.storage, 0, Date.now());
    state.storage.sql.exec("UPDATE pollen_wallet SET data=json_set(data,'$.balance',?,'$.earned',?) WHERE id=1", balance, balance);
  });
}
const buy = (account: Account, id: string, cost: number, key = crypto.randomUUID()) => call("/v1/pollen/spend", "POST", account, { schema_version: 1, idempotency_key: key, kind: "item", id, expected_cost: cost });

describe("through the Player object", () => {
  beforeEach(() => { recorded = fake(); shared.POLLEN_SECRET = SECRET; shared.CONFIG = configJson(ON); shared.BALANCE = recorded.dataset; });
  afterEach(async () => { delete shared.POLLEN_SECRET; delete shared.CONFIG; delete shared.BALANCE; await reset(); });

  it("notes one spend per purchase, free for a player who never paid and paid for Full Journey, and none for a retried key", async () => {
    const free = await create(), paid = await create();
    await fund(free, 5000); await fund(paid, 5000, true);
    expect((await buy(free, "daisy", 1000, RETRY)).status).toBe(200);
    expect((await buy(free, "daisy", 1000, RETRY)).status).toBe(200);
    expect((await buy(paid, "daisy", 1000)).status).toBe(200);
    const spends = recorded.points.filter(point => point.blobs?.[0] === "spend");
    expect(spends.map(point => [point.blobs, point.doubles])).toEqual([[["spend", "free", "pollen", "item", "daisy"], weighted([1000])], [["spend", "paid", "pollen", "item", "daisy"], weighted([1000])]]);
    expect(JSON.stringify(recorded.points)).not.toContain(free.player_id);
  });

  it("writes nothing while the flag is off, and a purchase still goes through with a broken binding", async () => {
    const player = await create(); await fund(player, 5000);
    shared.CONFIG = configJson({ features: [] });
    expect((await buy(player, "daisy", 1000)).status).toBe(200);
    expect(recorded.points).toEqual([]);
    shared.CONFIG = configJson(ON);
    shared.BALANCE = { writeDataPoint: () => { throw new Error("dataset down"); } };
    expect((await buy(player, "lantern", 50000)).status).toBe(402);
    await fund(player, 5000);
    expect((await buy(player, "tide", 20000)).status).not.toBe(500);
  });

  it("tags a player paid for Full Journey running now, and free without it", async () => {
    const free = await create(), fj = await create();
    await fund(fj, 0, true);
    const stubs = [free, fj].map(account => env.PLAYERS.getByName(account.player_id));
    expect([await stubs[0].balancePaid(), await stubs[1].balancePaid()]).toEqual([false, true]);
  });

  it("notes a full friend list as a friends limit hit", async () => {
    const a = await create(), hash = await digest(a.device_token), stub = env.PLAYERS.getByName(a.player_id);
    for (let i = 0; i < MAX_FRIENDS; i++) { const made = await stub.friendPropose(a.player_id, hash, randomToken(16), randomToken(16)); expect(made, JSON.stringify(made)).toMatchObject({ ok: true }); }
    expect(recorded.points).toEqual([]);
    expect(await stub.friendPropose(a.player_id, hash, randomToken(16), randomToken(16))).toMatchObject({ ok: false, code: "friend_list_full" });
    expect(recorded.points.map(point => point.blobs)).toEqual([["limit_hit", "free", "friends"]]);
  });
});

// Through a real room: the Room object writes the turn, reply-time, retry and closed-room points once its commit has gone through.
const [{ a: firstA, b: firstB, checkpoint: middle }] = RELAY_STAGES;
async function roomCall(path: string, method: string, account: Account, body?: unknown): Promise<Response> {
  return worker.fetch(new Request("https://balance.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.94." + (++address % 250), "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...base() }) as unknown as Env);
}
const turn = (room: RoomSnapshotV2, recording: unknown, tries?: number, checkpoint?: unknown) =>
  ({ base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording, ...(tries === undefined ? {} : { tries }), ...(checkpoint === undefined ? {} : { checkpoint }) });

describe("through a room", () => {
  beforeEach(unsampled);
  afterEach(resample);
  beforeEach(() => { recorded = fake(); shared.CONFIG = configJson(ON); shared.BALANCE = recorded.dataset; });
  afterEach(async () => { delete shared.CONFIG; delete shared.BALANCE; await reset(); });

  it("notes a stage's tries and the partner's reply time, then a room closed in play as dead and given up, each once", async () => {
    const host = await create(), guest = await create();
    const made = await roomCall("/v2/rooms", "POST", host, { idempotency_key: crypto.randomUUID(), ...RELAY_KEY });
    const join = await roomCall("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS });
    let room = await join.json<RoomSnapshotV2>();
    const play = async (account: Account, recording: unknown, tries?: number, checkpoint?: unknown) => {
      const sent = turn(room, recording, tries, checkpoint), response = await roomCall(`/v2/rooms/${room.room_id}/turns`, "POST", account, sent);
      expect(response.status).toBe(200); room = (await response.json<MutationV2>()).room;
      return sent;
    };
    const kinds = () => recorded.points.map(point => point.blobs!.slice(0, 2).join(":"));
    const sent = await play(host, firstA, 3);
    expect(recorded.points.filter(point => point.blobs![0] === "stage_try")).toHaveLength(1);
    expect(recorded.points.find(point => point.blobs![0] === "stage_try")).toMatchObject({ blobs: ["stage_try", "free", RELAY_KEY.level_id, expect.any(String)], doubles: weighted([3, 0]) });
    // The host's first turn answers the guest's join, the room's first sign of the partner.
    expect(kinds().filter(kind => kind === "turn_gap:free")).toHaveLength(1);
    await play(guest, firstB, undefined, middle);
    const gap = recorded.points.filter(point => point.blobs![0] === "turn_gap");
    expect(gap).toHaveLength(2);
    for (const point of gap) expect(point.doubles![0]).toBeGreaterThanOrEqual(0);
    // The same turn sent again is answered from its receipt and writes nothing new.
    const before = recorded.points.length;
    expect((await roomCall(`/v2/rooms/${room.room_id}/turns`, "POST", host, sent)).status).toBeLessThan(500);
    expect(recorded.points).toHaveLength(before);
    const closed = await roomCall(`/v2/rooms/${room.room_id}`, "DELETE", host);
    expect(closed.status).toBe(200);
    const dead = recorded.points.filter(point => point.blobs![0] === "room_dead");
    expect(dead).toHaveLength(1);
    expect(dead[0]).toMatchObject({ blobs: ["room_dead", "free", RELAY_KEY.level_id], doubles: weighted([1, 0]).map((value, index) => (index === 1 ? expect.any(Number) : value)) });
    expect(recorded.points.filter(point => point.blobs![0] === "stage_try").at(-1)).toMatchObject({ doubles: weighted([0, 1]) });
  });
});
