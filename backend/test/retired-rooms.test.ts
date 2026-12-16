import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { boardOffered, versionOffered, CHAPTERS } from "../src/v2/chapters";
import { retiredAnswer } from "../src/room-inbox";
import { fail, ok } from "../src/protocol";
import type { RoomSnapshotV2 } from "../src/v2/room";
import { withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY } from "./relay-chain";
import { countingEnv } from "./meter";

// 0.9.1: a room or duel on a level version that is no longer offered is left out of every list and removed lazily by the
// read that first sees it (retired-rooms.ts, duels/routes.ts duelsOf). Synthetic identities only.
type Account = { player_id: string; device_token: string };
const OLD = { level_id: "first-steps", level_version: 1, definition_hash: "72ddc480e0f493c983fb012ce7bfa20a9cb1984ef7263d236c11509a527df85b" };
let requestNo = 0;
async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}, base: Env = env, vars: Record<string, unknown> = {}): Promise<Response> {
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.21." + (++requestNo % 250), ...headers,
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...base, ...vars }) as Env);
}
async function account(): Promise<Account> { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); }
afterEach(async () => { await reset(); });

/** A Relay Isles@3 room with both members, its stored row then rewritten to name a version that is no longer offered. */
async function retiredRoom() {
  const host = await account(), guest = await account();
  const created = await call("/v2/rooms", "POST", host, { ...RELAY_KEY, idempotency_key: crypto.randomUUID() }); expect(created.status).toBe(200);
  const waiting = await created.json<RoomSnapshotV2>();
  expect((await call("/v2/rooms/join", "POST", guest, { invite_code: waiting.invite_code, supported_simulation_versions: JOIN_VERSIONS })).status).toBe(200);
  const stub = env.ROOMS_V2.getByName(waiting.room_id);
  await runInDurableObject(stub, (_, ctx) => {
    const state = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM room WHERE id=1").one().data);
    ctx.storage.sql.exec("UPDATE room SET data=? WHERE id=1", JSON.stringify({ ...state, ...OLD }));
  });
  return { host, guest, roomId: waiting.room_id };
}
const links = async (who: Account) => (await env.PLAYERS.getByName(who.player_id).listRooms()).map(link => link.room_id);
const rows = async (response: Response) => (await response.json<{ rooms: { room_id: string }[] }>()).rooms.map(room => room.room_id);

describe("the one offered-version check", () => {
  it("is the CHAPTERS table: every row's version is offered, the old versions are not", () => {
    for (const row of CHAPTERS) {
      expect(versionOffered(row.adapter.key.level_id, row.adapter.key.level_version)).toBe(true);
      expect(boardOffered(`${row.adapter.key.level_id}@${row.adapter.key.level_version}`)).toBe(true);
    }
    expect(versionOffered("first-steps", 1)).toBe(false);
    expect(versionOffered("relay-isles", 2)).toBe(false);
    expect(boardOffered("first-steps@1")).toBe(false);
    expect(boardOffered("nonsense")).toBe(false);
  });
  it("reads a stored or live answer as retired only for a relay room on an old version", () => {
    const projection = (id: string, version: number) => ok({ room_id: "r", chapter: { id, version }, membership: { host_id: "h", guest_id: null, you_are_host: true }, status: "your_turn" as const, revision: 0, remote_activity_sequence: 0, activity_at: null });
    expect(retiredAnswer(projection("first-steps", 1), 2)).toBe(true);
    expect(retiredAnswer(projection("first-steps", 2), 2)).toBe(false);
    expect(retiredAnswer(projection("first-steps", 1), 1)).toBe(false);
    expect(retiredAnswer(fail(409, "unsupported_chapter"), 2)).toBe(true);
    expect(retiredAnswer(fail(410, "room_retired"), 2)).toBe(true);
    expect(retiredAnswer(fail(410, "room_closed"), 2)).toBe(false);
    expect(retiredAnswer(fail(409, "other"), 2)).toBe(false);
    expect(retiredAnswer(null, 2)).toBe(false);
  });
});

describe("a room on a version that is no longer offered", () => {
  it("leaves the inbox for both members (for every client), is erased, and loses both links", async () => {
    const { host, guest, roomId } = await retiredRoom();
    for (const headers of [{}, { "X-AfterYou-Room-Inbox": "3" }] as Record<string, string>[]) expect(await rows(await call("/v1/room-inbox", "GET", host, undefined, headers))).toEqual([]);
    expect(await links(host)).not.toContain(roomId);
    // The partner's read finds the "retired" tombstone: no closed card either, and their link goes too.
    expect(await rows(await call("/v1/room-inbox", "GET", guest, undefined, { "X-AfterYou-Room-Inbox": "3" }))).toEqual([]);
    expect(await links(guest)).not.toContain(roomId);
    expect(await env.ROOMS_V2.getByName(roomId).memberRoomState(host.player_id)).toBe("gone");
    // Nothing is left to read: a second look costs the same as a player with no such room.
    expect(await rows(await call("/v1/room-inbox", "GET", host))).toEqual([]);
  });

  it("leaves the v2 room list and frees its slot of the room cap", async () => {
    const { host, guest, roomId } = await retiredRoom();
    expect(await rows(await call("/v2/rooms", "GET", host))).toEqual([]);
    expect(await links(host)).not.toContain(roomId);
    expect(await rows(await call("/v2/rooms", "GET", guest))).toEqual([]);
    expect(await links(guest)).not.toContain(roomId);
  });

  it("costs one erase and one link removal per room, once", async () => {
    const { host } = await retiredRoom();
    const counted = countingEnv(env);
    expect(await rows(await call("/v1/room-inbox", "GET", host, undefined, {}, counted.env))).toEqual([]);
    const first = counted.calls.filter(line => /ROOMS_V2\.(eraseForPlayer)|PLAYERS\.removeRoom/.test(line));
    expect(first).toEqual(["ROOMS_V2.eraseForPlayer", "PLAYERS.removeRoom"]);
    const again = countingEnv(env);
    await call("/v1/room-inbox", "GET", host, undefined, {}, again.env);
    expect(again.calls.filter(line => /ROOMS_V2|removeRoom/.test(line))).toEqual([]);
  });
});

describe("a duel pointer on a board that is no longer offered", () => {
  it("is dropped by the lobby without reading the board", async () => {
    const a = await account();
    const features = { features: ["LEADERBOARDS", "DUELS", ...CHAPTERS.map(row => row.flag)] };
    const party = env.LEADERBOARD_MEMBERS.getByName(a.player_id);
    const now = Date.now();
    await party.partyApply(a.player_id, { kind: "add_duels", refs: [{ duel_id: "d".repeat(22), board: "first-steps@1", at: now }] }, now);
    expect((await party.partyRead(now)).duels.map(ref => ref.board)).toEqual(["first-steps@1"]);
    const counted = countingEnv(env);
    const lobby = await call("/v1/duels", "GET", a, undefined, {}, counted.env, features);
    expect(lobby.status).toBe(200);
    expect((await lobby.json<{ duels: unknown[] }>()).duels).toEqual([]);
    expect((await party.partyRead(Date.now())).duels).toEqual([]);
    expect(counted.calls.filter(line => line.startsWith("LEADERBOARD_BOARDS"))).toEqual([]);
  });
});
