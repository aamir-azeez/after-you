import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { FLAG_VARS } from "../src/flags";
import { duelWinXp, duelXpGain, noteClear, noteDuel, noteSolo, noteTurn, playerXp } from "../src/player-stats";
import { creditDuelWin, duelWinPercent, winPercent } from "../src/pollen/duel-pay";
import { RATES } from "../src/pollen/rates";
import { PLAYER_LEVEL_RULES, addXp, gateLevel, levelCost, levelOf, maxXp, xpForLevel } from "../src/pollen/player-level";
import { ABILITY_RULES, BACK_ITEM_RULES, spendAbility } from "../src/pollen/abilities";
import { unlockLevel } from "../src/pollen/level-unlocks";
import { FRUIT_PREFIX } from "../src/pollen/currency";
import { applyLedger, walletBalance } from "../src/pollen/wallet";
import { POLLEN_HEADER } from "../src/pollen/routes";
import type { Outcome } from "../src/protocol";
import { POLLEN_CLIENT, withConfig } from "./config";
import { meterRows } from "./meter";

// The player level (pollen/player-level.ts, PLAYER_LEVELS): the curve, XP in the stats row, the gates, the receipt and the flag.
// Synthetic ids only.
const SECRET = "synthetic-pollen-secret-for-tests-only-0001";
const NOW = Date.UTC(2026, 11, 13, 9), DAY = 86_400_000;
const T0 = Date.UTC(2026, 11, 6, 9);
let serial = 0;
const ROOM = (letter: string) => letter.repeat(22);
async function inPlayer<T>(work: (storage: DurableObjectStorage) => T): Promise<T> {
  return runInDurableObject(env.PLAYERS.getByName("level-" + ++serial), async (_, state) => work(state.storage));
}
const fund = (storage: DurableObjectStorage, pollen: number, fruits = 0) => applyLedger(storage, [
  ...(pollen ? [{ key: `bundle:GPA.level-p${++serial}`, kind: "bundle", amount: pollen, detail: { bundle: "pinch" } }] : []),
  ...(fruits ? [{ key: `${FRUIT_PREFIX}bundle:GPA.level-f${++serial}`, kind: "fruitbundle", amount: fruits, detail: { bundle: "crate" } }] : [])], T0);
const code = (outcome: Outcome<unknown>) => outcome.ok ? "ok" : outcome.code;
afterEach(async () => { await reset(); });

describe("the curve", () => {
  it("costs 60 + 15 n for level n to n+1 and totals what the board shows", () => {
    expect(levelCost(1)).toBe(75);
    expect(levelCost(29)).toBe(495);
    expect([3, 4, 6, 9, 10, 12, 30].map(level => xpForLevel(level))).toEqual([165, 270, 525, 1020, 1215, 1650, 8265]);
    expect(xpForLevel(1)).toBe(0);
    expect(maxXp()).toBe(8265);
  });
  it("finds the level of a total at every edge, and stops at 30", () => {
    for (let level = 1; level <= 30; level++) {
      expect(levelOf(xpForLevel(level))).toBe(level);
      if (level > 1) expect(levelOf(xpForLevel(level) - 1)).toBe(level - 1);
    }
    expect(levelOf(-5)).toBe(1);
    expect(levelOf(1_000_000)).toBe(30);
    expect(addXp(8260, 40)).toBe(8265);
    expect(addXp(8265, 40)).toBe(8265);
  });
  it("keeps the owner's gates and amounts in one frozen table", () => {
    expect(PLAYER_LEVEL_RULES.gates).toEqual({ sleep: 1, squirter: 2, swap: 3, ability_tier_2: 4, fishingrod: 5, lifesaver: 6, yoyo: 8, throw: 9, ability_tier_3: 10, world_space: 12 });
    expect(PLAYER_LEVEL_RULES.xp).toEqual({ new_stage: 40, replay: 10, first_of_day: 30, duel: 25, duel_win: 50 });
    expect(PLAYER_LEVEL_RULES.max_level).toBe(30);
    expect(Object.isFrozen(PLAYER_LEVEL_RULES) && Object.isFrozen(PLAYER_LEVEL_RULES.gates)).toBe(true);
    expect(gateLevel("nothing")).toBe(1);
    expect(FLAG_VARS.playerLevels).toBe("PLAYER_LEVELS");
    // Every ability has a gate.
    for (const id of Object.keys(BACK_ITEM_RULES.abilities)) expect(Object.hasOwn(PLAYER_LEVEL_RULES.gates, id), id).toBe(true);
  });
});

