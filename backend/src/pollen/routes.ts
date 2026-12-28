import { ApiError, HASH_PATTERN, IDEMPOTENCY_PATTERN, ID_PATTERN, boundedJson, canonicalJson, digest, isObject, unwrap, type Outcome } from "../protocol";
import { LEDGER, flags, type Reach, type ServerVars } from "../flags";
import { tallyOf } from "../player-stats";
import { bearerDigest } from "../http";
import { stagePayOn, abilitiesOn, itemsOn, anyBundlesOn, appStoreBundlesOn, appStoreFruitPacksOn, bundlesOn, earningOn, energyOn, fruitPacksOn, fruitsOn, grantOn, itemBloomsOn, levelUnlocksOn, shopOn, wardrobeMode, wardrobeOn, type WardrobeMode } from "./features";
import { soloFish } from "./fishing";
import { LEVEL_ID_PATTERN } from "./level-unlocks";
import { SPROUT_REFILL } from "./items";
import { ABILITY_SPEND_ID, MAX_XP } from "./abilities";
import { ITEM_ID_PATTERN, featuredCodeFor, offeredTagFor, type Look } from "./catalog";
import { withoutFaces } from "./reaction-loadout";
import { servedFaceVersion } from "../v2/face-packs";
import { FACE_SINGLES_VERSION } from "../v2/end-reactions";
import { CHAPTERS, levelStages, paid } from "../v2/chapters";
import type { Entitlement } from "../entitlement";
import { partnerFacts, type PollenMember, type TurnFacts } from "./turn-facts";
import type { HistoryView, PollenReceipt, WalletView } from "./wallet";
import type { GrantHint } from "./grant";
import { clientHeader, clientReach, compareVersions } from "../app-status";
import { parseVersion, type Version } from "../config";
import { FRUIT_SPEND_KINDS, ITEM_SPEND_KINDS } from "./spend";

/**
 * The Worker's side of Pollen (POLLEN_EARN). Everything here is absent while the flag is off: no
 * capability, no member value into rooms, no credit after a turn, and the /v1/pollen routes answer
 * 503 before any body or object is read.
 *
 * Cost on the Free plan: one Player request (creditTurn) after each accepted standalone turn, one
 * more to the partner's Player on the turn that finishes a chapter together, and none on reads:
 * GET /v1/pollen and its history ride on auth()'s own Player call (authorizeWallet). While the grant
 * is on, that call itself reads RevenueCat when an instalment is due (a subrequest, about once a month
 * per subscriber) and asks PollenClaims once per subscription new to the player (grant-settle.ts). A
 * subscriber whose Full Journey end was never noted starts through the phone's hint (grantHint): at most
 * one subrequest a day while it says it has Full Journey, one per ten minutes right after a purchase, and
 * one ever for a player on an app older than POLLEN_GRANT_HINT_MIN_VERSION, which never says.
 *
 * Bundles (POLLEN_BUNDLES on Google Play, POLLEN_BUNDLES_APP_STORE on the App Store): POST /v1/pollen/bundle-claims costs auth()'s Player call, one more Player call
 * that reads RevenueCat itself (a subrequest), and one PollenClaims request only when RevenueCat lists a
 * purchase new to the player. The daily refund check (POLLEN_REFUNDS, which bundles need and which stays on
 * after they stop selling) is a subrequest inside the wallet read's own Player call, only for a player who
 * bought a bundle, plus that PollenClaims request when a new purchase shows up. Each RevenueCat read is two subrequests made
 * at once, the production and sandbox lists (bundle-provider.ts readBundles).
 */
