import { levelsOfPlace } from "../v2/replaced-levels";
import { fail, isObject, ok, type Outcome } from "../protocol";
import type { ServerVars } from "../flags";
import { POLLEN_PLAYER_TABLES, POLLEN_WALLET_TABLES, isLazyTable } from "../storage-schema";
import { DAY_MS, RATES, chapterTier, tailLength, type Rates } from "./rates";
import { weekIndex } from "./week";
import { MAX_PUBLIC_DUEL_MS } from "../duels/rules";
import { bloomEligible, boostPercent, clearPrice, price, type ClearPrice, type TurnPrice } from "./earn";
import { bloomRoll } from "./blooms";
import { itemBloomRoll, resolveItemBloom, type ItemBloom, type ItemDrops } from "./item-blooms";
import { validTurnFacts } from "./turn-facts";
import { noteEveryHard } from "./earned";
import { refId, refStore } from "./claims";
import type { XpReceipt } from "./player-level";
import { payFish, type FishReceipt, type SoloFish } from "./fishing";
import { FRUIT_PREFIX, addToPurse, currencyOfKey, dropPurse } from "./currency";

/**
 * The Pollen wallet, in the player's own Player Durable Object: the only real balance. Phones keep
 * a copy of the last confirmed answer and the claims they have not sent yet.
 *
 * Storage (created by the first credit or Full Journey note, never by setup):
 * - pollen_wallet, one row: balance, lifetime earned, the turn bank, per-week slots and after-bank
 *   counts for the kept weeks, the player's Full Journey end (fj_until) and the last prune day.
 * - pollen_claims: one row per paid claim, keyed by its idempotency key. A key that is present
 *   answers its first receipt and changes nothing.
 *     turn:<room_id>:<recording_hash>   an accepted turn (pruned after turn_prune_days)
 *     clear:<level_id>                  a chapter's first clear, together or solo (kept)
 *     hardclear:<level_id>              a chapter's first Hard clear together (kept); once every chapter
 *                                       Every Hard asks for has one, the player earns it (earned.ts)
 *     duelwin:<duel_id>                 a friend duel's win bonus, 0 when past its weekly limits (duel-pay.ts; pruned with turns)
 *     duelextra:<duel_id>               a public duel's held extra, paid at its end, 0 when forfeited (duel-pay.ts; pruned with duel wins)
 *     fishday, solo:<run>               what the Fishing rod's catches paid today (fishing.ts); what one solo run paid beyond its first clear (soloLine; pruned with turns)
 *     ghostwin:<board>                  the first win over Our run on a board (duel-pay.ts; kept)
 *     grant:<anchor>:<n>, grant:lifetime, grantrefund:<anchor>:<n>
 *                                       the monthly grant and its refunds (grant-settle.ts; kept)
 *     bundle:<Play order>, bundlerefund:<Play order>
 *                                       a Pollen bundle bought on Play and its refund (bundle-settle.ts; kept;
 *                                       a line keyed by RevenueCat purchase id instead is the older form)
 *   A turn that pays nothing writes no row: a turn played before the guest joined (never paid, by its
 *   frozen facts), or one whose week's after-bank turns are used up (that count only grows, and only
 *   a turn of the current week spends the bank).
 * The balance may go below zero only by a refund taking back what it paid (POLLEN-RULES.md "Refunds"):
 * spending then stops (spend.ts) and earning repays it first. Lifetime earned never goes down.
 *
 * Every check and write of one credit happens in one synchronous transaction, after the only
 * awaits (the two bloom rolls), so two credits of the same key can never both pay, and an item
 * bloom is owned in the same transaction as the claim that records it, or not at all.
 */
export type WeekState = { slots: string[]; tail: number };
export type WalletState = {
  schema_version: 1; balance: number; earned: number; bank: number; week: number;
  weeks: Record<string, WeekState>; fj_until: number; pruned_day: number;
};
/** `reason`: why a turn paid the after-bank rate. `boost_from`: whose Full Journey boosted it, from the turn player's side. */
/**
 * `reason`: why a turn paid the after-bank rate: its slot was paid this week already (repeat), the
 * bank was empty, or the turn is from an earlier week (late: only a turn of the current week spends
 * the current bank, so no week's turns move onto a later bank). `boost_from`: whose Full Journey
 * boosted it, from the turn player's side.
 */
/** `sunshine`: what Sunshine added on a bank turn (the plain amount again, fruit-ops.ts), already in `total`. */
export type TurnLine = TurnPrice & { reason?: "repeat" | "bank_empty" | "late"; boost_from?: ("you" | "partner")[]; sunshine?: number };
export type ClearLine = { kind: "clear" | "hardclear"; level_id: string } & ClearPrice;
/** The achievements one credit paid (achievements.ts), and the Fruit balance after them. */
export type FruitsReceipt = { balance: number; paid: { id: string; amount: number }[] };
/**
 * What a credit answers, and what the turn reply's `pollen` field carries. `item_bloom`: what an item
 * bloom gave (an item, or its tier's price), only on a turn that dropped one; its Pollen is in `earned`
 * but never in the turn's own total, and is never boosted. `sunshine_left`: Sunshine turns left after one
 * this turn used; `fruits`: achievements it paid. Both only while Fruits are on; older apps ignore them.
 */
export type PollenReceipt = { schema_version: 1; /** PLAYER_LEVELS: the player XP this credit gave (player-stats.ts). Absent while it is off. */ xp?: XpReceipt; earned: number; balance: number; turn?: TurnLine; clears: ClearLine[]; item_bloom?: ItemBloom; /** The Fishing rod's catches these turns sold (FISH_POLLEN), counted in `earned`. */ fish?: FishReceipt; paid_clears?: ClearLine[]; sunshine_left?: number; fruits?: FruitsReceipt };
/**
 * Given to a credit while Fruits are on (player.ts), so the wallet never reaches into the Fruit modules itself
 * (as ItemDrops does for the wardrobe). Both run inside the credit's transaction.
 * - sunshine: spends one Sunshine turn for a bank turn, answering the turns left after it, or null when none was left.
 * - achievements: pays every achievement now due (achievements.ts), or null when nothing was.
 */
