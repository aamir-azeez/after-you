import { env } from "cloudflare:workers";
import { reset, runInDurableObject as openRaw } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { encode } from "jpeg-js";
import worker from "../src/index";
import { digest, type Outcome } from "../src/protocol";
import { MAX_PURGE_ROOMS } from "../src/photo-purge-routes";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import { acceptTerms } from "./terms";
import { allowPhotos } from "./photo-consent";
import { TERMS_VERSION } from "../src/public-policy";
import { configJson, withConfig } from "./config";
import { countAllRequests, meterAllRows } from "./meter";
import type { RoomV2Archive } from "../src/v2/snapshot";
import { canonicalJson } from "../src/protocol";

// Synthetic players, rooms and pixel blocks only.
const { a, b, checkpoint } = RELAY_STAGES[0];
const H = "H".repeat(22), G = "G".repeat(22), R = "R".repeat(22), I = "AB".repeat(10), SOURCE = "f".repeat(40), OPERATOR = "o".repeat(43);
const key = () => crypto.randomUUID();
function value<T>(outcome: Outcome<T>): T { if (!outcome.ok) throw new Error(outcome.code); return outcome.value; }
const PURGING = configJson({ features: ["PHOTO_PURGE_ENABLED"] });
async function image(blue: number) {
  const bytes = new Uint8Array(encode({ data: new Uint8Array(8 * 8 * 4).fill(blue), width: 8, height: 8 }, 45).data);
  return { byte_length: bytes.length, jpeg_base64: btoa(String.fromCharCode(...bytes)), sha256: [...new Uint8Array(await crypto.subtle.digest("SHA-256", bytes))].map(v => v.toString(16).padStart(2, "0")).join("") };
}
async function upload(blue: number) { const { byte_length: _length, ...body } = await image(blue); return body; }
/** A room with two accepted turns and a photo on each: the host's delivered to both (no pixels left), the guest's still held. */
async function roomWithPhotos(id = R, invite = I) {
  const room = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId()); value(await room.initialize(id, H, invite, RELAY_KEY));
  let state = value(await room.join(G, invite, JOIN_VERSIONS));
  state = value(await room.commit(H, { base_revision: state.revision, branch: 0, idempotency_key: key(), recording: a })).room;
  value(await room.commit(G, { base_revision: state.revision, branch: 0, idempotency_key: key(), recording: b, checkpoint }));
  await acceptTerms(H, G); await allowPhotos(H, G);
  const first = { idempotency_key: key(), recording_hash: a.recording_hash, expected_photo_revision: 0, expected_photo_hash: null, ...await upload(100) };
  const second = { idempotency_key: key(), recording_hash: b.recording_hash, expected_photo_revision: 0, expected_photo_hash: null, ...await upload(180) };
  value(await room.updatePhoto(H, "t0-0-a", first)); value(await room.updatePhoto(G, "t0-0-b", second));
  const ack = { recording_hash: a.recording_hash, photo_revision: 1, sha256: first.sha256 };
  value(await room.acknowledgePhoto(H, "t0-0-a", ack)); value(await room.acknowledgePhoto(G, "t0-0-a", ack));
  return { room, first, second, before: value(await room.snapshot(H)) };
}
type RoomStub = Awaited<ReturnType<typeof roomWithPhotos>>["room"];
/** Runs `run` while the object's own env lists PHOTO_PURGE_ENABLED, then restores it exactly (no CONFIG key left behind). */
async function whilePurging<T>(stub: DurableObjectStub<Rpc.DurableObjectBranded>, run: () => Promise<T>): Promise<T> {
  let had = false, saved: unknown;
  await openRaw(stub, async instance => { const vars = (instance as unknown as { env: Record<string, unknown> }).env; had = Object.hasOwn(vars, "CONFIG"); saved = vars.CONFIG; vars.CONFIG = PURGING; });
  try { return await run(); }
  finally { await openRaw(stub, async instance => { const vars = (instance as unknown as { env: Record<string, unknown> }).env; if (had) vars.CONFIG = saved; else delete vars.CONFIG; }); }
}
const tables = (room: RoomStub) => openRaw(room, async (_, ctx) => Object.fromEntries(["room", "turns", "pairs", "operations"].map(name => [name, ctx.storage.sql.exec(`SELECT * FROM ${name} ORDER BY rowid`).toArray()])));
const photoRows = (room: RoomStub) => openRaw(room, async (_, ctx) => ctx.storage.sql.exec<{ data: string }>("SELECT data FROM photos ORDER BY turn_id").toArray().map(row => JSON.parse(row.data)));
async function archive(room: RoomStub): Promise<RoomV2Archive> { return JSON.parse(value(await room.exportSnapshot(SOURCE))) as RoomV2Archive; }
async function encoded(data: RoomV2Archive) { data.checksum.value = await digest(canonicalJson(data.payload)); return canonicalJson(data); }
afterEach(async () => { await reset(); });