export const POLLEN_HEADER = "X-AfterYou-Pollen";
export const POLLEN_VERSION = 1;
export const POLLEN_PATH = "/v1/pollen";
export const POLLEN_HISTORY_PATH = "/v1/pollen/history";
export const TURN_CLAIMS_PATH = "/v1/pollen/turn-claims";
export const CLEAR_CLAIMS_PATH = "/v1/pollen/clear-claims";
export const SPEND_PATH = "/v1/pollen/spend";
export const EQUIP_PATH = "/v1/pollen/equip";
/** POST {schema_version: 1, revision, back}: the ability worn on the pip's back ("<ability>:<level>" or ""), shown on the player's profile (wardrobe.ts setBack). */
export const BACK_PATH = "/v1/pollen/back";
export const BUNDLE_CLAIMS_PATH = "/v1/pollen/bundle-claims";
/** The capability version of the wardrobe (equip, owned items and the look on the wallet read, earned items). */
export const WARDROBE_VERSION = 1;
/** The capability version of the shop (spend, prices and the catalogue on the wallet read, and the name change price). Always sent with the wardrobe's. */
export const SHOP_VERSION = 1;
/** The capability version of item blooms (the receipt's `item_bloom`), so a phone publishes their odds only while they drop. */
export const ITEM_BLOOMS_VERSION = 1;
/** The clear-claims request may carry the phone's solo tally (player-stats.ts noteTally); offered while PLAYER_STATS is on. */
export const SOLO_TALLY_VERSION = 1;
/** The capability that tells a phone SOLO_REPEAT_XP is on: only then does it send a `finish` id with a solo clear claim. */
export const SOLO_REPEAT_VERSION = 1;
/** The capability version of the monthly grant (the wallet read's `grant`), so a phone shows it only while it pays. */
export const GRANT_VERSION = 1;
/** The capability version of Pollen bundles (the claim route and the wallet read's `bundles`), so a phone sells them only while they pay. */
export const BUNDLES_VERSION = 1;
/** The same for the App Store's bundles, which switch on by themselves: an iPhone sells bundles only while this is sent. */
export const APP_STORE_BUNDLES_VERSION = 1;
/** Fruits (the wallet read's `fruits`, Orchard prices, converting, Sunshine, achievements), so a phone shows them only while they are on. */
export const FRUITS_VERSION = 1;
/** Fruit packs per store (Play, and the App Store's own field), each only once that store's Fruit products are set up. */
export const FRUIT_PACKS_VERSION = 1;
/** Claims one request may carry; each costs a Room read and a Player credit. */
export const MAX_CLAIMS_PER_REQUEST = 4;
/** A Full Journey with no end (a lifetime unlock): the latest time a Date holds. */
export const NO_END = 8_640_000_000_000_000;

/** The turn reply's `pollen` field: the credit's receipt, or `pending` when it did not land (the phone claims it later). */
/**
 * A turn reply's `pollen`: the credit's receipt, `pending` when it did not land (the phone claims it), or, while stage pay
 * is on, `stage_pay` for a turn that pays nothing itself (only a stage's closing turn freezes facts), so the phone neither
 * claims it nor shows a line, and knows the stage's pay comes on its stage cleared card.
 */
export type PollenReply = PollenReceipt | { schema_version: 1; pending: true } | { schema_version: 1; stage_pay: true };

/**
 * The oldest app that draws Pollen replies right. 0.7.2 lays out the Pollen line after a turn wrongly
 * (one letter per line, repeated or missing), so an older app, or a request naming no version
 * (X-AfterYou-Client, app-status.ts: builds before 0.6.2, tools), is answered as if earning were off:
 * no capability, no `pollen` on a turn and no receipts on claims. Its turns are still credited, and
 * the balance shows once the phone updates. A code constant, since that build stays broken for good.
 */
export const POLLEN_REPLY_MIN_VERSION = "0.7.3";
const REPLY_MINIMUM = parseVersion(POLLEN_REPLY_MIN_VERSION) as Version;
/** Whether the request names an app at POLLEN_REPLY_MIN_VERSION or newer, read as the update gate reads it. */
export function pollenReplyClient(request: Request): boolean {
  const client = clientHeader(request);
  return client !== null && compareVersions(client.version, REPLY_MINIMUM) >= 0;
}
/**
 * The oldest app the shop is offered to (owner, 2026-10-31): spending, prices, the name change price, item drops and
 * bundles in either store. 0.7.4 on Android and 0.7.3 on iPhone keep earning and the Wardrobe, and never see a price:
 * no shop, item bloom or bundle capability, a wallet read without the shop or the name price (so a paid name change
 * is refused, as from any phone that shows no price), no item dropped on their turns, and 503 on spending and bundle
 * claims. A request naming no version counts as older. A code
 * constant, like POLLEN_REPLY_MIN_VERSION.
 */
export const POLLEN_SHOP_MIN_VERSION = "0.7.5";
const SHOP_MINIMUM = parseVersion(POLLEN_SHOP_MIN_VERSION) as Version;
/** Whether the request names an app at POLLEN_SHOP_MIN_VERSION or newer. */
export function pollenShopClient(request: Request): boolean {
  const client = clientHeader(request);
  return client !== null && compareVersions(client.version, SHOP_MINIMUM) >= 0;
}
/**
 * The wallet read's word on Full Journey for the monthly grant (grant.ts GrantHint): X-AfterYou-Full-Journey
 * is "1" from a phone whose store says it has Full Journey, and "bought" on the read right after a purchase or
 * restore. An app older than POLLEN_GRANT_HINT_MIN_VERSION (or one naming no version) never sends it, so its
 * read counts as "legacy". The header only allows a bounded read; it never pays anything by itself.
 */
