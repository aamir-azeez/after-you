import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { entitlement } from "../src/entitlement";
import { paidUntil } from "../src/pollen/routes";
import { withConfig } from "./config";

// Synthetic ids only.
type Account = { player_id: string; device_token: string; recovery_code: string };
const playConfig = { REVENUECAT_SECRET_KEY: "synthetic-only", revenuecat: { project_id: "projSynthetic", play_entitlement_lookup_id: "entlPlay", play_product_id: "prodPlay" } };
const configured = (testers: Account[]) => ({ ...playConfig, revenuecat: { ...playConfig.revenuecat, tester_ids: testers.map(t => t.player_id) } });
let ip = 0;
async function call(path: string, method = "GET", account?: Account, body?: unknown, overrides: Record<string, unknown> = playConfig): Promise<Response> {
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.9." + (++ip % 250),
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...env, ...overrides }) as unknown as Env);
}
const account = async () => { const r = await call("/v1/identity", "POST", undefined, {}); expect(r.status).toBe(201); return r.json<Account>(); };
const setOff = (a: Account, off: unknown, config: Record<string, unknown>) => call("/v1/tester/full-journey-off", "PUT", a, { schema_version: 1, off }, config);
const stored = (a: Account) => env.PLAYERS.getByName(a.player_id).storedAccess(a.player_id);
/** RevenueCat stand-in: the Play purchase is owned. */
const owned = () => vi.spyOn(globalThis, "fetch").mockImplementation(async url => Response.json((url instanceof Request ? url.url : String(url)).includes("active_entitlements") ?
  { object: "list", items: [{ entitlement_id: "entlPlay", expires_at: null }], next_page: null } :
  { object: "list", items: [{ object: "purchase", product_id: "prodPlay", store: "play_store", environment: "production", status: "owned", ownership: "purchased", purchased_at: Date.now() - 10000 }], next_page: null }));
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

describe("the tester switches", () => {
  it("tells only a listed tester's phone so in the capabilities", async () => {
    const tester = await account(), other = await account(), config = configured([tester]);
    expect(await (await call("/v2/capabilities", "GET", tester, undefined, config)).json()).toMatchObject({ tester: true });
    const plain = await (await call("/v2/capabilities", "GET", other, undefined, config)).json<Record<string, unknown>>();
    expect(plain).not.toHaveProperty("tester"); expect(plain).not.toHaveProperty("full_journey_off");
  });
  it("refuses a player outside the tester list and changes nothing for them", async () => {
    const tester = await account(), other = await account(), config = configured([tester]);
    const r = await setOff(other, true, config);
    expect(r.status).toBe(403); expect(await r.json()).toEqual({ error: { code: "tester_only", retryable: false } });
    expect((await stored(other)).full_journey_off).toBe(false);
  });
  it("checks the method, the body and the credential", async () => {
    const tester = await account(), config = configured([tester]);
    expect((await call("/v1/tester/full-journey-off", "POST", tester, { schema_version: 1, off: true }, config)).status).toBe(405);
    for (const bad of ["yes", 1, undefined]) expect((await setOff(tester, bad, config)).status).toBe(400);
    expect((await setOff({ ...tester, device_token: "x".repeat(43) }, true, config)).status).toBe(401);
    expect((await stored(tester)).full_journey_off).toBe(false);
  });
  it("sets Full Journey off: verified-not-entitled with no provider call, and back on brings the real purchase back", async () => {
    const tester = await account(), config = configured([tester]), requests = owned();
    const vars = withConfig({ ...env, ...config }) as unknown as Env;
    expect(await entitlement(tester.player_id, vars)).toMatchObject({ full_journey: true, access_source: "play_purchase" });
    const calls = requests.mock.calls.length;
    for (let tap = 0; tap < 2; tap++) expect(await (await setOff(tester, true, config)).json()).toEqual({ schema_version: 1, player_id: tester.player_id, full_journey_off: true });
    const off = await entitlement(tester.player_id, vars);
    expect(off).toMatchObject({ full_journey: false, status: "verified", access_source: "tester_switched_off", player_id: tester.player_id });
    expect(requests.mock.calls.length).toBe(calls);
    expect(paidUntil(off, undefined)).toBeUndefined();
    expect(await (await call("/v1/entitlement", "GET", tester, undefined, config)).json()).toMatchObject({ full_journey: false, access_source: "tester_switched_off" });
    expect(await (await call("/v2/capabilities", "GET", tester, undefined, config)).json()).toMatchObject({ tester: true, full_journey_off: true });
    expect(await (await setOff(tester, false, config)).json()).toMatchObject({ full_journey_off: false });
    expect(await entitlement(tester.player_id, vars)).toMatchObject({ full_journey: true, access_source: "play_purchase" });
    expect(await (await call("/v2/capabilities", "GET", tester, undefined, config)).json()).not.toHaveProperty("full_journey_off");
  });
  it("stops counting the switch the moment the player leaves the tester list", async () => {
    const tester = await account(), config = configured([tester]);
    owned();
    expect((await setOff(tester, true, config)).status).toBe(200);
    const vars = withConfig({ ...env, ...configured([]) }) as unknown as Env;
    expect(await entitlement(tester.player_id, vars)).toMatchObject({ full_journey: true, access_source: "play_purchase" });
  });
});
