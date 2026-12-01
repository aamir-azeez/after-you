import { describe, expect, it } from "vitest";
import { MAX_CHECKPOINT_BYTES, MAX_V2_BODY_BYTES } from "../src/v2/protocol";
import { checkTurnBounds, ROW_ENVELOPE_BYTES, scaledLimits, turnLimits } from "../src/v2/protocol-physical-recording";
import { openBodyLimits } from "../src/v2/open-turns";
import { turnOfTheTideV3 } from "../src/v2/protocol-journey";
import { MAX_ROW_BYTES } from "../src/v2/snapshot";
import cases from "../../game/tests/fixtures/journey/turn-limits-cases.json";

// A pinned definition may declare its own turn lengths. Every kept chapter plays open turns (rules 18 and later), where every
// turn has the second turn's limit.
describe("declared turn limits", () => {
  it("are read from a definition that sets them, and may be equal, the same limit for every turn", () => {
    expect(turnLimits({ simulation_version: 18 })).toBeUndefined();
    expect(turnLimits({ simulation_version: 18, turn_limits: { a_ticks: 2700, b_ticks: 3000 } })).toEqual({ a_ticks: 2700, b_ticks: 3000 });
    for (const version of [18, 19]) {
      expect(turnLimits({ simulation_version: version, turn_limits: { a_ticks: 2730, b_ticks: 2730 } })).toEqual({ a_ticks: 2730, b_ticks: 2730 });
      expect(() => turnLimits({ simulation_version: version, turn_limits: { a_ticks: 2730, b_ticks: 2700 } })).toThrow("invalid turn_limits");
    }
    for (const bad of [{ a_ticks: 0, b_ticks: 10 }, { a_ticks: 1.5, b_ticks: 10 }, { a_ticks: 10, b_ticks: 18_001 }, { b_ticks: 10 }, null])
      expect(() => turnLimits({ simulation_version: 18, turn_limits: bad })).toThrow("invalid turn_limits");
  });

  it("follow the table test_turn_of_the_tide.gd also reads, for the open turns rules", () => {
    const open = (cases.cases as { simulation_version: number }[]).filter(item => item.simulation_version >= 18);
    expect(open.length).toBeGreaterThanOrEqual(8);
    for (const item of open as unknown as { label: string; simulation_version: number; turn_limits?: unknown; valid: boolean; a?: number; b?: number }[]) {
      const definition = { simulation_version: item.simulation_version, ...("turn_limits" in item ? { turn_limits: item.turn_limits } : {}) };
      if (!item.valid) { expect(() => turnLimits(definition), item.label).toThrow("invalid turn_limits"); continue; }
      const turns = turnLimits(definition);
      expect([turns?.a_ticks ?? 900, turns?.b_ticks ?? 1200], item.label).toEqual([item.a, item.b]);
    }
  });

  it("must keep the widest pair inside the row bound and cap the branches", () => {
    const tide = scaledLimits({ a_ticks: 2700, b_ticks: 3000 });
    expect(() => checkTurnBounds(tide, 7)).not.toThrow();
    expect(tide.checkpoint_bytes + 2 * tide.recording_bytes! + ROW_ENVELOPE_BYTES).toBeLessThanOrEqual(MAX_ROW_BYTES);
    expect(() => checkTurnBounds(tide, undefined)).toThrow("turn_limits need max_branches");
    expect(() => checkTurnBounds(tide, 0)).toThrow("turn_limits need max_branches");
    // The ceiling scaledLimits grows the bounds 7.5 times: past the row bound.
    const longest = scaledLimits({ a_ticks: 8999, b_ticks: 9000 });
    expect(() => checkTurnBounds(longest, 7)).toThrow("turn_limits outgrow the room row bound");
    expect(turnOfTheTideV3.max_branches).toBe(7);
    expect(turnOfTheTideV3.limits).toEqual(expect.objectContaining(openBodyLimits(turnOfTheTideV3.open_turns!)));
  });

  it("grow the comfort bounds by the longer turn", () => {
    expect(scaledLimits({ a_ticks: 900, b_ticks: 1200 })).toEqual({ recording_bytes: 65_536, recording_values: 24_000, checkpoint_bytes: MAX_CHECKPOINT_BYTES, checkpoint_values: 24_000,
      turn_body_bytes: MAX_V2_BODY_BYTES, turn_body_values: 32_000 });
    expect(scaledLimits({ a_ticks: 2700, b_ticks: 3000 })).toEqual({ recording_bytes: 196_608, recording_values: 72_000, checkpoint_bytes: 688_128, checkpoint_values: 72_000,
      turn_body_bytes: 983_040, turn_body_values: 96_000 });
  });
});
