import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { CHAPTERS, advertisedChapters, chapter, chapterFlag, creatable, paid } from "../src/v2/chapters";
import { LEGACY_STAGE_COUNT } from "../src/v2/chapter-types";
import { highAndLowV2 } from "../src/v2/protocol-cooperative";
import { withConfig } from "./config";
import { grantFullJourney } from "./full-journey";

// Every kept chapter (its latest open version only) is created behind its own flag; there is no chapter that is always creatable.
type Account = { player_id: string; device_token: string };
let requestNo = 0;
async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, unknown> = {}, headers: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.18." + (++requestNo % 250),
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers }, body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...env, ...vars }) as Env);
}
async function account(): Promise<Account> { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); }
afterEach(async () => { await reset(); });

const ALL_FLAGS = Object.fromEntries(CHAPTERS.map(row => [row.flag, "true"]));
const NONE = Object.fromEntries(CHAPTERS.map(row => [row.flag, "false"]));
const ids = (rows: { level_id: string; level_version: number }[]) => rows.map(row => `${row.level_id}@${row.level_version}`);
const DELETED = [{ level_id: "relay-isles", level_version: 2, definition_hash: "705b79d266c8acb0b94e7c9955579466654d26492455cca4b6ff27f15684b07b" },
  { level_id: "first-steps", level_version: 1, definition_hash: "72ddc480e0f493c983fb012ce7bfa20a9cb1984ef7263d236c11509a527df85b" }];

describe("chapter table", () => {
  it("holds the twenty-four kept chapters, each behind its own flag", () => {
    expect(ids(CHAPTERS.map(row => row.adapter.key))).toEqual(["long-way-home@3", "turn-of-the-tide@3", "conservatory@2", "high-and-low@2", "the-wishing-well@2", "first-steps@2",
      "rolling-home@2", "a-house-for-two@2", "the-falls@1", "fog-marsh@1", "relay-isles@3", "sleeping-lighthouse@3", "high-and-low@3", "conservatory@3", "long-way-home@4",
      "first-steps@3", "relay-isles@4", "rolling-home@3", "a-house-for-two@3", "the-wishing-well@3", "sleeping-lighthouse@4", "turn-of-the-tide@4", "the-falls@2", "fog-marsh@2"]);
    for (const row of CHAPTERS) {
      expect(row.flag, row.adapter.key.level_id).toMatch(/_CHAPTER_ENABLED$/);
      expect(chapterFlag(row.adapter)).toBe(row.flag);
      expect(creatable(row.adapter, withConfig({ ...env, ...NONE }) as Env), row.flag + " off").toBe(false);
      expect(creatable(row.adapter, withConfig({ ...env, ...NONE, [row.flag]: "true" }) as Env), row.flag + " on").toBe(true);
      // Only its own flag opens it: every other flag on leaves this one shut.
      expect(creatable(row.adapter, withConfig({ ...env, ...ALL_FLAGS, [row.flag]: "false" }) as Env), row.flag + " alone off").toBe(false);
    }
    expect(new Set(CHAPTERS.map(row => row.flag)).size).toBe(CHAPTERS.length);
  });
  it("creates nothing under a malformed CONFIG, and knows no chapter outside the table", () => {
    for (const row of CHAPTERS) expect(creatable(row.adapter, { ...env, CONFIG: "not json" } as Env), row.flag).toBe(false);
    const stranger = { ...highAndLowV2 };
    expect(chapterFlag(stranger)).toBeUndefined();
    expect(creatable(stranger, withConfig({ ...env, ...ALL_FLAGS }) as Env)).toBe(false);
  });
  it("advertises exactly the chapters whose flag is on: room level 1 the two-stage ones, level 2 every one with its stage count", () => {
    expect(advertisedChapters(withConfig({ ...env, ...NONE }) as Env, 1)).toEqual([]);
    expect(advertisedChapters(withConfig({ ...env, ...NONE }) as Env, 2)).toEqual([]);
    const all = withConfig({ ...env, ...ALL_FLAGS }) as Env;
    const levelTwo = advertisedChapters(all, 2);
    expect(ids(levelTwo)).toEqual(ids(CHAPTERS.map(row => row.adapter.key)));
    expect(levelTwo.map(row => row.stage_count)).toEqual(CHAPTERS.map(row => row.adapter.stages.length));
    const levelOne = advertisedChapters(all, 1);
    expect(ids(levelOne)).toEqual(ids(CHAPTERS.filter(row => row.adapter.stages.length === LEGACY_STAGE_COUNT).map(row => row.adapter.key)));
    for (const row of levelOne) expect(row).not.toHaveProperty("stage_count");
    expect(levelOne.length).toBeLessThan(levelTwo.length);
    // One flag adds one row.
    for (const row of CHAPTERS) expect(ids(advertisedChapters(withConfig({ ...env, ...NONE, [row.flag]: "true" }) as Env, 2))).toEqual(ids([row.adapter.key]));
  });
  it("refuses a deleted key, and a changed hash, with unsupported_chapter", () => {
    for (const key of [...DELETED, { ...CHAPTERS[0].adapter.key, definition_hash: "0".repeat(64) }]) {
      expect(() => chapter(key)).toThrowError(expect.objectContaining({ status: 422, code: "unsupported_chapter" }));
    }
  });
});

