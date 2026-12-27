import { FLAG_VARS, flags, gatedOn, type Reach, type ServerVars } from "../flags";
import { pollenSecret } from "./keys";
import { APP_STORE_BUNDLES_READY, APP_STORE_FRUIT_PACKS_READY, PLAY_FRUIT_PACKS_READY } from "./bundles";

/**
 * Which Pollen parts are on. Earning needs POLLEN_EARN and a usable POLLEN_SECRET (no turn is paid
 * without its bloom roll). The wardrobe needs earning: it shows the balance earning keeps, and Every
 * Hard comes from the Hard clears it records. The shop needs the wardrobe: what it sells is owned and
 * worn there, and a Special unlocks from the first clears earning records. Looks need only POLLEN_LOOKS.
 * Item blooms need the shop: a dropped item is one the shop sells. The monthly grant needs earning:
 * it pays into the same wallet. Refund checks need the shop, and bundles need refund checks, so bought
 * Pollen is never sold without a refund taking it back, and refunds keep being taken back after bundles stop.
 * Bundles sell per store: POLLEN_BUNDLES on Google Play, POLLEN_BUNDLES_APP_STORE on the App Store once its four
 * products are in bundles.json. Either one opens the claim route and the wallet read's `bundles` part. Settling
 * itself pays any counted production purchase from either store (bundle-provider.ts), so a purchase made just
 * before a store switches off is still paid by the next claim while either store sells, or by the daily refund
 * check for a player who bought a bundle before. A first-time buyer whose store switched off before the claim
 * landed waits until a store sells again (the same for Play). On iPhone the app also shows bundles only while the
 * server admits App Store subscribers (entitlement.ts storeCapability), so POLLEN_BUNDLES_APP_STORE sells there
 * only beside APP_STORE_ENTITLEMENTS_ENABLED.
 *
 * Fruits, energy and face cosmetics may be gated to newer apps (config.ts feature_min_version), so each takes a Reach
 * (flags.ts): the request's app, or LEDGER for bookkeeping no app sees. An older app gets what it got with the flag
 * off: no capability, no wallet part, no charge, no face field.
 */
export function earningOn(env: ServerVars): boolean { return flags.pollenEarn(env) && pollenSecret(env) !== null; }
/** Stage pay (STAGE_POLLEN) needs earning: a completed stage pays both members from the closing turn's facts, and the turn's own facts are frozen only then. */
export function stagePayOn(env: ServerVars): boolean { return earningOn(env) && flags.stagePollen(env); }
export function wardrobeOn(env: ServerVars): boolean { return earningOn(env) && flags.pollenWardrobe(env); }
export function shopOn(env: ServerVars): boolean { return wardrobeOn(env) && flags.pollenShop(env); }
/** Face cosmetics (FACE_SINGLES): need the wardrobe, which holds what is owned and the loadout beside the look; buying one needs the shop too. */
export function faceSinglesOn(env: ServerVars, reach: Reach): boolean { return wardrobeOn(env) && gatedOn(env, FLAG_VARS.faceSingles, reach); }
export function looksOn(env: ServerVars): boolean { return flags.pollenLooks(env); }
export function itemBloomsOn(env: ServerVars): boolean { return shopOn(env) && flags.pollenItemBlooms(env); }
export function grantOn(env: ServerVars): boolean { return earningOn(env) && flags.pollenGrant(env); }
/** The grant also pays on its own date from the Player's alarm and sends the monthly push (pollen/grant-alarm.ts). */
export function grantAlarmOn(env: ServerVars): boolean { return grantOn(env) && flags.pollenGrantAlarm(env); }
export function refundsOn(env: ServerVars): boolean { return shopOn(env) && flags.pollenRefunds(env); }
export function bundlesOn(env: ServerVars): boolean { return refundsOn(env) && flags.pollenBundles(env); }
export function appStoreBundlesOn(env: ServerVars): boolean { return refundsOn(env) && flags.pollenBundlesAppStore(env) && APP_STORE_BUNDLES_READY; }
/** Whether a turn's credit may drop an item: item blooms on, for an app offered the shop (routes.ts pollenShopClient). */
export function itemDropsOn(env: ServerVars, shopClient: boolean): boolean { return shopClient === true && itemBloomsOn(env); }
/** Bundles sell in at least one store: the claim route and the wallet read's `bundles` part. */
export function anyBundlesOn(env: ServerVars): boolean { return bundlesOn(env) || appStoreBundlesOn(env); }
/**
 * Fruits (pollen/fruits.ts) need the shop: Orchard items are sold and worn through it, and Fruits only buy what it sells.
 * Off, nothing Fruit is shown, paid or written; Fruit lines already kept are still taken back by a refund.
 */
export function fruitsOn(env: ServerVars, reach: Reach): boolean { return shopOn(env) && gatedOn(env, FLAG_VARS.fruits, reach); }
/** Fruit packs sell in a store while Fruits are on, that store's bundles sell, and its four Fruit products are set up (bundles.ts storeReady). */
export function fruitPacksOn(env: ServerVars, reach: Reach): boolean { return fruitsOn(env, reach) && bundlesOn(env) && PLAY_FRUIT_PACKS_READY; }
/** Opening a level with Fruits (pollen/level-unlocks.ts) needs Fruits, which it spends. */
export function levelUnlocksOn(env: ServerVars, reach: Reach): boolean { return fruitsOn(env, reach) && flags.levelUnlocks(env); }
/** Abilities (pollen/abilities.ts) are bought in the shop, so they need it. */
export function abilitiesOn(env: ServerVars): boolean { return shopOn(env) && flags.abilities(env); }
/** Items (pollen/items.ts) are bought with Fruits and Pollen, so they need Fruits. */
export function itemsOn(env: ServerVars, reach: Reach): boolean { return fruitsOn(env, reach) && flags.items(env); }
/** The second set of abilities (pollen/abilities.ts BACK_ITEMS), sold beside the first. */
export function backItemsOn(env: ServerVars): boolean { return abilitiesOn(env) && flags.backItems(env); }
/** The Fishing rod's catches pay (pollen/fishing.ts): in rooms with the stage, so they need stage pay, and solo with the finish claim. */
export function fishPayOn(env: ServerVars): boolean { return backItemsOn(env) && stagePayOn(env) && flags.fishPollen(env); }
/** Duel energy (pollen/energy.ts) needs duels, whose starts and joins spend it. Its Fruit refill also needs Fruits. */
export function energyOn(env: ServerVars, reach: Reach): boolean { return gatedOn(env, FLAG_VARS.energy, reach) && flags.duels(env) && flags.leaderboards(env); }
export function appStoreFruitPacksOn(env: ServerVars, reach: Reach): boolean { return fruitsOn(env, reach) && appStoreBundlesOn(env) && APP_STORE_FRUIT_PACKS_READY; }

/** What the wallet read carries: nothing more, the wardrobe (owned items and the look), or the wardrobe with the shop. */
export type WardrobeMode = "off" | "wardrobe" | "shop";
export function wardrobeMode(env: ServerVars): WardrobeMode { return shopOn(env) ? "shop" : wardrobeOn(env) ? "wardrobe" : "off"; }
