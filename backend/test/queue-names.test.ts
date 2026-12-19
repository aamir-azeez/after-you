import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { RELAY_FLAG } from "./relay-chain";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { PUBLIC_DUELS_HEADER } from "../src/public-policy";
import { DISPLAY_NAMES_HEADER } from "../src/display-names";
import { NAME_DEFAULT_HEADER } from "../src/leaderboards/routes";
import { ensureTables } from "../src/lazy-storage";
import { POLLEN_CLIENT, configJson } from "./config";

/**
 * Names between players the match queue brings together (duels/public-routes.ts seenName): a friend always sees a
 * friend's name, a stranger sees it only while the player shows it to players they don't know, and the name choice is
 * on by default for a player who never chose (leaderboards/member.ts name_unset). Synthetic identities only.
 */
type Account = { player_id: string; device_token: string };
type Shown = { state: string; match?: { room_id: string; duel_id: string; members: string[]; partner_name?: string } };
const SECRET = "synthetic-pollen-secret-for-tests-only-0011";
const RELAY = "relay-isles@3";
const ON = { CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS", "DISPLAY_NAMES_ENABLED", RELAY_FLAG] }), POLLEN_SECRET: SECRET };
const NAMES = { [DISPLAY_NAMES_HEADER]: "1" };
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://names.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env }, ON) as Env);
}
async function ok<T = Record<string, unknown>>(response: Promise<Response>, status = 200): Promise<T> {
  const answer = await response, text = await answer.text();
  expect(answer.status, text).toBe(status);
  return JSON.parse(text) as T;
}
async function player(name: string, show: boolean | null): Promise<Account> {
  const account = await ok<Account>(call("/v1/identity", "POST", undefined, {}), 201);
  const knows = { [PUBLIC_DUELS_HEADER]: "1" };
  const { terms_version } = await ok<{ terms_version: string }>(call("/v1/safety/terms", "GET", account, undefined, knows));
  await ok(call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, knows));
  await ok(call("/v1/profile/name", "PUT", account, { schema_version: 1, display_name: name, revision: Date.now() }));
  if (show !== null) await ok(call("/v1/leaderboards/me", "PUT", account, { schema_version: 1, show_name: show }));
  return account;
}
async function befriend(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
}
const join = (account: Account, mode: "friend" | "duel") => ok<{ entries: Shown[] }>(call(`/v1/queue/${mode}`, "POST", account, { schema_version: 1, idempotency_key: crypto.randomUUID(), levels: [RELAY] }));
const card = async (account: Account, mode: "friend" | "duel") => (await ok<{ entries: Shown[] }>(call(`/v1/queue/${mode}/me`, "GET", account))).entries[0]!.match!;
type Seen = { card: NonNullable<Shown["match"]>; room: string; list: string };
/** What each of a friend queue pair sees of the other: the match card, the room read and the room inbox, all asking for names. */
async function friendRoom(a: Account, b: Account): Promise<[Seen, Seen]> {
  await join(a, "friend");
  const made = await join(b, "friend");
  expect(made.entries[0]!.state).toBe("matched");
  const seen = async (account: Account): Promise<Seen> => {
    const shown = await card(account, "friend");
    return { card: shown, room: await (await call(`/v2/rooms/${shown.room_id}`, "GET", account, undefined, NAMES)).text(), list: await (await call("/v1/room-inbox", "GET", account, undefined, NAMES)).text() };
  };
  return [await seen(a), await seen(b)];
}
const nameIn = (text: string) => (JSON.parse(text) as { partner_name?: unknown }).partner_name;
const listName = (text: string) => (JSON.parse(text) as { rooms: { partner_name?: unknown }[] }).rooms[0]?.partner_name;

// The rooms read the flags from their own env, so the test's CONFIG goes there too.
const shared = env as unknown as Record<string, unknown>;
let config: unknown;
beforeEach(async () => { config = shared.CONFIG; shared.CONFIG = ON.CONFIG; shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); });
afterEach(async () => { shared.CONFIG = config; delete shared.POLLEN_SECRET; await reset(); }, 30_000);

