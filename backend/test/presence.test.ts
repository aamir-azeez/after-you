import { env } from "cloudflare:workers";
import { reset, runInDurableObject, runDurableObjectAlarm, evictDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { digest, randomToken, type Outcome } from "../src/protocol";
import { RELAY_KEY, JOIN_VERSIONS } from "./relay-chain";
import { withConfig } from "./config";
import { PRESENCE_CHANGES_PER_MINUTE, PRESENCE_TTL_MS } from "../src/presence";
import { countAllRequests, meterRows } from "./meter";

type Account = { player_id: string; device_token: string; recovery_code: string };
type Room = { room_id: string; invite_code: string };
const COMMIT = "a".repeat(40), SESSION = "a".repeat(36), NEXT_SESSION = "b".repeat(36);
let address = 0;
const realNow = Date.now.bind(Date);
const value = <T>(r: Outcome<T>): T => { if (!r.ok) throw new Error(r.code); return r.value; };
async function call(path: string, method = "GET", account?: Account, body?: unknown, overrides: Record<string, unknown> = {}) {
  const configured: Env = withConfig({ ...env });
  Object.assign(configured, overrides);
  return worker.fetch(new Request("https://game.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.1." + ++address, ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body) }), configured);
}
async function create() { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); }
async function heartbeat(a: Account, online = true, session = SESSION, overrides: Record<string, unknown> = {}) {
  return call("/v1/presence", "POST", a, { schema_version: 1, session_id: session, online }, overrides);
}
async function pair(version = 1, joined = true) {
  const host = await create(), guest = await create();
  const prefix = `/v${version}/rooms`;
  const made = await call(prefix, "POST", host, { idempotency_key: crypto.randomUUID(), ...(version === 2 ? RELAY_KEY : {}) }); expect(made.status).toBe(200);
  const room = await made.json<Room>();
  if (joined) expect((await call(prefix + "/join", "POST", guest, { invite_code: room.invite_code, ...(version === 2 ? { supported_simulation_versions: JOIN_VERSIONS } : {}) })).status).toBe(200);
  return { host, guest, room, prefix, path: prefix + "/" + room.room_id };
}
async function recover(a: Account) {
  const next = { ...a, device_token: randomToken(), recovery_code: randomToken() };
  expect((await call("/v1/identity/recover", "POST", undefined, { player_id: a.player_id, recovery_code: a.recovery_code, idempotency_key: crypto.randomUUID(), next_device_token: next.device_token, next_recovery_code: next.recovery_code })).status).toBe(200);
  return next;
}
beforeEach(() => { vi.spyOn(Date, "now").mockReturnValue(realNow() + 3_600_000); });
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

