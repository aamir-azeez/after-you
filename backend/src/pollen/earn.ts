import { RATES, chapterTier, tailPay, type Rates } from "./rates";
import type { TurnFacts } from "./turn-facts";
import type { BloomMultiplier } from "./blooms";

/**
 * What a turn or a first clear pays (POLLEN-RULES.md "Earning"). Pure: integers only, and every
 * rounding is half up. Nothing here reads storage, the clock or a key.
 *
 * A bank turn: a = base x (100 + bonus percent) / 100, rounded once. A bloom pays a x (multiplier - 1)
 * more, and the room boost is boost percent of a, rounded once; both are worked out on the unboosted a,
 * so paying for Full Journey never makes a bloom bigger. An after-bank turn pays its tail step only.
 */
export type Bonus = "first_try" | "gold_pace" | "silver_pace" | "hard";
export type TurnPrice = {
  kind: "bank" | "after_bank";
  /** The tier base before bonuses; 0 after the bank. */
  base: number;
  bonuses: Bonus[];
  /** Each bonus's percent, in the order of `bonuses`, for the results card's own row per bonus. */
  bonus_percents: number[];
  /** The bonuses' percents added together. */
  bonus_percent: number;
  /** Base plus bonuses (bank) or the tail step (after the bank). */
  amount: number;
  bloom: BloomMultiplier;
  bloom_extra: number;
  boost_percent: number;
  boost: number;
  /** A friend duel's bank turn only: the duel premium's percent and its Pollen (see price). */
  duel_percent?: number;
  duel?: number;
  /** A public duel's bank turn: the same premium, held until the duel ends (pollen/duel-pay.ts creditDuelExtra), so left out of `total` and of `duel`. */
  duel_held?: number;
  /** A completed stage's pay (stage pay, TurnFacts `stage`): `base` is then the tier's stage base. Absent on a turn's. */
  stage?: true;
  total: number;
};
export type ClearPrice = { amount: number; boost_percent: number; boost: number; total: number };

/** n / d rounded half up, for n >= 0 and d > 0. */
export function halfUp(n: number, d: number): number { return Math.floor((2 * n + d) / (2 * d)); }

/**
 * Gold or silver pace for a turn's ticks, or null (no estimate for the stage, or a time below the floor). A stage's facts
 * read the whole stage's best (stage_best_ticks) against the stage's time on the shared timeline.
 */
export function pace(facts: Pick<TurnFacts, "level_id" | "stage_id" | "role" | "ticks" | "stage">, rates: Rates = RATES): "gold" | "silver" | null {
  const best = facts.stage ? rates.pace.stage_best_ticks[`${facts.level_id}|${facts.stage_id}`] : rates.pace.best_ticks[`${facts.level_id}|${facts.stage_id}|${facts.role}`];
  if (!best || facts.ticks * 100 < best * rates.pace.floor_percent) return null;
  if (facts.ticks * 100 <= best * rates.pace.gold_percent) return "gold";
  return facts.ticks * 100 <= best * rates.pace.silver_percent ? "silver" : null;
}

/** Whether a turn may bloom: a free chapter whose tier blooms. Paid chapters and guests in paid rooms never do. */
export function bloomEligible(facts: Pick<TurnFacts, "level_id" | "premium">, rates: Rates = RATES): boolean {
  return !facts.premium && chapterTier(facts.level_id, rates)?.blooms === true;
}

export type PriceInput = {
  facts: Pick<TurnFacts, "level_id" | "stage_id" | "role" | "ticks" | "tries" | "premium" | "hard" | "host" | "subscriber" | "boost_percent" | "duel" | "duel_held" | "stage">;
  /** A bank turn (full rate) or an after-bank one. */
  bank: boolean;
  /** For an after-bank turn: how many after-bank turns came before it in its week. */
  tail_index: number;
  /** The turn's bloom roll; used only when the turn may bloom. */
  bloom: BloomMultiplier;
};

export function price(input: PriceInput, rates: Rates = RATES): TurnPrice {
  const { facts } = input;
  const own = chapterTier(facts.level_id, rates);
  if (!input.bank || own === null) {
    const amount = own === null ? 0 : tailPay(input.tail_index, rates);
    return { kind: "after_bank", base: 0, bonuses: [], bonus_percents: [], bonus_percent: 0, amount, bloom: 1, bloom_extra: 0, boost_percent: 0, boost: 0, ...stageMark(facts), total: amount };
  }
  // A guest in a paid room earns the guest tier, whatever the chapter's own tier.
  const tier = facts.premium && !facts.host ? rates.tiers[rates.guest_paid_tier] : own;
  const bonuses: Bonus[] = [];
  if (facts.tries === 1) bonuses.push("first_try");
  const speed = pace(facts, rates);
  if (speed) bonuses.push(speed === "gold" ? "gold_pace" : "silver_pace");
  // A turn's Hard bonus is paid only in a paid chapter, to its host, while the host has Full Journey. A completed stage in a Hard
  // friend room (stage facts are frozen only with a friend) pays it to both members, in any chapter (owner-pending, POLLEN-RULES.md "Hard rooms").
  if (facts.hard && (facts.stage === true || facts.premium && facts.host && facts.subscriber)) bonuses.push("hard");
  const bonus_percents = bonuses.map(bonus => rates.bonus_percent[bonus]);
  const bonus_percent = bonus_percents.reduce((sum, percent) => sum + percent, 0);
  // A stage pays its tier's stage base; a turn its base.
  const base = facts.stage ? tier.stage_base : tier.base;
  const amount = halfUp(base * (100 + bonus_percent), 100);
  const bloom: BloomMultiplier = bloomEligible(facts, rates) ? input.bloom : 1;
  const bloom_extra = amount * (bloom - 1);
  const boost = halfUp(amount * facts.boost_percent, 100);
  const priced: TurnPrice = { kind: "bank", base, bonuses, bonus_percents, bonus_percent, amount, bloom, bloom_extra, boost_percent: facts.boost_percent, boost, ...stageMark(facts), total: amount + bloom_extra + boost };
  if (!facts.duel) return priced;
  // The duel premium and the room boost are one percentage of the unboosted amount, rounded once;
  // the duel line is that less the boost line, so the two lines always add up to it.
  const duel = halfUp(amount * (facts.boost_percent + rates.duels.turn_percent), 100) - boost;
  // A public duel's premium is held: priced the same, paid only when the duel ends.
  if (facts.duel_held) return { ...priced, duel_percent: rates.duels.turn_percent, duel_held: duel };
  return { ...priced, duel_percent: rates.duels.turn_percent, duel, total: priced.total + duel };
}

const stageMark = (facts: Pick<TurnFacts, "stage">): { stage?: true } => facts.stage ? { stage: true } : {};

/** A chapter's first clear (and a first Hard clear, which pays it again), with the room's boost. Null for a chapter the rates do not know. */
export function clearPrice(levelId: string, boostPercent: number, rates: Rates = RATES): ClearPrice | null {
  const tier = chapterTier(levelId, rates);
  if (tier === null) return null;
  const boost = halfUp(tier.first_clear * boostPercent, 100);
  return { amount: tier.first_clear, boost_percent: boostPercent, boost, total: tier.first_clear + boost };
}

/** The room boost: boost_percent_per_subscriber for each Full Journey member. */
export function boostPercent(subscribers: number, rates: Rates = RATES): number { return subscribers * rates.boost_percent_per_subscriber; }
