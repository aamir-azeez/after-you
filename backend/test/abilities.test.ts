import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { FLAG_VARS } from "../src/flags";
import { FRUIT_PREFIX, purse } from "../src/pollen/currency";
import { ABILITY_RULES, BACK_ITEM_RULES, FREE_LEVELS, MAX_XP, abilityRules, abilityLevels, abilitiesView, spendAbility, stepOf } from "../src/pollen/abilities";
import { applyLedger, ledgerLine, walletBalance } from "../src/pollen/wallet";
import { setBack, spend, wornBack } from "../src/pollen/wardrobe";
import { fruitHistory } from "../src/pollen/fruit-ops";
import { POLLEN_HEADER } from "../src/pollen/routes";
import type { Outcome } from "../src/protocol";
import { POLLEN_CLIENT, withConfig } from "./config";
import { meterRows } from "./meter";

// Buying and upgrading abilities (pollen/abilities.ts, the owner's design of 2026-12-06): the rules table, the kept step
// lines, refusals, retries under one key and another, the flag, and the rows a read and a buy cost. Synthetic ids only.
const SECRET = "synthetic-pollen-secret-for-tests-only-0001";
const T0 = Date.UTC(2026, 11, 6, 9);
let serial = 0;
const value = <T>(outcome: Outcome<T>): T => { if (!outcome.ok) throw new Error(outcome.code); return outcome.value; };
const fund = (storage: DurableObjectStorage, pollen: number, fruits = 0) => applyLedger(storage, [
  ...(pollen ? [{ key: `bundle:GPA.ability-p${++serial}`, kind: "bundle", amount: pollen, detail: { bundle: "pinch" } }] : []),
  ...(fruits ? [{ key: `${FRUIT_PREFIX}bundle:GPA.ability-f${++serial}`, kind: "fruitbundle", amount: fruits, detail: { bundle: "crate" } }] : [])], T0);
async function inPlayer<T>(work: (storage: DurableObjectStorage) => T): Promise<T> {
  return runInDurableObject(env.PLAYERS.getByName("ability-" + ++serial), async (_, state) => work(state.storage));
}
afterEach(async () => { await reset(); });

describe("the ability rules", () => {
  it("price every ability's three steps, the last always in Fruits, and agree with the catalog ids", () => {
    expect(Object.keys(ABILITY_RULES.abilities)).toEqual(["sleep", "swap", "throw", "lifesaver"]);
    expect(Object.values(ABILITY_RULES.abilities)).toEqual(["common", "epic", "special", "epic"]);
    for (const id of Object.keys(ABILITY_RULES.abilities)) {
      const steps = [1, 2, 3].map(level => stepOf(ABILITY_RULES, id, level)!);
      expect(steps.every(step => Number.isSafeInteger(step.price) && step.price > 0)).toBe(true);
      expect(steps[2].currency).toBe("fruits");
      expect(steps[1].currency).toBe("pollen");
      expect(stepOf(ABILITY_RULES, id, 4)).toBeNull();
    }
    // Sleep is bought with Pollen, the others with Fruits.
    expect(stepOf(ABILITY_RULES, "sleep", 1)!.currency).toBe("pollen");
    for (const id of ["swap", "throw", "lifesaver"]) expect(stepOf(ABILITY_RULES, id, 1)!.currency).toBe("fruits");
    expect(ABILITY_RULES.xp).toEqual({ "2": 20, "3": 60 });
    expect(FLAG_VARS.abilities).toBe("ABILITIES_ENABLED");
  });
  it("hold the second set back until BACK_ITEMS: the same steps by rarity, and no way to buy one while it is off", async () => {
    expect(abilityRules(false)).toBe(ABILITY_RULES);
    const { abilities, ...rest } = abilityRules(true), { abilities: _first, ...before } = ABILITY_RULES; void _first;
    expect(rest).toEqual(before);
    expect(abilities).toEqual({ ...ABILITY_RULES.abilities, squirter: "common", fishingrod: "common", yoyo: "epic" });
    for (const id of ["squirter", "fishingrod"]) expect([1, 2, 3].map(level => stepOf(BACK_ITEM_RULES, id, level))).toEqual([{ currency: "pollen", price: 5000 }, { currency: "pollen", price: 10000 }, { currency: "fruits", price: 50 }]);
    expect([1, 2, 3].map(level => stepOf(BACK_ITEM_RULES, "yoyo", level))).toEqual([1, 2, 3].map(level => stepOf(ABILITY_RULES, "lifesaver", level)));
    await inPlayer(storage => {
      fund(storage, 20_000);
      expect(spendAbility(storage, "squirter", 1, 0, 5000, T0, true)).toMatchObject({ status: 404, code: "unknown_item" });
      expect(spendAbility(storage, "squirter", 1, 0, 5000, T0, true, BACK_ITEM_RULES, 1)).toMatchObject({ status: 409, code: "level_required" });
      expect(value(spendAbility(storage, "squirter", 1, 0, 5000, T0, true, BACK_ITEM_RULES, 2))).toEqual({ cost: 5000, currency: "pollen", balance: 15_000 });
    });
  });
});