export type FruitHooks = {
  sunshine: (storage: DurableObjectStorage) => number | null;
  achievements: (storage: DurableObjectStorage, now: number, moment: { level_id?: string; room_id?: string; together_level?: string }) => FruitsReceipt | null;
};
export type WalletView = { schema_version: 1; balance: number; earned: number; bank: number };
/**
 * One paid claim. A turn's also says what its line said, for the app's Pollen from play page:
 * its skill bonuses, a lucky bloom (2 or 3) and why it paid the after-bank rate.
 * `bundle`, `order` and `usd_cents`: a bundle's or a bundle refund's line (bundle-settle.ts).
 */
export type HistoryEntry = { kind: string; amount: number; at: number; level_id?: string; stage_id?: string; role?: string; bonuses?: TurnPrice["bonuses"]; bloom?: number; reason?: TurnLine["reason"]; sunshine?: number; /** A completed stage's pay (stage pay), not a turn's. */ stage?: true; bundle?: string; order?: string; usd_cents?: number };
/** A chapter's first clear: what it pays before any room boost, and what it paid once it has (`paid`, with its boost). */
export type FirstClear = { level_id: string; price: number; paid?: number };
/**
 * The turn bank as the page shows it: the full-rate turns left now (`left`, a due refill counted),
 * and its rules, so no rate lives in the app: the Monday refill, the cap and the after-bank tail.
 */
export type BankRules = { left: number; refill: number; cap: number; tail: { pay: number; turns: number }[] };
/**
 * One bundle bought (`bundle`, its Pollen in `amount`) or taken back by a refund (`bundlerefund`, a negative
 * `amount`): what the app's Pollen and purchases page lists with its receipt line.
 */
export type PurchaseLine = { kind: "bundle" | "bundlerefund"; amount: number; at: number; bundle?: string; order?: string; store?: "app_store"; usd_cents?: number };
/**
 * `first_clears`: every chapter's first clear, the solo-only levels first, then in the rates' order; `bank`: the bank's rules. `purchases` and
 * `spent_usd_cents` only for a player who has bought a bundle: every bundle and refund line, newest first (never
 * pushed out by turns, unlike `entries`), and the money spent, refunds taken off. Older apps ignore all four.
 */
export type HistoryView = { schema_version: 1; entries: HistoryEntry[]; first_clears?: FirstClear[]; bank?: BankRules; purchases?: PurchaseLine[]; spent_usd_cents?: number };
/**
 * A first clear to pay: from the turn that finished a chapter together, or claimed by the app for a solo clear.
 * `room_id`: the room whose finish pays it, kept on the claim row, so a later claim from that room can say what it paid.
 * `together`: made together (kept on the row as `together`, for the achievements, since a solo clear shares its key).
 */
export type ClearClaim = { level_id: string; hard: boolean; boost_percent: number; room_id?: string; together?: boolean };

const [WALLET, CLAIMS] = POLLEN_WALLET_TABLES;
export const MAX_CLAIMS = CLAIMS.maxRows;
export const HISTORY_LIMIT = 50;
/** The places solo lines are sure of in the history; past them they take only what other lines leave, as an app older than them (0.9.0) shows none. */
export const SOLO_HISTORY_SHARE = 10;
/** Bundle and refund lines the history lists, newest first; the money spent counts every line. */
export const PURCHASE_LIMIT = 100;
/** Lines of each kind read for the money spent (as bundle-settle.ts reads the ledger). */
const PURCHASE_READ = 1024;
/** A turn credited this soon after acceptance is never late, so a turn accepted just before Monday 00:00 UTC keeps its bank turn. */
export const LATE_GRACE_MS = 3_600_000;
const MAX_SLOTS = 128;
const MAX_TIME = 8_640_000_000_000_000;

const count = (value: unknown, min = 0, max = Number.MAX_SAFE_INTEGER): value is number => typeof value === "number" && Number.isSafeInteger(value) && value >= min && value <= max;
export const turnClaimKey = (roomId: string, recordingHash: string) => `turn:${roomId}:${recordingHash}`;
export const clearClaimKey = (kind: "clear" | "hardclear", levelId: string) => `${kind}:${levelId}`;

/** Whether the tables exist, read once per Player instance; a create or drop forgets the answer. */
const known = new WeakMap<DurableObjectStorage, boolean>();
function present(storage: DurableObjectStorage): boolean {
  let found = known.get(storage);
  if (found === undefined) {
    found = storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", WALLET.name).toArray().length > 0;
    known.set(storage, found);
  }
  return found;
}
function ensureTables(storage: DurableObjectStorage): void {
  if (present(storage)) return;
  for (const table of POLLEN_WALLET_TABLES) storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  known.delete(storage);
}

export function validWallet(value: unknown, rates: Rates = RATES): value is WalletState {
  if (!isObject(value) || Object.keys(value).length !== 8 || value.schema_version !== 1) return false;
  if (!(typeof value.balance === "number" && Number.isSafeInteger(value.balance)) || !count(value.earned) || !count(value.bank, 0, rates.bank.cap) || !count(value.week) || !count(value.fj_until, 0, MAX_TIME) || !count(value.pruned_day)) return false;
  if (!isObject(value.weeks) || Object.keys(value.weeks).length > rates.claims.weeks_kept + 1) return false;
  return Object.entries(value.weeks).every(([week, state]) => /^[0-9]{1,7}$/.test(week) && isObject(state) && Object.keys(state).length === 2 &&
    Array.isArray(state.slots) && state.slots.length <= MAX_SLOTS && state.slots.every(slot => typeof slot === "string" && slot.length <= 160) && count(state.tail, 0, tailLength(rates)));
}