export const FULL_JOURNEY_HEADER = "X-AfterYou-Full-Journey";
export const POLLEN_GRANT_HINT_MIN_VERSION = "0.7.9";
const HINT_MINIMUM = parseVersion(POLLEN_GRANT_HINT_MIN_VERSION) as Version;
export function grantHint(request: Request): GrantHint {
  const said = request.headers.get(FULL_JOURNEY_HEADER);
  if (said === "1") return "held";
  if (said === "bought") return "bought";
  const client = clientHeader(request);
  return client === null || compareVersions(client.version, HINT_MINIMUM) < 0 ? "legacy" : "none";
}
/** What the wallet read carries for this request (features.ts wardrobeMode): an app older than the shop's gets the wardrobe without it. */
export function walletMode(request: Request, env: ServerVars): WardrobeMode {
  const mode = wardrobeMode(env);
  return mode === "shop" && !pollenShopClient(request) ? "wardrobe" : mode;
}
/** The phone asked for Pollen (capability and turns) and draws it right. */
export function pollenWanted(request: Request): boolean { return request.headers.get(POLLEN_HEADER) === "1" && pollenReplyClient(request); }
/** Earning works only with the flag on and a usable POLLEN_SECRET (no turn is paid without its bloom roll). */
export function pollenEarning(env: ServerVars): boolean { return earningOn(env); }
/** The capability field for GET /v2/capabilities: empty unless the client asked while earning works. */
export function pollenCapability(request: Request, env: ServerVars): { pollen_version?: number; pollen_wardrobe_version?: number; pollen_offered_tag?: string; pollen_shop_version?: number; pollen_item_blooms_version?: number; pollen_solo_tally_version?: number; pollen_solo_repeat_version?: number; pollen_featured_code?: number; pollen_grant_version?: number; pollen_bundles_version?: number; pollen_app_store_bundles_version?: number;
  pollen_fruits_version?: number; pollen_fruit_packs_version?: number; pollen_app_store_fruit_packs_version?: number } {
  if (!pollenWanted(request) || !pollenEarning(env)) return {};
  const reach = clientReach(request), shop = pollenShopClient(request), fruits = shop && fruitsOn(env, reach);
  return { pollen_version: POLLEN_VERSION, ...(wardrobeOn(env) ? { pollen_wardrobe_version: WARDROBE_VERSION, pollen_offered_tag: offeredTagFor(env, fruits, reach) } : {}), ...(shop && shopOn(env) ? { pollen_shop_version: SHOP_VERSION, ...featuredCapability(env, reach) } : {}),
    ...(shop && itemBloomsOn(env) ? { pollen_item_blooms_version: ITEM_BLOOMS_VERSION } : {}), ...(grantOn(env) ? { pollen_grant_version: GRANT_VERSION } : {}), ...(flags.playerStats(env) ? { pollen_solo_tally_version: SOLO_TALLY_VERSION } : {}),
    ...(flags.playerStats(env) && flags.playerLevels(env) && flags.soloRepeatXp(env) ? { pollen_solo_repeat_version: SOLO_REPEAT_VERSION } : {}),
    ...(shop && bundlesOn(env) ? { pollen_bundles_version: BUNDLES_VERSION } : {}), ...(shop && appStoreBundlesOn(env) ? { pollen_app_store_bundles_version: APP_STORE_BUNDLES_VERSION } : {}),
    ...(fruits ? { pollen_fruits_version: FRUITS_VERSION } : {}), ...(shop && fruitPacksOn(env, reach) ? { pollen_fruit_packs_version: FRUIT_PACKS_VERSION } : {}),
    ...(shop && appStoreFruitPacksOn(env, reach) ? { pollen_app_store_fruit_packs_version: FRUIT_PACKS_VERSION } : {}) };
}
/**
 * The shop's featured item (CONFIG `cosmetics_featured`, pollen/catalog.ts featuredItem) by its code, beside the shop's
 * capability: no field when CONFIG names none or an item not sold for Pollen now, and the phone keeps its own weekly
 * pick. Read from CONFIG with the capabilities the phone reads anyway, so changing it costs no request.
 */
