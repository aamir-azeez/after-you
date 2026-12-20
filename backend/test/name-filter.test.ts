import { describe, expect, it, vi } from "vitest";
import rules from "../src/name-filter-rules.json";
import anonymous from "../../game/content/anonymous_names.json";
import vectors from "./fixtures/name-filter-vectors.json";
import { MAX_INPUT, allowedWords, blockEntries, blockedName, foldName, nameFilterReady, readWordList, runPattern } from "../src/name-filter";
import { cleanDisplayName } from "../src/display-names";

// The words are secrets in production; these tests run on the made-up list in test/fixtures/name-filter-pieces.json
// (vitest.config.ts), so the vectors only hold for it. Set NAME_FILTER_PIECES_FILE to run the list checks on another list.
const entries = [...blockEntries("substrings"), ...blockEntries("words")];
const lookalikes = rules.folding.lookalikes as Record<string, string>;

/** Ways a player might write an entry. The game's suite makes the same ones. */
function disguises(entry: string): string[] {
  const letters = [...entry];
  const map = (table: Record<string, string>) => letters.map(c => table[c] ?? c).join("");
  // The first lookalike listed for each Latin letter.
  const look: Record<string, string> = {};
  for (const [from, to] of Object.entries(lookalikes)) if (to.length === 1 && !(to in look)) look[to] = from;
  const full = (c: string) => /[a-z]/.test(c) ? String.fromCodePoint(0xff41 + c.charCodeAt(0) - 97) : /[0-9]/.test(c) ? String.fromCodePoint(0xff10 + c.charCodeAt(0) - 48) : c;
  const bold = (c: string) => /[a-z]/.test(c) ? String.fromCodePoint(0x1d400 + c.charCodeAt(0) - 97) : /[0-9]/.test(c) ? String.fromCodePoint(0x1d7ce + c.charCodeAt(0) - 48) : c;
  // Swaps are read only in a run that holds a letter, so the first letter stays.
  const leet = letters[0] + map({ o: "0", i: "1", e: "3", a: "4", s: "5", t: "7", b: "8", g: "9" }).slice(1);
  return [
    entry,
    entry.toUpperCase(),
    entry[0].toUpperCase() + entry.slice(1),
    letters.join(" "),
    letters.join("."),
    letters.join("-"),
    letters.map(c => c + c).join(""),
    letters.map(c => "aeiouy".includes(c) ? c + "́" : c).join(""),
    leet,
    [...leet].join(" "),
    [...leet].join("."),
    // The alternate swaps are never read at the end of a run, so the last letter stays.
    map({ o: "0", l: "1", e: "3", a: "4", s: "$" }).slice(0, -1) + letters[letters.length - 1],
    map(look),
    letters.map(full).join(""),
    letters.map(bold).join(""),
    `Big ${entry}`,
    `${entry}_99`
  ];
}