/** The stored wallet, or null. A wallet that fails its check stops every credit rather than being replaced. */
function stored(storage: DurableObjectStorage): WalletState | null {
  if (!present(storage)) return null;
  const row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_wallet WHERE id=1").toArray()[0];
  if (!row) return null;
  const value: unknown = JSON.parse(row.data);
  if (!validWallet(value)) throw new Error("unsupported_pollen_wallet");
  return value;
}

/**
 * The wallet as of `now`. Until it has been paid anything (a wallet made only to note a Full Journey
 * end), it holds the starting bank this week, so every player starts with the same 12; after that,
 * each Monday since the last touch refills it.
 */
function current(storage: DurableObjectStorage, now: number, rates: Rates = RATES): WalletState {
  const week = weekIndex(now);
  const wallet = stored(storage) ?? { schema_version: 1, balance: 0, earned: 0, bank: rates.bank.start, week, weeks: {}, fj_until: 0, pruned_day: 0 };
  if (wallet.earned === 0) { wallet.bank = rates.bank.start; wallet.week = week; }
  if (week > wallet.week) { wallet.bank = Math.min(rates.bank.cap, wallet.bank + rates.bank.refill * (week - wallet.week)); wallet.week = week; }
  return wallet;
}

function save(storage: DurableObjectStorage, wallet: WalletState, now: number, rates: Rates = RATES): void {
  const oldest = weekIndex(now) - rates.claims.weeks_kept + 1;
  for (const week of Object.keys(wallet.weeks)) if (Number(week) < oldest) delete wallet.weeks[week];
  storage.sql.exec("INSERT OR REPLACE INTO pollen_wallet VALUES (1,?)", JSON.stringify(wallet));
}

/**
 * A public duel turn credited only after its duel's held extra was settled (a claim that waited): nothing would sum it
 * again, so it is paid with the turn when the extra was paid, and stays held (never paid) when it was forfeit.
 */
function heldAfterSettle(storage: DurableObjectStorage, roomId: string, turn: TurnLine): TurnLine {
  if (!turn.duel_held || !present(storage)) return turn;
  const settled = ledgerLines(storage, "duelextra:", 64).find(item => item.detail.room_id === roomId);
  if (!settled || settled.detail.reason !== undefined) return turn;
  const { duel_held: held, ...rest } = turn;
  return { ...rest, duel: held, total: turn.total + held };
}

/** Turn claims older than the prune window go, at most once a day, before a new claim lands. */
function prune(storage: DurableObjectStorage, wallet: WalletState, now: number, rates: Rates = RATES): void {
  const day = Math.floor(now / DAY_MS);
  if (wallet.pruned_day === day) return;
  // A turn holding a public duel's extra stays until the longest public duel is over and its extra could be paid (pollen/duel-pay.ts).
  // Energy lines (energy.ts) only keep a duel's spend once; they go with turns too.
  // Conversion lines (fruit-ops.ts) are history only (their receipts are the spend's), so they go with turns and rows stay bounded.
  storage.sql.exec("DELETE FROM pollen_claims WHERE kind IN ('turn','duelwin','duelextra','convert','fruitconvert','energy','solo') AND created_at<? AND (kind!='turn' OR json_extract(data,'$.receipt.turn.duel_held') IS NULL OR created_at<?)",
    now - rates.claims.turn_prune_days * DAY_MS, now - MAX_PUBLIC_DUEL_MS - rates.claims.turn_claim_days * DAY_MS);
  wallet.pruned_day = day;
}

type StoredClaim = { schema_version: 1; receipt: Omit<PollenReceipt, "balance">; detail: Record<string, unknown> };
function claimed(storage: DurableObjectStorage, key: string): StoredClaim | null {
  const row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_claims WHERE claim_key=?", key).toArray()[0];
  return row ? JSON.parse(row.data) as StoredClaim : null;
}
function insertClaim(storage: DurableObjectStorage, key: string, kind: string, amount: number, now: number, receipt: Omit<PollenReceipt, "balance">, detail: Record<string, unknown>): void {
  storage.sql.exec("INSERT INTO pollen_claims VALUES (?,?,?,?,?)", key, kind, amount, now, JSON.stringify({ schema_version: 1, receipt, detail } satisfies StoredClaim));
}

/**
 * Keeps the XP a turn's credit gave beside that turn's stored receipt, once, so the member who reads it later (stageReceipts, a retried claim)
 * sees the XP with the Pollen. Returns the XP that receipt should carry: the kept one when a retry gave none, else `xp`.
 * Nothing stored for the turn writes nothing.
 */
export function keepClaimXp(storage: DurableObjectStorage, key: string, xp: XpReceipt): XpReceipt {
  try {
    const row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_claims WHERE claim_key=?", key).toArray()[0];
    if (!row) return xp;
    const stored = JSON.parse(row.data) as StoredClaim;
    if (stored.receipt.xp) return xp.gain > 0 ? xp : stored.receipt.xp;
    if (xp.gain > 0) storage.sql.exec("UPDATE pollen_claims SET data=? WHERE claim_key=?", JSON.stringify({ ...stored, receipt: { ...stored.receipt, xp } }), key);
  } catch { /* the receipt reads as it was, without the XP */ }
  return xp;
}

/** Each first clear of `claim` not paid before, as claim rows; the lines it paid. */
function payClears(storage: DurableObjectStorage, claim: ClearClaim, now: number, rates: Rates = RATES): ClearLine[] {
  const lines: ClearLine[] = [];
  for (const kind of claim.hard ? ["clear", "hardclear"] as const : ["clear"] as const) {
    const key = clearClaimKey(kind, claim.level_id), cost = clearPrice(claim.level_id, claim.boost_percent, rates);
    if (cost === null || claimed(storage, key)) continue;
    const line: ClearLine = { kind, level_id: claim.level_id, ...cost };
    insertClaim(storage, key, kind, cost.total, now, { schema_version: 1, earned: cost.total, clears: [line] },
      { level_id: claim.level_id, ...(claim.room_id ? { room_id: claim.room_id } : {}), ...(claim.together ? { together: true } : {}) });
    lines.push(line);
  }
  if (lines.some(line => line.kind === "hardclear")) noteEveryHard(storage, level => claimed(storage, clearClaimKey("hardclear", level)) !== null, now);
  return lines;
}