describe("photo retirement in a room", () => {
  it("counts photos, pixels, receipts and delivery rows without writing", async () => {
    const { room } = await roomWithPhotos();
    const census = await room.photoPurgeCensus();
    expect(census).toMatchObject({ photos: 2, live: 2, with_pixels: 1, receipts: 2, delivery_rows: 1 });
    expect(census.payload_bytes).toBeGreaterThan(0); expect(census.stored_bytes).toBeGreaterThan(census.payload_bytes);
    expect(await room.photoPurgeCensus()).toEqual(census);
  });

  it("retires every photo as its owner's removal and leaves gameplay rows and the snapshot alone", async () => {
    const { room, before } = await roomWithPhotos(), game = await tables(room);
    expect(await room.photoPurge()).toEqual({ retired: 2, failed: 0, failures: [] });
    expect(await room.photoPurgeCensus()).toMatchObject({ photos: 2, live: 0, with_pixels: 0, payload_bytes: 0, receipts: 4, delivery_rows: 0 });
    for (const row of await photoRows(room)) expect(row).toMatchObject({ sha256: null, jpeg_base64: null, byte_length: 0, width: null, height: null, photo_revision: 2 });
    expect(await tables(room)).toEqual(game);
    expect(value(await room.snapshot(H))).toEqual(before);
    // The archive check accepts the tombstones and their receipts, so export and restore still work.
    const target = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId());
    expect(await target.restoreSnapshot(await encoded(await archive(room)), R)).toMatchObject({ ok: true });
  });

  it("gives the answer an owner-deleted photo gets, for both members, on every photo read", async () => {
    const { room } = await roomWithPhotos(), control = await roomWithPhotos("C".repeat(22), "CD".repeat(10));
    const owner = value(await control.room.photoOperation(G, control.second.idempotency_key));
    value(await control.room.updatePhoto(G, "t0-0-b", { idempotency_key: key(), recording_hash: b.recording_hash, expected_photo_revision: owner.receipt.photo_revision, expected_photo_hash: control.second.sha256 }, true));
    await room.photoPurge();
    for (const turn of ["t0-0-a", "t0-0-b"]) for (const member of [H, G]) {
      expect(value(await room.photoDelivery(member, turn))).toMatchObject({ available: false, removed_reason: "owner_deleted", photo: { sha256: null } });
      expect(value(await room.photo(member, turn))).toMatchObject({ jpeg_base64: null, photo: { sha256: null, byte_length: 0 } });
    }
    const deleted = value(await control.room.photoDelivery(H, "t0-0-b")), retired = value(await room.photoDelivery(H, "t0-0-b"));
    expect({ ...retired, photo: { ...retired.photo, updated_at: "" } }).toEqual({ ...deleted, photo: { ...deleted.photo, updated_at: "" } });
    // An old app deleting its own copy, or acknowledging, gets the answers it already handles for a removed photo.
    expect(await room.updatePhoto(H, "t0-0-a", { idempotency_key: key(), recording_hash: a.recording_hash, expected_photo_revision: 1, expected_photo_hash: "0".repeat(64) }, true)).toMatchObject({ ok: false, status: 409, code: "stale_photo_revision" });
    expect(await room.acknowledgePhoto(H, "t0-0-b", { recording_hash: b.recording_hash, photo_revision: 1, sha256: "0".repeat(64) })).toMatchObject({ ok: false, status: 409, code: "stale_photo_ack" });
  });

  it("is idempotent, also when two purges overlap", async () => {
    const { room } = await roomWithPhotos();
    const both = await Promise.all([room.photoPurge(), room.photoPurge()]);
    expect(both.every(done => done.failed === 0)).toBe(true);
    const settled = await room.photoPurgeCensus(), rows = await photoRows(room);
    expect(settled).toMatchObject({ live: 0, receipts: 4 });
    expect(await room.photoPurge()).toEqual({ retired: 0, failed: 0, failures: [] });
    expect(await room.photoPurgeCensus()).toEqual(settled); expect(await photoRows(room)).toEqual(rows);
  });

  it("resumes after a stop: a purge that retired one photo leaves the other, and the next run finishes it", async () => {
    const { room } = await roomWithPhotos();
    // Retire the guest's photo as the owner's removal, as a run stopped after one photo would have.
    const second = (await photoRows(room)).find(row => row.turn_id === "t0-0-b");
    value(await room.updatePhoto(G, "t0-0-b", { idempotency_key: "retired-t0-0-b-1", recording_hash: b.recording_hash, expected_photo_revision: second.photo_revision, expected_photo_hash: second.sha256 }, true));
    expect(await room.photoPurgeCensus()).toMatchObject({ live: 1 });
    expect(await room.photoPurge()).toEqual({ retired: 1, failed: 0, failures: [] });
    expect(await room.photoPurgeCensus()).toMatchObject({ live: 0, receipts: 4 });
  });

  it("answers a room nobody wrote with zeros and stores nothing", async () => {
    const blank = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId());
    expect(await blank.photoPurgeCensus()).toEqual({ photos: 0, live: 0, with_pixels: 0, payload_bytes: 0, stored_bytes: 0, receipts: 0, delivery_rows: 0 });
    expect(await blank.photoPurge()).toEqual({ retired: 0, failed: 0, failures: [] });
    await openRaw(blank, async (_, ctx) => expect(ctx.storage.sql.exec("SELECT name FROM sqlite_master WHERE name='photos'").toArray()).toEqual([]));
  });

  it("retires on the next photo read while PHOTO_PURGE_ENABLED, and not before", async () => {
    const { room } = await roomWithPhotos();
    expect(value(await room.photo(G, "t0-0-b")).jpeg_base64).not.toBeNull(); // Flag off: a held photo is served as before.
    await whilePurging(room, async () => {
      expect(value(await room.photo(G, "t0-0-b"))).toMatchObject({ jpeg_base64: null, photo: { sha256: null } });
    });
    expect(await room.photoPurgeCensus()).toMatchObject({ live: 0, with_pixels: 0 });
    const next = await roomWithPhotos("D".repeat(22), "DE".repeat(10));
    await whilePurging(next.room, async () => { expect(value(await next.room.photoDelivery(H, "t0-0-a"))).toMatchObject({ removed_reason: "owner_deleted", available: false }); });
    const last = await roomWithPhotos("E".repeat(22), "EF".repeat(10));
    await whilePurging(last.room, async () => { expect(await last.room.acknowledgePhoto(H, "t0-0-b", { recording_hash: b.recording_hash, photo_revision: 1, sha256: last.second.sha256 })).toMatchObject({ ok: false, code: "stale_photo_ack" }); });
    expect(await last.room.photoPurgeCensus()).toMatchObject({ live: 0 });
  });
});

