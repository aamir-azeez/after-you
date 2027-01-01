import { HASH_PATTERN, IDEMPOTENCY_PATTERN, equalHash, fail, isObject, ok, type Outcome } from "../protocol";
import { POLLEN_SHOP_TABLES } from "../storage-schema";
import { CATALOG, isDefaultLook, itemCurrency, itemPrice, offeredItems, offeredPacks, offeredSets, ownedFaces, ownedUnlocks, setCurrency, setPieces, sold, readLook, validLook, type Catalog, type Look } from "./catalog";
import { DEFAULT_SLOTS, openSlots, slotsAllowed, validSlots } from "./reaction-loadout";
import { purse } from "./currency";
import { listedPersonality } from "../member-personality";
import { buySunshine, convertFruits, payFruits } from "./fruit-ops";
import { refillEnergy, useRefill, type EnergyView } from "./energy";
import { LEVEL_PRICES, unlockLevel } from "./level-unlocks";
import { ABILITY_RULES, ABILITY_SPEND_ID, MAX_XP, abilityLevels, spendAbility, type AbilityRules } from "./abilities";
import { FRUIT_SPEND_KINDS, ITEM_SPEND_KINDS, charge, quote, setCost, type SpendRequest } from "./spend";
import { SPROUT_REFILL, WHISTLE, addItems, giveGift, itemPack, itemsView, type ItemsView } from "./items";
import { chapterCleared, payFromWallet, walletBalance } from "./wallet";
import { boardSource, earnedItems, setEarned } from "./earned";

/**
 * The wardrobe, in the player's own Player Durable Object: what they own, what they wear, and the
 * receipts that make spending and wearing safe to send again. Wearing and the owned items need
 * POLLEN_WARDROBE; spending and the catalogue's prices need POLLEN_SHOP (features.ts).
 * Earned items (earned.ts) are owned too, beside what was bought or dropped.
 *
 * Storage (storage-schema.ts POLLEN_SHOP_TABLES), made by the first purchase or look:
 * - pollen_items: owned items and reaction packs, bought or dropped by an item bloom (source "bloom").
 *   Nothing owned is sold again (spend.ts), so a purchase can never charge twice for one thing,
 *   whatever arrives late or twice.
 * - pollen_ops: the newest receipts (MAX_REPEAT_OPS of the spends that can happen again, MAX_OPS of everything else), keyed by the phone's idempotency key, with the hash of
 *   the request that made each (the Worker's digest of its canonical body, as room operations).
 *   The same key and body answers the stored receipt and changes nothing; the same key with
 *   another body is 409 idempotency_key_reused.
 * - pollen_look: the look worn, the reaction slots beside it once saved (reaction-loadout.ts) and the
 *   revision they came from (the phone's clock, as display names), so an older equip that arrives after a
 *   newer one answers the current look.
 *
 * Every check and write of one spend or equip happens in one synchronous transaction: the caller
 * hashes the body first, and nothing here awaits.
 */
export type OpKey = { key: string; hash: string };
/**
 * A level unlock's terms for this spend (level-unlocks.ts): `fullJourney` the player has Full Journey now, `prices` the
 * price table (tests pass their own). Absent while LEVEL_UNLOCKS is off for the app, so kind "level" is refused.
 */
/** `player_level`: the level the gates check (PLAYER_LEVELS); absent, nothing is gated (flag off, or a tester). */
export type LevelTerms = { fullJourney: boolean; prices?: Readonly<Record<string, number>>; player_level?: number };
/** An ability step's terms (abilities.ts): `rules` the table (tests pass their own). Absent while ABILITIES_ENABLED is off, so kind "ability" is refused. */
export type AbilityTerms = { rules?: AbilityRules; player_level?: number };
/**
 * `balance` is always the Pollen balance. `currency`: what the spend cost, "fruits" for an Orchard item, a conversion or
 * Sunshine (absent on receipts kept before Fruits, read as Pollen), with `fruit_balance` after it; `pollen`: what a
 * conversion added; `sunshine_left`: the Sunshine turns a purchase gave. A level unlock ("level") names the level in `id`.
 */
