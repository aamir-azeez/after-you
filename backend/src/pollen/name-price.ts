import { shownName, type DisplayNameFields } from "../display-names";

/**
 * The name change price (POLLEN-RULES.md "Prices": the first is free, then 1,000 each), worked out
 * from what the identity already holds. Pure: no storage. Only while the shop is on; with it off
 * every name stays free and nothing here is counted.
 *
 * Always free:
 * - going anonymous (null), and saving the name already set;
 * - the first name, and the first change after it (`display_name_sets` below 2);
 * - the first change after a moderator cleared the name: their lock has passed but is still noted
 *   (applyDisplayName drops it with the change);
 * - a change while the stored name no longer passes the rules or the block list (the filter refused it).
 *
 * A player named before the shop was on counts as one name set, so their next change is free.
 */
export const NAME_CHANGE_PRICE = 1000;
export const MAX_COUNTED_SETS = 2;

function setsSoFar(fields: DisplayNameFields): number {
  return fields.display_name_sets ?? (fields.display_name !== undefined ? 1 : 0);
}

/** What the next change to another name costs: the wallet read shows it beside Save. */
export function nextNamePrice(fields: DisplayNameFields, now: number): number {
  if (fields.display_name_locked_until !== undefined && fields.display_name_locked_until <= now) return 0;
  if (fields.display_name !== undefined && shownName(fields.display_name) === null) return 0;
  return setsSoFar(fields) < MAX_COUNTED_SETS ? 0 : NAME_CHANGE_PRICE;
}

/**
 * What the change after the next one would cost, once the next change to another name goes through
 * (the wallet read sends it as `name_price_next`). The app says "free this time" only when the next
 * change is free and this one is not: a first name (and the free change after it) would mislead.
 */
export function nextNamePriceAfter(fields: DisplayNameFields, now: number): number {
  const after: DisplayNameFields = {};
  countNameSet(after, fields);
  return nextNamePrice(after, now);
}

/** What setting `name` costs now. */
export function namePrice(fields: DisplayNameFields, name: string | null, now: number): number {
  return name === null || name === (fields.display_name ?? null) ? 0 : nextNamePrice(fields, now);
}

/**
 * The price in name tags (items.ts), for an app that pays with them: a rename costs one. The first name never does,
 * nor does a change after a moderator's lock passed or away from a name the filter now refuses.
 */
export function nameTagCost(fields: DisplayNameFields, name: string | null, now: number): number {
  if (name === null || name === (fields.display_name ?? null) || setsSoFar(fields) < 1) return 0;
  if (fields.display_name_locked_until !== undefined && fields.display_name_locked_until <= now) return 0;
  return fields.display_name !== undefined && shownName(fields.display_name) === null ? 0 : 1;
}
/** The same for a username: picking the first one is free, each rename after it costs one name tag. */
export function usernameTagCost(fields: { username?: string; display_name_locked_until?: number }, now: number): number {
  if (fields.username === undefined) return 0;
  return fields.display_name_locked_until !== undefined && fields.display_name_locked_until <= now ? 0 : 1;
}

/** Counts one more name set, after a change to another non-null name went through. */
export function countNameSet(fields: DisplayNameFields, before: DisplayNameFields): void {
  fields.display_name_sets = Math.min(MAX_COUNTED_SETS, setsSoFar(before) + 1);
}

/**
 * The same rule for usernames (usernames.ts), counted on their own so the first username (the one every player
 * picks when usernames arrive) is free whatever display names they had: the first and the first change after it
 * are free, then NAME_CHANGE_PRICE; the first change after a moderator's lock has passed is free; capitals alone
 * are always free (the caller never prices them).
 */
export function nextUsernamePrice(fields: { username_sets?: number; display_name_locked_until?: number }, now: number): number {
  if (fields.display_name_locked_until !== undefined && fields.display_name_locked_until <= now) return 0;
  return (fields.username_sets ?? 0) < MAX_COUNTED_SETS ? 0 : NAME_CHANGE_PRICE;
}

/** What the username change after the next one costs, once the next one goes through. */
export function nextUsernamePriceAfter(fields: { username_sets?: number }, now: number): number {
  return nextUsernamePrice({ username_sets: Math.min(MAX_COUNTED_SETS, (fields.username_sets ?? 0) + 1) }, now);
}

/**
 * What one Save on the names page costs (usernames.ts), in Pollen or, for an app that pays with them, in name tags:
 * a new username is priced as one, its display name included; a display name changed alone is priced as a display
 * name (`display` null when it stays). display_name_prompt.gd names_priced makes the same choice on the phone.
 */
export function renameCost(fields: DisplayNameFields & { username?: string; username_sets?: number }, newUsername: boolean, display: string | null, now: number, tags = false): number {
  if (newUsername) return tags ? usernameTagCost(fields, now) : nextUsernamePrice(fields, now);
  return tags ? nameTagCost(fields, display, now) : namePrice(fields, display, now);
}
