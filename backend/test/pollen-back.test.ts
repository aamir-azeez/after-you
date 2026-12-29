import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { ABILITY_RULES, BACK_ITEM_RULES } from "../src/pollen/abilities";
import { FRUIT_PREFIX } from "../src/pollen/currency";
import { applyLedger } from "../src/pollen/wallet";
import { equip, setBack, validBack, wornBack, wornLook } from "../src/pollen/wardrobe";
import type { Outcome } from "../src/protocol";
import { gatedWrite } from "../src/platform-gate";
import { costlyKind } from "../src/limits";

// The ability worn on the pip's back (pollen/wardrobe.ts setBack): reported by the phone, kept beside the look, shown on the
// profile. Synthetic ids only.
const T0 = Date.UTC(2026, 11, 20, 9);
let serial = 0;
const value = <T>(outcome: Outcome<T>): T => { if (!outcome.ok) throw new Error(outcome.code); return outcome.value; };
const own = (storage: DurableObjectStorage, id: string, level: number) => applyLedger(storage, [{ key: `ability:${id}:${level}`, kind: "ability", amount: 0, detail: { id, step: level } }], T0);
async function inPlayer<T>(work: (storage: DurableObjectStorage) => T): Promise<T> {
  return runInDurableObject(env.PLAYERS.getByName("back-" + ++serial), async (_, state) => work(state.storage));
}
afterEach(async () => { await reset(); });

describe("the ability back item", () => {
  it("is valid for a known ability at a real level, or empty", () => {
    for (const back of ["", "sleep:1", "swap:2", "throw:3", "lifesaver:1"]) expect(validBack(back, ABILITY_RULES), back).toBe(true);
    for (const back of ["sleep", "sleep:0", "sleep:4", "nothing:1", "SLEEP:1", "sleep:1:1", 1, null, undefined, {}]) expect(validBack(back, ABILITY_RULES), String(back)).toBe(false);
    // The second set (BACK_ITEMS) only with its own rules.
    for (const back of ["squirter:1", "fishingrod:2", "yoyo:3"]) expect([validBack(back, ABILITY_RULES), validBack(back, BACK_ITEM_RULES)], back).toEqual([false, true]);
  });
  it("is kept only for an ability the player owns at that level, and a newer report replaces it", async () => {
    await inPlayer(storage => {
      const set = (back: unknown, revision: unknown) => setBack(storage, back, revision, T0, () => true);
      expect(wornBack(storage)).toBe("");
      expect(set("swap:1", 5)).toMatchObject({ status: 403, code: "not_owned" });
      // Sleep level 1 is everyone's (abilities.ts FREE_LEVELS).
      expect(set("sleep:2", 5)).toMatchObject({ status: 403, code: "not_owned" });
      expect(set("sleep:9", 5)).toMatchObject({ status: 400, code: "invalid_pollen_back" });
      expect(set("sleep:1", 0)).toMatchObject({ status: 400, code: "invalid_pollen_back" });
      expect(set("sleep:1", T0 + 25 * 3_600_000)).toMatchObject({ status: 400, code: "invalid_pollen_back" });
      expect(value(set("sleep:1", 5))).toEqual({ schema_version: 1, back: "sleep:1", revision: 5 });
      expect(wornBack(storage)).toBe("sleep:1");
      // An older or repeated revision answers what is kept and writes nothing.
      expect(value(set("", 5))).toEqual({ schema_version: 1, back: "sleep:1", revision: 5 });
      expect(value(set("", 4))).toMatchObject({ back: "sleep:1" });
      expect(value(set("", 6))).toEqual({ schema_version: 1, back: "", revision: 6 });
      expect(wornBack(storage)).toBe("");
    });
  });
  it("writes nothing for a player who reports none and never reported one", async () => {
    await inPlayer(storage => {
      expect(value(setBack(storage, "", 3, T0, () => true))).toMatchObject({ back: "" });
      expect(storage.sql.exec("SELECT name FROM sqlite_master WHERE name='pollen_look'").toArray()).toEqual([]);
    });
  });
  it("is refused for an identity that is not active", async () => {
    await inPlayer(storage => { expect(setBack(storage, "", 1, T0, () => false)).toMatchObject({ status: 404, code: "identity_absent" }); });
  });
  it("stays through an equip, and the look stays through a report", async () => {
    await inPlayer(storage => {
      own(storage, "swap", 1);
      applyLedger(storage, [{ key: `${FRUIT_PREFIX}bundle:GPA.back-f`, kind: "fruitbundle", amount: 10, detail: { bundle: "crate" } }], T0);
      value(equip(storage, { key: "a".repeat(32), hash: "1".repeat(64) }, {}, 10, T0, () => true));
      value(setBack(storage, "swap:1", 20, T0, () => true));
      value(equip(storage, { key: "b".repeat(32), hash: "2".repeat(64) }, {}, 30, T0, () => true));
      expect(wornBack(storage)).toBe("swap:1");
      expect(wornLook(storage)).toEqual({});
      // The look row's own answers carry no back fields.
      expect(value(equip(storage, { key: "b".repeat(32), hash: "2".repeat(64) }, {}, 30, T0, () => true))).not.toHaveProperty("back");
    });
  });
  it("is a gated write like equip, under the same per-player limits (neither is a costly route)", () => {
    for (const path of ["/v1/pollen/back", "/v1/pollen/equip"]) {
      expect(gatedWrite(new Request("https://x.test" + path, { method: "POST" }), path), path).toBe(true);
      expect(costlyKind("POST", path), path).toBeNull();
    }
  });
});