export type SpendReceipt = { schema_version: 1; op: "spend"; kind: SpendRequest["kind"]; id: string; pieces: string[]; cost: number; balance: number;
  currency?: "pollen" | "fruits"; fruit_balance?: number; pollen?: number; sunshine_left?: number; energy?: EnergyView; items?: ItemsView };
export type LookState = { schema_version: 1; look: Look; revision: number; reactions?: string[] };
/** The ability worn on the pip's back (`<ability>:<level>`, "" for none) and the revision it was reported at, kept beside the look in its row. */
type BackState = { back: string; back_revision: number };
export type EquipReceipt = LookState & { op: "equip" };
/**
 * What GET /v1/pollen adds while the wardrobe is on: what is owned (bought, dropped or earned) and worn,
 * and `offered`, the items a phone may draw on any pip, its own and every friend's: every item the server
 * releases (sold or earned), with or without the shop. A phone draws nothing it was not offered
 * (game services/outfit.gd), so a narrower list hid a friend's Gold leaf or Daisy on an app older than
 * the shop. The game's Wardrobe lists an item the player does not own only while the shop is on.
 */
export type OwnedView = { items: string[]; packs: string[]; look: Look; look_revision: number; offered: string[] } & FaceView;
/**
 * While FACE_SINGLES is on: the reaction faces owned (bought, or in an owned pack), the slots (the saved ones, else
 * reaction-loadout.ts DEFAULT_SLOTS) and how many places are open. Older apps read past these fields.
 */
export type FaceView = { faces?: string[]; reactions?: string[]; reaction_slots?: number };
/**
 * What it adds beside that while the shop is on. `prices`, `sets` and `pack_price` come from the server's
 * catalogue, which decides what is sold and for how much, so a phone shows the price the spend checks.
 */
export type ShopView = { prices: Record<string, number>; offered_packs: string[]; pack_price: number; sets: Record<string, string[]>; unlocked: string[];
  /** While Fruits are on: the Orchard's prices in Fruits and its sets, apart from `prices` and `sets` so an older app never shows a Fruit price as Pollen. */
  fruit_prices?: Record<string, number>; fruit_sets?: Record<string, string[]>;
  /** What each Orchard set with a missing piece costs this player now (spend.ts set rule), the cost the spend checks. */
  fruit_set_costs?: Record<string, number> };
export type WardrobeView = OwnedView & ShopView;

const [ITEMS, OPS] = POLLEN_SHOP_TABLES;
export const MAX_OPS = 64;
/** The receipts of spends that charge again if sent as new (packs, uses, duel energy, Sunshine, conversions) are kept apart, so nothing else pushes them out. */
export const MAX_REPEAT_OPS = OPS.maxRows - MAX_OPS;
const REPEAT_KINDS: readonly SpendRequest["kind"][] = ["buy_item", "use_item", "energy", "sunshine", "convert"];
const REPEATS = `IFNULL(json_extract(data,'$.kind'),'') IN (${REPEAT_KINDS.map(kind => `'${kind}'`).join(",")})`;
/** How far ahead of the server's clock an equip revision may be (phones send milliseconds since 1970). */
export const MAX_LOOK_REVISION_AHEAD_MS = 24 * 3_600_000;

/** Whether the tables exist, read once per Player instance; a create or drop forgets the answer. */
const known = new WeakMap<DurableObjectStorage, boolean>();
function present(storage: DurableObjectStorage): boolean {
  let found = known.get(storage);
  if (found === undefined) {
    found = storage.sql.exec("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", ITEMS.name).toArray().length > 0;
    known.set(storage, found);
  }
  return found;
}
function ensureTables(storage: DurableObjectStorage): void {
  if (present(storage)) return;
  for (const table of POLLEN_SHOP_TABLES) storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  known.delete(storage);
}

/** Owned item and pack ids by kind: what was bought or dropped, and every earned item. */
function owned(storage: DurableObjectStorage): Map<string, string> {
  const result = present(storage) ? new Map(storage.sql.exec<{ item_id: string; kind: string }>("SELECT item_id,kind FROM pollen_items LIMIT ?", ITEMS.maxRows).toArray().map(row => [row.item_id, row.kind])) : new Map<string, string>();
  for (const id of earnedItems(storage)) result.set(id, "item");
  return result;
}