describe("names in a queue match", () => {
  it("two friends who both show their name, matched by the friend queue, see each other by id and name", async () => {
    const [a, b] = [await player("Juniper", true), await player("Kite", true)];
    await befriend(a, b);
    const [seenA, seenB] = await friendRoom(a, b);
    expect(seenA.card.members).toContain(b.player_id);
    expect(seenB.card.members).toContain(a.player_id);
    expect(nameIn(seenA.room)).toBe("Kite");
    expect(nameIn(seenB.room)).toBe("Juniper");
    expect(listName(seenA.list)).toBe("Kite");
    expect(listName(seenB.list)).toBe("Juniper");
  });

  it("two friends who don't show their name to strangers still see each other's name", async () => {
    const [a, b] = [await player("Juniper", false), await player("Kite", false)];
    await befriend(a, b);
    const [seenA, seenB] = await friendRoom(a, b);
    expect(nameIn(seenA.room)).toBe("Kite");
    expect(nameIn(seenB.room)).toBe("Juniper");
    expect(seenA.card.members).toContain(b.player_id);
  });

  it("two strangers: the one who shows is named to the other, the anonymous one never, and no id crosses", async () => {
    const [shows, hides] = [await player("Juniper", true), await player("Kite", false)];
    const [seenShows, seenHides] = await friendRoom(shows, hides);
    // The anonymous player's partner sees no name anywhere (the phone draws its generated name for the stand-in).
    expect(nameIn(seenShows.room)).toBeUndefined();
    expect(listName(seenShows.list)).toBeUndefined();
    expect(seenShows.card.partner_name).toBeUndefined();
    // The one who shows is named on the card, the room read and the list.
    expect(nameIn(seenHides.room)).toBe("Juniper");
    expect(listName(seenHides.list)).toBe("Juniper");
    expect(seenHides.card.partner_name).toBe("Juniper");
    for (const [seen, other] of [[seenShows, hides], [seenHides, shows]] as const) {
      for (const text of [JSON.stringify(seen.card), seen.room, seen.list]) expect(text).not.toContain(other.player_id);
    }
    for (const text of [seenShows.room, seenShows.list, JSON.stringify(seenShows.card)]) expect(text).not.toContain("Kite");
  });

  it("a stranger who never touched the choice is not named until a phone that knows the default reads it", async () => {
    const [named, fresh] = [await player("Juniper", true), await player("Kite", null)];
    const [seenNamed] = await friendRoom(named, fresh);
    expect(nameIn(seenNamed.room)).toBeUndefined();
  });

  it("a friend in a duel from the queue is seen by id; strangers in it are not", async () => {
    const [a, b, c, d] = [await player("Ash", false), await player("Birch", false), await player("Cedar", false), await player("Daisy", false)];
    await befriend(a, c);
    for (const account of [a, b, c]) await join(account, "duel");
    const made = await join(d, "duel");
    const duelId = made.entries[0]!.match!.duel_id;
    expect(duelId).toMatch(/^[a-f0-9]{32}$/);
    const view = await (await call(`/v1/duels/${RELAY}/${duelId}`, "GET", a)).text();
    expect(view).toContain(c.player_id);
    expect(view).not.toContain(b.player_id);
    expect(view).not.toContain(d.player_id);
    const strangers = await (await call(`/v1/duels/${RELAY}/${duelId}`, "GET", b)).text();
    for (const other of [a, c, d]) expect(strangers).not.toContain(other.player_id);
  }, 60_000);
});

describe("the name choice's default", () => {
  const read = (account: Account, knows: boolean) => ok<{ show_name: boolean }>(call("/v1/leaderboards/me", "GET", account, undefined, knows ? { [NAME_DEFAULT_HEADER]: "1" } : {}));
  const fresh = () => ok<Account>(call("/v1/identity", "POST", undefined, {}), 201);

  it("is on for a player who never chose, once a phone that knows the default reads it; an older phone reads it as held", async () => {
    const account = await fresh();
    expect((await read(account, false)).show_name).toBe(false);
    expect((await read(account, true)).show_name).toBe(true);
    expect((await read(account, false)).show_name).toBe(true);
  });

  it("keeps a switch turned off, a first choice of off, and a row from before the default", async () => {
    const off = await fresh();
    await ok(call("/v1/leaderboards/me", "PUT", off, { schema_version: 1, show_name: false }));
    expect((await read(off, true)).show_name).toBe(false);
    const toggled = await fresh();
    await ok(call("/v1/leaderboards/me", "PUT", toggled, { schema_version: 1, show_name: true }));
    expect((await read(toggled, true)).show_name).toBe(true);
    const legacy = await fresh();
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(legacy.player_id), async (instance, state) => {
      ensureTables(instance);
      state.storage.sql.exec("INSERT OR REPLACE INTO lb_member VALUES (1,?)", JSON.stringify({ schema_version: 1, show_name: false, boards: [], revision: 3 }));
    });
    expect((await read(legacy, true)).show_name).toBe(false);
  });
});
