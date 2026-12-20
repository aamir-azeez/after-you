import { env } from "cloudflare:workers";
import rules from "./name-filter-rules.json";

/**
 * The word filter for display names, nicknames and usernames. The rules (fold tables, span endings) are
 * name-filter-rules.json; the words are not in Git (the repo is public). They load from Worker secrets
 * NAME_FILTER_1, NAME_FILTER_2, ... (each under the 5 KiB secret limit), read in order until one is missing,
 * each a JSON object { substrings?, words?, allowed_words? } of string arrays. The phone keeps only the cheap
 * form checks; the word check is here (tools\name-filter-upload.ps1 sets the secrets from signing\).
 *
 * - The fold: compatibility decomposition, marks and format characters removed, a space put
 *   where a lowercase letter meets a capital ("BigName"), lowercase, then lookalike letters
 *   made Latin.
 * - Three readings: the fold, the fold with digit and symbol swaps ("sh1t"), and the fold with
 *   the alternate swaps ("1" read as "l"). Swaps apply only to a run of letters, digits and
 *   swap symbols that holds a letter ("Room 455" keeps its number), and the alternate swaps
 *   never apply at the end of that run ("Ana1" is not read with an "l").
 * - Parts: the reading split at anything that is not a letter or digit, with runs of single
 *   characters ("n a z i", "n.a.z.i") joined into one part.
 * - `substrings` match anywhere inside one part, or a run of whole parts ("pu ssy") that is the
 *   entry plus at most one of `span_endings` ("pu ssies"), so a match never starts inside a
 *   neighbouring word ("Rabbit Chaser") or runs on into one ("Who Reads").
 * - `words` match one whole word (letters only) or the whole name's letters run together.
 * - `allowed_words` are real words a part may be although an entry would catch it.
 * - A run of one letter in an entry matches that many or more ("fuuuck"), never fewer, so
 *   "nigger" never matches "Niger".
 * - Cost: the secrets are read, and the patterns built, compiled and warmed, once when the module loads
 *   (startup has a larger CPU allowance than a request), so a request never pays a compile; a check is a few
 *   linear passes over a name of at most MAX_INPUT code points, and part runs are at most MAX_SPAN parts long.
 *   Every entry pattern is a chain of runs of different characters, so matching cannot backtrack badly.
 * - No list, no answer: when the secrets are missing or malformed nameFilterReady() is false. A new name is then
 *   refused with a retry code (cleanDisplayName, checkUsername), a stored name is not served, and one line with
 *   counts (never a name) is logged.
 */
type Kind = "substrings" | "words";
type Piece = { substrings?: string[]; words?: string[]; allowed_words?: string[] };
type WordList = { substrings: string[]; words: string[]; allowed_words: string[] };
type Compiled = { list: WordList; inside: RegExp; whole: RegExp; wordWhole: RegExp; allowed: Set<string> };
/** Longer input is refused unread. Names are 18 code points and nicknames 32. */
export const MAX_INPUT = 256;
/** The most parts one substring match may span. */
export const MAX_SPAN = 8;
/** The most secrets read: NAME_FILTER_1 to NAME_FILTER_8. */
export const MAX_PIECES = 8;

const FOLDING = rules.folding;
const SWAPS: Record<string, string> = FOLDING.swaps;
const ALTERNATE: Record<string, string> = { ...SWAPS, ...FOLDING.alternate_swaps };
const LOOKALIKES: Record<string, string> = FOLDING.lookalikes;
/** A run the swaps read: letters, digits and the swap symbols (every swap key is a digit or one of these). */
const SWAP_RUN = /[\p{L}\p{N}@$!]+/gu;

/** The pieces' lists joined, or null when there is none or one does not parse. `counts` is how many pieces were found and read. */
export function readWordList(source: Record<string, unknown>, counts?: { found: number; read: number }): WordList | null {
  const list: WordList = { substrings: [], words: [], allowed_words: [] };
  let found = 0, read = 0;
  for (let i = 1; i <= MAX_PIECES; i++) {
    const raw = source[`NAME_FILTER_${i}`];
    if (typeof raw !== "string") break;
    found++;
    try {
      const piece = JSON.parse(raw) as Piece;
      for (const key of ["substrings", "words", "allowed_words"] as const) {
        const entries = piece[key] ?? [];
        if (!Array.isArray(entries) || !entries.every(entry => typeof entry === "string" && /^[a-z0-9]+$/.test(entry))) return null;
        list[key].push(...entries);
      }
      read++;
    } catch { break; }
  }
  if (counts) { counts.found = found; counts.read = read; }
  return found > 0 && found === read && list.substrings.length + list.words.length > 0 ? list : null;
}

/** An entry as a pattern: each run of one character matches that many copies or more. Entries are a to z and digits only. */
export function runPattern(entry: string): string {
  return entry.replace(/(.)\1*/g, run => run.length === 1 ? `${run[0]}+` : `${run[0]}{${run.length},}`);
}