/**
 * The reaction faces the player owns, bought one at a time or in an owned pack, for the turn answers that check
 * faces (v2/face-packs.ts). Never throws, so it can never stop the turn it rides on; anything unreadable reads as none.
 */
export function ownedFaceIds(storage: DurableObjectStorage): string[] {
  try { return ownedFaces(owned(storage).keys()); } catch { return []; }
}
/** Which of `ids` (item or pack ids) the player owns, by one keyed read; earned items are never asked about. */
export function ownedAmong(storage: DurableObjectStorage, ids: readonly string[]): string[] {
  if (!ids.length || !present(storage)) return [];
  return storage.sql.exec<{ item_id: string }>(`SELECT item_id FROM pollen_items WHERE item_id IN (${ids.map(() => "?").join(",")})`, ...ids).toArray().map(row => row.item_id);
}
/** The item ids the player owns (not packs): what an item bloom may no longer drop. Read inside the credit's transaction. */
export function ownedItemIds(storage: DurableObjectStorage): ReadonlySet<string> {
  return new Set([...owned(storage)].filter(([, kind]) => kind === "item").map(([id]) => id));
}
/** Owns an item an item bloom dropped, inside the credit's transaction (pollen/item-blooms.ts). Never one already owned. */
export function addDroppedItem(storage: DurableObjectStorage, itemId: string, now: number): void {
  ensureTables(storage);
  storage.sql.exec("INSERT INTO pollen_items VALUES (?,?,?,?)", itemId, "item", "bloom", now);
}

function storedLook(storage: DurableObjectStorage, catalog: Catalog = CATALOG): LookState {
  const row = present(storage) ? storage.sql.exec<{ data: string }>("SELECT data FROM pollen_look WHERE id=1").toArray()[0] : undefined;
  if (row) {
    try {
      const value: unknown = JSON.parse(row.data);
      const look = isObject(value) && value.schema_version === 1 ? readLook(value.look, catalog) : undefined;
      if (look && isObject(value) && Number.isSafeInteger(value.revision)) {
        // Slots that no longer read keep the look and fall back to the default slots.
        const { reactions, back: _back, back_revision: _revision, talk: _talk, ...state } = value as LookState & Partial<BackState> & { talk?: string };
        return validSlots(reactions) ? { ...state, look, reactions } : { ...state, look };
      }
    } catch { /* an unreadable row reads as the default look */ }
  }
  return { schema_version: 1, look: {}, revision: 0 };
}

/**
 * The look the player wears, for the identity answers that carry it into rooms. Never throws, so
 * it can never stop the turn or join it rides on; anything unreadable is the default look.
 */
export function wornLook(storage: DurableObjectStorage, catalog: Catalog = CATALOG): Look {
  try { return storedLook(storage, catalog).look; } catch { return {}; }
}

/** The back part of the look row, or undefined while none was ever reported. */
function storedBack(storage: DurableObjectStorage): BackState | undefined {
  const row = present(storage) ? storage.sql.exec<{ data: string }>("SELECT data FROM pollen_look WHERE id=1").toArray()[0] : undefined;
  if (!row) return undefined;
  try {
    const value: unknown = JSON.parse(row.data);
    if (isObject(value) && typeof value.back === "string" && Number.isSafeInteger(value.back_revision)) return { back: value.back, back_revision: value.back_revision as number };
  } catch { /* an unreadable row has no back */ }
  return undefined;
}

/** The ability back item this player reported wearing ("<ability>:<level>"), or "". Never throws. */
export function wornBack(storage: DurableObjectStorage): string {
  try { return storedBack(storage)?.back ?? ""; } catch { return ""; }
}

/** How this player's pip talks, as last heard from their phone (member-personality.ts), kept in the look's row; undefined while never heard. Never throws. */
export function wornTalk(storage: DurableObjectStorage): string | undefined {
  try {
    const row = present(storage) ? storage.sql.exec<{ data: string }>("SELECT data FROM pollen_look WHERE id=1").toArray()[0] : undefined;
    const value: unknown = row ? JSON.parse(row.data) : undefined;
    return isObject(value) && listedPersonality(value.talk) ? value.talk : undefined;
  } catch { return undefined; }
}
const storedTalk = (storage: DurableObjectStorage): { talk?: string } => { const talk = wornTalk(storage); return talk === undefined ? {} : { talk }; };

