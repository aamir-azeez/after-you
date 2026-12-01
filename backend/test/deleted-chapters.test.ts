import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { boardKey, knownBoard } from "../src/leaderboards/boards";
import { armReplayExpiry } from "../src/v2/replay-expiry";
import type { RoomSnapshotV2 } from "../src/v2/room";
import { withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES } from "./relay-chain";

// A room, a create or a retained creation row keyed to a chapter version that no longer exists must fail cleanly: an API error,
// never a 500, a crash, or an alarm that throws and is retried forever.
type Account = { player_id: string; device_token: string };
const DELETED = [
  { level_id: "relay-isles", level_version: 2, definition_hash: "705b79d266c8acb0b94e7c9955579466654d26492455cca4b6ff27f15684b07b" },
  { level_id: "first-steps", level_version: 1, definition_hash: "72ddc480e0f493c983fb012ce7bfa20a9cb1984ef7263d236c11509a527df85b" },
  { level_id: "high-and-low", level_version: 1, definition_hash: "6aa907e802c92445745a6452c6ec0850dd8e98724e689b58a8ec82915fb08956" },
  { level_id: "rolling-home", level_version: 1, definition_hash: "a329a4713d4265dbc7073bfdb3ce2790b2048571374e53ac2b0e0623192482f3" }
] as const;
let requestNo = 0;
async function call(path: string, method = "GET", account?: Account, body?: unknown): Promise<Response> {
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.19." + (++requestNo % 250),
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...env }) as Env);
}
async function account(): Promise<Account> { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); }
const errorOf = async (response: Response) => { const body = await response.json<{ error?: { code: string } }>(); return `${response.status} ${body.error?.code}`; };
afterEach(async () => { await reset(); });

/** A Relay Isles@3 room with both members and the host's first turn played, its stored row then rewritten to name `deleted`. */
async function strandedRoom(deleted: (typeof DELETED)[number]) {
  const host = await account(), guest = await account();
  const created = await call("/v2/rooms", "POST", host, { ...RELAY_KEY, idempotency_key: crypto.randomUUID() }); expect(created.status).toBe(200);
  const waiting = await created.json<RoomSnapshotV2>();
  const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: waiting.invite_code, supported_simulation_versions: JOIN_VERSIONS }); expect(joined.status).toBe(200);
  const room = await joined.json<RoomSnapshotV2>();
  const first = await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, { base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording: RELAY_STAGES[0].a });
  expect(first.status).toBe(200);
  const stub = env.ROOMS_V2.getByName(room.room_id);
  await runInDurableObject(stub, (_, ctx) => {
    const state = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM room WHERE id=1").one().data);
    ctx.storage.sql.exec("UPDATE room SET data=? WHERE id=1", JSON.stringify({ ...state, ...deleted }));
  });
  return { host, guest, room, stub };
}

describe("a create naming a deleted chapter", () => {
  it.each(DELETED)("answers 422 unsupported_chapter for $level_id@$level_version", async key => {
    const host = await account();
    const response = await call("/v2/rooms", "POST", host, { ...key, idempotency_key: crypto.randomUUID() });
    expect(await errorOf(response)).toBe("422 unsupported_chapter");
    expect(await (await call("/v2/rooms", "GET", host)).text()).not.toContain("room_id");
  });
});

describe("a stored room keyed to a deleted chapter", () => {
  it.each(DELETED)("reads, lists, takes a turn and runs its alarm without a 500 for $level_id@$level_version", async key => {
    const { host, guest, room, stub } = await strandedRoom(key);
    // Reading the room answers an API error, and the member lists still answer, with the room marked unavailable.
    const read = await call(`/v2/rooms/${room.room_id}`, "GET", host);
    expect(await errorOf(read)).toBe("422 unsupported_chapter");
    const index = await call("/v2/rooms", "GET", host); expect(index.status, "index").toBe(200); await index.text();
    const inbox = await call("/v1/room-inbox", "GET", host); expect(inbox.status, "inbox").toBe(200);
    const inboxRows = (await inbox.json<{ rooms: { room_id: string; status: string }[] }>()).rooms;
    expect(inboxRows.filter(entry => entry.room_id === room.room_id).map(entry => entry.status)).toEqual(["unavailable"]);
    // The partner's turn is refused with an API error, never accepted on a chapter that is gone.
    const turn = await call(`/v2/rooms/${room.room_id}/turns`, "POST", guest, { base_revision: room.revision + 1, branch: room.branch, idempotency_key: crypto.randomUUID(), recording: RELAY_STAGES[0].b });
    expect(await errorOf(turn)).toBe("422 unsupported_chapter");
    // The alarm finishes with the replay clock due and the room unreadable: nothing throws, so nothing is retried forever.
    await runInDurableObject(stub, async (instance, ctx) => {
      armReplayExpiry(ctx.storage, Date.now() - 1);
      await expect((instance as unknown as { alarm(): Promise<void> }).alarm()).resolves.toBeUndefined();
    });
  });
});

describe("boards of a deleted chapter", () => {
  it.each(DELETED)("are not boards for $level_id@$level_version", key => {
    expect(knownBoard(`${key.level_id}@${key.level_version}`)).toBeNull();
    // A key outside the table never names a kept board, even when boardKey still spells one for it.
    expect(knownBoard(boardKey(key))).toBeNull();
  });
});

describe("a retained creation row from before the chapter was deleted", () => {
  const link = () => ({ room_id: "R".repeat(22), invite_code: "A".repeat(20), host: true });
  async function retry(stored: unknown) {
    const host = await account(), idempotency_key = crypto.randomUUID();
    await runInDurableObject(env.PLAYERS.getByName(host.player_id), (_, ctx) => {
      ctx.storage.sql.exec("INSERT INTO creations VALUES (?,?)", idempotency_key, JSON.stringify(stored));
    });
    const response = await call("/v2/rooms", "POST", host, { ...RELAY_KEY, idempotency_key });
    return { response, host };
  }
  it("answers a raw v2 link, as the Relay era wrote it, with a clean 409 and no room", async () => {
    const { response, host } = await retry({ api_version: 2, ...link() });
    expect(response.status).toBeLessThan(500);
    expect(await errorOf(response)).toBe("409 idempotency_version_mismatch");
    expect(await (await call("/v2/rooms", "GET", host)).text()).not.toContain("RRRRRRRR");
  });
  it("answers an intent naming the deleted chapter with a clean 409", async () => {
    const { response } = await retry({ creation_schema: 1, link: { api_version: 2, ...link() }, chapter: DELETED[0] });
    expect(response.status).toBeLessThan(500);
    expect(await errorOf(response)).toBe("409 unsupported_creation_intent");
  });
});
