/**
 * The developers' best together time on each board, in game ticks (30 a
 * second, summed over every turn of the run). A run faster than 0.8 times
 * this waits for a person even after its replay passes.
 *
 * Not set yet (null): every passed run on that board waits for a person
 * until the owner fills its number in. leaderboards.test.ts checks that each
 * key is a known board. A number is runTicks (run.ts) on the final checkpoint
 * of a whole run; it only decides which passed runs wait for a person, as every
 * ranked run has still passed its replay.
 */
export const DEVELOPER_BESTS: Readonly<Record<string, number | null>> = Object.freeze({
  "long-way-home@3": null,
  "turn-of-the-tide@3": null,
  "conservatory@2": null,
  "high-and-low@2": null,
  "the-wishing-well@2": null,
  "first-steps@2": null,
  "rolling-home@2": null,
  "a-house-for-two@2": null,
  "the-falls@1": null,
  "fog-marsh@1": null,
  "relay-isles@3": null,
  "sleeping-lighthouse@3": null,
  "high-and-low@3": null,
  "conservatory@3": null,
  "long-way-home@4": null,
  "fog-marsh@2": null,
  "the-falls@2": null,
  "turn-of-the-tide@4": null,
  "sleeping-lighthouse@4": null,
  "the-wishing-well@3": null,
  "a-house-for-two@3": null,
  "rolling-home@3": null,
  "relay-isles@4": null,
  "first-steps@3": null,
});