describe("buying and upgrading", () => {
  it("charges each step once in its currency into one kept line, in order, and refuses what it must", async () => {
    await inPlayer(storage => {
      const buy = (id: string, level: number, xp: number, expected: number, fruits = true) => spendAbility(storage, id, level, xp, expected, T0, fruits);
      // Sleep level 1 is free: buying it charges nothing, and level 2 is the next step.
      expect(buy("sleep", 1, 0, 5000)).toMatchObject({ status: 409, code: "already_owned" });
      expect(buy("sleep", 2, 20, 10_000)).toMatchObject({ status: 402, code: "pollen_short" });
      fund(storage, 20_000, 60);
      expect(buy("nothing", 1, 0, 5000)).toMatchObject({ status: 404, code: "unknown_item" });
      expect(buy("sleep", 4, 0, 5000)).toMatchObject({ status: 404, code: "unknown_item" });
      expect(buy("sleep", 2, 20, 4000)).toMatchObject({ status: 409, code: "pollen_price_changed" });
      expect(buy("sleep", 3, 99, 50)).toMatchObject({ status: 409, code: "ability_step_locked" });
      // The upgrade waits for its XP, then costs Pollen; the last step costs Fruits.
      expect(buy("sleep", 2, 19, 10_000)).toMatchObject({ status: 409, code: "ability_xp_short" });
      expect(value(buy("sleep", 2, 20, 10_000))).toEqual({ cost: 10_000, currency: "pollen", balance: 10_000 });
      expect(buy("sleep", 2, 20, 10_000)).toMatchObject({ status: 409, code: "already_owned" });
      expect(buy("sleep", 3, 59, 50)).toMatchObject({ status: 409, code: "ability_xp_short" });
      expect(buy("sleep", 3, 60, 50, false)).toMatchObject({ status: 503, code: "fruits_disabled" });
      expect(value(buy("sleep", 3, 60, 50))).toMatchObject({ cost: 50, currency: "fruits", fruit_balance: 10 });
      expect(buy("sleep", 3, 60, 50)).toMatchObject({ code: "already_owned" });
      expect(walletBalance(storage, T0)).toBe(10_000);
      expect(purse(storage, "fruits").balance).toBe(10);
      expect(abilityLevels(storage)).toEqual({ sleep: 3 });
      expect(ledgerLine(storage, "ability:sleep:1")).toBeNull();
      expect(ledgerLine(storage, "ability:sleep:2")).toMatchObject({ amount: -10_000, detail: { id: "sleep", step: 2 } });
      expect(ledgerLine(storage, "fruit:ability:sleep:3")).toMatchObject({ amount: -50 });
      expect(abilitiesView(storage)).toEqual({ rules: ABILITY_RULES, levels: { sleep: 3 } });
      expect(fruitHistory(storage).find(entry => entry.kind === "ability")).toMatchObject({ amount: -50, id: "sleep", step: 3 });
    });
  });
  it("is implied for a new player, who wears it with nothing bought", async () => {
    expect(FREE_LEVELS).toEqual({ sleep: 1 });
    await inPlayer(storage => {
      expect(abilityLevels(storage)).toEqual({ sleep: 1 });
      expect(setBack(storage, "sleep:2", 1, T0, () => true)).toMatchObject({ status: 403, code: "not_owned" });
      expect(value(setBack(storage, "sleep:1", 2, T0, () => true))).toMatchObject({ back: "sleep:1" });
      expect(wornBack(storage)).toBe("sleep:1");
    });
  });
  it("changes nothing for a player who bought level 1 or more before it was free", async () => {
    for (const reached of [1, 2]) await inPlayer(storage => {
      fund(storage, 20_000);
      applyLedger(storage, Array.from({ length: reached }, (_, index) => ({ key: `ability:sleep:${index + 1}`, kind: "ability", amount: -5000, detail: { id: "sleep", step: index + 1 } })), T0);
      const balance = walletBalance(storage, T0);
      expect(abilityLevels(storage)).toEqual({ sleep: reached });
      expect(spendAbility(storage, "sleep", 1, 0, 5000, T0, true)).toMatchObject({ code: "already_owned" });
      expect(walletBalance(storage, T0)).toBe(balance);
    });
  });
  it("is refused while a refund blocks the currency", async () => {
    await inPlayer(storage => {
      fund(storage, 11_000, 150);
      applyLedger(storage, [{ key: `${FRUIT_PREFIX}bundlerefund:GPA.ability-r`, kind: "fruitbundlerefund", amount: -200, detail: {} }], T0);
      expect(spendAbility(storage, "swap", 1, 0, 100, T0, true)).toMatchObject({ status: 403, code: "fruits_blocked" });
      expect(value(spendAbility(storage, "sleep", 2, 20, 10_000, T0, true))).toMatchObject({ balance: 1000 });
    });
  });
  it("answers the same receipt for the same key, and already_owned for any other key, through the spend", async () => {
    await inPlayer(storage => {
      fund(storage, 20_000, 0);
      const op = { key: "a".repeat(32), hash: "1".repeat(64) }, request = { kind: "ability" as const, id: "sleep:2", xp: 20 };
      expect(spend(storage, op, request, 10_000, T0, () => true, undefined, true, null, null)).toMatchObject({ status: 503, code: "abilities_disabled" });
      expect(spend(storage, op, { ...request, id: "sleep" }, 10_000, T0, () => true, undefined, true, null, {})).toMatchObject({ status: 400, code: "invalid_pollen_spend" });
      expect(spend(storage, op, { ...request, xp: MAX_XP + 1 }, 10_000, T0, () => true, undefined, true, null, {})).toMatchObject({ status: 400, code: "invalid_pollen_spend" });
      const first = value(spend(storage, op, request, 10_000, T0, () => true, undefined, true, null, {}));
      expect(first).toMatchObject({ kind: "ability", id: "sleep:2", cost: 10_000, currency: "pollen", balance: 10_000, pieces: [] });
      expect(value(spend(storage, op, request, 10_000, T0 + 1, () => true, undefined, true, null, {}))).toEqual(first);
      expect(spend(storage, { ...op, hash: "2".repeat(64) }, request, 10_000, T0, () => true, undefined, true, null, {})).toMatchObject({ code: "idempotency_key_reused" });
      expect(spend(storage, { key: "b".repeat(32), hash: "3".repeat(64) }, request, 10_000, T0, () => true, undefined, true, null, {})).toMatchObject({ status: 409, code: "already_owned" });
      expect(spend(storage, { key: "c".repeat(32), hash: "4".repeat(64) }, { kind: "ability", id: "sleep:1" }, 5000, T0, () => true, undefined, true, null, {})).toMatchObject({ status: 409, code: "already_owned" });
      expect(walletBalance(storage, T0)).toBe(10_000);
    });
  });
});

