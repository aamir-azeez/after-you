import { isObject } from "../protocol";
import { validRoomLink, roomLinkVersion, type RoomLink } from "../room-links";
import { chapter, chapterKey, sameChapter } from "./chapters";
import type { ChapterKey } from "./chapter-types";

/** The create body's complete variable intent is this exact chapter triple. */
export type ChapterCreation = { creation_schema: 1; link: RoomLink; chapter: ChapterKey; simulation_version?: number };
export function validChapterCreation(value: unknown): value is ChapterCreation {
  if (!isObject(value) || Object.keys(value).some(key => !["creation_schema", "link", "chapter", "simulation_version"].includes(key)) || value.creation_schema !== 1 || !validRoomLink(value.link) || roomLinkVersion(value.link) !== 2 || !value.link.host || !isObject(value.chapter) || Object.keys(value.chapter).length !== 3) return false;
  try {
    const selected = chapter(value.chapter);
    return sameChapter(chapterKey(value.chapter), value.chapter as ChapterKey) && (value.simulation_version === undefined || (Number.isInteger(value.simulation_version) && (selected.supported_simulation_versions ?? [selected.simulation_version]).includes(value.simulation_version as number)));
  } catch { return false; }
}
/** A retained creation intent. Old v2 rows predate chapter selection and denoted the first Relay Isles, which no longer exists: they read as no intent. */
export function readCreation(value: unknown): ChapterCreation | null { return validChapterCreation(value) ? value : null; }
