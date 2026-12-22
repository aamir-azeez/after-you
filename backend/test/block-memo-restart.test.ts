import { env } from "cloudflare:workers";
import { evictDurableObject, reset } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import { openFriendsFloor } from "./friends-floor";
import { digest } from "../src/protocol";
import type { Player } from "../src/player";
import { SafetyProfile } from "../src/safety";
import { UnblockedPairMemo } from "../src/v2/block-memo";
import { call, relayPair, type Account } from "./history-http";
import { runInDurableObject } from "./room-objects";
import { RELAY_STAGES } from "./relay-chain";

// The block memos are stored (Player: safety token and friends checks; RoomV2: the pair last found unblocked), so
// these pin the player safety rule across eviction and restore: a stored memo only ever costs an extra check.

afterEach(async () => { vi.restoreAllMocks(); await reset(); });
type Room = { room_id: string; revision: number; branch: number };
const code = async (response: Response) => response.status === 200 ? "200" : `${response.status} ${(await response.json<{ error: { code: string } }>()).error.code}`;
const poll = (who: Account, room: Room) => call(`/v2/rooms/${room.room_id}`, "GET", who);
/** Wakes each object first: one that is not running cannot be evicted. */
async function restart(stub: DurableObjectStub): Promise<void> {
  await runInDurableObject(stub as DurableObjectStub<Player>, () => undefined);
  await evictDurableObject(stub);
}
const evict = async (players: Account[], room?: Room) => {
  for (const who of players) await restart(env.PLAYERS.getByName(who.player_id));
  if (room) await restart(env.ROOMS_V2.getByName(room.room_id));
};
const block = async (by: Account, peer: Account) => {
  expect((await env.SAFETY_PROFILES.getByName(by.player_id).setBlock(by.player_id, await digest(by.device_token), peer.player_id, true)).ok).toBe(true);
};
async function befriended() {
  const made = await relayPair(), { host, guest } = made;
  const sent = await (await call("/v1/friends/request", "POST", host, { schema_version: 1, friend_code: guest.player_id })).json<{ request_id: string }>();
  expect((await call("/v1/friends/accept", "POST", guest, { schema_version: 1, player_id: host.player_id, request_id: sent.request_id })).status).toBe(200);
  return made;
}
async function friends(who: Account): Promise<string[]> {
  await openFriendsFloor(who.player_id);
  const response = await call("/v1/friends", "GET", who); expect(response.status).toBe(200);
  return (await response.json<{ friends: { player_id: string }[] }>()).friends.map(row => row.player_id);
}
/** Every path a blocked pair must be refused on, for one member. */
async function refused(who: Account, room: Room): Promise<string[]> {
  const path = `/v2/rooms/${room.room_id}`;
  return [await code(await poll(who, room)), await code(await call(`${path}/presence`, "GET", who)), await code(await call(`${path}/redo`, "GET", who)),
    await code(await call(`${path}/turns`, "POST", who, { base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording: RELAY_STAGES[0].a }))];
}
const BLOCKED = Array<string>(4).fill("403 player_blocked");
/** Both members' rooms and friends lists, warm, so every memo is stored. */
async function warm(host: Account, guest: Account, room: Room): Promise<void> {
  for (const who of [host, guest]) {
    expect(await code(await poll(who, room))).toBe("200");
    expect(await friends(who)).toHaveLength(1);
  }
}