const total = (lines: readonly { total: number }[]) => lines.reduce((sum, line) => sum + line.total, 0);

/**
 * The first clears this room's finish already paid (the partner's, paid with the finishing turn), as
 * `paid_clears`, so the partner's phone can show them; nothing for a clear another room or a solo
 * clear paid. Reads the claim rows only; it writes nothing.
 */
function paidBy(storage: DurableObjectStorage, claim: ClearClaim): { paid_clears?: ClearLine[] } {
  if (!claim.room_id) return {};
  const lines = (claim.hard ? ["clear", "hardclear"] as const : ["clear"] as const).flatMap(kind => {
    const row = claimed(storage, clearClaimKey(kind, claim.level_id));
    return row && row.detail.room_id === claim.room_id ? row.receipt.clears : [];
  });
  return lines.length ? { paid_clears: lines } : {};
}

/**
 * Credits one accepted turn from its frozen facts, once per claim key. `active` re-checks the
 * identity inside the transaction (a deletion may start during the bloom roll).
 * `drops` (only while item blooms are on): a bank turn in a free chapter also rolls for an item.
 * The roll is the weekly slot's, like the lucky bloom's, so a retry or a later claim of the same
 * turn finds its receipt and rolls nothing new.
 */
export async function creditTurn(storage: DurableObjectStorage, env: ServerVars, owner: string, facts: unknown, now: number, active: () => boolean, rates: Rates = RATES, drops?: ItemDrops, fruits?: FruitHooks): Promise<Outcome<PollenReceipt>> {
  if (!validTurnFacts(facts)) return fail(400, "invalid_pollen_facts");
  if (facts.player_id !== owner) return fail(403, "pollen_claim_refused");
  const slot = { player_id: owner, week: facts.week, level_id: facts.level_id, stage_id: facts.stage_id, role: facts.role };
  const mayDrop = drops !== undefined && bloomEligible(facts, rates);
  const [roll, itemRoll] = await Promise.all([bloomRoll(env, slot, rates), mayDrop ? itemBloomRoll(env, slot, rates) : null]);
  if (roll === null || (mayDrop && itemRoll === null)) return fail(503, "pollen_unconfigured");
  return storage.transactionSync((): Outcome<PollenReceipt> => {
    if (!active()) return fail(404, "identity_absent");
    const key = turnClaimKey(facts.room_id, facts.recording_hash);
    const prior = present(storage) ? claimed(storage, key) : null;
    if (prior) return ok({ ...prior.receipt, balance: stored(storage)?.balance ?? 0 });
    if (now - facts.accepted_at > rates.claims.turn_claim_days * DAY_MS) return fail(410, "pollen_claim_expired");
    // Only a turn with a friend earns: a host's turn committed before the guest joined pays nothing,
    // now or on any later claim (the room froze `together` with the turn), and writes nothing.
    if (!facts.together) return ok({ schema_version: 1, earned: 0, balance: stored(storage)?.balance ?? 0, clears: [] });
    const wallet = current(storage, now, rates);
    const zero = (turn: TurnLine): Outcome<PollenReceipt> => ok({ schema_version: 1, earned: 0, balance: wallet.balance, turn, clears: [] });
    if (chapterTier(facts.level_id, rates) === null) return zero(price({ facts, bank: false, tail_index: 0, bloom: 1 }, rates));
    const week = String(weekIndex(facts.accepted_at)), slot = `${facts.level_id}|${facts.stage_id}|${facts.role}${facts.hard ? "|hard" : ""}`;
    const state: WeekState = wallet.weeks[week] ?? { slots: [], tail: 0 };
    const repeat = state.slots.includes(slot), late = Number(week) < weekIndex(now) && now - facts.accepted_at > LATE_GRACE_MS, bank = !repeat && !late && wallet.bank > 0, tailIndex = state.tail;
    if (bank) { wallet.bank--; state.slots.push(slot); }
    else if (state.tail < tailLength(rates)) state.tail++;
    const priced = price({ facts, bank, tail_index: tailIndex, bloom: roll.multiplier }, rates);
    const boostFrom = [...(facts.subscriber ? ["you" as const] : []), ...(facts.partner_subscriber ? ["partner" as const] : [])];
    const line: TurnLine = { ...priced, ...(bank ? {} : { reason: repeat ? "repeat" as const : late ? "late" as const : "bank_empty" as const }), ...(priced.boost_percent > 0 ? { boost_from: boostFrom } : {}) };
    // Sunshine pays the plain amount (base and skill) again on a bank turn, and only there: a bank turn is always
    // written below, so the Sunshine turn it spends is kept with this claim and a retry answers it, never spending twice.
    const sunshineLeft = bank && fruits ? fruits.sunshine(storage) : null;
    if (sunshineLeft !== null) { line.sunshine = line.amount; line.total += line.amount; }
    const turn = heldAfterSettle(storage, facts.room_id, line);
    ensureTables(storage);
    const clears = facts.complete ? payClears(storage, { level_id: facts.level_id, hard: facts.hard && facts.together, boost_percent: facts.boost_percent, together: true }, now, rates) : [];
    // A chapter finished together may complete an achievement, even on a turn that pays nothing; paid in this transaction.
    const paidFruits = facts.complete && fruits ? fruits.achievements(storage, now, { level_id: facts.level_id, room_id: facts.room_id, together_level: facts.level_id }) : null;
    // The Fishing rod's catches in these turns (fishing.ts): paid once, with this claim's key.
    const fish = facts.fish !== undefined ? payFish(storage, facts.fish, roomFish(storage, facts.room_id), facts.accepted_at, now) : null, sold = fish?.earned ?? 0;
    if (!bank && turn.total === 0 && clears.length === 0 && fish === null) return ok({ schema_version: 1, earned: 0, balance: wallet.balance, turn, clears: [], ...(paidFruits ? { fruits: paidFruits } : {}) });
    prune(storage, wallet, now, rates);
    // Only a bank turn rolls for an item: never an after-bank, repeat or late turn.
    const item = bank && drops && itemRoll?.tier ? resolveItemBloom(itemRoll, drops.owned(storage), drops.catalog) : null;
    if (item && "item_id" in item) drops!.give(storage, item.item_id, now);
    const itemPollen = item && "pollen" in item ? item.pollen : 0;
    const earned = turn.total + total(clears) + itemPollen + sold;
    const receipt: Omit<PollenReceipt, "balance"> = { schema_version: 1, earned, turn, clears, ...(item ? { item_bloom: item } : {}), ...(fish ? { fish } : {}),
      ...(sunshineLeft !== null ? { sunshine_left: sunshineLeft } : {}), ...(paidFruits ? { fruits: paidFruits } : {}) };
    if (turn.total > 0 || bank || fish) insertClaim(storage, key, "turn", turn.total + itemPollen + sold, now, receipt,
      { room_id: facts.room_id, week: facts.week, level_id: facts.level_id, stage_id: facts.stage_id, role: facts.role, roll: roll.roll,
        ...(itemRoll ? { item_roll: itemRoll.roll } : {}), ...(item ? { item_tier: item.tier, ...("item_id" in item ? { item_id: item.item_id } : { item_pollen: item.pollen }) } : {}) });
    wallet.weeks[week] = state;
    wallet.balance += earned; wallet.earned += earned;
    save(storage, wallet, now, rates);
    return ok({ ...receipt, balance: wallet.balance });
  });
}