/** Keeps `talk` when it is a listed one and not what is stored: one row write on a change, none otherwise. Never throws, so it can never stop the request it rides on. */
export function keepTalk(storage: DurableObjectStorage, talk: string | undefined): void {
  if (!listedPersonality(talk) || wornTalk(storage) === talk) return;
  try {
    storage.transactionSync(() => {
      ensureTables(storage);
      // The row as it stands, not as read here: a look this server doesn't know yet (after a rollback) stays theirs.
      const row = storage.sql.exec<{ data: string }>("SELECT data FROM pollen_look WHERE id=1").toArray()[0];
      const kept: unknown = row ? JSON.parse(row.data) : storedLook(storage);
      if (isObject(kept)) storage.sql.exec("INSERT OR REPLACE INTO pollen_look VALUES (1,?)", JSON.stringify({ ...kept, talk }));
    });
  } catch { /* the profile goes without it */ }
}

/** Whether `back` names a known ability at a level it has ("" is no pack). */
export function validBack(back: unknown, rules: AbilityRules = ABILITY_RULES): back is string {
  if (back === "") return true;
  if (typeof back !== "string" || !ABILITY_SPEND_ID.test(back)) return false;
  const [id, level] = back.split(":");
  return Object.hasOwn(rules.abilities, id) && Number(level) >= 1 && Number(level) <= rules.max_level;
}

/**
 * Reports the ability worn on the pip's back (POST /v1/pollen/back): shown to other players on the profile. The phone is the
 * only one that knows what is worn, so this keeps what it reports as long as the ability is owned at that level. A revision at
 * or under the stored one answers the stored value and writes nothing. Reporting none to a player who reported nothing writes nothing.
 */
export function setBack(storage: DurableObjectStorage, back: unknown, revision: unknown, now: number, active: () => boolean, rules: AbilityRules = ABILITY_RULES): Outcome<{ schema_version: 1; back: string; revision: number }> {
  if (!validBack(back, rules) || typeof revision !== "number" || !Number.isSafeInteger(revision) || revision < 1 || revision > now + MAX_LOOK_REVISION_AHEAD_MS) return fail(400, "invalid_pollen_back");
  return storage.transactionSync((): Outcome<{ schema_version: 1; back: string; revision: number }> => {
    if (!active()) return fail(404, "identity_absent");
    const prior = storedBack(storage);
    if (prior && revision <= prior.back_revision) return ok({ schema_version: 1, back: prior.back, revision: prior.back_revision });
    if (back !== "") {
      const [id, level] = back.split(":");
      if ((abilityLevels(storage)[id] ?? 0) < Number(level)) return fail(403, "not_owned");
    }
    if (!prior && back === "") return ok({ schema_version: 1, back, revision });
    const current = storedLook(storage);
    ensureTables(storage);
    const state = { schema_version: 1, look: current.look, revision: current.revision, ...(current.reactions === undefined ? {} : { reactions: current.reactions }), back, back_revision: revision };
    storage.sql.exec("INSERT OR REPLACE INTO pollen_look VALUES (1,?)", JSON.stringify({ ...state, ...storedTalk(storage) }));
    return ok({ schema_version: 1, back, revision });
  });
}

