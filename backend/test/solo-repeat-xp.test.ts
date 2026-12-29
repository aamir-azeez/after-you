import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { FLAG_VARS } from "../src/flags";
import { noteSolo, playerXp, validStats } from "../src/player-stats";
import { FISH_PAY, catchOf } from "../src/pollen/fishing";
import { SOLO_REPEAT_POLLEN_CAP, SOLO_REPEAT_XP_CAP } from "../src/pollen/player-level";
import { POLLEN_HEADER } from "../src/pollen/routes";
import { RATES } from "../src/pollen/rates";
import { applyLedger } from "../src/pollen/wallet";
import { POLLEN_CLIENT, withConfig } from "./config";

// Solo repeat XP (SOLO_REPEAT_XP, POLLEN-RULES.md "Solo repeat XP"): a solo finish of a chapter already cleared pays a quarter, up to a daily cap.
// First Steps has 2 stages (a first clear pays 80 + 30 the first time of the day), the Lighthouse 6. Synthetic ids only.
const SECRET = "synthetic-pollen-secret-for-tests-only-0001";
const NOW = Date.UTC(2026, 11, 15, 9), DAY = 86_400_000;
let serial = 0;
const finish = (n: number) => n.toString(16).padStart(16, "0");
async function inPlayer<T>(work: (storage: DurableObjectStorage) => T): Promise<T> {
  return runInDurableObject(env.PLAYERS.getByName("repeat-" + ++serial), async (_, state) => work(state.storage));
}
afterEach(async () => { await reset(); });