describe("short-lived room-scoped presence", () => {
  it("permits offline cleanup, and rejects unauthenticated or malformed requests", async () => {
    const a = await create();
    expect(await (await heartbeat(a, false)).json()).toEqual({ schema_version: 1, heartbeat_seconds: 30, expires_after_seconds: 90 });
    expect((await call("/v1/presence", "POST", undefined, {})).status).toBe(401);
    for (const body of [{ schema_version: 2, session_id: SESSION, online: true }, { schema_version: 1, session_id: "A".repeat(36), online: true }, { schema_version: 1, session_id: crypto.randomUUID(), online: true }, { schema_version: 1, session_id: SESSION, online: 1 }, { schema_version: 1, session_id: SESSION, online: true, owner: a.player_id }]) {
      expect((await call("/v1/presence", "POST", a, body)).status).toBe(400);
    }
    expect((await call("/v1/presence", "GET", a)).status).toBe(405);
    expect((await call("/v1/presence/" + a.player_id, "GET", a)).status).toBe(404);
    expect((await heartbeat({ ...a, device_token: randomToken() })).status).toBe(401);
    expect((await heartbeat(a)).status).toBe(200);
    expect((await heartbeat(a, false)).status).toBe(200);
    expect(await env.PLAYERS.getByName(a.player_id).presenceExpiry(a.player_id)).toBe(0);
  });
  it.each([1, 2])("keeps v%s room state unchanged and reveals only the paired member's remaining TTL", async version => {
    const p = await pair(version, false), outsider = await create();
    const waiting = await call(p.path + "/presence", "GET", p.host);
    expect(await waiting.json()).toEqual({ schema_version: 1, partner_joined: false, partner_online: false, expires_after_seconds: 0 });
    expect((await call(p.path + "/presence")).status).toBe(401);
    expect((await call(p.path + "/presence", "GET", outsider)).status).toBe(404);
    expect((await call(p.prefix + "/join", "POST", p.guest, { invite_code: p.room.invite_code, ...(version === 2 ? { supported_simulation_versions: JOIN_VERSIONS } : {}) })).status).toBe(200);
    const before = await (await call(p.path, "GET", p.host)).json();
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toEqual({ schema_version: 1, partner_joined: true, partner_online: false, expires_after_seconds: 0 });
    const ack = await heartbeat(p.guest); expect(ack.status).toBe(200); expect(await ack.json()).toEqual({ schema_version: 1, heartbeat_seconds: 30, expires_after_seconds: 90 });
    const online = await (await call(p.path + "/presence", "GET", p.host)).json<Record<string, unknown>>();
    expect(online).toEqual({ schema_version: 1, partner_joined: true, partner_online: true, expires_after_seconds: expect.any(Number) });
    expect(Number(online.expires_after_seconds)).toBeGreaterThan(85); expect(Number(online.expires_after_seconds)).toBeLessThanOrEqual(90);
    expect(await (await call(p.path + "/presence", "GET", p.guest)).json()).toMatchObject({ partner_online: false, expires_after_seconds: 0 });
    expect(await (await call(p.path, "GET", p.host)).json()).toEqual(before);
    expect((await heartbeat(p.guest, false)).status).toBe(200);
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toMatchObject({ partner_online: false, expires_after_seconds: 0 });
  });
  it("bounds eight independent sessions and stale background messages cannot hide a newer session", async () => {
    const p = await pair();
    for (let i = 0; i < 8; i++) expect((await heartbeat(p.guest, true, i.toString(16).padStart(36, "0"))).status).toBe(200);
    expect((await heartbeat(p.guest, true, NEXT_SESSION)).status).toBe(409);
    // A minute on (inside the leases' life), so the session changes below fit the per-minute budget (PRESENCE_CHANGES_PER_MINUTE).
    vi.spyOn(Date, "now").mockReturnValue(Date.now() + 61_000);
    expect((await heartbeat(p.guest, true, "0".repeat(36))).status).toBe(200);
    expect((await heartbeat(p.guest, false, "0".repeat(36))).status).toBe(200);
    expect((await heartbeat(p.guest, true, NEXT_SESSION)).status).toBe(200);
    expect((await heartbeat(p.guest, false, "0".repeat(36))).status).toBe(200);
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toMatchObject({ partner_online: true });
    for (let i = 1; i < 8; i++) expect((await heartbeat(p.guest, false, i.toString(16).padStart(36, "0"))).status).toBe(200);
    expect((await heartbeat(p.guest, false, NEXT_SESSION)).status).toBe(200);
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toMatchObject({ partner_online: false });
  });
  it("survives eviction, expires at ninety seconds, and its consumed alarm removes all operational rows", async () => {
    const p = await pair(); expect((await heartbeat(p.guest)).status).toBe(200);
    const target = env.PLAYERS.getByName(p.guest.player_id), expires = await target.presenceExpiry(p.guest.player_id);
    await evictDurableObject(target);
    expect(await target.presenceExpiry(p.guest.player_id)).toBe(expires);
    vi.spyOn(Date, "now").mockReturnValue(expires - 1);
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toMatchObject({ partner_online: true, expires_after_seconds: 1 });
    vi.spyOn(Date, "now").mockReturnValue(expires);
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toMatchObject({ partner_online: false, expires_after_seconds: 0 });
    expect(await runDurableObjectAlarm(target)).toBe(true);
    await runInDurableObject(target, async (instance, ctx) => {
      expect(ctx.storage.sql.exec("SELECT * FROM presence_leases").toArray()).toEqual([]);
      expect(ctx.storage.sql.exec("SELECT * FROM presence_alarm").toArray()).toEqual([]);
      expect(await ctx.storage.getAlarm()).toBeNull();
      await instance.alarm(); expect(await ctx.storage.getAlarm()).toBeNull();
    });
  });
  it("preserves a live lease on an early alarm and expires it without a presence read", async () => {
    const a = await create(); expect((await heartbeat(a)).status).toBe(200);
    const target = env.PLAYERS.getByName(a.player_id), expires = await target.presenceExpiry(a.player_id);
    expect(await runDurableObjectAlarm(target)).toBe(true);
    expect(await target.presenceExpiry(a.player_id)).toBe(expires);
    vi.spyOn(Date, "now").mockReturnValue(expires + 1);
    expect(await runDurableObjectAlarm(target)).toBe(true);
    await runInDurableObject(target, async (_, ctx) => { expect(ctx.storage.sql.exec("SELECT * FROM presence_leases").toArray()).toEqual([]); expect(await ctx.storage.getAlarm()).toBeNull(); });
  });
  it("revokes all presence on recovery and reauthenticates an update/read after the limiter yields", async () => {
    const p = await pair(); expect((await heartbeat(p.guest)).status).toBe(200); const next = await recover(p.guest);
    expect((await heartbeat(p.guest)).status).toBe(401);
    expect(await (await call(p.path + "/presence", "GET", p.host)).json()).toMatchObject({ partner_online: false });
    expect((await heartbeat(next)).status).toBe(200);
    let current: Account | null = null;
    // A heartbeat checks the device and writes in one Player call, before the player limiter: a recovery that lands
    // during the limiter comes after the write and removes the lease with the rest.
    expect((await heartbeat(next, true, NEXT_SESSION, { PLAYER_LIMITER: { limit: async () => { current = await recover(next); return { success: true }; } } })).status).toBe(200);
    expect((await heartbeat(next, true, NEXT_SESSION)).status).toBe(401);
    expect(await env.PLAYERS.getByName(p.guest.player_id).presenceExpiry(p.guest.player_id)).toBe(0);
    expect((await call(p.path + "/presence", "GET", current!, undefined, { PLAYER_LIMITER: { limit: async () => { await recover(current!); return { success: true }; } } })).status).toBe(401);
  });
  it.each([1, 2])("honors both-direction blocks, partner deletion and room deletion for v%s", async version => {
    const p = await pair(version); expect((await heartbeat(p.guest)).status).toBe(200);
    expect((await call("/v1/safety/block", "POST", p.guest, { schema_version: 1, room_family: version === 1 ? "legacy" : "relay", room_id: p.room.room_id })).status).toBe(200);
    for (const actor of [p.host, p.guest]) expect((await call(p.path + "/presence", "GET", actor)).status).toBe(403);
    expect((await call("/v1/safety/blocks/" + p.host.player_id, "DELETE", p.guest)).status).toBe(200);
    expect((await call("/v1/identity", "DELETE", p.guest)).status).toBe(200);
    expect(await env.PLAYERS.getByName(p.guest.player_id).presenceExpiry(p.guest.player_id)).toBe(0);
    expect((await call(p.path + "/presence", "GET", p.host)).status).toBe(404);
    expect((await heartbeat(p.guest)).status).toBe(401);
  });
  it("rechecks deletion and blocks after a deferred partner read instead of returning stale presence", async () => {
    for (const action of ["block", "delete"] as const) {
      const p = await pair(); expect((await heartbeat(p.guest)).status).toBe(200);
      const players = { getByName: (id: string) => {
        const target = env.PLAYERS.getByName(id);
        return {
          authorize: (hash: string) => target.authorize(hash),
          authorizeRoom: (hash: string, room: string) => target.authorizeRoom(hash, room),
          presenceExpiry: async (owner: string) => {
            const expires = await target.presenceExpiry(owner);
            if (action === "delete") value(await env.ROOMS.getByName(p.room.room_id).eraseForPlayer(p.guest.player_id));
            else value(await env.SAFETY_PROFILES.getByName(p.guest.player_id).setBlock(p.guest.player_id, await digest(p.guest.device_token), p.host.player_id, true));
            return expires;
          }
        };
      } };
      expect((await call(p.path + "/presence", "GET", p.host, undefined, { PLAYERS: players })).status).toBe(action === "delete" ? 404 : 403);
    }
  });
  it.each(["block", "block_by_asker", "delete", "recover"] as const)("v2: a %s landing right after the partner's read is still caught, whichever object reads it", async action => {
    const p = await pair(2); expect((await heartbeat(p.guest)).status).toBe(200);
    // Warm the room's block memo first, so the read under test takes the cheap path.
    expect((await call(p.path + "/presence", "GET", p.host)).status).toBe(200);
    let fired = false, asker = p.host;
    const act = async () => {
      if (fired) return; fired = true;
      if (action === "delete") value(await env.ROOMS_V2.getByName(p.room.room_id).eraseForPlayer(p.guest.player_id));
      else if (action === "block") value(await env.SAFETY_PROFILES.getByName(p.guest.player_id).setBlock(p.guest.player_id, await digest(p.guest.device_token), p.host.player_id, true));
      else if (action === "block_by_asker") value(await env.SAFETY_PROFILES.getByName(p.host.player_id).setBlock(p.host.player_id, await digest(p.host.device_token), p.guest.player_id, true));
      else asker = await recover(p.host);
    };
    const deferring = (base: Env["PLAYERS"]) => ({ getByName: (id: string) => {
      const target = base.getByName(id) as unknown as Record<string, (...args: unknown[]) => unknown>;
      // Every other call goes through to the real Player (an RPC method is called through its stub).
      return new Proxy({}, { get: (_, method) => method === "presenceExpiry"
        ? async (owner: string) => { const expires = await target.presenceExpiry(owner); await act(); return expires; }
        : typeof method === "string" ? (...args: unknown[]) => target[method](...args) : undefined });
    } }) as unknown as Env["PLAYERS"];
    // The partner's lease is read either by the Worker or by the room itself; both are made to defer.
    const room = env.ROOMS_V2.getByName(p.room.room_id);
    const original = await runInDurableObject(room, async instance => { const own = Reflect.get(instance, "env") as Env; Reflect.set(instance, "env", { ...own, PLAYERS: deferring(own.PLAYERS) }); return own; });
    try {
      const answer = await call(p.path + "/presence", "GET", p.host, undefined, { PLAYERS: deferring(env.PLAYERS) });
      expect(fired).toBe(true);
      expect(answer.status).toBe(action === "delete" ? 404 : action === "recover" ? 401 : 403);
    } finally { await runInDurableObject(room, async instance => { Reflect.set(instance, "env", original); }); }
    void asker;
  });
  it("a v2 partner presence read costs 6 requests with a cold block memo and 4 warm, all counted (it cost 9 either way)", async () => {
    const p = await pair(2); expect((await heartbeat(p.guest)).status).toBe(200);
    const read = () => countAllRequests(env, async counted => { const answer = await call(p.path + "/presence", "GET", p.host, undefined, counted as unknown as Record<string, unknown>); expect(answer.status).toBe(200); return answer.json<Record<string, unknown>>(); });
    const cold = await read();
    expect(cold.value).toMatchObject({ partner_joined: true, partner_online: true });
    expect(cold.calls.sort()).toEqual(["PLAYERS.authorizeRoom", "PLAYERS.authorizeRoom", "PLAYERS.presenceExpiry", "ROOMS_V2.partnerPresence", "SAFETY_PROFILES.hasBlocked", "SAFETY_PROFILES.hasBlocked"]);
    const warm = await read();
    expect(warm.value).toMatchObject({ partner_joined: true, partner_online: true });
    expect(warm.calls.sort()).toEqual(["PLAYERS.authorizeRoom", "PLAYERS.authorizeRoom", "PLAYERS.presenceExpiry", "ROOMS_V2.partnerPresence"]);
    // A token the room has not seen (a block involving the asker elsewhere, or an evicted Player) takes the room's full check
    // before the lease read; a token that changes during the read is checked after it (the deferred block tests above).
    await env.PLAYERS.getByName(p.host.player_id).rotateSafetyToken();
    const rotated = await read();
    expect(rotated.calls.filter(name => name === "SAFETY_PROFILES.hasBlocked")).toHaveLength(2);
    // A room with no partner yet reads nobody's lease and asks nothing after the room.
    const lone = await pair(2, false);
    const waiting = await countAllRequests(env, async counted => (await call(lone.path + "/presence", "GET", lone.host, undefined, counted as unknown as Record<string, unknown>)).json());
    expect(waiting.value).toEqual({ schema_version: 1, partner_joined: false, partner_online: false, expires_after_seconds: 0 });
    expect(waiting.calls.sort()).toEqual(["PLAYERS.authorizeRoom", "ROOMS_V2.partnerPresence"]);
  });
  it("omits leases from existing portable formats and restores offline without relaxing unknown storage holds", async () => {
    const a = await create(); expect((await heartbeat(a)).status).toBe(200);
    const source = env.PLAYERS.getByName(a.player_id), serialized = value(await source.exportSnapshot(COMMIT));
    const archive = JSON.parse(serialized); expect(archive.payload.format_version).toBe(1); expect(archive.payload.tables.map((t: { name: string }) => t.name)).toEqual(["identity", "rooms", "creations"]);
    const target = env.PLAYERS.getByName(randomToken(16)); value(await target.restoreSnapshot(serialized, a.player_id));
    expect(await target.presenceExpiry(a.player_id)).toBe(0); expect(await target.authorize(await digest(a.device_token))).toBe(true);
    const before = JSON.parse(value(await source.exportSnapshot(COMMIT))).payload.tables;
    await runInDurableObject(source, async (_, ctx) => { ctx.storage.sql.exec("CREATE TABLE unexpected_presence (data TEXT)"); });
    expect(await source.exportSnapshot(COMMIT)).toMatchObject({ ok: false, code: "unsupported_storage_schema" });
    await runInDurableObject(source, async (_, ctx) => { ctx.storage.sql.exec("DROP TABLE unexpected_presence"); ctx.storage.sql.exec("UPDATE presence_leases SET session_id='bad'"); });
    expect(await source.exportSnapshot(COMMIT)).toMatchObject({ ok: false, code: "unsupported_storage_alarm" });
    expect(JSON.parse(value(await target.exportSnapshot(COMMIT))).payload.tables).toEqual(before);
  });
  it("does not overwrite an unknown alarm and keeps the normal player rate limit", async () => {
    const a = await create(); const target = env.PLAYERS.getByName(a.player_id), due = Date.now() + PRESENCE_TTL_MS;
    await runInDurableObject(target, async (_, ctx) => { await ctx.storage.setAlarm(due); });
    expect((await heartbeat(a)).status).toBe(503);
    await runInDurableObject(target, async (_, ctx) => { expect(await ctx.storage.getAlarm()).toBe(due); expect(ctx.storage.sql.exec("SELECT * FROM presence_leases").toArray()).toEqual([]); });
    expect(await target.exportSnapshot(COMMIT)).toMatchObject({ ok: false, code: "unsupported_storage_alarm" });
    expect((await heartbeat(a, true, SESSION, { PLAYER_LIMITER: { limit: async () => ({ success: false }) } })).status).toBe(429);
  });
});