/** The stored receipt for `op`, 409 for the same key with another body, or null for a new key. */
function priorOp<T>(storage: DurableObjectStorage, op: OpKey): Outcome<T> | null {
  if (!present(storage)) return null;
  const row = storage.sql.exec<{ request_hash: string; data: string }>("SELECT request_hash,data FROM pollen_ops WHERE op_key=?", op.key).toArray()[0];
  if (!row) return null;
  return equalHash(row.request_hash, op.hash) ? ok(JSON.parse(row.data) as T) : fail(409, "idempotency_key_reused");
}
function saveOp(storage: DurableObjectStorage, op: OpKey, now: number, receipt: SpendReceipt | EquipReceipt): void {
  storage.sql.exec("INSERT INTO pollen_ops (op_key,request_hash,created_at,data) VALUES (?,?,?,?)", op.key, op.hash, now, JSON.stringify(receipt));
  // Only the newest of its sort stay. A forgotten key is a new request: harmless for what is bought once (never sold again) and for an equip (its revision).
  const repeats = receipt.op === "spend" && REPEAT_KINDS.includes(receipt.kind);
  storage.sql.exec(`DELETE FROM pollen_ops WHERE op_key IN (SELECT op_key FROM pollen_ops WHERE (${REPEATS})=? ORDER BY created_at DESC, op_key DESC LIMIT -1 OFFSET ?)`, Number(repeats), repeats ? MAX_REPEAT_OPS : MAX_OPS);
}
export function validOpKey(op: OpKey): boolean { return IDEMPOTENCY_PATTERN.test(op.key) && HASH_PATTERN.test(op.hash); }

/**
 * One purchase: priced from what the player owns now and what they cleared, checked against the
 * balance and the cost the phone showed (`expected`), then paid, owned and receipted together.
 * `active` re-checks the identity inside the transaction.
 */
export function spend(storage: DurableObjectStorage, op: OpKey, request: SpendRequest, expected: number, now: number, active: () => boolean, catalog: Catalog = CATALOG, fruits = false, levels: LevelTerms | null = null, abilities: AbilityTerms | null = null): Outcome<SpendReceipt> {
  if (!validOpKey(op)) return fail(400, "invalid_pollen_spend");
  return storage.transactionSync((): Outcome<SpendReceipt> => {
    if (!active()) return fail(404, "identity_absent");
    const prior = priorOp<SpendReceipt>(storage, op); if (prior) return prior;
    if (request.kind === "ability") return abilitySpend(storage, op, request, expected, now, fruits, abilities);
    if (ITEM_SPEND_KINDS.has(request.kind)) return itemSpend(storage, op, request, expected, now);
    if (FRUIT_SPEND_KINDS.has(request.kind)) return fruitSpend(storage, op, request, expected, now, fruits, levels);
    const items = owned(storage);
    // A face owned in a pack is owned: it is never sold again on its own.
    const quoted = quote(request, { owned: new Set([...items.keys(), ...ownedFaces(items.keys(), catalog)]), cleared: level => chapterCleared(storage, level) }, catalog, fruits);
    if (!quoted.ok) return quoted;
    const inFruits = quoted.value.currency === "fruits";
    const left = charge(quoted.value, inFruits ? purse(storage, "fruits").balance : walletBalance(storage, now), expected);
    if (!left.ok) return left;
    const paid = inFruits ? payFruits(storage, quoted.value.cost) : payFromWallet(storage, quoted.value.cost, now);
    if (paid === null || paid !== left.value) return fail(409, "pollen_price_changed");
    ensureTables(storage);
    for (const id of quoted.value.pieces) storage.sql.exec("INSERT INTO pollen_items VALUES (?,?,?,?)", id, request.kind === "pack" ? "pack" : "item", "bought", now);
    const receipt: SpendReceipt = { schema_version: 1, op: "spend", kind: request.kind, id: request.id, pieces: quoted.value.pieces, cost: quoted.value.cost,
      balance: inFruits ? walletBalance(storage, now) : paid, ...(inFruits ? { currency: "fruits" as const, fruit_balance: paid } : {}) };
    saveOp(storage, op, now, receipt);
    return ok(receipt);
  });
}

/**
 * Buying or upgrading an ability ("ability", `id` `<ability>:<level>`, `xp` the phone's count; abilities.ts), receipted like
 * any spend. Pollen or Fruits by the step's currency; `abilities` is absent while ABILITIES_ENABLED is off.
 */
