import { describe, expect, it } from "vitest";
import { historyPresent } from "../src/v2/storage-schema";
import { armReplayExpiry, clearReplayExpiry, replayExpiryDue } from "../src/v2/replay-expiry";
import { clearTurnTries, recordTries, turnTriesView } from "../src/v2/turn-tries";

// Room polls must not look the optional tables up in sqlite_master again on every read (v2/end-reactions.ts does the same).
const HASH = "a".repeat(64);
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

  it("replay_expiry is looked up once, and arming or clearing forgets the answer", () => {
    const { storage, probes } = fake();
    expect(replayExpiryDue(storage)).toBeNull();
    expect(replayExpiryDue(storage)).toBeNull();
    expect(probes()).toBe(1);
    armReplayExpiry(storage, 5);
    replayExpiryDue(storage);
    expect(probes()).toBe(2);
    clearReplayExpiry(storage);
    expect(replayExpiryDue(storage)).toBeNull();
    expect(probes()).toBe(3);
  });

  it("turn_tries is looked up once, and recording or clearing forgets the answer", () => {
    const { storage, probes } = fake();
    turnTriesView(storage); turnTriesView(storage);
    expect(probes()).toBe(1);
    recordTries(storage, "t1", HASH, 2);
    turnTriesView(storage);
    expect(probes()).toBe(2);
    clearTurnTries(storage);
    turnTriesView(storage);
    expect(probes()).toBe(3);
  });
});
