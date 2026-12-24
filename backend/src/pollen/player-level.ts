/**
 * The player level, 1 to 30 (owner, 2026-12-13): the one place for its curve, XP amounts and gates. The Player counts XP in its
 * stats row (player-stats.ts) at the credits that already run, and the wallet read carries these rules beside ABILITY_RULES
 * (`abilities.player_level.rules`), so the phone shows what the server checks and keeps no copy. Pure: no storage, no clock.
 *
 * - Level n to n+1 costs `base + step * n` XP (60 + 15 n); XP stops at the top level.
 * - XP: a stage cleared for the first time +40, a replayed one +10 (a repeat solo clear pays this per stage, at most SOLO_REPEAT_XP_CAP a day), the first stage of each UTC day +30 more, a duel played +25, a duel won on time +50 more (a repeat win over the same pair pays rates.duels.repeat_win_percents of it).
 * - Gates (`gates`): the player level an ability, an ability tier or a world needs. Enforced server-side behind PLAYER_LEVELS
 *   (abilities.ts spendAbility, level-unlocks.ts unlockLevel); testers are never blocked.
 */
export type PlayerLevelRules = {
  max_level: number;
  /** Level n to n+1 costs base + step * n. */
  cost: { base: number; step: number };
  xp: { new_stage: number; replay: number; first_of_day: number; duel: number; duel_win: number };
  /** The player level each ability (by id), ability tier (`ability_tier_2`, `ability_tier_3`) and world (`world_space`) needs. */
  gates: Readonly<Record<string, number>>;
};
export const PLAYER_LEVEL_RULES: PlayerLevelRules = Object.freeze({
  max_level: 30,
  cost: Object.freeze({ base: 60, step: 15 }),
  xp: Object.freeze({ new_stage: 40, replay: 10, first_of_day: 30, duel: 25, duel_win: 50 }),
  gates: Object.freeze({ sleep: 1, squirter: 2, swap: 3, ability_tier_2: 4, fishingrod: 5, lifesaver: 6, yoyo: 8, throw: 9, ability_tier_3: 10, world_space: 12 })
});

/** The wallet read's player level part (inside `abilities`): the rules and this player's XP and level. */
export type PlayerLevelView = { rules: PlayerLevelRules; xp: number; level: number; /** A tester: the gates do not apply to them (the same check the spend uses), so the phone locks nothing. */ gates_waived?: true };
/** What a receipt says about the XP a credit gave. */
/** `hard`: the credit paid a Hard room stage, so its gain is the Hard amount (the end card adds a small "Hard" note). */
export type XpReceipt = { gain: number; total: number; level: number; hard?: true; /** A solo repeat clear's pay (SOLO_REPEAT_XP): "repeat" paid in full, "cap" cut or ended by the day's cap. */ note?: "repeat" | "cap"; /** A solo repeat's Pollen (SOLO_REPEAT_XP), already inside the credit's `earned`; 0 when the day's Pollen cap paid none. */ pollen?: number; /** The part of `gain` that is the first-of-the-day bonus. Absent when there was none; a repeat never has one. */ day_bonus?: number; /** A duel result's win XP, inside `gain` (the win share the Pollen win bonus paid); absent when the win paid none. */ win?: number };
/** The most XP repeat solo clears pay in one UTC day (two first clears of the shortest chapter, First Steps). First clears are never limited by it. */
export const SOLO_REPEAT_XP_CAP = 160;
/** What a repeat solo clear also pays in Pollen (owner, 2026-12-15): `SOLO_REPEAT_POLLEN` a stage, at most `SOLO_REPEAT_POLLEN_CAP` a UTC day (the day XP's cap resets on). Credited through the wallet in the same claim. */
export const SOLO_REPEAT_POLLEN = 10;
export const SOLO_REPEAT_POLLEN_CAP = 30;

/** XP needed to go from level `level` to the next. */
export const levelCost = (level: number, rules: PlayerLevelRules = PLAYER_LEVEL_RULES): number => rules.cost.base + rules.cost.step * level;
/** Total XP at which `level` starts (level 1 starts at 0). */
export function xpForLevel(level: number, rules: PlayerLevelRules = PLAYER_LEVEL_RULES): number {
  const top = Math.min(Math.max(Math.floor(level), 1), rules.max_level);
  let sum = 0;
  for (let n = 1; n < top; n++) sum += levelCost(n, rules);
  return sum;
}
/** XP stops here. */
export const maxXp = (rules: PlayerLevelRules = PLAYER_LEVEL_RULES): number => xpForLevel(rules.max_level, rules);
/** The level a total XP reaches, 1 to the top level. */
export function levelOf(xp: number, rules: PlayerLevelRules = PLAYER_LEVEL_RULES): number {
  let level = 1, left = Math.max(0, xp);
  while (level < rules.max_level && left >= levelCost(level, rules)) { left -= levelCost(level, rules); level++; }
  return level;
}
/** XP after adding `gain`, stopped at the top. */
export const addXp = (xp: number, gain: number, rules: PlayerLevelRules = PLAYER_LEVEL_RULES): number => Math.min(maxXp(rules), xp + gain);
/** The UTC day number of a time, for the first-stage-of-the-day bonus. */
export const utcDay = (now: number): number => Math.floor(now / 86_400_000);
/** The player level a gate needs; 1 (always open) for a gate the rules do not list. */
export const gateLevel = (gate: string, rules: PlayerLevelRules = PLAYER_LEVEL_RULES): number => Object.hasOwn(rules.gates, gate) ? rules.gates[gate] : 1;