describe("XP in the stats row", () => {
  const HASH = (n: number) => String(n).padStart(2, "0").repeat(32);
  const close = (storage: DurableObjectStorage, room: string, n: number, level: string, stage: string, now: number, clear?: { level_id: string }, role = "b") =>
    noteTurn(storage, { room_id: ROOM(room), recording_hash: HASH(n), ticks: 10, level_id: level, stage_id: stage, role }, now, clear, true);
  it("pays +40 for a stage not finished before, +10 for a replayed one, and +30 once on the first of a UTC day", async () => {
    await inPlayer(storage => {
      expect(close(storage, "a", 1, "first-steps", "a-little-lift", NOW)).toEqual({ gain: 70, total: 70, level: 1, day_bonus: 30 });
      expect(close(storage, "a", 2, "first-steps", "a-place-to-grow", NOW + 3_600_000)).toEqual({ gain: 40, total: 110, level: 2 });
      // The same stage again, in another room: a replay.
      expect(close(storage, "b", 3, "first-steps", "a-little-lift", NOW + 7_200_000)).toEqual({ gain: 10, total: 120, level: 2 });
      // Another UTC day: the day bonus comes back once, also on a replay.
      expect(close(storage, "c", 4, "first-steps", "a-little-lift", NOW + DAY)).toEqual({ gain: 40, total: 160, level: 2, day_bonus: 30 });
      expect(close(storage, "c", 5, "first-steps", "a-place-to-grow", NOW + DAY + 1000)).toEqual({ gain: 10, total: 170, level: 3 });
      // The day rolls at UTC midnight, not after 24 hours.
      const midnight = Math.floor((NOW + DAY) / DAY) * DAY + DAY;
      expect(close(storage, "d", 6, "first-steps", "a-little-lift", midnight - 1)).toMatchObject({ gain: 10 });
      expect(close(storage, "d", 7, "first-steps", "a-little-lift", midnight)).toMatchObject({ gain: 40 });
    });
  });
  it("pays a Hard room's stage x1.5 on its own mask, so a stage done in a normal room still pays new in Hard", async () => {
    const hardClose = (storage: DurableObjectStorage, room: string, n: number, stage: string, now: number) =>
      noteTurn(storage, { room_id: ROOM(room), recording_hash: HASH(n), ticks: 10, level_id: "first-steps", stage_id: stage, role: "b", hard: true }, now, undefined, true);
    await inPlayer(storage => {
      expect(close(storage, "a", 1, "first-steps", "a-little-lift", NOW)).toEqual({ gain: 70, total: 70, level: 1, day_bonus: 30 });
      // The same stage in a Hard room: new again (+40, the day bonus was paid), times 1.5.
      expect(hardClose(storage, "b", 2, "a-little-lift", NOW + 1000)).toEqual({ gain: 60, total: 130, level: 2, hard: true });
      // A replay in Hard: +10 times 1.5, rounded half up.
      expect(hardClose(storage, "c", 3, "a-little-lift", NOW + 2000)).toEqual({ gain: 15, total: 145, level: 2, hard: true });
      // The day bonus is multiplied too: a replay on a new day pays (10 + 30) x 1.5.
      expect(hardClose(storage, "d", 4, "a-little-lift", NOW + DAY)).toEqual({ gain: 60, total: 205, level: 3, hard: true, day_bonus: 45 });
      // Normal play is unchanged.
      expect(close(storage, "e", 5, "first-steps", "a-little-lift", NOW + DAY + 1000)).toEqual({ gain: 10, total: 215, level: 3 });
    });
  });
  it("pays nothing for a turn that does not close its stage, and nothing twice for a retried one", async () => {
    await inPlayer(storage => {
      expect(close(storage, "a", 1, "first-steps", "a-little-lift", NOW, undefined, "a")).toBeNull();
      expect(close(storage, "a", 2, "first-steps", "a-little-lift", NOW)).toMatchObject({ gain: 70 });
      expect(close(storage, "a", 2, "first-steps", "a-little-lift", NOW)).toEqual({ gain: 0, total: 70, level: 1 });
      expect(playerXp(storage).xp).toBe(70);
    });
  });
  it("pays the stages a chapter clear reaches that the player did not close, once, and nothing on a replayed chapter", async () => {
    await inPlayer(storage => {
      // The Falls has four stages: the finishing turn closes the last, the clear brings in the other three.
      expect(close(storage, "a", 1, "the-falls", "the-last-stones", NOW, { level_id: "the-falls" })).toEqual({ gain: 40 + 30 + 120, total: 190, level: 3, day_bonus: 30 });
      expect(close(storage, "a", 1, "the-falls", "the-last-stones", NOW, { level_id: "the-falls" })).toEqual({ gain: 0, total: 190, level: 3 });
      // The partner's own claim for the same room adds nothing.
      expect(noteClear(storage, { room_id: ROOM("a"), level_id: "the-falls" }, NOW, true)).toEqual({ gain: 0, total: 190, level: 3 });
      // Another room of the same chapter: every stage is known, so the clear is worth nothing more.
      expect(noteClear(storage, { room_id: ROOM("b"), level_id: "the-falls" }, NOW + 1000, true)).toEqual({ gain: 0, total: 190, level: 3 });
    });
    await inPlayer(storage => {
      // A partner who closed no stage gets all four at the clear, with the day bonus.
      expect(noteClear(storage, { room_id: ROOM("a"), level_id: "the-falls" }, NOW, true)).toEqual({ gain: 190, total: 190, level: 3, day_bonus: 30 });
    });
  });
  it("pays a solo clear for every stage of its level, new then replayed, and counts a retry once", async () => {
    await inPlayer(storage => {
      expect(noteSolo(storage, { level_id: "first-steps", ticks: 900 }, NOW, true)).toEqual({ gain: 110, total: 110, level: 2, day_bonus: 30 });
      expect(noteSolo(storage, { level_id: "first-steps", ticks: 900 }, NOW, true)).toEqual({ gain: 0, total: 110, level: 2 });
      expect(noteSolo(storage, { level_id: "first-steps", ticks: 901 }, NOW, true)).toEqual({ gain: 20, total: 130, level: 2 });
      // Six stages in the Lighthouse, and a level the server does not know counts as one stage.
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse" }, NOW, true)).toMatchObject({ gain: 240 });
      expect(noteSolo(storage, { level_id: "unlisted-level" }, NOW, true)).toMatchObject({ gain: 40 });
      expect(playerXp(storage).xp).toBe(130 + 240 + 40);
    });
  });
  it("counts a stage played together and then solo as one stage", async () => {
    await inPlayer(storage => {
      close(storage, "a", 1, "first-steps", "a-little-lift", NOW);
      expect(noteSolo(storage, { level_id: "first-steps" }, NOW, true)).toMatchObject({ gain: 10 + 40 });
    });
  });
  it("pays +25 for a duel played, once, with no day bonus, whatever the result", async () => {
    await inPlayer(storage => {
      noteDuel(storage, { duel_id: "duel-a", won: false }, NOW, true);
      noteDuel(storage, { duel_id: "duel-a", won: false }, NOW, true);
      expect(playerXp(storage).xp).toBe(25);
      // A win noted later for the same duel adds no XP.
      noteDuel(storage, { duel_id: "duel-a", won: true }, NOW, true);
      expect(playerXp(storage).xp).toBe(25);
      noteDuel(storage, { duel_id: "duel-b", won: true }, NOW, true);
      expect(playerXp(storage).xp).toBe(50);
      // The day bonus is still waiting for the first stage.
      expect(close(storage, "z", 1, "first-steps", "a-little-lift", NOW)).toMatchObject({ gain: 70, total: 120 });
    });
  });
  it("pays a duel room's stage once for each member, host or guest, like a friend room's", async () => {
    const stage = (storage: DurableObjectStorage, n: number, role: string, now: number, stageId = "a-little-lift") =>
      noteTurn(storage, { room_id: ROOM("q"), recording_hash: HASH(n), ticks: 10, level_id: "first-steps", stage_id: stageId, role, stage: true }, now, undefined, true);
    await inPlayer(storage => {
      // Stage pay gives each member one credit with its role set by host or guest: a host's "a" pays too.
      expect(stage(storage, 1, "a", NOW)).toEqual({ gain: 70, total: 70, level: 1, day_bonus: 30 });
      // The same credit retried (same recording) pays nothing more; the next stage pays its +40.
      expect(stage(storage, 1, "a", NOW + 1000)).toMatchObject({ gain: 0, total: 70 });
      expect(stage(storage, 2, "b", NOW + 2000, "a-place-to-grow")).toEqual({ gain: 40, total: 110, level: 2 });
    });
  });
  it("pays +50 more to the winner of a duel on time, nothing more to the loser, and tapers a repeat win over the same pair", async () => {
    const MONDAY = Date.UTC(2026, 11, 14, 9);
    await inPlayer(storage => {
      const win = (id: string, opponent: string, at: number) => {
        const line = creditDuelWin(storage, { duel_id: id, opponent, decided_ms: at }, at, () => true, RATES, { taper: true });
        if (!line.ok) throw new Error("win");
        noteDuel(storage, { duel_id: id, won: true }, at, true, winPercent(line.value.amount));
      };
      noteDuel(storage, { duel_id: "lost", won: false }, MONDAY, true);
      expect(playerXp(storage).xp).toBe(25);
      win("w1", "pair-a", MONDAY + 1);
      expect(playerXp(storage).xp).toBe(25 + 25 + 50);
      win("w2", "pair-a", MONDAY + 2);
      expect(playerXp(storage).xp).toBe(100 + 25 + 25);
      win("w3", "pair-a", MONDAY + 3);
      expect(playerXp(storage).xp).toBe(150 + 25 + 13);
      // A retried win pays nothing again, and the duel read (no share) adds only the played XP, once.
      win("w3", "pair-a", MONDAY + 3);
      noteDuel(storage, { duel_id: "w4", won: true }, MONDAY + 4, true);
      noteDuel(storage, { duel_id: "w4", won: true }, MONDAY + 4, true);
      expect(playerXp(storage).xp).toBe(188 + 25);
      // What the result page shows: played plus the share, from the win line.
      expect([duelWinPercent(storage, "w1"), duelWinPercent(storage, "w2"), duelWinPercent(storage, "w3"), duelWinPercent(storage, "lost")]).toEqual([100, 50, 25, 0]);
      expect([100, 50, 25, 0].map(duelXpGain)).toEqual([75, 50, 38, 25]);
      expect([100, 50, 25, 0].map(duelWinXp)).toEqual([50, 25, 13, 0]);
    });
  });
  it("stops at level 30", async () => {
    await inPlayer(storage => {
      noteSolo(storage, { level_id: "unlisted-level" }, NOW, true);
      const row = JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      storage.sql.exec("UPDATE player_stats SET data=?", JSON.stringify({ ...row, xp: 8260 }));
      expect(close(storage, "z", 1, "first-steps", "a-little-lift", NOW + 5 * DAY)).toEqual({ gain: 5, total: 8265, level: 30, day_bonus: 5 });
      expect(close(storage, "y", 2, "first-steps", "a-place-to-grow", NOW + 5 * DAY)).toEqual({ gain: 0, total: 8265, level: 30 });
      noteDuel(storage, { duel_id: "d1", won: true }, NOW, true);
      expect(playerXp(storage)).toEqual({ xp: 8265, level: 30 });
    });
  });
  it("is unchanged with the flag off: no XP, no receipt, and a row from before reads as no XP", async () => {
    await inPlayer(storage => {
      expect(noteClear(storage, { room_id: ROOM("a"), level_id: "first-steps" }, NOW)).toBeNull();
      expect(noteSolo(storage, { level_id: "rolling-home" }, NOW)).toBeNull();
      expect(noteTurn(storage, { room_id: ROOM("b"), recording_hash: HASH(1), ticks: 5, level_id: "first-steps", stage_id: "a-little-lift", role: "b" }, NOW)).toBeNull();
      noteDuel(storage, { duel_id: "d", won: false }, NOW);
      expect(playerXp(storage)).toEqual({ xp: 0, level: 1 });
      const row = JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      expect(row).toMatchObject({ xp: 0, xp_day: 0, stages: {}, games: 1, solo_games: 1, duels: 1 });
      // A row written before xp existed has ten keys and still reads.
      const { xp: _a, xp_day: _b, stages: _c, ...old } = row;
      storage.sql.exec("UPDATE player_stats SET data=?", JSON.stringify(old));
      expect(playerXp(storage)).toEqual({ xp: 0, level: 1 });
      expect(noteSolo(storage, { level_id: "the-falls" }, NOW, true)).toMatchObject({ gain: 4 * 40 + 30 });
      // A level played alone only pays its stages the same way.
      expect(noteSolo(storage, { level_id: "pip-school" }, NOW, true)).toMatchObject({ gain: 4 * 40 });
    });
  });
});