describe("stored block memos", () => {
  for (const blocker of ["host", "guest"] as const) {
    for (const evicted of ["nothing", "players", "room", "everything"] as const) {
      it(`refuse both members at once after the ${blocker} blocks, with ${evicted} evicted before and after`, async () => {
        const { host, guest, room } = await befriended();
        await warm(host, guest, room);
        const drop = () => evict(evicted === "players" || evicted === "everything" ? [host, guest] : [], evicted === "room" || evicted === "everything" ? room : undefined);
        await drop();
        await block(blocker === "host" ? host : guest, blocker === "host" ? guest : host);
        await drop();
        for (const who of [host, guest]) {
          expect(await refused(who, room)).toEqual(BLOCKED);
          expect(await friends(who)).toEqual([]);
        }
        await evict([host, guest], room);
        for (const who of [host, guest]) { expect(await refused(who, room)).toEqual(BLOCKED); expect(await friends(who)).toEqual([]); }
      });
    }
  }

  it("are used after a restart when nothing was blocked, and a block then replaces the stored token", async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    const stored = (who: Account) => runInDurableObject(env.PLAYERS.getByName(who.player_id), (_, ctx) => JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM block_memo WHERE id=1").one().data) as { token: string; clear: unknown[] });
    const before = await stored(host);
    await evict([host, guest], room);
    const checks = vi.spyOn(SafetyProfile.prototype, "hasBlocked"), lists = vi.spyOn(SafetyProfile.prototype, "blocks");
    for (const who of [host, guest]) { expect(await code(await poll(who, room))).toBe("200"); expect(await friends(who)).toHaveLength(1); }
    expect([checks.mock.calls.length, lists.mock.calls.length]).toEqual([0, 0]);
    expect((await stored(host)).token).toBe(before.token);
    await block(guest, host);
    const after = await stored(host);
    expect(after.token).not.toBe(before.token);
    expect(after.clear).toEqual([]);
  });

  it("refuse after a restored block list, with every object restarted", async () => {
    const { host, guest, room } = await befriended(), profile = env.SAFETY_PROFILES.getByName(guest.player_id);
    await block(guest, host);
    const archive = await profile.exportSnapshot(guest.player_id);
    await runInDurableObject(profile, (_, ctx) => { ctx.storage.sql.exec("DELETE FROM safety_profile"); });
    // Unblocked for a moment, and remembered as such.
    await warm(host, guest, room);
    await evict([host, guest], room);
    expect(await profile.restoreSnapshot(guest.player_id, archive)).toMatchObject({ ok: true });
    await evict([host, guest], room);
    for (const who of [host, guest]) { expect(await refused(who, room)).toEqual(BLOCKED); expect(await friends(who)).toEqual([]); }
  });

  it("are not carried into a restored Player or room, which still export", async () => {
    const { host, guest, room } = await befriended(), commit = "a".repeat(40);
    await warm(host, guest, room);
    const tables = (name: string) => (_: unknown, ctx: DurableObjectState) => ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name=?", name).toArray().length;
    const player = env.PLAYERS.getByName(host.player_id), relay = env.ROOMS_V2.getByName(room.room_id);
    const playerArchive = await player.exportSnapshot(commit), roomArchive = await relay.exportSnapshot(commit);
    if (!playerArchive.ok || !roomArchive.ok) throw new Error("export_refused");
    expect(playerArchive.value).not.toContain("block_memo"); expect(roomArchive.value).not.toContain("pair_memo");
    await runInDurableObject(player, (_, ctx) => { for (const table of ["identity", "rooms", "creations", "presence_leases", "presence_alarm"]) ctx.storage.sql.exec(`DELETE FROM ${table}`); });
    expect(await runInDurableObject(player, tables("block_memo"))).toBe(1);
    expect(await player.restoreSnapshot(playerArchive.value, host.player_id)).toMatchObject({ ok: true });
    expect(await runInDurableObject(player, tables("block_memo"))).toBe(0);
    await runInDurableObject(relay, (_, ctx) => { for (const table of ["room", "turns", "pairs", "operations", "photos", "photo_operations"]) ctx.storage.sql.exec(`DELETE FROM ${table}`); });
    expect(await runInDurableObject(relay, tables("pair_memo"))).toBe(1);
    expect(await relay.restoreSnapshot(roomArchive.value, room.room_id)).toMatchObject({ ok: true });
    expect(await runInDurableObject(relay, tables("pair_memo"))).toBe(0);
  });

  it("read as nothing remembered when unreadable or dated past its window", async () => {
    const { host, guest, room } = await befriended();
    for (const data of ["{", "{}", JSON.stringify({ pair: [host.player_id, guest.player_id].sort().join(":"), until: Date.now() + 24 * 60 * 60_000, tokens: {} })]) {
      await warm(host, guest, room);
      await runInDurableObject(env.ROOMS_V2.getByName(room.room_id), (_, ctx) => { ctx.storage.sql.exec("UPDATE pair_memo SET data=?", data); });
      for (const who of [host, guest]) await runInDurableObject(env.PLAYERS.getByName(who.player_id), (_, ctx) => { ctx.storage.sql.exec("UPDATE block_memo SET data=?", data); });
      await evict([host, guest], room);
      const checks = vi.spyOn(SafetyProfile.prototype, "hasBlocked");
      expect(await code(await poll(guest, room))).toBe("200");
      expect(await friends(guest)).toHaveLength(1);
      expect(checks.mock.calls.length).toBeGreaterThanOrEqual(3);
      checks.mockRestore();
    }
  });

  it("do not let a stored check that began before a block admit the new token", async () => {
    const { room } = await relayPair();
    await runInDurableObject(env.ROOMS_V2.getByName(room.room_id), async (_, ctx) => {
      const memo = new UnblockedPairMemo(ctx.storage);
      let finish!: (blocked: boolean) => void;
      const running = memo.blocked("a", "old", "a", "b", () => new Promise(resolve => { finish = resolve; }));
      expect(await memo.blocked("a", "new", "a", "b", async () => true)).toBe(true);
      finish(false);
      expect(await running).toBe(false);
      const check = vi.fn(async () => true);
      expect(await new UnblockedPairMemo(ctx.storage).blocked("a", "new", "a", "b", check)).toBe(true);
      expect(check).toHaveBeenCalledTimes(1);
    });
  });
});
