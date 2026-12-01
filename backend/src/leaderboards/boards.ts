import { CHAPTERS } from "../v2/chapters";
import type { ChapterAdapter, ChapterKey } from "../v2/chapter-types";
import { DEVELOPER_BESTS } from "./developer-bests";
import openings from "../../../game/content/board_openings.json";

/**
 * One board per chapter definition: `<level_id>@<level_version>`, so a new
 * chapter version is a new key and opens fresh boards. A board whose chapter
 * changed after it opened (game/content/board_openings.json names the
 * definition it opened on; the app's services/leaderboard_runs.gd board_key
 * reads the same file) keeps that key for the definition it opened on, and the
 * chapter's current definition ranks on `<level_id>-<first 8 of its hash>@<level_version>`:
 * a fresh board with its own top 10, Our run, replays and duels. Only the
 * chapters this server knows have a board, so no request can open a Durable
 * Object by an arbitrary name.
 */
const OPENED: Readonly<Record<string, string>> = Object.freeze({ ...(openings as { boards: Record<string, string> }).boards });

export function boardKey(key: ChapterKey): string {
  const plain = `${key.level_id}@${key.level_version}`, opened = OPENED[plain];
  return opened === undefined || opened === key.definition_hash ? plain : `${key.level_id}-${key.definition_hash.slice(0, 8)}@${key.level_version}`;
}

const CHAPTERS_WITH_BOARDS = CHAPTERS.map(row => row.adapter);
/** Every chapter's current board, in chapter order. */
const KEYS: readonly string[] = Object.freeze([...new Set(CHAPTERS_WITH_BOARDS.map(adapter => boardKey(adapter.key)))]);
/** Board -> the chapter definition that ranks there. */
const CHAPTER_OF: ReadonlyMap<string, ChapterAdapter> = new Map(CHAPTERS_WITH_BOARDS.map(adapter => [boardKey(adapter.key), adapter]));

/** Every board this server can hold, in chapter order. */
export function boardKeys(): readonly string[] { return KEYS; }

/** `value` when it names a known board, else null. */
export function knownBoard(value: unknown): string | null {
  return typeof value === "string" && KEYS.includes(value) ? value : null;
}

/** The chapter definition a known board ranks, or null. */
export function boardChapter(board: string): ChapterAdapter | null {
  return CHAPTER_OF.get(board) ?? null;
}

/** The developers' best time on a board, in ticks, or null while it is not set. */
export function developerBest(board: string): number | null {
  const ticks = (DEVELOPER_BESTS as Record<string, number | null>)[board];
  return typeof ticks === "number" && Number.isSafeInteger(ticks) && ticks > 0 ? ticks : null;
}