describe("the gates", () => {
  const buy = (storage: DurableObjectStorage, id: string, level: number, playerLevel?: number, xp = 1000) => {
    const step = ABILITY_RULES.steps[ABILITY_RULES.abilities[id]][level - 1];
    return spendAbility(storage, id, level, xp, step.price, T0, true, ABILITY_RULES, playerLevel);
  };
  it("refuse an ability below its level, and its tiers, and pass at the level", async () => {
    await inPlayer(storage => {
      fund(storage, 500_000, 2000);
      expect(code(buy(storage, "sleep", 1, 1))).toBe("ok");
      expect(code(buy(storage, "swap", 1, 2))).toBe("level_required");
      expect(code(buy(storage, "swap", 1, 3))).toBe("ok");
      expect(code(buy(storage, "lifesaver", 1, 5))).toBe("level_required");
      expect(code(buy(storage, "lifesaver", 1, 6))).toBe("ok");
      expect(code(buy(storage, "throw", 1, 8))).toBe("level_required");
      expect(code(buy(storage, "throw", 1, 9))).toBe("ok");
      // Tier 2 needs level 4 and tier 3 needs level 10, whichever ability.
      expect(code(buy(storage, "sleep", 2, 3))).toBe("level_required");
      expect(code(buy(storage, "sleep", 2, 4))).toBe("ok");
      expect(code(buy(storage, "sleep", 3, 9))).toBe("level_required");
      expect(code(buy(storage, "sleep", 3, 10))).toBe("ok");
    });
  });
  it("leave a spend alone when no level is given (flag off, or a tester)", async () => {
    await inPlayer(storage => {
      fund(storage, 500_000, 2000);
      expect(code(buy(storage, "throw", 1))).toBe("ok");
      expect(code(buy(storage, "throw", 2))).toBe("ok");
      expect(code(buy(storage, "throw", 3))).toBe("ok");
    });
  });
  it("gate a level of the Space volume with world_space, and nothing today", async () => {
    await inPlayer(storage => {
      fund(storage, 0, 100);
      // No Space chapter is listed, so a priced level is open at any level.
      expect(code(unlockLevel(storage, "fog-marsh", 3, T0, false, undefined, 1))).toBe("ok");
      expect(code(unlockLevel(storage, "stars", 5, T0, false, { stars: 5 }, 11, ["stars"]))).toBe("level_required");
      expect(code(unlockLevel(storage, "stars", 5, T0, false, { stars: 5 }, 12, ["stars"]))).toBe("ok");
    });
  });
});

