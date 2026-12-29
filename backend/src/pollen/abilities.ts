import { fail, ok, type Outcome } from "../protocol";
import { FRUIT_PREFIX, keyIn, purse, type Currency } from "./currency";
import { applyLedger, ledgerLines, walletBalance } from "./wallet";
import { gateLevel, type PlayerLevelView } from "./player-level";

/**
 * Abilities a player buys and upgrades (owner, 2026-12-06), in the player's own Player Durable Object. An ability is worn
 * on the pip's back and has levels 1 to 3. Every price, XP number and rarity lives in ABILITY_RULES, the one place:
 * the wallet read carries it (`abilities.rules`), so the phone shows exactly what the spend checks and keeps no copy.
 *
 * - Buying is level 1, an upgrade is the next level; each step has its own price and currency (RARITY_STEPS): buying and
 *   the middle step by rarity, the last step to level 3 always Fruits. A step is a spend of kind "ability" with id
 *   `<ability>:<level>`, so a stale second tap of the same step is refused already_owned under any key, never charged twice.
 * - XP counts finished stages on the phone and is trusted: the upgrade request carries the phone's XP for the ability
 *   (`xp`) and the server only compares it to the level's threshold. Nothing is written per stage and nothing is read
 *   from a room, so XP costs the server nothing.
 * - Paying writes one kept ledger line per step, `ability:<id>:<level>` (kind "ability", Pollen) or `fruit:ability:<id>:<level>`
 *   (kind "fruitability", Fruits), through the shared ledger, so balances, history and refunds work as for every spend. The
 *   lines are the ownership: an ability's level is its highest line. Wallet pruning never touches these kinds.
 * - FREE_LEVELS are owned by every player with no line (owner, 2026-12-29): abilityLevels implies them, so every read and
 *   check counts them, a second buy is already_owned and the upgrade is the ordinary level 2 step.
 * - With PLAYER_LEVELS on, the buy also needs the player level (player-level.ts gates): the ability's own gate, and the tier's gate
 *   for level 2 and 3 (`level_required`). Testers carry no level here, so they are never blocked.
 * - Testers are trusted like every spend: their balances come from the grants they are given; no extra rule here.
 * Every function runs inside the caller's transaction; none awaits.
 */
export type Rarity = "common" | "epic" | "special";
export type Step = { currency: Currency; price: number };
export type AbilityRules = {
  max_level: number;
  /** Total XP an ability needs before its upgrade to level 2 and 3 may be bought. */
  xp: Readonly<Record<string, number>>;
  /** The three steps (buy, level 2, level 3) by rarity. */
  steps: Readonly<Record<Rarity, readonly Step[]>>;
  /** Each ability's rarity (the game's ability catalog uses the same ids and rarities). */
  abilities: Readonly<Record<string, Rarity>>;
};

export const RARITY_STEPS: AbilityRules["steps"] = Object.freeze({
  common: [{ currency: "pollen", price: 5000 }, { currency: "pollen", price: 10000 }, { currency: "fruits", price: 50 }],
  epic: [{ currency: "fruits", price: 100 }, { currency: "pollen", price: 25000 }, { currency: "fruits", price: 100 }],
  special: [{ currency: "fruits", price: 200 }, { currency: "pollen", price: 50000 }, { currency: "fruits", price: 200 }]
});
export const ABILITY_RULES: AbilityRules = Object.freeze({
  max_level: 3,
  xp: Object.freeze({ "2": 20, "3": 60 }),
  steps: RARITY_STEPS,
  abilities: Object.freeze({ sleep: "common", swap: "epic", throw: "special", lifesaver: "epic" } as Record<string, Rarity>)
});
/** The second set (BACK_ITEMS): the same rules with Squirter, Fishing rod and Yo-yo. */
export const BACK_ITEM_RULES: AbilityRules = Object.freeze({ ...ABILITY_RULES,
  abilities: Object.freeze({ ...ABILITY_RULES.abilities, squirter: "common", fishingrod: "common", yoyo: "epic" } as Record<string, Rarity>) });
export const abilityRules = (backItems: boolean): AbilityRules => backItems ? BACK_ITEM_RULES : ABILITY_RULES;

/** The levels every player owns without buying: nothing is written for them. */
export const FREE_LEVELS: Readonly<Record<string, number>> = Object.freeze({ sleep: 1 });