describe("presence writes only when the lease changes", () => {
  const leases = (a: Account) => runInDurableObject(env.PLAYERS.getByName(a.player_id), async (_, ctx) => ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM presence_leases").one().n);
  it("answers a heartbeat for a lease with more than half its time left without writing, and extends it after", async () => {
    const a = await create(), player = env.PLAYERS.getByName(a.player_id) as unknown as DurableObjectStub;
    expect((await heartbeat(a)).status).toBe(200);
    const fresh = await meterRows({ player }, () => heartbeat(a), /presence/);
    expect(await fresh.value.json()).toEqual({ schema_version: 1, heartbeat_seconds: 30, expires_after_seconds: 90 });
    expect(fresh.rows.player.written).toBe(0);
    vi.spyOn(Date, "now").mockReturnValue(Date.now() + PRESENCE_TTL_MS / 2 + 1000);
    const extended = await meterRows({ player }, () => heartbeat(a), /presence_leases/);
    expect(extended.rows.player.written).toBeGreaterThan(0);
  });
  it("adds or removes at most a few leases a minute, answering as usual past it", async () => {
    const a = await create(), sessions = Array.from({ length: PRESENCE_CHANGES_PER_MINUTE }, (_, i) => i.toString(16).padStart(36, "c"));
    for (let i = 0; i < PRESENCE_CHANGES_PER_MINUTE / 2; i++) { expect((await heartbeat(a, true, sessions[i])).status).toBe(200); expect((await heartbeat(a, false, sessions[i])).status).toBe(200); }
    const past = await heartbeat(a, true, sessions[PRESENCE_CHANGES_PER_MINUTE - 1]);
    expect(past.status).toBe(200);
    expect(await leases(a)).toBe(0);
    vi.spyOn(Date, "now").mockReturnValue(Date.now() + 61_000);
    expect((await heartbeat(a, true, sessions[PRESENCE_CHANGES_PER_MINUTE - 1])).status).toBe(200);
    expect(await leases(a)).toBe(1);
  });
});