describe("through the Worker", () => {
  const plain = (base: Env): Record<string, unknown> => { const { CONFIG: _, ...rest } = base as unknown as Record<string, unknown>; return rest; };
  type Account = { player_id: string; device_token: string };
  const BASE = { POLLEN_SECRET: SECRET, features: ["POLLEN_EARN", "POLLEN_WARDROBE", "POLLEN_SHOP", "FRUITS", "ABILITIES_ENABLED", "PLAYER_STATS"] };
  const ON = { ...BASE, features: [...BASE.features, "PLAYER_LEVELS"] };
  let address = 0;
  const shared = env as unknown as Record<string, unknown>;
  afterEach(() => { delete shared.CONFIG; });
  beforeEach(() => { shared.POLLEN_SECRET = SECRET; });
  /** The Players read their own env, which in this runtime is the shared test env, so each call sets its CONFIG there too. */
  async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, unknown> = ON): Promise<Response> {
    shared.CONFIG = withConfig({ features: vars.features as string[], ...(vars.revenuecat ? { revenuecat: vars.revenuecat as Record<string, unknown> } : {}) }).CONFIG;
    return worker.fetch(new Request("https://levels.test" + path, { method,
      headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.98." + (++address % 250), [POLLEN_HEADER]: "1", ...POLLEN_CLIENT,
        ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body) }), withConfig(Object.assign(plain(env), vars)) as unknown as Env);
  }
  async function create(): Promise<Account> { const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201); return made.json<Account>(); }
  const player = (account: Account) => env.PLAYERS.getByName(account.player_id);
  const inAccount = <T>(account: Account, work: (storage: DurableObjectStorage) => T) => runInDurableObject(player(account), async (_, state) => work(state.storage));
  const spendBody = (id: string, expected_cost: number) => ({ schema_version: 1, idempotency_key: crypto.randomUUID(), kind: "ability", id, expected_cost, xp: 1000 });
  const errorOf = async (response: Response) => [response.status, (await response.json<{ error: { code: string } }>()).error.code];
  const claim = (account: Account, ticks: number, vars: Record<string, unknown> = ON) => call("/v1/pollen/clear-claims", "POST", account, { schema_version: 1, claims: [{ level_id: "first-steps", ticks }] }, vars);
  type Read = { abilities?: { rules: unknown; levels: Record<string, number>; player_level?: { rules: unknown; xp: number; level: number } } };

  it("ship the rules and the player's XP on the wallet read only while PLAYER_LEVELS is on", async () => {
    const account = await create();
    const on = await (await call("/v1/pollen", "GET", account)).json<Read>();
    expect(on.abilities!.player_level).toEqual({ rules: JSON.parse(JSON.stringify(PLAYER_LEVEL_RULES)), xp: 0, level: 1 });
    expect(await (await call("/v1/pollen", "GET", account, undefined, BASE)).json<Read>()).toMatchObject({ abilities: { rules: JSON.parse(JSON.stringify(ABILITY_RULES)), levels: {} } });
    expect((await (await call("/v1/pollen", "GET", account, undefined, BASE)).json<Read>()).abilities).not.toHaveProperty("player_level");
    // It needs the stats row its XP lives in.
    const noStats = { ...ON, features: ON.features.filter(name => name !== "PLAYER_STATS") };
    expect((await (await call("/v1/pollen", "GET", account, undefined, noStats)).json<Read>()).abilities).not.toHaveProperty("player_level");
  });
  it("put xp on a solo clear receipt, once, and raise the level that the gates read", async () => {
    const account = await create();
    type Result = { results: { status: string; receipt?: { xp?: { gain: number; total: number; level: number } } }[] };
    const first = await (await claim(account, 100)).json<Result>();
    expect(first.results[0].receipt?.xp).toEqual({ gain: 110, total: 110, level: 2, day_bonus: 30 });
    const retry = await (await claim(account, 100)).json<Result>();
    expect(retry.results[0].receipt?.xp).toEqual({ gain: 0, total: 110, level: 2 });
    const read = await (await call("/v1/pollen", "GET", account)).json<Read>();
    expect(read.abilities!.player_level).toMatchObject({ xp: 110, level: 2 });
    const off = await (await claim(account, 200, BASE)).json<Result>();
    expect(off.results[0].receipt).not.toHaveProperty("xp");
  });
  it("refuse an ability below its level behind the flag, and charge nothing", async () => {
    const account = await create();
    await inAccount(account, storage => { fund(storage, 20_000, 500); });
    expect(await errorOf(await call("/v1/pollen/spend", "POST", account, spendBody("swap:1", 100)))).toEqual([409, "level_required"]);
    expect(await errorOf(await call("/v1/pollen/spend", "POST", account, spendBody("sleep:2", 10_000)))).toEqual([409, "ability_step_locked"]);
    const ok = await call("/v1/pollen/spend", "POST", account, spendBody("sleep:1", 5000));
    expect(ok.status).toBe(200);
    expect(await errorOf(await call("/v1/pollen/spend", "POST", account, spendBody("sleep:2", 10_000)))).toEqual([409, "level_required"]);
    expect(await inAccount(account, storage => walletBalance(storage, Date.now()))).toBe(15_000);
    // Flag off: today's behaviour, the same buy goes through.
    expect((await call("/v1/pollen/spend", "POST", account, spendBody("swap:1", 100), BASE)).status).toBe(200);
  });
  it("never block a tester", async () => {
    const tester = await create(), other = await create();
    await inAccount(tester, storage => { fund(storage, 20_000, 500); });
    const withTester = { ...ON, revenuecat: { project_id: "projSynthetic1", play_entitlement_lookup_id: "entlSyntheticPlay", play_product_id: "prodSyntheticLifetime",
      play_subscription_product_ids: ["prodSyntheticMonthly"], tester_ids: [tester.player_id] } };
    await inAccount(other, storage => { fund(storage, 20_000, 500); });
    // The same level 1 player: the tester buys Throw (level 9), the other player is refused.
    expect((await call("/v1/pollen/spend", "POST", tester, spendBody("throw:1", 200), withTester)).status).toBe(200);
    expect(await errorOf(await call("/v1/pollen/spend", "POST", other, spendBody("throw:1", 200), withTester))).toEqual([409, "level_required"]);
    // The wallet read tells the phone, so it locks nothing for a tester and everything below level for the other player.
    type Part = { abilities?: { player_level?: { gates_waived?: boolean } } };
    expect((await (await call("/v1/pollen", "GET", tester, undefined, withTester)).json<Part>()).abilities?.player_level?.gates_waived).toBe(true);
    expect((await (await call("/v1/pollen", "GET", other, undefined, withTester)).json<Part>()).abilities?.player_level).not.toHaveProperty("gates_waived");
  });
  it("adds no row and no request to a credited call: the XP rides the one stats write", async () => {
    const account = await create();
    // The first credit makes the tables, so each mode runs once before it is measured.
    await claim(account, 1, BASE); await claim(account, 2, ON);
    const stubs = { player: player(account) };
    const measure = async (vars: Record<string, unknown>, ticks: number) => (await meterRows(stubs, () => claim(account, ticks, vars))).rows.player;
    const off = await measure(BASE, 11), on = await measure(ON, 12);
    console.log("player level rows per solo claim", JSON.stringify({ off, on, extra_written: on.written - off.written, extra_read: on.read - off.read }));
    expect(on.written - off.written).toBe(0);
    // And straight on the Player, for a clear and a duel.
    const direct = async (xpOn: boolean, room: string) => (await meterRows(stubs, () => runInDurableObject(player(account), async (_, state) => { noteClear(state.storage, { room_id: ROOM(room), level_id: "relay-isles" }, NOW, xpOn); }))).rows.player.written;
    const directOn = await direct(true, "m"), directOff = await direct(false, "n");
    console.log("direct noteClear rows", JSON.stringify({ off: directOff, on: directOn }));
    expect(directOn - directOff).toBe(0);
  });
});
