import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { configJson, withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY } from "./relay-chain";
import type { RoomSnapshotV2 } from "../src/v2/room";
import { MAX_CHAT_CHARS, cleanChatText, strictHit } from "../src/chat-filter";
import { fallbackCounts, readVerdict, resetCheckPause } from "../src/chat-check";
import { TYPED_CHAT_HEADER, under13For } from "../src/typed-chat-routes";
import { KEEP_MESSAGES, storeMessage } from "../src/v2/typed-chat";
import { blockedName } from "../src/name-filter";
import { recordPublicRoom } from "../src/v2/public-room";
import vectors from "./fixtures/name-filter-vectors.json";

// Typed chat (typed-chat-routes.ts, v2/typed-chat.ts, chat-filter.ts, chat-check.ts, safety.ts chat*): the flag, the age
// answer, tiers and who sees what, the filters and strikes, reports, polls, erasure and the meaning check. Synthetic ids only.
type Account = { player_id: string; device_token: string };
type Message = { id: number; mine: boolean; text: string; at: number; place?: { revision: number; tick?: number } };
type View = { schema_version: 1; tier: string | null; seat_ready: boolean; messages: Message[] };
type ErrorBody = { error: { code: string; restricted?: { until: number; reason: string } } };
const key = () => crypto.randomUUID(), TYPED = { [TYPED_CHAT_HEADER]: "0" };
let address = 0, features = ["TYPED_CHAT_ENABLED"], ai: unknown = undefined, openaiKey: string | undefined = undefined;
const shared = env as unknown as Record<string, unknown>;
afterEach(async () => { features = ["TYPED_CHAT_ENABLED"]; ai = undefined; openaiKey = undefined; resetCheckPause(); vi.restoreAllMocks(); delete shared.CONFIG; await reset(); });

async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}): Promise<Response> {
  shared.CONFIG = configJson({ features });
  const { CONFIG: _config, ...base } = shared; void _config;
  return worker.fetch(new Request("https://after-you.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.51.100." + (++address % 250),
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...base, features, AI: ai, ...(openaiKey ? { OPENAI_MODERATION_KEY: openaiKey } : {}) } as never));
}
async function create(): Promise<Account> { return (await call("/v1/identity", "POST", undefined, {})).json<Account>(); }
async function befriend(a: Account, b: Account) {
  const sent = await call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }); expect(sent.status).toBe(200);
  const { request_id } = await sent.json<{ request_id: string }>();
  expect((await call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id })).status).toBe(200);
  return request_id;
}
const age = (account: Account, birth_year: number) => call("/v1/chat/age", "POST", account, { schema_version: 1, birth_year });
/** A room of two players, friends or not, each with an age answer (a birth year, or none). */
async function pair(friends: boolean, hostYear: number | null = 2000, guestYear: number | null = 2000) {
  const host = await create(), guest = await create();
  const link = friends ? await befriend(host, guest) : "";
  const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY });
  const join = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS });
  expect(join.status).toBe(200);
  if (hostYear !== null) expect((await age(host, hostYear)).status).toBe(200);
  if (guestYear !== null) expect((await age(guest, guestYear)).status).toBe(200);
  return { host, guest, link, room: await join.json<RoomSnapshotV2>() };
}
const say = (room: RoomSnapshotV2, account: Account, said: string, client_id = key(), place?: unknown) =>
  call(`/v2/rooms/${room.room_id}/chat`, "POST", account, { schema_version: 1, client_id, text: said, ...(place === undefined ? {} : { place }) });
const ready = (room: RoomSnapshotV2, account: Account) => call(`/v2/rooms/${room.room_id}/chat/ready`, "POST", account, {});
const view = async (room: RoomSnapshotV2, account: Account, headers: Record<string, string> = TYPED) => (await (await call(`/v2/rooms/${room.room_id}`, "GET", account, undefined, headers)).json<{ typed_chat?: View }>()).typed_chat;
const code = async (response: Response) => (await response.json<ErrorBody>()).error.code;
const WRANGLER = Object.values(import.meta.glob<string>("../wrangler.jsonc", { query: "?raw", import: "default", eager: true }))[0];
const sql = (roomId: string, query: string) => runInDurableObject(env.ROOMS_V2.getByName(roomId), async (_i, state) => state.storage.sql.exec<Record<string, SqlStorageValue>>(query).toArray());

