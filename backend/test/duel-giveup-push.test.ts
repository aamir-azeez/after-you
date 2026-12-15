import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { CHAPTERS } from "../src/v2/chapters";
import { forgetFcmAccess, makeGaveUpHint, validGaveUpHint } from "../src/notifications";
import type { DuelView } from "../src/duels/model";
import { POLLEN_CLIENT, configJson as baseConfigJson, openCostly } from "./config";
import { madePublicDuel } from "./public-duel";

// The teammate's give-up push (duels/routes.ts giveUpRoute, public-match-rules.ts tellPartner, player.ts deliverPartnerLeftNotification): one push to the
// giver's teammate on the request that ended the duel, never to the giver or the other pair, once per duel. FCM is a mock; synthetic ids only.
type Account = { player_id: string; device_token: string };
const SECRET = "synthetic-pollen-secret-for-tests-only-0010";
const RELAY = "relay-isles@3";
const DAY = 86_400_000;
const FEATURES = ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "NOTIFICATIONS_ENABLED", "IOS_PUSH_ENABLED"];
const UNLIMITED = { limit: async () => ({ success: true }) };
let config: Record<string, unknown> = {};
let pushes: Record<string, unknown>[] = [];
let address = 0;
beforeAll(async () => {
  const keys = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  let raw = ""; for (const byte of new Uint8Array(await crypto.subtle.exportKey("pkcs8", keys.privateKey) as ArrayBuffer)) raw += String.fromCharCode(byte);
  config = { CONFIG: baseConfigJson({ features: [...FEATURES, ...CHAPTERS.map(row => row.flag)] }), POLLEN_SECRET: SECRET, TESTER_CODE_LIMITER: UNLIMITED,
    FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({ project_id: "afteryou-synthetic", client_email: "test@afteryou-synthetic.iam.gserviceaccount.com", private_key: `-----BEGIN PRIVATE KEY-----\n${btoa(raw)}\n-----END PRIVATE KEY-----\n` }) };
});
const shared = env as unknown as Record<string, unknown>;
beforeEach(() => {
  Object.assign(shared, config);
  pushes = [];
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const url = String(input instanceof Request ? input.url : input);
    if (url === "https://oauth2.googleapis.com/token") return Response.json({ access_token: "synthetic-oauth-access-token", expires_in: 3600 });
    if (url.startsWith("https://fcm.googleapis.com/")) { pushes.push(JSON.parse(String(init?.body)).message); return Response.json({ name: "projects/afteryou-synthetic/messages/synthetic" }); }
    throw new Error("unexpected fetch");
  });
});
afterEach(async () => { for (const key of Object.keys(config)) delete shared[key]; forgetFcmAccess(); vi.restoreAllMocks(); await reset(); });

async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, unknown> = config, extra: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://giveup.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...extra },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env, ...openCostly(env) }, vars) as Env);
}
async function ok<T = Record<string, unknown>>(response: Promise<Response>): Promise<T> {
  const answer = await response, text = await answer.text();
  expect(answer.status, text).toBe(200);
  return JSON.parse(text) as T;
}
async function create(): Promise<Account> { const answer = await call("/v1/identity", "POST", undefined, {}); expect(answer.status).toBe(201); return answer.json<Account>(); }
async function befriend(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
}
async function partner(a: Account, b: Account): Promise<void> {
  await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
  await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
}
/** Old enough, with turns beside two partners, as the board's account rule wants (the same seeding test/duels.test.ts uses). */
async function season(account: Account): Promise<void> {
  await runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, ctx) => {
    ctx.storage.sql.exec("UPDATE identity SET data=json_set(data,'$.created_at',?) WHERE id=1", new Date(Date.now() - 8 * DAY).toISOString());
    ctx.storage.sql.exec("CREATE TABLE IF NOT EXISTS room_index (room_id TEXT PRIMARY KEY, api_version INTEGER NOT NULL, state TEXT NOT NULL, activity_ms INTEGER NOT NULL, observed_at INTEGER NOT NULL, checked_at INTEGER NOT NULL, entry TEXT)");
    for (let index = 0; index < 2; index++) {
      const entry = { ok: true, value: { membership: { host_id: account.player_id, guest_id: `partner${index}`.padEnd(22, "x"), you_are_host: true }, revision: 5 } };
      ctx.storage.sql.exec("INSERT INTO room_index VALUES (?,?,?,?,?,?,?)", `room${index}`.padEnd(22, "r"), 2, "finished", 0, 0, 0, JSON.stringify(entry));
    }
  });
}
const register = async (account: Account, binding: string, token: string, extra: Record<string, string> = {}) =>
  expect((await call("/v1/notifications/registration", "POST", account, { schema_version: 1, token, binding_epoch: binding }, config, extra)).status).toBe(200);
const iosHeaders = (categories: string) => ({ "X-AfterYou-Platform": "ios", "X-AfterYou-Push-Categories": categories });
const giveUp = (account: Account, duel: DuelView, vars: Record<string, unknown> = config) => call(`/v1/duels/${RELAY}/${duel.duel_id}/give-up`, "POST", account, { schema_version: 1 }, vars);
const gaveUpPushes = () => pushes.filter(message => (message.data as { kind?: string }).kind === "duel_partner_gave_up");
async function runningDuel(mate: { token: string; headers: Record<string, string> } = { token: "synthetic-android-token-b2", headers: {} }) {
  const [a1, a2, b1, b2] = await Promise.all([create(), create(), create(), create()]);
  await befriend(a1, a2); await befriend(b1, b2); await befriend(a1, b1);
  await partner(a1, a2); await partner(b1, b2);
  for (const account of [a1, a2, b1, b2]) await season(account);
  await register(a1, "a".repeat(22), "synthetic-android-token-a1");
  await register(a2, "b".repeat(22), "synthetic-android-token-a2");
  await register(b1, "c".repeat(22), "synthetic-android-token-b1");
  await register(b2, "d".repeat(22), mate.token, mate.headers);
  const duel = (await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY }))).duel;
  await ok(call(`/v1/duels/${RELAY}/${duel.duel_id}/accept`, "POST", b1, { schema_version: 1 }));
  return { a1, a2, b1, b2, duel };
}

