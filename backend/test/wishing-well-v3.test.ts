import { describe, expect, it } from "vitest";
import { canonicalJson, digest } from "../src/protocol";
import { wishingWellV3, WISHING_WELL_V3_HASH } from "../src/v2/protocol-journey";
import { LET_GO_JOIN, joinNeeds } from "../src/v2/open-turns";
import type { ChapterCheckpoint, ChapterRecording } from "../src/v2/chapter-types";
import definition from "../../game/tests/fixtures/journey/the-wishing-well-v3-definition.json";
import initial from "../../game/tests/fixtures/journey/the-wishing-well-v3-initial-checkpoint.json";
import aheadA from "../../game/tests/fixtures/journey/the-wishing-well-v3-go-on-ahead-a.json";
import aheadB from "../../game/tests/fixtures/journey/the-wishing-well-v3-go-on-ahead-b.json";
import aheadC from "../../game/tests/fixtures/journey/the-wishing-well-v3-go-on-ahead-c.json";
import aheadD from "../../game/tests/fixtures/journey/the-wishing-well-v3-go-on-ahead-d.json";
import aheadEnd from "../../game/tests/fixtures/journey/the-wishing-well-v3-go-on-ahead-checkpoint.json";
import backA from "../../game/tests/fixtures/journey/the-wishing-well-v3-back-for-you-a.json";
import backB from "../../game/tests/fixtures/journey/the-wishing-well-v3-back-for-you-b.json";
import backC from "../../game/tests/fixtures/journey/the-wishing-well-v3-back-for-you-c.json";
import backEnd from "../../game/tests/fixtures/journey/the-wishing-well-v3-back-for-you-checkpoint.json";
import bundled from "../src/v2/the-wishing-well-v3.json";
import bundledInitial from "../src/v2/the-wishing-well-v3-initial.json";

/**
 * The Wishing Well@3: @2's journey, but the rope bridge out of the well waits for the ladder step in the first stage too
 * (game/tests/test_the_wishing_well_v3.gd writes the fixtures). The rules number stays 20, so its join marker is what
 * keeps out an app that has no such version.
 */
type Json = Record<string, any>;
const flat = (checkpoint: Json): Json => { const { proof: _proof, ...rest } = checkpoint; void _proof; return rest; };
async function rehash(checkpoint: Json): Promise<ChapterCheckpoint> {
  const { checkpoint_hash: _hash, ...body } = checkpoint; void _hash;
  return { ...checkpoint, checkpoint_hash: await digest(canonicalJson(body)) } as ChapterCheckpoint;
}
const ahead = [aheadA, aheadB, aheadC, aheadD] as unknown as ChapterRecording[];
const back = [backA, backB, backC] as unknown as ChapterRecording[];

describe("the Wishing Well@3", () => {
  it("bundles the phone's definition on rules 20, the way out held by the ladder step", async () => {
    expect(bundled).toEqual(definition);
    expect(bundledInitial).toEqual(initial);
    expect(await digest(canonicalJson(definition))).toBe(WISHING_WELL_V3_HASH);
    expect(wishingWellV3.simulation_version).toBe(20);
    expect(wishingWellV3.open_turns?.caps).toEqual([10, 10]);
    const gates = (definition as Json).stages[0].gates as Json[];
    for (const route of ["rope-walk", "well-ladder"]) expect(gates.find((gate) => gate.route_id === route)?.when).toEqual({ pad_id: "ladder-step" });
    expect(joinNeeds(wishingWellV3)).toContain(LET_GO_JOIN);
  });

  it("accepts every turn and both closing checkpoints, the handle in the winch at the end", async () => {
    for (const turn of [...ahead, ...back]) expect(await wishingWellV3.recording(turn)).toBeTruthy();
    const afterAhead = flat(aheadEnd) as ChapterCheckpoint;
    expect(await wishingWellV3.checkpoint(afterAhead, wishingWellV3.initial(), ahead[0], ahead[3], ahead.slice(1, 3))).toEqual(afterAhead);
    const end = flat(backEnd) as ChapterCheckpoint;
    expect((end as Json).mechanisms.items.handle).toMatchObject({ holder: "", spot: "winch" });
    expect(await wishingWellV3.checkpoint(end, afterAhead, back[0], back[2], [back[1]])).toEqual(end);
  });

  it("refuses a closing checkpoint with a pip away from the bell", async () => {
    const value = structuredClone(flat(aheadEnd));
    value.players.p0.x = 0;
    await expect(wishingWellV3.checkpoint(await rehash(value), wishingWellV3.initial(), ahead[0], ahead[3], ahead.slice(1, 3))).rejects.toMatchObject({ code: "checkpoint_goal_mismatch" });
  });
});