function abilitySpend(storage: DurableObjectStorage, op: OpKey, request: SpendRequest, expected: number, now: number, fruits: boolean, abilities: AbilityTerms | null): Outcome<SpendReceipt> {
  if (!abilities) return fail(503, "abilities_disabled");
  if (!ABILITY_SPEND_ID.test(request.id) || request.xp !== undefined && !(Number.isSafeInteger(request.xp) && request.xp >= 0 && request.xp <= MAX_XP)) return fail(400, "invalid_pollen_spend");
  const [ability, level] = request.id.split(":");
  const done = spendAbility(storage, ability, Number(level), request.xp ?? 0, expected, now, fruits, abilities.rules ?? ABILITY_RULES, abilities.player_level);
  if (!done.ok) return done;
  const receipt: SpendReceipt = { schema_version: 1, op: "spend", kind: "ability", id: request.id, pieces: [], cost: done.value.cost, balance: done.value.balance, currency: done.value.currency,
    ...(done.value.fruit_balance !== undefined ? { fruit_balance: done.value.fruit_balance } : {}) };
  ensureTables(storage);
  saveOp(storage, op, now, receipt);
  return ok(receipt);
}

/**
 * Buying a pack of an item ("buy_item", `id` "<item>:<count>"), using one ("use_item", `id` the item; a sprout refill
 * also fills duel energy, a name tag is used by the rename itself) and a one-time gift ("item_gift", `id` the gift),
 * receipted like any spend (items.ts). The route lets these through only while items are on.
 */
function itemSpend(storage: DurableObjectStorage, op: OpKey, request: SpendRequest, expected: number, now: number): Outcome<SpendReceipt> {
  const base = { schema_version: 1 as const, op: "spend" as const, kind: request.kind, id: request.id, pieces: [], cost: 0 };
  let receipt: SpendReceipt;
  if (request.kind === "buy_item") {
    const pack = itemPack(request.id);
    if (!pack) return fail(404, "unknown_item");
    const inFruits = pack.item.currency === "fruits";
    const left = charge({ kind: "buy_item", id: request.id, pieces: [], full: pack.price, cost: pack.price, currency: pack.item.currency },
      inFruits ? purse(storage, "fruits").balance : walletBalance(storage, now), expected);
    if (!left.ok) return left;
    const paid = inFruits ? payFruits(storage, pack.price) : payFromWallet(storage, pack.price, now);
    if (paid === null) return fail(409, "pollen_price_changed");
    addItems(storage, pack.item.id, pack.count);
    receipt = { ...base, cost: pack.price, balance: walletBalance(storage, now), ...(inFruits ? { currency: "fruits" as const, fruit_balance: paid } : {}), items: itemsView(storage) };
  } else if (request.kind === "item_gift") {
    const given = giveGift(storage, request.id);
    if (!given.ok) return given;
    receipt = { ...base, balance: walletBalance(storage, now), items: given.value };
  } else if (request.id === SPROUT_REFILL) {
    const filled = useRefill(storage, now);
    if (!filled.ok) return filled;
    receipt = { ...base, balance: walletBalance(storage, now), energy: filled.value, items: itemsView(storage) };
  } else {
    if (request.id !== WHISTLE) return fail(400, "invalid_pollen_spend");
    if (!addItems(storage, WHISTLE, -1)) return fail(402, "items_short");
    receipt = { ...base, balance: walletBalance(storage, now), items: itemsView(storage) };
  }
  ensureTables(storage);
  saveOp(storage, op, now, receipt);
  return ok(receipt);
}

/**
 * Turning Fruits into Pollen ("convert", `id` the Fruit count), buying Sunshine ("sunshine"), refilling duel energy
 * ("energy") and opening a level ("level", `id` the level id), receipted like any spend (fruit-ops.ts, energy.ts, level-unlocks.ts).
 */
