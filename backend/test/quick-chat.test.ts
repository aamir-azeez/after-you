import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { configJson, withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import { END_REACTIONS_LINE, LEGACY_SCHEMAS } from "../src/v2/end-reactions";
import { CHAT_HEADER } from "../src/v2/chat-rooms";
import { NUMBERED_ID, PHRASE_IDS, parseLine } from "../src/v2/quick-chat";

// Quick chat (v2/quick-chat.ts, v2/chat-rooms.ts): the phrase table, which rooms are chat rooms, the end-of-turn line and what
// reads of it say. The record's "chat" key shape is in open-turns.test.ts.
const [{ a: firstA, b: firstB, checkpoint: middle }] = RELAY_STAGES;
type Account = { player_id: string; device_token: string };
type Inbox = { rooms: { room_id: string; partner_reaction?: string; partner_line?: string }[] };
const key = () => crypto.randomUUID(), CHAT = { [CHAT_HEADER]: "1" }, ASK = { ...CHAT, "X-AfterYou-End-Reactions": "1" };
let address = 0, features = ["CHAT_ENABLED"];
const shared = env as unknown as Record<string, unknown>;
afterEach(async () => { features = ["CHAT_ENABLED"]; delete shared.CONFIG; await reset(); });

async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}): Promise<Response> {
  // The rooms read their flags from the env they run in, the Worker from the one it is handed.
  shared.CONFIG = configJson({ features });
  const { CONFIG: _config, ...base } = shared; void _config;
  return worker.fetch(new Request("https://after-you.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.51.100." + (++address % 250),
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...base, features } as never));
}
async function create(): Promise<Account> { return (await call("/v1/identity", "POST", undefined, {})).json<Account>(); }
/** A room made and joined with each member's chat header as given. */
async function joined(hostChat = true, guestChat = true) {
  const host = await create(), guest = await create();
  const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY }, hostChat ? CHAT : {});
  const join = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS }, guestChat ? CHAT : {});
  expect(join.status).toBe(200);
  return { host, guest, room: await join.json<RoomSnapshotV2>() };
}
const send = (room: RoomSnapshotV2, account: Account, recording: unknown, extra: Record<string, unknown> = {}, headers: Record<string, string> = {}, checkpoint?: unknown) =>
  call(`/v2/rooms/${room.room_id}/turns`, "POST", account, { base_revision: room.revision, branch: room.branch, idempotency_key: key(), recording, ...(checkpoint === undefined ? {} : { checkpoint }), ...extra }, headers);
const read = (roomId: string, account: Account, headers: Record<string, string>) => call(`/v2/rooms/${roomId}`, "GET", account, undefined, headers);
const inbox = async (account: Account, headers: Record<string, string>) => (await call("/v1/room-inbox", "GET", account, undefined, headers)).json<Inbox>();
const sql = (roomId: string, query: string) => runInDurableObject(env.ROOMS_V2.getByName(roomId), async (_i, state) => state.storage.sql.exec<Record<string, SqlStorageValue>>(query).toArray());

describe("the phrase table", () => {
  it("takes the 15 ids, a step only on the numbered one, and plain decimals only", () => {
    expect(PHRASE_IDS).toEqual([1, 2, 3, 4, 5, 6, 7, 8, 11, 12, 13, 14, 15, 16, 17]);
    for (const id of PHRASE_IDS) expect(parseLine(String(id)) !== null, String(id)).toBe(id !== NUMBERED_ID);
    expect(parseLine("12:0")).toEqual({ id: 12, step: 0 });
    expect(parseLine("12:4")).toEqual({ id: 12, step: 4 });
    expect(parseLine("3")).toEqual({ id: 3 });
    for (const bad of ["0", "9", "10", "18", "99", "1:0", "12", "12:5", "12:04", "012", "1 ", " 1", "1:", "-1", "1.5", "", "a", null, 1, undefined, ["1"]]) expect(parseLine(bad), JSON.stringify(bad)).toBeNull();
  });
});