/** Stage receipts a room read carries (stageReceipts): at most this many, newest first. */
export const STAGE_RECEIPTS = 4;
/**
 * The newest stage pay receipts this wallet holds for one room, by the closing turn's recording hash, each with the
 * balance now: what a member's room read carries (player.ts authorizeRoom), so the member who did not play the closing
 * turn sees their stage pay with no request of its own. Reads only; a wallet with no tables, or a bad row, reads nothing.
 */
export function stageReceipts(storage: DurableObjectStorage, roomId: string, now: number, rates: Rates = RATES): Record<string, PollenReceipt> {
  const found: Record<string, PollenReceipt> = {};
  try {
    if (!present(storage)) return found;
    const prefix = turnClaimKey(roomId, "");
    const rows = storage.sql.exec<{ claim_key: string; data: string }>("SELECT claim_key,data FROM pollen_claims WHERE claim_key>=? AND claim_key<? AND json_extract(data,'$.receipt.turn.stage')=1 ORDER BY created_at DESC LIMIT ?",
      prefix, prefixEnd(prefix), STAGE_RECEIPTS).toArray();
    if (!rows.length) return found;
    const balance = current(storage, now, rates).balance;
    for (const row of rows) found[row.claim_key.slice(prefix.length)] = { ...(JSON.parse(row.data) as StoredClaim).receipt, balance };
  } catch { return {}; }
  return found;
}

/** What this room's catches have paid the player so far (fishing.ts FISH_PAY `game`). Read only for a stage with a catch. */
function roomFish(storage: DurableObjectStorage, roomId: string): number {
  const prefix = turnClaimKey(roomId, "");
  return storage.sql.exec<{ sold: number }>("SELECT TOTAL(json_extract(data,'$.receipt.fish.earned')) AS sold FROM pollen_claims WHERE claim_key>=? AND claim_key<?", prefix, prefixEnd(prefix)).one().sold;
}

/**
 * A solo run's one history line, `solo:<run>`: its repeat Pollen and what its catches sold for, `added` to what it
 * held. `data` is kept with it (the catches' receipt). A run that paid nothing is not listed (historyView).
 */
function soloLine(storage: DurableObjectStorage, run: string, levelId: string, added: number, now: number, data: Record<string, unknown> = {}): void {
  const key = `solo:${run}`, row = storage.sql.exec<{ amount: number; created_at: number; data: string }>("SELECT amount,created_at,data FROM pollen_claims WHERE claim_key=?", key).toArray()[0];
  storage.sql.exec("INSERT OR REPLACE INTO pollen_claims VALUES (?,'solo',?,?,?)", key, (row?.amount ?? 0) + added, added > 0 || !row ? now : row.created_at,
    JSON.stringify({ ...(row ? JSON.parse(row.data) as object : {}), ...data, detail: { level_id: levelId } }));
}

/** The finishes of one solo run whose answer its row keeps, newest last. */
const RUN_FINISHES = 16;

/**
 * Sells a solo run's catches with its finish claim (`finish`: the claim's own run id): the run's one row keeps what each finish was answered, so
 * the same finish sent again, however late, answers the same receipt, and the run finished again after a redo sells only what it adds.
 * `line`: the level, and the repeat Pollen this claim paid, which shares that row.
 */
export function creditSoloFish(storage: DurableObjectStorage, fish: SoloFish, finish: string, line: { level_id: string; repeat: number }, now: number, active: () => boolean, rates: Rates = RATES): Outcome<{ fish: FishReceipt; balance: number }> {
  return storage.transactionSync((): Outcome<{ fish: FishReceipt; balance: number }> => {
    if (!active()) return fail(404, "identity_absent");
    ensureTables(storage);
    const wallet = current(storage, now, rates);
    const row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_claims WHERE claim_key=?", `solo:${fish.game}`).toArray()[0];
    // `finish` and `fish` are the newest answer; a row an older server wrote holds only those.
    const kept = row ? JSON.parse(row.data) as { finish?: string; fish?: FishReceipt; answers?: [string, FishReceipt][] } : null;
    const answers = kept?.answers ?? (kept?.finish && kept.fish ? [[kept.finish, kept.fish] as [string, FishReceipt]] : []);
    const answered = answers.find(([id]) => id === finish);
    if (answered) return ok({ fish: answered[1], balance: wallet.balance });
    const paid = kept?.fish?.game ?? 0, sold = payFish(storage, Math.max(0, fish.worth - paid), paid, now, now);
    soloLine(storage, fish.game, line.level_id, sold.earned + line.repeat, now, { finish, fish: sold, answers: [...answers, [finish, sold]].slice(-RUN_FINISHES) });
    if (sold.earned > 0) { wallet.balance += sold.earned; wallet.earned += sold.earned; save(storage, wallet, now, rates); }
    return ok({ fish: sold, balance: wallet.balance });
  });
}