function featuredCapability(env: ServerVars, reach: Reach): { pollen_featured_code?: number } {
  const code = featuredCodeFor(env, reach);
  return code === undefined ? {} : { pollen_featured_code: code };
}
/** Whether this request's wallet read carries duel energy (features.ts energyOn): any app that asks for Pollen while ENERGY is on for it; older apps ignore it. */
export function energyFor(request: Request, env: ServerVars): boolean { return energyOn(env, clientReach(request)); }
/** Whether this request's wallet read carries the Fruit level prices and unlocks (features.ts levelUnlocksOn), for an app offered the shop. */
export function levelsFor(request: Request, env: ServerVars): boolean { return pollenShopClient(request) && levelUnlocksOn(env, clientReach(request)); }
/** Whether this request's wallet read carries the abilities part (features.ts abilitiesOn), for an app offered the shop. */
export function abilitiesFor(request: Request, env: ServerVars): boolean { return pollenShopClient(request) && abilitiesOn(env); }
/** The phone draws items (name tags, whistles, sprout refills). An app that never says so gets the replies it always got. */
export const ITEMS_HEADER = "X-AfterYou-Items";
/** Whether this request gets items (features.ts itemsOn), for an app offered the shop that says it draws them. */
export function itemsFor(request: Request, env: ServerVars): boolean { return request.headers.get(ITEMS_HEADER) === "1" && pollenShopClient(request) && itemsOn(env, clientReach(request)); }
/** Whether this request gets Fruits (features.ts fruitsOn), for an app offered the shop. */
export function fruitsFor(request: Request, env: ServerVars): boolean { return pollenShopClient(request) && fruitsOn(env, clientReach(request)); }
/**
 * A credit's receipt for the app that asked: an app Fruits are off for gets no `fruits` part (achievements are paid as
 * bookkeeping whatever app sent the turn, player.ts fruitHooks), so its reply is the one it got with FRUITS off.
 */
export function receiptFor<T extends object>(request: Request, env: ServerVars, receipt: T): T {
  return "fruits" in receipt && !fruitsFor(request, env) ? (({ fruits: _, ...rest }) => rest as T)(receipt as T & { fruits?: unknown }) : receipt;
}

const TURN_ROUTE = /^\/v2\/rooms\/[A-Za-z0-9_-]{22}\/turns$/;
/** A standalone turn POST while the flag is on: auth() then reads the player's Full Journey end with the room check. */
export function pollenTurnRoute(request: Request, path: string, env: ServerVars): boolean {
  return request.method === "POST" && TURN_ROUTE.test(path) && pollenEarning(env);
}
const ROOM_READ = /^\/v2\/rooms\/[A-Za-z0-9_-]{22}$/;
/** A room read by a phone that asks for Pollen while stage pay is on: auth() then also reads the member's stage receipts for the room (wallet.ts stageReceipts). */
export function pollenStagesRoute(request: Request, path: string, env: ServerVars): boolean {
  return request.method === "GET" && ROOM_READ.test(path) && stagePayOn(env) && pollenWanted(request);
}
/** What a room read carries beside it for stage pay: `stages` by closing turn hash, each receipt as this app may see it; every stage-pay room read carries it, so its presence says stage pay is on. */
export function stagesReply(request: Request, env: ServerVars, stages: Record<string, PollenReceipt>): { schema_version: 1; stages: Record<string, PollenReceipt> } {
  return { schema_version: 1, stages: Object.fromEntries(Object.entries(stages).map(([hash, receipt]) => [hash, receiptFor(request, env, receipt)])) };
}
/** Create and join while the flag is on: auth() reads the Full Journey end with the device check, to copy into the room. */
export function pollenMemberRoute(request: Request, path: string, env: ServerVars): boolean {
  return request.method === "POST" && (path === "/v2/rooms" || path === "/v2/rooms/join") && pollenEarning(env);
}
/** The wallet reads, whose answer auth() takes from its own Player call; null for any other route. While the wardrobe is on, the wallet read also carries it (features.ts wardrobeMode). */
export function pollenAuthView(request: Request, path: string, env: ServerVars): "wallet" | "history" | null {
  if (request.method !== "GET" || !pollenEarning(env)) return null;
  return path === POLLEN_PATH ? "wallet" : path === POLLEN_HISTORY_PATH ? "history" : null;
}
/** The member value a Player answer carries, when it carries one. */
export function pollenMember(answer: { fj_until?: number }): PollenMember | undefined {
  return typeof answer.fj_until === "number" ? { fj_until: answer.fj_until } : undefined;
}

/** Whether a path is a Pollen route: only while earning works; otherwise it falls through to 404 as before. */
export function pollenRoute(path: string, env: ServerVars): boolean {
  return (path === POLLEN_PATH || path.startsWith(POLLEN_PATH + "/")) && pollenEarning(env);
}

/**
 * Runs a provider check and answers it with the Full Journey end to note for the checked player
 * (paidUntil), or undefined when `wanted` is false (earning is off, or the check was another player's).
 */
