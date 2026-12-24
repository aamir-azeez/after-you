import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { FISH_DAY_CAP, FISH_PRICES, REEL_TICKS, catchOf, fishWorth } from "../src/pollen/fishing";
import { partnerFacts, validTurnFacts, type TurnFacts } from "../src/pollen/turn-facts";
import { creditTurn, historyView, stageReceipts, type PollenReceipt } from "../src/pollen/wallet";
import { isoWeek } from "../src/pollen/week";
import { meterRows } from "./meter";

// What the Fishing rod pays (pollen/fishing.ts, FISH_POLLEN): the catch both sides work out, one kept turn's worth, and the credit:
// once per claim, up to the day's limit, for one more row. The room's side of it is in open-turns.test.ts. Synthetic ids only.
const OWNER = "F".repeat(22), PARTNER = "P".repeat(22), ROOM = "R".repeat(22), SECRET = { POLLEN_SECRET: "synthetic-pollen-secret-for-tests-only-0001" };
const DAY = 86_400_000, MONDAY = Date.UTC(2026, 11, 21, 9);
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
    expect([catchOf(start, "p0", 0), catchOf(start, "p1", 41), catchOf("f".repeat(64), "p0", 900)]).toEqual([6, 8, 5]);
    expect(FISH_PRICES).toHaveLength(10);
    expect([Math.min(...FISH_PRICES), Math.max(...FISH_PRICES)]).toEqual([1, 5]);
  });
  it("counts once reeled in, at the pace the rod allows, and only for the rod", () => {
    const at = (tick: number) => FISH_PRICES[catchOf(start, "p0", tick)];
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
    expect(paid.fish).toEqual({ earned: 4, left: FISH_DAY_CAP - 4 });
    expect(paid.earned).toBe(paid.turn!.total + 4);
    expect(await credit(storage, facts, MONDAY + 5000)).toEqual(paid);
    expect(stageReceipts(storage, ROOM, MONDAY)[facts.recording_hash]).toEqual(paid);
    // One history line, with the whole amount.
    expect(historyView(storage, MONDAY).entries).toMatchObject([{ kind: "turn", amount: paid.earned }]);
  }));
  it("stops at the day's limit and starts again the next UTC day; a late claim never opens an old day twice", () => inPlayer(async storage => {
    const sold = async (fish: number, at: number) => (await credit(storage, stage({ fish }, at))).fish;
    expect(await sold(10, MONDAY)).toEqual({ earned: 10, left: FISH_DAY_CAP - 10 });
    expect(await sold(10, MONDAY + 1000)).toEqual({ earned: FISH_DAY_CAP - 10, left: 0 });
    expect(await sold(3, MONDAY + 2000)).toEqual({ earned: 0, left: 0 });
    expect(await sold(3, MONDAY + DAY)).toEqual({ earned: 3, left: FISH_DAY_CAP - 3 });
    expect(await sold(FISH_DAY_CAP, MONDAY + 3000)).toEqual({ earned: FISH_DAY_CAP - 3, left: 0 });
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