describe("the text checks", () => {
  it("clean the text: controls are spaces, format characters go, marks are capped, 1 to 120 code points", () => {
    expect(cleanChatText("  hi\n\tthere  ")).toBe("hi there");
    expect(cleanChatText("a\u200Bb\u202Ec")).toBe("abc");
    expect(cleanChatText("e\u0301\u0301\u0301\u0301x")).toBe("\u00e9\u0301\u0301x");
    expect(cleanChatText("x".repeat(MAX_CHAT_CHARS))).toHaveLength(MAX_CHAT_CHARS);
    for (const bad of ["", "   ", "\u200B", "x".repeat(MAX_CHAT_CHARS + 1), 5, null, ["hi"]]) expect(cleanChatText(bad), JSON.stringify(bad)).toBeNull();
  });
  it("use the names' word filter", () => {
    expect(blockedName(vectors.blocked[0] as string)).toBe(true);
    expect(blockedName("nice jump, see you at the bridge")).toBe(false);
    expect(blockedName("x".repeat(MAX_CHAT_CHARS))).toBe(false);
  });
  it("refuse contact everywhere and asks to strangers, and let game talk and short numbers through", () => {
    for (const said of ["my snapchat is bunny", "s n a p c h a t", "add me on d i s c o r d", "find me at bunny.com", "bunny dot com", "mail me at a@b", "friend-abcDEF123", "my ig is pip", "www bunny",
      "d!scord", "$napchat", "d1sc0rd", "mysite . net", "bit . ly", "site.gg", "site dot gg", "on facetime", "pip at yahoo",
      "call 555 0101", "5 5 5-1 2", "five five five one", "twenty seventeen ninety five", "\uFF15\uFF15\uFF15\uFF15"]) expect(strictHit(said), said).toBe("contact");
    for (const said of ["my snapchat is bunny", "find me at bunny.com", "bunny dot com", "mail me at a@b", "call 555 0101", "5 5 5-1 2"]) expect(strictHit(said, "friends"), said).toBe("contact");
    for (const said of ["level 3", "2 more turns", "one two three", "add me", "how old are you", "my tag is coolkid"]) expect(strictHit(said, "friends"), said).toBeNull();
    for (const said of ["how old are you", "where do you live", "add me", "text me later", "oh snap", "\u{1F4F1}", "ins ta", "x box", "my tag is coolkid", "the gram"]) expect(strictHit(said), said).toBe("ask");
    for (const said of ["nice jump!", "wait for me. me too", "well played. gg", "gg. gg", "use the net", "one more try", "see you at the bridge", "the kettle is hot", "someone often wins", "level 2", "2 more turns", "\u2460\u2461", "eleven twelve thirteen"]) expect(strictHit(said), said).toBeNull();
  });
  it("read Llama Guard's answers, and nothing else", () => {
    expect(readVerdict({ response: "safe" })).toBe("safe");
    expect(readVerdict({ response: "\nunsafe\nS4" })).toBe("unsafe");
    expect(readVerdict({ response: { safe: false, categories: ["S1"] } })).toBe("unsafe");
    for (const odd of [null, {}, { response: "maybe" }, { response: 3 }, "safe"]) expect(readVerdict(odd)).toBeNull();
  });
  it("count a birth year as under 13 whenever the player could still be 12", () => {
    const now = new Date(Date.UTC(2026, 11, 20));
    expect(under13For(2013, now)).toBe(true);
    expect(under13For(2012, now)).toBe(false);
    expect(under13For(1990, now)).toBe(false);
  });
});

describe("typed chat while the flag is off", () => {
  it("answers 404 on every route, says nothing in capabilities and adds nothing to a room read", async () => {
    const { host, room } = await pair(true, null, null);
    features = [];
    expect((await call("/v1/chat", "GET", host)).status).toBe(404);
    expect((await age(host, 2000)).status).toBe(404);
    expect((await say(room, host, "hi")).status).toBe(404);
    expect(await (await call("/v2/capabilities", "GET", host, undefined, TYPED)).json()).not.toHaveProperty("typed_chat_version");
    expect(await view(room, host)).toBeUndefined();
    features = ["TYPED_CHAT_ENABLED"];
    expect(await (await call("/v2/capabilities", "GET", host, undefined, TYPED)).json()).toMatchObject({ typed_chat_version: 1 });
    expect(await (await call("/v2/capabilities", "GET", host)).json()).not.toHaveProperty("typed_chat_version");
  });
});

describe("the age answer", () => {
  it("is needed before the first message, is taken once, keeps no year, and support can reset it", async () => {
    const { host, guest, room } = await pair(true, null, null);
    expect(await code(await say(room, host, "hi"))).toBe("chat_age_required");
    expect(await (await call("/v1/chat", "GET", host)).json()).toEqual({ schema_version: 1, age_set: false, strangers: false });
    expect(await (await age(host, 2015)).json()).toEqual({ schema_version: 1, age_set: true, strangers: false });
    // Answering again changes nothing, whatever the year: a retry is safe and nothing is unlocked.
    expect(await (await age(host, 1990)).json()).toEqual({ schema_version: 1, age_set: true, strangers: false });
    expect((await age(guest, 1990)).status).toBe(200);
    expect(await (await call("/v1/chat", "GET", guest)).json()).toMatchObject({ strangers: true });
    expect(await (await age(guest, 2020)).json()).toMatchObject({ strangers: true }); // already set: the stored answer, untouched
    expect((await age(await create(), 3000)).status).toBe(400);
    const stored = await runInDurableObject(env.SAFETY_PROFILES.getByName(host.player_id), async (_i, state) => state.storage.sql.exec<{ data: string }>("SELECT data FROM safety_profile").one().data);
    expect(stored).not.toContain("2015");
    expect(JSON.parse(stored).chat.under13).toBe(true);
    shared.SAFETY_OPERATOR_TOKEN = "t".repeat(43);
    try {
      const reset = await call(`/operator/safety/chat/${host.player_id}/age-reset`, "POST", undefined, { schema_version: 1 }, { Authorization: "Bearer " + "t".repeat(43) });
      expect(reset.status).toBe(200);
      expect(await (await call("/v1/chat", "GET", host)).json()).toEqual({ schema_version: 1, age_set: false, strangers: false, age_reset: true });
      expect(await (await age(host, 2016)).json()).toEqual({ schema_version: 1, age_set: true, strangers: false });
    } finally { delete shared.SAFETY_OPERATOR_TOKEN; }
  });
});