describe("photo transfers while retired", () => {
  type Account = { player_id: string; device_token: string; recovery_code: string };
  let ip = 0;
  async function call(path: string, method = "GET", owner?: Account, data?: unknown, vars: Record<string, unknown> = {}) {
    return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.51.100." + (++ip % 250),
      ...(owner ? { "X-Player-Id": owner.player_id, Authorization: "Bearer " + owner.device_token } : {}) }, body: data === undefined ? undefined : JSON.stringify(data) }),
      withConfig({ ...env, PHOTO_TRANSFER_ENABLED: "true", ...vars }) as unknown as Env);
  }
  async function account(): Promise<Account> { const response = await call("/v1/identity", "POST", undefined, {}); expect(response.status).toBe(201); return response.json<Account>(); }
  async function transferOf(owner: Account) {
    const transfer = env.PHOTO_TRANSFERS.getByName(owner.player_id), device = await digest(owner.device_token), session = key();
    value(await transfer.start(owner.player_id, device, { schema_version: 1, idempotency_key: session }));
    const pixels = await image(127);
    const entry = { entry_id: "1".repeat(64), room_id: R, turn_id: "t0-0-a", recording_hash: "a".repeat(64), photo_revision: 0, photo_owner: owner.player_id, local_only: true, sha256: pixels.sha256, width: 8, height: 8,
      byte_length: pixels.byte_length, created_at: new Date().toISOString(), jpeg_base64: pixels.jpeg_base64, deleted: false };
    value(await transfer.upload(owner.player_id, device, session, { schema_version: 1, idempotency_key: key(), entries: [entry] }));
    return { transfer, device };
  }
  const operator = (action: string, body: unknown) => worker.fetch(new Request("https://after-you.test/operator/photos/" + action, { method: "POST",
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.51.100." + (++ip % 250), Authorization: "Bearer " + OPERATOR }, body: JSON.stringify(body) }),
    withConfig({ ...env, PHOTO_PURGE_ENABLED: "true", SAFETY_OPERATOR_TOKEN: OPERATOR }) as unknown as Env);

  it("counts reserved transfers read-only, then purges entries and receipts and frees the reservations", async () => {
    const owners = [await account(), await account()], held = [];
    for (const owner of owners) held.push(await transferOf(owner));
    const counted = await (await operator("transfers-count", { schema_version: 1, offset: 0, limit: 20 })).json<{ reservations: number; transfers: { entries: number; bytes: number; operations: number }[] }>();
    expect(counted.reservations).toBe(2); expect(counted.transfers).toHaveLength(2);
    for (const transfer of counted.transfers) expect(transfer).toMatchObject({ entries: 1, operations: 1 }), expect(transfer.bytes).toBeGreaterThan(0);
    expect(JSON.stringify(counted)).not.toContain(owners[0].player_id);
    expect(await (await operator("transfers-count", { schema_version: 1, offset: 0, limit: 20 })).json()).toEqual(counted);
    const purged = await (await operator("transfers-purge", { schema_version: 1, limit: 1 })).json<{ purged: number; entries: number; remaining: number }>();
    expect(purged).toMatchObject({ purged: 1, entries: 1, remaining: 1 });
    const rest = await (await operator("transfers-purge", { schema_version: 1, limit: 20 })).json<{ purged: number; remaining: number }>();
    expect(rest).toMatchObject({ purged: 1, remaining: 0 });
    expect(await (await operator("transfers-purge", { schema_version: 1, limit: 20 })).json()).toMatchObject({ purged: 0, entries: 0, bytes: 0, remaining: 0 });
    expect((await (await operator("transfers-count", { schema_version: 1, offset: 0, limit: 20 })).json<{ reservations: number }>()).reservations).toBe(0);
    // The old app sees what an expired transfer shows: an empty inventory, and entries that are gone.
    for (const [index, owner] of owners.entries()) {
      const { transfer, device } = held[index];
      expect(value(await transfer.inventory(owner.player_id, device))).toMatchObject({ entry_count: 0, entries: [], bytes_used: expect.any(Number) });
      expect(await transfer.read(owner.player_id, device, { schema_version: 1, entry_ids: ["1".repeat(64)] })).toMatchObject({ ok: false, status: 404, code: "transfer_entry_not_found" });
    }
  });

  it("reads an entry as gone while retired even before the purge reaches it, and refuses new uploads", async () => {
    const owner = await account(), { transfer, device } = await transferOf(owner);
    await whilePurging(transfer, async () => {
      expect(value(await transfer.inventory(owner.player_id, device))).toMatchObject({ entry_count: 0, entries: [] });
      expect(await transfer.read(owner.player_id, device, { schema_version: 1, entry_ids: ["1".repeat(64)] })).toMatchObject({ ok: false, status: 404 });
    });
    const refused = await call("/v1/photo-transfer/sessions", "POST", owner, { schema_version: 1, idempotency_key: key() }, { PHOTO_PURGE_ENABLED: "true" });
    expect(refused.status).toBe(503); expect(await refused.json()).toMatchObject({ error: { code: "photo_transfer_disabled" } });
  });
});

