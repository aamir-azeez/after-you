import { Buffer } from "node:buffer";
import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { canonicalJson, digest } from "../src/protocol";
import { TESTER_CODE_DOMAIN } from "../src/tester-access";
import { checkTicks, packRecording, unpackRecording, type Check, type Run } from "../src/v2/recording-codec";
import { PACKED_HEADER } from "../src/v2/packed-rooms";
import { turnOfTheTideV3 } from "../src/v2/protocol-journey";
import type { ChapterRecording } from "../src/v2/chapter-types";
import golden from "../../game/tests/fixtures/v2/packed-recording-golden.json";
import { configJson, withConfig } from "./config";
import { CHAINS } from "./history-chains";

/** Packed recordings (v2/recording-codec.ts, v2/packed-rooms.ts): the codec, the record checks and which rooms take them. */
type Account = { player_id: string; device_token: string };
const tideA = CHAINS.find(chain => chain.name === "turn-of-the-tide")!.stages[0].a as ChapterRecording;
const code = "SYNTHETIC-PACKED-HOST";
let requestNo = 0, features: string[] = ["PACKED_RECORDINGS"];
const shared = env as unknown as Record<string, unknown>;
afterEach(async () => { features = ["PACKED_RECORDINGS"]; delete shared.CONFIG; await reset(); });

const hashed = async <T extends Record<string, unknown>>(value: T, key: string): Promise<T> => {
  const body: Record<string, unknown> = { ...value }; delete body[key];
  return { ...body, [key]: await digest(canonicalJson(body)) } as T;
};

describe("the packed recording codec", () => {
  const runs: Run[] = [{ ticks: 40, x: 0, z: 100, action: false }, { ticks: 1, x: -100, z: -7, action: true }, { ticks: 200, x: 55, z: 0, action: false }];
  const final = "f".repeat(64);
  const checks = (duration: number): Check[] => checkTicks(duration).map((tick, index) => ({ tick, state_hash: tick === duration ? final : (index % 16).toString(16).repeat(64) }));

  it("keeps runs exactly, checks short every second and full every five, and the end as final_state_hash", () => {
    const text = packRecording(runs, checks(241), 241), back = unpackRecording(text, 241, final, 3);
    expect(back.actions).toEqual(runs);
    expect(back.replay_checks.map(check => check.tick)).toEqual([30, 60, 90, 120, 150, 180, 210, 240, 241]);
    expect(back.replay_checks.map(check => check.state_hash.length)).toEqual([16, 16, 16, 16, 64, 16, 16, 16, 64]);
    expect(back.replay_checks.at(-1)!.state_hash).toBe(final);
    expect(back.replay_checks[4].state_hash).toBe("4".repeat(64));
    // Short checks pack the same again: the form is its own canonical encoding.
    expect(packRecording(back.actions, back.replay_checks, 241)).toBe(text);
  });

  it("matches the bytes the game writes", () => {
    for (const item of golden.cases as { duration: number; final: string; actions: Run[]; checks: Check[]; packed: string }[]) {
      expect(packRecording(item.actions, item.checks, item.duration)).toBe(item.packed);
      expect(unpackRecording(item.packed, item.duration, item.final, 9000).actions).toEqual(item.actions);
    }
  });

  it("refuses every other encoding of the same turn", () => {
    const good = new Uint8Array(Buffer.from(packRecording(runs, checks(241), 241), "base64"));
    const bad = (bytes: number[] | Uint8Array) => () => unpackRecording(Buffer.from(Uint8Array.from(bytes)).toString("base64"), 241, final, 3);
    const refused = expect.objectContaining({ status: 422, code: "invalid_packed_recording" });
    expect(bad(good)).not.toThrow();
    expect(bad([...good, 0])).toThrow(refused); // trailing
    expect(bad(good.subarray(0, good.length - 1))).toThrow(refused); // short
    expect(bad([2, ...good.subarray(1)])).toThrow(refused); // unknown format
    // A non-minimal varint for the run count (3 as 0x83 0x00).
    expect(bad([good[0], 0x83, 0x00, ...good.subarray(2)])).toThrow(refused);
    // A stick past 100.
    const wide = Uint8Array.from(good); wide[3] = 101; expect(bad(wide)).toThrow(refused);
    // Two equal runs in a row (40 ticks split 20 + 20).
    expect(() => unpackRecording(packRecording([{ ...runs[0], ticks: 20 }, { ...runs[0], ticks: 20 }, ...runs.slice(1)], checks(241), 241), 241, final, 4)).toThrow(refused);
    expect(() => unpackRecording(packRecording(runs, checks(241), 241), 241, final, 2)).toThrow(refused); // too many runs
    expect(() => unpackRecording(packRecording(runs, checks(241), 241), 240, final, 3)).toThrow(refused); // wrong duration
    expect(() => unpackRecording(packRecording(runs, checks(241), 241) + " ", 241, final, 3)).toThrow(refused); // not canonical base64
    expect(() => unpackRecording(42, 241, final, 3)).toThrow(refused);
  });
});

