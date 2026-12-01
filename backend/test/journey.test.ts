import { env } from "cloudflare:workers";
import { reset, evictDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { canonicalJson, digest } from "../src/protocol";
import { TESTER_CODE_DOMAIN } from "../src/tester-access";
import { conservatoryV2, longWayHomeV3 } from "../src/v2/protocol-journey";
import { chapter, initialCheckpoint } from "../src/v2/protocol";
import type { ChapterAdapter } from "../src/v2/chapter-types";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import conservatoryA from "../../game/tests/fixtures/journey/conservatory-v2-a-light-above-a.json";
import conservatoryC from "../../game/tests/fixtures/journey/conservatory-v2-a-light-above-c.json";
import conservatoryMiddle from "../../game/tests/fixtures/journey/conservatory-v2-a-light-above-checkpoint.json";
import conservatory2A from "../../game/tests/fixtures/journey/conservatory-v2-the-way-light-returns-a.json";
import conservatory2C from "../../game/tests/fixtures/journey/conservatory-v2-the-way-light-returns-c.json";
import conservatoryFinal from "../../game/tests/fixtures/journey/conservatory-v2-the-way-light-returns-checkpoint.json";
import conservatoryDefinition from "../../game/tests/fixtures/journey/conservatory-v2-definition.json";
import homeA from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-a.json";
import homeC from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-c.json";
import homeMiddle from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-checkpoint.json";
import home2A from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-a.json";
import home2C from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-c.json";
import homeFinal from "../../game/tests/fixtures/journey/long-way-home-v3-final-checkpoint.json";
import homeDefinition from "../../game/tests/fixtures/journey/long-way-home-v3-definition.json";
import { withConfig } from "./config";
import { openStages, type OpenStage } from "./open-chain";
import { JOIN_VERSIONS } from "./relay-chain-key";

// The two paid journey chapters that are not Turn of the Tide's: Conservatory@2 and Long Way Home@3, on open turns.
const cases: { adapter: ChapterAdapter; flag: string; definition: unknown; stages: readonly OpenStage[] }[] = [
  { adapter: conservatoryV2, flag: "CONSERVATORY_V2_CHAPTER_ENABLED", definition: conservatoryDefinition, stages: await openStages(conservatoryV2.initial(), [[conservatoryA, conservatoryC, conservatoryMiddle], [conservatory2A, conservatory2C, conservatoryFinal]]) },
  { adapter: longWayHomeV3, flag: "LONG_WAY_HOME_V3_CHAPTER_ENABLED", definition: homeDefinition, stages: await openStages(longWayHomeV3.initial(), [[homeA, homeC, homeMiddle], [home2A, home2C, homeFinal]]) }
];
type Account = { player_id: string; device_token: string };
let requestNo = 0;
const operationKey = () => crypto.randomUUID(), CODE = "SYNTHETIC-JOURNEY-HOST";
async function call(path: string, flag: string, method = "GET", owner?: Account, body?: unknown) {
  const configured: Env = withConfig({ ...env, [flag]: "true", TESTER_ACCESS_ENABLED: "true", TESTER_CODE_SHA256: await digest(TESTER_CODE_DOMAIN + CODE),
    REVENUECAT_SECRET_KEY: "synthetic-only", revenuecat: { project_id: "projSynthetic", play_entitlement_lookup_id: "entlPlay", play_product_id: "prodPlay" } });
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.3." + ++requestNo,
    ...(owner ? { "X-Player-Id": owner.player_id, Authorization: "Bearer " + owner.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }),
  configured);
}
async function account(flag: string): Promise<Account> { const response = await call("/v1/identity", flag, "POST", undefined, {}); expect(response.status).toBe(201); return response.json<Account>(); }
async function grant(flag: string, owner: Account) { expect((await call("/v1/tester-access", flag, "POST", owner, { schema_version: 1, code: CODE })).status).toBe(200); }
async function room(flag: string, selected: ChapterAdapter) {
  const host = await account(flag), guest = await account(flag); await grant(flag, host);
  const response = await call("/v2/rooms", flag, "POST", host, { ...selected.key, idempotency_key: operationKey() }); expect(response.status).toBe(200);
  const created = await response.json<RoomSnapshotV2>();
  const joined = await call("/v2/rooms/join", flag, "POST", guest, { invite_code: created.invite_code, supported_simulation_versions: JOIN_VERSIONS }); expect(joined.status).toBe(200);
  return { host, guest, current: await joined.json<RoomSnapshotV2>() };
}
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

