import { env } from "cloudflare:workers";
import { evictDurableObject, reset } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { openFriendsFloor } from "./friends-floor";
import { openCostly, withConfig } from "./config";
import { digest } from "../src/protocol";
import { meterAllRows } from "./meter";

type Account = { player_id: string; device_token: string };
type Link = { player_id: string; request_id: string; status: string };
type List = { friends: Link[] };
let address = 0;
async function call(path: string, method = "GET", a?: Account, body?: unknown, overrides: Partial<Env> | Record<string, string> = {}) {
  return worker.fetch(new Request("https://budget.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.9." + (++address % 250), ...(a ? { "X-Player-Id": a.player_id, Authorization: "Bearer " + a.device_token } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...env, ...openCostly(env), FRIEND_CAP_50: "true", ...overrides }));
}
async function create(): Promise<Account> { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); }
async function befriend(owner: Account, count: number): Promise<Account[]> {
  const friends: Account[] = [];
  for (let i = 0; i < count; i++) {
    const friend = await create(), sent = await call("/v1/friends/request", "POST", owner, { schema_version: 1, friend_code: friend.player_id });
    expect(sent.status).toBe(200);
    const link = await sent.json<Link>();
    expect((await call("/v1/friends/accept", "POST", friend, { schema_version: 1, player_id: owner.player_id, request_id: link.request_id })).status).toBe(200);
    friends.push(friend);
  }
  return friends;
}
/** Opens the list's 30 s floor, as the next poll would find it. */
const openFloor = (a: Account) => openFriendsFloor(a.player_id);
/** Every Durable Object namespace in `env`, wrapped so each method call on any of its stubs counts as one request. */
function counted(): { env: Partial<Env>; total: () => number; by: Map<string, number> } {
  const by = new Map<string, number>(), out: Record<string, unknown> = {};
  for (const [name, binding] of Object.entries(env)) {
    if (!binding || typeof (binding as { getByName?: unknown }).getByName !== "function") continue;
    out[name] = new Proxy(binding as object, { get(target, property) {
      const original = Reflect.get(target, property);
      if (property !== "getByName" && property !== "get") return typeof original === "function" ? (...a: unknown[]) => Reflect.apply(original, target, a) : original;
      return (...args: unknown[]) => {
        const stub = Reflect.apply(original as (...a: unknown[]) => object, target, args);
        return new Proxy(stub, { get(s, method) {
          const fn = Reflect.get(s, method);
          if (typeof fn !== "function" || typeof method !== "string" || method === "then") return fn;
          return (...callArgs: unknown[]) => { const key = name + "." + method; by.set(key, (by.get(key) ?? 0) + 1); return Reflect.apply(fn as (...a: unknown[]) => unknown, s, callArgs); };
        } });
      };
    } });
  }
  return { env: out as Partial<Env>, total: () => [...by.values()].reduce((a, b) => a + b, 0), by };
}
/** One list read after the floor opened: its DO requests and the rows every object wrote for it. */
async function measuredRead(owner: Account): Promise<{ total: number; by: Map<string, number>; friends: number; written: number }> {
  await openFloor(owner);
  const counter = counted();
  const { value: r, rows } = await meterAllRows(async () => { const r = await call("/v1/friends", "GET", owner, undefined, counter.env); await r.clone().text(); return r; });
  if (r.status !== 200) throw new Error(r.status + " " + await r.text());
  return { total: counter.total(), by: counter.by, friends: (await r.json<List>()).friends.length, written: rows.written };
}
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

/**
 * DO requests a friends list read may cost: the owner's two list calls (the first also checks the device), one edge
 * read per friend, and on the first read ever the block checks (the owner's own list plus one per friend). The Player
 * stores what it checked (block-memo-store.ts), so a repeat read costs 2 + N (7, 22 and 52 for 5, 20 and 50 friends)
 * whether or not the Player hibernated in between. A friend sharing a room adds one Room DO request on top. Before
 * this budget every read cost 3 + 4N (two edge reads and two block reads per friend).
 * A repeat read writes no row: the checks are written only when they change and the 30 s floor lives in memory.
 */
const READ_BUDGET = (friends: number) => 2 + friends;
const FIRST_READ_BUDGET = (friends: number) => 3 + 2 * friends;
const OLD_READ_COST = (friends: number) => 3 + 4 * friends;