export async function checkedWithEnd<T extends Entitlement | null>(check: (onGrant: (until: number) => void) => Promise<T>, wanted: boolean): Promise<{ access: T; until: number | undefined }> {
  let until: number | undefined;
  const access = await check(value => { until = value; });
  return { access, until: wanted && access !== null ? paidUntil(access, until) : undefined };
}

/**
 * The Full Journey end a provider check reported, to note on the player and copy into rooms:
 * the end of the paid period (NO_END for a lifetime unlock), 0 when RevenueCat verified no access,
 * undefined when it says nothing about paid access (unavailable, unconfigured, a tester or review grant, or a
 * tester's switch, which leaves the wallet on the real purchase while rooms copy no boost: player.ts roomFullJourneyUntil).
 */
export function paidUntil(access: Entitlement, until: number | undefined): number | undefined {
  if (access.status !== "verified" || access.access_source === "tester_switched_off") return undefined;
  if (!access.full_journey) return 0;
  // A gift id is a lifetime unlock with no purchase: wallet items, the energy max and room boosts follow it, and removing the id notes 0 at the next check.
  if (access.access_source === "gift_grant") return NO_END;
  if (access.access_source === "tester_grant" || access.access_source === "review_grant") return undefined;
  return until;
}

/** One turn's credit from the frozen facts and the room's members (v2/routes.ts takes both from the room's turn hooks): the `pollen` field, or undefined with no facts or for a phone that did not ask. */
/**
 * Stage pay (facts with `stage`): the closing turn credits both members, each from their own side (partnerFacts), the two
 * Player requests a stage cost as its first and closing turns did; the partner's credit pays their first clears too. The
 * partner's phone reads its receipt beside its next room read (stageReceipts) or claims the closing turn's hash.
 */
export async function creditTurn(request: Request, env: Env, playerId: string, facts: TurnFacts | undefined, members: { host_id: string; guest_id: string | null }, runTicks?: number): Promise<PollenReply | undefined> {
  if (!facts) return stagePayOn(env) && pollenWanted(request) ? { schema_version: 1, stage_pay: true } : undefined;
  const stage = facts.stage === true && facts.partner_id !== undefined;
  const partner = stage ? facts.partner_id! : facts.complete && facts.together ? (facts.host ? members.guest_id : members.host_id) : null;
  const [own] = await Promise.all([
    settle(() => env.PLAYERS.getByName(playerId).creditTurn(playerId, facts, pollenShopClient(request), clientReach(request), runTicks)),
    // The partner's app is not this request's: their stage follows the ledger (flags.ts LEDGER), so it rolls item blooms and spends Sunshine as their own
    // turn would, and their phone sees the receipt and any item on its next room or wallet read.
    partner === null ? null : stage ? settle(() => env.PLAYERS.getByName(partner).creditTurn(partner, partnerFacts(facts), true, LEDGER, runTicks))
      : settle(() => env.PLAYERS.getByName(partner).creditTogetherClear(partner, facts.level_id, facts.hard, facts.boost_percent, facts.room_id, null, runTicks))
  ]);
  if (!pollenWanted(request)) return undefined;
  return own?.ok ? receiptFor(request, env, own.value) : { schema_version: 1, pending: true };
}

/** A credit's outcome, or null when the call itself failed. */
async function settle<T>(call: () => Promise<Outcome<T>> | Outcome<T>): Promise<Outcome<T> | null> {
  try { return await call(); } catch { return null; }
}

type ClaimResult = { status: "credited"; receipt: PollenReceipt } | { status: "refused"; code: string } | { status: "retry" };
function claimResult(outcome: Outcome<PollenReceipt> | null): ClaimResult {
  if (outcome === null) return { status: "retry" };
  if (outcome.ok) return { status: "credited", receipt: outcome.value };
  // A server pause or missing key may pass; anything else is the claim's own answer and is final.
  return outcome.status >= 500 ? { status: "retry" } : { status: "refused", code: outcome.code };
}

function claimsOf(input: unknown, fields: (claim: Record<string, unknown>) => boolean): Record<string, unknown>[] {
  if (!isObject(input) || Object.keys(input).length !== 2 || input.schema_version !== 1 || !Array.isArray(input.claims) ||
    input.claims.length < 1 || input.claims.length > MAX_CLAIMS_PER_REQUEST || !input.claims.every(claim => isObject(claim) && fields(claim))) throw new ApiError(400, "invalid_pollen_claim");
  return input.claims as Record<string, unknown>[];
}
const only = (claim: Record<string, unknown>, keys: string[]) => Object.keys(claim).length === keys.length && keys.every(key => Object.hasOwn(claim, key));
/** Whether a level_id is a chapter, and whether any version of it is paid. */
function chapterLevel(levelId: string): { premium: boolean } | null {
  const rows = CHAPTERS.filter(row => row.adapter.key.level_id === levelId);
  if (!rows.length && levelStages(levelId) !== null) return { premium: false };
  return rows.length ? { premium: rows.some(row => paid(row.adapter)) } : null;
}

