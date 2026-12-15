import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import type { RoomSnapshotV2, MutationV2 } from "../src/v2/room";
import { recordPublicRoom } from "../src/v2/public-room";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { RELAY_FLAG, RELAY_KEY, RELAY_STAGES, JOIN_VERSIONS } from "./relay-chain";
import { POLLEN_CLIENT, configJson } from "./config";
import { madePublicDuel } from "./public-duel";

/**
 * The one guard for "strangers never see each other's real id" (duels/public-mask.ts, v2/public-room.ts roomMasks).
 * A stand-in room with two synthetic players: every /v2 room route (listed from v2/routes.ts, so a new route fails
 * here until it has a probe or an allow-list reason) and the duel view routes are called as each player, and no
 * response body, error bodies included, may hold the other player's real id anywhere: a value, a key or inside a longer string.
 */
type Account = { player_id: string; device_token: string; recovery_code: string };
const SECRET = "synthetic-pollen-secret-for-tests-only-0003";
const ON = { CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", "MATCH_QUEUE_DUELS", "DISPLAY_NAMES_ENABLED", RELAY_FLAG] }), POLLEN_SECRET: SECRET };
const RELAY = "relay-isles@3";
const [one] = RELAY_STAGES;
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://mask.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env }, ON) as Env);
}
async function good<T>(response: Promise<Response>, status = 200): Promise<T> { const answer = await response; const text = await answer.text(); expect(answer.status, text).toBe(status); return JSON.parse(text) as T; }
const identity = () => good<Account>(call("/v1/identity", "POST", undefined, {}), 201);
const key = () => crypto.randomUUID();

