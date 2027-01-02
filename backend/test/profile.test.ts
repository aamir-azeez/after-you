import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { levelOf, xpForLevel } from "../src/pollen/player-level";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { openFriendsFloor } from "./friends-floor";
import { POLLEN_CLIENT, openCostly, withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY } from "./relay-chain";
import { digest } from "../src/protocol";
import { lookText } from "../src/pollen/catalog";
import { FRIEND_OUTFIT_HEADER } from "../src/friends-routes";
import { noteClear, noteDuel, noteJourney, noteTurn, playerXp } from "../src/player-stats";
import { noteFullJourney } from "../src/pollen/wallet";
import { PUBLIC_DUELS_HEADER } from "../src/public-policy";
import { RELAY_FLAG } from "./relay-chain-key";
import { madePublicDuel } from "./public-duel";
import type { RoomSnapshotV2 } from "../src/v2/room";

// GET /v1/profile/<ref> (PROFILES) and the outfit field on GET /v1/friends rows. Synthetic ids only.
type Account = { player_id: string; device_token: string; recovery_code: string };
type Any = Record<string, any>; // eslint-disable-line @typescript-eslint/no-explicit-any
const SECRET = "synthetic-pollen-secret-for-tests-only-0004";
const BASE = ["POLLEN_EARN", "POLLEN_WARDROBE", "POLLEN_SHOP", "PLAYER_STATS", "DISPLAY_NAMES_ENABLED", "PROFILES"];
const ON = { features: BASE, POLLEN_SECRET: SECRET };
const WITH_FRUITS = { features: [...BASE, "FRUITS"], POLLEN_SECRET: SECRET };
const NO_PROFILES = { features: BASE.filter(name => name !== "PROFILES"), POLLEN_SECRET: SECRET };
const NO_STATS = { features: BASE.filter(name => name !== "PLAYER_STATS"), POLLEN_SECRET: SECRET };
const shared = env as unknown as Record<string, unknown>;
const key = () => crypto.randomUUID();
const DAY = 86_400_000, ROOM = "R".repeat(22), HASH = "ab".repeat(32);
let address = 0;

/** The Players and Rooms read their own env, which in this runtime is the shared test env. */
function configure(vars: { features: string[] }): void { shared.CONFIG = withConfig({ features: vars.features }).CONFIG; shared.POLLEN_SECRET = SECRET; }
beforeEach(() => configure(ON));
afterEach(async () => { delete shared.CONFIG; delete shared.POLLEN_SECRET; await reset(); });

const plain = (base: Env): Record<string, unknown> => { const { CONFIG: _, ...rest } = base as unknown as Record<string, unknown>; return rest; };
async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: { features: string[] } = ON, headers: Record<string, string> = POLLEN_CLIENT, base: Env = env): Promise<Response> {
  configure(vars);
  return worker.fetch(new Request("https://profile.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.94." + (++address % 250), ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...plain(base), ...openCostly(base), features: vars.features, POLLEN_SECRET: SECRET } as never) as unknown as Env);
}
async function create(): Promise<Account> { const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201); return made.json<Account>(); }
async function befriend(a: Account, b: Account): Promise<string> {
  const sent = await (await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id })).json<{ request_id: string }>();
  expect((await call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id: sent.request_id })).status).toBe(200);
  return sent.request_id;
}
async function room(host: Account, guest: Account): Promise<RoomSnapshotV2> {
  const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY });
  const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS });
  expect(joined.status).toBe(200); return joined.json<RoomSnapshotV2>();
}
const inPlayer = <T>(account: Account, work: (storage: DurableObjectStorage) => Promise<T> | T) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => work(state.storage));
const profile = (viewer: Account, ref: string, vars = ON, headers: Record<string, string> = POLLEN_CLIENT) => call("/v1/profile/" + ref, "GET", viewer, undefined, vars, headers);
const read = async (viewer: Account, ref: string, vars = ON, headers: Record<string, string> = POLLEN_CLIENT): Promise<Any> => { const r = await profile(viewer, ref, vars, headers); expect(r.status, await r.clone().text()).toBe(200); return r.json<Any>(); };
/** Buys and wears `look`, as the phone would (the items are priced as in pollen-looks.test.ts). */
async function wear(account: Account, look: Record<string, string>): Promise<void> {
  const prices: Record<string, number> = { daisy: 1000, seashell: 1000 };
  await inPlayer(account, storage => {
    noteFullJourney(storage, Date.now() + DAY, Date.now());
    storage.sql.exec("UPDATE pollen_wallet SET data=json_set(data,'$.balance',100000,'$.earned',100000) WHERE id=1");
  });
  for (const id of Object.values(look)) expect((await call("/v1/pollen/spend", "POST", account, { schema_version: 1, idempotency_key: key(), kind: "item", id, expected_cost: prices[id] })).status).toBe(200);
  expect((await call("/v1/pollen/equip", "POST", account, { schema_version: 1, idempotency_key: key(), revision: Date.now(), look })).status).toBe(200);
}
/** Gives `account` the stats a few turns, clears and duels would: 3 clears of relay-isles, 1 of first-steps, 4 duels with 3 wins, a Full Journey. */
async function play(account: Account): Promise<void> {
  const now = Date.UTC(2026, 11, 13, 9);
  await inPlayer(account, storage => {
    noteTurn(storage, { room_id: ROOM, recording_hash: HASH, ticks: 900 }, now, { level_id: "relay-isles", run_ticks: 1500 });
    for (const n of ["B", "C"]) noteClear(storage, { room_id: n.repeat(22), level_id: "relay-isles", run_ticks: 1200 + (n === "B" ? 0 : 50) }, now);
    noteClear(storage, { room_id: "D".repeat(22), level_id: "first-steps", run_ticks: 700 }, now);
    for (const [id, won] of [["d1", true], ["d2", true], ["d3", false], ["d4", true]] as const) noteDuel(storage, { duel_id: id, won }, now);
    noteFullJourney(storage, now + 40 * DAY, now); noteJourney(storage, now);
  });
}
const keysOf = (value: unknown): string[] => value !== null && typeof value === "object" ? Object.entries(value).flatMap(([k, v]) => [k, ...keysOf(v)]) : [];