/**
 * /v1/pollen routes, after auth(). `view` is what auth() read for GET /v1/pollen and its history.
 * - POST /v1/pollen/turn-claims {schema_version: 1, claims: [{room_id, recording_hash}]}: turns whose
 *   credit did not land; each reads the turn's frozen facts from its room and credits them once.
 * - POST /v1/pollen/clear-claims {schema_version: 1, claims: [{room_id} | {level_id, ticks?, finish?, fish?}]}: a first clear
 *   made together in a room (read from the turn that finished it), or a solo first clear the app reports, with its Fishing rod catches (fishing.ts soloFish).
 *   A room's clear the finishing turn already paid answers earned 0 with what it paid as `paid_clears`.
 * Each claim answers credited (with its receipt), refused (with a code; final) or retry. An app older
 * than POLLEN_REPLY_MIN_VERSION is still credited but gets no receipts, since it would draw them.
 */
export async function routePollen(request: Request, path: string, playerId: string, env: Env, view?: WalletView | HistoryView): Promise<unknown> {
  if (!pollenEarning(env)) throw new ApiError(503, "pollen_disabled");
  if (path === POLLEN_PATH || path === POLLEN_HISTORY_PATH) {
    if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
    if (!view) throw new ApiError(503, "pollen_unavailable");
    // Only a phone that draws every face, while FACE_SINGLES is on, reads the face fields and a worn resting face.
    return servedFaceVersion(request, env) >= FACE_SINGLES_VERSION || !isObject((view as { wardrobe?: unknown }).wardrobe) ? view
      : { ...view, wardrobe: withoutFaces((view as unknown as { wardrobe: { look: Look } }).wardrobe) };
  }
  if (path === SPEND_PATH || path === EQUIP_PATH) return routeWardrobe(request, path, playerId, env);
  if (path === BACK_PATH) return routeBack(request, playerId, env);
  if (path === BUNDLE_CLAIMS_PATH) return routeBundles(request, playerId, env);
  if (path !== TURN_CLAIMS_PATH && path !== CLEAR_CLAIMS_PATH) throw new ApiError(404, "not_found");
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const player = env.PLAYERS.getByName(playerId), results: (ClaimResult & Record<string, unknown>)[] = [];
  let tallied: { seq: number } | undefined;
  if (path === TURN_CLAIMS_PATH) {
    const claims = claimsOf(await boundedJson(request, 4096), claim => only(claim, ["room_id", "recording_hash"]) &&
      typeof claim.room_id === "string" && ID_PATTERN.test(claim.room_id) && typeof claim.recording_hash === "string" && HASH_PATTERN.test(claim.recording_hash));
    for (const claim of claims) {
      const room_id = claim.room_id as string, recording_hash = claim.recording_hash as string;
      const facts = await settle(() => env.ROOMS_V2.getByName(room_id).pollenTurnFacts(playerId, recording_hash));
      const result = facts === null ? { status: "retry" as const } : !facts.ok ? { status: "refused" as const, code: facts.code }
        : claimResult(await settle(() => player.creditTurn(playerId, facts.value as TurnFacts, pollenShopClient(request), clientReach(request))));
      results.push({ room_id, recording_hash, ...result });
    }
  } else {
    // The phone's solo tally may ride along (player-stats.ts noteTally), with no claims at all. It is bounded here to chapters and ignored while PLAYER_STATS is off.
    const raw = await boundedJson(request, 16384);
    const { tally: sent, ...rest } = isObject(raw) ? raw : { tally: undefined };
    const tally = sent === undefined ? null : tallyOf(sent);
    if (sent !== undefined && tally === null) throw new ApiError(400, "invalid_pollen_claim");
    const claims = tally !== null && isObject(rest) && Array.isArray(rest.claims) && rest.claims.length === 0 && Object.keys(rest).length === 2 && rest.schema_version === 1 ? [] : claimsOf(rest, claim => only(claim, ["room_id"]) && typeof claim.room_id === "string" && ID_PATTERN.test(claim.room_id) ||
      Object.hasOwn(claim, "level_id") && Object.keys(claim).every(key => key === "level_id" || key === "ticks" || key === "finish" || key === "fish" && claim.finish !== undefined && soloFish(claim.fish) !== null) && typeof claim.level_id === "string" && /^[a-z0-9-]{1,64}$/.test(claim.level_id) && (claim.ticks === undefined || typeof claim.ticks === "number") && (claim.finish === undefined || typeof claim.finish === "string" && /^[a-f0-9]{16}$/.test(claim.finish)));
    if (tally !== null && flags.playerStats(env)) {
      const plays = Object.fromEntries(Object.entries(tally.plays).filter(([level]) => chapterLevel(level) !== null));
      try { if (await player.creditSoloTally(playerId, { ...tally, plays })) tallied = { seq: tally.seq }; } catch { /* the phone sends the same seq again */ }
    }
    for (const claim of claims) {
      if (typeof claim.level_id === "string") {
        const level = chapterLevel(claim.level_id);
        results.push({ level_id: claim.level_id, ...(claim.finish !== undefined ? { finish: claim.finish } : {}), ...(level === null ? { status: "refused" as const, code: "unsupported_chapter" } : claimResult(await settle(() => player.creditSoloClear(playerId, claim.level_id as string, level.premium, claim.ticks as number | undefined, claim.finish as string | undefined, claim.fish === undefined ? undefined : soloFish(claim.fish)!)))) });
        continue;
      }
      const room_id = claim.room_id as string;
      const facts = await settle(() => env.ROOMS_V2.getByName(room_id).pollenClearFacts(playerId));
      const result = facts === null ? { status: "retry" as const } : !facts.ok ? { status: "refused" as const, code: facts.code }
        : claimResult(await settle(() => player.creditTogetherClear(playerId, facts.value.level_id, facts.value.hard && facts.value.together, facts.value.boost_percent, room_id, clientReach(request))));
      results.push({ room_id, ...result });
    }
  }
  return { schema_version: 1, ...(tallied ? { tally: tallied } : {}), results: pollenReplyClient(request) ? results.map(result => result.status === "credited" ? { ...result, receipt: receiptFor(request, env, result.receipt) } : result) : results.map(result => { const { receipt: _, ...rest } = result as Record<string, unknown>; return rest; }) };
}

