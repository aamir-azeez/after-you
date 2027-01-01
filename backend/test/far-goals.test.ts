/// <reference types="vite/client" />
import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { canonicalJson, digest } from "../src/protocol";
import { chapter } from "../src/v2/chapters";
import type { ChapterRecording } from "../src/v2/chapter-types";
import { MAX_POSITION_CM, position } from "../src/v2/protocol-bounds";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import type { DuelView } from "../src/duels/model";
import manifest from "../../game/tests/fixtures/golden/chapter_manifest.json";
import { POLLEN_CLIENT, configJson, openCostly } from "./config";
import { grantFullJourney } from "./full-journey";
import type { Json } from "./open-chain";

/**
 * No level may reach past what the server takes as a position (protocol-bounds.ts position). Fog Marsh's and The Falls' goals
 * stand over 10,000 cm out, where the old limit refused the turn that finishes them in a room (400 invalid_integer).
 * The turns are the native fixtures' own, as a phone sends them: every stage of every chapter through its server checks, and
 * the two far levels whole through the Worker. Synthetic identities only.
 */
type Account = { player_id: string; device_token: string };
type Stage = { turns: Json[]; checkpoint: Json };
const finals = import.meta.glob<Json>("../../game/tests/fixtures/*/*final-checkpoint.json", { import: "default", eager: true });
const definitions = import.meta.glob<Json>("../../game/tests/fixtures/*/*definition.json", { import: "default", eager: true });
const levels = Object.values(manifest.chapters).map(row => ({ name: `${row.level_id}@${row.level_version}`, row }));

/** A level's whole run from its final checkpoint, which nests every stage's turns: each stage with the flat checkpoint its closing turn carries. */
function stagesOf(path: string): Stage[] {
  const stages: Stage[] = [];
  for (let nested = finals["../../game/tests/fixtures/" + path.replace("definition", "final-checkpoint")]; nested.proof?.turns; nested = nested.proof.checkpoint) {
    const { proof, ...checkpoint } = nested;
    stages.unshift({ turns: proof.turns, checkpoint });
  }
  return stages;
}
async function rehash(value: Json, field: string): Promise<Json> { const { [field]: _old, ...body } = value; void _old; return { ...body, [field]: await digest(canonicalJson(body)) }; }
/** The same run with Forgiving catches off, every hash and link made again, as a board or a duel counts only such runs. */
async function unassisted(stages: Stage[]): Promise<Stage[]> {
  const out: Stage[] = []; let previous = stages[0].turns[0].checkpoint_hash as string;
  for (const stage of stages) {
    const turns: Json[] = [];
    for (const turn of stage.turns) turns.push(await rehash({ ...turn, catch_assistance: false, checkpoint_hash: previous, source_recording_hash: turns.at(-1)?.recording_hash ?? "" }, "recording_hash"));
    const checkpoint = await rehash({ ...stage.checkpoint, previous_checkpoint_hash: previous, turn_hashes: turns.map(turn => turn.recording_hash) }, "checkpoint_hash");
    out.push({ turns, checkpoint }); previous = checkpoint.checkpoint_hash;
  }
  return out;
}

const SECRET = "synthetic-pollen-secret-for-tests-only-0005", shared = env as unknown as Json;
const VARS = { CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "DUEL_RUN_CHECKS", "FOG_MARSH_CHAPTER_ENABLED", "THE_FALLS_CHAPTER_ENABLED"] }), POLLEN_SECRET: SECRET };
let address = 0;
const call = (path: string, method: string, account?: Account, body?: unknown) => worker.fetch(new Request("https://far-goals.test" + path, { method,
  headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) },
  body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env, ...openCostly(env) }, VARS) as Env);
async function ok<T = Json>(response: Promise<Response>, status = 200): Promise<T> {
  const answer = await response, text = await answer.text();
  expect(answer.status, text).toBe(status); return JSON.parse(text) as T;
}
async function befriend(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
}
/** Two friends in a party, as a duel asks for, the host with Full Journey. */
async function friends(): Promise<[Account, Account]> {
  const host = await ok<Account>(call("/v1/identity", "POST", undefined, {}), 201), guest = await ok<Account>(call("/v1/identity", "POST", undefined, {}), 201);
  await grantFullJourney(host);
  await befriend(host, guest);
  await ok(call("/v1/duels/party/invite", "POST", host, { schema_version: 1, friend: guest.player_id }));
  await ok(call("/v1/duels/party/accept", "POST", guest, { schema_version: 1, from: host.player_id }));
  return [host, guest];
}
/** Plays `stages` to the end in a new room, each turn sent by the pip that played it. */
async function play(players: [Account, Account], key: object, stages: Stage[], duel?: object): Promise<RoomSnapshotV2> {
  const [host, guest] = players;
  const made = await ok<RoomSnapshotV2>(call("/v2/rooms", "POST", host, { ...key, idempotency_key: crypto.randomUUID(), ...(duel ? { duel } : {}) }));
  let room = await ok<RoomSnapshotV2>(call("/v2/rooms/join", "POST", guest, { invite_code: made.invite_code, supported_simulation_versions: chapter(key).supported_simulation_versions }));
  for (const stage of stages) for (const recording of stage.turns) {
    const body = { base_revision: room.revision, branch: room.branch, idempotency_key: crypto.randomUUID(), recording, ...(recording.completed ? { checkpoint: stage.checkpoint } : {}) };
    const send = (sent: Json) => call(`/v2/rooms/${room.room_id}/turns`, "POST", recording.player_slot === "p0" ? host : guest, sent);
    if (stage === stages.at(-1) && recording.completed) {
      // A refused last turn, as the old limit left one on a phone, changes nothing in the room: the turn sent next is taken.
      const players = { ...stage.checkpoint.players, p0: { ...stage.checkpoint.players.p0, x: MAX_POSITION_CM + 1 } };
      expect((await send({ ...body, checkpoint: await rehash({ ...stage.checkpoint, players }, "checkpoint_hash") })).status).toBe(400);
    }
    const reply = await ok<MutationV2 & { pollen?: Json }>(send(body)); room = reply.room;
    // The turn that finishes the level pays its first clear, and no other turn does.
    expect((reply.pollen?.clears ?? []).length).toBe(room.stage_index === stages.length ? 1 : 0);
  }
  return room;
}