describe("chat rooms", () => {
  it("are told to a phone that asks while the flag is on, and only then", async () => {
    const host = await create();
    expect(await (await call("/v2/capabilities", "GET", host, undefined, CHAT)).json()).toMatchObject({ chat_version: 1 });
    expect(await (await call("/v2/capabilities", "GET", host)).json()).not.toHaveProperty("chat_version");
    features = [];
    expect(await (await call("/v2/capabilities", "GET", host, undefined, CHAT)).json()).not.toHaveProperty("chat_version");
  });

  it("need both seats: say chat_room beside the room only to a phone that asked, and keep every older shape", async () => {
    const both = await joined(), host = await joined(true, false), guest = await joined(false, true);
    expect(await (await read(both.room.room_id, both.guest, CHAT)).json()).toMatchObject({ chat_room: true });
    expect(await (await read(both.room.room_id, both.host, CHAT)).json()).toMatchObject({ chat_room: true });
    const plain = await (await read(both.room.room_id, both.guest, {})).json<Record<string, unknown>>();
    expect(plain).not.toHaveProperty("chat_room");
    // The same room read without the header is the room as before, byte for byte but the one field.
    const { chat_room: _room, ...withHeader } = await (await read(both.room.room_id, both.guest, CHAT)).json<Record<string, unknown>>(); void _room;
    expect(JSON.stringify(withHeader)).toBe(JSON.stringify(plain));
    // Only the member who asked is a reader: the other never sent the header, so the room is not a chat room.
    expect(await (await read(host.room.room_id, host.host, CHAT)).json()).not.toHaveProperty("chat_room");
    expect(await (await read(guest.room.room_id, guest.guest, CHAT)).json()).not.toHaveProperty("chat_room");
    expect(await sql(both.room.room_id, "SELECT seat FROM chat_readers ORDER BY seat")).toEqual([{ seat: "guest" }, { seat: "host" }]);
    expect((await sql(host.room.room_id, "SELECT seat FROM chat_readers")).length).toBe(1);
  });

  it("take a seat from the first read that asks, so a room the server made (a public match) becomes a chat room once both read it", async () => {
    const { host, guest, room } = await joined(false, false);
    expect(await (await read(room.room_id, host, CHAT)).json()).not.toHaveProperty("chat_room");
    expect(await (await read(room.room_id, guest, CHAT)).json()).toMatchObject({ chat_room: true });
    expect(await (await read(room.room_id, host, CHAT)).json()).toMatchObject({ chat_room: true });
    expect(await (await read(room.room_id, host, {})).json()).not.toHaveProperty("chat_room");
    expect(await sql(room.room_id, "SELECT seat FROM chat_readers ORDER BY seat")).toEqual([{ seat: "guest" }, { seat: "host" }]);
  });

  it("tell the first member in the small unchanged reply once the second seat lands", async () => {
    const { host, guest, room } = await joined(false, false);
    const state = await (await read(room.room_id, host, CHAT)).json<RoomSnapshotV2>();
    const known = { "X-AfterYou-Known-Room": `${state.revision}.${state.branch}` };
    const poll = async () => (await read(room.room_id, host, { ...CHAT, ...known })).json<Record<string, unknown>>();
    expect(await poll()).toMatchObject({ unchanged: true });
    expect(await poll()).not.toHaveProperty("chat_room");
    await read(room.room_id, guest, CHAT);
    expect(await poll()).toMatchObject({ unchanged: true, chat_room: true });
    expect(await (await read(room.room_id, host, known)).json()).not.toHaveProperty("chat_room");
  });

  it("note no seat while the flag is off, and make no table", async () => {
    features = [];
    const { room, guest } = await joined();
    expect(await sql(room.room_id, "SELECT name FROM sqlite_master WHERE name='chat_readers'")).toEqual([]);
    expect(await (await read(room.room_id, guest, CHAT)).json()).not.toHaveProperty("chat_room");
  });

  it("refuse a recording with the chat key anywhere else (422 chat_not_allowed), and take it in a chat room whose flag went off", async () => {
    const { host, room } = await joined(true, false);
    const refused = await send(room, host, { ...firstA, chat: "10:1" });
    expect(refused.status).toBe(422); expect((await refused.json<{ error: { code: string } }>()).error.code).toBe("chat_not_allowed");
    // Both phones of a chat room read the key: the record goes on to its own checks (this chapter takes no key at all).
    const chat = await joined(), record = { ...firstA, chat: "10:1" };
    const refusal = async () => (await (await send(chat.room, chat.host, record, { end_line: "5" }, ASK)).json<{ error: { code: string } }>()).error.code;
    const on = await refusal(); features = [];
    expect(on).not.toBe("chat_not_allowed");
    expect(await refusal()).toBe(on);
    // The flag still stops the end line.
    expect((await send(chat.room, chat.host, firstA, { end_line: "5" }, ASK)).status).toBe(200);
    expect(await sql(chat.room.room_id, "SELECT name FROM sqlite_master WHERE name='end_reactions'")).toEqual([]);
  });
});

