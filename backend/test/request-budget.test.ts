import { env } from "cloudflare:workers";
import { evictDurableObject, reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { withConfig } from "./config";
import { call, relayPair, type Account } from "./history-http";
import { openFriendsFloor } from "./friends-floor";
import { countAllRequests } from "./meter";
import { RELAY_STAGES } from "./relay-chain";

// What one request of each timer read costs in Durable Object requests, the first quota the Free plan runs out of
// (100,000 a day). Exact pins: a change here is a change to how many players the plan carries.

afterEach(async () => { await reset(); });
let address = 0;
async function counted(path: string, method: string, who: Account, body?: unknown, headers: Record<string, string> = {}): Promise<{ status: number; calls: string[] }> {
  const { value, calls } = await countAllRequests(env, async counting => {
    const response = await worker.fetch(new Request("https://budget.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.7." + (++address % 250),
      "X-Player-Id": who.player_id, Authorization: "Bearer " + who.device_token, ...headers }, body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...counting }));
    await response.arrayBuffer();
    return response.status;
  });
  return { status: value, calls: calls.sort() };
}
const evictPlayers = (...who: Account[]) => Promise.all(who.map(account => evictDurableObject(env.PLAYERS.getByName(account.player_id))));

describe("request budget", () => {
  it("costs one Player request a presence heartbeat", async () => {
    const { host } = await relayPair();
    const beat = { schema_version: 1, session_id: "a".repeat(36), online: true };
    expect(await counted("/v1/presence", "POST", host, beat)).toEqual({ status: 200, calls: ["PLAYERS.updatePresence"] });
    await evictPlayers(host);
    expect(await counted("/v1/presence", "POST", host, beat)).toEqual({ status: 200, calls: ["PLAYERS.updatePresence"] });
    // A wrong token is refused by that same single request.
    expect(await counted("/v1/presence", "POST", { ...host, device_token: "x".repeat(43) }, beat)).toEqual({ status: 401, calls: ["PLAYERS.updatePresence"] });
  });

  it("reads the friends list with its block checks once per Player instance", async () => {
    const { host, guest } = await relayPair();
    const sent = await (await call("/v1/friends/request", "POST", host, { schema_version: 1, friend_code: guest.player_id })).json<{ request_id: string }>();
    expect((await call("/v1/friends/accept", "POST", guest, { schema_version: 1, player_id: host.player_id, request_id: sent.request_id })).status).toBe(200);
    const list = ["PLAYERS.friendEdge", "PLAYERS.friendList", "PLAYERS.friendList"];
    await evictPlayers(host);
    // A new instance checks the pair: the owner's own block list and one friend's.
    const checked = { status: 200, calls: [...list, "SAFETY_PROFILES.blocks", "SAFETY_PROFILES.hasBlocked"] };
    expect(await counted("/v1/friends", "GET", host)).toEqual(checked);
    await evictPlayers(host, guest);
    expect(await counted("/v1/friends", "GET", host)).toEqual(checked);
    await openFriendsFloor(host.player_id);
    expect(await counted("/v1/friends", "GET", host)).toEqual({ status: 200, calls: list });
  });

  it("polls a room with the device check and the room read, and both block lists once after eviction", async () => {
    const { host, guest, room } = await relayPair(), known = { "X-AfterYou-Known-Room": `${room.revision}.${room.branch}` };
    const poll = () => counted(`/v2/rooms/${room.room_id}`, "GET", guest, undefined, known);
    const expected = { status: 200, calls: ["PLAYERS.authorizeRoom", "ROOMS_V2.snapshotReply"] };
    await poll();
    await evictPlayers(host, guest); await evictDurableObject(env.ROOMS_V2.getByName(room.room_id));
    expect(await poll()).toEqual({ ...expected, calls: [...expected.calls, "SAFETY_PROFILES.hasBlocked", "SAFETY_PROFILES.hasBlocked"] });
    expect(await poll()).toEqual(expected);
  });

  it("asks each block list twice for a turn after eviction and once for a warm one", async () => {
    const { host, guest, room } = await relayPair();
    expect((await counted(`/v2/rooms/${room.room_id}`, "GET", host)).status).toBe(200);
    await evictPlayers(host, guest); await evictDurableObject(env.ROOMS_V2.getByName(room.room_id));
    const turn = await counted(`/v2/rooms/${room.room_id}/turns`, "POST", host, { base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording: RELAY_STAGES[0].a });
    expect(turn.status).toBe(200);
    // The pair gate's check and the commit's own; a warm gate leaves the commit's.
    expect(turn.calls.filter(name => name === "SAFETY_PROFILES.hasBlocked")).toHaveLength(4);
    const warm = await relayPair();
    expect((await counted(`/v2/rooms/${warm.room.room_id}`, "GET", warm.host)).status).toBe(200);
    const second = await counted(`/v2/rooms/${warm.room.room_id}/turns`, "POST", warm.host, { base_revision: warm.room.revision, branch: warm.room.branch, idempotency_key: crypto.randomUUID(), recording: RELAY_STAGES[0].a });
    expect(second.status).toBe(200);
    expect([turn.calls.length, second.calls.length]).toEqual([7, 5]);
    expect(second.calls.filter(name => name === "SAFETY_PROFILES.hasBlocked")).toHaveLength(2);
  });
});