describe("friends", () => {
  it("type to each other under the normal filter, under 13 too, and a retry or double tap lands once", async () => {
    const { host, guest, room } = await pair(true, 2016, 2000);
    const id = key();
    const first = await say(room, host, "meet at stone 3, add me later", id, { revision: room.revision, tick: 90 });
    expect(first.status).toBe(200);
    const sent = await first.json<{ message: Message; tier: string }>();
    expect(sent).toMatchObject({ tier: "friends", message: { mine: true, text: "meet at stone 3, add me later", place: { revision: room.revision, tick: 90 } } });
    const again = await (await say(room, host, "meet at stone 3, add me later", id, { revision: room.revision, tick: 90 })).json<{ message: Message }>();
    expect(again.message.id).toBe(sent.message.id);
    expect(await code(await say(room, host, "something else", id))).toBe("idempotency_key_reused");
    expect((await say(room, guest, "ok!")).status).toBe(200);
    const seen = await view(room, guest);
    expect(seen).toMatchObject({ tier: "friends", seat_ready: true });
    expect(seen!.messages.map(m => [m.text, m.mine])).toEqual([["meet at stone 3, add me later", false], ["ok!", true]]);
    expect((await view(room, host))!.messages).toHaveLength(2);
    expect(await sql(room.room_id, "SELECT COUNT(*) AS n FROM typed_chat")).toEqual([{ n: 2 }]);
  });

  it("are still refused the word filter, which strikes once per message however often it is retried", async () => {
    const { host, room } = await pair(true);
    const id = key(), bad = vectors.blocked[0] as string;
    for (let i = 0; i < 3; i++) expect(await code(await say(room, host, bad, id))).toBe("chat_filtered");
    const profile = await runInDurableObject(env.SAFETY_PROFILES.getByName(host.player_id), async (_i, state) => JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM safety_profile").one().data));
    expect(profile.chat.hits).toHaveLength(1);
    expect(JSON.stringify(profile)).not.toContain(bad);
  });
});

describe("strangers", () => {
  it("an under-13 player cannot type to one, and is told only about themselves", async () => {
    const { host, guest, room } = await pair(false, 2016, 2000);
    expect(await code(await say(room, host, "hi"))).toBe("chat_quick_only");
    // The adult partner's message is stored and answered the same, and the child never sees it.
    const sent = await say(room, guest, "hello there");
    expect(sent.status).toBe(200);
    expect(await sent.json()).toMatchObject({ tier: "strangers", message: { text: "hello there" } });
    expect((await ready(room, host)).status).toBe(200);
    expect((await view(room, host))!.messages).toEqual([]);
    expect((await view(room, guest))!.messages.map(m => m.text)).toEqual(["hello there"]);
  });

  it("two players 13 and over see each other only once the reader's seat says so", async () => {
    const { host, guest, room } = await pair(false);
    expect((await say(room, host, "good luck")).status).toBe(200);
    expect(await view(room, guest)).toMatchObject({ tier: "strangers", seat_ready: false, messages: [] });
    const marked = await (await ready(room, guest)).json<View>();
    expect(marked).toMatchObject({ seat_ready: true, messages: [{ text: "good luck", mine: false }] });
  });

  it("a support age reset makes every room forget the reader's seat, so a stranger's text waits for a new answer", async () => {
    const { host, guest, room } = await pair(false);
    expect((await ready(room, guest)).status).toBe(200);
    expect((await say(room, host, "good luck")).status).toBe(200);
    expect((await view(room, guest))!.messages).toHaveLength(1);
    shared.SAFETY_OPERATOR_TOKEN = "t".repeat(43);
    try {
      expect((await call(`/operator/safety/chat/${guest.player_id}/age-reset`, "POST", undefined, { schema_version: 1 }, { Authorization: "Bearer " + "t".repeat(43) })).status).toBe(200);
    } finally { delete shared.SAFETY_OPERATOR_TOKEN; }
    expect(await view(room, guest)).toMatchObject({ seat_ready: false, messages: [] });
    expect((await age(guest, 2016)).status).toBe(200);
    expect(await (await ready(room, guest)).json<View>()).toMatchObject({ messages: [] });
  });

  it("friends stop being friends for chat at once when either side removes the other, even half way", async () => {
    const { host, guest, link, room } = await pair(true);
    expect((await say(room, host, "level 2")).status).toBe(200);
    // Only the guest's side goes (a removal whose second call was lost): the host's own link still says accepted.
    await env.PLAYERS.getByName(guest.player_id).friendForget(guest.player_id, host.player_id, link);
    expect(await code(await say(room, host, "how old are you"))).toBe("chat_filtered");
  });

  it("a number or a handle sent in pieces is still refused", async () => {
    const { host, room } = await pair(false);
    expect((await say(room, host, "five five")).status).toBe(200);
    expect(await code(await say(room, host, "five five"))).toBe("chat_filtered");
    expect((await chatOf(host)).sus).toMatchObject({ counts: { other: 1 }, recent: [{ kind: "other", stranger: true }] });
    expect((await say(room, host, "find me on dis")).status).toBe(200);
    expect(await code(await say(room, host, "cord"))).toBe("chat_filtered");
  });

  it("a public room is strangers even for friends", async () => {
    const { host, room } = await pair(true);
    await runInDurableObject(env.ROOMS_V2.getByName(room.room_id), async (_i, state) => { recordPublicRoom(state.storage, ["maskhostaaaaaaaaaaaaaa", "maskguestaaaaaaaaaaaaa"]); });
    expect(await code(await say(room, host, "how old are you"))).toBe("chat_filtered");
  });

  it("asks are refused with no strike, and short numbers go through", async () => {
    const { host, room } = await pair(false);
    for (const said of ["how old are you", "add me"]) expect(await code(await say(room, host, said)), said).toBe("chat_filtered");
    expect((await say(room, host, "level 2")).status).toBe(200);
    const profile = await runInDurableObject(env.SAFETY_PROFILES.getByName(host.player_id), async (_i, state) => JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM safety_profile").one().data));
    expect(profile.chat).toMatchObject({ hits: [], restricted_until: null });
  });

  it("contact strikes, and the second toward a stranger restricts as safety with an end the phone can show", async () => {
    const { host, room } = await pair(false);
    expect(await code(await say(room, host, "my snapchat is pip"))).toBe("chat_filtered");
    const second = await (await say(room, host, "find me on discord")).json<ErrorBody>();
    expect(second.error).toMatchObject({ code: "chat_filtered", restricted: { reason: "safety" } });
    expect(second.error.restricted!.until).toBeGreaterThan(Date.now() + 23 * 3_600_000);
    const blocked = await (await say(room, host, "hi")).json<ErrorBody>();
    expect(blocked.error).toMatchObject({ code: "chat_restricted", restricted: { reason: "safety" } });
    expect(await (await call("/v1/chat", "GET", host)).json()).toMatchObject({ restricted: { reason: "safety" } });
  });
});

describe("blocks, reports and limits", () => {
  it("a block stops sending both ways", async () => {
    const { host, guest, room } = await pair(true);
    expect((await call("/v1/safety/block", "POST", guest, { schema_version: 1, room_family: "relay", room_id: room.room_id })).status).toBe(200);
    expect(await code(await say(room, host, "hi"))).toBe("player_blocked");
    expect(await code(await say(room, guest, "hi"))).toBe("player_blocked");
  });

  it("a report hides the message for the reporter at once, keeps a copy for review, and two reporters in a week restrict", async () => {
    const author = await create();
    expect((await age(author, 2000)).status).toBe(200);
    let reportCount = 0;
    for (const reporter of [await create(), await create()]) {
      expect((await age(reporter, 2000)).status).toBe(200);
      await befriend(author, reporter);
      const made = await call("/v2/rooms", "POST", author, { idempotency_key: key(), ...RELAY_KEY });
      const room = await (await call("/v2/rooms/join", "POST", reporter, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS })).json<RoomSnapshotV2>();
      const sent = await (await say(room, author, "you are awful")).json<{ message: Message }>();
      const body = { schema_version: 1, idempotency_key: key(), message_id: sent.message.id, reason: "harassment" };
      const filed = await call(`/v2/rooms/${room.room_id}/chat/report`, "POST", reporter, body);
      expect(filed.status).toBe(200);
      expect(await filed.json()).toMatchObject({ received: true });
      // The same report again answers the same receipt.
      expect((await call(`/v2/rooms/${room.room_id}/chat/report`, "POST", reporter, body)).status).toBe(200);
      expect((await view(room, reporter))!.messages).toEqual([]);
      expect((await view(room, author))!.messages.map(m => m.text)).toEqual(["you are awful"]);
      reportCount++;
    }
    const reports = await runInDurableObject(env.SAFETY_INBOX.getByName("moderation-v1"), async (_i, state) => state.storage.sql.exec<{ data: string }>("SELECT data FROM safety_reports").toArray().map(row => JSON.parse(row.data)));
    expect(reports).toHaveLength(reportCount);
    expect(reports[0]).toMatchObject({ room_family: "relay", photo: null, target_id: author.player_id, chat: { text: "you are awful" } });
    expect(await (await call("/v1/chat", "GET", author)).json()).toMatchObject({ restricted: { reason: "reports" } });
  });

  it("a report names only the partner's own message", async () => {
    const { host, room } = await pair(true);
    const mine = await (await say(room, host, "hi")).json<{ message: Message }>();
    expect(await code(await call(`/v2/rooms/${room.room_id}/chat/report`, "POST", host, { schema_version: 1, idempotency_key: key(), message_id: mine.message.id, reason: "spam" }))).toBe("chat_message_not_found");
  });

  it("five quick messages pass and the sixth waits", async () => {
    const { host, room } = await pair(true);
    for (let i = 0; i < 5; i++) expect((await say(room, host, "hi " + i)).status).toBe(200);
    expect(await code(await say(room, host, "one more"))).toBe("chat_rate_limited");
  });
});

describe("reads, retention and erasure", () => {
  it("the small poll reply carries only messages newer than the phone holds", async () => {
    const { host, guest, room } = await pair(true);
    const state = await (await call(`/v2/rooms/${room.room_id}`, "GET", guest)).json<RoomSnapshotV2>();
    const known = { "X-AfterYou-Known-Room": `${state.revision}.${state.branch}` };
    expect(await (await call(`/v2/rooms/${room.room_id}`, "GET", guest, undefined, { ...known, ...TYPED })).json()).not.toHaveProperty("typed_chat");
    const first = await (await say(room, host, "one")).json<{ message: Message }>();
    await say(room, host, "two");
    const poll = await (await call(`/v2/rooms/${room.room_id}`, "GET", guest, undefined, { ...known, [TYPED_CHAT_HEADER]: String(first.message.id) })).json<{ unchanged: true; typed_chat: View }>();
    expect(poll.unchanged).toBe(true);
    expect(poll.typed_chat.messages.map(m => m.text)).toEqual(["two"]);
    // The replay list carries the same, so a phone filling its own copy asks for nothing extra.
    const listed = async (headers: Record<string, string>) => (await call(`/v2/rooms/${room.room_id}/collection`, "GET", guest, undefined, headers)).json<{ typed_chat?: View }>();
    expect((await listed(TYPED)).typed_chat?.messages.map(m => m.text)).toEqual(["one", "two"]);
    expect(await listed({})).not.toHaveProperty("typed_chat");
  });

  it("a room keeps its last 40 messages", async () => {
    const { host, room } = await pair(true);
    await runInDurableObject(env.ROOMS_V2.getByName(room.room_id), async (_i, state) => {
      for (let i = 0; i < KEEP_MESSAGES + 5; i++) storeMessage(state.storage, "guest", "c" + i, "friends", "m" + i, Date.now());
    });
    const seen = (await view(room, host))!.messages;
    expect(seen).toHaveLength(KEEP_MESSAGES);
    expect(seen[0].text).toBe("m5");
  });

  it("closing the room erases its chat", async () => {
    const { host, room } = await pair(true);
    expect((await say(room, host, "bye")).status).toBe(200);
    expect((await call(`/v2/rooms/${room.room_id}`, "DELETE", host)).status).toBe(200);
    expect(await sql(room.room_id, "SELECT name FROM sqlite_master WHERE name LIKE 'typed_%'")).toEqual([]);
  });

  it("never logs the text", async () => {
    const lines: string[] = [];
    for (const method of ["log", "warn", "error", "info"] as const) vi.spyOn(console, method).mockImplementation((...args: unknown[]) => { lines.push(args.map(String).join(" ")); });
    const { host, guest, room } = await pair(false);
    await say(room, host, "secret words here");
    await say(room, host, "my snapchat is secretpip");
    ai = { run: async () => { throw new Error("secret upstream text"); } };
    features = ["TYPED_CHAT_ENABLED", "TYPED_CHAT_AI"];
    await say(room, guest, "another secret line");
    const all = lines.join("\n");
    for (const said of ["secret", host.player_id, guest.player_id, room.room_id]) expect(all).not.toContain(said);
    expect(all).toContain("typed_chat_check_fallback");
  });
});

describe("the meaning check", () => {
  it("declares the Workers AI binding as AI in wrangler.jsonc, the name the check reads", () => {
    expect(JSON.parse(WRANGLER).ai).toEqual({ binding: "AI" });
  });
  it("blocks what Llama Guard calls unsafe and strikes it; checks strangers and friends alike", async () => {
    const seen: string[] = [];
    ai = { run: async (_model: string, input: { messages: { content: string }[] }) => { seen.push(input.messages[0].content); return { response: input.messages[0].content.includes("bad") ? "unsafe\nS10" : "safe" }; } };
    features = ["TYPED_CHAT_ENABLED", "TYPED_CHAT_AI"];
    const strangers = await pair(false);
    expect(await code(await say(strangers.room, strangers.host, "something bad"))).toBe("chat_filtered");
    expect((await say(strangers.room, strangers.host, "nice one")).status).toBe(200);
    const friends = await pair(true);
    expect((await say(friends.room, friends.host, "first")).status).toBe(200);
    expect(await code(await say(friends.room, friends.host, "second bad"))).toBe("chat_filtered");
    expect(seen).toEqual(["something bad", "nice one", "first", "second bad"]);
  });

  it("fails closed when the check fails, holds the message with a retry code, and pauses", async () => {
    let calls = 0;
    ai = { run: async () => { calls++; throw new Error("3036: neurons used up"); } };
    features = ["TYPED_CHAT_ENABLED", "TYPED_CHAT_AI"];
    const { host, room } = await pair(false);
    expect(await code(await say(room, host, "hello"))).toBe("chat_check_unavailable");
    expect((await say(room, host, "hello again")).status).toBe(503);
    expect(calls).toBe(1);
    expect(await code(await say(room, host, "how old are you"))).toBe("chat_filtered");
  });
});

describe("with no word list", () => {
  it("refuses typed messages with a retry code before any safety or room state is touched, and logs no text", async () => {
    const { host, room } = await pair(true);
    const saved = (env as unknown as Record<string, unknown>).NAME_FILTER_1;
    delete (env as unknown as Record<string, unknown>).NAME_FILTER_1;
    const logged: string[] = [];
    const spy = vi.spyOn(console, "error").mockImplementation((line: unknown) => { logged.push(String(line)); });
    try {
      vi.resetModules();
      const routes = await import("../src/typed-chat-routes");
      const request = new Request("https://after-you.test/x", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ schema_version: 1, client_id: key(), text: "secret hello" }) });
      shared.CONFIG = configJson({ features });
      await expect(routes.routeRoomChat(request, `/v2/rooms/${room.room_id}/chat`, host.player_id, shared as never)).rejects.toMatchObject({ status: 503, code: "name_filter_unavailable" });
      expect(logged.join("\n")).toContain("name_filter_unavailable");
      expect(logged.join("\n")).not.toContain("secret hello");
    } finally {
      spy.mockRestore();
      (env as unknown as Record<string, unknown>).NAME_FILTER_1 = saved;
      vi.resetModules();
    }
  });
});

