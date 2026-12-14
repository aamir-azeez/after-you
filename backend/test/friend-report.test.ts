import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { openCostly, withConfig } from "./config";
import { REPORTS_PER_TARGET } from "../src/safety";
import { MAX_RECENT_PARTNERS, RECENT_PARTNER_MS } from "../src/friend-former";
import { noteMatch } from "../src/match-partners";
import { JOIN_VERSIONS, RELAY_KEY } from "./relay-chain";
import type { RoomSnapshotV2 } from "../src/v2/room";

type Account = { player_id: string; device_token: string; recovery_code: string };
let address = 0;
async function call(path: string, method = "GET", a?: Account, body?: unknown, headers: Record<string, string> = {}) {
  return worker.fetch(new Request("https://friend-report.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.9." + ++address, ...headers, ...(a ? { "X-Player-Id": a.player_id, Authorization: "Bearer " + a.device_token } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...env, ...openCostly(env) }));
}
async function create(): Promise<Account> { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); }
async function befriend(a: Account, b: Account) {
  const sent = await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }); expect(sent.status).toBe(200);
  const { request_id } = await sent.json<{ request_id: string }>();
  expect((await call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id })).status).toBe(200);
  return request_id;
}
const body = (target: Account, key = crypto.randomUUID(), reason = "harassment") => ({ schema_version: 1, idempotency_key: key, room_family: "friend", room_id: target.player_id, reason, photo: null });
const send = (a: Account, b: unknown) => call("/v1/safety/report", "POST", a, b);
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

describe("friend reports", () => {
  it("takes a report on an accepted friend and answers the readback", async () => {
    const a = await create(), b = await create(); await befriend(a, b);
    const request = body(b), response = await send(a, request); expect(response.status).toBe(200);
    const receipt = await response.json<{ report_id: string; request_hash: string; received: boolean }>(); expect(receipt.received).toBe(true);
    const read = await call("/v1/safety/reports/" + request.idempotency_key, "GET", a); expect(read.status).toBe(200); expect(await read.json()).toEqual(receipt);
    const rows = await env.SAFETY_INBOX.getByName("moderation-v1").reportReceipt(a.player_id, request.idempotency_key); expect(rows.ok).toBe(true);
  });
  it("refuses a player never played with and not a friend, a pending request, and yourself", async () => {
    const a = await create(), stranger = await create(), pending = await create();
    const refused = await send(a, body(stranger)); expect(refused.status).toBe(403); expect(await refused.json()).toMatchObject({ error: { code: "report_needs_match" } });
    expect((await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: pending.player_id })).status).toBe(200);
    expect((await send(a, body(pending))).status).toBe(403);
    expect((await send(a, body(a))).status).toBe(400);
    expect((await send(a, { ...body(stranger), photo: { turn_id: "x", photo_revision: 1, sha256: "a".repeat(64) } })).status).toBe(400);
  });
  it("still works for 30 days after either side unfriends, then stops", async () => {
    const a = await create(), b = await create(), id = await befriend(a, b);
    expect((await call("/v1/friends/" + b.player_id, "DELETE", a, { schema_version: 1, request_id: id })).status).toBe(200);
    expect((await send(a, body(b))).status).toBe(200);
    expect((await send(b, body(a))).status).toBe(200);
    vi.spyOn(Date, "now").mockReturnValue(Date.now() + 31 * 86400000);
    const late = await send(a, body(b)); expect(late.status).toBe(403);
  });
  it("answers a retry with the same receipt and refuses the key on another report", async () => {
    const a = await create(), b = await create(), c = await create(); await befriend(a, b); await befriend(a, c);
    const request = body(b), first = await (await send(a, request)).json();
    expect(await (await send(a, request)).json()).toEqual(first);
    expect((await send(a, body(b, request.idempotency_key, "privacy"))).status).toBe(409);
    expect((await send(a, body(c, request.idempotency_key))).status).toBe(409);
  });
  it("limits reports on one player a day", async () => {
    const target = await create();
    for (let i = 0; i < REPORTS_PER_TARGET; i++) { const a = await create(); await befriend(a, target); expect((await send(a, body(target))).status).toBe(200); }
    const last = await create(); await befriend(last, target);
    const limited = await send(last, body(target)); expect(limited.status).toBe(429); expect(await limited.json()).toMatchObject({ error: { code: "report_rate_limited" } });
  });
  it("takes a report on someone played with in a room joined by code, both ways, for 30 days", async () => {
    const host = await create(), guest = await create();
    const room = await (await call("/v2/rooms", "POST", host, { idempotency_key: crypto.randomUUID(), ...RELAY_KEY })).json<RoomSnapshotV2>();
    expect((await send(host, body(guest))).status).toBe(403);
    expect((await call("/v2/rooms/join", "POST", guest, { invite_code: room.invite_code, supported_simulation_versions: JOIN_VERSIONS })).status).toBe(200);
    expect((await send(guest, body(host))).status).toBe(200);
    expect((await send(host, body(guest))).status).toBe(200);
    vi.spyOn(Date, "now").mockReturnValue(Date.now() + RECENT_PARTNER_MS + 1000);
    expect((await send(guest, body(host))).status).toBe(403);
  });
  it("notes every pair of a match once, keeps the table small, and drops it at erasure", async () => {
    const [a, b, c] = [await create(), await create(), await create()];
    await noteMatch(env, [a.player_id, b.player_id], [c.player_id]);
    expect((await send(a, body(c))).status).toBe(200); expect((await send(c, body(b))).status).toBe(200);
    expect((await send(a, body(b))).status).toBe(403); // two joiners are not each other's partners here
    const crowd = await create();
    for (let i = 0; i < MAX_RECENT_PARTNERS + 5; i++) { const other = await create(); await noteMatch(env, [crowd.player_id], [other.player_id]); }
    const rows = await runInDurableObject(env.FRIEND_ROOM_EVENTS.getByName(crowd.player_id), (_o, state) => state.storage.sql.exec("SELECT COUNT(*) AS n FROM recent_partners").one().n);
    expect(rows).toBe(MAX_RECENT_PARTNERS);
    await env.FRIEND_ROOM_EVENTS.getByName(a.player_id).clearRecipient(a.player_id);
    expect((await send(a, body(c))).status).toBe(403);
  });
});
