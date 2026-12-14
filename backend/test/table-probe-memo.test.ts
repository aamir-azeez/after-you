import { describe, expect, it } from "vitest";
import { historyPresent } from "../src/v2/storage-schema";

// Room polls must not look the optional tables up in sqlite_master again on every read (v2/end-reactions.ts does the same).
function fake(): { storage: DurableObjectStorage; probes: () => number } {
  const tables = new Set<string>();
  let probes = 0;
  const exec = (sql: string, ...args: unknown[]) => {
    if (sql.includes("sqlite_master")) { probes++; const name = sql.includes("history_attempts") ? "history_attempts" : String(args[0]); return { toArray: () => tables.has(name) ? [{ name }] : [] }; }
    const created = /CREATE TABLE IF NOT EXISTS (\w+)/.exec(sql); if (created) tables.add(created[1]);
    const dropped = /DROP TABLE IF EXISTS (\w+)/.exec(sql); if (dropped) tables.delete(dropped[1]);
    return { toArray: () => [], [Symbol.iterator]: () => [][Symbol.iterator]() };
  };
  return { storage: { sql: { exec } } as unknown as DurableObjectStorage, probes: () => probes };
}

describe("optional table probes", () => {
  it("history_attempts is looked up once after it is found, and a miss is asked again", () => {
    const { storage, probes } = fake();
    expect(historyPresent(storage)).toBe(false);
    expect(historyPresent(storage)).toBe(false);
    expect(probes()).toBe(2);
    storage.sql.exec("CREATE TABLE IF NOT EXISTS history_attempts (x)");
    expect(historyPresent(storage)).toBe(true);
    expect(historyPresent(storage)).toBe(true);
    expect(probes()).toBe(3);
  });
});