describe("repeat solo XP in the stats row", () => {
  it("pays a first clear in full, then a quarter for a repeat with the repeat note", async () => {
    await inPlayer(storage => {
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(1) }, NOW, true, true)).toEqual({ gain: 110, total: 110, level: 2, day_bonus: 30 });
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(2) }, NOW, true, true)).toEqual({ gain: 20, total: 130, level: 2, note: "repeat", pollen: 20 });
    });
  });
  it("names the first-of-the-day bonus on the first XP of a UTC day, not on the second, and never on a repeat", async () => {
    await inPlayer(storage => {
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(1) }, NOW, true, true)).toMatchObject({ gain: 110, day_bonus: 30 });
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(2) }, NOW + 1000, true, true)?.day_bonus).toBeUndefined();
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(3) }, NOW + 2000, true, true)?.day_bonus).toBeUndefined();
      // The next UTC day the bonus comes back, on a new stage's pay.
      expect(noteSolo(storage, { level_id: "the-falls", finish: finish(4) }, NOW + DAY, true, true)?.day_bonus).toBe(30);
    });
  });
  it("pays one finish once, whatever the retries", async () => {
    await inPlayer(storage => {
      noteSolo(storage, { level_id: "first-steps", finish: finish(1) }, NOW, true, true);
      noteSolo(storage, { level_id: "first-steps", finish: finish(2) }, NOW, true, true);
      for (let tries = 0; tries < 3; tries++) {
        expect(noteSolo(storage, { level_id: "first-steps", finish: finish(1) }, NOW, true, true)).toEqual({ gain: 0, total: 130, level: 2 });
        expect(noteSolo(storage, { level_id: "first-steps", finish: finish(2) }, NOW + 1000, true, true)).toEqual({ gain: 0, total: 130, level: 2 });
      }
      expect(playerXp(storage).xp).toBe(130);
    });
  });
  it("stops repeats at the daily cap with the cap note, never limits a new level, and starts again the next UTC day", async () => {
    await inPlayer(storage => {
      noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(1) }, NOW, true, true);
      const base = playerXp(storage).xp;
      // Six stages pay 60 XP a repeat: two whole repeats, then the cap cuts the third (160 - 120 = 40). Their Pollen (60 wanted) is cut to the day's 30 at once, then none: XP paid in full, so the note stays "repeat".
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(2) }, NOW, true, true)).toMatchObject({ gain: 60, note: "repeat", pollen: 30 });
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(3) }, NOW, true, true)).toMatchObject({ gain: 60, note: "repeat", pollen: 0 });
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(4) }, NOW, true, true)).toMatchObject({ gain: 40, note: "cap" });
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(5) }, NOW, true, true)).toMatchObject({ gain: 0, note: "cap", total: base + SOLO_REPEAT_XP_CAP });
      // A level never cleared pays in full with no note, cap reached or not, and takes nothing from the cap.
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(6) }, NOW, true, true)).toEqual({ gain: 80, total: base + SOLO_REPEAT_XP_CAP + 80, level: expect.any(Number) });
      const row = JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      expect(row).toMatchObject({ rep_xp: SOLO_REPEAT_XP_CAP, rep_day: Math.floor(NOW / DAY) });
      expect(validStats(row)).toBe(true);
      // The next UTC day the cap is fresh.
      expect(noteSolo(storage, { level_id: "sleeping-lighthouse", finish: finish(7) }, NOW + DAY, true, true)).toMatchObject({ gain: 60, note: "repeat", pollen: 30 });
    });
  });
  it("pays 10 Pollen a repeated stage up to 30 a UTC day, cuts the one that crosses the cap, and starts again the next day", async () => {
    await inPlayer(storage => {
      noteSolo(storage, { level_id: "first-steps", finish: finish(1) }, NOW, true, true);
      const day = Math.floor(NOW / DAY);
      const row = () => JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      // Two stages pay 20 Pollen a repeat: a whole one, then the cap cuts the second (30 - 20 = 10), then none. XP is never cut here, so each note stays "repeat".
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(2) }, NOW, true, true)).toMatchObject({ gain: 20, note: "repeat", pollen: 20 });
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(3) }, NOW, true, true)).toMatchObject({ gain: 20, note: "repeat", pollen: 10 });
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(4) }, NOW, true, true)).toMatchObject({ gain: 20, note: "repeat", pollen: 0 });
      expect(row()).toMatchObject({ rep_day: day, rep_pollen: SOLO_REPEAT_POLLEN_CAP });
      expect(validStats(row())).toBe(true);
      // A retried finish pays nothing more, whatever came after it.
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(2) }, NOW + 5000, true, true)).toEqual({ gain: 0, total: expect.any(Number), level: expect.any(Number) });
      // The next UTC day starts a fresh 30; the first clear paid no repeat Pollen.
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(5) }, NOW + DAY, true, true)).toMatchObject({ gain: 20, note: "repeat", pollen: 20 });
      expect(row()).toMatchObject({ rep_day: day + 1, rep_pollen: 20 });
      // A first clear and a repeat made with the switch off pay no Pollen.
      expect(noteSolo(storage, { level_id: "the-falls", finish: finish(6) }, NOW + DAY, true, true)?.pollen).toBeUndefined();
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(7) }, NOW + DAY, true, false)?.pollen).toBeUndefined();
    });
  });
  it("adds no game, play or ticks for a repeat (the tally counts those) and pays no day bonus", async () => {
    await inPlayer(storage => {
      noteSolo(storage, { level_id: "first-steps", finish: finish(1), ticks: 500 }, NOW, true, true);
      const before = JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      const next = noteSolo(storage, { level_id: "first-steps", finish: finish(2), ticks: 500 }, NOW + DAY, true, true);
      expect(next).toMatchObject({ gain: 20, note: "repeat" });
      const after = JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      expect([after.solo_games, after.time_ticks, after.plays, after.xp_day]).toEqual([before.solo_games, before.time_ticks, before.plays, before.xp_day]);
    });
  });
  it("pays a repeat nothing while the switch is off, and a claim without a finish id no replay XP once it is on", async () => {
    await inPlayer(storage => {
      noteSolo(storage, { level_id: "first-steps", finish: finish(1) }, NOW, true, false);
      expect(noteSolo(storage, { level_id: "first-steps", finish: finish(2) }, NOW, true, false)).toEqual({ gain: 0, total: 110, level: 2 });
      expect(noteSolo(storage, { level_id: "first-steps", ticks: 7 }, NOW, true, true)).toEqual({ gain: 0, total: 110, level: 2 });
      // Today's behaviour while it is off.
      expect(noteSolo(storage, { level_id: "first-steps", ticks: 8 }, NOW, true, false)).toMatchObject({ gain: 20 });
    });
  });
  it("refuses a finish id that is not 16 hex characters", async () => {
    await inPlayer(storage => {
      expect(noteSolo(storage, { level_id: "first-steps", finish: "nope" }, NOW, true, true)).toBeNull();
      expect(playerXp(storage).xp).toBe(0);
    });
  });
});

