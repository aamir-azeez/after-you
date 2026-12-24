import raw from "../../../game/content/items.json";
import { fail, ok, type Outcome } from "../protocol";
import { purse, purseRow, setPurse, type Currency } from "./currency";

/**
 * Items the player holds a count of (name tags, whistles, sprout refills), in the player's own Player Durable Object.
 *
 * - The table is game/content/items.json, which the app ships too, so a new item is one row. Its prices go to the phone
 *   with the counts, so a price changed here applies without an app update.
 * - One purse row per item (currency.ts kind "item:<id>", balance the count, earned what was ever bought or given).
 *   No row yet reads as the item's `start`, so everyone, existing players too, starts with it and nothing is written
 *   until the first buy, use or gift.
 * - A gift (the table's `gifts`) is given once per player, marked by the purse row "gift:<id>".
 * Every function runs inside the caller's transaction.
 */
export type ItemDef = { id: string; name: string; plural: string; pictures: Record<string, string>; currency: Currency; prices: Record<string, number>; start: number };
export const ITEMS: readonly ItemDef[] = Object.freeze(raw.items as ItemDef[]);
export const GIFTS: Readonly<Record<string, Record<string, number>>> = Object.freeze(raw.gifts as Record<string, Record<string, number>>);
export const NAME_TAG = "name_tag", WHISTLE = "whistle", SPROUT_REFILL = "sprout_refill";
export const itemDef = (id: string): ItemDef | undefined => ITEMS.find(item => item.id === id);

/** `name_tag_cost` (the wallet read only): the tags the next display name change takes (name-price.ts nameTagCost). */
export type ItemsView = { schema_version: 1; counts: Record<string, number>; prices: Record<string, Record<string, number>>; name_tag_cost?: number };

export function itemCount(storage: DurableObjectStorage, id: string): number {
  return purseRow(storage, `item:${id}`)?.balance ?? itemDef(id)?.start ?? 0;
}
export function itemsView(storage: DurableObjectStorage): ItemsView {
  return { schema_version: 1, counts: Object.fromEntries(ITEMS.map(item => [item.id, itemCount(storage, item.id)])),
    prices: Object.fromEntries(ITEMS.map(item => [item.id, item.prices])) };
}
/** Adds `delta` (below 0 spends) to the count, which never goes below 0: false when too few are held. */
export function addItems(storage: DurableObjectStorage, id: string, delta: number): boolean {
  const next = itemCount(storage, id) + delta;
  if (next < 0) return false;
  setPurse(storage, `item:${id}`, { balance: next, earned: purse(storage, `item:${id}`).earned + Math.max(0, delta) });
  return true;
}
/** A spend id "<item>:<count>" as a pack the table sells, or null. */
export function itemPack(id: string): { item: ItemDef; count: number; price: number } | null {
  const [name, count = ""] = id.split(":"), item = itemDef(name);
  if (!item || !Object.hasOwn(item.prices, count)) return null;
  return { item, count: Number(count), price: item.prices[count] };
}
/** Gives `gift` once per player; a repeat changes nothing. */
export function giveGift(storage: DurableObjectStorage, gift: string): Outcome<ItemsView> {
  if (!Object.hasOwn(GIFTS, gift)) return fail(404, "unknown_item");
  if (!purseRow(storage, `gift:${gift}`)) {
    for (const [id, count] of Object.entries(GIFTS[gift])) addItems(storage, id, count);
    setPurse(storage, `gift:${gift}`, { balance: 1, earned: 0 });
  }
  return ok(itemsView(storage));
}
