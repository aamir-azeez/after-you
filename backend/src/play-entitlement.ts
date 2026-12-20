import { isObject, readBounded } from "./protocol";
import type { ServerVars } from "./flags";
import { APP, LOOKUP_PATTERN, PRODUCT_PATTERN, PROJECT_PATTERN, serverConfig } from "./config";

/** An active entitlement's end in ms: its expiry, or the latest Date for one with none (a lifetime unlock). */
export function grantEnd(expiry: unknown): number {
  return typeof expiry === "number" && Number.isSafeInteger(expiry) && expiry > 0 ? Math.min(expiry, 8_640_000_000_000_000) : 8_640_000_000_000_000;
}
/** Subscription states RevenueCat reports as still paid for, including the billing grace period. */
const SUBSCRIPTION_ACCESS_STATUSES = ["active", "trialing", "in_grace_period"];
/** Whether a listed subscription gives Full Journey through Play, in `environment`. */
function accessFrom(item: unknown, products: readonly string[], environment: string): boolean {
  return isObject(item) && item.object === "subscription" && typeof item.product_id === "string" && products.includes(item.product_id) &&
    item.store === "play_store" && item.environment === environment && item.ownership === "purchased" && item.gives_access === true &&
    typeof item.status === "string" && SUBSCRIPTION_ACCESS_STATUSES.includes(item.status);
}
export type ProviderResult ={ ok: true; status: number; value: unknown } | { ok: false; reason: string };

/** Provider bodies and redirects are bounded; caller data never enters logs. */
export async function revenuecatRequest(url: string, key: string, method = "GET"): Promise<ProviderResult> {
  try {
    const response = await fetch(url, { method, redirect: "manual", signal: AbortSignal.timeout(8000), headers: { Authorization: `Bearer ${key}`, Accept: "application/json" } });
    if (method === "DELETE" && (response.status === 200 || response.status === 404)) {
      await response.body?.cancel(); return { ok: true, status: response.status, value: null };
    }
    if (response.status === 404) { await response.body?.cancel(); return { ok: true, status: 404, value: null }; }
    if (!response.ok) { await response.body?.cancel(); return { ok: false, reason: `provider_http_${response.status}` }; }
    if (!response.body) return { ok: false, reason: "provider_empty_response" };
    const bytes = await readBounded(response.body, 262144);
    if (!bytes) return { ok: false, reason: "provider_response_too_large" };
    return { ok: true, status: response.status, value: JSON.parse(new TextDecoder("utf-8", { fatal: true, ignoreBOM: false }).decode(bytes)) };
  } catch { return { ok: false, reason: "provider_request_or_decode_failed" }; }
}