/** A spend id: `<ability>:<level>`. */
export const ABILITY_SPEND_ID = /^[a-z]{1,16}:[1-9]$/;
export const MAX_XP = 1_000_000;
export const ABILITY_PREFIX = "ability:";
const abilityKey = (id: string, level: number, currency: Currency) => keyIn(currency, `${ABILITY_PREFIX}${id}:${level}`);

/** The wallet read's abilities part: the rules and the level this player owns of each ability (absent: not owned). */
export type AbilitiesView = { rules: AbilityRules; levels: Record<string, number>; /** Only while PLAYER_LEVELS is on: the player level rules and this player's XP and level. */ player_level?: PlayerLevelView };

/** Each owned ability's level: its highest kept step line, never under its free level. Two range reads of at most a dozen lines. */
export function abilityLevels(storage: DurableObjectStorage): Record<string, number> {
  const levels: Record<string, number> = { ...FREE_LEVELS };
  for (const prefix of [ABILITY_PREFIX, FRUIT_PREFIX + ABILITY_PREFIX]) {
    for (const line of ledgerLines(storage, prefix, 64)) {
      const [id, level] = line.key.slice(prefix.length).split(":");
      if (id && Number.isSafeInteger(Number(level))) levels[id] = Math.max(levels[id] ?? 0, Number(level));
    }
  }
  return Object.fromEntries(Object.entries(levels).sort(([a], [b]) => a < b ? -1 : 1));
}

export function abilitiesView(storage: DurableObjectStorage, rules: AbilityRules = ABILITY_RULES, playerLevel?: PlayerLevelView): AbilitiesView {
  return { rules, levels: abilityLevels(storage), ...(playerLevel ? { player_level: playerLevel } : {}) };
}

/** What a step costs: the step's price and currency, or null for a step that does not exist. */
export function stepOf(rules: AbilityRules, id: string, level: number): Step | null {
  const rarity = rules.abilities[id];
  return Object.hasOwn(rules.abilities, id) && rarity ? rules.steps[rarity][level - 1] ?? null : null;
}

export type AbilitySpent = { cost: number; currency: Currency; balance: number; fruit_balance?: number };

/**
 * Buys or upgrades to `level` of `abilityId` for the step's price. `expected`: the price the phone's card showed.
 * `xp`: the phone's XP for this ability (an upgrade needs the level's threshold; a first buy needs none).
 * `fruitsOn`: the caller says Fruits are on for the app, needed for a step priced in Fruits.
 * `playerLevel`: the player's level when the gates apply (PLAYER_LEVELS, not a tester); absent, nothing is gated.
 */
export function spendAbility(storage: DurableObjectStorage, abilityId: string, level: number, xp: number, expected: number, now: number, fruitsOn: boolean,
  rules: AbilityRules = ABILITY_RULES, playerLevel?: number): Outcome<AbilitySpent> {
  const step = stepOf(rules, abilityId, level);
  if (!step || level > rules.max_level) return fail(404, "unknown_item");
  const owned = abilityLevels(storage)[abilityId] ?? 0;
  if (level <= owned) return fail(409, "already_owned");
  if (level > owned + 1) return fail(409, "ability_step_locked");
  if (step.currency === "fruits" && !fruitsOn) return fail(503, "fruits_disabled");
  if (playerLevel !== undefined && playerLevel < Math.max(gateLevel(abilityId), level > 1 ? gateLevel(`ability_tier_${level}`) : 1)) return fail(409, "level_required");
  const needed = rules.xp[String(level)] ?? 0;
  if (xp < needed) return fail(409, "ability_xp_short");
  const fruits = step.currency === "fruits", balance = fruits ? purse(storage, "fruits").balance : walletBalance(storage, now);
  if (balance < 0) return fail(403, fruits ? "fruits_blocked" : "pollen_blocked");
  if (expected !== step.price) return fail(409, "pollen_price_changed");
  if (balance < step.price) return fail(402, fruits ? "fruits_short" : "pollen_short");
  const applied = applyLedger(storage, [{ key: abilityKey(abilityId, level, step.currency), kind: fruits ? "fruitability" : "ability", amount: -step.price,
    detail: { id: abilityId, step: level } }], now);
  if (applied.length !== 1) throw new Error("ability_spend_partial");
  return ok({ cost: step.price, currency: step.currency, balance: walletBalance(storage, now), ...(fruits ? { fruit_balance: purse(storage, "fruits").balance } : {}) });
}
