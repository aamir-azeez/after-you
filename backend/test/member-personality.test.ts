import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { PERSONALITY_HEADER } from "../src/member-personality";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import { countingEnv, meterRows } from "./meter";
import { withConfig } from "./config";

// How each member's pip talks: said in a header on calls already made, kept by seat, served beside reads and turn
// replies only to a phone that says its own. Synthetic ids only.
type Account = { player_id: string; device_token: string };
type Read = RoomSnapshotV2 & { partner_personality?: string };
const [{ a: firstA, b: firstB, checkpoint: middle }, { a: secondA }] = RELAY_STAGES;
const key = () => crypto.randomUUID();
const says = (value?: string): Record<string, string> => value === undefined ? {} : { [PERSONALITY_HEADER]: value };
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}, base: Env = env): Promise<Response> {
  return worker.fetch(new Request("https://talk.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.94." + (++address % 250),
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...base }) as unknown as Env);
}
afterEach(async () => { await reset(); });

async function create(): Promise<Account> {
  const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201);
  return made.json<Account>();
}
async function room(host: Account, guest: Account, hostSays?: string, guestSays?: string): Promise<RoomSnapshotV2> {
  const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY }, says(hostSays));
  expect(made.status).toBe(200);
  const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS }, says(guestSays));
  expect(joined.status).toBe(200);
  return joined.json<RoomSnapshotV2>();
}
async function turn(current: RoomSnapshotV2, account: Account, recording: unknown, said?: string, checkpoint?: unknown, base: Env = env): Promise<MutationV2 & Read> {
  const sent = await call(`/v2/rooms/${current.room_id}/turns`, "POST", account,
    { base_revision: current.revision, branch: current.branch, idempotency_key: key(), recording, ...(checkpoint === undefined ? {} : { checkpoint }) }, says(said), base);
  expect(sent.status).toBe(200); return sent.json<MutationV2 & Read>();
}
const read = async (current: RoomSnapshotV2, account: Account, said?: string) => (await call(`/v2/rooms/${current.room_id}`, "GET", account, undefined, says(said))).json<Read>();
const rows = (roomId: string) => runInDurableObject(env.ROOMS_V2.getByName(roomId), async (_, state) => {
  if (!state.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='member_names'").toArray().length) return null;
  return state.storage.sql.exec<{ player_id: string; display_name: string }>("SELECT player_id,display_name FROM member_names WHERE player_id LIKE '~%' ORDER BY player_id").toArray().map(row => [row.player_id, row.display_name]);
});

describe("partner personality", () => {
  it("keeps what create and join said and serves each member the other's", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest, "grumbly", "calm");
    expect((await read(current, host, "grumbly")).partner_personality).toBe("calm");
    expect((await read(current, guest, "calm")).partner_personality).toBe("grumbly");
  });
  it("takes a change from a turn, in that turn's reply and the next read", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest, "cheery", "calm");
    const played = await turn(current, host, firstA, "curious");
    expect(played.partner_personality).toBe("calm");
    expect((await read(played.room, guest, "calm")).partner_personality).toBe("curious");
  });
  it("ignores any other value and never refuses the request for it", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest, "Calm", "x".repeat(300));
    expect(await rows(current.room_id)).toBeNull();
    const played = await turn(current, host, firstA, "calm");
    const answer = await turn(played.room, guest, firstB, "sleepy", middle);
    expect(answer.partner_personality).toBe("calm");
    expect(await read(answer.room, host, "calm")).not.toHaveProperty("partner_personality");
    await turn(answer.room, host, secondA, "");
    expect(await rows(current.room_id)).toEqual([["~host", "calm"]]);
  });
  it("stores nothing for an old app and answers it as before", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest);
    const played = await turn(current, host, firstA);
    expect(played).not.toHaveProperty("partner_personality");
    expect(await read(played.room, guest)).not.toHaveProperty("partner_personality");
    expect(await rows(current.room_id)).toBeNull();
    // Beside a new app it still gets the same replies, and the new app hears nothing of it.
    const other = await room(host, guest, "calm");
    expect(await read(other, guest)).not.toHaveProperty("partner_personality");
    expect(await read(other, host, "calm")).not.toHaveProperty("partner_personality");
  });
  it("adds no call, writes a row only when the word changes, and adds no table", async () => {
    const host = await create(), guest = await create();
    const spoken = await room(host, guest, "calm", "cheery"), silent = await room(host, guest);
    const withHeader = countingEnv(env), without = countingEnv(env);
    await turn(silent, host, firstA, undefined, undefined, without.env);
    await turn(spoken, host, firstA, "calm", undefined, withHeader.env);
    expect(withHeader.calls).toEqual(without.calls);
    const same = await room(host, guest, "calm", "cheery"), plain = await room(host, guest);
    const written = async (target: RoomSnapshotV2, said?: string) =>
      (await meterRows({ room: env.ROOMS_V2.getByName(target.room_id) }, async () => turn(target, host, firstA, said))).rows.room.written;
    expect(await written(same, "calm")).toBe(await written(plain));
    const tables = (roomId: string) => runInDurableObject(env.ROOMS_V2.getByName(roomId), async (_, state) =>
      state.storage.sql.exec<{ name: string }>("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name").toArray().map(row => row.name));
    expect((await tables(same.room_id)).filter(name => !(name === "member_names"))).toEqual(await tables(plain.room_id));
    // The live version's operator snapshot takes a room that holds them.
    expect((await env.ROOMS_V2.getByName(same.room_id).exportSnapshot("a".repeat(40))).ok).toBe(true);
  });
  it("lets a member who leaves a finished room take theirs", async () => {
    const host = await create(), guest = await create();
    let current = await room(host, guest, "calm", "cheery");
    const [, { b: secondB, checkpoint: final }] = RELAY_STAGES;
    current = (await turn(current, host, firstA, "calm")).room; current = (await turn(current, guest, firstB, "cheery", middle)).room;
    current = (await turn(current, host, secondA, "calm")).room; current = (await turn(current, guest, secondB, "cheery", final)).room;
    expect((await call(`/v2/rooms/${current.room_id}/leave`, "POST", host, { schema_version: 1, leave_finished: true })).status).toBe(200);
    expect(await rows(current.room_id)).toEqual([["~guest", "cheery"]]);
  });
});

