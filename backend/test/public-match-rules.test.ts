import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { CHAPTERS } from "../src/v2/chapters";
import { forgetFcmAccess, makeMatchLeftHint, validMatchLeftHint } from "../src/notifications";
import { PUBLIC_MATCH_RULES, idleEndsAt, leaveFreeAt, leaveKey, notedLeaves } from "../src/public-match-rules";
import { endsAt, type DuelView } from "../src/duels/model";
import { newPublicDuel } from "../src/duels/public";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { PUBLIC_DUELS_HEADER } from "../src/public-policy";
import { JOIN_VERSIONS, RELAY_FLAG, RELAY_KEY } from "./relay-chain";
import { POLLEN_CLIENT, configJson, openCostly } from "./config";
import { madePublicDuel } from "./public-duel";

// The public match rules (public-match-rules.ts), one module for public duels and the queue's public Play with a friend
// rooms: the shared idle time, the shared leave count and hold, and the partner's push when a queue room's other player
// closes it or erases their account. FCM is a mock; synthetic ids only.
type Account = { player_id: string; device_token: string };
type Inbox = { rooms: { room_id: string; status: string; expired?: true; match_left?: true }[] };
const SECRET = "synthetic-pollen-secret-for-tests-only-0011";
const RELAY = "relay-isles@3";
const DAY = 86_400_000, T0 = Date.UTC(2026, 11, 1);
const FEATURES = ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", "MATCH_QUEUE_FRIENDS", "MATCH_QUEUE_DUELS", "NOTIFICATIONS_ENABLED", RELAY_FLAG];
const UNLIMITED = { limit: async () => ({ success: true }) };
let config: Record<string, unknown> = {};
let pushes: { token: string; data: Record<string, string> }[] = [];
let address = 0;
beforeAll(async () => {
  const keys = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  let raw = ""; for (const byte of new Uint8Array(await crypto.subtle.exportKey("pkcs8", keys.privateKey) as ArrayBuffer)) raw += String.fromCharCode(byte);
  config = { CONFIG: configJson({ features: [...new Set([...FEATURES, ...CHAPTERS.flatMap(row => row.flag ? [row.flag] : [])])] }), POLLEN_SECRET: SECRET, TESTER_CODE_LIMITER: UNLIMITED,
    FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({ project_id: "afteryou-synthetic", client_email: "test@afteryou-synthetic.iam.gserviceaccount.com", private_key: `-----BEGIN PRIVATE KEY-----\n${btoa(raw)}\n-----END PRIVATE KEY-----\n` }) };
});
const shared = env as unknown as Record<string, unknown>;
beforeEach(async () => {
  Object.assign(shared, config);
  await forgetViews(boardKeys());
  pushes = [];
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const url = String(input instanceof Request ? input.url : input);
    if (url === "https://oauth2.googleapis.com/token") return Response.json({ access_token: "synthetic-oauth-access-token", expires_in: 3600 });
    if (url.startsWith("https://fcm.googleapis.com/")) { pushes.push(JSON.parse(String(init?.body)).message); return Response.json({ name: "projects/afteryou-synthetic/messages/synthetic" }); }
    throw new Error("unexpected fetch");
  });
});
afterEach(async () => { for (const key of Object.keys(config)) delete shared[key]; forgetFcmAccess(); vi.restoreAllMocks(); await reset(); });

async function call(path: string, method = "GET", account?: Account, body?: unknown, extra: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://public-match.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...extra },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env, ...openCostly(env) }, config) as Env);
}
async function ok<T = Record<string, unknown>>(response: Promise<Response>): Promise<T> {
  const answer = await response, text = await answer.text();
  expect(answer.status, text).toBe(200);
  return JSON.parse(text) as T;
}
const codeOf = async (response: Promise<Response>) => { const answer = await response; return `${answer.status} ${((await answer.json<{ error?: { code: string } }>()).error?.code ?? "ok")}`; };
async function player(token: string): Promise<Account> {
  const answer = await call("/v1/identity", "POST", undefined, {}); expect(answer.status).toBe(201);
  const account = await answer.json<Account>();
  const knows = { [PUBLIC_DUELS_HEADER]: "1" };
  const { terms_version } = await ok<{ terms_version: string }>(call("/v1/safety/terms", "GET", account, undefined, knows));
  await ok(call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, knows));
  expect((await call("/v1/notifications/registration", "POST", account, { schema_version: 1, token, binding_epoch: token.slice(-22) })).status).toBe(200);
  return account;
}
const queue = (account: Account, mode: "friend" | "duel" = "friend") =>
  call(`/v1/queue/${mode}`, "POST", account, { schema_version: 1, idempotency_key: crypto.randomUUID(), levels: [RELAY] });