describe("friends list request budget", () => {
  for (const size of [5, 20, 50]) {
    it(`reads ${size} friends within the budget, first and again`, async () => {
      const owner = await create();
      await befriend(owner, size);
      const first = await measuredRead(owner), again = await measuredRead(owner);
      await evictDurableObject(env.PLAYERS.getByName(owner.player_id));
      const restarted = await measuredRead(owner);
      console.log(`friends=${size} first=${first.total} again=${again.total} rows_written first=${first.written} again=${again.written}`, JSON.stringify(Object.fromEntries(first.by)), JSON.stringify(Object.fromEntries(again.by)));
      // The first read makes the memo's table and row; nothing is written after that.
      expect(first.written).toBeLessThanOrEqual(4); expect(again.written).toBe(0); expect(restarted.written).toBe(0);
      expect(restarted.total).toBeLessThanOrEqual(READ_BUDGET(size));
      expect(first.friends).toBe(size); expect(again.friends).toBe(size);
      expect(first.total).toBeLessThanOrEqual(FIRST_READ_BUDGET(size));
      expect(again.total).toBeLessThanOrEqual(READ_BUDGET(size));
      // Even the cold price (a hibernated Player) stays under what every read used to cost.
      expect(first.total).toBeLessThan(OLD_READ_COST(size));
      // The list stays whole once FRIEND_CAP_50 is off again.
      await openFloor(owner);
      expect((await (await call("/v1/friends", "GET", owner, undefined, { FRIEND_CAP_50: "false" })).json<List>()).friends).toHaveLength(size);
    }, 120_000);
  }
});

const shown = async (owner: Account, overrides: Partial<Env> = {}) => {
  await openFloor(owner);
  const r = await call("/v1/friends", "GET", owner, undefined, overrides); expect(r.status).toBe(200);
  return (await r.json<List>()).friends.map(row => row.player_id).sort();
};
const block = async (by: Account, peer: Account, blocked = true) => {
  const outcome = await env.SAFETY_PROFILES.getByName(by.player_id).setBlock(by.player_id, await digest(by.device_token), peer.player_id, blocked);
  expect(outcome.ok).toBe(true);
};
const ids = (accounts: Account[]) => accounts.map(a => a.player_id).sort();

describe("the list's kept block checks", () => {
  it("hide a pair at once when either side blocks after a warm read", async () => {
    const owner = await create(), friends = await befriend(owner, 3);
    expect(await shown(owner)).toEqual(ids(friends)); expect(await shown(owner)).toEqual(ids(friends));
    await block(friends[1], owner);
    expect(await shown(owner)).toEqual(ids([friends[0], friends[2]]));
    await block(owner, friends[2]);
    expect(await shown(owner)).toEqual(ids([friends[0]]));
  });

  it("hide a pair blocked while a warm read was under way", async () => {
    const owner = await create(), friends = await befriend(owner, 3);
    await shown(owner); await shown(owner);
    // The block lands after this read already found the pair clear.
    const players = new Proxy(env.PLAYERS, { get(target, property) {
      const original = Reflect.get(target, property);
      if (property !== "getByName") return typeof original === "function" ? (...a: unknown[]) => Reflect.apply(original, target, a) : original;
      return (name: string) => {
        const stub = target.getByName(name);
        if (name !== friends[0].player_id) return stub;
        return new Proxy(stub, { get(s, method) {
          const fn = Reflect.get(s, method);
          if (method !== "friendEdge" || typeof fn !== "function") return typeof fn === "function" && typeof method === "string" && method !== "then" ? (...a: unknown[]) => Reflect.apply(fn, s, a) : fn;
          return async (...a: unknown[]) => { const edge = await Reflect.apply(fn, s, a); await block(friends[0], owner); return edge; };
        } });
      };
    } });
    expect(await shown(owner, { PLAYERS: players })).toEqual(ids([friends[1], friends[2]]));
    expect(await shown(owner)).toEqual(ids([friends[1], friends[2]]));
  });

  it("show an unblocked pair again within FRIEND_BLOCK_HIDDEN_MS", async () => {
    const owner = await create(), friends = await befriend(owner, 2);
    await shown(owner);
    await block(friends[0], owner);
    expect(await shown(owner)).toEqual(ids([friends[1]]));
    expect(await shown(owner)).toEqual(ids([friends[1]]));
    await block(friends[0], owner, false);
    const clock = vi.spyOn(Date, "now").mockReturnValue(Date.now() + 61_000);
    expect(await shown(owner)).toEqual(ids(friends));
    clock.mockRestore();
  });
});
