import { env, reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { achievementsView } from "../src/pollen/achievements";
import { applyLedger } from "../src/pollen/wallet";
import { CHAPTERS, replaced } from "../src/v2/chapters";
import { LET_GO_JOIN } from "../src/v2/open-turns";
import { levelNext, sleepingLighthouseV3 } from "../src/v2/protocol-journey";
import { REPLACED_LEVELS, levelPlace, levelsOfPlace } from "../src/v2/replaced-levels";
import { CHAINS, GUEST, HOST, INVITE, JOIN_VERSIONS, ROOM, newRoom, playA, playB, value, type Stage } from "./history-chains";
import { openStages } from "./open-chain";
import firstA from "./fixtures/sleeping-lighthouse-v3-borrowed-light-a.json";
import firstC from "./fixtures/sleeping-lighthouse-v3-borrowed-light-c.json";
import firstEnd from "./fixtures/sleeping-lighthouse-v3-borrowed-light-checkpoint.json";

/** The join list of the newest app that still has the replaced level (0.9.0). */
const BEFORE = JOIN_VERSIONS.filter(version => version !== LET_GO_JOIN);
const gone = sleepingLighthouseV3, next = CHAINS.find(chain => chain.name === "level-next")!;
afterEach(async () => { await reset(); });

describe("a level the game has replaced", () => {
  it("is named once, in both tables", () => {
    expect(CHAPTERS.filter(row => replaced(row.adapter)).map(row => row.adapter.key.level_id)).toEqual(Object.keys(REPLACED_LEVELS));
    expect(levelPlace("sleeping-lighthouse")).toBe("level-next");
    expect(levelPlace("first-steps")).toBe("first-steps");
    expect(levelsOfPlace("level-next")).toEqual(["level-next", "sleeping-lighthouse"]);
  });
  it("is one Hard clear with the level it replaced", async () => {
    const player = env.PLAYERS.getByName("replaced-hard-player");
    await runInDurableObject(player, async (_instance, state) => {
      const line = (level_id: string) => ({ key: `hardclear:${level_id}`, kind: "hardclear", amount: 0, detail: { level_id } });
      applyLedger(state.storage, [line("sleeping-lighthouse"), line("level-next"), line("first-steps")], 1000);
      expect(achievementsView(state.storage).find(row => row.id === "hard_five")?.progress).toBe(2);
    });
  });
  it("still plays between two older apps", async () => {
    const [stage] = await openStages(gone.initial(), [[firstA, firstC, firstEnd]]) as Stage[];
    const room = newRoom();
    value(await room.initialize(ROOM, HOST, INVITE, gone.key));
    let state = value(await room.join(GUEST, INVITE, BEFORE));
    state = await playB(room, await playA(room, state, stage), stage);
    expect(state.stage_index).toBe(1);
  });
  it("refuses the app that came after it before it takes the seat, so an older friend still gets in", async () => {
    const room = newRoom();
    value(await room.initialize(ROOM, HOST, INVITE, gone.key));
    expect(await room.join(GUEST, INVITE, JOIN_VERSIONS)).toMatchObject({ ok: false, status: 422, code: "unsupported_chapter" });
    expect(value(await room.snapshot(HOST)).guest_id).toBeNull();
    expect(value(await room.join(GUEST, INVITE, BEFORE)).guest_id).toBe(GUEST);
  });
  it("keeps an older app out of the level in its place", async () => {
    const room = newRoom();
    value(await room.initialize(ROOM, HOST, INVITE, next.key));
    expect(await room.join(GUEST, INVITE, BEFORE)).toMatchObject({ ok: false, status: 422, code: "unsupported_simulation_version" });
    expect(value(await room.join(GUEST, INVITE, JOIN_VERSIONS)).level_id).toBe(levelNext.key.level_id);
  });
});