function fruitSpend(storage: DurableObjectStorage, op: OpKey, request: SpendRequest, expected: number, now: number, fruits: boolean, levels: LevelTerms | null): Outcome<SpendReceipt> {
  if (!fruits) return fail(503, "fruits_disabled");
  const base = { schema_version: 1 as const, op: "spend" as const, kind: request.kind, id: request.id, pieces: [], currency: "fruits" as const };
  let receipt: SpendReceipt;
  if (request.kind === "level") {
    if (!levels) return fail(503, "level_unlocks_disabled");
    const done = unlockLevel(storage, request.id, expected, now, levels.fullJourney, levels.prices ?? LEVEL_PRICES, levels.player_level);
    if (!done.ok) return done;
    receipt = { ...base, cost: done.value.cost, balance: walletBalance(storage, now), fruit_balance: done.value.fruit_balance };
  } else if (request.kind === "convert") {
    if (!/^[1-9][0-9]{0,6}$/.test(request.id)) return fail(400, "invalid_pollen_spend");
    const done = convertFruits(storage, op.key, Number(request.id), expected, now);
    if (!done.ok) return done;
    receipt = { ...base, cost: done.value.fruits, balance: done.value.balance, fruit_balance: done.value.fruit_balance, pollen: done.value.pollen };
  } else if (request.kind === "energy") {
    // A duel energy refill (energy.ts): fills the meter, only below its top.
    if (request.id !== "energy") return fail(400, "invalid_pollen_spend");
    const done = refillEnergy(storage, expected, now);
    if (!done.ok) return done;
    receipt = { ...base, cost: expected, balance: walletBalance(storage, now), fruit_balance: done.value.fruit_balance, energy: done.value.energy };
  } else {
    if (request.id !== "sunshine") return fail(400, "invalid_pollen_spend");
    const done = buySunshine(storage, expected);
    if (!done.ok) return done;
    receipt = { ...base, cost: expected, balance: walletBalance(storage, now), fruit_balance: done.value.fruit_balance, sunshine_left: done.value.sunshine_left };
  }
  ensureTables(storage);
  saveOp(storage, op, now, receipt);
  return ok(receipt);
}

/**
 * Wears `look`, with `reactions` the reaction slots to keep beside it (reaction-loadout.ts): every item in the look
 * and every face in the slots must be owned, in open places. A revision at or under the stored one answers the current
 * look and writes nothing, so a late or repeated equip never undoes a newer one. Without `reactions` (an app older than
 * the face items) the stored slots stay, and so does a worn resting face the look leaves out, since that app can not
 * show one. `faces`: FACE_SINGLES is on; off, an equip carrying slots is refused.
 */
export function equip(storage: DurableObjectStorage, op: OpKey, look: unknown, revision: number, now: number, active: () => boolean, catalog: Catalog = CATALOG, reactions?: unknown, faces = false): Outcome<EquipReceipt> {
  if (!validOpKey(op)) return fail(400, "invalid_pollen_equip");
  if (!validLook(look, catalog) || !Number.isSafeInteger(revision) || revision < 1 || revision > now + MAX_LOOK_REVISION_AHEAD_MS) return fail(400, "invalid_pollen_equip");
  if (reactions !== undefined && (!faces || !validSlots(reactions))) return fail(400, "invalid_pollen_equip");
  return storage.transactionSync((): Outcome<EquipReceipt> => {
    if (!active()) return fail(404, "identity_absent");
    const prior = priorOp<EquipReceipt>(storage, op); if (prior) return prior;
    const current = storedLook(storage, catalog);
    if (revision <= current.revision) return ok({ ...current, op: "equip" });
    const items = owned(storage);
    if (Object.values(look).some(id => items.get(id) !== "item")) return fail(403, "not_owned");
    if (reactions !== undefined && !slotsAllowed(reactions, new Set(ownedFaces(items.keys(), catalog)), ownedUnlocks(items.keys(), catalog))) return fail(403, "not_owned");
    const worn: Look = reactions === undefined && current.look.rest_face !== undefined && look.rest_face === undefined ? { ...look, rest_face: current.look.rest_face } : look;
    const slots = reactions ?? current.reactions;
    // The default look on a player who never bought anything stores nothing.
    if (!present(storage) && isDefaultLook(worn) && slots === undefined) return ok({ schema_version: 1, look: {}, revision, op: "equip" });
    ensureTables(storage);
    const state: LookState = { schema_version: 1, look: worn, revision, ...(slots === undefined ? {} : { reactions: slots }) };
    storage.sql.exec("INSERT OR REPLACE INTO pollen_look VALUES (1,?)", JSON.stringify({ ...state, ...storedBack(storage), ...storedTalk(storage) }));
    const receipt: EquipReceipt = { ...state, op: "equip" };
    saveOp(storage, op, now, receipt);
    return ok(receipt);
  });
}

