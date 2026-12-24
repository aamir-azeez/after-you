import { env } from "cloudflare:workers";
import { evictDurableObject, reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { CHAPTERS } from "../src/v2/chapters";
import { SOCIAL_KINDS, forgetFcmAccess, makeSocialHint, validSocialHint, type SocialKind } from "../src/notifications";
import { announceDuelNews } from "../src/duels/news";
import { SOCIAL_PUSH_DAILY } from "../src/social-push";
import { meterRows } from "./meter";
import { becameResult, type Duel, type Milestone } from "../src/duels/model";
import { POLLEN_CLIENT, configJson as baseConfigJson, openCostly } from "./config";

// The social pushes (social-push.ts, player.ts deliverSocialNotification): a friend request, its acceptance, a duel team invite and
// a duel result, each one push to the player it concerns, on the main notification setting. FCM is a mock; synthetic ids only.
type Account = { player_id: string; device_token: string };
const SECRET = "synthetic-pollen-secret-for-tests-only-0011";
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
afterEach(async () => { for (const key of Object.keys(config)) delete shared[key]; forgetFcmAccess(); vi.restoreAllMocks(); vi.useRealTimers(); await reset(); });

async function call(path: string, method = "GET", account?: Account, body?: unknown, extra: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://social.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...extra },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env, ...openCostly(env) }, config) as Env);
}
async function ok<T = Record<string, unknown>>(response: Promise<Response>): Promise<T> {
  const answer = await response, text = await answer.text();
  expect(answer.status, text).toBe(200);
  return JSON.parse(text) as T;
}
async function create(): Promise<Account> { const answer = await call("/v1/identity", "POST", undefined, {}); expect(answer.status).toBe(201); return answer.json<Account>(); }
// The new app with friend alerts on; `OLD` is what 0.9.0, or a new app with the switch off, sends.
const OLD: Record<string, string> = {}, OPTED = { "X-AfterYou-Friend-Alerts": "1" };
const register = async (account: Account, binding: string, token: string, extra: Record<string, string> = {}, alerts: Record<string, string> = OPTED) =>
  expect((await call("/v1/notifications/registration", "POST", account, { schema_version: 1, token, binding_epoch: binding }, { ...extra, ...alerts })).status).toBe(200);
const iosHeaders = (categories: string) => ({ "X-AfterYou-Platform": "ios", "X-AfterYou-Push-Categories": categories });
const request = (from: Account, to: Account) => ok<{ request_id: string }>(call("/v1/friends/request", "POST", from, { schema_version: 1, friend_code: to.player_id }));
const accept = (who: Account, from: Account, request_id: string) => ok(call("/v1/friends/accept", "POST", who, { schema_version: 1, player_id: from.player_id, request_id }));
const of = (kind: SocialKind) => pushes.filter(message => (message.data as { kind?: string }).kind === kind);
const tokens = (kind: SocialKind) => of(kind).map(message => message.token);

describe("the social hint", () => {
  it("names only its kind and an opaque once-only event, and refuses anything else", async () => {
    for (const kind of SOCIAL_KINDS) {
      const hint = await makeSocialHint(kind, "some request");
      expect(Object.keys(hint)).toEqual(["schema_version", "event_id", "kind"]);
      expect(validSocialHint(hint)).toBe(true);
      expect(hint).toEqual(await makeSocialHint(kind, "some request"));
      expect(hint.event_id).not.toEqual((await makeSocialHint(kind, "another request")).event_id);
      expect(validSocialHint({ ...hint, extra: "x" })).toBe(false);
      expect(validSocialHint({ ...hint, event_id: "x".repeat(37) })).toBe(false);
    }
    const request = await makeSocialHint("friend_request", "k");
    expect(validSocialHint({ ...request, kind: "friend_accepted" })).toBe(false);
    expect(validSocialHint({ ...request, kind: "unknown_kind" })).toBe(false);
  });
});

describe("friend request and acceptance", () => {
  it("pushes the player asked, never the asker, and the asker hears the yes", async () => {
    const [a, b] = await Promise.all([create(), create()]);
    await register(a, "a".repeat(22), "synthetic-android-token-a");
    await register(b, "b".repeat(22), "synthetic-android-token-b");
    const sent = await request(a, b);
    expect(tokens("friend_request")).toEqual(["synthetic-android-token-b"]);
    expect(Object.keys(of("friend_request")[0]!.data as object).sort()).toEqual(["binding_epoch", "event_id", "kind", "schema_version"]);
    expect(JSON.stringify(pushes)).not.toContain(a.player_id);
    await accept(b, a, sent.request_id);
    expect(tokens("friend_accepted")).toEqual(["synthetic-android-token-a"]);
    // A repeat of the acceptance, and of the request, tells nobody again.
    await accept(b, a, sent.request_id);
    expect(tokens("friend_accepted").length).toBe(1);
    expect(tokens("friend_request").length).toBe(1);
  });

  it("tells nobody who blocked the sender, in either direction", async () => {
    const [a, b, c] = await Promise.all([create(), create(), create()]);
    for (const [account, index] of [[a, "a"], [b, "b"], [c, "c"]] as const) await register(account, index.repeat(22), `synthetic-android-token-${index}`);
    const first = await request(a, b);
    await ok(call("/v1/safety/blocks/" + a.player_id, "POST", b, { schema_version: 1, request_id: first.request_id }));
    pushes = [];
    expect((await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id })).status).toBe(403);
    // The blocker's own request to the one they blocked is refused the same way.
    expect((await call("/v1/friends/request", "POST", b, { schema_version: 1, friend_code: a.player_id })).status).toBe(403);
    expect(pushes).toEqual([]);
  });

  it("holds a burst of one kind to one push a minute", async () => {
    const [target, ...askers] = await Promise.all([create(), create(), create(), create()]);
    await register(target, "t".repeat(22), "synthetic-android-token-t");
    for (const asker of askers) await request(asker, target);
    expect(tokens("friend_request")).toEqual(["synthetic-android-token-t"]);
  });

  it("gives an iPhone the app's own line, and an iPhone with turns off none", async () => {
    const [a, b, c] = await Promise.all([create(), create(), create()]);
    await register(b, "b".repeat(22), "synthetic-iphone-turns-0001", iosHeaders("turns"));
    await register(c, "c".repeat(22), "synthetic-iphone-hosting-01", iosHeaders("hosting"));
    await request(a, b); await request(a, c);
    expect(tokens("friend_request")).toEqual(["synthetic-iphone-turns-0001"]);
    const alert = (of("friend_request")[0]!.apns as { payload: { aps: { alert: unknown } }; headers: Record<string, string> });
    expect(alert.payload.aps.alert).toEqual({ title: "You have a new friend request.", body: "" });
  });

  it("sends an old registration none of them, on either platform", async () => {
    const [a, b, c, d] = await Promise.all([create(), create(), create(), create()]);
    await register(b, "b".repeat(22), "synthetic-android-token-b", {}, OLD);
    await register(c, "c".repeat(22), "synthetic-iphone-turns-0001", iosHeaders("turns"), OLD);
    await register(d, "d".repeat(22), "synthetic-android-token-d");
    const [first, second] = [await request(a, b), await request(a, c)];
    await accept(b, a, first.request_id); await accept(c, a, second.request_id);
    await announceDuelNews(env as unknown as Env, [{ duel_id: "d".repeat(32), at: 1, recipients: [b.player_id, c.player_id], result: true }]);
    expect(pushes).toEqual([]);
    // Turning them off again takes the opt in back.
    await register(d, "d".repeat(22), "synthetic-android-token-d", {}, OLD);
    await request(a, d);
    expect(pushes).toEqual([]);
  });

  it("keeps the gap and the daily limit after the object is evicted, at one row per push and none for a skipped one", async () => {
    const [target, ...askers] = await Promise.all(Array.from({ length: SOCIAL_PUSH_DAILY + 3 }, create));
    await register(target!, "t".repeat(22), "synthetic-android-token-t");
    const player = env.PLAYERS.getByName(target!.player_id);
    const written = async (asker: Account) => (await meterRows({ player }, () => runInDurableObject(player, async instance =>
      instance.deliverSocialNotification(target!.player_id, await makeSocialHint("friend_request", asker.player_id))), /social_push/)).rows.player!.written;
    vi.useFakeTimers({ toFake: ["Date"], now: Date.now() });
    await written(askers[0]!);
    expect(pushes.length).toBe(1);
    await evictDurableObject(player);
    expect(await written(askers[1]!)).toBe(0);
    expect(pushes.length).toBe(1);
    for (let index = 1; index < SOCIAL_PUSH_DAILY; index++) {
      vi.setSystemTime(Date.now() + 61_000);
      expect(await written(askers[index]!)).toBe(1);
    }
    expect(pushes.length).toBe(SOCIAL_PUSH_DAILY);
    await evictDurableObject(player);
    vi.setSystemTime(Date.now() + 61_000);
    expect(await written(askers[SOCIAL_PUSH_DAILY]!)).toBe(0);
    expect(pushes.length).toBe(SOCIAL_PUSH_DAILY);
    vi.setSystemTime(Date.now() + 86_400_000);
    expect(await written(askers[SOCIAL_PUSH_DAILY + 1]!)).toBe(1);
    expect(pushes.length).toBe(SOCIAL_PUSH_DAILY + 1);
  });

  it("sends nothing with notifications off or no phone registered", async () => {
    const [a, b] = await Promise.all([create(), create()]);
    await request(a, b);
    expect(pushes).toEqual([]);
    await register(b, "b".repeat(22), "synthetic-android-token-b");
    const off = baseConfigJson({ features: [...FEATURES.filter(name => name !== "NOTIFICATIONS_ENABLED"), ...CHAPTERS.map(row => row.flag)] });
    shared.CONFIG = off;
    const c = await create();
    await request(c, b);
    expect(pushes).toEqual([]);
  });
});

