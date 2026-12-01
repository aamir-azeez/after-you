import { env } from "cloudflare:workers";
import { reset, evictDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { canonicalJson, digest, randomToken, type Outcome } from "../src/protocol";
import { TESTER_CODE_DOMAIN } from "../src/tester-access";
import { HOST_ACCESS_OUTAGE_GRACE_MS } from "../src/v2/host-access";
import { acceptedRecording, chapter, checkpointV2, initialCheckpoint, recordingV2, boundedValue, MAX_RECORDING_BYTES, MAX_CHECKPOINT_BYTES, MAX_V2_BODY_BYTES } from "../src/v2/protocol";
import { highAndLowV2, rollingHomeV2, houseForTwoV2 } from "../src/v2/protocol-cooperative";
import type { ChapterAdapter, ChapterCheckpoint, ChapterRecording } from "../src/v2/chapter-types";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import type { RoomV2Archive } from "../src/v2/snapshot";
import type { PortableSnapshot } from "../src/snapshot";
import highDefinition from "../../game/tests/fixtures/cooperative/high-and-low-v2-definition.json";
import highA from "../../game/tests/fixtures/cooperative/high-and-low-v2-upper-path-a.json";
import highC from "../../game/tests/fixtures/cooperative/high-and-low-v2-upper-path-c.json";
import highMiddle from "../../game/tests/fixtures/cooperative/high-and-low-v2-upper-path-checkpoint.json";
import lowA from "../../game/tests/fixtures/cooperative/high-and-low-v2-down-and-around-a.json";
import lowC from "../../game/tests/fixtures/cooperative/high-and-low-v2-down-and-around-c.json";
import highFinal from "../../game/tests/fixtures/cooperative/high-and-low-v2-down-and-around-checkpoint.json";
import rollingDefinition from "../../game/tests/fixtures/cooperative/rolling-home-v2-definition.json";
import weightA from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-a.json";
import weightC from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-c.json";
import rollingMiddle from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-checkpoint.json";
import homeA from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-a.json";
import homeC from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-c.json";
import rollingFinal from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-checkpoint.json";
import houseDefinition from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-definition.json";
import openA from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-a.json";
import openC from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-c.json";
import houseMiddle from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-checkpoint.json";
import belowA from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-a.json";
import belowC from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-c.json";
import houseFinal from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-checkpoint.json";
import { fingerprint } from "../src/v2/open-turns";
import { withConfig } from "./config";
import { openStages } from "./open-chain";
import { JOIN_VERSIONS } from "./relay-chain-key";

type Account = { player_id: string; device_token: string; recovery_code: string };
const key = () => crypto.randomUUID(), source = "d".repeat(40), CODE = "SYNTHETIC-COOPERATIVE-TESTER";
const FLAGS = { HIGH_AND_LOW_V2_CHAPTER_ENABLED: "true", ROLLING_HOME_V2_CHAPTER_ENABLED: "true", A_HOUSE_FOR_TWO_V2_CHAPTER_ENABLED: "true" };
/** Each chapter's two stages as two turns (the first and the closing one) and their flat checkpoints (test/open-chain.ts). */
const cases = [
  { adapter: highAndLowV2, definition: highDefinition, ...await stagesOf(highAndLowV2, [[highA, highC, highMiddle], [lowA, lowC, highFinal]]) },
  { adapter: rollingHomeV2, definition: rollingDefinition, ...await stagesOf(rollingHomeV2, [[weightA, weightC, rollingMiddle], [homeA, homeC, rollingFinal]]) },
  { adapter: houseForTwoV2, definition: houseDefinition, ...await stagesOf(houseForTwoV2, [[openA, openC, houseMiddle], [belowA, belowC, houseFinal]]) }
];
async function stagesOf(adapter: ChapterAdapter, triples: Parameters<typeof openStages>[1]) {
  const [one, two] = await openStages(adapter.initial(), triples);
  return { initial: adapter.initial(), a: one.a, b: one.b, middle: one.checkpoint, a2: two.a, b2: two.b, final: two.checkpoint };
}
const playConfig = { REVENUECAT_SECRET_KEY: "synthetic-only", revenuecat: { project_id: "projSynthetic", play_entitlement_lookup_id: "entlPlay", play_product_id: "prodPlay" } };
let requestNo = 0;
function value<T>(outcome: Outcome<T>): T { if (!outcome.ok) throw new Error(outcome.code); return outcome.value; }
async function call(path: string, method = "GET", account?: Account, body?: unknown, overrides: Record<string, unknown> = {}): Promise<Response> {
  const configured: Env = withConfig({ ...env, ...FLAGS, ...overrides });
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.1." + ++requestNo,
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }),
  configured);
}
async function account(): Promise<Account> { const response = await call("/v1/identity", "POST", undefined, {}); expect(response.status).toBe(201); return response.json<Account>(); }
async function grant(host: Account): Promise<void> {
  expect((await call("/v1/tester-access", "POST", host, { schema_version: 1, code: CODE }, { TESTER_ACCESS_ENABLED: "true", TESTER_CODE_SHA256: await digest(TESTER_CODE_DOMAIN + CODE) })).status).toBe(200);
}
async function newRoom(host: Account, selected: ChapterAdapter, idempotency_key = key(), overrides: Record<string, unknown> = {}): Promise<RoomSnapshotV2> {
  const response = await call("/v2/rooms", "POST", host, { ...selected.key, idempotency_key }, overrides); expect(response.status).toBe(200); return response.json<RoomSnapshotV2>();
}
function turn(room: RoomSnapshotV2, recording: unknown, checkpoint?: unknown) { return { base_revision: room.revision, branch: room.branch, idempotency_key: key(), recording, ...(checkpoint ? { checkpoint } : {}) }; }
async function submit(room: RoomSnapshotV2, owner: Account, recording: unknown, checkpoint?: unknown, overrides: Record<string, unknown> = {}): Promise<MutationV2> {
  const response = await call(`/v2/rooms/${room.room_id}/turns`, "POST", owner, turn(room, recording, checkpoint), overrides); expect(response.status).toBe(200); return response.json<MutationV2>();
}
async function pair(selected: ChapterAdapter, tester = true, overrides: Record<string, unknown> = {}) {
  const host = await account(), guest = await account(); if (selected.premium && tester) await grant(host);
  const created = await newRoom(host, selected, key(), overrides);
  const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: created.invite_code, supported_simulation_versions: JOIN_VERSIONS }); expect(joined.status).toBe(200);
  return { host, guest, room: await joined.json<RoomSnapshotV2>() };
}
/** The member who plays `recording`: slot p0 is the host's. */
const owner = <T extends Account>(host: T, guest: T, recording: Record<string, any>): T => recording.player_slot === "p0" ? host : guest;
async function complete(fixture: typeof cases[number]) {
  const { host, guest, room } = await pair(fixture.adapter);
  const a = await submit(room, owner(host, guest, fixture.a), fixture.a), b = await submit(a.room, owner(host, guest, fixture.b), fixture.b, fixture.middle);
  const c = await submit(b.room, owner(host, guest, fixture.a2), fixture.a2), d = await submit(c.room, owner(host, guest, fixture.b2), fixture.b2, fixture.final);
  return { host, guest, initial: room, room: d.room, responses: [a, b, c, d] };
}
async function rehash<T extends Record<string, unknown>>(input: T, hashKey = "recording_hash"): Promise<T> {
  const body = { ...input }; delete body[hashKey]; if (hashKey === "checkpoint_hash") delete body.proof;
  return { ...input, [hashKey]: await digest(canonicalJson(body)) };
}
async function recover(owner: Account): Promise<Account> {
  const next = { ...owner, device_token: randomToken(), recovery_code: randomToken() };
  const response = await call("/v1/identity/recover", "POST", undefined, { player_id: owner.player_id, recovery_code: owner.recovery_code, idempotency_key: key(), next_device_token: next.device_token, next_recovery_code: next.recovery_code }); expect(response.status).toBe(200); return next;
}
function provider(access: boolean | (() => boolean) = true) {
  return vi.spyOn(globalThis, "fetch").mockImplementation(async (url) => Response.json((url instanceof Request ? url.url : String(url)).includes("active_entitlements") ?
    { object: "list", items: (typeof access === "function" ? access() : access) ? [{ entitlement_id: "entlPlay", expires_at: null }] : [], next_page: null } :
    { object: "list", items: [{ object: "purchase", product_id: "prodPlay", store: "play_store", environment: "production", status: "owned", ownership: "purchased", purchased_at: Date.now() - 10000 }], next_page: null }));
}
/** Drops a player's remembered Full Journey answer, as its time passing or an evicted Player does. */
const forgetEntitlement = (id: string) => env.PLAYERS.getByName(id).noteEntitlement(id, null);
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

