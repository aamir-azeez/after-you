import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { CHAPTERS } from "../src/v2/chapters";
import { RELAY_FLAG } from "./relay-chain";
import { forgetFcmAccess, makeMatchHint, validMatchHint } from "../src/notifications";
import { queueName } from "../src/queue/rules";
import type { MatchQueue } from "../src/queue/match-queue";
import { POLLEN_CLIENT, configJson } from "./config";
import { PUBLIC_DUELS_HEADER } from "../src/public-policy";

// The "Match found!" push (queue/routes.ts matchAll, player.ts deliverMatchNotification): one per matched player, only for a match
// finished just now, on the main notification setting. FCM is a mock; synthetic identities and tokens only.
type Account = { player_id: string; device_token: string };
const SECRET = "synthetic-pollen-secret-for-tests-only-0009";
const RELAY = "relay-isles@3";
const CHAPTER_FLAGS = CHAPTERS.flatMap(row => row.flag ? [row.flag] : []);
const FEATURES = [...new Set(["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", RELAY_FLAG, ...CHAPTER_FLAGS, "ENERGY", "MATCH_QUEUE_DUELS", "MATCH_QUEUE_FRIENDS", "NOTIFICATIONS_ENABLED", "IOS_PUSH_ENABLED"])];
const UNLIMITED = { limit: async () => ({ success: true }) };
let config: Record<string, unknown> = {};
let pushes: Record<string, unknown>[] = [];
let address = 0;
beforeAll(async () => {
  const keys = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  let raw = ""; for (const byte of new Uint8Array(await crypto.subtle.exportKey("pkcs8", keys.privateKey) as ArrayBuffer)) raw += String.fromCharCode(byte);
  config = { CONFIG: configJson({ features: FEATURES }), POLLEN_SECRET: SECRET, TESTER_CODE_LIMITER: UNLIMITED,
    FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({ project_id: "afteryou-synthetic", client_email: "test@afteryou-synthetic.iam.gserviceaccount.com", private_key: `-----BEGIN PRIVATE KEY-----\n${btoa(raw)}\n-----END PRIVATE KEY-----\n` }) };
});
const shared = env as unknown as Record<string, unknown>;
beforeEach(() => {
  // The Player objects read the real env, so the vars go there too.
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

async function call(path: string, method = "GET", account?: Account, body?: unknown, extra: Record<string, string> = {}, vars: Record<string, unknown> = config): Promise<Response> {
  return worker.fetch(new Request("https://push.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...extra },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env }, vars) as Env);
}
async function player(): Promise<Account> {
  const account = await (await call("/v1/identity", "POST", undefined, {})).json<Account>();
  const knows = { [PUBLIC_DUELS_HEADER]: "1" };
  const { terms_version } = await (await call("/v1/safety/terms", "GET", account, undefined, knows)).json<{ terms_version: string }>();
  expect((await call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, knows)).status).toBe(200);
  return account;
}
const register = async (account: Account, binding: string, token: string, extra: Record<string, string> = {}) =>
  expect((await call("/v1/notifications/registration", "POST", account, { schema_version: 1, token, binding_epoch: binding }, extra)).status).toBe(200);
const join = (account: Account, vars: Record<string, unknown> = config) => call("/v1/queue/friend", "POST", account, { schema_version: 1, idempotency_key: crypto.randomUUID(), levels: [RELAY] }, {}, vars);
const matchPushes = () => pushes.filter(message => (message.data as { kind?: string }).kind === "match_found");
const links = (account: Account) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => state.storage.sql.exec<{ room_id: string }>("SELECT room_id FROM rooms").toArray().map(row => row.room_id));
const iosHeaders = (categories: string) => ({ "X-AfterYou-Platform": "ios", "X-AfterYou-Push-Categories": categories });

describe("the Match found push", () => {
  it("words the hint's keys exactly and tells a duel from a room", () => {
    const hint = makeMatchHint("a".repeat(32), "friend", "R".repeat(22));
    expect(validMatchHint(hint)).toBe(true);
    expect(validMatchHint({ ...hint, mode: "duel" })).toBe(false);
    expect(validMatchHint({ ...hint, extra: "x" })).toBe(false);
    expect(validMatchHint(makeMatchHint("a".repeat(32), "duel", "b".repeat(32)))).toBe(true);
    expect(validMatchHint({ ...hint, event_id: "match_nothex" })).toBe(false);
  });

  it("sends one push to each matched player, once, with the owner's words for iOS and the room it made", async () => {
    const [a, b, c] = [await player(), await player(), await player()];
    await register(a, "a".repeat(22), "synthetic-android-token-0001");
    await register(b, "b".repeat(22), "synthetic-iphone-turns-0001", iosHeaders("turns"));
    await register(c, "c".repeat(22), "synthetic-android-token-0003");
    expect((await join(a)).status).toBe(200);
    expect(matchPushes()).toEqual([]);
    expect((await join(b)).status).toBe(200);
    const sent = matchPushes();
    expect(sent.map(message => message.token).sort()).toEqual(["synthetic-android-token-0001", "synthetic-iphone-turns-0001"]);
    const [room] = await links(a);
    expect(await links(b)).toEqual([room]);
    for (const message of sent) {
      const data = message.data as Record<string, string>;
      expect(Object.keys(data).sort()).toEqual(["binding_epoch", "event_id", "kind", "mode", "schema_version", "target_id"]);
      expect(data).toMatchObject({ kind: "match_found", mode: "friend", target_id: room });
    }
    const iphone = sent.find(message => message.token === "synthetic-iphone-turns-0001")!;
    expect((iphone.apns as { payload: { aps: { alert: unknown } } }).payload.aps.alert).toEqual({ title: "Match found!", body: "Your room is ready." });
    expect(sent.find(message => message.token === "synthetic-android-token-0001")!.apns).toBeUndefined();
    // A repeat of the same match (a retry taking up the claim) finishes "again", and the Player's memory drops a repeated event: nothing more is sent.
    const matchId = await runInDurableObject(env.MATCH_QUEUE.getByName(queueName("friend")), async (queue: MatchQueue) =>
      [...(queue as unknown as { matches: Map<string, { match_id: string }> }).matches.keys()][0]);
    expect(await env.MATCH_QUEUE.getByName(queueName("friend")).finish(matchId, { room_id: room }, Date.now())).toBe("again");
    const hint = makeMatchHint(matchId, "friend", room);
    await env.PLAYERS.getByName(a.player_id).deliverMatchNotification(a.player_id, hint);
    await env.PLAYERS.getByName(a.player_id).deliverMatchNotification(a.player_id, hint);
    expect(matchPushes().length).toBe(2);
  });

  it("sends nothing when the finish was lost", async () => {
    const [a, b] = [await player(), await player()];
    await register(a, "a".repeat(22), "synthetic-android-token-0001");
    await register(b, "b".repeat(22), "synthetic-android-token-0002");
    await join(a);
    const lost = { ...config, MATCH_QUEUE: new Proxy(env.MATCH_QUEUE, { get(target, key) {
      if (key !== "getByName") return Reflect.get(target, key).bind?.(target) ?? Reflect.get(target, key);
      return (name: string) => new Proxy(target.getByName(name), { get(stub, method) { return method === "finish" ? async () => false : Reflect.get(stub, method); } });
    } }) };
    expect((await join(b, lost)).status).toBe(200);
    expect(matchPushes()).toEqual([]);
  });

  it("obeys the notification switches: an iPhone with turns off gets none, and nobody does with notifications off", async () => {
    const [a, b, c, d] = [await player(), await player(), await player(), await player()];
    await register(a, "a".repeat(22), "synthetic-iphone-hosting-01", iosHeaders("hosting"));
    await register(b, "b".repeat(22), "synthetic-android-token-0002");
    await join(a);
    await join(b);
    expect(matchPushes().map(message => message.token)).toEqual(["synthetic-android-token-0002"]);
    // With notifications off in CONFIG, nobody is told.
    pushes = [];
    const off = { ...config, CONFIG: configJson({ features: FEATURES.filter(name => name !== "NOTIFICATIONS_ENABLED") }) };
    await register(c, "c".repeat(22), "synthetic-android-token-0003");
    await register(d, "d".repeat(22), "synthetic-android-token-0004");
    shared.CONFIG = off.CONFIG;
    await join(c, off);
    await join(d, off);
    expect(matchPushes()).toEqual([]);
  });
});
