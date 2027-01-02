import { env } from "cloudflare:workers";
import { evictDurableObject, reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { CHAPTERS, paid, replaced } from "../src/v2/chapters";
import { JOIN_VERSIONS, RELAY_FLAG, RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import { boardKey, boardKeys } from "../src/leaderboards/boards";
import { deriveJobToken } from "../src/leaderboards/job-token";
import { roomMasks } from "../src/v2/public-room";
import { MAX_MEMBER_DUELS } from "../src/duels/rules";
import { forgetViews } from "../src/leaderboards/view-cache";
import { ENERGY_RULES, energyView } from "../src/pollen/energy";

/** A free player's full meter (pollen/energy.ts), the one pool every public queue spends from. */
const TOP = ENERGY_RULES.max;
import { purse, setPurse } from "../src/pollen/currency";
import { noteFullJourney } from "../src/pollen/wallet";
import { LIVE_PATH } from "../src/live";
import { PUBLIC_DUELS_HEADER } from "../src/public-policy";
import { BONKS, bonkRules } from "../src/v2/chapter-types";
import { BONK_APP_VERSION, matchedRules } from "../src/v2/matched-rules";
import { QUEUE_RULES, queueName, type QueueMode } from "../src/queue/rules";
import { PUBLIC_MATCH_RULES } from "../src/public-match-rules";
import { sideAnswered, sweepQueues } from "../src/queue/routes";
import { SpendKept, onceMore } from "../src/duels/energy-charge";
import { MatchQueue, type QueueEntry, type QueueMatch } from "../src/queue/match-queue";
import type { Duel, Side } from "../src/duels/model";
import { POLLEN_CLIENT, configJson } from "./config";
import { countAllRequests, countingEnv, meterAllRows } from "./meter";

// The match queue end to end through the Worker (queue/match-queue.ts, queue/routes.ts): the per-mode limit, a join's
// sprout and its refunds, retries and taps in any order, parties, priority, pauses at a cap, the 2-day window and the
// live hint. Synthetic identities only.
type Account = { player_id: string; device_token: string };
type Any = Record<string, unknown>;
type Shown = { entry_id: string; state: string; refunded: boolean; levels: string[]; party: boolean; members: string[]; shortest_wait_s: number;
  match?: { match_id: string; level: string; board: string; room_id: string; duel_id: string; members: string[]; expires_in_ms: number } };
type Reply = { schema_version: 1; entries: Shown[]; limit: number; entry_id?: string; refunded?: boolean; energy?: { energy: number; max: number } };
const SECRET = "synthetic-pollen-secret-for-tests-only-0007";
const DAY = 86_400_000;
const RELAY = "relay-isles@3";
const relayBoard = () => boardKey(CHAPTERS.find(row => `${row.adapter.key.level_id}@${row.adapter.key.level_version}` === RELAY)!.adapter.key);
const FREE = CHAPTERS.filter(row => !paid(row.adapter)).map(row => `${row.adapter.key.level_id}@${row.adapter.key.level_version}`);
const PAID = CHAPTERS.filter(row => paid(row.adapter)).map(row => `${row.adapter.key.level_id}@${row.adapter.key.level_version}`);
const CHAPTER_FLAGS = CHAPTERS.flatMap(row => row.flag ? [row.flag] : []);
const BASE = ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", RELAY_FLAG, ...CHAPTER_FLAGS];
const UNLIMITED = { limit: async () => ({ success: true }) };
const vars = (features: string[]) => ({ CONFIG: configJson({ features: [...new Set(features)] }), POLLEN_SECRET: SECRET, TESTER_CODE_LIMITER: UNLIMITED });
const ON = vars([...BASE, "ENERGY", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS"]);
const FREE_ENERGY = vars([...BASE, "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS"]);
const OFF = vars([...BASE, "ENERGY"]);
const LIVE = vars([...BASE, "ENERGY", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS", "LIVE_CONNECTION_ENABLED"]);
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, config: Record<string, unknown> = ON, headers: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://queue.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env }, config) as Env);
}
async function ok<T = Reply>(response: Promise<Response>, status = 200): Promise<T> {
  const answer = await response, text = await answer.text();
  expect(answer.status, text).toBe(status);
  return JSON.parse(text) as T;
}
const codeOf = async (response: Promise<Response>) => { const answer = await response; return `${answer.status} ${((await answer.json<{ error?: { code: string } }>()).error?.code ?? "ok")}`; };
async function create(): Promise<Account> { return ok<Account>(call("/v1/identity", "POST", undefined, {}), 201); }
async function acceptRules(account: Account): Promise<void> {
  const knows = { [PUBLIC_DUELS_HEADER]: "1" };
  const { terms_version } = await ok<{ terms_version: string }>(call("/v1/safety/terms", "GET", account, undefined, ON, knows));
  await ok(call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, ON, knows));
}
async function player(): Promise<Account> { const account = await create(); await acceptRules(account); return account; }
async function partner(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
  await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
  await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
}
const join = (account: Account, mode: QueueMode, levels: string[] = [RELAY], key: string = crypto.randomUUID(), config: Record<string, unknown> = ON) =>
  call(`/v1/queue/${mode}`, "POST", account, { schema_version: 1, idempotency_key: key, levels }, config);
const me = (account: Account, mode: QueueMode, config: Record<string, unknown> = ON) => call(`/v1/queue/${mode}/me`, "GET", account, undefined, config);
const leave = (account: Account, mode: QueueMode, entryId: string, config: Record<string, unknown> = ON) => call(`/v1/queue/${mode}/${entryId}`, "DELETE", account, undefined, config);
const energyOf = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => energyView(state.storage, Date.now()).energy);
/** The meter full again with the join's spend still on the books, as when it refilled by itself while the player waited. */
const refill = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => { setPurse(state.storage, "energy", { balance: 0, earned: purse(state.storage, "energy").earned }); });
const fullJourney = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => { noteFullJourney(state.storage, Date.now() + 30 * DAY, Date.now()); });
const inQueue = <T>(mode: QueueMode, work: (queue: MatchQueue) => T | Promise<T>) => runInDurableObject(env.MATCH_QUEUE.getByName(queueName(mode)), async (instance: MatchQueue) => work(instance));
const storedEntry = (mode: QueueMode, entryId: string) => runInDurableObject(env.MATCH_QUEUE.getByName(queueName(mode)), async (_, state) =>
  JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM queue_entries WHERE entry_id=?", entryId).one().data) as QueueEntry);
const sweep = (at: number, config: Record<string, unknown> = ON) => sweepQueues(Object.assign({ ...env }, config) as Env, at);
/** Rows written by just these objects while `work` runs (a global meter would also count other files running beside this one). */
async function rowsWrittenBy(stubs: DurableObjectStub<Rpc.DurableObjectBranded>[], work: () => Promise<unknown>): Promise<number> {
  const cursors: { rowsWritten: number }[] = [], spies: { mockRestore(): void }[] = [];
  for (const stub of stubs) await runInDurableObject(stub, (_, state) => {
    const original = state.storage.sql.exec.bind(state.storage.sql);
    spies.push(vi.spyOn(state.storage.sql, "exec").mockImplementation(((query: string, ...bindings: SqlStorageValue[]) => { const cursor = original(query, ...bindings); cursors.push(cursor); return cursor; }) as SqlStorage["exec"]));
  });
  try { await work(); return cursors.reduce((sum, cursor) => sum + cursor.rowsWritten, 0); } finally { for (const spy of spies) spy.mockRestore(); }
}
const links = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) =>
  state.storage.sql.exec<{ room_id: string }>("SELECT room_id FROM rooms").toArray().map(row => row.room_id));

type Inner = { matches: Map<string, QueueMatch>; entries: Map<string, QueueEntry>; putMatch(match: QueueMatch): void; change(entry: QueueEntry, update: Partial<QueueEntry>): void };
/** As if the claim's finish never landed: the match is proposed again with its tries used up and its lease gone, though its game was made. */
const rewind = (queue: MatchQueue, matchId: string) => {
  const inner = queue as unknown as Inner, match = inner.matches.get(matchId)!;
  inner.putMatch({ ...match, state: "proposed", tries: QUEUE_RULES.tries, lease_until: 0 });
  for (const id of match.entries) inner.change(inner.entries.get(id)!, { state: "proposed", matched_at: null, charged: true });
};
const PAID_BOARD = boardKey(CHAPTERS.find(row => paid(row.adapter))!.adapter.key);
const OPERATOR = "o".repeat(43);
const NO_LEADERBOARDS = { ...vars(["POLLEN_EARN", "ENERGY"]), SAFETY_OPERATOR_TOKEN: OPERATOR };
const avoidRows = () => runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (_, state) => state.storage.sql.exec<{ until_ms: number }>("SELECT until_ms FROM queue_avoid").toArray().map(row => row.until_ms));

const shared = env as unknown as Record<string, unknown>;
beforeEach(async () => { shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); });
afterEach(async () => { delete shared.POLLEN_SECRET; await reset(); });