describe("bounded cooperative chapters", () => {
  it.each(cases)("pins native definitions, all recording bytes and the two-stage chain ($adapter.key.level_id)", async fixture => {
    expect(await digest(canonicalJson(fixture.definition))).toBe(fixture.adapter.key.definition_hash);
    expect(chapter(fixture.adapter.key)).toBe(fixture.adapter); expect(initialCheckpoint(fixture.adapter.key)).toEqual(fixture.initial);
    const records = await Promise.all([fixture.a, fixture.b, fixture.a2, fixture.b2].map(record => recordingV2(record, fixture.adapter.key)));
    records.forEach((record, i) => { expect(record).toEqual([fixture.a, fixture.b, fixture.a2, fixture.b2][i]); expect(acceptedRecording(record)).toBe(true); });
    const middle = await checkpointV2(fixture.middle, initialCheckpoint(fixture.adapter.key), records[0], records[1]); expect(middle).toEqual(fixture.middle);
    expect(await checkpointV2(fixture.final, middle, records[2], records[3])).toEqual(fixture.final);
  });
  it.each(cases)("requires the chapter's rules support before reserving a guest seat ($adapter.key.level_id)", async fixture => {
    const host = await account(), guest = await account(); if (fixture.adapter.premium) await grant(host);
    const room = await newRoom(host, fixture.adapter);
    for (const versions of [undefined, [2, 4, 5]]) {
      const rejected = await call("/v2/rooms/join", "POST", guest, { invite_code: room.invite_code, ...(versions ? { supported_simulation_versions: versions } : {}) });
      expect(rejected.status).toBe(422); expect(await rejected.json()).toMatchObject({ error: { code: "unsupported_simulation_version" } });
      expect(await env.PLAYERS.getByName(guest.player_id).listRooms()).toEqual([]); expect(value(await env.ROOMS_V2.getByName(room.room_id).snapshot(host.player_id))).toEqual(room);
    }
    expect((await call("/v2/rooms/join", "POST", guest, { invite_code: room.invite_code, supported_simulation_versions: JOIN_VERSIONS })).status).toBe(200);
  });
  it.each(cases)("runs both stages, protects invitations and preserves collection/retry bytes ($adapter.key.level_id)", async fixture => {
    const { host, guest, room } = await pair(fixture.adapter), stranger = await account(), path = `/v2/rooms/${room.room_id}`;
    expect((await call(path, "GET", stranger)).status).toBe(404);
    expect((await call("/v2/rooms/join", "POST", stranger, { invite_code: "F".repeat(20), supported_simulation_versions: JOIN_VERSIONS })).status).toBe(404);
    const hostView = await (await call(path, "GET", host)).json<RoomSnapshotV2>();
    expect(room.invite_code).toBeUndefined(); expect(hostView.invite_code).toMatch(/^[A-F0-9]{20}$/);
    expect((await call("/v2/rooms/join", "POST", stranger, { invite_code: hostView.invite_code, supported_simulation_versions: JOIN_VERSIONS })).status).toBe(409);
    expect(await env.PLAYERS.getByName(stranger.player_id).listRooms()).toEqual([]);
    // The stage's first turn is the host's; the guest cannot play it.
    expect((await call(path + "/turns", "POST", guest, turn(room, fixture.a))).status).toBe(409);
    const body = turn(room, fixture.a), aResponse = await call(path + "/turns", "POST", host, body); expect(aResponse.status).toBe(200); const a = await aResponse.json<MutationV2>();
    expect(a.room.recording_a).toEqual(fingerprint(fixture.a as ChapterRecording));
    const b = await submit(a.room, guest, fixture.b, fixture.middle); expect(b.room.active_player_id).toBe(owner(host, guest, fixture.a2).player_id);
    const c = await submit(b.room, owner(host, guest, fixture.a2), fixture.a2), d = await submit(c.room, owner(host, guest, fixture.b2), fixture.b2, fixture.final);
    expect(d.room).toMatchObject({ stage_index: 2, active_role: "complete", checkpoint: fixture.final });
    const retry = await call(path + "/turns", "POST", host, body); expect(retry.status).toBe(200); expect(await retry.json()).toEqual({ receipt: a.receipt, room: await (await call(path, "GET", host)).json() });
    expect((await call(path + "/turns", "POST", host, { ...body, branch: 1 })).status).toBe(409);
    const collection = await (await call(path + "/collection", "GET", host)).json<{ pairs: unknown[] }>(); expect(collection.pairs).toHaveLength(2);
    expect(await (await call(path + "/pairs/p0-0", "GET", guest)).json()).toMatchObject({ checkpoint: fixture.middle });
  });
  it.each(cases)("roundtrips snapshots, forks from a retained checkpoint and keeps original receipts ($adapter.key.level_id)", async fixture => {
    const done = await complete(fixture), stub = env.ROOMS_V2.getByName(done.room.room_id);
    const forkBody = { base_revision: done.room.revision, branch: done.room.branch, stage_index: 1, idempotency_key: key() };
    const forkResponse = await call(`/v2/rooms/${done.room.room_id}/fork`, "POST", done.host, forkBody); expect(forkResponse.status).toBe(200); const fork = await forkResponse.json<MutationV2>();
    const second = owner(done.host, done.guest, fixture.a2);
    expect(fork.room).toMatchObject({ branch: 1, stage_index: 1, checkpoint: fixture.middle, active_player_id: second.player_id });
    const a = await submit(fork.room, second, fixture.a2); await submit(a.room, owner(done.host, done.guest, fixture.b2), fixture.b2, fixture.final);
    const archive = value(await stub.exportSnapshot(source)), saved = JSON.parse(archive) as RoomV2Archive;
    expect(saved.payload).toMatchObject({ format_version: 5, database_schema_version: 3 });
    const restored = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId()); expect(await restored.restoreSnapshot(archive, done.room.room_id)).toMatchObject({ ok: true });
    expect((JSON.parse(value(await restored.exportSnapshot(source))) as RoomV2Archive).payload.tables).toEqual(saved.payload.tables);
    expect(value(await restored.operation(done.host.player_id, done.responses[0].receipt.idempotency_key)).receipt).toEqual(done.responses[0].receipt);
    expect(value(await restored.collection(done.host.player_id)).pairs).toHaveLength(3);
    const playerArchive = value(await env.PLAYERS.getByName(done.host.player_id).exportSnapshot(source)), playerCopy = env.PLAYERS.get(env.PLAYERS.newUniqueId());
    expect(await playerCopy.restoreSnapshot(playerArchive, done.host.player_id)).toMatchObject({ ok: true });
    expect((JSON.parse(value(await playerCopy.exportSnapshot(source))) as PortableSnapshot).payload.tables).toEqual((JSON.parse(playerArchive) as PortableSnapshot).payload.tables);
  });
  it("rejects chapter, outcome, chain and mechanism tampering without changing stored progress", async () => {
    const high = cases[0], flatMiddle = high.middle as Record<string, any>;
    await expect(recordingV2(high.a, rollingHomeV2.key)).rejects.toMatchObject({ code: "recording_chapter_mismatch" });
    const { host, guest, room } = await pair(highAndLowV2), path = `/v2/rooms/${room.room_id}`;
    const finished = await rehash({ ...high.a, completed: true, outcome: { source_ready: true, objective_complete: true } });
    expect((await call(path + "/turns", "POST", host, turn(room, finished))).status).toBe(422);
    const a = await submit(room, host, high.a);
    const badHeight = structuredClone(flatMiddle); badHeight.players.p1.height += 1;
    expect((await call(path + "/turns", "POST", guest, turn(a.room, high.b, await rehash(badHeight, "checkpoint_hash")))).status).toBe(422);
    const badMechanism = structuredClone(flatMiddle); badMechanism.mechanisms.latched_bridges.push("invented-bridge");
    expect((await call(path + "/turns", "POST", guest, turn(a.room, high.b, await rehash(badMechanism, "checkpoint_hash")))).status).toBe(422);
    const badTurns = structuredClone(flatMiddle); badTurns.turn_hashes = ["f".repeat(64), ...badTurns.turn_hashes.slice(1)];
    expect((await call(path + "/turns", "POST", guest, turn(a.room, high.b, await rehash(badTurns, "checkpoint_hash")))).status).toBe(422);
    expect(value(await env.ROOMS_V2.getByName(room.room_id).snapshot(host.player_id))).toEqual(a.room);
  });
  it("retains packet, proof depth and structural node caps", async () => {
    expect([MAX_RECORDING_BYTES, MAX_CHECKPOINT_BYTES, MAX_V2_BODY_BYTES]).toEqual([49152, 229376, 327680]);
    let nested: unknown = {}; for (let i = 0; i < 18; i++) nested = { nested };
    expect(() => boundedValue(nested, MAX_CHECKPOINT_BYTES)).toThrowError();
    expect(() => boundedValue(Array.from({ length: 24001 }, () => 0), MAX_CHECKPOINT_BYTES)).toThrowError();
    const { host, room } = await pair(highAndLowV2);
    expect((await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, { padding: "x".repeat(MAX_V2_BODY_BYTES) })).status).toBe(413);
  });
  it("keeps the House ball free, held by nobody and on a floor, and the Rolling Home ball fitted only in its own cradle", async () => {
    const house = cases[2], { host, guest, room } = await pair(houseForTwoV2), path = `/v2/rooms/${room.room_id}`;
    const first = await submit(room, host, house.a);
    const middle = await submit(first.room, guest, house.b, house.middle), second = await submit(middle.room, host, house.a2);
    const retained = value(await env.ROOMS_V2.getByName(room.room_id).snapshot(host.player_id));
    for (const changes of [{ status: "fitted", holder_slot: "", socket_id: "sunroom-weight" }, { status: "claimed", holder_slot: "p0" }, { holder_slot: "p1" }, { x: 9_999 }, { surface_id: "nowhere" }]) {
      const invalid = structuredClone(house.final) as Record<string, any>; Object.assign(invalid.mechanisms.props["house-ball"], changes);
      expect((await call(path + "/turns", "POST", guest, turn(second.room, house.b2, await rehash(invalid, "checkpoint_hash")))).status).toBe(422);
      expect(value(await env.ROOMS_V2.getByName(room.room_id).snapshot(host.player_id))).toEqual(retained);
    }
    expect((await submit(second.room, guest, house.b2, house.final)).room.active_role).toBe("complete");
    await expect(recordingV2(house.a, rollingHomeV2.key)).rejects.toMatchObject({ code: "recording_chapter_mismatch" });
    const rolling = cases[1], oldFinal = structuredClone(rolling.final) as Record<string, any>;
    Object.assign(oldFinal.mechanisms.props["round-ball"], { status: "claimed", holder_slot: "p0", socket_id: "" });
    await expect(checkpointV2(await rehash(oldFinal, "checkpoint_hash"), rolling.middle as ChapterCheckpoint, rolling.a2 as ChapterRecording, rolling.b2 as ChapterRecording)).rejects.toMatchObject({ code: "checkpoint_prop_mismatch" });
  });
});