const OPERATOR = { Authorization: "Bearer " + "t".repeat(43) };
const chatOf = (account: Account) => runInDurableObject(env.SAFETY_PROFILES.getByName(account.player_id), async (_i, state) => JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM safety_profile").one().data).chat);

describe("the suspicion record", () => {
  it("takes who an unsafe message was for from the room, also for the first one in it", async () => {
    ai = { run: async () => ({ response: "unsafe\nS10" }) };
    features = ["TYPED_CHAT_ENABLED", "TYPED_CHAT_AI"];
    for (const friends of [true, false]) {
      const { host, room } = await pair(friends);
      for (const said of ["bad one", "bad two"]) expect(await code(await say(room, host, said))).toBe("chat_filtered");
      const chat = await chatOf(host);
      expect(chat.sus.recent.map((a: { kind: string; stranger: boolean }) => [a.kind, a.stranger])).toEqual([["meaning", !friends], ["meaning", !friends]]);
      expect([chat.sus.suspicious, chat.reason]).toEqual(friends ? [undefined, null] : [true, "safety"]);
      expect(await view(room, host)).toMatchObject({ messages: [] });
    }
  });
  it("lets a sentence end before gg, in one message or the next", async () => {
    const { host, room } = await pair(true);
    for (const said of ["well played. gg", "we did it.", "gg"]) expect((await say(room, host, said)).status, said).toBe(200);
    expect((await chatOf(host)).hits).toEqual([]);
  });
  it("keeps kind, time and target flags for contact tries (never text or target ids); two toward strangers in a week restrict as safety; the operator sees it", async () => {
    const { host, guest, room } = await pair(false);
    expect(await code(await say(room, host, "my snapchat is secretpip"))).toBe("chat_filtered");
    expect((await chatOf(host)).sus).toMatchObject({ counts: { app: 1 }, recent: [{ kind: "app", stranger: true, under13: false }] });
    expect((await chatOf(host)).sus.suspicious).toBeUndefined();
    expect(await code(await say(room, host, "mail me at a@b.com"))).toBe("chat_filtered");
    const stored = JSON.stringify(await chatOf(host));
    expect(stored).not.toContain("secretpip"); expect(stored).not.toContain(guest.player_id);
    const sus = (await chatOf(host)).sus;
    expect(sus).toMatchObject({ counts: { app: 1, email: 1 }, suspicious: true });
    const next = await say(room, host, "hello");
    expect(next.status).toBe(403);
    expect((await next.json<ErrorBody>()).error.restricted?.reason).toBe("safety");
    shared.SAFETY_OPERATOR_TOKEN = "t".repeat(43);
    try {
      const list = await (await call("/operator/safety/players/suspicious", "GET", undefined, undefined, OPERATOR)).json<{ players: { username: string | null; counts: Record<string, number>; restricted: { reason: string } | null; last_at: number }[] }>();
      expect(list.players).toHaveLength(1);
      expect(list.players[0]).toMatchObject({ username: null, counts: { app: 1, email: 1 }, restricted: { reason: "safety" } });
      expect(JSON.stringify(list)).not.toContain(host.player_id);
      const one = await (await call(`/operator/safety/players/${host.player_id}/chat-record`, "GET", undefined, undefined, OPERATOR)).json<{ suspicious: boolean; recent: unknown[] }>();
      expect(one).toMatchObject({ suspicious: true }); expect(one.recent).toHaveLength(2);
      expect((await call("/operator/safety/players/suspicious", "GET")).status).toBe(401);
      expect((await call(`/operator/safety/players/${guest.player_id}/chat-record`, "GET", undefined, undefined, OPERATOR)).status).toBe(200);
    } finally { delete shared.SAFETY_OPERATOR_TOKEN; }
  });
  it("restricts at once for one try toward an under-13 player, and a phone number is a phone record", async () => {
    const { host, guest, room } = await pair(false, 2000, 2016);
    expect((await ready(room, guest)).status).toBe(200);
    expect(await code(await say(room, host, "call 555 0101 234"))).toBe("chat_filtered");
    let chat = await chatOf(host);
    expect(chat.sus).toMatchObject({ counts: { phone: 1 }, recent: [{ kind: "phone", stranger: true, under13: true }], suspicious: true });
    expect(chat.restricted_until).not.toBeNull(); expect(chat.reason).toBe("safety");
    const other = await pair(false);
    expect((await say(other.room, other.host, "level 2")).status).toBe(200);
    expect((await chatOf(other.host)).sus).toBeUndefined();
  });
  it("blocks contact between friends too: short numbers pass, phone, link and handle are logged as friend tries that never restrict by themselves", async () => {
    const { host, room } = await pair(true);
    expect((await say(room, host, "2 more turns")).status).toBe(200);
    expect((await say(room, host, "level 3")).status).toBe(200);
    for (const said of ["call 5551234", "see bunny.com", "my @pipfan"]) expect(await code(await say(room, host, said)), said).toBe("chat_filtered");
    const chat = await chatOf(host);
    expect(chat.sus.recent.map((a: { kind: string; stranger: boolean }) => [a.kind, a.stranger])).toEqual([["phone", false], ["link", false], ["handle", false]]);
    expect(chat.sus.suspicious).toBeUndefined();
  });
  it("catches short numbers that add up to a phone number over a few messages, and logs the one that completes it", async () => {
    const { host, room } = await pair(true);
    expect((await say(room, host, "turn 1")).status).toBe(200);
    expect((await say(room, host, "turn 2")).status).toBe(200);
    expect(await code(await say(room, host, "turn 34"))).toBe("chat_filtered");
    expect((await chatOf(host)).sus.recent).toMatchObject([{ kind: "other", stranger: false }]);
  });
});

describe("the layers: OpenAI first for 13 and over, Cloudflare for under 13 and as the backup", () => {
  const reply = (body: unknown, status = 200, headers: Record<string, string> = {}) => new Response(JSON.stringify(body), { status, headers });
  const flaggedBody = (...names: string[]) => ({ results: [{ flagged: names.length > 0, categories: Object.fromEntries(names.map(name => [name, true])) }] });
  const downAi = { run: async () => { throw new Error("3036: neurons used up"); } };
  const budget = (used: number) => runInDurableObject(env.SAFETY_INBOX.getByName("moderation-v1"), async (_i, state) => { state.storage.sql.exec("DELETE FROM safety_check_budget"); if (used > 0) state.storage.sql.exec("INSERT INTO safety_check_budget VALUES (?,?)", new Date().toISOString().slice(0, 10), used); });
  const usedNow = () => runInDurableObject(env.SAFETY_INBOX.getByName("moderation-v1"), async (_i, state) => state.storage.sql.exec<{ used: number }>("SELECT COALESCE(SUM(used),0) AS used FROM safety_check_budget").one().used);
  const on = () => { openaiKey = "k".repeat(20); features = ["TYPED_CHAT_ENABLED", "TYPED_CHAT_AI", "TYPED_CHAT_OPENAI"]; };
  it("sends only the text to OpenAI first, blocks any flagged category, and records sexual/minors as a meaning try", async () => {
    const sent: { url: string; body: string }[] = [];
    let next: Response = reply(flaggedBody());
    vi.spyOn(globalThis, "fetch").mockImplementation(async (url: unknown, init?: RequestInit) => { sent.push({ url: String(url), body: String(init?.body) }); return next.clone(); });
    ai = { run: async () => { throw new Error("our check must not run"); } }; on();
    const { host, guest, room } = await pair(true);
    expect((await say(room, host, "nice jump")).status).toBe(200);
    expect(sent).toHaveLength(1);
    expect(sent[0].url).toBe("https://api.openai.com/v1/moderations");
    expect(JSON.parse(sent[0].body)).toEqual({ model: "omni-moderation-latest", input: "nice jump" });
    next = reply(flaggedBody("harassment"));
    expect(await code(await say(room, host, "you are rubbish"))).toBe("chat_filtered");
    expect((await chatOf(host)).sus).toBeUndefined();
    next = reply(flaggedBody("sexual/minors"));
    expect(await code(await say(room, guest, "unsafe thing"))).toBe("chat_filtered");
    expect((await chatOf(guest)).sus).toMatchObject({ counts: { meaning: 1 }, recent: [{ kind: "meaning", stranger: false }] });
    expect(await usedNow()).toBe(0);
  });
  it("falls back to Llama Guard when OpenAI is over its limit, while more than half the day's budget is left, and counts it", async () => {
    vi.spyOn(globalThis, "fetch").mockImplementation(async () => reply({ error: "rate" }, 429, { "retry-after": "5" }));
    ai = { run: async (_m: string, input: { messages: { content: string }[] }) => ({ response: input.messages[0].content.includes("bad") ? "unsafe\nS1" : "safe" }) }; on();
    const { host, room } = await pair(true);
    expect((await say(room, host, "one")).status).toBe(200);
    expect(await code(await say(room, host, "two bad"))).toBe("chat_filtered");
    expect(fallbackCounts).toEqual({ "openai:rate_limited": 1 });
    expect(await usedNow()).toBe(2);
  });
  it("holds the message when OpenAI fails and less than half the day's Cloudflare budget is left", async () => {
    vi.spyOn(globalThis, "fetch").mockImplementation(async () => reply({}, 500));
    const run = vi.fn(async () => ({ response: "unsafe" }));
    ai = { run }; on(); await budget(250);
    const { host, room } = await pair(true);
    expect(await code(await say(room, host, "one"))).toBe("chat_check_unavailable");
    expect(run).not.toHaveBeenCalled();
    expect(fallbackCounts).toMatchObject({ "openai:error": 1, "cloudflare:budget_reserved": 1 });
    expect(await usedNow()).toBe(250);
  });
  it("checks an under-13 player with Llama Guard only, whatever the budget, and never sends them to OpenAI", async () => {
    const spy = vi.spyOn(globalThis, "fetch").mockImplementation(async () => reply(flaggedBody()));
    ai = { run: async () => ({ response: "safe" }) }; on(); await budget(300);
    const { host, room } = await pair(true, 2016, 2000);
    expect((await say(room, host, "hello there")).status).toBe(200);
    expect(spy).not.toHaveBeenCalled();
    expect(await usedNow()).toBe(301);
  });
  it("is off with no key, and the same with the switch off", async () => {
    const spy = vi.spyOn(globalThis, "fetch").mockImplementation(async () => reply(flaggedBody("hate")));
    ai = downAi; features = ["TYPED_CHAT_ENABLED"];
    const { host, room } = await pair(true);
    expect((await say(room, host, "one")).status).toBe(200);
    openaiKey = "k".repeat(20);
    resetCheckPause();
    expect((await say(room, host, "two")).status).toBe(200);
    expect(spy).not.toHaveBeenCalled();
  });
  it("fails closed for 13 and over when both checks fail, and delivers when only one fails", async () => {
    const spy = vi.spyOn(globalThis, "fetch").mockImplementation(async () => reply({}, 500));
    ai = downAi; on();
    const { host, room } = await pair(true);
    expect(await code(await say(room, host, "both down"))).toBe("chat_check_unavailable");
    resetCheckPause();
    ai = { run: async () => ({ response: "safe" }) };
    expect((await say(room, host, "llama passes")).status).toBe(200);
    spy.mockImplementation(async () => reply(flaggedBody()));
    ai = downAi; resetCheckPause();
    expect((await say(room, host, "openai passes")).status).toBe(200);
  });
  it("holds an under-13 player's typed message while our own check is out, never sends it to OpenAI, and leaves quick chat alone", async () => {
    const spy = vi.spyOn(globalThis, "fetch").mockImplementation(async () => reply(flaggedBody()));
    ai = downAi; on();
    const { host, room } = await pair(true, 2016, 2000);
    const held = await say(room, host, "hello");
    expect(held.status).toBe(503); expect(await code(held)).toBe("chat_check_unavailable");
    expect((await say(room, host, "hello again")).status).toBe(503);
    expect(spy).not.toHaveBeenCalled();
    ai = { run: async () => ({ response: "safe" }) }; resetCheckPause();
    expect((await say(room, host, "hello")).status).toBe(200);
  });
});