describe("repeat solo XP through the Worker", () => {
  type Account = { player_id: string; device_token: string };
  const BASE = ["POLLEN_EARN", "PLAYER_STATS", "PLAYER_LEVELS"];
  let address = 0;
  const shared = env as unknown as Record<string, unknown>;
  const plain = (base: Env): Record<string, unknown> => { const { CONFIG: _, ...rest } = base as unknown as Record<string, unknown>; return rest; };
  beforeEach(() => { shared.POLLEN_SECRET = SECRET; });
  afterEach(() => { delete shared.CONFIG; });
  async function call(path: string, method: string, account?: Account, body?: unknown, features: string[] = [...BASE, "SOLO_REPEAT_XP"]): Promise<Response> {
    shared.CONFIG = withConfig({ features }).CONFIG;
    return worker.fetch(new Request("https://repeat.test" + path, { method,
      headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.99." + (++address % 250), [POLLEN_HEADER]: "1", ...POLLEN_CLIENT,
        ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body) }), withConfig(Object.assign(plain(env), { POLLEN_SECRET: SECRET, features, TESTER_CODE_LIMITER: { limit: async () => ({ success: true }) } })) as unknown as Env);
  }
  type Result = { results: { status: string; finish?: string; receipt?: { earned: number; balance: number; xp?: { gain: number; total: number; note?: string } } }[] };
  /** The history's lines for what solo runs paid beyond their first clears, newest first. */
  const lines = async (account: Account) => (await (await call("/v1/pollen/history", "GET", account)).json<{ entries: { kind: string; amount: number; level_id?: string }[] }>())
    .entries.filter(entry => entry.kind === "solo").map(entry => [entry.amount, entry.level_id]);
  const claim = async (account: Account, id: string | undefined, features?: string[]) =>
    (await (await call("/v1/pollen/clear-claims", "POST", account, { schema_version: 1, claims: [{ level_id: "first-steps", ...(id ? { finish: id } : {}) }] }, features)).json<Result>()).results[0];

  it("pays the first clear in full, a repeat a quarter with 10 Pollen a stage, echoes the finish id and pays a replayed finish once", async () => {
    const made = await call("/v1/identity", "POST", undefined, {}, BASE);
    const account = await made.json<Account>();
    const first = await claim(account, finish(1));
    expect(first).toMatchObject({ status: "credited", finish: finish(1), receipt: { xp: { gain: 110 } } });
    expect(first.receipt!.earned).toBeGreaterThan(0);
    const repeat = await claim(account, finish(2));
    expect(repeat).toMatchObject({ status: "credited", finish: finish(2), receipt: { earned: 20, xp: { gain: 20, total: 130, note: "repeat" } } });
    expect(repeat.receipt!.balance).toBe(first.receipt!.balance + 20);
    // The wallet read holds it once, however many times the same finish is sent again.
    const retried = await claim(account, finish(2));
    expect(retried.receipt!.xp).toMatchObject({ gain: 0, total: 130 });
    expect(retried.receipt!.earned).toBe(0);
    expect((await (await call("/v1/pollen", "GET", account)).json<{ balance: number }>()).balance).toBe(repeat.receipt!.balance);
    // Off, the same repeat pays nothing.
    expect((await claim(account, finish(3), BASE)).receipt!.xp).toMatchObject({ gain: 0, total: 130 });
    // The day's 30 Pollen: the next repeat takes the last 10, the one after pays none; XP paid in full both times, so the note is "repeat" (Repeat clear).
    expect((await claim(account, finish(8))).receipt).toMatchObject({ earned: 10, xp: { gain: 20, note: "repeat" } });
    expect((await claim(account, finish(9))).receipt).toMatchObject({ earned: 0, balance: repeat.receipt!.balance + 10, xp: { gain: 20, note: "repeat" } });
    // Each repeat that paid has its one line in the history; one past the day's cap has none.
    expect(await lines(account)).toEqual([[10, "first-steps"], [20, "first-steps"]]);
    // A finish id must be 16 hex characters.
    const bad = await call("/v1/pollen/clear-claims", "POST", account, { schema_version: 1, claims: [{ level_id: "first-steps", finish: "x" }] });
    expect(bad.status).toBe(400);
    expect(FLAG_VARS.soloRepeatXp).toBe("SOLO_REPEAT_XP");
  });
  it("pays a Pip School clear the first clear's XP and Pollen, once, and lists it with the other first clears", async () => {
    const account = await (await call("/v1/identity", "POST", undefined, {}, BASE)).json<Account>();
    const pip = async (id: string) => (await (await call("/v1/pollen/clear-claims", "POST", account, { schema_version: 1, claims: [{ level_id: "pip-school", finish: id }] })).json<Result>()).results[0];
    // Four stages of 40 and the day's first 30; the Pollen is First Steps' first clear.
    expect(await pip(finish(1))).toMatchObject({ status: "credited", receipt: { earned: RATES.tiers.short.first_clear, xp: { gain: 190 } } });
    expect(await pip(finish(1))).toMatchObject({ status: "credited", receipt: { earned: 0, xp: { gain: 0 } } });
    const history = await (await call("/v1/pollen/history", "GET", account)).json<{ first_clears: { level_id: string; price: number; paid?: number }[] }>();
    expect(history.first_clears).toContainEqual({ level_id: "pip-school", price: 1200, paid: 1200 });
  });
  it("sells the run's catches with the same claim, once a finish, and only while FISH_POLLEN is on", async () => {
    const account = await (await call("/v1/identity", "POST", undefined, {}, BASE)).json<Account>();
    const ON = [...BASE, "SOLO_REPEAT_XP", "POLLEN_WARDROBE", "POLLEN_SHOP", "ABILITIES_ENABLED", "BACK_ITEMS", "STAGE_POLLEN", "FISH_POLLEN"];
    const price = FISH_PAY.prices[catchOf("0a1b2c", "p0", 41)], fish = { game: "f".repeat(16), stages: ["0a1b2c:p0:3:41,60"] };
    const sell = async (id: string, features = ON, sent: unknown = fish) => call("/v1/pollen/clear-claims", "POST", account, { schema_version: 1, claims: [{ level_id: "first-steps", finish: id, fish: sent }] }, features);
    const result = async (answer: Promise<Response>) => (await (await answer).json<Result>()).results[0].receipt! as Result["results"][0]["receipt"] & { fish?: unknown };
    // Off, the finish still counts and the catches are left out.
    const off = await result(sell(finish(1), ON.slice(0, -1)));
    expect(off).not.toHaveProperty("fish");
    // Without the rod nothing is sold, whatever the claim says.
    const rodless = await (await call("/v1/identity", "POST", undefined, {}, BASE)).json<Account>();
    const refused = (await (await call("/v1/pollen/clear-claims", "POST", rodless, { schema_version: 1, claims: [{ level_id: "first-steps", finish: finish(7), fish }] }, ON)).json<Result>()).results[0];
    expect(refused.status).toBe("credited");
    expect(refused.receipt).not.toHaveProperty("fish");
    await runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => { applyLedger(state.storage, [{ key: "ability:fishingrod:1", kind: "ability", amount: 0, detail: {} }], Date.now()); });
    const paid = await result(sell(finish(2)));
    expect(paid).toMatchObject({ earned: 20 + price, balance: off!.balance + 20 + price, fish: { earned: price, left: FISH_PAY.day - price, game: price } });
    expect(await result(sell(finish(2)))).toMatchObject({ earned: price, balance: paid!.balance, fish: { earned: price } });
    expect((await (await call("/v1/pollen", "GET", account)).json<{ balance: number }>()).balance).toBe(paid!.balance);
    // The repeat's Pollen and the catches share one line, which the retry left alone.
    expect(await lines(account)).toEqual([[20 + price, "first-steps"]]);
    expect((await sell(finish(3), ON, { ...fish, stages: ["nope"] })).status).toBe(400);
  });
  it("tells the phone it may send finish ids only while the switch, stats and levels are all on", async () => {
    const account = await (await call("/v1/identity", "POST", undefined, {}, BASE)).json<Account>();
    expect(await (await call("/v2/capabilities", "GET", account)).json()).toMatchObject({ pollen_solo_repeat_version: 1 });
    expect(await (await call("/v2/capabilities", "GET", account, undefined, BASE)).json()).not.toHaveProperty("pollen_solo_repeat_version");
    expect(await (await call("/v2/capabilities", "GET", account, undefined, ["POLLEN_EARN", "PLAYER_STATS", "SOLO_REPEAT_XP"])).json()).not.toHaveProperty("pollen_solo_repeat_version");
  });
});
