import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { FISH_PAY, REEL_TICKS, catchOf, fishWorth, soloFish, stageFish } from "../src/pollen/fishing";
import { partnerFacts, validTurnFacts, type TurnFacts } from "../src/pollen/turn-facts";
import { creditSoloFish, creditTurn, historyView, stageReceipts, type PollenReceipt } from "../src/pollen/wallet";
import { isoWeek } from "../src/pollen/week";
import { meterRows } from "./meter";

// What the Fishing rod pays (pollen/fishing.ts, FISH_POLLEN): the catch both sides work out, one kept turn's worth, and the credit:
// once per claim, up to the game's and the day's limit, for one more row. The room's side of it is in open-turns.test.ts, the solo claim's in solo-repeat-xp.test.ts. Synthetic ids only.
const OWNER = "F".repeat(22), PARTNER = "P".repeat(22), ROOM = "R".repeat(22), SECRET = { POLLEN_SECRET: "synthetic-pollen-secret-for-tests-only-0001" };
const DAY = 86_400_000, MONDAY = Date.UTC(2026, 11, 21, 9), TODAY = Math.floor(MONDAY / DAY);
let serial = 0;
const hash = () => (++serial).toString(16).padStart(64, "0");
function stage(extra: Partial<TurnFacts> = {}, at = MONDAY): TurnFacts {
  return { schema_version: 1, room_id: ROOM, recording_hash: hash(), turn_id: "t0-0-b", player_id: OWNER, accepted_at: at, week: isoWeek(at),
    level_id: "first-steps", stage_id: "first-path", role: "a", ticks: 900, tries: null, premium: false, hard: false, host: true, together: true,
    complete: false, subscriber: false, partner_subscriber: false, boost_percent: 0, stage: true, partner_id: PARTNER, ...extra };
}
const inPlayer = <T>(work: (storage: DurableObjectStorage) => Promise<T>) => runInDurableObject(env.PLAYERS.getByName("fish-" + (++serial)), async (_, state) => work(state.storage));
async function credit(storage: DurableObjectStorage, facts: TurnFacts, now = facts.accepted_at): Promise<PollenReceipt> {
  const done = await creditTurn(storage, SECRET, OWNER, facts, now, () => true);
  if (!done.ok) throw new Error(done.code);
  return done.value;
}
afterEach(async () => { await reset(); });

describe("a catch", () => {
  const start = "0a1b2c" + "0".repeat(58);
  const turn = (uses: string, extra: Record<string, unknown> = {}, level = 3) => ({ checkpoint_hash: start, player_slot: "p0", duration_ticks: 5000, ability: { code: 7, level, uses }, ...extra }) as never;
  it("is the game's own sum (game/tests/test_ability_back_items.gd has the same numbers) and sells for 1 to 5", () => {
    expect([catchOf(start, "p0", 0), catchOf(start, "p1", 41), catchOf("f".repeat(64), "p0", 900)]).toEqual([4, 0, 3]);
    expect(FISH_PAY).toEqual({ prices: [1, 1, 2, 2, 3, 3, 4, 5], stage: 20, game: 50, day: 200 });
  });
  it("counts once reeled in, at the pace the rod allows, and only for the rod", () => {
    const at = (tick: number) => FISH_PAY.prices[catchOf(start, "p0", tick)];
    expect(fishWorth(turn("0,900,2000"))).toBe(at(0) + at(900) + at(2000));
    expect(fishWorth(turn("0,899,900"))).toBe(at(0) + at(900));
    expect(fishWorth(turn("0,900", {}, 1))).toBe(at(0));
    // The catch lands on the turn's last tick (the game's own boundary is in test_ability_back_items.gd _rod); a tick later never does.
    expect(fishWorth(turn(String(5000 - REEL_TICKS)))).toBe(at(5000 - REEL_TICKS));
    expect(fishWorth(turn(String(5000 - REEL_TICKS + 1)))).toBe(0);
    expect(fishWorth(turn("0:50:90"))).toBe(0);
    expect(fishWorth(turn("", {}))).toBe(0);
    expect(fishWorth(turn("0", { ability: { code: 1, level: 1, uses: "0" } }))).toBe(0);
    expect(fishWorth(turn("0", { ability: undefined }))).toBe(0);
  });
  it("stops at the stage's limit over all of its turns", () => {
    const busy = turn(Array.from({ length: 15 }, (_, index) => index * 900).join(","), { duration_ticks: 18_000 });
    expect(fishWorth(busy)).toBeGreaterThan(FISH_PAY.stage);
    expect(stageFish([turn("0"), busy])).toBe(FISH_PAY.stage);
    expect(stageFish([turn("0"), turn("900")])).toBe(fishWorth(turn("0")) + fishWorth(turn("900")));
  });
  it("reads a solo claim's stages by the same sums, and nothing that is not one", () => {
    const game = "0123456789abcdef", busy = Array.from({ length: 15 }, (_, index) => index * 900).join(",");
    expect(soloFish({ game, stages: ["0a1b2c:p0:3:0,900,2000/0a1b2c:p1:3:41"] })).toEqual({ game, worth: fishWorth(turn("0,900,2000")) + fishWorth(turn("41", { player_slot: "p1" })) });
    // Thirty catches in thirty seconds sell one; a stage stops at its limit.
    expect(soloFish({ game, stages: ["0a1b2c:p0:3:" + Array.from({ length: 30 }, (_, index) => index * 30).join(",")] })?.worth).toBe(fishWorth(turn("0")));
    expect(soloFish({ game, stages: ["0a1b2c:p0:3:" + busy, "0a1b2c:p1:1:41"] })?.worth).toBe(FISH_PAY.stage + fishWorth(turn("41", { player_slot: "p1" })));
    const ok = ["0a1b2c:p0:3:0"];
    for (const bad of [null, "x", { game }, { game: "0123", stages: ok }, { game, stages: [] }, { game, stages: ok, more: 1 }, { game, stages: [5] }, { game, stages: Array(17).fill(ok[0]) },
      ...["", "0a1b2c:p2:3:0", "0a1b2c:p0:4:0", "0A1B2C:p0:3:0", "0a1b2c:p0:3:", "0a1b2c:p0:3:0/", "0a1b2c:p0:3:0:5", "0a1b2c:p0:3:" + Array(41).fill(0).join(","), ok[0] + "/" + Array(60).fill(ok[0]).join("/")].map(stage => ({ game, stages: [stage] }))]) expect(soloFish(bad), JSON.stringify(bad)).toBeNull();
  });
});