describe("the end-of-turn line", () => {
  it("is stored with the turn, served as partner_line to a phone that asked, and absent from every other shape", async () => {
    const { host, guest, room } = await joined();
    const sent = await send(room, host, firstA, { end_reaction: "happy", end_line: "12:2" }, ASK);
    expect(sent.status).toBe(200);
    const reply = await sent.json<MutationV2 & { end_reactions?: { partner_line?: string } }>();
    // The sender's own reply names the friend's latest, which has no line yet.
    expect(reply.end_reactions?.partner_line).toBeUndefined();
    expect(await sql(room.room_id, "SELECT face,line FROM end_reactions")).toEqual([{ face: "happy", line: "12:2" }]);
    // The guest reads it beside the face, in the room and in the inbox, only with the header.
    expect((await (await read(room.room_id, guest, ASK)).json<RoomSnapshotV2>()).end_reactions).toEqual({ schema_version: 1, faces: { [firstA.recording_hash]: "happy" }, partner: "happy", partner_line: "12:2" });
    expect((await (await read(room.room_id, guest, { "X-AfterYou-End-Reactions": "1" })).json<RoomSnapshotV2>()).end_reactions).toEqual({ schema_version: 1, faces: { [firstA.recording_hash]: "happy" }, partner: "happy" });
    expect((await inbox(guest, ASK)).rooms[0]).toMatchObject({ partner_reaction: "happy", partner_line: "12:2" });
    expect((await inbox(guest, { "X-AfterYou-End-Reactions": "1" })).rooms[0]).not.toHaveProperty("partner_line");
    expect((await inbox(guest, CHAT)).rooms[0]).toMatchObject({ partner_line: "12:2" });
    expect((await inbox(guest, {})).rooms[0]).not.toHaveProperty("partner_line");
    // The host's own view names the guest's latest, which has none yet.
    expect((await inbox(host, ASK)).rooms[0]).not.toHaveProperty("partner_line");
    // The next turn, a face alone in a table that holds lines, replaces what the friend sees.
    const second = await send(reply.room, guest, firstB, { end_reaction: "sad" }, ASK, middle);
    expect(second.status).toBe(200);
    expect(await sql(room.room_id, "SELECT face,line FROM end_reactions ORDER BY rowid")).toEqual([{ face: "happy", line: "12:2" }, { face: "sad", line: null }]);
    expect((await inbox(host, ASK)).rooms[0]).toMatchObject({ partner_reaction: "sad" });
    expect((await inbox(host, ASK)).rooms[0]).not.toHaveProperty("partner_line");
  });

  it("may come alone, never changes the recording or its hash, and keeps the table every older room has", async () => {
    const { host, guest, room } = await joined();
    const sent = await send(room, host, firstA, { end_line: "5" }, ASK);
    expect(sent.status).toBe(200);
    expect((await sent.json<MutationV2>()).room.recording_a).toMatchObject({ recording_hash: firstA.recording_hash });
    expect(await sql(room.room_id, "SELECT face,line FROM end_reactions")).toEqual([{ face: null, line: "5" }]);
    expect((await (await read(room.room_id, guest, ASK)).json<RoomSnapshotV2>()).end_reactions).toEqual({ schema_version: 1, faces: {}, partner_line: "5" });
    expect(END_REACTIONS_LINE.schema).toContain("line TEXT");
    // An everyday face alone makes the old table, so an older room's table and its checks are untouched.
    const plain = await joined();
    await send(plain.room, plain.host, firstA, { end_reaction: "happy" }, ASK);
    expect(await sql(plain.room.room_id, "SELECT sql FROM sqlite_master WHERE name='end_reactions'")).toEqual([{ sql: LEGACY_SCHEMAS[0] }]);
  });

  it("widens an older table once, keeping its rows, when the first line comes", async () => {
    const { host, guest, room } = await joined();
    const first = await send(room, host, firstA, { end_reaction: "heart" }, ASK);
    expect(await sql(room.room_id, "SELECT sql FROM sqlite_master WHERE name='end_reactions'")).toEqual([{ sql: LEGACY_SCHEMAS[0] }]);
    const next = await send((await first.json<MutationV2>()).room, guest, firstB, { end_reaction: "sad", end_line: "3" }, ASK, middle);
    expect(next.status).toBe(200);
    expect(await sql(room.room_id, "SELECT sql FROM sqlite_master WHERE name='end_reactions'")).toEqual([{ sql: END_REACTIONS_LINE.schema }]);
    expect(await sql(room.room_id, "SELECT face,line FROM end_reactions ORDER BY rowid")).toEqual([{ face: "heart", line: null }, { face: "sad", line: "3" }]);
  });

  it("is dropped, not refused, in a room that is not a chat room, from a request without the header, or when it is no phrase", async () => {
    const cases = [["half", ASK, "5"], ["chat", { "X-AfterYou-End-Reactions": "1" }, "5"], ["chat", ASK, "12"], ["chat", ASK, "99"], ["chat", ASK, "1:1"], ["chat", ASK, 7]] as const;
    for (const [kind, headers, line] of cases) {
      const made = await joined(true, kind === "chat");
      const sent = await send(made.room, made.host, firstA, { end_reaction: "happy", end_line: line }, headers);
      expect(sent.status, `${kind} ${line}`).toBe(200);
      expect(await sql(made.room.room_id, "SELECT sql FROM sqlite_master WHERE name='end_reactions'")).toEqual([{ sql: LEGACY_SCHEMAS[0] }]);
    }
  });
});