/** Credits a first clear (and a first Hard clear) once per chapter. Nothing new to pay writes nothing. */
export function creditClear(storage: DurableObjectStorage, claim: ClearClaim, now: number, active: () => boolean, rates: Rates = RATES, fruits?: FruitHooks): Outcome<PollenReceipt> {
  return storage.transactionSync((): Outcome<PollenReceipt> => {
    if (!active()) return fail(404, "identity_absent");
    if (chapterTier(claim.level_id, rates) === null) return fail(422, "unsupported_chapter");
    if (!count(claim.boost_percent, 0, boostPercent(2, rates))) return fail(400, "invalid_pollen_clear");
    const wallet = current(storage, now, rates);
    // A chapter finished together (a claim with Fruit hooks) may complete an achievement even when its clears were paid before.
    const moment = { level_id: claim.level_id, ...(claim.room_id ? { room_id: claim.room_id } : {}), together_level: claim.level_id };
    if (present(storage) && (claim.hard ? ["clear", "hardclear"] as const : ["clear"] as const).every(kind => claimed(storage, clearClaimKey(kind, claim.level_id)))) {
      const paidFruits = fruits ? fruits.achievements(storage, now, moment) : null;
      return ok({ schema_version: 1, earned: 0, balance: wallet.balance, clears: [], ...paidBy(storage, claim), ...(paidFruits ? { fruits: paidFruits } : {}) });
    }
    ensureTables(storage);
    const clears = payClears(storage, claim, now, rates);
    const earned = total(clears);
    wallet.balance += earned; wallet.earned += earned;
    save(storage, wallet, now, rates);
    const paidFruits = fruits ? fruits.achievements(storage, now, moment) : null;
    return ok({ schema_version: 1, earned, balance: wallet.balance, clears, ...(paidFruits ? { fruits: paidFruits } : {}) });
  });
}

/**
 * A solo first clear the app claims. A paid chapter needs Full Journey (the stored end; no provider
 * call), and a subscriber's room of one gets one subscriber's boost. Hard is never paid solo.
 */
export function creditSoloClear(storage: DurableObjectStorage, levelId: string, premium: boolean, now: number, active: () => boolean, rates: Rates = RATES, open = false): Outcome<PollenReceipt> {
  if (!active()) return fail(404, "identity_absent");
  const subscriber = fullJourneyUntil(storage) > now;
  // `open`: the player may play this paid level without a subscription (opened with Fruits, a gift or a tester).
  if (premium && !subscriber && !open) return fail(403, "full_journey_required");
  // A solo clear completes no achievement (they are all for playing together), so it gets no Fruit hooks.
  return creditClear(storage, { level_id: levelId, hard: false, boost_percent: boostPercent(Number(subscriber), rates) }, now, active, rates);
}

/**
 * The Pollen a repeat solo clear paid (player-stats.ts payRepeat, SOLO_REPEAT_XP): added to the balance and to lifetime earned, inside the
 * caller's transaction, once: the stats row counted the finish id once, which is what keeps a retry from paying twice. `line`: the run's history
 * line (soloLine), absent when the same claim sells catches, which carry it. Answers the balance after it.
 */
export function creditRepeatPollen(storage: DurableObjectStorage, amount: number, now: number, active: () => boolean, line?: { run: string; level_id: string }, rates: Rates = RATES): Outcome<number> {
  if (!active()) return fail(404, "identity_absent");
  if (!count(amount, 1)) return fail(400, "invalid_pollen_clear");
  ensureTables(storage);
  const wallet = current(storage, now, rates);
  wallet.balance += amount; wallet.earned += amount;
  // A player who only plays solo never credits a turn, so their old solo lines go here.
  prune(storage, wallet, now, rates);
  save(storage, wallet, now, rates);
  if (line) soloLine(storage, line.run, line.level_id, amount, now);
  return ok(wallet.balance);
}

/**
 * The player's Full Journey end as last noted (0 for none). It rides on the identity checks of
 * turns, creates and joins, so a wallet that fails its check reads as none here rather than
 * stopping play; its credits still stop until it is looked at.
 */
export function fullJourneyUntil(storage: DurableObjectStorage): number {
  try { return stored(storage)?.fj_until ?? 0; } catch { return 0; }
}

/**
 * Notes the Full Journey end RevenueCat reported. Writes only on a change, never makes a wallet just
 * to store 0, and never stops the identity check it rides on. Answers whether it wrote.
 */
export function noteFullJourney(storage: DurableObjectStorage, until: number, now: number, rates: Rates = RATES): boolean {
  if (!count(until, 0, MAX_TIME) || fullJourneyUntil(storage) === until || (until === 0 && !present(storage))) return false;
  try {
    storage.transactionSync(() => {
      ensureTables(storage);
      const wallet = current(storage, now, rates);
      wallet.fj_until = until;
      save(storage, wallet, now, rates);
    });
    return true;
  } catch { /* an unreadable wallet keeps its old value */ return false; }
}

/** GET /v1/pollen. Read only: a refill that is due shows without being written. */
export function walletView(storage: DurableObjectStorage, now: number, rates: Rates = RATES): WalletView {
  const wallet = current(storage, now, rates);
  return { schema_version: 1, balance: wallet.balance, earned: wallet.earned, bank: wallet.bank };
}