describe("duel invite and result", () => {
  it("pushes the friend asked to team up, once an hour for the same pair, and never the inviter", async () => {
    const [a, b] = await Promise.all([create(), create()]);
    await register(a, "a".repeat(22), "synthetic-android-token-a");
    await register(b, "b".repeat(22), "synthetic-android-token-b");
    await accept(b, a, (await request(a, b)).request_id);
    pushes = [];
    await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
    expect(tokens("duel_invite")).toEqual(["synthetic-android-token-b"]);
    await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
    expect(tokens("duel_invite").length).toBe(1);
    expect(tokens("friend_request")).toEqual([]);
  });

  it("refuses an invite across a block without a push", async () => {
    const [a, b] = await Promise.all([create(), create()]);
    await register(b, "b".repeat(22), "synthetic-android-token-b");
    const made = await request(a, b);
    await accept(b, a, made.request_id);
    await ok(call("/v1/safety/blocks/" + a.player_id, "POST", b, { schema_version: 1, request_id: made.request_id }));
    pushes = [];
    expect((await call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id })).status).toBeGreaterThanOrEqual(400);
    expect(pushes).toEqual([]);
  });

  it("pushes every recipient of a news item that carries a result, and only those", async () => {
    const [a, b, c] = await Promise.all([create(), create(), create()]);
    await register(a, "a".repeat(22), "synthetic-android-token-a");
    await register(b, "b".repeat(22), "synthetic-android-token-b");
    await register(c, "c".repeat(22), "synthetic-android-token-c");
    const duel_id = "d".repeat(32);
    await announceDuelNews(env as unknown as Env, [{ duel_id, at: 1, recipients: [a.player_id, b.player_id] }]);
    expect(of("duel_result")).toEqual([]);
    await announceDuelNews(env as unknown as Env, [{ duel_id, at: 2, recipients: [a.player_id, b.player_id], result: true }]);
    expect(tokens("duel_result").sort()).toEqual(["synthetic-android-token-a", "synthetic-android-token-b"]);
    // The same result again is dropped by each Player's memory.
    await announceDuelNews(env as unknown as Env, [{ duel_id, at: 3, recipients: [a.player_id, b.player_id], result: true }]);
    expect(tokens("duel_result").length).toBe(2);
  });

  it("counts a duel as a result only when it was just decided with one, and a leave has its own push", () => {
    const duel = (status: string, reason?: string) => ({ status, accepted_ms: 1, sides: [], result: reason ? { reason } : null }) as unknown as Duel;
    const before = (status: string): Milestone => ({ shared: JSON.stringify([status, 1, []]), rooms: [] });
    expect(becameResult(before("running"), duel("decided", "faster"))).toBe(true);
    expect(becameResult(before("running"), duel("decided", "draw"))).toBe(true);
    expect(becameResult(before("decided"), duel("decided", "faster"))).toBe(false);
    expect(becameResult(null, duel("decided", "faster"))).toBe(false);
    expect(becameResult(before("running"), duel("decided", "left"))).toBe(false);
    expect(becameResult(before("running"), duel("decided", "erased"))).toBe(false);
    expect(becameResult(before("running"), duel("expired", "nobody_joined"))).toBe(false);
  });
});