describe("operator photo purge routes", () => {
  const ROUTE_VARS = { PHOTO_PURGE_ENABLED: "true", SAFETY_OPERATOR_TOKEN: OPERATOR };
  let ip = 0;
  const send = (action: string, body: unknown, vars: Record<string, unknown> = ROUTE_VARS, token: string | null = OPERATOR, method = "POST") =>
    worker.fetch(new Request("https://after-you.test/operator/photos/" + action, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "203.0.113." + (++ip % 250), ...(token === null ? {} : { Authorization: "Bearer " + token }) },
      body: method === "POST" ? JSON.stringify(body) : undefined }), withConfig({ ...env, ...vars }) as unknown as Env);
  const idOf = (room: RoomStub) => room.id.toString();

  it("counts then purges batches of rooms by object id, repeatable, with counts and object ids only", async () => {
    const one = await roomWithPhotos(), two = await roomWithPhotos("C".repeat(22), "CD".repeat(10)), empty = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId());
    const rooms = [idOf(one.room), idOf(two.room), idOf(empty)];
    const counted = await (await send("rooms-count", { schema_version: 1, rooms })).json<{ totals: { photos: number; live: number }; rooms: unknown[]; unreadable: number }>();
    expect(counted.totals).toMatchObject({ photos: 4, live: 4 }); expect(counted.rooms).toHaveLength(3); expect(counted.unreadable).toBe(0);
    expect(JSON.stringify(counted)).not.toContain(H);
    const purged = await (await send("rooms-purge", { schema_version: 1, rooms })).json();
    expect(purged).toMatchObject({ retired: 4, failed: 0, unreadable: 0 });
    expect(await (await send("rooms-purge", { schema_version: 1, rooms })).json()).toMatchObject({ retired: 0, failed: 0 });
    expect((await (await send("rooms-count", { schema_version: 1, rooms })).json<{ totals: { live: number; with_pixels: number; receipts: number } }>()).totals).toMatchObject({ live: 0, with_pixels: 0, receipts: 8 });
  });

  it("is closed without the flag, without the operator token, and for any other shape", async () => {
    const { room } = await roomWithPhotos(), body = { schema_version: 1, rooms: [idOf(room)] };
    expect((await send("rooms-purge", body, { SAFETY_OPERATOR_TOKEN: OPERATOR })).status).toBe(401); // Flag off: falls through to player auth.
    expect((await send("rooms-purge", body, ROUTE_VARS, null)).status).toBe(401);
    expect((await send("rooms-purge", body, ROUTE_VARS, "p".repeat(43))).status).toBe(401);
    expect((await send("rooms-purge", body, { ...ROUTE_VARS, SAFETY_OPERATOR_TOKEN: undefined })).status).toBe(401);
    expect((await send("rooms-purge", body, ROUTE_VARS, OPERATOR, "GET")).status).toBe(405);
    expect((await send("rooms-erase", body)).status).toBe(404);
    for (const bad of [{ schema_version: 1, rooms: [] }, { schema_version: 1, rooms: ["nothex"] }, { schema_version: 1, rooms: [idOf(room), idOf(room)] }, { schema_version: 2, rooms: [idOf(room)] },
      { schema_version: 1, rooms: Array.from({ length: MAX_PURGE_ROOMS + 1 }, (_, i) => i.toString(16).padStart(64, "0")) }, { schema_version: 1, rooms: [idOf(room)], extra: 1 }]) {
      expect((await send("rooms-purge", bad)).status, JSON.stringify(bad).slice(0, 60)).toBe(400);
    }
    expect(await room.photoPurgeCensus()).toMatchObject({ live: 2 });
  });

  it("costs one object request per room and a few rows per photo, measured", async () => {
    const rooms = [await roomWithPhotos(), await roomWithPhotos("C".repeat(22), "CD".repeat(10))], body = { schema_version: 1, rooms: rooms.map(one => idOf(one.room)) };
    const counted = await meterAllRows(() => send("rooms-count", body));
    const purged = await meterAllRows(async () => (await countAllRequests(env, () => send("rooms-purge", body))).calls);
    // Four photos in all. These bounds feed the dry run's estimate (tools/photo-purge): ~11 rows written and ~35 read per photo, 4 read for a room with none.
    expect(counted.rows.written).toBe(0); expect(counted.rows.read).toBeLessThanOrEqual(4 * 20);
    expect(purged.value).toEqual(["ROOMS_V2.photoPurge", "ROOMS_V2.photoPurge"]);
    // Plus 6 once, not per photo: the safety object (first woken by a retire) creates safety_suspects and safety_check_budget, 3 rows each.
    expect(purged.rows.written).toBeLessThanOrEqual(4 * 14 + 6); expect(purged.rows.read).toBeLessThanOrEqual(4 * 45);
    const again = await meterAllRows(() => send("rooms-purge", body));
    expect(again.rows.written).toBe(0); expect(again.rows.read).toBeLessThanOrEqual(2 * 4 + 4);
  });

  it("closes photo uploads and the capability while retired, and leaves removal open", async () => {
    type Account = { player_id: string; device_token: string };
    const call = (path: string, method: string, account?: Account, body?: unknown, vars: Record<string, unknown> = {}) => worker.fetch(new Request("https://after-you.test" + path, { method,
      headers: { "Content-Type": "application/json", "CF-Connecting-IP": "203.0.113." + (++ip % 250), ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...env, RELAY_PHOTOS_ENABLED: "true", ...vars }) as unknown as Env);
    const host = await (await call("/v1/identity", "POST", undefined, {})).json<Account>();
    const capability = async (vars: Record<string, unknown>) => (await (await call("/v2/capabilities", "GET", host, undefined, vars)).json<{ photo_uploads_enabled: boolean }>()).photo_uploads_enabled;
    expect(await capability({})).toBe(true);
    expect(await capability({ PHOTO_PURGE_ENABLED: "true" })).toBe(false);
    expect((await call("/v1/safety/terms", "POST", host, { schema_version: 1, terms_version: TERMS_VERSION })).status).toBe(200);
    const initial = await (await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY })).json<{ room_id: string; revision: number }>();
    const accepted = await (await call(`/v2/rooms/${initial.room_id}/turns`, "POST", host, { base_revision: initial.revision, branch: 0, idempotency_key: key(), recording: a })).json<{ receipt: { turn_id: string } }>();
    const path = `/v2/rooms/${initial.room_id}/photos/${accepted.receipt.turn_id}`, pixels = await upload(90);
    const body = { idempotency_key: key(), recording_hash: a.recording_hash, expected_photo_revision: 0, expected_photo_hash: null, ...pixels };
    const refused = await call(path, "POST", host, body, { PHOTO_PURGE_ENABLED: "true" });
    expect(refused.status).toBe(503); expect(await refused.json()).toMatchObject({ error: { code: "photo_uploads_disabled" } });
    const removal = await call(path, "DELETE", host, { idempotency_key: key(), recording_hash: a.recording_hash, expected_photo_revision: 1, expected_photo_hash: pixels.sha256 }, { PHOTO_PURGE_ENABLED: "true" });
    expect(removal.status).not.toBe(503); // Removal is not paused: the room answers for the photo itself.
  });
});