/**
 * GET /v1/pollen/history: the newest paid claims, newest first, every chapter's first clear and the bank's rules.
 * Reads the claim rows only (clear claims are never pruned, so a paid clear always shows).
 */
export function historyView(storage: DurableObjectStorage, now: number, rates: Rates = RATES): HistoryView {
  const first_clears: FirstClear[] = Object.entries({ ...rates.solo_chapters, ...rates.chapters }).map(([level_id, tier]) => ({ level_id, price: rates.tiers[tier].first_clear }));
  const bank: BankRules = { left: current(storage, now, rates).bank, refill: rates.bank.refill, cap: rates.bank.cap, tail: rates.tail.map(step => ({ pay: step.pay, turns: step.turns })) };
  if (!present(storage)) return { schema_version: 1, entries: [], first_clears, bank };
  // Pollen lines only: a Fruit line (currency.ts FRUIT_PREFIX) is listed by the Fruits history (fruit-ops.ts fruitHistory).
  const entries = storage.sql.exec<{ kind: string; amount: number; created_at: number; data: string }>("SELECT kind,amount,created_at,data FROM pollen_claims WHERE NOT (claim_key>=? AND claim_key<?) AND kind NOT IN ('energy','ability','fishday') AND (kind!='solo' OR amount>0) ORDER BY ROW_NUMBER() OVER (PARTITION BY kind='solo' ORDER BY created_at DESC, claim_key)>IIF(kind='solo',?,?), created_at DESC, claim_key LIMIT ?",
    FRUIT_PREFIX, prefixEnd(FRUIT_PREFIX), SOLO_HISTORY_SHARE, HISTORY_LIMIT - SOLO_HISTORY_SHARE, HISTORY_LIMIT).toArray().sort((a, b) => b.created_at - a.created_at).map(row => {
    const stored = JSON.parse(row.data) as StoredClaim;
    const detail = stored.detail ?? {};
    const entry: HistoryEntry = { kind: row.kind, amount: row.amount, at: row.created_at };
    for (const field of ["level_id", "stage_id", "role"] as const) if (typeof detail[field] === "string") entry[field] = detail[field] as string;
    const turn = row.kind === "turn" ? stored.receipt?.turn : undefined;
    if (turn) {
      if (turn.bonuses.length) entry.bonuses = turn.bonuses;
      if (turn.bloom > 1) entry.bloom = turn.bloom;
      if (turn.reason) entry.reason = turn.reason;
      if (turn.sunshine) entry.sunshine = turn.sunshine;
      if (turn.stage) entry.stage = true;
    }
    if (row.kind === "bundle" || row.kind === "bundlerefund") Object.assign(entry, receiptFields(detail));
    return entry;
  });
  const paid = new Map(storage.sql.exec<{ claim_key: string; amount: number }>("SELECT claim_key,amount FROM pollen_claims WHERE kind='clear'").toArray().map(row => [row.claim_key, row.amount]));
  for (const clear of first_clears) {
    const amount = paid.get(clearClaimKey("clear", clear.level_id));
    if (amount !== undefined) clear.paid = amount;
  }
  return { schema_version: 1, entries, first_clears, bank, ...purchaseLines(storage) };
}

/** A bundle or refund line's receipt fields, from what bundle-settle.ts kept with it. */
export function receiptFields(detail: Record<string, unknown>): { bundle?: string; order?: string; store?: "app_store"; usd_cents?: number } {
  // The ledger keeps the reference (claims.ts bundleRef); the receipt shows the store's own id, and names the App Store.
  const order = typeof detail.order === "string" ? detail.order : undefined;
  return { ...(typeof detail.bundle === "string" ? { bundle: detail.bundle } : {}), ...(order !== undefined ? { order: refId(order), ...(refStore(order) === "app_store" ? { store: "app_store" as const } : {}) } : {}),
    ...(typeof detail.usd_cents === "number" ? { usd_cents: detail.usd_cents } : {}) };
}

/**
 * The history's purchases part: each bundle and refund line, newest first, and the money spent with refunds
 * taken off (never below zero). A bundle is dated when it was bought on Play (a claim may land later), a
 * refund when it was taken back. Two reads of a primary key range; nothing for a player who never bought.
 */
export function purchaseLines(storage: DurableObjectStorage): { purchases?: PurchaseLine[]; spent_usd_cents?: number } {
  const lines = (["bundle", "bundlerefund"] as const).flatMap(kind => ledgerLines(storage, `${kind}:`, PURCHASE_READ).map(line => {
    const bought = line.detail.purchased_at;
    const at = kind === "bundle" && typeof bought === "number" && Number.isSafeInteger(bought) && bought > 0 ? bought : line.at;
    return { kind, amount: line.amount, at, ...receiptFields(line.detail) } satisfies PurchaseLine;
  }));
  if (lines.length === 0) return {};
  const spent = lines.reduce((sum, line) => sum + (line.kind === "bundle" ? 1 : -1) * Number(line.usd_cents ?? 0), 0);
  lines.sort((a, b) => b.at - a.at || (a.kind === b.kind ? 0 : a.kind === "bundlerefund" ? -1 : 1));
  return { purchases: lines.slice(0, PURCHASE_LIMIT), spent_usd_cents: Math.max(0, spent) };
}

/** The balance as of `now` (0 for a player who never earned). The caller owns the transaction. */
export function walletBalance(storage: DurableObjectStorage, now: number, rates: Rates = RATES): number {
  return current(storage, now, rates).balance;
}

/**
 * Takes `amount` from the balance, inside the caller's transaction, after the caller priced and
 * checked the spend (spend.ts charge). Lifetime earned is unchanged. Never takes the balance
 * below zero; the balance it leaves, or null when it would.
 */
export function payFromWallet(storage: DurableObjectStorage, amount: number, now: number, rates: Rates = RATES): number | null {
  const wallet = current(storage, now, rates);
  if (!count(amount, 1) || wallet.balance < amount) return null;
  wallet.balance -= amount;
  ensureTables(storage);
  save(storage, wallet, now, rates);
  return wallet.balance;
}