describe.each(cases.filter(fixture => fixture.adapter.premium))("host-owned cooperative access ($adapter.key.level_id)", fixture => {
  it("keeps the free chapter available without a purchase/provider and rejects denied paid creation without leaving room links", async () => {
    const host = await account(), requests = provider(false);
    await newRoom(host, highAndLowV2); expect(requests).not.toHaveBeenCalled();
    const before = await env.PLAYERS.getByName(host.player_id).listRooms();
    const denied = await call("/v2/rooms", "POST", host, { ...fixture.adapter.key, idempotency_key: key() }, playConfig); expect(denied.status).toBe(402); expect(await denied.json()).toMatchObject({ error: { code: "host_unlock_required" } });
    requests.mockResolvedValue(new Response(null, { status: 503 }));
    // The refusal is remembered for seconds only (NEGATIVE_FRESH_MS); past them an outage answers 503.
    await forgetEntitlement(host.player_id);
    const unavailable = await call("/v2/rooms", "POST", host, { ...fixture.adapter.key, idempotency_key: key() }, playConfig); expect(unavailable.status).toBe(503); expect(await unavailable.json()).toMatchObject({ error: { code: "entitlement_unavailable" } });
    expect(await env.PLAYERS.getByName(host.player_id).listRooms()).toEqual(before);
  });
  it("uses only the host's verified Play purchase while the guest joins and takes turns without buying", async () => {
    const requests = provider(), { host, guest, room } = await pair(fixture.adapter, false, playConfig);
    expect(requests).toHaveBeenCalledTimes(2);
    const a = await submit(room, host, fixture.a, undefined, playConfig), b = await submit(a.room, guest, fixture.b, fixture.middle, playConfig);
    // Creation checks once (two requests); the host's Player remembers that answer (entitlement.ts EntitlementMemo), so the turns make none.
    expect(b.room.stage_index).toBe(1); expect(requests).toHaveBeenCalledTimes(2);
    for (const [input] of requests.mock.calls) { const url = input instanceof Request ? input.url : String(input); expect(url).toContain(`/customers/${host.player_id}/`); expect(url).not.toContain(guest.player_id); }
    expect(await env.PLAYERS.getByName(guest.player_id).storedTesterGrant(guest.player_id)).toBeNull();
  });
  it("admits a host with an active Play subscription while the guest joins and plays without buying", async () => {
    const subscribed = { ...playConfig, revenuecat: { ...playConfig.revenuecat, play_subscription_product_ids: ["prodMonthly", "prodYearly"] } };
    const requests = vi.spyOn(globalThis, "fetch").mockImplementation(async url => {
      const target = url instanceof Request ? url.url : String(url);
      if (target.includes("active_entitlements")) return Response.json({ object: "list", items: [{ entitlement_id: "entlPlay", expires_at: Date.now() + 86400000 }], next_page: null });
      if (target.includes("/subscriptions?")) return Response.json({ object: "list", items: [{ object: "subscription", product_id: "prodYearly", store: "play_store", environment: "production", ownership: "purchased", gives_access: true, status: "in_grace_period" }], next_page: null });
      return Response.json({ object: "list", items: [], next_page: null });
    });
    const { host, guest, room } = await pair(fixture.adapter, false, subscribed);
    const a = await submit(room, host, fixture.a, undefined, subscribed), b = await submit(a.room, guest, fixture.b, fixture.middle, subscribed);
    expect(b.room.stage_index).toBe(1);
    for (const [input] of requests.mock.calls) { const url = input instanceof Request ? input.url : String(input); expect(url).toContain(`/customers/${host.player_id}/`); expect(url).not.toContain(guest.player_id); }
  });
  it("rejects creation key reuse across free/paid chapters before contacting a purchase provider", async () => {
    const host = await account(), creationKey = key(), room = await newRoom(host, highAndLowV2, creationKey), requests = provider(false);
    const response = await call("/v2/rooms", "POST", host, { ...fixture.adapter.key, idempotency_key: creationKey }, playConfig);
    expect(response.status).toBe(409); expect(await response.json()).toMatchObject({ error: { code: "idempotency_chapter_mismatch" } }); expect(requests).not.toHaveBeenCalled();
    expect((await env.PLAYERS.getByName(host.player_id).listRooms()).map(link => link.room_id)).toEqual([room.room_id]);
  });
  it("returns retained creation and accepted turn/fork receipts without repeating payment checks after access loss", async () => {
    const requests = provider(), host = await account(), guest = await account(), creationKey = key(), created = await newRoom(host, fixture.adapter, creationKey, playConfig);
    const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: created.invite_code, supported_simulation_versions: JOIN_VERSIONS }); const room = await joined.json<RoomSnapshotV2>();
    const body = turn(room, fixture.a), aResponse = await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, body, playConfig); expect(aResponse.status).toBe(200); const a = await aResponse.json<MutationV2>();
    const forkBody = { base_revision: a.room.revision, branch: a.room.branch, stage_index: 0, idempotency_key: key() }, forkResponse = await call(`/v2/rooms/${room.room_id}/fork`, "POST", host, forkBody, playConfig); expect(forkResponse.status).toBe(200); const fork = await forkResponse.json<MutationV2>();
    requests.mockClear().mockResolvedValue(new Response(null, { status: 503 }));
    expect(await newRoom(host, fixture.adapter, creationKey, playConfig)).toEqual(fork.room);
    expect(await (await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, body, playConfig)).json()).toEqual({ receipt: a.receipt, room: fork.room });
    expect(await (await call(`/v2/rooms/${room.room_id}/fork`, "POST", host, forkBody, playConfig)).json()).toEqual(fork);
    expect(requests).not.toHaveBeenCalled();
    expect((await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, { ...body, branch: 1 }, playConfig)).status).toBe(409); expect(requests).not.toHaveBeenCalled();
    // A fresh turn past the outage grace for the room's last verification needs the provider again.
    const realNow = Date.now.bind(Date); vi.spyOn(Date, "now").mockImplementation(() => realNow() + HOST_ACCESS_OUTAGE_GRACE_MS + 60_000);
    expect((await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, turn(fork.room, fixture.a), playConfig)).status).toBe(503);
    expect((await call(`/v2/rooms/${room.room_id}/fork`, "POST", host, { ...forkBody, base_revision: fork.room.revision, branch: fork.room.branch, idempotency_key: key() }, playConfig)).status).toBe(503);
    expect((await call(`/v2/rooms/${room.room_id}`, "GET", guest)).status).toBe(200); expect((await call(`/v2/rooms/${room.room_id}/operations/${a.receipt.idempotency_key}`, "GET", host)).status).toBe(200);
  });
  it("preserves the tester grant and exact room after recovery and eviction without another purchase", async () => {
    const { host, guest, room } = await pair(fixture.adapter), requests = provider(false), next = await recover(host);
    await evictDurableObject(env.PLAYERS.getByName(host.player_id)); await evictDurableObject(env.ROOMS_V2.getByName(room.room_id));
    expect((await call(`/v2/rooms/${room.room_id}`, "GET", host)).status).toBe(401);
    const a = await submit(room, next, fixture.a), b = await submit(a.room, guest, fixture.b, fixture.middle);
    expect(b.room.stage_index).toBe(1); expect(requests).not.toHaveBeenCalled();
    expect((await call(`/v2/rooms/${room.room_id}`, "DELETE", next)).status).toBe(200); expect((await call(`/v2/rooms/${room.room_id}`, "GET", guest)).status).toBe(404);
  });
  it("admits the same retained turn once host access returns and never creates a duplicate receipt", async () => {
    let owned = true; const requests = provider(() => owned), { host, room } = await pair(fixture.adapter, false, playConfig), body = turn(room, fixture.a), path = `/v2/rooms/${room.room_id}`;
    owned = false;
    // Past the creation check's memo: the turn asks the provider and is refused.
    await forgetEntitlement(host.player_id);
    expect((await call(path + "/turns", "POST", host, body, playConfig)).status).toBe(402);
    expect((await call(path + "/operations/" + body.idempotency_key, "GET", host)).status).toBe(404);
    expect(value(await env.ROOMS_V2.getByName(room.room_id).snapshot(host.player_id)).revision).toBe(room.revision);
    owned = true;
    // A refusal is remembered for seconds only (NEGATIVE_FRESH_MS); after it the returned access is seen.
    await forgetEntitlement(host.player_id);
    const accepted = await call(path + "/turns", "POST", host, body, playConfig); expect(accepted.status).toBe(200); const result = await accepted.json<MutationV2>();
    requests.mockClear();
    expect(await (await call(path + "/turns", "POST", host, body, playConfig)).json()).toEqual(result); expect(requests).not.toHaveBeenCalled();
    expect(result.room.revision).toBe(room.revision + 1);
  });
  it("rejects stale credentials when recovery happens during paid creation lookup", async () => {
    const host = await account(); let rotated = false;
    vi.spyOn(globalThis, "fetch").mockImplementation(async () => { if (!rotated) { rotated = true; await recover(host); } return Response.json({ object: "list", items: [{ entitlement_id: "entlPlay", expires_at: null }], next_page: null }); });
    const response = await call("/v2/rooms", "POST", host, { ...fixture.adapter.key, idempotency_key: key() }, { ...playConfig, revenuecat: { ...playConfig.revenuecat, reviewer_ids: [host.player_id] } });
    expect(response.status).toBe(401); expect(await env.PLAYERS.getByName(host.player_id).listRooms()).toEqual([]);
  });
  it("rejects a new turn after credential recovery during the host's purchase lookup", async () => {
    const requests = provider(), { host, room } = await pair(fixture.adapter, false, playConfig); let next: Account | undefined;
    await forgetEntitlement(host.player_id);
    requests.mockImplementation(async () => { if (!next) next = await recover(host); return Response.json({ object: "list", items: [{ entitlement_id: "entlPlay", expires_at: null }], next_page: null }); });
    const response = await call(`/v2/rooms/${room.room_id}/turns`, "POST", host, turn(room, fixture.a), { ...playConfig, revenuecat: { ...playConfig.revenuecat, reviewer_ids: [host.player_id] } });
    expect(response.status).toBe(401); expect(value(await env.ROOMS_V2.getByName(room.room_id).snapshot(host.player_id)).revision).toBe(room.revision);
    expect((await call(`/v2/rooms/${room.room_id}`, "GET", next)).status).toBe(200);
  });
});
