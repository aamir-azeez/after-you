import { env } from "cloudflare:workers";
import { evictDurableObject, reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { withConfig } from "./config";
import worker from "../src/index";
import type { Outcome } from "../src/protocol";
import { RELAY_KEY } from "./relay-chain";
import type { PortableSnapshot } from "../src/snapshot";
import type { RoomSnapshotV2 } from "../src/v2/room";

type Account = { player_id: string; device_token: string };
const commit = "8".repeat(40);
let address = 0;
function value<T>(result: Outcome<T>): T { if (!result.ok) throw new Error(result.code); return result.value; }
async function call(path: string, method: string, owner?: Account, body?: unknown): Promise<Response> {
  const configured: Env = withConfig({ ...env });
  return worker.fetch(new Request("https://after-you.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.19.12." + ++address,
      ...(owner ? { "X-Player-Id": owner.player_id, Authorization: "Bearer " + owner.device_token } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body)
  }), configured);
}
async function account(): Promise<Account> {
  const response = await call("/v1/identity", "POST", undefined, {});
  expect(response.status).toBe(201); return response.json<Account>();
}
function archive(serialized: string): PortableSnapshot { return JSON.parse(serialized) as PortableSnapshot; }
function creations(serialized: string) { return archive(serialized).payload.tables.find(table => table.name === "creations")!.rows; }

afterEach(async () => { await reset(); });

describe("creation intent retention", () => {
  it("retries Relay Isles@3 after a lost reply and eviction, preserving the exact intent through both archives", async () => {
    const host = await account(), key = crypto.randomUUID();
    const body = { ...RELAY_KEY, idempotency_key: key };
    const made = await call("/v2/rooms", "POST", host, body);
    expect(made.status).toBe(200);
    // Deliberately discard the reply. Recover only from the same saved request
    // and durable server state, as a client with a lost Create response must.
    await made.text();
    const player = env.PLAYERS.getByName(host.player_id), links = await player.listRooms();
    expect(links).toHaveLength(1);
    const link = links[0], room = env.ROOMS_V2.getByName(link.room_id);
    expect(link).toMatchObject({ host: true, api_version: 2 });
    const before = value(await room.snapshot(host.player_id));
    const playerArchive = value(await player.exportSnapshot(commit));
    const row = creations(playerArchive).find(row => row.request_key === key)!;
    const expectedIntent = { creation_schema: 1, link, chapter: RELAY_KEY };
    expect(row.data).toBe(JSON.stringify(expectedIntent));
    expect(archive(playerArchive).payload.format_version).toBe(3);

    await evictDurableObject(player); await evictDurableObject(room);
    const retried = await call("/v2/rooms", "POST", host, body);
    expect(retried.status).toBe(200);
    expect(await retried.json<RoomSnapshotV2>()).toEqual(before);
    expect(archive(value(await player.exportSnapshot(commit))).payload.tables).toEqual(archive(playerArchive).payload.tables);
    // The chapter takes no other rules than its own pin, so a request naming one is refused and changes nothing.
    const mismatched = await call("/v2/rooms", "POST", host, { ...RELAY_KEY, idempotency_key: key, simulation_version: 8 });
    expect(mismatched.status).toBe(422);
    expect(await mismatched.json()).toMatchObject({ error: { code: "unsupported_simulation_version" } });
    expect(await player.listRooms()).toEqual(links);
    expect(value(await room.snapshot(host.player_id))).toEqual(before);
    expect(archive(value(await player.exportSnapshot(commit))).payload.tables).toEqual(archive(playerArchive).payload.tables);

    const roomArchive = value(await room.exportSnapshot(commit));
    const restoredPlayer = env.PLAYERS.get(env.PLAYERS.newUniqueId());
    const restoredRoom = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId());
    expect(await restoredPlayer.restoreSnapshot(playerArchive, host.player_id)).toMatchObject({ ok: true });
    expect(await restoredRoom.restoreSnapshot(roomArchive, before.room_id)).toMatchObject({ ok: true });
    await evictDurableObject(restoredPlayer); await evictDurableObject(restoredRoom);
    expect(archive(value(await restoredPlayer.exportSnapshot(commit))).payload.tables).toEqual(archive(playerArchive).payload.tables);
    expect(archive(value(await restoredRoom.exportSnapshot(commit))).payload.tables).toEqual(archive(roomArchive).payload.tables);
    expect(value(await restoredPlayer.chapterCreation(key, RELAY_KEY))).toEqual(expectedIntent);
    // These are actual restored binding calls; public HTTP retry was exercised
    // above against the canonical named objects, not a fake restored router.
    const retained = value(await restoredPlayer.reserveChapterRoom(key,
      { ...link, room_id: "x".repeat(22), invite_code: "E".repeat(20) }, RELAY_KEY));
    expect(retained).toEqual(expectedIntent);
    expect(value(await restoredRoom.initialize(retained.link.room_id, host.player_id,
      retained.link.invite_code, retained.chapter))).toEqual(before);
    expect(archive(value(await restoredPlayer.exportSnapshot(commit))).payload.tables).toEqual(archive(playerArchive).payload.tables);
    expect(archive(value(await restoredRoom.exportSnapshot(commit))).payload.tables).toEqual(archive(roomArchive).payload.tables);
  });
});