/** A queue room for two strangers: the second join hosts it. */
async function matched(first: Account, second: Account): Promise<string> {
  await ok(queue(first));
  return (await ok<{ entries: { match?: { room_id: string } }[] }>(queue(second))).entries[0].match!.room_id;
}
const close = (account: Account, roomId: string) => call(`/v2/rooms/${roomId}`, "DELETE", account);
const inbox = async (account: Account, version: string) => (await ok<Inbox>(call("/v1/room-inbox", "GET", account, undefined, { "X-AfterYou-Room-Inbox": version }))).rooms;
const leaves = async (account: Account) => (await env.LEADERBOARD_MEMBERS.getByName(account.player_id).partyRead(Date.now())).give_ups ?? [];
const leftPushes = () => pushes.filter(message => message.data.kind === "match_partner_left");
const tokenFor = (name: string) => `synthetic-android-token-${name}`.padEnd(40, "x");

describe("the shared numbers", () => {
  it("are one week idle and three leaves a day, for duels and rooms alike", () => {
    expect(PUBLIC_MATCH_RULES).toEqual({ idle_ms: 7 * DAY, max_leaves: 3, leave_window_ms: DAY });
    expect(idleEndsAt(T0)).toBe(T0 + 7 * DAY);
  });

  it("count a duel and a room under keys that never meet, a repeat once, and nothing past the window", () => {
    const duel = "d".repeat(32), room = "r".repeat(22);
    expect(leaveKey({ duel_id: duel })).toBe(duel);
    expect(leaveKey({ room_id: room })).toBe(`room_${room}`);
    let list = notedLeaves(undefined, leaveKey({ duel_id: duel }), T0, T0);
    list = notedLeaves(list, leaveKey({ room_id: room }), T0 + 10, T0 + 10);
    list = notedLeaves(list, leaveKey({ room_id: room }), T0 + 20, T0 + 20);
    expect(list).toEqual([{ duel_id: duel, at: T0 }, { duel_id: `room_${room}`, at: T0 + 10 }]);
    expect(leaveFreeAt([{ give_ups: list }], T0 + 30)).toBeNull();
    list = notedLeaves(list, "third", T0 + 40, T0 + 40);
    // Three in the window hold until the oldest is a window old.
    expect(leaveFreeAt([{ give_ups: list }], T0 + 50)).toBe(T0 + DAY);
    expect(leaveFreeAt([{ give_ups: list }], T0 + DAY)).toBeNull();
    expect(notedLeaves(list, "fourth", T0 + DAY + 5, T0 + DAY + 5).map(item => item.duel_id)).toEqual([`room_${room}`, "third", "fourth"]);
  });

  it("end a public duel a week after its last turn, never a week after it began", () => {
    const duel = newPublicDuel({ duel_id: "e".repeat(32), board: RELAY, chapter: { ...CHAPTERS.find(row => `${row.adapter.key.level_id}@${row.adapter.key.level_version}` === RELAY)!.adapter.key }, steps: 3, players: ["a", "b", "c", "d"].map(id => id.repeat(22)), labels: [null, null, null, null], known: [] }, T0);
    expect(endsAt(duel)).toBe(T0 + PUBLIC_MATCH_RULES.idle_ms);
    duel.sides[1]!.last_ms = T0 + 5 * DAY;
    expect(endsAt(duel)).toBe(T0 + 5 * DAY + PUBLIC_MATCH_RULES.idle_ms);
  });

  it("make the room's push a strict four-key hint keyed by the room", () => {
    const room = "R".repeat(22), hint = makeMatchLeftHint(room);
    expect(hint).toEqual({ schema_version: "1", event_id: `left_${room}`, kind: "match_partner_left", room_id: room });
    expect(validMatchLeftHint(hint)).toBe(true);
    expect(validMatchLeftHint({ ...hint, event_id: `left_${"S".repeat(22)}` })).toBe(false);
    expect(validMatchLeftHint({ ...hint, room_id: "short", event_id: "left_short" })).toBe(false);
    expect(validMatchLeftHint({ ...hint, extra: "x" })).toBe(false);
  });
});

