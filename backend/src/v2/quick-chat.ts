/**
 * Quick chat lines (game quick chat): the wire holds a phrase id and, for one phrase, a step index; text, translations
 * and filters live in the app, so every line is ours and no player text ever reaches the server.
 * Hello tab 1 to 8, Plans tab 11 to 17. Only NUMBERED_ID ("Wait a bit") takes a step 0 to MAX_STEP (the app shows 5,
 * 10, 20, 30, 60 seconds). A line is "id" or "id:step", plain decimals.
 */
export const PHRASE_IDS: readonly number[] = Object.freeze([1, 2, 3, 4, 5, 6, 7, 8, 11, 12, 13, 14, 15, 16, 17]);
export const NUMBERED_ID = 12;
export const MAX_STEP = 4;
/** Most lines a turn's "chat" key may hold, and the least ticks between two (3 s). */
export const MAX_CHAT_LINES = 8;
export const MIN_CHAT_GAP = 90;
export type ChatLine = { id: number; step?: number };

const LINE = /^(0|[1-9]\d{0,2})(?::(0|[1-9]\d?))?$/;
/** A line as sent ("id" or "id:step"), or null when it is not exactly one the table allows (a step belongs to NUMBERED_ID alone, and is required there). */
export function parseLine(text: unknown): ChatLine | null {
  if (typeof text !== "string") return null;
  const match = LINE.exec(text);
  if (!match) return null;
  const id = Number(match[1]);
  if (!PHRASE_IDS.includes(id)) return null;
  if (id !== NUMBERED_ID) return match[2] === undefined ? { id } : null;
  if (match[2] === undefined) return null;
  const step = Number(match[2]);
  return step <= MAX_STEP ? { id, step } : null;
}

/** The record header's "chat" value: entries "tick:id" or "tick:id:step" joined by ",". True when it is well formed for a turn of `duration` ticks. */
export function chatKeyValid(value: unknown, duration: number): boolean {
  if (typeof value !== "string" || value === "") return false;
  const entries = value.split(",");
  if (entries.length > MAX_CHAT_LINES) return false;
  let last = -Infinity;
  for (const entry of entries) {
    const cut = entry.indexOf(":");
    if (cut < 1) return false;
    const tickText = entry.slice(0, cut);
    if (!/^(0|[1-9]\d{0,5})$/.test(tickText) || parseLine(entry.slice(cut + 1)) === null) return false;
    const tick = Number(tickText);
    if (tick >= duration || tick - last < MIN_CHAT_GAP) return false;
    last = tick;
  }
  return true;
}