describe("the teammate's give-up push", () => {
  it("words the hint with its duel as the once-only event", () => {
    const hint = makeGaveUpHint("a".repeat(32));
    expect(hint).toEqual({ schema_version: "1", event_id: `gaveup_${"a".repeat(32)}`, kind: "duel_partner_gave_up", duel_id: "a".repeat(32) });
    expect(validGaveUpHint(hint)).toBe(true);
    expect(validGaveUpHint({ ...hint, extra: "x" })).toBe(false);
    expect(validGaveUpHint({ ...hint, duel_id: "b".repeat(32) })).toBe(false);
    expect(validGaveUpHint({ ...hint, duel_id: "nothex" })).toBe(false);
  });

  it("pushes only the giver's teammate, once, with the approved line for an iPhone, and nothing again on a retry", async () => {
    const { b1, b2, duel } = await runningDuel();
    expect(gaveUpPushes()).toEqual([]);
    await ok(giveUp(b1, duel));
    const sent = gaveUpPushes();
    expect(sent.map(message => message.token)).toEqual(["synthetic-android-token-b2"]);
    expect(sent[0]!.data).toMatchObject({ kind: "duel_partner_gave_up", duel_id: duel.duel_id, event_id: `gaveup_${duel.duel_id}` });
    expect(Object.keys(sent[0]!.data as object).sort()).toEqual(["binding_epoch", "duel_id", "event_id", "kind", "schema_version"]);
    // A retried give-up, and the teammate's own tap after it, push nothing more.
    await ok(giveUp(b1, duel));
    await ok(giveUp(b2, duel));
    expect(gaveUpPushes().length).toBe(1);
    // The same hint sent again to the same Player is dropped by its finished-push memory.
    await env.PLAYERS.getByName(b2.player_id).deliverPartnerLeftNotification(b2.player_id, makeGaveUpHint(duel.duel_id));
    expect(gaveUpPushes().length).toBe(1);
    expect(pushes.some(message => message.token === "synthetic-android-token-a1" || message.token === "synthetic-android-token-a2")).toBe(false);
  });

  it("gives an iPhone the approved line, and an iPhone with turns off gets none", async () => {
    const { b1, duel } = await runningDuel({ token: "synthetic-iphone-turns-0002", headers: iosHeaders("turns") });
    await ok(giveUp(b1, duel));
    const [message] = gaveUpPushes();
    expect(message!.token).toBe("synthetic-iphone-turns-0002");
    expect((message!.apns as { payload: { aps: { alert: unknown } } }).payload.aps.alert).toEqual({ title: "Your teammate gave up this duel.", body: "" });
    pushes = [];
    const off = await runningDuel({ token: "synthetic-iphone-hosting-02", headers: iosHeaders("hosting") });
    await ok(giveUp(off.b1, off.duel));
    expect(gaveUpPushes()).toEqual([]);
  });

  it("a public seat that never entered its room gives up the same way: the side ends, the teammate is pushed and told, and it counts", async () => {
    const [a1, a2, b1, b2] = await Promise.all([create(), create(), create(), create()]);
    await register(a1, "a".repeat(22), "synthetic-android-token-a1");
    await register(a2, "b".repeat(22), "synthetic-android-token-a2");
    const made = await madePublicDuel([a1, a2, b1, b2].map(account => account.player_id), RELAY);
    expect(made.public!.seats.some(seat => seat.entered)).toBe(false);
    const answer = await ok<{ duel: DuelView; left?: boolean }>(giveUp(a2, made as unknown as DuelView));
    expect(answer.left).toBeUndefined();
    expect(answer.duel).toMatchObject({ status: "decided", result: { outcome: "lost", reason: "left" } });
    expect(answer.duel.sides[0]).toMatchObject({ left: true, gave_up_by: 1 });
    expect(gaveUpPushes().map(message => message.token)).toEqual(["synthetic-android-token-a1"]);
    // The teammate reads the side as ended by the give up, never as an open spot.
    const seen = (await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${made.duel_id}`, "GET", a1))).duel;
    expect(seen.sides[0]).toMatchObject({ left: true, gave_up_by: 1, seats: [{ open: false, you: true }, { open: false, you: false }] });
    expect(seen.public).toMatchObject({ seats_open: 0 });
    // The giver's own row counts it toward the cap (public-match-rules.ts max_leaves); the teammate's does not.
    const giveUps = async (account: Account) => (await env.LEADERBOARD_MEMBERS.getByName(account.player_id).partyRead(Date.now())).give_ups ?? [];
    expect((await giveUps(a2)).map(item => item.duel_id)).toEqual([made.duel_id]);
    expect(await giveUps(a1)).toEqual([]);
  });

  it("sends nothing with notifications off", async () => {
    const { b1, duel } = await runningDuel();
    const off = { ...config, CONFIG: baseConfigJson({ features: [...FEATURES.filter(name => name !== "NOTIFICATIONS_ENABLED"), ...CHAPTERS.map(row => row.flag)] }) };
    shared.CONFIG = off.CONFIG;
    await ok(giveUp(b1, duel, off));
    expect(gaveUpPushes()).toEqual([]);
  });
});