/**
 * "convert" (id: the Fruit count), "sunshine" (id "sunshine"), "energy" and "level" (id: the level id) are Fruit spends
 * (pollen/fruit-ops.ts, energy.ts, level-unlocks.ts), refused while Fruits are off; "level" also while LEVEL_UNLOCKS is.
 * "ability" (id `<ability>:<level>`, with the phone's `xp`; pollen/abilities.ts) pays Pollen or Fruits by the step, and is refused while ABILITIES_ENABLED is off.
 */
const SPEND_KINDS = ["item", "set", "pack", "convert", "sunshine", "energy", "level", "ability", "buy_item", "use_item", "item_gift"] as const;
const ITEM_SPEND_ID = /^[a-z_]{1,32}(:[0-9]{1,3})?$/;
/**
 * POST /v1/pollen/equip (POLLEN_WARDROBE) and /spend (POLLEN_SHOP), after auth(). The body is hashed here, as room
 * operations are, so the Player's spend or equip runs in one synchronous transaction.
 * - spend {schema_version: 1, idempotency_key, kind: "item" | "set" | "pack" | a Fruit kind, id, expected_cost}:
 *   `expected_cost` is what the confirm sheet showed (spend.ts charge).
 * - equip {schema_version: 1, idempotency_key, revision, look, reactions?}: `look` is the whole look to wear;
 *   `reactions`, only while FACE_SINGLES is on, the reaction slots kept beside it (reaction-loadout.ts).
 * Cost: one Player request beside auth()'s own.
 */