describe("a packed record", () => {
  it("is taken by the chapter's own checks, and its hash covers the packed bytes", async () => {
    expect(await turnOfTheTideV3.recording(tideA)).toEqual(tideA);
    const other = Buffer.from(tideA.packed!, "base64"); other[other.length - 1] ^= 1;
    await expect(turnOfTheTideV3.recording({ ...tideA, packed: other.toString("base64") })).rejects.toMatchObject({ code: "recording_hash_mismatch" });
    await expect(turnOfTheTideV3.recording({ ...tideA, actions: [] } as never)).rejects.toMatchObject({ code: "unexpected_fields" });
  });

  it("is checked well inside the Worker's CPU on the widest turn", async () => {
    // The tide's longest turn with a new stick every tick: the most runs any turn can hold.
    const ticks = 1800, tick = (index: number): Run => ({ ticks: 1, x: index % 2 ? 100 : -100, z: (index * 37) % 201 - 100, action: index % 7 === 0 });
    const checks = checkTicks(ticks).map(t => ({ tick: t, state_hash: tideA.final_state_hash }));
    const { packed: _packed, ...bare } = tideA; void _packed;
    const widest = await hashed({ ...bare, duration_ticks: ticks, packed: packRecording(Array.from({ length: ticks }, (_, i) => tick(i)), checks, ticks) } as unknown as ChapterRecording, "recording_hash");
    expect(Buffer.from(widest.packed!, "base64").length).toBeLessThan(ticks * 3 + 2 + 60 * 32);
    const started = performance.now(); await turnOfTheTideV3.recording(widest);
    for (let round = 0; round < 20; round++) await turnOfTheTideV3.recording(widest);
    const asPacked = (performance.now() - started) / 21;
    console.log(`widest tide turn checked: ${asPacked.toFixed(3)} ms packed; ${JSON.stringify(widest).length} bytes`);
    expect(asPacked).toBeLessThan(2);
  });
});

describe("rooms and packed turns", () => {
  async function configured(): Promise<Env> {
    shared.CONFIG = configJson({ features });
    const { CONFIG: _config, ...base } = shared; void _config;
    return withConfig({ ...base, features, TESTER_ACCESS_ENABLED: "true", TESTER_CODE_SHA256: await digest(TESTER_CODE_DOMAIN + code) } as never);
  }
  async function call(path: string, method = "GET", owner?: Account, body?: unknown, reader = false) {
    const headers: Record<string, string> = { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.20." + (++requestNo % 250),
      ...(owner ? { "X-Player-Id": owner.player_id, Authorization: "Bearer " + owner.device_token } : {}), ...(reader ? { [PACKED_HEADER]: "1" } : {}) };
    return worker.fetch(new Request("https://after-you.test" + path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) }), await configured());
  }
  async function account(): Promise<Account> { return (await call("/v1/identity", "POST", undefined, {})).json<Account>(); }

  it("are told to a phone that asks while the flag is on", async () => {
    const asked = await call("/v2/capabilities", "GET", await account(), undefined, true);
    expect((await asked.json<Record<string, unknown>>()).packed_recordings_version).toBe(1);
    expect((await (await call("/v2/capabilities", "GET", await account())).json<Record<string, unknown>>()).packed_recordings_version).toBeUndefined();
    features = [];
    expect((await (await call("/v2/capabilities", "GET", await account(), undefined, true)).json<Record<string, unknown>>()).packed_recordings_version).toBeUndefined();
  });
});