describe("a queue room's other player leaving", () => {
  it("closing it tells the partner once, by push and on their list, and counts for the closer only", async () => {
    const [a, b] = [await player(tokenFor("a")), await player(tokenFor("b"))];
    const roomId = await matched(a, b);
    expect(await ok(close(b, roomId))).toEqual({ deleted: true });
    expect(leftPushes().map(message => [message.token, message.data])).toEqual([[tokenFor("a"), { ...makeMatchLeftHint(roomId), binding_epoch: tokenFor("a").slice(-22) }]]);
    expect((await leaves(b)).map(item => item.duel_id)).toEqual([`room_${roomId}`]);
    expect(await leaves(a)).toEqual([]);
    // The partner's list says who went; a phone that never asked for it reads a plain closed room, and the closer's list drops it.
    expect((await inbox(a, "3")).find(row => row.room_id === roomId)).toEqual(expect.objectContaining({ status: "closed", match_left: true }));
    const plain = (await inbox(a, "2")).find(row => row.room_id === roomId)!;
    expect(plain.status).toBe("closed");
    expect(plain).not.toHaveProperty("match_left");
    expect((await inbox(b, "3")).some(row => row.room_id === roomId)).toBe(false);
    // A retried close finds nothing: no second count and no second push.
    expect(await codeOf(close(b, roomId))).toBe("404 room_not_found");
    expect(leftPushes()).toHaveLength(1);
    expect(await leaves(b)).toHaveLength(1);
  });

  it("closing one already idle past the week is its expiry: no count, no push, and the partner reads it as expired", async () => {
    const [a, b] = [await player(tokenFor("a")), await player(tokenFor("b"))];
    const roomId = await matched(a, b);
    vi.useFakeTimers({ toFake: ["Date"] });
    try {
      vi.setSystemTime(Date.now() + PUBLIC_MATCH_RULES.idle_ms + 60_000);
      expect(await ok(close(b, roomId))).toEqual({ deleted: true });
      expect(leftPushes()).toEqual([]);
      expect(await leaves(b)).toEqual([]);
      const row = (await inbox(a, "3")).find(each => each.room_id === roomId)!;
      expect(row).toEqual(expect.objectContaining({ status: "closed", expired: true }));
      expect(row).not.toHaveProperty("match_left");
    } finally { vi.useRealTimers(); }
  });

  it("erasing an account tells the partner the same way, and counts nothing", async () => {
    const [a, b] = [await player(tokenFor("a")), await player(tokenFor("b"))];
    const roomId = await matched(a, b);
    expect((await call("/v1/identity", "DELETE", b)).status).toBe(200);
    expect(leftPushes().map(message => message.token)).toEqual([tokenFor("a")]);
    expect(await leaves(a)).toEqual([]);
    expect((await inbox(a, "3")).find(row => row.room_id === roomId)).toEqual(expect.objectContaining({ status: "closed", match_left: true }));
  });

  it("after a block, closing it counts nothing and tells nobody", async () => {
    const [a, b] = [await player(tokenFor("a")), await player(tokenFor("b"))];
    const roomId = await matched(a, b);
    await ok(call("/v1/safety/block", "POST", b, { schema_version: 1, room_family: "relay", room_id: roomId }));
    expect(await leaves(b)).toEqual([]);
    expect(await ok(close(b, roomId))).toEqual({ deleted: true });
    expect(leftPushes()).toEqual([]);
    expect(await leaves(b)).toEqual([]);
  });

  it("a room with a real friend is not a public match: closing it counts and pushes nothing", async () => {
    const [a, b] = [await player(tokenFor("a")), await player(tokenFor("b"))];
    const made = await (await call("/v2/rooms", "POST", a, { idempotency_key: crypto.randomUUID(), ...RELAY_KEY })).json<{ room_id: string; invite_code: string }>();
    await ok(call("/v2/rooms/join", "POST", b, { invite_code: made.invite_code, supported_simulation_versions: JOIN_VERSIONS }));
    expect(await ok(close(b, made.room_id))).toEqual({ deleted: true });
    expect(leftPushes()).toEqual([]);
    expect(await leaves(b)).toEqual([]);
  });
});