describe("the match queue", () => {
  it("is absent while its flag is off, and the capability names only the modes that are on", async () => {
    const a = await player();
    expect(await codeOf(join(a, "duel", [RELAY], undefined, OFF))).toBe("404 not_found");
    expect(await codeOf(me(a, "friend", OFF))).toBe("404 not_found");
    const caps = (config: Record<string, unknown>, header = "1") => ok<Any>(call("/v2/capabilities", "GET", a, undefined, config, { "X-AfterYou-Queue": header }));
    const off = await caps(OFF);
    expect(off).not.toHaveProperty("queue_duels");
    expect(off).not.toHaveProperty("queue_friends");
    expect(await caps(ON)).toMatchObject({ queue_duels: 1, queue_friends: 1 });
    expect(await caps(vars([...BASE, "MATCH_QUEUE_FRIENDS"]))).not.toHaveProperty("queue_duels");
    expect(await caps(ON, "0")).not.toHaveProperty("queue_friends");
  });

  it("refuses bad joins: unknown or repeated levels, a paid level without Full Journey, a bad key", async () => {
    const a = await player();
    expect(await codeOf(join(a, "friend", ["nowhere@1"]))).toBe("422 unknown_queue_level");
    expect(await codeOf(join(a, "friend", [RELAY, RELAY]))).toBe("400 invalid_queue_request");
    expect(await codeOf(join(a, "friend", []))).toBe("400 invalid_queue_request");
    expect(await codeOf(join(a, "friend", [RELAY], "short"))).toBe("400 invalid_queue_request");
    expect(await codeOf(call("/v1/queue/friend", "POST", a, { schema_version: 1, idempotency_key: crypto.randomUUID(), levels: [RELAY], extra: 1 }))).toBe("400 invalid_queue_request");
    expect(PAID.length).toBeGreaterThan(0);
    expect(await codeOf(join(a, "friend", [PAID[0]]))).toBe("403 full_journey_required");
    expect(await energyOf(a)).toBe(TOP);
    await fullJourney(a);
    expect((await ok(join(a, "friend", [PAID[0]]))).entries).toHaveLength(1);
  });

  it("holds 5 queues a player per mode, all levels of one join counting as one, never shared across modes", async () => {
    const a = await player();
    expect(FREE.length).toBeGreaterThanOrEqual(3);
    const [x, y, z] = FREE;
    for (const levels of [[x], [y], [z], [x, y], FREE]) await ok(join(a, "duel", levels, undefined, FREE_ENERGY));
    expect(await codeOf(join(a, "duel", [y, z], undefined, FREE_ENERGY))).toBe("409 queue_limit_reached");
    const listed = await ok(me(a, "duel", FREE_ENERGY));
    expect(listed.limit).toBe(QUEUE_RULES.limit);
    expect(listed.entries.map(entry => entry.state)).toEqual(["waiting", "waiting", "waiting", "waiting", "waiting"]);
    expect(listed.entries.find(entry => entry.levels.length === FREE.length)?.levels).toEqual(FREE);
    // The friend queue has its own 5.
    for (const levels of [[x], [y], [z], [x, y], [y, z]]) await ok(join(a, "friend", levels, undefined, FREE_ENERGY));
    expect(await codeOf(join(a, "friend", [x, z], undefined, FREE_ENERGY))).toBe("409 queue_limit_reached");
    expect((await ok(me(a, "duel", FREE_ENERGY))).entries).toHaveLength(5);
    // A leave makes room again.
    await ok(leave(a, "duel", listed.entries[0].entry_id, FREE_ENERGY));
    await ok(join(a, "duel", [y, z], undefined, FREE_ENERGY));
  });

  it("spends one Energy pool for both kinds of public queue, 7 for a free player and 10 with Full Journey", async () => {
    expect([ENERGY_RULES.max, ENERGY_RULES.full_journey_max]).toEqual([7, 10]);
    const [free, fj] = [await player(), await player()];
    await fullJourney(fj);
    for (const [account, top] of [[free, 7], [fj, 10]] as [Account, number][]) {
      // Alternate the two kinds: the duel queue and the friend queue take from the same meter.
      // A different level set each time (a repeat of one merges), within each mode's own 5.
      const sets = Array.from({ length: 7 }, (_, bits) => FREE.slice(0, 3).filter((_level, index) => (bits + 1) >> index & 1));
      for (let n = 0; n < top; n++) await ok(join(account, n % 2 ? "friend" : "duel", sets[n >> 1]));
      expect(await energyOf(account)).toBe(0);
      expect(await codeOf(join(account, "friend", [FREE[2]]))).toBe("409 energy_empty");
      expect(await codeOf(join(account, "duel", [FREE[1]]))).toBe("409 energy_empty");
    }
  });

  it("queues a party as one entry that counts against both and charges both", async () => {
    const [a, b] = [await player(), await player()];
    await partner(a, b);
    const joined = await ok(join(a, "duel"));
    expect(joined.entries).toEqual([expect.objectContaining({ party: true, members: [a.player_id, b.player_id], state: "waiting" })]);
    expect([await energyOf(a), await energyOf(b)]).toEqual([TOP - 1, TOP - 1]);
    expect((await ok(me(b, "duel"))).entries.map(entry => entry.entry_id)).toEqual([joined.entry_id]);
    for (const level of FREE.slice(1, 5)) await ok(join(a, "duel", [level], undefined, FREE_ENERGY));
    expect(await codeOf(join(b, "duel", [FREE[1], FREE[2]], undefined, FREE_ENERGY))).toBe("409 queue_limit_reached");
    // A leave by either gives both their sprout back.
    const left = await ok(leave(b, "duel", joined.entry_id!));
    expect(left.refunded).toBe(true);
    expect([await energyOf(a), await energyOf(b)]).toEqual([TOP, TOP]);
  });

  it("takes retries and taps in any order without paying twice or queueing again", async () => {
    const a = await player(), key = crypto.randomUUID();
    const first = await ok(join(a, "friend", [RELAY], key));
    const again = await ok(join(a, "friend", [RELAY], key));
    expect(again.entry_id).toBe(first.entry_id);
    expect(await energyOf(a)).toBe(TOP - 1);
    // The same levels under a new key are the same queue, paid once.
    expect((await ok(join(a, "friend", [RELAY]))).entry_id).toBe(first.entry_id);
    expect(await energyOf(a)).toBe(TOP - 1);
    expect((await ok(me(a, "friend"))).entries).toHaveLength(1);
    // A leave of an entry nobody has: 404, which the app takes as left.
    expect(await codeOf(leave(a, "friend", "f".repeat(32)))).toBe("404 queue_entry_not_found");
    const left = await ok(leave(a, "friend", first.entry_id!));
    expect([left.refunded, left.entries.length, left.energy?.energy]).toEqual([true, 0, TOP]);
    // A second leave and a late retry of the join change nothing.
    expect((await ok(leave(a, "friend", first.entry_id!))).refunded).toBe(false);
    const late = await ok(join(a, "friend", [RELAY], key));
    expect(late.entries).toEqual([]);
    expect(await energyOf(a)).toBe(TOP);
  });

  it("gives the sprout back on a leave and on an expiry, never past the top (7, or 10 with Full Journey)", async () => {
    const [p5, p7] = [await player(), await player()];
    await fullJourney(p7);
    for (const [account, top] of [[p5, ENERGY_RULES.max], [p7, ENERGY_RULES.full_journey_max]] as [Account, number][]) {
      const held = await ok(join(account, "friend"));
      expect(await energyOf(account)).toBe(top - 1);
      await refill(account);
      expect((await ok(leave(account, "friend", held.entry_id!))).refunded).toBe(true);
      expect(await energyOf(account), "leave").toBe(top);
      const waiting = await ok(join(account, "friend", [FREE.find(level => level !== RELAY)!]));
      await refill(account);
      await sweep(Date.now() + QUEUE_RULES.waiting_ms + 1000);
      expect(await energyOf(account), "expiry").toBe(top);
      const shown = (await ok(me(account, "friend"))).entries;
      expect(shown).toEqual([expect.objectContaining({ entry_id: waiting.entry_id, state: "expired", refunded: true })]);
    }
    // An expiry with the meter below the top gives exactly one back.
    const c = await player();
    await ok(join(c, "friend"));
    expect(await energyOf(c)).toBe(TOP - 1);
    await sweep(Date.now() + QUEUE_RULES.waiting_ms + 1000);
    expect(await energyOf(c)).toBe(TOP);
    await sweep(Date.now() + QUEUE_RULES.waiting_ms + 2000);
    expect(await energyOf(c)).toBe(TOP);
  });

  it("makes a friend room for two strangers, masked, with the newest join hosting (so first to play), and keeps the sprouts", async () => {
    const [a, b] = [await player(), await player()];
    await ok(join(a, "friend"));
    const made = await ok(join(b, "friend"));
    const mine = made.entries[0];
    expect(mine.state).toBe("matched");
    expect(mine.match).toMatchObject({ level: RELAY, duel_id: "", expires_in_ms: expect.any(Number) });
    expect(mine.match!.room_id).toMatch(/^[A-Za-z0-9_-]{22}$/);
    // Neither phone sees the other's id: the partner is the room's stand-in.
    expect(mine.match!.members[0]).toBe(b.player_id);
    expect(mine.match!.members).not.toContain(a.player_id);
    const theirs = (await ok(me(a, "friend"))).entries[0];
    expect(theirs.match!.room_id).toBe(mine.match!.room_id);
    expect(theirs.match!.members).not.toContain(b.player_id);
    expect(await links(a)).toContain(mine.match!.room_id);
    expect(await links(b)).toContain(mine.match!.room_id);
    const room = await runInDurableObject(env.ROOMS_V2.getByName(mine.match!.room_id), async (instance: { queuePlayed(): { host_id: string; guest_id: string | null } | null }) => instance.queuePlayed());
    // b's queue tap made the match, so b is online now and hosts: pip p0 plays the first stage.
    expect(room).toMatchObject({ host_id: b.player_id, guest_id: a.player_id, host: false, guest: false });
    expect([await energyOf(a), await energyOf(b)]).toEqual([TOP - 1, TOP - 1]);
    // A matched entry's leave only hides it; nothing comes back.
    expect((await ok(leave(a, "friend", theirs.entry_id))).refunded).toBe(false);
    expect((await ok(me(a, "friend"))).entries).toEqual([]);
    expect(await energyOf(a)).toBe(TOP - 1);
  });

  it("makes a room both phones' new abilities work in from the host's first read", async () => {
    const config = vars([...BASE, "ENERGY", "MATCH_QUEUE_FRIENDS", "POLLEN_WARDROBE", "POLLEN_SHOP", "ABILITIES_ENABLED", "BACK_ITEMS"]), reads = { "X-AfterYou-Ability-Set": "2" };
    const enter = (account: Account, headers: Record<string, string>) => ok(call("/v1/queue/friend", "POST", account, { schema_version: 1, idempotency_key: crypto.randomUUID(), levels: [RELAY] }, config, headers));
    // Both apps read them, only the host's, only the guest's: just the first pair's room takes them.
    for (const [guestReads, hostReads] of [[true, true], [false, true], [true, false]]) {
      const [a, b] = [await player(), await player()];
      await enter(a, guestReads ? reads : {});
      const room = (await enter(b, hostReads ? reads : {})).entries[0].match!.room_id;
      const first = await ok<Any>(call(`/v2/rooms/${room}`, "GET", b, undefined, config, reads));
      expect(first.ability_set, `${guestReads} ${hostReads}`).toBe(guestReads && hostReads ? 2 : undefined);
    }
  });

  it("makes a friend room on every level, so no level's join rule ever turns the queue's own guest away", async () => {
    const [a, b] = [await player(), await player()];
    for (const account of [a, b]) await fullJourney(account);
    for (const level of [...FREE, ...PAID]) {
      await ok(join(a, "friend", [level], undefined, FREE_ENERGY));
      const made = (await ok(join(b, "friend", [level], undefined, FREE_ENERGY))).entries.find(entry => entry.match?.level === level);
      expect(made?.state, level).toBe("matched");
      for (const account of [a, b]) for (const entry of (await ok(me(account, "friend", FREE_ENERGY))).entries) await ok(leave(account, "friend", entry.entry_id, FREE_ENERGY));
    }
  });

  describe("the rules of the rooms it makes", () => {
    /** The usual CONFIG with `minimum` as the oldest app each channel lets play online, energy left out. */
    const from = (minimum: Record<string, string>) => ({ ...FREE_ENERGY, CONFIG: configJson({ features: [...new Set([...BASE, "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS"])], min_client_version: minimum }) });
    const every = (version: string) => from({ play: version, github: version, app_store: version });
    const [before, now] = [every("0.9.0"), every(BONK_APP_VERSION)];
    const roomRules = async (account: Account, room: string) => (await ok<{ simulation_version?: number }>(call(`/v2/rooms/${room}`, "GET", account, undefined, now))).simulation_version;

    it("are the ones where pips bonk only once no channel lets an app before 0.9.1 play online", () => {
      const rules = (config: Record<string, unknown>) => CHAPTERS.map(row => matchedRules(Object.assign({ ...env }, config) as Env, row.adapter));
      const pinned = CHAPTERS.map(() => undefined);
      for (const config of [FREE_ENERGY, before, from({ play: "0.9.1", github: "0.9.1" }), from({ play: "0.9.1", github: "0.9.0", app_store: "0.9.1" })]) expect(rules(config)).toEqual(pinned);
      for (const config of [now, every("1.0.0")]) expect(rules(config)).toEqual(CHAPTERS.map(row => BONKS[row.adapter.simulation_version]));
      expect(rules(now).every(version => version !== undefined && bonkRules(version))).toBe(true);
    });

    it("hold for a friend room on every level, and a claim tried again keeps the ones its first try picked", async () => {
      const [a, b] = [await player(), await player()];
      for (const account of [a, b]) await fullJourney(account);
      const match = async (level: string, config: Record<string, unknown>) => {
        await ok(join(a, "friend", [level], undefined, config));
        const made = (await ok(join(b, "friend", [level], undefined, config))).entries.find(entry => entry.match?.level === level);
        expect(made?.state, level).toBe("matched");
        return made!.match!;
      };
      const clear = async () => { for (const account of [a, b]) for (const entry of (await ok(me(account, "friend", now))).entries) await ok(leave(account, "friend", entry.entry_id, now)); };
      // A replaced level is left to the apps from before its replacement, and those are gone once matches bonk.
      for (const row of CHAPTERS) {
        if (replaced(row.adapter)) {
          const made = await match(boardKey(row.adapter.key), before);
          expect(await roomRules(a, made.room_id), made.level).toBeUndefined();
          await clear();
          continue;
        }
        const made = await match(boardKey(row.adapter.key), now);
        expect(await roomRules(a, made.room_id), made.level).toBe(BONKS[row.adapter.simulation_version]);
        await clear();
      }
      for (const [first, then] of [[before, now], [now, before]]) {
        const made = await match(RELAY, first), rules = await roomRules(a, made.room_id);
        expect(rules).toBe(first === now ? BONKS[20] : undefined);
        // As if the finish of the claim never landed and its lease ran out: the next try makes the same game.
        await inQueue("friend", queue => { const inner = queue as unknown as Inner; rewind(queue, made.match_id); inner.putMatch({ ...inner.matches.get(made.match_id)!, tries: 1 }); });
        expect((await ok(me(a, "friend", then))).entries).toEqual([expect.objectContaining({ state: "matched", match: expect.objectContaining({ room_id: made.room_id }) })]);
        expect(await roomRules(b, made.room_id)).toBe(rules);
        await clear();
      }
    });

    it("are a duel's own, the same for both teams however the minimum moves after it is made", async () => {
      for (const [first, then] of [[before, now], [now, before]]) {
        const team = [await player(), await player(), await player(), await player()];
        for (const account of team.slice(0, 3)) await ok(join(account, "duel", [RELAY], undefined, first));
        const { duel_id, board } = (await ok(join(team[3], "duel", [RELAY], undefined, first))).entries[0].match!;
        const duel = await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, state) =>
          JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", duel_id).one().data) as Duel);
        const rules = first === now ? BONKS[20] : undefined, key = CHAPTERS.find(row => boardKey(row.adapter.key) === RELAY)!.adapter.key;
        expect(duel.simulation_version).toBe(rules);
        const make = (id: string | null, extra: Any = {}) => call("/v2/rooms", "POST", team.find(account => account.player_id === id), { ...key, idempotency_key: crypto.randomUUID(), duel: { duel_id, board }, ...extra }, then);
        const [one, two] = duel.sides.map(side => side!.members[0]);
        // An app never picks a duel's rules.
        if (rules === undefined) expect(await codeOf(make(one, { simulation_version: BONKS[20] }))).toBe("422 unsupported_simulation_version");
        for (const [side, id] of [one, two].entries()) {
          const room = await ok<{ room_id: string; invite_code: string; simulation_version?: number }>(make(id));
          expect(room.simulation_version).toBe(rules);
          const mate = team.find(account => account.player_id === duel.sides[side]!.members[1])!;
          expect((await ok<{ simulation_version?: number }>(call("/v2/rooms/join", "POST", mate, { invite_code: room.invite_code, supported_simulation_versions: JOIN_VERSIONS }, then))).simulation_version).toBe(rules);
        }
      }
    });
  });

  it("announces no match on a level that can no longer be created", async () => {
    const [a, b] = [await player(), await player()];
    await ok(join(a, "friend"));
    await runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (queue: MatchQueue) => {
      queue.enter("friend", { entry_id: "e".repeat(32), players: [b.player_id], levels: [RELAY], boards: [relayBoard()], fj: false, energy_key: "k".repeat(32), charged: false }, Date.now());
    });
    const off = vars([...BASE.filter(flag => flag !== RELAY_FLAG), "ENERGY", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS"]);
    expect((await ok(me(a, "friend", off))).entries[0].state).toBe("waiting");
  });

  it("makes a full duel from a party and two players, the party on one side", async () => {
    const [a, b, c, d] = [await player(), await player(), await player(), await player()];
    await partner(a, b);
    await ok(join(a, "duel"));
    await ok(join(c, "duel"));
    const made = await ok(join(d, "duel"));
    const match = made.entries[0].match!;
    expect(made.entries[0].state).toBe("matched");
    expect(match.duel_id).toMatch(/^[a-f0-9]{32}$/);
    const duel = await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, state) =>
      JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", match.duel_id).one().data) as Duel);
    // d's join completed the match: d's team sits first with d leading, and the party stays together in its own order.
    expect(duel.sides[0]!.members).toEqual([d.player_id, c.player_id]);
    expect(duel.sides[1]!.members).toEqual([a.player_id, b.player_id]);
    expect(duel.starter).toBe(d.player_id);
    expect(duel.public?.full_once).toBe(true);
    expect((await ok(call(`/v1/duels/${RELAY}/${match.duel_id}`, "GET", c))).schema_version).toBe(1);
    for (const account of [a, b, c, d]) expect(await energyOf(account)).toBe(TOP - 1);
  });

  it("seats and charges no party that splits while its match is being made", async () => {
    const [a, b, c, d] = [await player(), await player(), await player(), await player()];
    await partner(a, b);
    await ok(join(a, "duel"));
    await ok(join(c, "duel"));
    // The party leaves after the Worker has read it and before the duel is made: the first matchFacts read sits between them.
    let left = false;
    const namespace = env.PLAYERS;
    const PLAYERS = { getByName: (id: string) => new Proxy(namespace.getByName(id), { get(stub, method) {
      const call_ = (...args: unknown[]) => (stub as unknown as Record<string, (...x: unknown[]) => unknown>)[method as string](...args);
      if (method !== "matchFacts") { const value = Reflect.get(stub, method); return typeof value === "function" ? call_ : value; }
      return async (...args: unknown[]) => {
        if (!left) { left = true; await ok(call("/v1/duels/party/leave", "POST", b, { schema_version: 1 })); }
        return call_(...args);
      };
    } }) };
    const answer = await ok(join(d, "duel", [RELAY], undefined, { ...ON, PLAYERS }));
    expect(left).toBe(true);
    expect(answer.entries[0].state).toBe("waiting");
    expect(await runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, state) =>
      state.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='duels'").toArray().length ? state.storage.sql.exec("SELECT 1 FROM duels").toArray().length : 0)).toBe(0);
    expect((await ok(me(a, "duel"))).entries).toEqual([]);
    for (const account of [a, b]) expect(await energyOf(account)).toBe(TOP);
    expect((await ok(me(c, "duel"))).entries[0].state).toBe("waiting");
  });
  it("never mixes the modes: a duel queue and a friend queue on the same level never meet", async () => {
    const [a, b] = [await player(), await player()];
    await ok(join(a, "duel"));
    expect((await ok(join(b, "friend"))).entries[0].state).toBe("waiting");
    expect((await ok(me(a, "duel"))).entries[0].state).toBe("waiting");
    expect((await ok(me(a, "friend"))).entries).toEqual([]);
  });

  it("puts Full Journey first by a few minutes, and never reads money", async () => {
    const t0 = Date.UTC(2026, 11, 1);
    const join = (id: string, players: string[], at: number, fj = false) => inQueue("friend", queue => queue.enter("friend",
      { entry_id: id, players, levels: [RELAY], boards: [RELAY], fj, energy_key: "qf-" + id, charged: false }, at));
    await join("e1", ["p1"], t0);
    await join("e2", ["p2"], t0 + 60_000, true);
    await join("e3", ["p3"], t0 + 120_000);
    const claimed = await inQueue("friend", queue => queue.claim("friend", t0 + 600_000));
    // (Long after every join, so the online bonus plays no part.) p2 waited less than p1 but has the bonus, so the pair is p1 and p2; p2 joined last and hosts.
    expect(claimed?.players).toEqual(["p2", "p1"]);
    // A join carries no money, only the Full Journey mark.
    expect(Object.keys(await storedEntry("friend", "e3")).sort()).toEqual(["boards", "charged", "ended_at", "energy_key", "entry_id", "fj", "joined_at", "last_seen", "levels", "match_id",
      "matched_at", "players", "refund_due", "refunded", "state", "waiting_since"]);
  });

  it("slightly prefers players seen online lately: a read within the window adds a bonus smaller than a long wait", async () => {
    const t0 = Date.UTC(2026, 11, 1), MIN = 60_000, { online_window_ms: WINDOW, online_bonus_ms: BONUS } = QUEUE_RULES;
    const enter = (queue: MatchQueue, id: string, at: number) => queue.enter("friend", { entry_id: id, players: ["p" + id], levels: [RELAY], boards: [RELAY], fj: false, energy_key: "qf-" + id, charged: false }, at);
    // Joins e1 and e2 together (e1 first in ties), a third joins at the claim; `seen` says which was last read when.
    const pick = (seen: Record<string, number | null>, claimAt: number) => inQueue("friend", queue => {
      enter(queue, "e1", t0); enter(queue, "e2", t0); enter(queue, "a", claimAt);
      for (const id of ["e1", "e2"]) (queue as unknown as { fresh: Set<string> }).fresh.delete(id);
      for (const [id, at] of Object.entries(seen)) {
        const held = (queue as unknown as { entries: Map<string, QueueEntry> }).entries.get(id)!;
        if (at === null) delete held.last_seen; else queue.view("p" + id, at);
      }
      return queue.claim("friend", claimAt)!.players.filter(player => player !== "pa");
    });
    expect(BONUS).toBeLessThan(60 * MIN);
    // Equal waits: the one read recently is picked over the older id.
    expect(await pick({ e1: null, e2: t0 + 10 * MIN - MIN }, t0 + 10 * MIN)).toEqual(["pe2"]);
    await reset();
    // Read just outside the window, or an entry stored with no last_seen: no bonus, the tie goes to the older id.
    expect(await pick({ e1: null, e2: t0 + 10 * MIN - WINDOW }, t0 + 10 * MIN)).toEqual(["pe1"]);
    await reset();
    expect(await pick({ e1: null, e2: null }, t0 + 10 * MIN)).toEqual(["pe1"]);
    await reset();
    // An hour's wait with no read beats an online player who has just joined.
    const hour = await inQueue("friend", queue => {
      enter(queue, "old", t0); enter(queue, "new", t0 + 60 * MIN - 1000); enter(queue, "a", t0 + 60 * MIN);
      for (const id of ["old", "new"]) (queue as unknown as { fresh: Set<string> }).fresh.delete(id);
      (queue as unknown as { entries: Map<string, QueueEntry> }).entries.get("old")!.last_seen = undefined;
      queue.view("pnew", t0 + 60 * MIN - 500);
      return queue.claim("friend", t0 + 60 * MIN)!.players.filter(player => player !== "pa");
    });
    expect(hour).toEqual(["pold"]);
  });

  it("seats duel solos as {1,3} and {2,4} with the later joiner of each team first, and keeps a queued pair together", async () => {
    const t0 = Date.UTC(2026, 11, 1), put = (id: string, players: string[], at: number) => inQueue("duel", queue => queue.enter("duel",
      { entry_id: id, players, levels: [RELAY], boards: [RELAY], fj: false, energy_key: "qd-" + id, charged: false }, at));
    for (const [n, id] of ["s1", "s2", "s3", "s4"].entries()) await put(id, ["p" + (n + 1)], t0 + n * 60_000);
    const four = await inQueue("duel", queue => queue.claim("duel", t0 + 300_000));
    // Teams {p1,p3} and {p2,p4}: p4 made the match, so its team sits first and each team seats its later joiner first.
    expect(four?.players).toEqual(["p4", "p2", "p3", "p1"]);
    await inQueue("duel", queue => queue.release(four!.match_id, {}, t0 + 300_000));
    for (const entry of ["s1", "s2", "s3", "s4"]) await inQueue("duel", queue => queue.leave("p" + entry.slice(1), entry, t0 + 400_000));
    // A pair that queued together stays a team in its own order; the two solos fill the other team, later joiner first.
    await put("pair", ["q1", "q2"], t0 + 500_000);
    await put("x1", ["r1"], t0 + 560_000);
    await put("x2", ["r2"], t0 + 620_000);
    const mixed = await inQueue("duel", queue => queue.claim("duel", t0 + 700_000));
    expect(mixed?.players).toEqual(["r2", "r1", "q1", "q2"]);
  });

  it("takes a party's queued entry out, sprouts back, when one leaves it, removes the friend or blocks them", async () => {
    const request = async (a: Account, b: Account) => (await ok<{ friends: { player_id: string; request_id: string }[] }>(call("/v1/friends", "GET", a))).friends.find(friend => friend.player_id === b.player_id)!.request_id;
    const ends: ((a: Account, b: Account) => Promise<unknown>)[] = [
      (_, b) => ok(call("/v1/duels/party/leave", "POST", b, { schema_version: 1 })),
      async (a, b) => ok(call(`/v1/friends/${a.player_id}`, "DELETE", b, { schema_version: 1, request_id: await request(b, a) })),
      async (a, b) => ok(call(`/v1/safety/blocks/${a.player_id}`, "POST", b, { schema_version: 1, request_id: await request(b, a) })),
    ];
    for (const end of ends) {
      const [a, b] = [await player(), await player()];
      await partner(a, b);
      await ok(join(a, "duel"));
      await end(a, b);
      expect([await energyOf(a), await energyOf(b)]).toEqual([TOP, TOP]);
      for (const account of [a, b]) expect((await ok(me(account, "duel"))).entries.filter(entry => entry.state === "waiting")).toEqual([]);
      expect((await env.LEADERBOARD_MEMBERS.getByName(a.player_id).partyRead(Date.now())).partner).toBeNull();
    }
  }, 60_000);

  it("lets a party go at match time when the two are no party any more, matching neither", async () => {
    const [a, b, c, d] = [await player(), await player(), await player(), await player()];
    await partner(a, b);
    await ok(join(a, "duel"));
    // As after a removal whose queue call was lost: one row no longer names the other.
    await env.LEADERBOARD_MEMBERS.getByName(b.player_id).partyApply(b.player_id, { kind: "unpartner", partner: a.player_id }, Date.now());
    await ok(join(c, "duel"));
    expect((await ok(join(d, "duel"))).entries[0].state).toBe("waiting");
    for (const account of [a, b]) {
      expect((await ok(me(account, "duel"))).entries.filter(entry => entry.state === "waiting")).toEqual([]);
      expect(await energyOf(account)).toBe(TOP);
    }
  }, 60_000);

  it("never groups a pair where one blocked the other", async () => {
    const [a, b, c] = [await player(), await player(), await player()];
    const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
    await ok(call("/v1/safety/blocks/" + a.player_id, "POST", b, { schema_version: 1, request_id }), 200);
    await ok(join(a, "friend"));
    expect((await ok(join(b, "friend"))).entries[0].state).toBe("waiting");
    expect((await ok(me(a, "friend"))).entries[0].state).toBe("waiting");
    expect((await ok(join(c, "friend"))).entries[0].state).toBe("matched");
  });

  it("pauses a player's queues at the games cap and wakes them when there is room again", async () => {
    const [a, b] = [await player(), await player()];
    // b hosts 20 rooms in play: the cap (room-limit.ts MAX_ACTIVE_ROOM_LINKS).
    const hosted: string[] = [];
    for (let n = 0; n < 20; n++) hosted.push((await ok<{ room_id: string }>(call("/v2/rooms", "POST", b, { idempotency_key: crypto.randomUUID(), ...RELAY_KEY }))).room_id);
    await ok(join(a, "friend"));
    const paused = await ok(join(b, "friend"));
    expect(paused.entries[0].state).toBe("paused");
    expect((await ok(me(a, "friend"))).entries[0].state).toBe("waiting");
    // Still capped: still paused.
    expect((await ok(me(b, "friend"))).entries[0].state).toBe("paused");
    await runInDurableObject(env.PLAYERS.getByName(b.player_id), async (_, state) => { state.storage.sql.exec("DELETE FROM rooms WHERE room_id=?", hosted[0]); });
    expect((await ok(me(b, "friend"))).entries[0].state).toBe("matched");
  });

  it("counts an Accept tap as answering, so a player waiting on their partner's turn is not expired", async () => {
    const [a, b] = [await player(), await player()];
    const joinedA = await ok(join(a, "friend"));
    const matched = (await ok(join(b, "friend"))).entries[0];
    const mine = (await ok(me(a, "friend"))).entries[0];
    expect(await codeOf(call(`/v1/queue/friend/${mine.entry_id}/accept`, "POST", b))).toBe("404 queue_entry_not_found");
    expect(await ok(call(`/v1/queue/friend/${mine.entry_id}/accept`, "POST", a))).toEqual({ schema_version: 1, accepted: true });
    // Repeats change nothing.
    expect(await ok(call(`/v1/queue/friend/${mine.entry_id}/accept`, "POST", a))).toEqual({ schema_version: 1, accepted: true });
    const later = Date.now() + QUEUE_RULES.match_ms + 1000;
    // Nobody took a turn: the room shows no answer, yet a accepted and b did not.
    expect(await inQueue("friend", queue => queue.settle(matched.match!.match_id, [], later))).toBe(true);
    expect((await storedEntry("friend", joinedA.entry_id!)).state).toBe("waiting");
    expect((await storedEntry("friend", matched.entry_id)).state).toBe("expired");
  });

  it("ends a queue match room for both players after the public match idle time (7 days) with no turn, and a turn on day 6 restarts the clock", async () => {
    const t0 = Date.now(), DAYS = 86_400_000, IDLE = PUBLIC_MATCH_RULES.idle_ms;
    expect(IDLE).toBe(7 * DAYS);
    const [a, b, c, d] = [await player(), await player(), await player(), await player()];
    await ok(join(a, "friend"));
    const first = (await ok(join(b, "friend"))).entries[0].match!.room_id;
    await ok(join(c, "friend"));
    const second = (await ok(join(d, "friend"))).entries[0].match!.room_id;
    const stage = (id: string, who: Account) => call(`/v2/rooms/${id}`, "GET", who);
    vi.useFakeTimers({ toFake: ["Date"] });
    try {
      // d (the newest join) hosts the second room and takes the first turn the day before the limit.
      vi.setSystemTime(t0 + IDLE - DAYS);
      const room = await ok<{ revision: number; branch: number }>(stage(second, d));
      await ok(call(`/v2/rooms/${second}/turns`, "POST", d, { base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording: RELAY_STAGES[0].a }));
      // Just past the limit: the first room (no turn) ends for both; the second (a turn the day before) lives.
      vi.setSystemTime(t0 + IDLE + 60_000);
      expect(await codeOf(stage(first, b))).toBe("404 room_not_found");
      expect(await codeOf(stage(first, a))).toBe("404 room_not_found");
      // Both lists keep the row, read as closed and expired (told once by the app), and the room holds no turns.
      for (const who of [a, b]) {
        const rooms = (await ok<{ rooms: { room_id: string; status: string; expired?: true }[] }>(call("/v1/room-inbox", "GET", who, undefined, ON, { "X-AfterYou-Room-Inbox": "2" }))).rooms;
        expect(rooms.find(row => row.room_id === first)).toMatchObject({ status: "closed", expired: true });
      }
      expect((await stage(second, c)).status).toBe(200);
      expect((await ok<{ rooms: { room_id: string; status: string }[] }>(call("/v1/room-inbox", "GET", c, undefined, ON, { "X-AfterYou-Room-Inbox": "2" }))).rooms.find(row => row.room_id === second)?.status).not.toBe("closed");
      // The limit after that turn, it ends too: counted from the last activity, not from the start.
      vi.setSystemTime(t0 + 2 * IDLE - DAYS - 60_000);
      expect((await stage(second, c)).status).toBe(200);
      vi.setSystemTime(t0 + 2 * IDLE - DAYS + 60_000);
      expect(await codeOf(stage(second, d))).toBe("404 room_not_found");
      expect((await ok<{ rooms: { room_id: string; expired?: true }[] }>(call("/v1/room-inbox", "GET", d, undefined, ON, { "X-AfterYou-Room-Inbox": "2" }))).rooms.find(row => row.room_id === second)?.expired).toBe(true);
    } finally { vi.useRealTimers(); }
  });

  it("settles a match after 2 days: the side that answered goes back first with its old place, the silent side ends with nothing back", async () => {
    const [a, b, c] = [await player(), await player(), await player()];
    const joinedA = await ok(join(a, "friend"));
    const matched = (await ok(join(b, "friend"))).entries[0];
    const joinedAt = (await storedEntry("friend", joinedA.entry_id!)).joined_at;
    // c waits on its own until the settle.
    expect((await ok(join(c, "friend"))).entries[0].state).toBe("waiting");
    const later = Date.now() + QUEUE_RULES.match_ms + 1000;
    expect(await inQueue("friend", queue => queue.settle(matched.match!.match_id, [a.player_id], later))).toBe(true);
    const requeued = await storedEntry("friend", joinedA.entry_id!);
    expect([requeued.state, requeued.joined_at]).toEqual(["waiting", joinedAt]);
    expect(await storedEntry("friend", matched.entry_id)).toMatchObject({ state: "expired", refunded: false });
    // The next read matches a with c; c joined last, so c hosts.
    const next = (await ok(me(c, "friend"))).entries[0];
    expect(next.state).toBe("matched");
    const room = await runInDurableObject(env.ROOMS_V2.getByName(next.match!.room_id), async (instance: { queuePlayed(): { host_id: string } | null }) => instance.queuePlayed());
    expect(room?.host_id).toBe(c.player_id);
    // b's queue shows as ended and gives nothing back.
    expect((await ok(me(b, "friend"))).entries).toEqual([expect.objectContaining({ state: "expired", refunded: false })]);
    expect(await energyOf(b)).toBe(TOP - 1);
  });

  /** Every row of one mode's queue, as text. */
  const rowsOf = (mode: QueueMode) => runInDurableObject(env.MATCH_QUEUE.getByName(queueName(mode)), async (_, state) =>
    ["queue_entries", "queue_matches", "queue_recent", "queue_waits", "queue_avoid"].map(table => JSON.stringify(state.storage.sql.exec(`SELECT * FROM ${table}`).toArray())).join("\n"));

  it("takes a deleted account's id out of every queue row, retried when it fails and harmless twice", async () => {
    const [a, b, p] = [await player(), await player(), await player()];
    const own = await ok(join(a, "friend"));
    const theirs = (await ok(join(b, "friend"))).entries[0];
    expect(theirs.state).toBe("matched");
    await inQueue("friend", queue => queue.accept(a.player_id, own.entry_id!));
    // A queued party entry (with p), an ended one of a's own, and an avoided pair.
    await partner(a, p);
    const party = await ok(join(a, "duel"));
    const ended = await ok(join(a, "friend", [FREE[1]], undefined, FREE_ENERGY));
    await ok(leave(a, "friend", ended.entry_id!, FREE_ENERGY));
    await runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (_, state) => {
      state.storage.sql.exec("INSERT INTO queue_avoid VALUES (?,?)", [a.player_id, b.player_id].sort().join("|"), Date.now() + DAY);
    });
    await evictDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")));
    for (const mode of ["friend", "duel"] as const) expect(await rowsOf(mode)).toContain(a.player_id);

    const failing = vi.spyOn(MatchQueue.prototype, "erase").mockImplementationOnce(() => { throw new Error("synthetic queue failure"); });
    expect((await call("/v1/identity", "DELETE", a)).status).not.toBe(200);
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    failing.mockRestore();
    for (const mode of ["friend", "duel"] as const) {
      await inQueue(mode, queue => queue.erase(a.player_id, Date.now()));
      expect(await rowsOf(mode)).not.toContain(a.player_id);
    }
    // p's party entry ended with their sprout owed back, and their next read pays it.
    expect(await storedEntry("duel", party.entry_id!)).toMatchObject({ state: "left", players: [p.player_id] });
    await ok(me(p, "duel"));
    expect(await energyOf(p)).toBe(TOP);
    // b's match stays until it settles; b answered and a is gone, so b waits again.
    expect((await ok(me(b, "friend"))).entries[0]).toMatchObject({ state: "matched" });
    expect(await inQueue("friend", queue => queue.settle(theirs.match!.match_id, [b.player_id], Date.now() + QUEUE_RULES.match_ms + 1000))).toBe(true);
    expect((await storedEntry("friend", theirs.entry_id)).state).toBe("waiting");
  });

  it("drops a deleted player's id when a claimed group holding them is released", async () => {
    const [a, b] = [await player(), await player()];
    const own = await ok(join(a, "friend"));
    const theirs = (await ok(join(b, "friend"))).entries[0];
    await inQueue("friend", queue => {
      rewind(queue, theirs.match!.match_id);
      queue.erase(a.player_id, Date.now());
      expect(queue.release(theirs.match!.match_id, { drop: [a.player_id] }, Date.now())).toBe(true);
    });
    expect((await storedEntry("friend", theirs.entry_id)).state).toBe("waiting");
    const entries = await runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (_, state) => state.storage.sql.exec<{ entry_id: string }>("SELECT entry_id FROM queue_entries").toArray().map(row => row.entry_id));
    expect(entries).not.toContain(own.entry_id);
  });

  it("ends a match nobody played at the hourly sweep with nothing back", async () => {
    const [a, b] = [await player(), await player()];
    await ok(join(a, "friend"));
    await ok(join(b, "friend"));
    await sweep(Date.now() + QUEUE_RULES.match_ms + 1000);
    for (const account of [a, b]) {
      expect((await ok(me(account, "friend"))).entries).toEqual([expect.objectContaining({ state: "expired", refunded: false })]);
      expect(await energyOf(account)).toBe(TOP - 1);
    }
  });

  it("takes up a claim whose lease ran out, on the next read or the hourly sweep, so its entries never stick", async () => {
    // A claim made a while ago whose request died before the game was made: its lease is long gone.
    const stale = async (): Promise<[Account, Account]> => {
      const [a, b] = [await player(), await player()];
      const joined = await ok(join(a, "friend"));
      const own = await storedEntry("friend", joined.entry_id!);
      const before = Date.now() - 2 * QUEUE_RULES.lease_ms;
      await inQueue("friend", queue => {
        queue.enter("friend", { entry_id: "stale" + b.player_id, players: [b.player_id], levels: own.levels, boards: own.boards, fj: false, energy_key: "none", charged: false }, before);
        expect(queue.claim("friend", before)?.players.sort()).toEqual([a.player_id, b.player_id].sort());
      });
      expect(await codeOf(leave(a, "friend", joined.entry_id!))).toBe("409 queue_matching");
      return [a, b];
    };
    const [a] = await stale();
    expect((await ok(me(a, "friend"))).entries).toEqual([expect.objectContaining({ state: "matched" })]);
    const [c, d] = await stale();
    await sweep(Date.now());
    for (const account of [c, d]) expect((await ok(me(account, "friend"))).entries).toEqual([expect.objectContaining({ state: "matched" })]);
  });

  it("tells both players over the live socket when a match is found", async () => {
    const [a, b] = [await player(), await player()];
    for (const account of [a, b]) await runInDurableObject(env.PLAYERS.getByName(account.player_id), instance => { (Reflect.get(instance, "env") as Record<string, unknown>).CONFIG = LIVE.CONFIG; });
    const sockets = await Promise.all([a, b].map(async account => {
      const answer = await call(LIVE_PATH, "GET", account, undefined, LIVE, { Upgrade: "websocket" });
      expect(answer.status).toBe(101);
      const ws = answer.webSocket!; ws.accept();
      const messages: Any[] = [];
      ws.addEventListener("message", event => { const text = String(event.data); if (text !== "pong") messages.push(JSON.parse(text) as Any); });
      return messages;
    }));
    await ok(join(a, "friend", [RELAY], undefined, LIVE));
    await ok(join(b, "friend", [RELAY], undefined, LIVE));
    const end = Date.now() + 8000;
    while (!sockets.every(messages => messages.some(message => message.type === "queue_changed"))) {
      if (Date.now() > end) throw new Error("no queue hint");
      await new Promise(resolve => setTimeout(resolve, 5));
    }
    for (const messages of sockets) expect(messages.filter(message => message.type === "queue_changed")).toEqual([{ type: "queue_changed", mode: "friend", at: expect.any(Number) }]);
    for (const account of [a, b]) await runInDurableObject(env.PLAYERS.getByName(account.player_id), instance => { (Reflect.get(instance, "env") as Record<string, unknown>).CONFIG = ON.CONFIG; });
  });

  it("costs few requests and rows: an idle read is auth and the queue", async () => {
    const [a, b, c, d, e, f] = [await player(), await player(), await player(), await player(), await player(), await player()];
    await ok(me(a, "friend"));
    const measure = async (work: () => Promise<unknown>) => {
      const metered = await meterAllRows(() => countAllRequests(env, async () => work()));
      return { calls: metered.value.calls.sort(), rows: metered.rows };
    };
    await ok(join(a, "friend"));
    const idle = await measure(() => ok(me(a, "friend")));
    // A second join once a's objects are warm: no tables to make, so it is the steady cost of a join.
    const joinWarm = await measure(() => ok(join(a, "friend", [FREE.filter(level => level !== RELAY)[1]!])));
    const joinMatch = await measure(() => ok(join(b, "friend")));
    expect(joinMatch.calls).toContain("ROOMS_V2.initialize");
    const held = await ok(join(c, "friend", [FREE.find(level => level !== RELAY)!]));
    const leaveOne = await measure(() => ok(leave(c, "friend", held.entry_id!)));
    await partner(d, e);
    await ok(join(d, "duel"));
    await ok(join(f, "duel"));
    const g = await player();
    const duelMatch = await measure(() => ok(join(g, "duel")));
    expect(duelMatch.calls).toContain("LEADERBOARD_BOARDS.duelCreate");
    expect(idle.calls).toEqual(["MATCH_QUEUE.view", "PLAYERS.authorize"]);
    const quiet = await rowsWrittenBy([env.MATCH_QUEUE.getByName(queueName("friend")), env.PLAYERS.getByName(a.player_id)], () => ok(me(a, "friend")));
    expect(quiet).toBe(0);
    expect(joinWarm.calls).toEqual(["LEADERBOARD_MEMBERS.publicRead", "MATCH_QUEUE.claim", "MATCH_QUEUE.enter", "PLAYERS.authorizeNamed", "PLAYERS.spendEnergy", "SAFETY_PROFILES.publicGate"]);
    expect(leaveOne.calls).toEqual(["MATCH_QUEUE.leave", "MATCH_QUEUE.refunded", "PLAYERS.authorize", "PLAYERS.refundEnergy"]);
  }, 60_000);

  it("finds the game of a claim that ran out of tries, never refunding it to make another", async () => {
    const [a, b, c, d, e, f] = [await player(), await player(), await player(), await player(), await player(), await player()];
    await ok(join(a, "friend"));
    const room = (await ok(join(b, "friend"))).entries[0].match!;
    await inQueue("friend", queue => rewind(queue, room.match_id));
    const again = (await ok(me(a, "friend"))).entries;
    expect(again).toEqual([expect.objectContaining({ state: "matched" })]);
    expect(again[0].match!.room_id).toBe(room.room_id);
    expect(await links(a)).toEqual([room.room_id]);
    expect([await energyOf(a), await energyOf(b)]).toEqual([TOP - 1, TOP - 1]);
    // A duel too: the one it made is found, not made twice.
    for (const account of [c, d, e]) await ok(join(account, "duel"));
    const duel = (await ok(join(f, "duel"))).entries[0].match!;
    await inQueue("duel", queue => rewind(queue, duel.match_id));
    expect((await ok(me(c, "duel"))).entries).toEqual([expect.objectContaining({ state: "matched", match: expect.objectContaining({ duel_id: duel.duel_id }) })]);
    expect(await energyOf(c)).toBe(TOP - 1);
  });

  it("lets a claim that ran out of tries with no game go, its group sitting out a while", async () => {
    const [a, b] = [await player(), await player()];
    const joined = await ok(join(a, "friend"));
    const own = await storedEntry("friend", joined.entry_id!);
    const start = Date.now() - 10 * QUEUE_RULES.lease_ms;
    await inQueue("friend", queue => {
      queue.enter("friend", { entry_id: "late" + b.player_id, players: [b.player_id], levels: own.levels, boards: own.boards, fj: false, energy_key: "none", charged: false }, start);
      for (let n = 0; n < QUEUE_RULES.tries; n++) expect(queue.claim("friend", start + 2 * n * QUEUE_RULES.lease_ms)).not.toBeNull();
    });
    expect((await ok(me(a, "friend"))).entries).toEqual([expect.objectContaining({ state: "waiting" })]);
    expect(await links(a)).toEqual([]);
    const until = await avoidRows();
    expect(until).toHaveLength(1);
    expect(until[0] - Date.now()).toBeGreaterThan(QUEUE_RULES.retry_avoid_ms - 60_000);
    expect(until[0] - Date.now()).toBeLessThanOrEqual(QUEUE_RULES.retry_avoid_ms);
  });

  it("sets a short avoid on any release that names no cause, and never shortens a longer one", async () => {
    const t0 = Date.now();
    const joinOne = (id: string, players: string[], at: number) => inQueue("friend", queue => queue.enter("friend", { entry_id: id, players, levels: [RELAY], boards: [RELAY], fj: false, energy_key: "k" + id, charged: false }, at));
    await joinOne("e1", ["p1"], t0);
    await joinOne("e2", ["p2"], t0);
    const first = (await inQueue("friend", queue => queue.claim("friend", t0 + 1)))!;
    await inQueue("friend", queue => queue.release(first.match_id, {}, t0 + 2));
    expect(await avoidRows()).toEqual([t0 + 2 + QUEUE_RULES.retry_avoid_ms]);
    expect(await inQueue("friend", queue => queue.claim("friend", t0 + 3))).toBeNull();
    // Past the avoid they group again.
    expect((await inQueue("friend", queue => queue.claim("friend", t0 + 3 + QUEUE_RULES.retry_avoid_ms)))?.players.sort()).toEqual(["p1", "p2"]);
  });

  it("lets a group go when the board cannot take its duel, rather than holding its entries proposed", async () => {
    const t0 = Date.now();
    await inQueue("duel", queue => {
      for (const id of ["p1", "p2", "p3", "p4"]) queue.enter("duel", { entry_id: "e" + id, players: [id], levels: [RELAY], boards: [RELAY], fj: false, energy_key: "k" + id, charged: false }, t0);
    });
    const proposal = (await inQueue("duel", queue => queue.claim("duel", t0 + 1)))!;
    // The Worker's release with no cause (a board with no room): the entries wait again, the group apart for a while.
    await inQueue("duel", queue => queue.release(proposal.match_id, {}, t0 + 2));
    expect(await inQueue("duel", queue => queue.view("p1", t0 + 3).entries.map(entry => entry.state))).toEqual(["waiting"]);
    expect(await inQueue("duel", queue => queue.claim("duel", t0 + 4))).toBeNull();
  });

  it("pays the refunds a mode owes even while its flag is off, and answers the queue sweep without leaderboards", async () => {
    const a = await player();
    const waiting = await ok(join(a, "friend"));
    await sweep(Date.now() + QUEUE_RULES.waiting_ms + 1000, OFF);
    expect(await energyOf(a)).toBe(TOP);
    expect((await ok(me(a, "friend"))).entries).toEqual([expect.objectContaining({ entry_id: waiting.entry_id, state: "expired", refunded: true })]);
    const job = { Authorization: "Bearer " + await deriveJobToken(OPERATOR) };
    const queues = (body: unknown, headers: Record<string, string> = job) => call("/operator/leaderboards/queues", "POST", undefined, body, NO_LEADERBOARDS, headers);
    expect(await ok<Any>(queues({ schema_version: 1 }))).toEqual({ schema_version: 1, done: true });
    expect(await ok<Any>(queues({ schema_version: 1, mode: "duel" }))).toEqual({ schema_version: 1, done: true });
    expect(await codeOf(queues({ schema_version: 1, mode: "other" }))).toBe("400 invalid_queue_request");
    expect(await codeOf(queues({ schema_version: 1 }, {}))).toBe("401 invalid_operator_auth");
    // The leaderboard routes stay off with leaderboards off.
    expect(await codeOf(call("/operator/leaderboards/pending", "POST", undefined, { schema_version: 1 }, NO_LEADERBOARDS, job))).toBe("503 leaderboards_disabled");
  });

  it("forgets recent partners past their keep and reads only the newest rows at a wake", async () => {
    const t0 = Date.now();
    await inQueue("friend", queue => { (queue as unknown as { noteRecent(player: string, partners: string[], at: number): void }).noteRecent("old", ["x"], t0 - QUEUE_RULES.recent_ms - 1000); queue.view("nobody", t0); });
    const rows = () => runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (_, state) => state.storage.sql.exec<{ player: string }>("SELECT player FROM queue_recent").toArray().map(row => row.player));
    expect(await rows()).toEqual([]);
    await runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (_, state) => {
      for (let n = 0; n < QUEUE_RULES.max_recent + 5; n++) state.storage.sql.exec("INSERT INTO queue_recent VALUES (?,?,?)", "p" + n, JSON.stringify({ x: t0 - n }), t0 - n);
    });
    await evictDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")));
    const held = await inQueue("friend", queue => (queue as unknown as { recent: Map<string, unknown> }).recent);
    expect(held.size).toBe(QUEUE_RULES.max_recent);
    expect(held.has("p0")).toBe(true);
    expect(held.has("p" + (QUEUE_RULES.max_recent + 4))).toBe(false);
    // The tidy trims the table itself to the same bound.
    await inQueue("friend", queue => queue.view("nobody", t0 + QUEUE_RULES.recent_sweep_ms + 1));
    expect((await rows()).length).toBe(QUEUE_RULES.max_recent);
  });

  it("keeps the paid-level lock for old clients, and lets a tester's noted purchase queue", async () => {
    const [free, tester] = [await player(), await player()];
    const testers = { ...ON, CONFIG: configJson({ features: [...new Set([...BASE, "ENERGY", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS"])], revenuecat: { tester_ids: [tester.player_id] } }) };
    // Neither mode takes a paid level from a player without Full Journey, whatever the phone sent; a free level still queues.
    for (const mode of ["friend", "duel"] as QueueMode[]) {
      expect(await codeOf(join(free, mode, [PAID[0]], crypto.randomUUID(), testers))).toBe("403 full_journey_required");
      expect(await codeOf(join(free, mode, [PAID[0], RELAY], crypto.randomUUID(), testers))).toBe("403 full_journey_required");
    }
    expect((await ok(join(free, "friend", [RELAY], crypto.randomUUID(), testers))).entries).toHaveLength(1);
    // A tester's sandbox purchase is noted like any other, so it queues the paid level (the tester's off switch is tester-switches.test.ts).
    await fullJourney(tester);
    expect((await ok(join(tester, "friend", [PAID[0]], crypto.randomUUID(), testers))).entries).toHaveLength(1);
  });

  it("holds a party's partner to the paid levels, and drops paid levels from a queue whose player lost Full Journey", async () => {
    const [a, b] = [await player(), await player()];
    await partner(a, b);
    await fullJourney(a);
    const full = await energyOf(a);
    expect(await codeOf(join(a, "duel", [PAID[0]]))).toBe("403 full_journey_required");
    expect((await ok(me(a, "duel"))).entries).toEqual([]);
    expect(await energyOf(a)).toBe(full);
    await fullJourney(b);
    expect((await ok(join(a, "duel", [PAID[0]]))).entries).toHaveLength(1);
    // A solo player queued for a paid level, whose Full Journey ended before the match, never reaches the room.
    const [c, d] = [await player(), await player()];
    await fullJourney(c);
    await ok(join(c, "friend", [PAID[0]]));
    await inQueue("friend", queue => queue.enter("friend", { entry_id: "lapsed" + d.player_id, players: [d.player_id], levels: [PAID[0]], boards: [PAID_BOARD], fj: false, energy_key: "none", charged: false }, Date.now()));
    expect((await ok(me(c, "friend"))).entries).toEqual([expect.objectContaining({ state: "waiting" })]);
    expect(await storedEntry("friend", "lapsed" + d.player_id)).toMatchObject({ state: "left" });
    expect(await links(c)).toEqual([]);
  });

  describe("a tester's Full Journey", () => {
    /** The tester list reaches both the Worker and the Player objects (which keep their own env). */
    const testing = (testers: Account[]) => ({ ...ON, CONFIG: configJson({ features: [...new Set([...BASE, "ENERGY", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS"])], revenuecat: { tester_ids: testers.map(t => t.player_id) } }) });
    const setConfig = (accounts: Account[], config: string) => Promise.all(accounts.map(account => runInDurableObject(env.PLAYERS.getByName(account.player_id), instance => { (Reflect.get(instance, "env") as Record<string, unknown>).CONFIG = config; })));
    const withTesters = async (testers: Account[], others: Account[], work: (config: Record<string, unknown>) => Promise<void>) => {
      const config = testing(testers);
      await setConfig([...testers, ...others], config.CONFIG);
      try { await work(config); } finally { await setConfig([...testers, ...others], ON.CONFIG); }
    };

    it("lets a tester with no purchase queue a paid chapter, and refuses a normal player or a tester who switched it off", async () => {
      const [tester, off, plain] = [await player(), await player(), await player()];
      await withTesters([tester, off], [plain], async config => {
        expect((await ok(join(tester, "friend", [PAID[0]], undefined, config))).entries).toHaveLength(1);
        expect(await codeOf(join(plain, "friend", [PAID[0]], undefined, config))).toBe("403 full_journey_required");
        await ok(call("/v1/tester/full-journey-off", "PUT", off, { schema_version: 1, off: true }, config));
        expect(await codeOf(join(off, "friend", [PAID[0]], undefined, config))).toBe("403 full_journey_required");
        await ok(call("/v1/tester/full-journey-off", "PUT", off, { schema_version: 1, off: false }, config));
        expect((await ok(join(off, "friend", [PAID[0]], undefined, config))).entries).toHaveLength(1);
      });
    });

    it("counts a tester partner in a party, and passes the match-time recheck for a tester beside a Full Journey player", async () => {
      const [tester, buyer, plain, other, lone] = [await player(), await player(), await player(), await player(), await player()];
      await partner(buyer, tester);
      await partner(lone, plain);
      await fullJourney(buyer); await fullJourney(lone); await fullJourney(other);
      await withTesters([tester], [buyer, plain, other, lone], async config => {
        expect((await ok(join(buyer, "duel", [PAID[0]], undefined, config))).entries).toHaveLength(1);
        expect(await codeOf(join(lone, "duel", [PAID[0]], undefined, config))).toBe("403 full_journey_required");
        await ok(join(tester, "friend", [PAID[0]], undefined, config));
        await ok(join(other, "friend", [PAID[0]], undefined, config));
        await sweep(Date.now(), config);
        for (const account of [tester, other]) expect((await ok(me(account, "friend", config))).entries).toEqual([expect.objectContaining({ state: "matched" })]);
      });
    });
  });

  it("answers the same key for other levels 409 idempotency_key_reused, spending nothing", async () => {
    const a = await player(), key = crypto.randomUUID();
    const first = await ok(join(a, "friend", [RELAY], key));
    const other = FREE.find(level => level !== RELAY)!;
    expect(await codeOf(join(a, "friend", [other], key))).toBe("409 idempotency_key_reused");
    expect(await energyOf(a)).toBe(TOP - 1);
    expect((await ok(me(a, "friend"))).entries).toEqual([expect.objectContaining({ entry_id: first.entry_id, levels: [RELAY] })]);
    expect((await ok(join(a, "friend", [RELAY], key))).entry_id).toBe(first.entry_id);
  });

  it("keeps a matched entry listed when only the line was to be left, as Save levels does", async () => {
    const [a, b] = [await player(), await player()];
    const mine = await ok(join(a, "friend"));
    await ok(join(b, "friend"));
    const after = await ok(leave(a, "friend", mine.entry_id + "/waiting"));
    expect(after).toMatchObject({ refunded: false, entries: [expect.objectContaining({ entry_id: mine.entry_id, state: "matched" })] });
    expect(await energyOf(a)).toBe(TOP - 1);
  });

  it("reports a leave refunded only once its sprout is back", async () => {
    const t0 = Date.now();
    await inQueue("friend", queue => queue.enter("friend", { entry_id: "e1", players: ["p1"], levels: [RELAY], boards: [RELAY], fj: false, energy_key: "k1", charged: true }, t0));
    const left = await inQueue("friend", queue => queue.leave("p1", "e1", t0 + 1));
    expect(left.refunds).toEqual([{ entry_id: "e1", player: "p1", energy_key: "k1" }]);
    expect(await storedEntry("friend", "e1")).toMatchObject({ refunded: false, refund_due: ["p1"] });
    await inQueue("friend", queue => queue.refunded([{ entry_id: "e1", player: "p1" }]));
    expect(await storedEntry("friend", "e1")).toMatchObject({ refunded: true, refund_due: [] });
  });

  it("pauses a queue, for the games cap and for a lobby already holding every duel it may", async () => {
    {
      const [a, b] = [await player(), await player()];
      for (let n = 0; n < 20; n++) await ok(call("/v2/rooms", "POST", b, { idempotency_key: crypto.randomUUID(), ...RELAY_KEY }));
      await ok(join(a, "friend"));
      expect((await ok(join(b, "friend"))).entries[0].state).toBe("paused");
      // A lobby holding MAX_MEMBER_DUELS pointers (all old, so under the recent cap) pauses its player too.
      const [c, d, e, f] = [await player(), await player(), await player(), await player()];
      await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(f.player_id), async (_, state) => {
        const refs = Array.from({ length: MAX_MEMBER_DUELS }, (_, n) => ({ duel_id: n.toString(16).padStart(32, "0"), board: RELAY, at: Date.now() - 30 * DAY }));
        state.storage.sql.exec("CREATE TABLE IF NOT EXISTS duel_party (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)");
        state.storage.sql.exec("INSERT OR REPLACE INTO duel_party VALUES (1,?)", JSON.stringify({ schema_version: 1, partner: null, since: 0, invites_in: [], invite_out: null, duels: refs, settled: [] }));
      });
      for (const account of [c, d, e]) await ok(join(account, "duel"));
      expect((await ok(join(f, "duel"))).entries[0].state).toBe("paused");
    }
  });

  it("looks up a room's stand-ins with one table lookup for both of its link tables", async () => {
    await runInDurableObject(env.ROOMS_V2.getByName("fresh" + crypto.randomUUID().replaceAll("-", "").slice(0, 17)), async (_, state) => {
      const original = state.storage.sql.exec.bind(state.storage.sql);
      let lookups = 0;
      const spy = vi.spyOn(state.storage.sql, "exec").mockImplementation(((query: string, ...bindings: SqlStorageValue[]) => { if (query.includes("sqlite_master")) lookups++; return original(query, ...bindings); }) as SqlStorage["exec"]);
      try {
        expect(roomMasks(state.storage, { host_id: "h".repeat(22), guest_id: null })).toEqual({});
        expect(roomMasks(state.storage, { host_id: "h".repeat(22), guest_id: null })).toEqual({});
      } finally { spy.mockRestore(); }
      expect(lookups).toBe(1);
    });
  });

  it("bounds a claim that stays out of tries: it backs off behind other groups, then lets its group go with the sprouts owed", async () => {
    const [a, b] = [await player(), await player()];
    const t0 = Date.now();
    await inQueue("friend", queue => {
      const one = (id: string, board: string) => queue.enter("friend", { entry_id: "e" + id, players: [id], levels: [board], boards: [board], fj: false, energy_key: "k" + id, charged: true }, t0);
      one(a.player_id, "stuck"); one(b.player_id, "stuck");
      let now = t0;
      for (let n = 0; n < QUEUE_RULES.tries; n++, now += 2 * QUEUE_RULES.lease_ms) expect(queue.claim("friend", now)?.exhausted).toBeUndefined();
      // Out of tries: handed back once, then behind every other group while its lease backs off.
      expect(queue.claim("friend", now)?.exhausted).toBe(true);
      one("c" + a.player_id, "other"); one("d" + b.player_id, "other");
      const other = queue.claim("friend", now)!;
      expect(other.players.sort()).toEqual(["c" + a.player_id, "d" + b.player_id]);
      queue.finish(other.match_id, { room_id: "elsewhere" }, now);
      expect(queue.claim("friend", now)).toBeNull();
      // Looked at the capped number of times, each a lease apart, it is let go: no more claims, each entry expired and owing its sprout.
      for (let n = 1; n < QUEUE_RULES.exhausted_looks; n++) { now += 2 * QUEUE_RULES.lease_ms; expect(queue.claim("friend", now)?.exhausted).toBe(true); }
      now += 2 * QUEUE_RULES.lease_ms;
      expect(queue.claim("friend", now)).toBeNull();
      const view = queue.view(a.player_id, now);
      expect(view.entries).toEqual([expect.objectContaining({ state: "expired" })]);
      expect(view.refunds.map(refund => refund.player).sort()).toEqual([a.player_id, b.player_id].sort());
      expect((queue as unknown as Inner).matches.size).toBe(1);
    });
  });

  it("refuses an old key's replay after its entry is forgotten, never marking a join charged without a spend", async () => {
    const a = await player(), key = crypto.randomUUID();
    const first = await ok(join(a, "friend", [RELAY], key));
    // The entry is forgotten (kept_ms) while the spend line, kept longer, is still on the books.
    await inQueue("friend", queue => (queue as unknown as { forget(id: string): void }).forget(first.entry_id!));
    expect(await energyOf(a)).toBe(TOP - 1);
    expect(await codeOf(join(a, "friend", [RELAY], key))).toBe("409 idempotency_key_reused");
    expect((await ok(me(a, "friend"))).entries).toEqual([]);
    expect(await energyOf(a)).toBe(TOP - 1);
  });

  it("takes back the room it made when its claim was let go before the finish landed", async () => {
    const [a, b] = [await player(), await player()];
    await ok(join(a, "friend"));
    // The finish answers false, as when the claim was let go while this try ran past its lease.
    const namespace = env.MATCH_QUEUE;
    const lost = { MATCH_QUEUE: new Proxy(namespace, { get(target, key) {
      if (key !== "getByName") return Reflect.get(target, key).bind?.(target) ?? Reflect.get(target, key);
      return (name: string) => new Proxy(target.getByName(name), { get(stub, method) { return method === "finish" ? async () => false : Reflect.get(stub, method); } });
    } }) };
    await ok(join(b, "friend", [RELAY], crypto.randomUUID(), { ...ON, ...lost }));
    expect(await links(a)).toEqual([]);
    expect(await links(b)).toEqual([]);
  });

  it("indexes the recent partners by time, so a wake and the sweep do not scan the table", async () => {
    await ok(me(await player(), "friend"));
    const names = await inQueue("friend", queue => (queue as unknown as { ctx: DurableObjectState }).ctx.storage.sql.exec<{ name: string }>("SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='queue_recent'").toArray().map(row => row.name));
    expect(names).toContain("queue_recent_at");
  });

  it("keeps one sweep call well under the 50 subrequests of a Worker request, with every batch full", async () => {
    const players = [await player(), await player(), await player(), await player()];
    // The costliest game: a paid level, whose make also asks every seat for its Full Journey.
    for (const account of players) await fullJourney(account);
    const t = Date.now(), old = t - QUEUE_RULES.match_ms - 60_000;
    await inQueue("duel", queue => {
      const seat = (id: string, board: string, at: number, charged = false) => queue.enter("duel", { entry_id: "w" + id, players: [id], levels: [board], boards: [board], fj: false, energy_key: "k" + id, charged }, at);
      // Matches past their window, each with its game missing: more settles than a sweep takes.
      for (let m = 0; m < QUEUE_RULES.sweep_settles + 2; m++) {
        for (let n = 0; n < 4; n++) seat(`ghost${m}x${n}`, "done" + m, old);
        queue.finish(queue.claim("duel", old)!.match_id, { duel_id: "gone" + m }, old);
      }
      // Queues that ended with a sprout owed: more refunds than a sweep takes.
      for (let n = 0; n < QUEUE_RULES.sweep_refunds + 4; n++) seat(`owed${n}`, "alone" + n, old, true);
      // A claim whose request died, over the real players: the sweep makes its game.
      const before = t - 2 * QUEUE_RULES.lease_ms;
      for (const account of players) seat(account.player_id, PAID_BOARD, before);
      expect(queue.claim("duel", before)?.players).toHaveLength(4);
    });
    const { env: counted, calls } = countingEnv(env, ["MATCH_QUEUE"]);
    await sweepQueues(Object.assign({ ...counted }, LIVE) as Env, t, ["duel"]);
    expect(calls, calls.join(" ")).toContain("LEADERBOARD_BOARDS.duelCreate");
    expect(calls.length).toBeLessThanOrEqual(40);
  }, 60_000);

  describe("pauses from reports", () => {
    const memberState = (account: Account) => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(account.player_id), async (_, ctx) =>
      JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").one().data) as { public_reports?: { from: string }[]; public_warned_at?: number; public_strikes?: { n: number } });
    const setPause = (account: Account, until: number) => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(account.player_id), async (_, ctx) => {
      const row = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").toArray()[0]?.data ?? "{}") as Record<string, unknown>;
      ctx.storage.sql.exec("INSERT OR REPLACE INTO lb_member VALUES (1,?)", JSON.stringify({ schema_version: 1, boards: [], revision: 0, ...row, public_paused: true, public_until: until }));
    });
    const report = (reporter: Account, roomId: string) => call("/v1/safety/report", "POST", reporter, { schema_version: 1, room_family: "relay", room_id: roomId, idempotency_key: crypto.randomUUID(), reason: "harassment", photo: null });

    it("refuses a paused player's join in both stranger modes with public_paused, and lets them in once the pause ends", async () => {
      const a = await player();
      await setPause(a, Date.now() + DAY);
      expect(await codeOf(join(a, "friend"))).toBe("403 public_paused");
      expect(await codeOf(join(a, "duel"))).toBe("403 public_paused");
      expect(await energyOf(a)).toBe(TOP);
      await setPause(a, Date.now() - 1000);
      expect((await ok(join(a, "friend"))).entries[0].state).toBe("waiting");
    });

    it("counts a report from a stranger-matched room toward the pause, three different reporters in all", async () => {
      const target = await player();
      for (let n = 0; n < 3; n++) {
        const reporter = await player();
        await ok(join(reporter, "friend"));
        const room = (await ok(join(target, "friend"))).entries.find(entry => entry.state === "matched")!.match!.room_id;
        expect((await report(reporter, room)).status).toBe(200);
      }
      // The first three reporters are a warning (the first step of the ladder).
      const state = await memberState(target);
      expect(state.public_strikes?.n).toBe(1);
      expect(state.public_warned_at).toBeGreaterThan(0);
    });

    it("does not count a report from a room between friends", async () => {
      const target = await player(), reporter = await player();
      const room = await ok<{ room_id: string; invite_code: string }>(call("/v2/rooms", "POST", target, { idempotency_key: crypto.randomUUID(), ...RELAY_KEY }));
      await ok(call("/v2/rooms/join", "POST", reporter, { invite_code: room.invite_code, supported_simulation_versions: JOIN_VERSIONS }));
      expect((await report(reporter, room.room_id)).status).toBe(200);
      expect((await memberState(target)).public_reports).toBeUndefined();
    });
  });
});

describe("a duel side's answer", () => {
  const side = (patch: Record<string, unknown>) => ({ members: ["a".repeat(22), "b".repeat(22)], room: { room_id: "r", invite_code: "", host: null, claimed_ms: 1 }, steps: 0, turn: null, finished_ms: null, ...patch }) as unknown as Side;
  const A = "a".repeat(22), B = "b".repeat(22);
  it("needs both solo strangers of a side to have played, each by their own part", () => {
    expect(sideAnswered(side({}), { host_id: A, guest_id: B, host: true, guest: false })).toEqual([A]);
    expect(sideAnswered(side({}), { host_id: A, guest_id: B, host: true, guest: true })).toEqual([A, B]);
    expect(sideAnswered(side({}), { host_id: A, guest_id: B, host: false, guest: false })).toEqual([]);
    expect(sideAnswered(side({}), null)).toEqual([]);
    expect(sideAnswered(side({ steps: 1 }), null)).toEqual([A, B]);
  });
});

describe("the queue's energy under a lost reply", () => {
  it("keeps the spend, and neither charges twice nor refunds, when the stored entry is found on the repeat", async () => {
    let stored = 0, calls = 0;
    const flaky = async () => { calls++; if (calls === 1) { stored++; throw new Error("reply lost"); } return "held"; };
    expect(await onceMore(flaky)).toBe("held");
    expect(stored).toBe(1);
  });
  it("throws SpendKept (the spend stays) only when the repeat fails too", async () => {
    await expect(onceMore(async () => { throw new Error("down"); })).rejects.toBeInstanceOf(SpendKept);
  });
});