describe("levels that reach far from the origin", () => {
  it.each(levels)("$name: every floor, crossing, item spot and goal is a position the server takes", ({ row }) => {
    const level = definitions["../../game/tests/fixtures/" + row.definition_fixture];
    const spots: Json[] = [...(level.item_spots ?? []), ...level.stages.flatMap((stage: Json) => Object.values(stage).flat().filter((entry): entry is Json => Array.isArray((entry as Json | null)?.position_cm)))];
    expect(spots.length).toBeGreaterThanOrEqual(level.stages.length);
    const points = [...spots.map(spot => [...spot.position_cm, spot.height_cm ?? 0]),
      ...[...level.islands, ...level.bridges, ...level.stairs].flatMap(({ rect_cm: [x1, z1, x2, z2], height_cm = 0, from_height_cm = 0, to_height_cm = 0 }: Json) =>
        [[x1, z1, Math.max(height_cm, from_height_cm)], [x2, z2, Math.max(height_cm, to_height_cm)]])];
    for (const [x, z, height] of points) expect(position({ x, z, height })).toEqual({ x, z, height });
    // A level twice as far out still fits, so the limit never comes close.
    expect(Math.max(...points.flat().map(Math.abs)) * 2).toBeLessThan(MAX_POSITION_CM);
  });

  it.each(levels)("$name: the server takes every stage's real end, and no place off its floors", async ({ row }) => {
    const adapter = chapter(row), stages = stagesOf(row.definition_fixture);
    expect(stages.map(stage => stage.checkpoint.completed_stage_id)).toEqual(adapter.stages.map(stage => stage.id));
    let previous = adapter.initial();
    for (const { turns, checkpoint } of stages) {
      const [a, ...rest] = turns as ChapterRecording[], b = rest.pop()!;
      for (const [x, code] of [[MAX_POSITION_CM, "checkpoint_surface_mismatch"], [MAX_POSITION_CM + 1, "invalid_integer"], [-MAX_POSITION_CM - 1, "invalid_integer"], [0.5, "invalid_integer"]] as const) {
        const players = { ...checkpoint.players, p0: { ...checkpoint.players.p0, x } };
        await expect(adapter.checkpoint(await rehash({ ...checkpoint, players }, "checkpoint_hash"), previous, a, b, rest)).rejects.toMatchObject({ code });
      }
      previous = await adapter.checkpoint(checkpoint, previous, a, b, rest);
    }
    expect(previous.next_stage_id).toBe("");
  });

  describe("in a room", () => {
    const far = levels.filter(level => ["fog-marsh@1", "the-falls@1"].includes(level.name));
    beforeEach(() => { shared.POLLEN_SECRET = SECRET; });
    afterEach(async () => { delete shared.POLLEN_SECRET; await reset(); });
    it.each(far)("$name is played to its end by two friends", async ({ row }) => {
      const players = await friends(), stages = stagesOf(row.definition_fixture), end = stages.at(-1)!.checkpoint;
      const room = await play(players, chapter(row).key, stages);
      for (const player of players) {
        expect(await ok(call(`/v2/rooms/${room.room_id}`, "GET", player))).toMatchObject({ stage_index: stages.length, checkpoint: end });
        expect(await ok(call(`/v2/rooms/${room.room_id}/pairs/${room.completed_pair_ids.at(-1)}`, "GET", player))).toMatchObject({ checkpoint: end });
      }
      // The operator's copy of the room checks every stored stage again.
      expect(await env.ROOMS_V2.getByName(room.room_id).exportSnapshot("a".repeat(40))).toMatchObject({ ok: true });
    }, 60_000);
    it.each(far)("$name is played to its end in a duel, and its run is posted", async ({ name, row }) => {
      const players = await friends(), [rival] = await friends(), stages = await unassisted(stagesOf(row.definition_fixture));
      await befriend(players[0], rival);
      const { duel } = await ok<{ duel: DuelView }>(call("/v1/duels/challenge", "POST", players[0], { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: rival.player_id, board: name }));
      await ok(call(`/v1/duels/${name}/${duel.duel_id}/accept`, "POST", rival, { schema_version: 1 }));
      const room = await play(players, chapter(row).key, stages, { duel_id: duel.duel_id, board: name });
      const nested = stages.reduce<Json>((checkpoint, stage) => ({ ...stage.checkpoint, proof: { checkpoint, turns: stage.turns } }), chapter(row).initial() as unknown as Json);
      expect(await ok(call(`/v1/leaderboards/post/${room.room_id}`, "POST", players[0], { schema_version: 1, checkpoint: nested }))).toMatchObject({ status: "posted" });
      const side = (await ok<{ duel: DuelView }>(call(`/v1/duels/${name}/${duel.duel_id}`, "GET", players[0]))).duel.sides.find(item => item?.you);
      expect(side).toMatchObject({ steps: stages.length, finished: true });
    }, 60_000);
  });
});