async function routeWardrobe(request: Request, path: string, playerId: string, env: Env): Promise<unknown> {
  const spend = path === SPEND_PATH;
  if (spend ? !shopOn(env) || !pollenShopClient(request) : !wardrobeOn(env)) throw new ApiError(503, spend ? "pollen_shop_disabled" : "pollen_wardrobe_disabled");
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = await boundedJson(request, 1024), code = spend ? "invalid_pollen_spend" : "invalid_pollen_equip";
  const fields = spend ? ["schema_version", "idempotency_key", "kind", "id", "expected_cost", ...(isObject(input) && input.xp !== undefined ? ["xp"] : [])] : ["schema_version", "idempotency_key", "revision", "look", ...(isObject(input) && input.reactions !== undefined ? ["reactions"] : [])];
  if (!isObject(input) || !only(input, fields) || input.schema_version !== 1 || typeof input.idempotency_key !== "string" || !IDEMPOTENCY_PATTERN.test(input.idempotency_key)) throw new ApiError(400, code);
  const op = { key: input.idempotency_key, hash: await digest(canonicalJson({ operation: spend ? "spend" : "equip", ...input })) };
  const player = env.PLAYERS.getByName(playerId), device = await bearerDigest(request);
  if (spend) {
    if (!SPEND_KINDS.includes(input.kind as typeof SPEND_KINDS[number]) || typeof input.id !== "string" || !(input.kind === "level" ? LEVEL_ID_PATTERN : input.kind === "ability" ? ABILITY_SPEND_ID : ITEM_SPEND_KINDS.has(input.kind as "buy_item") ? ITEM_SPEND_ID : ITEM_ID_PATTERN).test(input.id) ||
      typeof input.expected_cost !== "number" || !Number.isSafeInteger(input.expected_cost) || input.expected_cost < 0 ||
      input.xp !== undefined && (input.kind !== "ability" || typeof input.xp !== "number" || !Number.isSafeInteger(input.xp) || input.xp < 0 || input.xp > MAX_XP)) throw new ApiError(400, code);
    const kind = input.kind as typeof SPEND_KINDS[number];
    const reach = clientReach(request), fruits = fruitsOn(env, reach);
    if (FRUIT_SPEND_KINDS.has(kind) && !fruits) throw new ApiError(503, "fruits_disabled");
    if (kind === "level" && !levelUnlocksOn(env, reach)) throw new ApiError(503, "level_unlocks_disabled");
    if (kind === "energy" && !energyOn(env, reach)) throw new ApiError(503, "energy_disabled");
    if (kind === "ability" && !abilitiesOn(env)) throw new ApiError(503, "abilities_disabled");
    if (ITEM_SPEND_KINDS.has(kind) && !itemsFor(request, env)) throw new ApiError(503, "items_disabled");
    if (kind === "use_item" && input.id === SPROUT_REFILL && !energyOn(env, reach)) throw new ApiError(503, "energy_disabled");
    return unwrap(await player.pollenSpend(playerId, device, op, { kind, id: input.id, ...(input.xp === undefined ? {} : { xp: input.xp as number }) }, input.expected_cost, fruits, reach, kind === "level", kind === "ability"));
  }
  if (typeof input.revision !== "number" || !Number.isSafeInteger(input.revision) || input.revision < 1 || !isObject(input.look)) throw new ApiError(400, code);
  const faces = servedFaceVersion(request, env) >= FACE_SINGLES_VERSION;
  if (input.reactions !== undefined && !faces) throw new ApiError(400, code);
  const receipt = unwrap(await player.pollenEquip(playerId, device, op, input.look, input.revision, input.reactions, clientReach(request)));
  return faces ? receipt : withoutFaces(receipt);
}

/** POST /v1/pollen/back after auth(): needs the wardrobe and the abilities; the body is exactly {schema_version, revision, back}. */
async function routeBack(request: Request, playerId: string, env: Env): Promise<unknown> {
  if (!wardrobeOn(env)) throw new ApiError(503, "pollen_wardrobe_disabled");
  if (!abilitiesOn(env)) throw new ApiError(503, "abilities_disabled");
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = await boundedJson(request, 256);
  if (!isObject(input) || !only(input, ["schema_version", "revision", "back"]) || input.schema_version !== 1) throw new ApiError(400, "invalid_pollen_back");
  return unwrap(await env.PLAYERS.getByName(playerId).pollenBack(playerId, await bearerDigest(request), input.back, input.revision));
}

/**
 * POST /v1/pollen/bundle-claims (POLLEN_BUNDLES or POLLEN_BUNDLES_APP_STORE), after auth(), with the body exactly
 * {schema_version: 1}: the phone sends nothing about what it bought, nor from which store. The Player reads the
 * player's purchases from RevenueCat and credits each Play or App Store bundle once, or takes back a refunded one
 * (pollen/bundle-settle.ts). Safe to repeat at any time.
 */
async function routeBundles(request: Request, playerId: string, env: Env): Promise<unknown> {
  if (!anyBundlesOn(env) || !pollenShopClient(request)) throw new ApiError(503, "pollen_bundles_disabled");
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = await boundedJson(request, 256);
  if (!isObject(input) || !only(input, ["schema_version"]) || input.schema_version !== 1) throw new ApiError(400, "invalid_pollen_bundle_claim");
  return unwrap(await env.PLAYERS.getByName(playerId).pollenBundleClaim(playerId, await bearerDigest(request)));
}