/**
 * What a leaderboard gives the player now (earned.ts board source), delivered whole by the replay job.
 * An item no source gives any more comes off the look in the same transaction, at the same revision.
 * `active` re-checks the identity inside the transaction. Answers whether anything changed.
 */
export function noteBoardRewards(storage: DurableObjectStorage, board: string, items: readonly string[], seq: number, now: number, active: () => boolean, catalog: Catalog = CATALOG): Outcome<{ changed: boolean }> {
  return storage.transactionSync((): Outcome<{ changed: boolean }> => {
    if (!active()) return fail(404, "identity_absent");
    if (!setEarned(storage, boardSource(board), items, seq, now)) return ok({ changed: false });
    const current = storedLook(storage, catalog), mine = owned(storage);
    const kept = Object.fromEntries(Object.entries(current.look).filter(([, id]) => mine.get(id) === "item"));
    if (Object.keys(kept).length !== Object.keys(current.look).length) storage.sql.exec("INSERT OR REPLACE INTO pollen_look VALUES (1,?)", JSON.stringify({ ...({ ...current, look: kept } satisfies LookState), ...storedBack(storage), ...storedTalk(storage) }));
    return ok({ changed: true });
  });
}

/** GET /v1/pollen's wardrobe part: what is owned and worn, and with `shop` what is sold and for how much. Read only. */
export function wardrobeView(storage: DurableObjectStorage, shop: boolean, catalog: Catalog = CATALOG, fruits = false, faces = false): OwnedView | WardrobeView {
  const items = owned(storage), look = storedLook(storage, catalog);
  const base: OwnedView = { items: [...items].filter(([, kind]) => kind === "item").map(([id]) => id).sort(), packs: [...items].filter(([, kind]) => kind === "pack").map(([id]) => id).sort(),
    look: look.look, look_revision: look.revision, offered: offeredItems(catalog, fruits),
    ...(faces ? { faces: ownedFaces(items.keys(), catalog), reactions: [...look.reactions ?? DEFAULT_SLOTS], reaction_slots: openSlots(ownedUnlocks(items.keys(), catalog)) } : {}) };
  if (!shop) return base;
  // Each currency's prices and sets apart: `prices` and `sets` stay Pollen only, as older apps read them.
  const inPollen = (id: string) => itemCurrency(id, catalog) === "pollen", soldNow = offeredItems(catalog, fruits).filter(id => sold(id, catalog, fruits));
  const setsIn = (pollen: boolean) => Object.fromEntries(offeredSets(catalog, fruits).filter(set => (setCurrency(set, catalog) === "pollen") === pollen).map(set => [set, setPieces(set, catalog, fruits)]));
  const pricesIn = (pollen: boolean) => Object.fromEntries(soldNow.filter(id => inPollen(id) === pollen).map(id => [id, itemPrice(id, catalog)]));
  const unlocked = offeredItems(catalog, fruits).filter(id => catalog.items[id].unlock !== "" && chapterCleared(storage, catalog.items[id].unlock));
  // What each Orchard set costs this player now (its missing pieces, with the set rule), so the phone shows the price the spend checks.
  const fruitSets = fruits ? setsIn(false) : {};
  const setCosts = Object.fromEntries(Object.entries(fruitSets).flatMap(([set, pieces]) => {
    const missing = pieces.filter(id => !items.has(id));
    return missing.length ? [[set, setCost(missing.reduce((sum, id) => sum + itemPrice(id, catalog), 0), missing.length, catalog, "fruits")]] : [];
  }));
  return { ...base, prices: pricesIn(true), offered_packs: offeredPacks(catalog), pack_price: catalog.pack_price, sets: setsIn(true), unlocked,
    ...(fruits ? { fruit_prices: pricesIn(false), fruit_sets: fruitSets, fruit_set_costs: setCosts } : {}) };
}

/** Account erasure: owned items, receipts and the look go. */
export function dropWardrobe(storage: DurableObjectStorage): void {
  for (const table of POLLEN_SHOP_TABLES) storage.sql.exec(`DROP TABLE IF EXISTS ${table.name}`);
  known.delete(storage);
}
