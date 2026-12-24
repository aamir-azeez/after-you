import { env } from "cloudflare:workers";
import { reset, runDurableObjectAlarm, evictDurableObject } from "cloudflare:test";
import { runInDurableObject } from "./room-objects";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { digest, canonicalJson, randomToken } from "../src/protocol";
import { readErasure, writeErasure, type ErasureJob } from "../src/account-erasure";
import { TERMS_VERSION } from "../src/public-policy";
import { ERASURE_FAST_ATTEMPTS, ERASURE_RECEIPT_DAYS, ERASURE_RECEIPT_MIN_DAYS, ERASURE_STALLED_RETRY_MS } from "../src/safety";
import { configJson } from "./config";
type Account = { player_id: string; device_token: string; recovery_code: string };
const realNow = Date.now.bind(Date);
const originals = new Map<Record<string, unknown>, Record<string, unknown>>(); let address = 0;
beforeEach(() => { vi.spyOn(Date, "now").mockReturnValue(realNow() + 3600000); });
afterEach(async () => { for (const [config, original] of originals) for (const [key, val] of Object.entries(original)) { if (val === undefined) delete config[key]; else config[key] = val; } originals.clear(); vi.restoreAllMocks(); await reset(); });
async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Env = env) {
  return worker.fetch(new Request("https://game.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.20.0." + ++address, ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }), vars);
}
const create = async () => { const response = await call("/v1/identity", "POST", undefined, {}); expect(response.status).toBe(201); return response.json<Account>(); };
async function configured(a: Account) {
  const stub = env.SAFETY_PROFILES.getByName(a.player_id);
  await runInDurableObject(stub, async instance => {
    const config = (instance as unknown as { env: Record<string, unknown> }).env;
    const changes = { REVENUECAT_SECRET_KEY: "synthetic-only", CONFIG: configJson({ revenuecat: { project_id: "projSynthetic" } }) };
    if (!originals.has(config)) originals.set(config, Object.fromEntries(Object.keys(changes).map(key => [key, config[key]])));
    Object.assign(config, changes);
  }); return stub;
}
async function job(a: Account) { return runInDurableObject(env.SAFETY_PROFILES.getByName(a.player_id), async (_, ctx) => readErasure(ctx.storage)); }
async function due(a: Account) {
  const stub = env.SAFETY_PROFILES.getByName(a.player_id);
  await runInDurableObject(stub, async (_, ctx) => { const current = readErasure(ctx.storage)!; current.next_at = Date.now(); writeErasure(ctx.storage, current); });
  // Alarm remains in the real clock's future; invoke the documented helper once.
  await runDurableObjectAlarm(stub);
}
describe("durable account and provider erasure", () => {
  it("rejects a stale DELETE after recovery during rate limiting, without room or provider deletion", async () => {
    const a = await create(); await configured(a);
    const created = await call("/v1/rooms", "POST", a, { idempotency_key: crypto.randomUUID() }); expect(created.status).toBe(200);
    const room = await created.json<{ room_id: string }>();
    const rotated = { player_id: a.player_id, device_token: randomToken(), recovery_code: randomToken() };
    const provider = vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 200 }));
    let delayed = 0;
    const settings = { ...env, PLAYER_LIMITER: { limit: async () => {
      delayed++;
      const response = await call("/v1/identity/recover", "POST", undefined, { player_id: a.player_id, recovery_code: a.recovery_code, idempotency_key: crypto.randomUUID(), next_device_token: rotated.device_token, next_recovery_code: rotated.recovery_code });
      expect(response.status).toBe(200); return { success: true };
    } } } as unknown as Env;
    const response = await worker.fetch(new Request("https://game.test/v1/identity", { method: "DELETE", headers: { "X-Player-Id": a.player_id, Authorization: "Bearer " + a.device_token } }), settings);
    expect(delayed).toBe(1); expect(response.status).toBe(401); expect(provider).not.toHaveBeenCalled(); expect(await job(a)).toBeNull();
    expect((await call("/v1/identity", "GET", rotated)).status).toBe(200);
    expect((await call("/v1/rooms/" + room.room_id, "GET", rotated)).status).toBe(200);
  });
  it("retains only hashed completion evidence for lost DELETE replies, then ACK erases it idempotently", async () => {
    const a = await create(); await call("/v1/safety/terms", "POST", a, { schema_version: 1, terms_version: TERMS_VERSION });
    const stub = await configured(a); const provider = vi.spyOn(globalThis, "fetch").mockImplementation(async (url, options) => {
      expect(String(url)).toBe("https://api.revenuecat.com/v2/projects/projSynthetic/customers/" + a.player_id); expect(options?.method).toBe("DELETE"); expect(options?.redirect).toBe("manual"); return new Response(null, { status: 200 });
    });
    // A pause left by a block whose end never arrived (safety-pause.ts) goes with the account.
    await env.PLAYERS.getByName(a.player_id).pauseSafety("p".repeat(22));
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    expect(await runInDurableObject(env.PLAYERS.getByName(a.player_id), (_, ctx) => ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='safety_pause'").toArray())).toEqual([]);
    expect((await call("/v1/identity", "GET", a)).status).toBe(401);
    expect((await call("/v1/rooms", "GET", a)).status).toBe(401);
    await evictDurableObject(stub);
    expect(await (await call("/v1/identity", "DELETE", a)).json()).toEqual({ deleted: true }); expect(provider).toHaveBeenCalledTimes(1);
    const archive = await stub.exportSnapshot(a.player_id); expect(archive).not.toContain(a.device_token); expect(archive).not.toContain(a.recovery_code);
    expect(await job(a)).toMatchObject({ state: "complete", next_at: null, device_hash: await digest(a.device_token) });
    vi.spyOn(Date, "now").mockReturnValue(realNow() + 60 * 86400000);
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    expect((await call("/v1/identity/deletion-ack", "POST", { ...a, device_token: "x".repeat(43) }, { schema_version: 1 })).status).toBe(401);
    for (let i = 0; i < 2; i++) expect(await (await call("/v1/identity/deletion-ack", "POST", a, { schema_version: 1 })).json()).toEqual({ schema_version: 1, acknowledged: true });
    expect(await job(a)).toBeNull(); expect((await call("/v1/identity", "DELETE", a)).status).toBe(401);
  });
  it("removes a completed receipt no phone acknowledges after ERASURE_RECEIPT_DAYS, keeping it until then", async () => {
    const a = await create(), stub = await configured(a), DAY = 86_400_000;
    vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 200 }));
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    const done = (await job(a))!; expect(done).toMatchObject({ state: "complete", next_at: null });
    const alarm = () => runInDurableObject(stub, async (_, ctx) => ctx.storage.getAlarm());
    expect(await alarm()).toBe(done.created_at + ERASURE_RECEIPT_DAYS * DAY);
    // An early wake keeps the receipt, so a lost DELETE reply can still be retried.
    expect(await runDurableObjectAlarm(stub)).toBe(true);
    expect(await job(a)).toEqual(done); expect(await alarm()).toBe(done.created_at + ERASURE_RECEIPT_DAYS * DAY);
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    vi.spyOn(Date, "now").mockReturnValue(done.created_at + ERASURE_RECEIPT_DAYS * DAY + 1000);
    expect(await runDurableObjectAlarm(stub)).toBe(true);
    expect(await job(a)).toBeNull(); expect(await alarm()).toBeNull();
    // The receipt is gone: a retry is refused, and the phone's late acknowledgement is a harmless repeat.
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(401);
    expect(await (await call("/v1/identity/deletion-ack", "POST", a, { schema_version: 1 })).json()).toEqual({ schema_version: 1, acknowledged: true });
  });
  it("tells only the credential that asked for the deletion that it is done once the receipt has expired", async () => {
    const boards = { ...env, CONFIG: configJson({ features: ["LEADERBOARDS"] }) } as Env, DAY = 86_400_000;
    const a = await create(), older = await create(), never = { ...a, player_id: "n".repeat(22) }, stranger = { ...a, device_token: "x".repeat(43) };
    vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 200 }));
    const remove = (account: Account) => call("/v1/identity", "DELETE", account, undefined, boards);
    const mark = (account: Account) => env.LEADERBOARD_MEMBERS.getByName(account.player_id).read();
    for (const account of [a, older]) { await configured(account); expect((await remove(account)).status).toBe(200); }
    // While the receipt is there and after it: someone who only knows the id reads what an id nobody had reads.
    const unknown = await (await remove(never)).json();
    const refused = async (account: Account) => { const response = await remove(account); expect(response.status).toBe(401); expect(await response.json()).toEqual(unknown); };
    await refused(stranger);
    // A deletion from before the hash was kept leaves only the mark.
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(older.player_id), (_, ctx) => { ctx.storage.sql.exec("UPDATE lb_member SET data=?", JSON.stringify({ schema_version: 1, boards: [], revision: 0, erased: true })); });
    vi.spyOn(Date, "now").mockReturnValue(Date.now() + ERASURE_RECEIPT_DAYS * DAY + 1000);
    for (const account of [a, older]) { expect(await runDurableObjectAlarm(env.SAFETY_PROFILES.getByName(account.player_id))).toBe(true); expect(await job(account)).toBeNull(); }
    await refused(stranger); await refused(older);
    expect(await (await remove(a)).json()).toEqual({ deleted: true });
    expect((await call("/v1/identity", "GET", a, undefined, boards)).status).toBe(401);
    // Only that phone's acknowledgement takes the hash away, and then nothing answers for it.
    const ack = (account: Account) => call("/v1/identity/deletion-ack", "POST", account, { schema_version: 1 }, boards);
    expect((await ack(stranger)).status).toBe(200); expect(await mark(a)).toMatchObject({ erased: true, erased_by: await digest(a.device_token) });
    for (let i = 0; i < 2; i++) expect(await (await ack(a)).json()).toEqual({ schema_version: 1, acknowledged: true });
    expect(await mark(a)).toEqual({ schema_version: 1, boards: [], revision: 0, erased: true });
    await refused(a);
  });
  it("never tells a replaced credential it is done while the identity lives", async () => {
    const a = await create(), hash = await digest(a.device_token);
    // A deletion that marked the boards and went no further, then a recovery to a new credential.
    await env.LEADERBOARD_MEMBERS.getByName(a.player_id).forget(hash);
    const next = { ...a, device_token: randomToken() };
    expect((await call("/v1/identity/recover", "POST", undefined, { player_id: a.player_id, recovery_code: a.recovery_code, idempotency_key: crypto.randomUUID(), next_device_token: next.device_token, next_recovery_code: randomToken() })).status).toBe(200);
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(401);
    expect((await call("/v1/identity", "GET", next)).status).toBe(200);
  });
  it("keeps a late completion's receipt ERASURE_RECEIPT_MIN_DAYS, and gives an older server's receipt its expiry on a retry", async () => {
    const a = await create(), stub = await configured(a), DAY = 86_400_000;
    vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 200 }));
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    const done = (await job(a))!;
    // A receipt an older server completed: no alarm, made 29 days ago.
    await runInDurableObject(stub, async (_, ctx) => { writeErasure(ctx.storage, { ...done, created_at: Date.now() - 29 * DAY }); await ctx.storage.deleteAlarm(); });
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    const kept = (await job(a))!, alarm = await runInDurableObject(stub, async (_, ctx) => ctx.storage.getAlarm());
    expect(alarm).toBe(Date.now() + ERASURE_RECEIPT_MIN_DAYS * DAY);
    // Completed on day 28 of its request: the alarm waits a full ERASURE_RECEIPT_MIN_DAYS after completion.
    await runInDurableObject(stub, async (_, ctx) => {
      writeErasure(ctx.storage, { ...kept, state: "accepted", next_at: Date.now() }); await ctx.storage.deleteAlarm();
    });
    await runInDurableObject(stub, async instance => { await (instance as unknown as { markErasureComplete(owner: string): Promise<void> }).markErasureComplete(a.player_id); });
    expect(await runInDurableObject(stub, async (_, ctx) => ctx.storage.getAlarm())).toBe(Date.now() + ERASURE_RECEIPT_MIN_DAYS * DAY);
  });
  it("holds provider failure durably and an alarm finishes cloud cleanup after the request closes", async () => {
    const a = await create(); await configured(a); const provider = vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 503 }));
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(503);
    expect(await job(a)).toMatchObject({ state: "pending", attempts: 1 });
    expect((await call("/v1/identity", "GET", a)).status).toBe(401);
    expect((await call("/v1/identity/deletion-ack", "POST", a, { schema_version: 1 })).status).toBe(401);
    provider.mockResolvedValue(new Response(null, { status: 404 })); await due(a);
    expect(await job(a)).toMatchObject({ state: "complete", attempts: 2 });
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
  });
  it("after the fast provider retries, retries daily with no limit and logs the stall; an explicit retry starts the fast ones again", async () => {
    const a = await create(); const stub = await configured(a); const provider = vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 503 }));
    const warn = vi.spyOn(console, "warn").mockImplementation(() => undefined);
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(503);
    for (let i = 0; i < 7; i++) await due(a);
    expect(provider).toHaveBeenCalledTimes(8); expect(await job(a)).toMatchObject({ state: "pending", attempts: 8 });
    for (let i = 0; i < 3; i++) {
      const before = Date.now();
      await runInDurableObject(stub, async (_, ctx) => { expect(await ctx.storage.getAlarm()).toBe(readErasure(ctx.storage)!.next_at); });
      await due(a);
      // The counter stays within what older code reads; the next try is a day out.
      const daily = (await job(a))!;
      expect(daily).toMatchObject({ state: "pending", attempts: ERASURE_FAST_ATTEMPTS });
      expect(daily.next_at! - before).toBeGreaterThanOrEqual(ERASURE_STALLED_RETRY_MS);
    }
    expect(provider).toHaveBeenCalledTimes(11);
    const stalls = warn.mock.calls.map(args => JSON.parse(String(args[0]))).filter(line => line.event === "erasure_provider_stalled");
    expect(stalls.length).toBe(4); expect(stalls.every(line => line.attempts === 8 && Object.keys(line).sort().join() === "attempts,daily,event")).toBe(true);
    provider.mockResolvedValue(new Response(null, { status: 200 }));
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200); expect(provider).toHaveBeenCalledTimes(12);
  });
  it("reserves retry after provider acceptance when another store temporarily refuses cleanup", async () => {
    const a = await create(); const stub = await configured(a); vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 200 }));
    const inbox = env.SAFETY_INBOX.getByName("moderation-v1");
    await runInDurableObject(inbox, async (_, ctx) => { ctx.storage.sql.exec("CREATE TABLE unknown_hold (data TEXT)"); });
    // Account data must not be forgotten after a failed substore deletion.
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(503);
    expect(await job(a)).toMatchObject({ state: "accepted" });
    await due(a); expect(await job(a)).toMatchObject({ state: "accepted", cleanup_attempts: 1 });
    await runInDurableObject(stub, async (_, ctx) => { expect(await ctx.storage.getAlarm()).not.toBeNull(); });
    await runInDurableObject(inbox, async (_, ctx) => { ctx.storage.sql.exec("DROP TABLE unknown_hold"); });
    await due(a); expect(await job(a)).toMatchObject({ state: "complete" });
  });
  it("preserves exact owner and credential across safety archive restore, with a coherent owned retry alarm", async () => {
    const a = await create(); const stub = await configured(a); vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 503 }));
    await call("/v1/identity", "DELETE", a); const snapshot = JSON.parse(await stub.exportSnapshot(a.player_id));
    const current = snapshot.payload.erasure as ErasureJob; current.next_at = current.created_at;
    snapshot.checksum = await digest(canonicalJson(snapshot.payload));
    const restored = env.SAFETY_PROFILES.get(env.SAFETY_PROFILES.newUniqueId()); expect((await restored.restoreSnapshot(a.player_id, canonicalJson(snapshot))).ok).toBe(true);
    const reread = JSON.parse(await restored.exportSnapshot(a.player_id)); expect(reread.payload.erasure.device_hash).toBe(await digest(a.device_token));
    await runInDurableObject(restored, async (_, ctx) => { expect(await ctx.storage.getAlarm()).toBe(reread.payload.erasure.next_at); });
    expect((await env.SAFETY_PROFILES.get(env.SAFETY_PROFILES.newUniqueId()).restoreSnapshot("z".repeat(22), canonicalJson(snapshot))).ok).toBe(false);
  });
  it("preserves completed-erasure profile absence so a restored completion receipt can be ACKed", async () => {
    const a = await create(); const source = await configured(a); vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null, { status: 200 }));
    expect((await call("/v1/identity", "DELETE", a)).status).toBe(200);
    const archive = await source.exportSnapshot(a.player_id), envelope = JSON.parse(archive);
    expect(envelope.payload.profile).toBeNull(); expect(envelope.payload.erasure.state).toBe("complete");
    const restored = env.SAFETY_PROFILES.get(env.SAFETY_PROFILES.newUniqueId()); expect((await restored.restoreSnapshot(a.player_id, archive)).ok).toBe(true);
    expect(await restored.deletionReceipt(a.player_id, await digest(a.device_token))).toBe(true);
    expect(await restored.acknowledgeDeletion(a.player_id, await digest(a.device_token))).toEqual({ ok: true, value: { schema_version: 1, acknowledged: true } });
    expect(await restored.deletionReceipt(a.player_id, await digest(a.device_token))).toBe(false);
    envelope.payload.profile = { schema_version: 1, owner: a.player_id, accepted_at: null, terms_version: null, blocks: [] };
    envelope.checksum = await digest(canonicalJson(envelope.payload));
    expect((await env.SAFETY_PROFILES.get(env.SAFETY_PROFILES.newUniqueId()).restoreSnapshot(a.player_id, canonicalJson(envelope))).ok).toBe(false);
  });
});