function compile(list: WordList): Compiled {
  const alternation = (entries: string[]): string => entries.length === 0 ? "(?!)" : entries.map(runPattern).join("|");
  const compiled: Compiled = {
    list,
    inside: new RegExp(alternation(list.substrings), "u"),
    whole: new RegExp(`^(?:${alternation(list.substrings)})(?:${rules.span_endings.join("|")})?$`, "u"),
    wordWhole: new RegExp(`^(?:${alternation(list.words)})$`, "u"),
    allowed: new Set(list.allowed_words)
  };
  // V8 compiles a pattern on its first use and again when it tiers up, which for these long
  // alternations costs more than a request's CPU allowance. Startup has its own, larger one.
  for (let pass = 0; pass < 2; pass++) for (const pattern of [compiled.inside, compiled.whole, compiled.wordWhole]) pattern.test("lantern");
  return compiled;
}

function load(): Compiled | null {
  const counts = { found: 0, read: 0 };
  try {
    const list = readWordList(env as unknown as Record<string, unknown>, counts);
    if (list !== null) return compile(list);
  } catch { /* logged below */ }
  console.error(JSON.stringify({ event: "name_filter_unavailable", pieces_found: counts.found, pieces_read: counts.read }));
  return null;
}

const FILTER = load();
let refusedUnavailable = 0;

/** Whether the word list loaded. False means every new name is refused with a retry code. */
export const nameFilterReady = (): boolean => FILTER !== null;

/** Counts a name refused because the list is not loaded (a count in the log, never the name). */
export function noteFilterUnavailable(): void {
  refusedUnavailable++;
  console.error(JSON.stringify({ event: "name_filter_unavailable_refusal", refused: refusedUnavailable }));
}

/** Every entry of one kind. */
export const blockEntries = (kind: Kind): string[] => FILTER?.list[kind] ?? [];
/** The allowed words. */
export const allowedWords = (): string[] => FILTER?.list.allowed_words ?? [];

const mapped = (text: string, table: Record<string, string>): string => [...text].map(point => table[point] ?? point).join("");

/** The plain fold, before any digit or symbol swap. */
export function foldName(name: string): string {
  const bare = name.normalize("NFKD").replace(/[\p{M}\p{Cf}]/gu, "").replace(/(\p{Ll})(\p{Lu})/gu, "$1 $2").toLowerCase();
  return mapped(bare, LOOKALIKES);
}

/**
 * A reading with swaps. Runs of one character in a row ("N 1 G", "5.H.1.T") count as one run, as
 * parts do. A run is swapped only when it holds a letter, and the alternate swaps never apply at its end.
 */
function swapped(folded: string, table: Record<string, string>): string {
  const runs = [...folded.matchAll(SWAP_RUN)];
  const mappedRuns: string[] = [];
  for (let i = 0; i < runs.length;) {
    let j = i + 1;
    if ([...runs[i][0]].length === 1) while (j < runs.length && [...runs[j][0]].length === 1) j++;
    const group = runs.slice(i, j).map(run => run[0]);
    const points = [...group.join("")];
    let end = points.length;
    while (end > 0 && Object.hasOwn(FOLDING.alternate_swaps, points[end - 1])) end--;
    const letter = /\p{L}/u.test(group.join(""));
    let at = 0;
    for (const run of group) {
      const length = [...run].length;
      mappedRuns.push(letter ? points.slice(at, at + length).map((point, k) => (at + k < end ? table : SWAPS)[point] ?? point).join("") : run);
      at += length;
    }
    i = j;
  }
  let out = "", from = 0;
  runs.forEach((run, i) => { out += folded.slice(from, run.index) + mappedRuns[i]; from = run.index + run[0].length; });
  return out + folded.slice(from);
}

/** The text split at `split`, with runs of single characters joined into one part. */
function parts(folded: string, split: RegExp): string[] {
  const out: string[] = [];
  let run = "";
  for (const part of folded.split(split)) {
    if (part.length === 0) continue;
    if ([...part].length === 1) { run += part; continue; }
    if (run.length > 0) { out.push(run); run = ""; }
    out.push(part);
  }
  if (run.length > 0) out.push(run);
  return out;
}

const wordHit = (filter: Compiled, word: string): boolean => filter.wordWhole.test(word) && !filter.allowed.has(word);

function readingBlocked(filter: Compiled, folded: string): boolean {
  const words = parts(folded, /[^\p{L}]+/u);
  if (words.some(word => wordHit(filter, word)) || wordHit(filter, words.join(""))) return true;
  const pieces = parts(folded, /[^\p{L}\p{N}]+/u);
  for (let i = 0; i < pieces.length; i++) {
    if (!filter.allowed.has(pieces[i]) && filter.inside.test(pieces[i])) return true;
    let span = pieces[i];
    for (let j = i + 1; j < pieces.length && j - i < MAX_SPAN; j++) {
      span += pieces[j];
      if (filter.whole.test(span)) return true;
    }
  }
  return false;
}

/** Answers kept for the names seen most recently in this isolate; a friends list asks for the same names again. */
const answers = new Map<string, boolean>();
const MAX_ANSWERS = 512;

/** Whether the list refuses a name; every name while the list is not loaded. A reading the same as one already checked (no digits or symbols) is not checked again. */
export function blockedName(name: string): boolean {
  if (FILTER === null || [...name].length > MAX_INPUT) return true;
  const known = answers.get(name);
  if (known !== undefined) return known;
  const plain = foldName(name);
  const answer = [...new Set([plain, swapped(plain, SWAPS), swapped(plain, ALTERNATE)])].some(reading => readingBlocked(FILTER, reading));
  if (answers.size >= MAX_ANSWERS) answers.clear();
  answers.set(name, answer);
  return answer;
}