const OTHERS = ["best", "display_name", "duels", "favourite_level", "full_journey_since", "level", "outfit", "own", "record", "schema_version", "time_ticks", "username", "win_percent"];
const OWN_ONLY = ["fruits_earned", "games", "pollen_earned", "solo_games", "xp_into_level"];

describe("the profile read", () => {
  it("answers as before while PROFILES is off", async () => {
    const a = await create();
    for (const ref of ["me", "x".repeat(22)]) expect((await profile(a, ref, NO_PROFILES)).status, ref).toBe(404);
    expect((await profile(a, "me")).status).toBe(200);
  });
  it("shows a player their own profile with the figures only they see, and Fruits only while Fruits show", async () => {
    const a = await create(); await play(a);
    const mine = await read(a, "me");
    expect(Object.keys(mine).filter(k => !OWN_ONLY.includes(k)).sort()).toEqual(OTHERS);
    expect(mine).toMatchObject({ own: true, games: 4, solo_games: 0, time_ticks: 900, duels: 4, win_percent: 75, favourite_level: "relay-isles", full_journey_since: "2026-12", best: { "relay-isles": 1200, "first-steps": 700 }, level: null, xp_into_level: null, pollen_earned: expect.any(Number) });
    expect(mine).not.toHaveProperty("fruits_earned");
    expect(await read(a, "me", WITH_FRUITS)).toHaveProperty("fruits_earned", 0);
    // Fruits hide from an app that is too old for the shop, whatever the server flag says.
    expect(await read(a, "me", WITH_FRUITS, {})).not.toHaveProperty("fruits_earned");
  });
  it("shows the ability pack a player reported, only for an owned ability and only while abilities are on", async () => {
    const a = await create(), b = await create(); await befriend(a, b); await wear(b, { hat: "daisy" });
    const ABILITIES = { ...ON, features: [...BASE, "ABILITIES_ENABLED"] };
    const report = (back: unknown, revision = Date.now(), vars = ABILITIES) => call("/v1/pollen/back", "POST", b, { schema_version: 1, revision, back }, vars);
    expect((await report("sleep:1", Date.now(), ON)).status).toBe(503);
    expect((await report("sleep:2")).status).toBe(403);
    expect((await report("nothing:1")).status).toBe(400);
    await inPlayer(b, storage => { storage.sql.exec("UPDATE pollen_wallet SET data=json_set(data,'$.balance',100000) WHERE id=1"); });
    expect((await call("/v1/pollen/spend", "POST", b, { schema_version: 1, idempotency_key: key(), kind: "ability", id: "sleep:2", expected_cost: 10000, xp: 20 }, ABILITIES)).status).toBe(200);
    expect((await report("sleep:1")).status).toBe(200);
    // The wallet read tells the phone which pack is shown, so it notices one to report again.
    const shown = async (vars: typeof ABILITIES | typeof ON) => (await (await call("/v1/pollen", "GET", b, undefined, vars)).json<{ wardrobe: { back?: string } }>()).wardrobe.back;
    expect(await shown(ABILITIES)).toBe("sleep:1");
    expect(await shown(ON)).toBeUndefined();
    const seen = await read(a, b.player_id, ABILITIES);
    expect(seen.outfit).toEqual({ h: (await digest(lookText({ hat: "daisy" }))).slice(0, 8), ids: { hat: "daisy", back: "sleep:1" } });
    expect((await read(a, b.player_id, ON)).outfit.ids).toEqual({ hat: "daisy" });
    // One of the second set goes away as soon as its switch is off, before the phone reports again.
    const SECOND = { ...ABILITIES, features: [...ABILITIES.features, "BACK_ITEMS"] };
    expect((await call("/v1/pollen/spend", "POST", b, { schema_version: 1, idempotency_key: key(), kind: "ability", id: "fishingrod:1", expected_cost: 5000 }, SECOND)).status).toBe(200);
    expect((await report("fishingrod:1", Date.now() + 3, SECOND)).status).toBe(200);
    expect((await read(a, b.player_id, SECOND)).outfit.ids).toEqual({ hat: "daisy", back: "fishingrod:1" });
    expect((await read(a, b.player_id, ABILITIES)).outfit.ids).toEqual({ hat: "daisy" });
    expect((await report("", Date.now() + 5)).status).toBe(200);
    expect((await read(a, b.player_id, ABILITIES)).outfit.ids).toEqual({ hat: "daisy" });
  });
  it("shows a friend only what others see, with the favourite level and worn look, and never a money amount, purchase or partner", async () => {
    const a = await create(), b = await create(); await befriend(a, b); await play(b); await wear(b, { hat: "daisy" });
    await inPlayer(b, storage => { storage.sql.exec("UPDATE pollen_wallet SET data=json_set(data,'$.earned',777000) WHERE id=1"); });
    const seen = await read(a, b.player_id, WITH_FRUITS);
    expect(Object.keys(seen).sort()).toEqual(OTHERS);
    expect(seen).toMatchObject({ own: false, duels: 4, win_percent: 75, favourite_level: "relay-isles", best: { "relay-isles": 1200, "first-steps": 700 }, time_ticks: 900, full_journey_since: "2026-12" });
    expect(seen.outfit).toEqual({ h: (await digest(lookText({ hat: "daisy" }))).slice(0, 8), ids: { hat: "daisy" } });
    const text = JSON.stringify(seen);
    for (const word of ["usd", "spent", "price", "purchase", "money", "partner", "777000", b.player_id, a.player_id]) expect(text, word).not.toContain(word);
    expect(keysOf(seen).filter(k => /usd|spent|cents|price|partner|purchase|player_id/.test(k))).toEqual([]);
    expect(Object.keys(await read(b, "me")).some(k => /usd|spent|cents|price|partner|purchase|player_id/.test(k))).toBe(false);
  });
  it("fills level and the XP into it from the stats row only while PLAYER_LEVELS is on", async () => {
    const a = await create(), b = await create(); await befriend(a, b);
    let xp = 0;
    await inPlayer(a, storage => { noteClear(storage, { room_id: "E".repeat(22), level_id: "relay-isles", run_ticks: 1200 }, Date.now(), true); xp = playerXp(storage).xp; });
    expect(xp).toBeGreaterThan(0);
    const LEVELS = { features: [...BASE, "PLAYER_LEVELS"], POLLEN_SECRET: SECRET };
    const level = levelOf(xp);
    expect(await read(a, "me", LEVELS)).toMatchObject({ level, xp_into_level: xp - xpForLevel(level) });
    expect(await read(b, a.player_id, LEVELS)).toMatchObject({ level });
    expect(await read(b, a.player_id, LEVELS)).not.toHaveProperty("xp_into_level");
    expect(await read(a, "me")).toMatchObject({ level: null, xp_into_level: null });
  });
  it("shows a full month only (no day) and a null for a player who never had Full Journey or played", async () => {
    const a = await create(), b = await create(); await befriend(a, b);
    expect(await read(a, b.player_id)).toMatchObject({ full_journey_since: null, time_ticks: 0, duels: 0, win_percent: null, favourite_level: null, best: {}, outfit: { ids: {} }, record: null });
  });
  it("reads the stats as null while PLAYER_STATS is off", async () => {
    const a = await create();
    expect(await read(a, "me", NO_STATS)).toMatchObject({ time_ticks: null, duels: null, win_percent: null, best: {}, games: null });
  });
  it("gives 404 for anyone who is not a friend, an open request or a seat the viewer shares", async () => {
    const a = await create(), b = await create(), c = await create();
    const sent = await (await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id })).json<{ request_id: string }>();
    for (const ref of [c.player_id, "x".repeat(22), "nope", "duel:relay-isles@3:" + "a".repeat(32) + ":0", `room:${ROOM}:host`, `room:${ROOM}:guest`]) expect((await profile(a, ref)).status, ref).toBe(404);
    // A request still waiting reads both ways (profile_refs_version 1), but only that one pair's.
    expect((await profile(b, a.player_id)).status).toBe(200);
    expect((await profile(a, b.player_id)).status).toBe(200);
    expect((await profile(c, a.player_id)).status).toBe(404);
    expect((await call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id: sent.request_id })).status).toBe(200);
    expect((await profile(b, a.player_id)).status).toBe(200);
    expect((await call("/v1/profile/" + b.player_id, "POST", a, {})).status).toBe(405);
  });
  it("sends a friend request from a room ref without returning the id, and refuses a block, a self ref and a duel seat", async () => {
    const host = await create(), guest = await create(); const made = await room(host, guest);
    const ref = `room:${made.room_id}:guest`;
    const sent = await call(`/v1/profile/${ref}/friend`, "POST", host, { schema_version: 1 });
    expect(sent.status).toBe(200); expect(await sent.json()).toEqual({ schema_version: 1, sent: true });
    const incoming = await (await call("/v1/friends", "GET", guest)).json<{ friends: { player_id: string; status: string }[] }>();
    expect(incoming.friends.some(row => row.player_id === host.player_id && row.status === "incoming")).toBe(true);
    // The asker's own list hides the request until it is accepted, so the id stays here.
    expect(JSON.stringify(await (await call("/v1/friends", "GET", host)).json())).not.toContain(guest.player_id);
    for (const bad of ["me", "duel:relay-isles@3:" + "a".repeat(32) + ":0", `room:${made.room_id}:host`]) expect((await call(`/v1/profile/${bad}/friend`, "POST", host, { schema_version: 1 })).status, bad).toBe(404);
    expect((await call(`/v1/profile/${ref}/friend`, "GET", host)).status).toBe(405);
  });
  it("names a room partner by role and never returns their id", async () => {
    const host = await create(), guest = await create(), other = await create(); const made = await room(host, guest);
    await play(guest);
    const seen = await read(host, `room:${made.room_id}:guest`);
    expect(seen).toMatchObject({ own: false, duels: 4 });
    expect(JSON.stringify(seen)).not.toContain(guest.player_id);
    expect((await profile(host, `room:${made.room_id}:host`)).status).toBe(404);
    expect((await profile(other, `room:${made.room_id}:host`)).status).toBe(404);
    expect((await profile(guest, `room:${made.room_id}:host`)).status).toBe(200);
  });
  it("gives 404 when either side blocked the other, for a friend and for a room partner", async () => {
    const a = await create(), b = await create(); await befriend(a, b); const made = await room(a, b);
    for (const ref of [(x: Account) => (x === a ? b : a).player_id, (x: Account) => `room:${made.room_id}:${x === a ? "guest" : "host"}`]) {
      expect((await profile(a, ref(a))).status).toBe(200); expect((await profile(b, ref(b))).status).toBe(200);
    }
    await env.SAFETY_PROFILES.getByName(a.player_id).setBlock(a.player_id, await digest(a.device_token), b.player_id, true);
    for (const ref of [(x: Account) => (x === a ? b : a).player_id, (x: Account) => `room:${made.room_id}:${x === a ? "guest" : "host"}`]) {
      expect((await profile(a, ref(a))).status).toBe(404); expect((await profile(b, ref(b))).status).toBe(404);
    }
    expect((await profile(a, "me")).status).toBe(200);
  });
  it("names a duel seat the viewer sits in and gives 404 for one they do not", async () => {
    const host = await create(), guest = await create(), outsider = await create();
    const features = [...BASE, "LEADERBOARDS", "DUELS", "PUBLIC_DUELS", RELAY_FLAG], vars = { features, POLLEN_SECRET: SECRET };
    for (const account of [host, guest, outsider]) {
      const knows = { [PUBLIC_DUELS_HEADER]: "1", ...POLLEN_CLIENT };
      const { terms_version } = await (await call("/v1/safety/terms", "GET", account, undefined, vars, knows)).json<{ terms_version: string }>();
      expect((await call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, vars, knows)).status).toBe(200);
    }
    const made = { duel: await madePublicDuel([host.player_id, guest.player_id], "relay-isles@3", false) };
    await play(host);
    const ref = (seat: number) => `duel:relay-isles@3:${made.duel.duel_id}:${seat}`;
    const seen = await read(guest, ref(0), vars);
    expect(seen).toMatchObject({ own: false, duels: 4 });
    expect(JSON.stringify(seen)).not.toContain(host.player_id);
    for (const [viewer, seat] of [[guest, 2], [guest, 1], [guest, 3], [outsider, 0], [outsider, 2]] as const) expect((await profile(viewer, ref(seat), vars)).status, `${viewer === guest ? "guest" : "outsider"} ${seat}`).toBe(404);
    await env.SAFETY_PROFILES.getByName(host.player_id).setBlock(host.player_id, await digest(host.device_token), guest.player_id, true);
    expect((await profile(guest, ref(0), vars)).status).toBe(404);
  });
});