// The routes through the Worker, with ABILITIES_ENABLED on and off.
type Account = { player_id: string; device_token: string; recovery_code: string };
const BASE = { POLLEN_SECRET: SECRET, features: ["POLLEN_EARN", "POLLEN_WARDROBE", "POLLEN_SHOP", "FRUITS"] };
const ON = { ...BASE, features: [...BASE.features, "ABILITIES_ENABLED"] };
let address = 0;
const shared = env as unknown as Record<string, unknown>;
beforeEach(() => { shared.POLLEN_SECRET = SECRET; });
async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, unknown> = ON): Promise<Response> {
  return worker.fetch(new Request("https://abilities.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.97." + (++address % 250), [POLLEN_HEADER]: "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig(Object.assign({ ...env }, vars)) as Env);
}
async function create(): Promise<Account> {
  const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201);
  return made.json<Account>();
}
const player = (account: Account) => env.PLAYERS.getByName(account.player_id);
const inAccount = <T>(account: Account, work: (storage: DurableObjectStorage) => T) => runInDurableObject(player(account), async (_, state) => work(state.storage));
const body = (id: string, expected_cost: number, xp?: number, key: string = crypto.randomUUID()) => ({ schema_version: 1, idempotency_key: key, kind: "ability", id, expected_cost, ...(xp === undefined ? {} : { xp }) });
const code = async (response: Response) => [response.status, (await response.json<{ error: { code: string } }>()).error.code];
type Read = { abilities?: { rules: unknown; levels: Record<string, number> } };

describe("the ability routes", () => {
  it("say nothing and charge nothing while ABILITIES_ENABLED is off", async () => {
    const account = await create();
    await inAccount(account, storage => { fund(storage, 20_000); });
    const read = await (await call("/v1/pollen", "GET", account, undefined, BASE)).json<Read>();
    expect(read).not.toHaveProperty("abilities");
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:1", 5000), BASE))).toEqual([503, "abilities_disabled"]);
    expect(await inAccount(account, storage => [walletBalance(storage, Date.now()), abilityLevels(storage)])).toEqual([20_000, { sleep: 1 }]);
  });
  it("start at the free level 1, upgrade once with XP and answer a retry with the same receipt", async () => {
    const account = await create();
    // The same shape an older app reads: the rules as before, level 1 of Sleep among the levels.
    const before = await (await call("/v1/pollen", "GET", account)).json<Read>();
    expect(before.abilities).toEqual({ rules: JSON.parse(JSON.stringify(ABILITY_RULES)), levels: { sleep: 1 } });
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:1", 5000)))).toEqual([409, "already_owned"]);
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:2", 10_000, 20)))).toEqual([402, "pollen_short"]);
    await inAccount(account, storage => { fund(storage, 20_000, 0); });
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("Sleep:2", 10_000, 20)))).toEqual([400, "invalid_pollen_spend"]);
    expect(await code(await call("/v1/pollen/spend", "POST", account, { ...body("sleep:2", 10_000), kind: "item", xp: 1 }))).toEqual([400, "invalid_pollen_spend"]);
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:2", 10_000, -1)))).toEqual([400, "invalid_pollen_spend"]);
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:1", 5000)))).toEqual([409, "already_owned"]);
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:2", 10_000, 5)))).toEqual([409, "ability_xp_short"]);
    const first = body("sleep:2", 10_000, 20);
    const bought = await (await call("/v1/pollen/spend", "POST", account, first)).json<Record<string, unknown>>();
    expect(bought).toMatchObject({ kind: "ability", id: "sleep:2", cost: 10_000, currency: "pollen", balance: 10_000 });
    expect(await (await call("/v1/pollen/spend", "POST", account, first)).json()).toEqual(bought);
    expect(await code(await call("/v1/pollen/spend", "POST", account, body("sleep:2", 10_000, 20)))).toEqual([409, "already_owned"]);
    const after = await (await call("/v1/pollen", "GET", account)).json<Read>();
    expect(after.abilities!.levels).toEqual({ sleep: 2 });
  });
  it("buy a Fruit-priced ability with Fruits, and list the kept line in the Fruit history", async () => {
    const account = await create();
    await inAccount(account, storage => { fund(storage, 0, 130); });
    const bought = await (await call("/v1/pollen/spend", "POST", account, body("swap:1", 100))).json<Record<string, unknown>>();
    expect(bought).toMatchObject({ kind: "ability", id: "swap:1", cost: 100, currency: "fruits", fruit_balance: 30 });
    const history = await (await call("/v1/pollen/history", "GET", account)).json<{ entries: { kind: string }[]; fruit_entries: { kind: string; id?: string }[] }>();
    expect(history.fruit_entries[0]).toMatchObject({ kind: "ability", id: "swap" });
    expect(history.entries.some(entry => entry.kind === "ability")).toBe(false);
  });
  it("measure the rows a read and a buy write", async () => {
    const account = await create();
    await call("/v1/pollen", "GET", account);
    await inAccount(account, storage => { fund(storage, 40_000, 10); });
    // A first spend makes the receipt tables, as any first purchase does; measured after it.
    await call("/v1/pollen/spend", "POST", account, { schema_version: 1, idempotency_key: crypto.randomUUID(), kind: "convert", id: "10", expected_cost: 10 });
    const stubs = { player: player(account) };
    const read = await meterRows(stubs, () => call("/v1/pollen", "GET", account));
    const buy = await meterRows(stubs, () => call("/v1/pollen/spend", "POST", account, body("sleep:2", 10_000, 20)));
    const again = await meterRows(stubs, () => call("/v1/pollen", "GET", account));
    const measured = { read: read.rows.player.written, buy: buy.rows.player.written, read_after: again.rows.player.written };
    console.log("ability rows", JSON.stringify({ written: measured, read: { read: read.rows.player.read, buy: buy.rows.player.read, read_after: again.rows.player.read } }));
    // The step line, the wallet row and the receipt; a read writes nothing.
    expect(measured).toEqual({ read: 0, buy: 3, read_after: 0 });
  });
});