describe("registered journey chapters", () => {
  it.each(cases)("advertises the chapter as paid ($adapter.key.level_id)", async ({ adapter, flag }) => {
    const host = await account(flag); await grant(flag, host);
    const after = await (await call("/v2/capabilities", flag, "GET", host)).json<{ chapters: Record<string, unknown>[] }>();
    expect(after.chapters).toContainEqual(expect.objectContaining({ ...adapter.key, premium: true, simulation_version: adapter.simulation_version, supported_simulation_versions: adapter.supported_simulation_versions }));
  });
  it.each(cases)("requires only the host's existing unlock and retries one creation ($adapter.key.level_id)", async ({ adapter, flag }) => {
    vi.spyOn(globalThis, "fetch").mockImplementation(async () => Response.json({ object: "list", items: [], next_page: null }));
    const host = await account(flag), body = { ...adapter.key, idempotency_key: operationKey() };
    const denied = await call("/v2/rooms", flag, "POST", host, body); expect(denied.status).toBe(402);
    expect(await env.PLAYERS.getByName(host.player_id).listRooms()).toEqual([]);
    await grant(flag, host);
    const first = await call("/v2/rooms", flag, "POST", host, body); expect(first.status).toBe(200); const created = await first.json<RoomSnapshotV2>();
    expect(await (await call("/v2/rooms", flag, "POST", host, body)).json()).toEqual(created);
    const guest = await account(flag);
    for (const versions of [undefined, [2, 4, 5, 6]]) {
      const deniedJoin = await call("/v2/rooms/join", flag, "POST", guest, { invite_code: created.invite_code, ...(versions ? { supported_simulation_versions: versions } : {}) });
      expect(deniedJoin.status).toBe(422); expect(await env.PLAYERS.getByName(guest.player_id).listRooms()).toEqual([]);
    }
    const joined = await call("/v2/rooms/join", flag, "POST", guest, { invite_code: created.invite_code, supported_simulation_versions: JOIN_VERSIONS }); expect(joined.status).toBe(200);
    expect((await joined.json<RoomSnapshotV2>()).guest_id).toBe(guest.player_id);
    expect((await call(`/v2/rooms/${created.room_id}`, flag, "GET", guest)).status).toBe(200);
  });
  it.each(cases)("retains exact native pins and accepts both stages' turns and flat checkpoints ($adapter.key.level_id)", async ({ adapter, definition, stages }) => {
    expect(chapter(adapter.key)).toBe(adapter);
    expect(await digest(canonicalJson(definition))).toBe(adapter.key.definition_hash);
    let previous = initialCheckpoint(adapter.key);
    for (const stage of stages) {
      const a = await adapter.recording(stage.a), b = await adapter.recording(stage.b);
      expect(await adapter.checkpoint(stage.checkpoint as never, previous, a, b)).toEqual(stage.checkpoint);
      previous = stage.checkpoint as never;
      await expect(adapter.recording({ ...stage.a, simulation_version: 6 })).rejects.toMatchObject({ code: "unsupported_simulation_version" });
    }
  });
  it.each(cases)("uses the same durable roles, receipts, archive and fork lifecycle ($adapter.key.level_id)", async ({ adapter, flag, stages }) => {
    const paired = await room(flag, adapter); let current = paired.current, last = paired.guest;
    for (const stage of stages) {
      const first = stage.a.player_slot === "p0" ? paired.host : paired.guest, second = first === paired.host ? paired.guest : paired.host;
      for (const [index, recording] of [stage.a, stage.b].entries()) {
        const owners = [first, second], body = { base_revision: current.revision, branch: current.branch, idempotency_key: operationKey(), recording, ...(index ? { checkpoint: stage.checkpoint } : {}) };
        const wrong = await call(`/v2/rooms/${current.room_id}/turns`, flag, "POST", owners[1 - index], body); expect(wrong.status).toBe(409);
        const response = await call(`/v2/rooms/${current.room_id}/turns`, flag, "POST", owners[index], body); expect(response.status).toBe(200);
        const accepted = await response.json<MutationV2>();
        expect(await (await call(`/v2/rooms/${current.room_id}/turns`, flag, "POST", owners[index], body)).json()).toEqual(accepted);
        current = accepted.room; last = owners[index];
      }
    }
    expect(current.active_role).toBe("complete"); expect(current.checkpoint).toEqual(stages[1].checkpoint);
    const stub = env.ROOMS_V2.getByName(current.room_id); await evictDurableObject(stub);
    expect(await (await call(`/v2/rooms/${current.room_id}`, flag, "GET", last)).json()).toEqual(current);
    const fork = await call(`/v2/rooms/${current.room_id}/fork`, flag, "POST", paired.host, { base_revision: current.revision, branch: current.branch, stage_index: 1, idempotency_key: operationKey() });
    expect(fork.status).toBe(200); expect((await fork.json<MutationV2>()).room.checkpoint).toEqual(stages[0].checkpoint);
  });
});