/** Whether the player's first clear of a chapter (any version, or a level it replaced) is on record: what unlocks a Special. */
export function chapterCleared(storage: DurableObjectStorage, levelId: string): boolean {
  return present(storage) && levelsOfPlace(levelId).some(level => claimed(storage, clearClaimKey("clear", level)) !== null);
}

/**
 * One line of the ledger that is not a turn or a clear (the monthly grant, its refunds): its claim key,
 * kind, signed amount and what to keep for checking it later.
 */
export type LedgerEntry = { key: string; kind: string; amount: number; detail: Record<string, unknown>; earns?: false };
/**
 * Pays (or, for a negative amount, takes back) each entry whose key is not in the ledger yet, inside
 * the caller's transaction; an entry already there changes nothing. The entries it applied.
 */
export function applyLedger(storage: DurableObjectStorage, entries: readonly LedgerEntry[], now: number, rates: Rates = RATES): LedgerEntry[] {
  const fresh = entries.filter(entry => !inLedger(storage, entry.key));
  if (fresh.length === 0) return [];
  ensureTables(storage);
  // Each line goes to its own currency's balance (currency.ts): a Fruit line to the purse, so a line in one currency
  // never writes the other's row. A gain adds to lifetime earned unless the entry says it was exchanged (`earns` false).
  const pollen = fresh.filter(entry => currencyOfKey(entry.key) === "pollen");
  for (const entry of fresh) insertClaim(storage, entry.key, entry.kind, entry.amount, now, { schema_version: 1, earned: Math.max(0, entry.amount), clears: [] }, entry.detail);
  for (const entry of fresh) if (currencyOfKey(entry.key) === "fruits") addToPurse(storage, "fruits", entry.amount, entry.earns !== false);
  if (pollen.length) {
    const wallet = current(storage, now, rates);
    for (const entry of pollen) {
      wallet.balance += entry.amount;
      if (entry.amount > 0 && entry.earns !== false) wallet.earned += entry.amount;
    }
    save(storage, wallet, now, rates);
  }
  return fresh;
}
/** The first key after every key that starts with `prefix`. */
export const prefixEnd = (prefix: string) => prefix.slice(0, -1) + String.fromCharCode(prefix.charCodeAt(prefix.length - 1) + 1);
/**
 * The ledger lines whose key starts with `prefix` ("grant:"), read as a range of the primary key so
 * no other line is scanned (for refunds of the grant). A Pollen prefix never reaches a Fruit line ("fruit:…").
 */
export function ledgerLines(storage: DurableObjectStorage, prefix: string, limit = 64): { key: string; amount: number; at: number; detail: Record<string, unknown> }[] {
  if (!present(storage) || prefix.length === 0) return [];
  return storage.sql.exec<{ claim_key: string; amount: number; created_at: number; data: string }>("SELECT claim_key,amount,created_at,data FROM pollen_claims WHERE claim_key>=? AND claim_key<? LIMIT ?", prefix, prefixEnd(prefix), limit).toArray()
    .map(row => ({ key: row.claim_key, amount: row.amount, at: row.created_at, detail: (JSON.parse(row.data) as StoredClaim).detail ?? {} }));
}
/** One ledger line by its exact key, or null. */
export function ledgerLine(storage: DurableObjectStorage, key: string): { key: string; amount: number; at: number; detail: Record<string, unknown> } | null {
  if (!present(storage)) return null;
  const row = storage.sql.exec<{ amount: number; created_at: number; data: string }>("SELECT amount,created_at,data FROM pollen_claims WHERE claim_key=?", key).toArray()[0];
  return row ? { key, amount: row.amount, at: row.created_at, detail: (JSON.parse(row.data) as StoredClaim).detail ?? {} } : null;
}
/** Lines of `kind` by when they landed, newest first (the Fruits history), skipping none of the prefix's range. */
export function newestLines(storage: DurableObjectStorage, prefix: string, limit: number): { key: string; kind: string; amount: number; at: number; detail: Record<string, unknown> }[] {
  if (!present(storage)) return [];
  return storage.sql.exec<{ claim_key: string; kind: string; amount: number; created_at: number; data: string }>("SELECT claim_key,kind,amount,created_at,data FROM pollen_claims WHERE claim_key>=? AND claim_key<? ORDER BY created_at DESC, claim_key LIMIT ?",
    prefix, prefixEnd(prefix), limit).toArray().map(row => ({ key: row.claim_key, kind: row.kind, amount: row.amount, at: row.created_at, detail: (JSON.parse(row.data) as StoredClaim).detail ?? {} }));
}
/** Removes a 0 Pollen line (a duel's energy spend, energy.ts, given back), inside the caller's transaction. Whether it was there. */
export function dropLedgerLine(storage: DurableObjectStorage, key: string): boolean {
  if (!present(storage)) return false;
  const row = claimed(storage, key);
  if (!row) return false;
  storage.sql.exec("DELETE FROM pollen_claims WHERE claim_key=? AND amount=0", key);
  return true;
}
/** Whether a ledger key is taken. */
export function inLedger(storage: DurableObjectStorage, key: string): boolean { return present(storage) && claimed(storage, key) !== null; }

/** Account erasure: the wallet and every claim go (wardrobe.ts drops the rest). A Player that never earned has nothing to drop. */
export function dropWallet(storage: DurableObjectStorage): void {
  for (const table of POLLEN_WALLET_TABLES) storage.sql.exec(`DROP TABLE IF EXISTS ${table.name}`);
  known.delete(storage);
  // The Fruit balance and the rest of the purse are the wallet's too.
  dropPurse(storage);
}

/** The tables as sqlite_master lists them (snapshot.ts refuses a Player that has them). */
export function isPollenPlayerTable(row: { name: string; sql: string }): boolean { return isLazyTable(POLLEN_PLAYER_TABLES, row); }
