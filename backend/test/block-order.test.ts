import { env } from "cloudflare:workers";
import { evictDurableObject, reset } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import { openFriendsFloor } from "./friends-floor";
import { ensureTables } from "../src/lazy-storage";
import { digest } from "../src/protocol";
import { PAUSE_MS, STORE_WITHIN_MS } from "../src/safety-pause";
import { Player } from "../src/player";
import { call, relayPair, type Account } from "./history-http";
import { runInDurableObject } from "./room-objects";
import { RELAY_STAGES } from "./relay-chain";

// A block is one row in the blocker's SafetyProfile; what rooms and friends lists remember about it lives in other
// objects. These pin that a saved block is never answered from memory, whichever call between the objects fails,
// whatever restarts, and whichever Worker version wrote it (safety-pause.ts).

afterEach(async () => { vi.restoreAllMocks(); await reset(); });
type Room = { room_id: string; revision: number; branch: number };
const code = async (response: Response) => response.status === 200 ? "200" : `${response.status} ${(await response.json<{ error: { code: string } }>()).error.code}`;
const poll = (who: Account, room: Room) => call(`/v2/rooms/${room.room_id}`, "GET", who);
const player = (who: Account) => env.PLAYERS.getByName(who.player_id), profile = (who: Account) => env.SAFETY_PROFILES.getByName(who.player_id);
/** Wakes each object first: one that is not running cannot be evicted. */
async function restart(stub: DurableObjectStub): Promise<void> {
  await runInDurableObject(stub as DurableObjectStub<Player>, () => undefined);
  await evictDurableObject(stub);
}
const restartAll = async (players: Account[], room: Room) => {
  for (const who of players) await restart(player(who));
  await restart(env.ROOMS_V2.getByName(room.room_id));
};
const block = async (by: Account, peer: Account) => profile(by).setBlock(by.player_id, await digest(by.device_token), peer.player_id, true);
/** The row as any Worker version stores it, with no Player told. */
const olderBlock = (by: Account, peer: Account) => runInDurableObject(profile(by), (instance, ctx) => {
  ensureTables(instance);
  ctx.storage.sql.exec("INSERT OR REPLACE INTO safety_profile VALUES (1,?)", JSON.stringify({ schema_version: 1, owner: by.player_id, terms_version: null, accepted_at: null, blocks: [peer.player_id] }));
});
const tables = (stub: DurableObjectStub<Player>) => runInDurableObject(stub, (_, ctx) => ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='safety_pause'").toArray().length);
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
const allRefused = async (pair: Account[], room: Room) => { for (const who of pair) { expect(await refused(who, room)).toEqual(BLOCKED); expect(await friends(who)).toEqual([]); } };
/** Both members' rooms and friends lists, warm, so every memo is held. */
async function warm(host: Account, guest: Account, room: Room): Promise<void> {
  for (const who of [host, guest]) { expect(await code(await poll(who, room))).toBe("200"); expect(await friends(who)).toHaveLength(1); }
}

describe("a saved block is never answered from memory", () => {
  it("written by an older Worker, which tells no Player anything that is stored", async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    // The rollback restarts every object; the older code writes this row and changes only its own memory.
    await restartAll([host, guest], room);
    await olderBlock(host, guest);
    await restartAll([host, guest], room);
    await allRefused([host, guest], room);
  });

  for (const restarted of [false, true]) it(`when the Player call after it fails and is never repeated${restarted ? ", with every object restarted" : ""}`, async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    // Lost on the way, or thrown (an object that threw cannot be evicted by the test pool, so the restart loses it instead).
    vi.spyOn(Player.prototype, "rotateSafetyToken").mockImplementation(() => { if (!restarted) throw new Error("lost"); });
    await block(host, guest).catch(() => undefined);
    vi.restoreAllMocks();
    expect(await profile(host).hasBlocked(host.player_id, guest.player_id)).toBe(true);
    if (restarted) await restartAll([host, guest], room);
    await allRefused([host, guest], room);
  });

  for (const failing of ["host", "guest"] as const) it(`and is not saved at all when the ${failing} cannot be told first, so a retry blocks`, async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    const pause = Player.prototype.pauseSafety, id = failing === "host" ? host.player_id : guest.player_id;
    const calls = vi.spyOn(Player.prototype, "pauseSafety").mockImplementation(function (this: Player, by: string) {
      if ((this as unknown as { identity(): { player_id: string } }).identity().player_id === id) throw new Error("down");
      return pause.call(this, by);
    });
    expect(await block(host, guest)).toMatchObject({ ok: false, status: 503, code: "block_unavailable" });
    expect(calls).toHaveBeenCalledTimes(3); // one more try for the one that failed
    calls.mockRestore();
    expect(await profile(host).hasBlocked(host.player_id, guest.player_id)).toBe(false);
    expect((await block(host, guest)).ok).toBe(true);
    await allRefused([host, guest], room);
  });

  it("and is not saved when the Players answered too late to be sure of their pause", async () => {
    const { host, guest } = await relayPair(), pause = Player.prototype.pauseSafety, now = Date.now();
    vi.spyOn(Player.prototype, "pauseSafety").mockImplementation(function (this: Player, by: string) {
      vi.spyOn(Date, "now").mockReturnValue(now + STORE_WITHIN_MS + 5_000);
      return pause.call(this, by);
    });
    expect(await block(host, guest)).toMatchObject({ ok: false, code: "block_unavailable" });
    expect(await profile(host).hasBlocked(host.player_id, guest.player_id)).toBe(false);
  });

  it("when both Players restart between being told and the row being written", async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    for (const who of [host, guest]) await player(who).pauseSafety("p".repeat(22));
    for (const who of [host, guest]) await restart(player(who));
    // Checked now, before the row: passes, and nothing may remember it.
    await warm(host, guest, room);
    await olderBlock(guest, host);
    await allRefused([host, guest], room);
  });

  it("with the pause ending by itself, its table gone and the memo in use again", async () => {
    const { host, guest, room } = await relayPair(), hash = await digest(guest.device_token), now = Date.now();
    const token = async () => (await player(guest).authorizeRoom(hash, room.room_id)).safety_token;
    const before = await token(); expect(before).toBeTypeOf("string");
    await player(guest).pauseSafety("a".repeat(22)); await player(guest).pauseSafety("b".repeat(22));
    expect(await token()).toBeUndefined();
    await player(guest).rotateSafetyToken("a".repeat(22));
    expect(await token()).toBeUndefined(); // another block is still being stored
    vi.spyOn(Date, "now").mockReturnValue(now + PAUSE_MS + 5_000);
    const after = await token(); expect(after).toBeTypeOf("string"); expect(after!.split(".")[0]).not.toBe(before!.split(".")[0]);
    expect(await tables(player(guest))).toBe(0);
    vi.restoreAllMocks();
    expect(await code(await poll(host, room))).toBe("200");
  });

  it("by a friends list read that began before the row was written", async () => {
    const { host, guest } = await befriended(), hash = await digest(host.device_token), stub = player(host);
    const known = async (memo: true | { generation: string; clear: string[]; hidden: string[] }) => {
      await openFriendsFloor(host.player_id);
      const read = await stub.friendList(host.player_id, hash, memo === true, false, false, memo);
      if (!read.ok) throw new Error(read.code);
      return read.value.block_memo!;
    };
    for (const pausedFirst of [false, true]) {
      if (pausedFirst) await stub.pauseSafety("c".repeat(22));
      const began = await known(true);
      if (!pausedFirst) await stub.pauseSafety("c".repeat(22));
      const checked = { ...began, clear: [guest.player_id] };
      const during = await known(checked);
      expect(during.generation).not.toBe(began.generation); expect(during.clear).toEqual([]);
      await stub.rotateSafetyToken("c".repeat(22));
      const after = await known(checked);
      expect(after.generation).not.toBe(began.generation); expect(after.clear).toEqual([]);
    }
  });

  it("again after an unblock and a second block", async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    expect((await block(host, guest)).ok).toBe(true); await allRefused([host, guest], room);
    expect((await profile(host).setBlock(host.player_id, await digest(host.device_token), guest.player_id, false)).ok).toBe(true);
    for (const who of [host, guest]) expect(await code(await poll(who, room))).toBe("200");
    expect((await block(guest, host)).ok).toBe(true); await allRefused([host, guest], room);
  });

  it("for a request that passed the device check before the block and reaches the room long after it", async () => {
    const { host, guest, room } = await relayPair();
    const access = await player(guest).authorizeRoom(await digest(guest.device_token), room.room_id);
    expect(await env.ROOMS_V2.getByName(room.room_id).interactionAllowed(guest.player_id, access.safety_token)).toMatchObject({ ok: true });
    expect((await block(host, guest)).ok).toBe(true);
    const now = Date.now(); vi.spyOn(Date, "now").mockImplementation(() => now + 30_000);
    expect(await env.ROOMS_V2.getByName(room.room_id).interactionAllowed(guest.player_id, access.safety_token)).toMatchObject({ ok: false, code: "player_blocked" });
  });

  it("and the memos add no table a rolled back Worker would refuse to export", async () => {
    const { host, guest, room } = await befriended();
    await warm(host, guest, room);
    expect((await block(host, guest)).ok).toBe(true);
    await allRefused([host, guest], room);
    // A pause left by a call that never came back is known to this version's export and never in the archive.
    await player(guest).pauseSafety("d".repeat(22)); expect(await tables(player(guest))).toBe(1);
    const archive = await player(guest).exportSnapshot("a".repeat(40)); if (!archive.ok) throw new Error(archive.code);
    expect(archive.value).not.toContain("safety_pause");
    await player(guest).rotateSafetyToken("d".repeat(22));
    const memo = (_: unknown, ctx: DurableObjectState) => ctx.storage.sql.exec<{ name: string }>("SELECT name FROM sqlite_master WHERE name LIKE '%memo%' OR name LIKE '%pause%'").toArray().map(row => row.name);
    for (const who of [host, guest]) expect(await runInDurableObject(player(who), memo)).toEqual([]);
    expect(await runInDurableObject(env.ROOMS_V2.getByName(room.room_id), memo)).toEqual([]);
  });
});