describe("creating a room", () => {
  it("is allowed for each kept chapter by its own flag and refused with 503 chapter_creation_disabled without it", async () => {
    for (const row of CHAPTERS) {
      const host = await account();
      if (paid(row.adapter)) await grantFullJourney(host);
      const key = { ...row.adapter.key };
      const off = await call("/v2/rooms", "POST", host, { ...key, idempotency_key: crypto.randomUUID() }, { ...NONE });
      expect(off.status, row.flag + " off").toBe(503);
      expect(await off.json()).toMatchObject({ error: { code: "chapter_creation_disabled" } });
      const on = await call("/v2/rooms", "POST", host, { ...key, idempotency_key: crypto.randomUUID() }, { ...NONE, [row.flag]: "true" });
      expect(on.status, row.flag + " on").toBe(200);
      expect(await on.json()).toMatchObject({ level_id: key.level_id, level_version: key.level_version, definition_hash: key.definition_hash });
    }
  });
  it("answers 422 unsupported_chapter for a deleted version, even with every flag on", async () => {
    const host = await account();
    for (const key of DELETED) {
      const response = await call("/v2/rooms", "POST", host, { ...key, idempotency_key: crypto.randomUUID() }, { ...ALL_FLAGS });
      expect(response.status).toBe(422);
      expect(await response.json()).toMatchObject({ error: { code: "unsupported_chapter" } });
    }
  });
  it("lists the chapters through /v2/capabilities by the same flags", async () => {
    const host = await account();
    type Caps = { chapters: { level_id: string; level_version: number; stage_count?: number }[] };
    const none = await (await call("/v2/capabilities", "GET", host, undefined, { ...NONE })).json<Caps>();
    expect(none.chapters).toEqual([]);
    const levelTwo = await (await call("/v2/capabilities", "GET", host, undefined, { ...ALL_FLAGS }, { "X-AfterYou-Room-Level": "2" })).json<Caps>();
    expect(ids(levelTwo.chapters)).toEqual(ids(CHAPTERS.map(row => row.adapter.key)));
    const levelOne = await (await call("/v2/capabilities", "GET", host, undefined, { ...ALL_FLAGS })).json<Caps>();
    expect(levelOne.chapters.every(row => row.stage_count === undefined)).toBe(true);
    expect(ids(levelOne.chapters)).toEqual(ids(CHAPTERS.filter(row => row.adapter.stages.length === LEGACY_STAGE_COUNT).map(row => row.adapter.key)));
  });
});