describe("the outfit field on friends rows", () => {
  const rows = async (viewer: Account, headers: Record<string, string>, vars = ON) => {
    // The list has its own 30 second floor; tests read it as a fresh phone would after it.
    await openFriendsFloor(viewer.player_id);
    const r = await call("/v1/friends", "GET", viewer, undefined, vars, headers); const t = await r.text(); expect(r.status, t).toBe(200); return (JSON.parse(t) as { friends: Any[] }).friends; };
  it("goes only to phones that send the header, on friends and requests, in the shape the phone checks", async () => {
    const a = await create(), b = await create(), c = await create(); await befriend(a, b); await wear(b, { hat: "daisy" });
    await wear(c, { hat: "seashell" });
    await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: c.player_id });
    expect((await rows(a, {})).every(row => !("outfit" in row))).toBe(true);
    const asked = await rows(a, { [FRIEND_OUTFIT_HEADER]: "1" });
    const accepted = asked.find(row => row.player_id === b.player_id)!, waiting = asked.find(row => row.player_id === c.player_id)!;
    expect(Object.keys(accepted.outfit).sort()).toEqual(["h", "ids"]);
    expect(accepted.outfit.h).toMatch(/^[0-9a-f]{8}$/);
    expect(accepted.outfit).toEqual({ h: (await digest(lookText({ hat: "daisy" }))).slice(0, 8), ids: { hat: "daisy" } });
    // A request sent shows the other player's real look too, not a stand-in picture.
    expect(waiting.status).toBe("outgoing");
    expect(waiting.outfit).toEqual({ h: (await digest(lookText({ hat: "seashell" }))).slice(0, 8), ids: { hat: "seashell" } });
    expect(Object.keys(accepted).length).toBe(Object.keys((await rows(a, {})).find(row => row.player_id === b.player_id)!).length + 1);
    // Any other value is no ask, and the flag set decides nothing: the header alone opts in.
    expect((await rows(a, { [FRIEND_OUTFIT_HEADER]: "0" })).some(row => "outfit" in row)).toBe(false);
    expect((await rows(a, { [FRIEND_OUTFIT_HEADER]: "1" }, NO_PROFILES)).find(row => row.player_id === b.player_id)).toHaveProperty("outfit");
  });
  it("gives a friend in the default look the hash of an empty look", async () => {
    const a = await create(), b = await create(); await befriend(a, b);
    expect((await rows(a, { [FRIEND_OUTFIT_HEADER]: "1" }))[0].outfit).toEqual({ h: (await digest("{}")).slice(0, 8), ids: {} });
  });
});

describe("the profiles capability", () => {
  it("advertises profiles_version 1 on /v2/capabilities only while PROFILES is on", async () => {
    const a = await create();
    const off = await (await call("/v2/capabilities", "GET", a, undefined, NO_PROFILES)).json<Any>();
    expect(off).not.toHaveProperty("profiles_version"); expect(off).not.toHaveProperty("friend_report_version"); expect(off).not.toHaveProperty("seat_report_version"); expect(off).not.toHaveProperty("profile_refs_version"); expect(off).not.toHaveProperty("profile_friend_version");
    const on = await (await call("/v2/capabilities", "GET", a, undefined, ON)).json<Any>();
    expect(on.profiles_version).toBe(1); expect(on.friend_report_version).toBe(1); expect(on.seat_report_version).toBe(1); expect(on.profile_refs_version).toBe(1); expect(on.profile_friend_version).toBe(1);
  });
});