/** This policy is selected by server configuration, never a caller header. */
/** `onGrant`: as in entitlement.ts, the active entitlement's end once it is found active. */
export async function playEntitlement(playerId: string, env: ServerVars, onGrant?: (until: number) => void): Promise<{ full_journey: boolean; status: "verified" | "unconfigured" | "unavailable"; reason?: string; access_source?: "review_grant" | "gift_grant" | "play_purchase" | "play_subscription"; entitlement?: "full_journey_play"; player_id?: string }> {
  const config = serverConfig(env).revenuecat, environment = APP.playEnvironment, key = env.REVENUECAT_SECRET_KEY;
  if (!key || !PROJECT_PATTERN.test(config.project_id ?? "") || !LOOKUP_PATTERN.test(config.play_entitlement_lookup_id ?? "") ||
      !PRODUCT_PATTERN.test(config.play_product_id ?? "")) return { full_journey: false, status: "unconfigured" };
  // Unset keeps one-time-only admission. A set but malformed list holds (503)
  // rather than quietly refusing every subscriber as unpaid.
  const subscriptionProducts = config.play_subscription_product_ids;
  if (subscriptionProducts === null) return { full_journey: false, status: "unconfigured" };
  const base = `https://api.revenuecat.com/v2/projects/${encodeURIComponent(config.project_id!)}/customers/${encodeURIComponent(playerId)}`;
  const active = await revenuecatRequest(`${base}/active_entitlements?limit=100`, key);
  if (!active.ok) return { full_journey: false, status: "unavailable", reason: active.reason };
  if (active.status === 404) return { full_journey: false, status: "verified" };
  const list = active.value;
  if (!isObject(list) || list.object !== "list" || !Array.isArray(list.items) || list.items.length > 100) return { full_journey: false, status: "unavailable", reason: "provider_invalid_list" };
  const grant = list.items.find(entry => isObject(entry) && entry.entitlement_id === config.play_entitlement_lookup_id);
  if (!isObject(grant)) return { full_journey: false, status: list.next_page ? "unavailable" : "verified", ...(list.next_page ? { reason: "provider_incomplete_list" } : {}) };
  if (!(grant.expires_at === null || (typeof grant.expires_at === "number" && Number.isFinite(grant.expires_at) && grant.expires_at > Date.now()))) return { full_journey: false, status: "verified" };
  onGrant?.(grantEnd(grant.expires_at));
  // Review access is an actual provider entitlement plus an operator-managed
  // exact identity allowlist. The allowlist alone never grants access.
  if (config.reviewer_ids.includes(playerId)) return { full_journey: true, status: "verified", access_source: "review_grant", entitlement: "full_journey_play", player_id: playerId };
  if (config.gift_ids.includes(playerId)) return { full_journey: true, status: "verified", access_source: "gift_grant", entitlement: "full_journey_play", player_id: playerId };
  const purchases = await revenuecatRequest(`${base}/purchases?environment=${environment}&limit=100`, key);
  if (!purchases.ok) return { full_journey: false, status: "unavailable", reason: purchases.reason };
  if (purchases.status === 404) return { full_journey: false, status: "verified" };
  const records = purchases.value;
  if (!isObject(records) || records.object !== "list" || !Array.isArray(records.items) || records.items.length > 100) return { full_journey: false, status: "unavailable", reason: "provider_invalid_list" };
  const owned = records.items.some(item => isObject(item) && item.object === "purchase" && item.product_id === config.play_product_id &&
    item.store === "play_store" && item.environment === environment && item.status === "owned" && item.ownership === "purchased" &&
    typeof item.purchased_at === "number" && Number.isSafeInteger(item.purchased_at) && item.purchased_at > 0 && item.purchased_at <= Date.now());
  if (owned) return { full_journey: true, status: "verified", access_source: "play_purchase", entitlement: "full_journey_play", player_id: playerId };
  if (subscriptionProducts.length === 0)
    return { full_journey: false, status: records.next_page ? "unavailable" : "verified", ...(records.next_page ? { reason: "provider_incomplete_list" } : {}) };
  const subscriptions = await revenuecatRequest(`${base}/subscriptions?environment=${environment}&limit=100`, key);
  if (!subscriptions.ok) return { full_journey: false, status: "unavailable", reason: subscriptions.reason };
  if (subscriptions.status === 404) return { full_journey: false, status: records.next_page ? "unavailable" : "verified", ...(records.next_page ? { reason: "provider_incomplete_list" } : {}) };
  const plans = subscriptions.value;
  if (!isObject(plans) || plans.object !== "list" || !Array.isArray(plans.items) || plans.items.length > 100) return { full_journey: false, status: "unavailable", reason: "provider_invalid_list" };
  const subscribed = plans.items.some(item => accessFrom(item, subscriptionProducts, environment));
  if (subscribed) return { full_journey: true, status: "verified", access_source: "play_subscription", entitlement: "full_journey_play", player_id: playerId };
  let incomplete = Boolean(records.next_page || plans.next_page);
  // A Play sandbox subscription (a license tester's) counts as a real one, for every player: one more read, only once production refused.
  const test = await revenuecatRequest(`${base}/subscriptions?environment=sandbox&limit=100`, key);
  if (!test.ok) return { full_journey: false, status: "unavailable", reason: test.reason };
  const sandbox = test.status === 404 ? { object: "list", items: [] } : test.value;
  if (!isObject(sandbox) || sandbox.object !== "list" || !Array.isArray(sandbox.items) || sandbox.items.length > 100) return { full_journey: false, status: "unavailable", reason: "provider_invalid_list" };
  if (sandbox.items.some(item => accessFrom(item, subscriptionProducts, "sandbox"))) return { full_journey: true, status: "verified", access_source: "play_subscription", entitlement: "full_journey_play", player_id: playerId };
  incomplete ||= Boolean(sandbox.next_page);
  return { full_journey: false, status: incomplete ? "unavailable" : "verified", ...(incomplete ? { reason: "provider_incomplete_list" } : {}) };
}