describe("display name word filter", () => {
  it("keeps one tidy list: lowercase a to z or digits, no repeats, no entry inside another, only real exceptions", () => {
    expect(nameFilterReady()).toBe(true);
    expect(entries.length).toBeGreaterThan(0);
    expect(new Set(entries).size).toBe(entries.length);
    for (const entry of entries) expect(entry).toMatch(/^[a-z0-9]+$/);
    // A substring inside another entry makes that entry pointless.
    for (const part of blockEntries("substrings")) for (const entry of entries) if (entry !== part) expect(entry.includes(part), `${part} in ${entry}`).toBe(false);
    // An allowed word is one an entry would otherwise catch.
    const words = new RegExp(`^(?:${blockEntries("words").map(runPattern).join("|") || "(?!)"})$`);
    const inside = new RegExp(blockEntries("substrings").map(runPattern).join("|") || "(?!)");
    for (const word of allowedWords()) expect(words.test(word) || inside.test(word), word).toBe(true);
    // The swaps only read runs of letters, digits and these symbols.
    for (const key of [...Object.keys(rules.folding.swaps), ...Object.keys(rules.folding.alternate_swaps)]) expect(key, key).toMatch(/^[0-9@$!]$/);
    for (const ending of rules.span_endings) expect(ending, ending).toMatch(/^[a-z]+$/);
  });

  it("reads the list from the pieces in order, and reads none from a missing or damaged one", () => {
    const piece = (value: object) => JSON.stringify(value);
    const counts = { found: 0, read: 0 };
    expect(readWordList({ NAME_FILTER_1: piece({ substrings: ["ab"] }), NAME_FILTER_2: piece({ words: ["cd"], allowed_words: ["abc"] }) }, counts))
      .toEqual({ substrings: ["ab"], words: ["cd"], allowed_words: ["abc"] });
    expect(counts).toEqual({ found: 2, read: 2 });
    // The pieces stop at the first one missing.
    expect(readWordList({ NAME_FILTER_1: piece({ words: ["cd"] }), NAME_FILTER_3: piece({ words: ["ef"] }) })?.words).toEqual(["cd"]);
    expect(readWordList({})).toBeNull();
    expect(readWordList({ NAME_FILTER_1: piece({}) })).toBeNull();
    expect(readWordList({ NAME_FILTER_1: "{" }, counts)).toBeNull();
    expect(counts).toEqual({ found: 1, read: 0 });
    expect(readWordList({ NAME_FILTER_1: piece({ words: ["cd"] }), NAME_FILTER_2: "not json" })).toBeNull();
    expect(readWordList({ NAME_FILTER_1: piece({ words: ["Not Lowercase"] }) })).toBeNull();
    expect(readWordList({ NAME_FILTER_1: piece({ words: "cd" }) })).toBeNull();
  });

  it("matches runs of a letter that many times or more", () => {
    expect(runPattern("nigger")).toBe("n+i+g{2,}e+r+");
    expect(runPattern("kkk")).toBe("k{3,}");
    expect(runPattern("1488")).toBe("1+4+8{2,}");
  });

  it("refuses every entry, plain and disguised", () => {
    for (const entry of entries) for (const name of disguises(entry)) expect(blockedName(name), JSON.stringify(name)).toBe(true);
  });

  it("refuses the blocked names and passes the allowed ones", () => {
    for (const name of vectors.blocked) expect(blockedName(name), JSON.stringify(name)).toBe(true);
    for (const name of vectors.allowed) {
      expect(blockedName(name), name).toBe(false);
      expect(cleanDisplayName(name), name).toMatchObject({ ok: true });
    }
  });

  it("folds names", () => {
    for (const { input, plain } of vectors.folds) expect(foldName(input), JSON.stringify(input)).toBe(plain);
  });

  it("never fails on empty, long or odd input, and hidden characters never get a word through", () => {
    expect(blockedName("")).toBe(false);
    expect(blockedName("a".repeat(MAX_INPUT))).toBe(false);
    expect(blockedName("a".repeat(MAX_INPUT + 1))).toBe(true);
    expect(blockedName("́‏‮\ud800￿")).toBe(false);
    for (const hidden of ["​", "‌", "‍", "‎", "‏", "⁠", "‮", "﻿", "­", "́", "͏"]) {
      expect(blockedName(`bl${hidden}orf`), JSON.stringify(hidden)).toBe(true);
      expect(blockedName(`pl${hidden}im`), JSON.stringify(hidden)).toBe(true);
    }
  });

  it("passes every anonymous name", () => {
    for (const word of anonymous.words) {
      expect(blockedName(word), word).toBe(false);
      for (let n = 10; n < 100; n++) expect(blockedName(`${word} ${n}`), `${word} ${n}`).toBe(false);
    }
  });
});

describe("with no word list", () => {
  it("refuses new names with a retry code and serves none, logging counts only", async () => {
    const { env } = await import("cloudflare:workers");
    const saved = (env as unknown as Record<string, unknown>).NAME_FILTER_1;
    delete (env as unknown as Record<string, unknown>).NAME_FILTER_1;
    const logged: string[] = [];
    const spy = vi.spyOn(console, "error").mockImplementation((line: unknown) => { logged.push(String(line)); });
    try {
      vi.resetModules();
      const filter = await import("../src/name-filter");
      const names = await import("../src/display-names");
      const usernames = await import("../src/usernames");
      expect(filter.nameFilterReady()).toBe(false);
      expect(filter.blockedName("Kai")).toBe(true);
      expect(names.cleanDisplayName("Kai")).toEqual({ ok: false, code: "name_filter_unavailable" });
      expect(names.shownName("Kai")).toBeNull();
      expect(usernames.checkUsername({}, "p", "Maple.Leaf")).toMatchObject({ ok: false, status: 503, code: "name_filter_unavailable" });
      expect(logged.join("\n")).toContain("name_filter_unavailable");
      expect(logged.join("\n")).not.toContain("Kai");
    } finally {
      spy.mockRestore();
      (env as unknown as Record<string, unknown>).NAME_FILTER_1 = saved;
      vi.resetModules();
    }
  });
});
