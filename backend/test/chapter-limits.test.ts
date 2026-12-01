import { describe, expect, it } from "vitest";
import { boundedTurnValue, MAX_V2_BODY_BYTES } from "../src/v2/protocol";
import { CHAPTERS } from "../src/v2/chapters";
import { openBodyLimits, OPEN_TURNS_BRANCHES } from "../src/v2/open-turns";
import { RELAY_STAGES } from "./relay-chain";

// Per-chapter size bounds, turn length and branch caps. Every kept chapter plays open turns, so each one's bounds come from
// its packed turns and its stages' turn caps (open-turns.ts openBodyLimits).
describe("per-chapter limits", () => {
  it("bounds a turn body by the chapter's limits when it has them, else by the default body cap", () => {
    const body = { schema_version: 7, recording: RELAY_STAGES[0].a, checkpoint: RELAY_STAGES[0].checkpoint };
    expect(() => boundedTurnValue(body)).not.toThrow();
    expect(() => boundedTurnValue(body, undefined)).not.toThrow();
    const wide = { pad: Array.from({ length: Math.ceil(MAX_V2_BODY_BYTES / 500) + 1 }, () => "x".repeat(500)) };
    expect(() => boundedTurnValue(wide)).toThrow("value_too_large");
    expect(() => boundedTurnValue(wide, { turn_body_bytes: MAX_V2_BODY_BYTES * 2, turn_body_values: 44_000 })).not.toThrow();
    expect(() => boundedTurnValue(body, { turn_body_bytes: 1024, turn_body_values: 44_000 })).toThrow("value_too_large");
  });

  it("gives every chapter its open turns bounds and the seven branches that fit its archive", () => {
    expect(CHAPTERS.length).toBe(12);
    for (const { adapter } of CHAPTERS) {
      expect(adapter.open_turns, adapter.key.level_id).toBeDefined();
      expect(adapter.max_branches).toBe(OPEN_TURNS_BRANCHES);
      expect(adapter.max_branches).toBe(7);
      expect(adapter.limits).toEqual(expect.objectContaining(openBodyLimits(adapter.open_turns!)));
      expect(adapter.open_turns!.caps.length).toBe(adapter.stages.length);
    }
  });

  it("keeps malicious turn envelopes bounded by nodes, depth and bytes", () => {
    const limits = CHAPTERS[0].adapter.limits!, recording = RELAY_STAGES[0].a;
    expect(() => boundedTurnValue({ recording, extra: Array(limits.turn_body_values).fill(0) }, limits)).toThrow();
    let deep: unknown = 0; for (let i = 0; i < 17; i++) deep = [deep];
    expect(() => boundedTurnValue({ recording, deep }, limits)).toThrow();
    expect(() => boundedTurnValue({ recording, extra: Array(1000).fill("x".repeat(512)) }, limits)).toThrowError(expect.objectContaining({ code: "value_too_large" }));
  });
});