describe("the facts", () => {
  it("carry each member's catches, swapped for the partner, and nothing else new", () => {
    const facts = stage({ fish: 4, partner_fish: 2 });
    expect(validTurnFacts(facts)).toBe(true);
    expect(partnerFacts(facts)).toMatchObject({ player_id: PARTNER, fish: 2, partner_fish: 4 });
    expect(partnerFacts(stage({ fish: 4 }))).toMatchObject({ partner_fish: 4 });
    expect(partnerFacts(stage({ fish: 4 }))).not.toHaveProperty("fish");
    expect(validTurnFacts(partnerFacts(stage({ fish: 4 })))).toBe(true);
    for (const bad of [{ fish: 0 }, { fish: 1.5 }, { fish: "3" as never }, { partner_fish: -1 }, { fish: 10_001 }]) expect(validTurnFacts(stage(bad)), JSON.stringify(bad)).toBe(false);
  });
});

describe("the credit", () => {
  it("adds the catches to the stage's receipt once, however often the claim comes back", () => inPlayer(async storage => {
    const facts = stage({ fish: 4 }), paid = await credit(storage, facts);
    expect(paid.fish).toEqual({ earned: 4, left: FISH_PAY.day - 4, game: 4, day: TODAY });
    expect(paid.earned).toBe(paid.turn!.total + 4);
    expect(await credit(storage, facts, MONDAY + 5000)).toEqual(paid);
    expect(stageReceipts(storage, ROOM, MONDAY)[facts.recording_hash]).toEqual(paid);
    // One history line, with the whole amount.
    expect(historyView(storage, MONDAY).entries).toMatchObject([{ kind: "turn", amount: paid.earned }]);
  }));
  it("stops at the day's limit and starts again the next UTC day; a late claim never opens an old day twice", () => inPlayer(async storage => {
    // Each in a room of its own, so only the day counts.
    const sold = async (fish: number, at: number) => (await credit(storage, stage({ fish, room_id: String(++serial).padStart(22, "R") }, at))).fish;
    for (let game = 1; game < 4; game++) expect(await sold(50, MONDAY)).toEqual({ earned: 50, left: FISH_PAY.day - 50 * game, game: 50, day: TODAY });
    expect(await sold(45, MONDAY + 1000)).toEqual({ earned: 45, left: 5, game: 45, day: TODAY });
    expect(await sold(20, MONDAY + 1000)).toEqual({ earned: 5, left: 0, game: 5, day: TODAY });
    expect(await sold(3, MONDAY + 2000)).toEqual({ earned: 0, left: 0, game: 0, day: TODAY });
    expect(await sold(3, MONDAY + DAY)).toEqual({ earned: 3, left: FISH_PAY.day - 3, game: 3, day: TODAY + 1 });
    expect(await sold(3, MONDAY + 3000)).toEqual({ earned: 3, left: FISH_PAY.day - 6, game: 3, day: TODAY + 1 });
  }));
  it("stops at the game's limit, room by room", () => inPlayer(async storage => {
    const sold = async (fish: number, room_id = ROOM) => (await credit(storage, stage({ fish, room_id }))).fish;
    expect(await sold(20)).toEqual({ earned: 20, left: 180, game: 20, day: TODAY });
    expect(await sold(20)).toEqual({ earned: 20, left: 160, game: 40, day: TODAY });
    expect(await sold(20)).toEqual({ earned: 10, left: 150, game: 50, day: TODAY });
    expect(await sold(20)).toEqual({ earned: 0, left: 150, game: 50, day: TODAY });
    expect(await sold(20, "S".repeat(22))).toEqual({ earned: 20, left: 130, game: 20, day: TODAY });
  }));
  it("sells a solo run once: the same finish answers again, a redo of the run adds only what is new", () => inPlayer(async storage => {
    const LINE = { level_id: "first-steps", repeat: 0 };
    const run = (worth: number, finish: string, game = "a".repeat(16)) => { const done = creditSoloFish(storage, { game, worth }, finish.repeat(16), LINE, MONDAY, () => true); if (!done.ok) throw new Error(done.code); return done.value; };
    expect(run(12, "1")).toEqual({ fish: { earned: 12, left: 188, game: 12, day: TODAY }, balance: 12 });
    expect(run(12, "1")).toEqual({ fish: { earned: 12, left: 188, game: 12, day: TODAY }, balance: 12 });
    expect(run(15, "2")).toEqual({ fish: { earned: 3, left: 185, game: 15, day: TODAY }, balance: 15 });
    expect(run(4, "3")).toEqual({ fish: { earned: 0, left: 185, game: 15, day: TODAY }, balance: 15 });
    expect(run(90, "4")).toEqual({ fish: { earned: 35, left: 150, game: 50, day: TODAY }, balance: 50 });
    expect(run(20, "5", "b".repeat(16)).fish).toEqual({ earned: 20, left: 130, game: 20, day: TODAY });
    // One line a run, holding what it has sold in all.
    expect(historyView(storage, MONDAY).entries.map(entry => [entry.kind, entry.amount, entry.level_id])).toEqual([["solo", 50, "first-steps"], ["solo", 20, "first-steps"]]);
    expect(creditSoloFish(storage, { game: "c".repeat(16), worth: 5 }, "6".repeat(16), LINE, MONDAY, () => false)).toMatchObject({ ok: false });
  }));
  it("answers each finish of a solo run as it first did, however late, a row an older server wrote included", () => inPlayer(async storage => {
    const game = "d".repeat(16), LINE = { level_id: "first-steps", repeat: 0 };
    const run = (worth: number, finish: string, at = MONDAY) => { const done = creditSoloFish(storage, { game, worth }, finish.repeat(16), LINE, at, () => true); if (!done.ok) throw new Error(done.code); return done.value.fish; };
    // The day is used up, so both finishes are answered nothing; neither sells on the next day.
    storage.sql.exec("CREATE TABLE IF NOT EXISTS pollen_claims (claim_key TEXT PRIMARY KEY, kind TEXT NOT NULL, amount INTEGER NOT NULL, created_at INTEGER NOT NULL, data TEXT NOT NULL) WITHOUT ROWID");
    storage.sql.exec("INSERT INTO pollen_claims VALUES ('fishday','fishday',0,?,?)", MONDAY, JSON.stringify({ day: TODAY, paid: FISH_PAY.day }));
    const a = run(12, "1"), b = run(14, "2");
    expect([a.earned, b.earned]).toEqual([0, 0]);
    expect(run(12, "1", MONDAY + DAY)).toEqual(a);
    expect(run(14, "2", MONDAY + DAY)).toEqual(b);
    // The older shape kept the last finish only.
    const old = { earned: 3, left: 100, game: 3, day: TODAY };
    storage.sql.exec("UPDATE pollen_claims SET data=? WHERE claim_key=?", JSON.stringify({ finish: "9".repeat(16), fish: old, detail: { level_id: "first-steps" } }), "solo:" + game);
    expect(run(12, "9", MONDAY + DAY)).toEqual(old);
    run(15, "3", MONDAY + DAY);
    expect(run(12, "9", MONDAY + DAY)).toEqual(old);
  }));
  it("costs one more row written than the same stage without a catch", async () => {
    const stub = env.PLAYERS.getByName("fish-" + (++serial));
    const rows = async (extra: Partial<TurnFacts>) => (await meterRows({ player: stub }, () => runInDurableObject(stub, async (_, state) => { await credit(state.storage, stage({ stage_id: "stage-" + ++serial, ...extra })); }))).rows.player.written;
    await rows({});
    const plain = await rows({});
    expect(await rows({ fish: 2 })).toBe(plain + 1);
    expect(await rows({})).toBe(plain);
  });
});