describe("the shared hold", () => {
  it("three closes in a day hold both queues, with the give_up_capped code the app explains", async () => {
    const closer = await player(tokenFor("closer"));
    for (let index = 0; index < PUBLIC_MATCH_RULES.max_leaves; index++) {
      const other = await player(tokenFor(`other${index}`));
      await ok(close(closer, await matched(other, closer)));
    }
    expect(await codeOf(queue(closer, "friend"))).toBe("409 give_up_capped");
    expect(await codeOf(queue(closer, "duel"))).toBe("409 give_up_capped");
  });

  it("a duel given up and two rooms closed are one count", async () => {
    const [giver, mate, c, d] = [await player(tokenFor("giver")), await player(tokenFor("mate")), await player(tokenFor("c")), await player(tokenFor("d"))];
    const duel = await madePublicDuel([giver, mate, c, d].map(account => account.player_id), RELAY);
    const given = await ok<{ duel: DuelView }>(call(`/v1/duels/${RELAY}/${duel.duel_id}/give-up`, "POST", giver, { schema_version: 1 }));
    expect(given.duel.sides[0]).toMatchObject({ left: true });
    // The teammate's push goes through the same tell step as a room's.
    expect(pushes.filter(message => message.data.kind === "duel_partner_gave_up").map(message => message.token)).toEqual([tokenFor("mate")]);
    for (const name of ["e", "f"]) {
      const other = await player(tokenFor(name));
      const roomId = await matched(other, giver);
      await ok(close(giver, roomId));
    }
    expect((await leaves(giver)).map(item => item.duel_id.startsWith("room_"))).toEqual([false, true, true]);
    expect(await codeOf(queue(giver))).toBe("409 give_up_capped");
  });
});

const SOURCES = import.meta.glob<string>("../src/**/*.ts", { query: "?raw", import: "default", eager: true });
describe("one place for the rules", () => {
  it("duel and room code import the idle time, the leave count and hold and the partner's push from public-match-rules.ts", () => {
    const users: [string, string[]][] = [["duels/public.ts", ["idleEndsAt"]], ["v2/room.ts", ["idleEndsAt"]], ["duels/routes.ts", ["countLeave", "leaveHold", "tellPartner"]],
      ["duels/party.ts", ["notedLeaves"]], ["queue/routes.ts", ["leaveHold"]], ["v2/routes.ts", ["publicRoomLeft"]], ["index.ts", ["erasingV2Rooms"]], ["player.ts", ["erasingV2Rooms"]]];
    for (const [file, names] of users) {
      const text = SOURCES[`../src/${file}`];
      expect(text, file).toBeDefined();
      const imported = [...text.matchAll(/import \{([^}]*)\} from "(?:\.\.?\/)+public-match-rules"/g)].flatMap(match => match[1].split(",").map(name => name.trim()));
      for (const name of names) expect(imported, `${file} imports ${name}`).toContain(name);
    }
  });

  it("no other file keeps a number of its own for them or builds a partner's push", () => {
    const retired = /\b(PUBLIC_STALL_MS|room_idle_ms|MAX_GIVE_UPS|GIVE_UP_WINDOW_MS|giveUpFreeAt|giveUpHold)\b/;
    const pushers = /\b(makeGaveUpHint|makeMatchLeftHint|deliverPartnerLeftNotification)\(/;
    for (const [file, text] of Object.entries(SOURCES)) {
      if (file.endsWith("/public-match-rules.ts")) continue;
      expect(retired.test(text), `${file} names a retired rule`).toBe(false);
      // notifications.ts defines the hints and player.ts the delivery; only the shared module calls them.
      if (!file.endsWith("/notifications.ts") && !file.endsWith("/player.ts")) expect(pushers.test(text), `${file} pushes a partner itself`).toBe(false);
    }
  });
});