describe("personality on a profile", () => {
  const ON = { features: ["POLLEN_EARN", "POLLEN_WARDROBE", "POLLEN_SHOP", "PLAYER_STATS", "PROFILES"], POLLEN_SECRET: "test-pollen-secret-0123456789abcdef" } as unknown as Env;
  const on = () => ({ ...env, ...ON }) as Env;
  const read = (current: RoomSnapshotV2, account: Account, said?: string) => call(`/v2/rooms/${current.room_id}`, "GET", account, undefined, says(said), on());
  const profile = async (viewer: Account, ref: string) => {
    const got = await call(`/v1/profile/${ref}`, "GET", viewer, undefined, {}, on());
    expect(got.status).toBe(200);
    return got.json<{ personality?: string }>();
  };

  it("serves the other seat what a member's room reads said, and nothing for one who never said", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest);
    await read(current, host, "grumbly");
    await read(current, guest);
    expect((await profile(guest, `room:${current.room_id}:host`)).personality).toBe("grumbly");
    expect(await profile(host, `room:${current.room_id}:guest`)).not.toHaveProperty("personality");
  });

  it("follows a change, keeps nothing unlisted, and writes a row only for a change", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest);
    await read(current, host, "calm");
    await read(current, host, "sleepy");
    expect((await profile(guest, `room:${current.room_id}:host`)).personality).toBe("calm");
    await read(current, host, "cheery");
    expect((await profile(guest, `room:${current.room_id}:host`)).personality).toBe("cheery");
    const written = async (said: string) => {
      return (await meterRows({ player: env.PLAYERS.getByName(host.player_id) }, () => read(current, host, said))).rows.player.written;
    };
    const same = await written("cheery"), changed = await written("curious");
    expect(changed).toBeGreaterThan(same);
  });

  it("leaves a worn look this server doesn't know as it is", async () => {
    const host = await create(), guest = await create();
    const current = await room(host, guest);
    await read(current, host, "calm");
    const row = (data?: string) => runInDurableObject(env.PLAYERS.getByName(host.player_id), async (_, state) => {
      if (data !== undefined) state.storage.sql.exec("UPDATE pollen_look SET data=? WHERE id=1", data);
      return JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM pollen_look WHERE id=1").one().data) as Record<string, unknown>;
    });
    const newer = { ...await row(), look: { hat: "hat.from-a-newer-server" }, revision: 7 };
    await row(JSON.stringify(newer));
    await read(current, host, "cheery");
    expect(await row()).toEqual({ ...newer, talk: "cheery" });
  });
});

