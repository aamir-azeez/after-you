/**
 * Levels taken out of the game, each with the level that has its place (the game's descriptor "replaces"). What a player did
 * in the old one stays on record under its own id for good, and counts wherever the new one is asked for: a Special's
 * unlock, Every Hard and the play-together goal. Rooms, boards and solo clears are never joined: a version is its own.
 */
export const REPLACED_LEVELS: Readonly<Record<string, string>> = Object.freeze({ "sleeping-lighthouse": "level-next" });

/** The level id that has `level`'s place now: itself, unless it was replaced. */
export function levelPlace(level: string): string { return Object.hasOwn(REPLACED_LEVELS, level) ? REPLACED_LEVELS[level] : level; }

/** `level` and every level it replaced: a clear of any of them counts for it. */
export function levelsOfPlace(level: string): string[] { return [level, ...Object.keys(REPLACED_LEVELS).filter(gone => REPLACED_LEVELS[gone] === level)]; }
