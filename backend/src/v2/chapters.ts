import { ApiError, object } from "../protocol";
import { flagOn, type FlagVar } from "../flags";
import { longWayHomeV3, longWayHomeV4, conservatoryV2, conservatoryV3, firstStepsV2, fogMarsh, levelNext, relayIslesV3, sleepingLighthouseV3, theFalls, turnOfTheTideV3, wishingWellV2, wishingWellV3 } from "./protocol-journey";
import { highAndLowV2, highAndLowV3, rollingHomeV2, houseForTwoV2 } from "./protocol-cooperative";
import { LEGACY_STAGE_COUNT, type ChapterAdapter, type ChapterKey } from "./chapter-types";

/** Every chapter in advertised order, with the flag that gates creating it
 * ("" = always creatable, which a shipped chapter's flag becomes once retired,
 * flags.ts RETIRED_FLAGS). A published open version stays when a newer one of
 * its chapter arrives, for the rooms, boards and replays made on it and the apps
 * that only know it; the closed versions before them are not played (owner,
 * 2026-11-29), so a room or record keyed to one answers unsupported_chapter. `full_journey` sells a chapter whose
 * published definition is free as Full Journey (the game's descriptor
 * "full_journey"): its key, pins and advertised `premium` stay the definition's,
 * and every access and Pollen check asks paid(). `until` marks a level the game has replaced (replaced-levels.ts): no app
 * from that version on has it, so its row, files, flag and rates go once the lowest version the game lets play is that one
 * on every store. */
export const CHAPTERS: readonly { readonly adapter: ChapterAdapter; readonly flag: FlagVar | ""; readonly full_journey?: true; readonly until?: string }[] = Object.freeze([
  { adapter: longWayHomeV3, flag: "LONG_WAY_HOME_V3_CHAPTER_ENABLED" },
  { adapter: turnOfTheTideV3, flag: "TURN_OF_THE_TIDE_V3_CHAPTER_ENABLED", full_journey: true },
  { adapter: conservatoryV2, flag: "CONSERVATORY_V2_CHAPTER_ENABLED" },
  { adapter: highAndLowV2, flag: "HIGH_AND_LOW_V2_CHAPTER_ENABLED" },
  { adapter: wishingWellV2, flag: "THE_WISHING_WELL_V2_CHAPTER_ENABLED" },
  { adapter: firstStepsV2, flag: "FIRST_STEPS_V2_CHAPTER_ENABLED" },
  { adapter: rollingHomeV2, flag: "ROLLING_HOME_V2_CHAPTER_ENABLED" },
  { adapter: houseForTwoV2, flag: "A_HOUSE_FOR_TWO_V2_CHAPTER_ENABLED" },
  { adapter: theFalls, flag: "THE_FALLS_CHAPTER_ENABLED" },
  { adapter: fogMarsh, flag: "FOG_MARSH_CHAPTER_ENABLED" },
  { adapter: relayIslesV3, flag: "RELAY_ISLES_V3_CHAPTER_ENABLED" },
  { adapter: sleepingLighthouseV3, flag: "SLEEPING_LIGHTHOUSE_V3_CHAPTER_ENABLED", until: "0.9.1" },
  { adapter: highAndLowV3, flag: "HIGH_AND_LOW_V3_CHAPTER_ENABLED" },
  { adapter: conservatoryV3, flag: "CONSERVATORY_V3_CHAPTER_ENABLED" },
  { adapter: longWayHomeV4, flag: "LONG_WAY_HOME_V4_CHAPTER_ENABLED" },
  { adapter: wishingWellV3, flag: "THE_WISHING_WELL_V3_CHAPTER_ENABLED" },
  { adapter: levelNext, flag: "LEVEL_NEXT_CHAPTER_ENABLED" },
]);
/** The levels played alone only (the game's descriptor "solo_only"): their stage ids by level id. They have no rooms, boards or
 * flag; the server only pays their solo clears (player-stats.ts, pollen/routes.ts). test/chapter-manifest.test.ts pins them to the game's. */
export const SOLO_ONLY_LEVELS: Readonly<Record<string, readonly string[]>> = Object.freeze({
  "pip-school": ["first-walk", "hold-the-plank", "hands-full", "the-school-bell"],
});
/** The stage ids of a level by its id, whichever version, played alone only or not; null for one the game does not have. */
export function levelStages(levelId: string): readonly string[] | null {
  if (Object.hasOwn(SOLO_ONLY_LEVELS, levelId)) return SOLO_ONLY_LEVELS[levelId];
  return CHAPTERS.find(row => row.adapter.key.level_id === levelId)?.adapter.stages.map(stage => stage.id) ?? null;
}
const entries: readonly ChapterAdapter[] = CHAPTERS.map(row => row.adapter);
/** Exact immutable authored registry; unknown versions never fall back. */
export function chapter(value: unknown): ChapterAdapter {
  const key = object(value);
  const found = entries.find(entry => entry.key.level_id === key.level_id && entry.key.level_version === key.level_version && entry.key.definition_hash === key.definition_hash);
  if (!found) throw new ApiError(422, "unsupported_chapter");
  return found;
}
/** The one "is this level version still offered" check: whether any CHAPTERS row has this level id and version (flags only gate creating, so an unreleased chapter is still offered). A room, duel or record keyed to a version that is not here was retired (0.9.1). */
export function versionOffered(levelId: unknown, levelVersion: unknown): boolean {
  return entries.some(entry => entry.key.level_id === levelId && entry.key.level_version === levelVersion);
}
/** versionOffered for a board key "level_id@level_version" (a duel's board). */
export function boardOffered(board: string): boolean {
  const at = board.lastIndexOf("@");
  return at > 0 && versionOffered(board.slice(0, at), Number(board.slice(at + 1)));
}
export function chapterKey(value: unknown): ChapterKey { return { ...chapter(value).key }; }
export function sameChapter(a: ChapterKey, b: ChapterKey): boolean {
  return a.level_id === b.level_id && a.level_version === b.level_version && a.definition_hash === b.definition_hash;
}
/** Whether playing the chapter needs Full Journey: its definition's flag or its row's full_journey. */
export function paid(entry: ChapterAdapter): boolean {
  return entry.premium || CHAPTERS.find(row => row.adapter === entry)?.full_journey === true;
}
/** Whether the game has replaced the chapter's level (CHAPTERS `until`): only older apps still play it. */
export function replaced(entry: ChapterAdapter): boolean {
  return CHAPTERS.find(row => row.adapter === entry)?.until !== undefined;
}
/** The flag gating this chapter: "" if always creatable, undefined if unknown. */
export function chapterFlag(entry: ChapterAdapter): FlagVar | "" | undefined {
  return CHAPTERS.find(row => row.adapter === entry)?.flag;
}
export function creatable(entry: ChapterAdapter, env: Env): boolean {
  const flag = chapterFlag(entry);
  return flag === "" || (flag !== undefined && flagOn(env, flag));
}
/** Room level 1 (every client that does not ask): the two-stage chapters. Room
 * level 2 adds chapters with more stages and names each chapter's stage count. */
export function advertisedChapters(env: Env, roomLevel = 1) {
  return entries.filter(entry => creatable(entry, env) && (roomLevel >= 2 || entry.stages.length === LEGACY_STAGE_COUNT)).map(entry => ({ ...entry.key, premium: entry.premium, recording_version: entry.recording_version, simulation_version: entry.simulation_version, ...(entry.supported_simulation_versions ? { supported_simulation_versions: entry.supported_simulation_versions } : {}), ...(roomLevel >= 2 ? { stage_count: entry.stages.length } : {}) }));
}