// Every operation word v2/routes.ts serves, read from its own source, so a new one cannot slip by unprobed.
const sources = import.meta.glob<string>("../src/v2/routes.ts", { query: "?raw", import: "default", eager: true });
const routesSource = Object.values(sources)[0]!;
function servedOperations(): string[] {
  const found = new Set<string>();
  const alternation = routesSource.match(/\^\\\/v2\\\/rooms\\\/\(\[a-zA-Z0-9_-\]\{22\}\)\(\?:\\\/\(([a-z|-]+)\)/);
  for (const word of alternation![1]!.split("|")) found.add(word);
  for (const [, word] of routesSource.matchAll(/\\\/v2\\\/rooms\\\/\(\[a-zA-Z0-9_-\]\{22\}\)\\\/([a-z-]+)(?:[\\/(]|\$)/g)) found.add(word!);
  return [...found].sort();
}
/** Operations with no probe below, each with its reason. */
const NOT_PROBED: Record<string, string> = {
  photos: "needs a photo upload, and stand-in rooms take none (public_duel_photos_off); only its reads are probed",
  "photo-gate": "answers a bare allowed flag",
  "turn-copies": "posts copies of a phone's own turns, no partner data",
  "replay-transfer": "photo-free replay transfer of the room's own archive, probed only by its reads"
};

type Probe = { name: string; operation: string; method: string; path: string; body?: unknown; headers?: Record<string, string> };
function probes(room: string, turnId: string, recording: string, pair = "p0-0"): Probe[] {
  const base = `/v2/rooms/${room}`, long = "a".repeat(22);
  const extras = { "X-AfterYou-Redo-Extras": "1", "X-AfterYou-Poll-Redo": "1", "X-AfterYou-Known-Room": "1.0" };
  return [
    { name: "room read", operation: "", method: "GET", path: base },
    { name: "room read with every beside field", operation: "", method: "GET", path: base, headers: { ...extras, "X-AfterYou-Compressed": "1" } },
    { name: "unchanged poll", operation: "", method: "GET", path: base, headers: { "X-AfterYou-Known-Room": "2.0", "X-AfterYou-Poll-Redo": "1" } },
    { name: "room list", operation: "", method: "GET", path: "/v2/rooms" },
    { name: "redo read", operation: "redo", method: "GET", path: base + "/redo", headers: extras },
    { name: "redo read v2", operation: "redo", method: "GET", path: base + "/redo", headers: { ...extras, "X-AfterYou-Redo-Version": "2" } },
    { name: "operation by key", operation: "operations", method: "GET", path: `${base}/operations/${long}${long.slice(0, 4)}` },
    { name: "pair reply", operation: "pairs", method: "GET", path: `${base}/pairs/${pair}` },
    { name: "collection", operation: "collection", method: "GET", path: base + "/collection" },
    { name: "tries", operation: "tries", method: "GET", path: base + "/tries" },
    { name: "end reactions", operation: "end-reactions", method: "GET", path: base + "/end-reactions", headers: { "X-AfterYou-Run-Reactions": "1" } },
    { name: "hard read", operation: "hard", method: "GET", path: base + "/hard" },
    { name: "hard read since", operation: "hard", method: "GET", path: base + "/hard/0" },
    { name: "hard reset", operation: "hard-reset", method: "POST", path: base + "/hard-reset", body: {} },
    { name: "photo read", operation: "photos", method: "GET", path: `${base}/photos/${turnId}` },
    { name: "photo delivery", operation: "photos", method: "GET", path: `${base}/photos/${turnId}/delivery` },
    { name: "photo gate", operation: "photo-gate", method: "GET", path: base + "/photo-gate" },
    { name: "photo operation", operation: "photo-operations", method: "GET", path: `${base}/photo-operations/${long}${long.slice(0, 4)}` },
    { name: "reactions read", operation: "reactions", method: "GET", path: base + "/reactions/p0-0" },
    { name: "reaction post", operation: "reactions", method: "POST", path: base + "/reactions/p0-0", body: { idempotency_key: key(), expected_revision: 0, reaction: "love", a_hash: recording, b_hash: recording } },
    { name: "reaction operation", operation: "reaction-operations", method: "GET", path: `${base}/reaction-operations/${long}${long.slice(0, 4)}` },
    { name: "history", operation: "history", method: "GET", path: base + "/history" },
    { name: "history attempt", operation: "history", method: "GET", path: base + "/history/0" },
    { name: "replay transfer", operation: "replay-transfer", method: "GET", path: base + "/replay-transfer", headers: { "X-AfterYou-Looks": "1" } },
    { name: "replay transfer manifest", operation: "replay-transfer", method: "GET", path: base + "/replay-transfer/manifest" },
    { name: "replay transfer operation", operation: "replay-transfer", method: "GET", path: `${base}/replay-transfer/operations/${long}${long.slice(0, 4)}` }
  ];
}

async function standIns(room: string): Promise<string[]> {
  const masks = ["m".repeat(22), "n".repeat(22)];
  await runInDurableObject(env.ROOMS_V2.getByName(room), async (_instance, ctx) => { recordPublicRoom(ctx.storage, masks); });
  return masks;
}
const shared = env as unknown as Record<string, unknown>;
beforeEach(async () => { shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); });
afterEach(async () => { delete shared.POLLEN_SECRET; await reset(); });

describe("strangers never see each other's real id", () => {
  it("every /v2 room route, as each player, in a stand-in room", async () => {
    const host = await identity(), guest = await identity();
    const made = await good<RoomSnapshotV2>(call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY }));
    const joined = await good<RoomSnapshotV2>(call("/v2/rooms/join", "POST", guest, { invite_code: made.invite_code, supported_simulation_versions: JOIN_VERSIONS }));
    await good<MutationV2>(call(`/v2/rooms/${made.room_id}/turns`, "POST", host, { base_revision: joined.revision, branch: joined.branch, idempotency_key: key(), recording: one.a }));
    await standIns(made.room_id);
    const seen: { as: Account; other: Account; label: string; text: string }[] = [];
    const record = async (as: Account, other: Account, label: string, response: Promise<Response>) => { const answer = await response; seen.push({ as, other, label: `${label} (${answer.status})`, text: await answer.text() }); return answer; };
    const path = `/v2/rooms/${made.room_id}`, recordingHash = (one.a as { recording_hash: string }).recording_hash, turnKey = key();
    // A redo ask and its acceptance by the host, then both players' turns again: the mutation replies are bodies a phone gets too.
    const offered = JSON.parse(await (await call(path + "/redo", "GET", guest, undefined, { "X-AfterYou-Redo-Extras": "1" })).text()) as { source: unknown };
    const asked = await record(guest, host, "guest redo ask", call(path + "/redo", "POST", guest, { action: "request", source: offered.source }));
    expect(asked.status).toBe(200);
    const pending = JSON.parse(seen.at(-1)!.text) as { request: { request_id: string } };
    await record(host, guest, "host redo read after ask", call(path + "/redo", "GET", host));
    const current = await good<RoomSnapshotV2>(call(path, "GET", host));
    const forked = await record(host, guest, "host fork", call(path + "/fork", "POST", host, { base_revision: current.revision, branch: current.branch, stage_index: current.stage_index, idempotency_key: key(), redo_request_id: pending.request.request_id }));
    expect(forked.status).toBe(200);
    const restarted = (JSON.parse(seen.at(-1)!.text) as MutationV2).room;
    const hostKey = key();
    const again = await good<MutationV2>(call(path + "/turns", "POST", host, { base_revision: restarted.revision, branch: restarted.branch, idempotency_key: hostKey, recording: one.a }));
    const turned = await record(guest, host, "guest turn", call(path + "/turns", "POST", guest, { base_revision: again.room.revision, branch: again.room.branch, idempotency_key: turnKey, recording: one.b, checkpoint: one.checkpoint }));
    expect(turned.status).toBe(200);
    await record(guest, host, "guest turn retried", call(path + "/turns", "POST", guest, { base_revision: again.room.revision, branch: again.room.branch, idempotency_key: turnKey, recording: one.b, checkpoint: one.checkpoint }));
    await record(guest, host, "guest operation by key", call(`${path}/operations/${turnKey}`, "GET", guest));
    await record(host, guest, "host operation by key", call(`${path}/operations/${hostKey}`, "GET", host));
    const pair = (await good<{ pairs: { pair_id: string }[] }>(call(path + "/collection", "GET", host))).pairs[0]?.pair_id;
    expect(pair).toBeDefined();
    for (const [as, other] of [[host, guest], [guest, host]] as [Account, Account][]) {
      for (const probe of probes(made.room_id, "t0-0-a", recordingHash, pair!)) await record(as, other, `${as === host ? "host" : "guest"} ${probe.name}`, call(probe.path, probe.method, as, probe.body, probe.headers));
    }
    await record(host, guest, "host room after the turns", call(path, "GET", host));
    // Leaving is last: it ends the guest's membership.
    await record(guest, host, "guest leave", call(path + "/leave", "POST", guest, { schema_version: 1 }));
    await record(host, guest, "host room after leave", call(path, "GET", host));
    await record(host, guest, "host list after leave", call("/v2/rooms", "GET", host));
    for (const item of seen) {
      expect(item.text, item.label).not.toContain(item.other.player_id);
      expect(item.text, item.label).not.toContain(item.other.recovery_code);
    }
    // The scan is not vacuous: the host's room read shows the guest by a stand-in, and most probes answered 200.
    expect(seen.find(item => item.label.startsWith("host room read (200)"))!.text).toContain("n".repeat(22));
    expect(seen.filter(item => item.label.endsWith("(200)")).length).toBeGreaterThan(8);
    // The reaction and hard routes answer the same way, not by chance of an empty room.
    expect(seen.find(item => item.label.startsWith("host reactions read"))!.label).toContain("409");
    expect(seen.find(item => item.label.startsWith("guest reaction post"))!.label).toContain("409");
    expect(seen.find(item => item.label.startsWith("host reaction operation"))!.label).toContain("409");
  });

  it("lists every route word of v2/routes.ts with a probe or a reason", () => {
    const probed = new Set(probes("r".repeat(22), "t0-0-a", "h").map(probe => probe.operation));
    // The mutating words are posted by the room test above, not probed here.
    const mutations: Record<string, string> = { turns: "posted in the room test", fork: "posted in the room test", leave: "posted last in the room test" };
    const missing = servedOperations().filter(word => !probed.has(word) && !(word in NOT_PROBED) && !(word in mutations) && word !== "reactions");
    expect(missing, "add a probe to probes() or a reason to NOT_PROBED").toEqual([]);
    for (const word of ["history", "replay-transfer", "turn-copies", "photos"]) expect(servedOperations()).toContain(word);
  });

  it("the duel views of a public duel, as each player, name no stranger", async () => {
    const [a, partnerA, b, partnerB] = [await identity(), await identity(), await identity(), await identity()];
    const duel = await madePublicDuel([a, partnerA, b, partnerB].map(account => account.player_id), RELAY, false);
    const ids = [a, partnerA, b, partnerB];
    for (const [viewer, strangers] of [[a, [partnerA, b, partnerB]], [b, [a, partnerA, partnerB]]] as const) {
      for (const path of ["/v1/duels", `/v1/duels/${RELAY}/${duel.duel_id}`, "/v1/duels/public/me", "/v1/duels/ghosts"]) {
        const answer = await call(path, "GET", viewer), text = await answer.text();
        for (const stranger of strangers) expect(text, path).not.toContain(stranger.player_id);
        expect(ids.length).toBe(4);
      }
    }
  });
});
