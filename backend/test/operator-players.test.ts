import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { DISPLAY_NAMES_HEADER } from "../src/display-names";
import { USERNAMES_HEADER } from "../src/usernames";
import { parseOperatorTarget } from "../src/operator-players";
import { withConfig } from "./config";
import { countingEnv } from "./meter";

// Synthetic identities only.
type Account = { player_id: string; device_token: string };
const ON = { DISPLAY_NAMES_ENABLED: "true", USERNAMES_ENABLED: "true" };
const ASK = { [USERNAMES_HEADER]: "1", [DISPLAY_NAMES_HEADER]: "1" };
const OPERATOR = "o".repeat(43);
let address = 0;
afterEach(async () => { vi.restoreAllMocks(); await reset(); });

async function call(path: string, method = "GET", account?: Account, body?: unknown, token: string | null = OPERATOR, base: Env = env): Promise<Response> {
  const { CONFIG: _objects, ...rest } = base as Env & { CONFIG?: string };
  const configured = withConfig(Object.assign(rest, { SAFETY_OPERATOR_TOKEN: OPERATOR, ...ON })) as Env;
  return worker.fetch(new Request("https://operator.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.95." + (++address % 250), ...ASK,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : token ? { Authorization: "Bearer " + token } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body) }), configured);
}
async function create(): Promise<Account> { const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201); return made.json<Account>(); }
const claim = async (account: Account, username: string) => expect((await call("/v1/profile/username", "PUT", account, { schema_version: 1, username })).status).toBe(200);
const resolve = (player: string, base?: Env, token: string | null = OPERATOR) => call("/operator/players/resolve", "POST", undefined, { schema_version: 1, player }, token, base);
const grant = (target: string, grant_id: string, base?: Env) => call(`/operator/players/${target}/grant`, "POST", undefined, { grant_id, pollen: 10 }, OPERATOR, base);
const err = async (response: Response) => ({ status: response.status, code: (await response.json<{ error?: { code: string } }>()).error?.code });

describe("operator player target", () => {
  it("reads an id, a username, the friend- prefix and case", () => {
    const id = "A".repeat(22);
    expect(parseOperatorTarget(id)).toEqual({ kind: "id", id });
    expect(parseOperatorTarget("friend-" + id)).toEqual({ kind: "id", id });
    expect(parseOperatorTarget("Lord-Verity")).toEqual({ kind: "username", key: "lord-verity" });
    expect(parseOperatorTarget("FRIEND-Lord-Verity")).toEqual({ kind: "username", key: "lord-verity" });
    for (const bad of ["", "ab", "-x-", "a b", "x".repeat(19), 5, null]) expect(parseOperatorTarget(bad), String(bad)).toBeNull();
  });
});

describe("operator resolve", () => {
  it("needs the operator credential", async () => {
    const a = await create();
    expect((await resolve(a.player_id, undefined, null)).status).toBe(401);
    expect((await resolve(a.player_id, undefined, a.device_token)).status).toBe(401);
  });
  it("answers an id for a username (any case, with the friend- prefix) in one index request", async () => {
    const a = await create(); await claim(a, "Lord-Verity");
    for (const form of ["lord-verity", "LORD-Verity", "friend-lord-verity", "Friend-Lord-Verity"]) {
      const meter = countingEnv(env);
      const response = await resolve(form, meter.env);
      expect(await response.json()).toEqual({ schema_version: 1, player_id: a.player_id, username: "lord-verity" });
      expect(meter.calls, form).toEqual(["USERNAMES.lookup"]);
    }
  });
  it("answers the current username as shown for an id in one Player request", async () => {
    const a = await create(), b = await create(); await claim(a, "Lord-Verity");
    const meter = countingEnv(env);
    expect(await (await resolve("friend-" + a.player_id, meter.env)).json()).toEqual({ schema_version: 1, player_id: a.player_id, username: "Lord-Verity" });
    expect(meter.calls).toEqual(["PLAYERS.operatorUsername"]);
    expect(await (await resolve(b.player_id)).json()).toEqual({ schema_version: 1, player_id: b.player_id, username: null });
  });
  it("follows a rename and refuses unknown players with 404 unknown_player", async () => {
    const a = await create(); await claim(a, "first-name"); await claim(a, "second-name");
    expect(await (await resolve("second-name")).json()).toMatchObject({ player_id: a.player_id });
    expect(await err(await resolve("nobody-here"))).toEqual({ status: 404, code: "unknown_player" });
    expect(await err(await resolve("Z".repeat(22)))).toEqual({ status: 404, code: "unknown_player" });
    expect(await err(await resolve("a b!"))).toEqual({ status: 404, code: "unknown_player" });
  });
  it("refuses a bad body and a wrong method", async () => {
    expect((await call("/operator/players/resolve", "POST", undefined, { schema_version: 1 })).status).toBe(400);
    expect((await call("/operator/players/resolve", "POST", undefined, { schema_version: 1, player: "abc", extra: 1 })).status).toBe(400);
    expect((await call("/operator/players/resolve", "GET")).status).toBe(405);
  });
});

describe("operator routes by username", () => {
  it("grants by username, by friend code and by id to the same player, and a retried grant_id pays once", async () => {
    const a = await create(); await claim(a, "Lord-Verity");
    const grant_id = "gift" + crypto.randomUUID().replaceAll("-", "");
    expect(await (await grant("Lord-Verity", grant_id)).json()).toEqual({ schema_version: 1, granted: true, balance: 10, fruit_balance: 0 });
    expect(await (await grant("friend-lord-verity", grant_id)).json()).toEqual({ schema_version: 1, granted: false, balance: 10, fruit_balance: 0 });
    expect(await (await grant(a.player_id, grant_id)).json()).toEqual({ schema_version: 1, granted: false, balance: 10, fruit_balance: 0 });
  });
  it("costs one index request and one Player request for a username, one Player request for an id", async () => {
    const a = await create(); await claim(a, "lord-verity");
    const byName = countingEnv(env); await grant("lord-verity", "gift00000001", byName.env);
    expect(byName.calls).toEqual(["USERNAMES.lookup", "PLAYERS.operatorGrant"]);
    const byId = countingEnv(env); await grant(a.player_id, "gift00000002", byId.env);
    expect(byId.calls).toEqual(["PLAYERS.operatorGrant"]);
  });
  it("answers 404 unknown_player for an unknown username and keeps 404 for an id nobody made", async () => {
    expect(await err(await grant("nobody-here", "gift00000003"))).toEqual({ status: 404, code: "unknown_player" });
    expect((await grant("Z".repeat(22), "gift00000004")).status).toBe(404);
  });
  it("clear-name takes a username too", async () => {
    const a = await create(); await claim(a, "bad.name");
    const cleared = await call("/operator/safety/players/Bad.Name/clear-name", "POST", undefined, { schema_version: 1 });
    expect(cleared.status).toBe(200);
    expect(await (await resolve(a.player_id)).json()).toMatchObject({ username: null });
  });
});

describe("logs", () => {
  it("never carry a username or an id from an operator request, whatever the path", async () => {
    const a = await create(); await claim(a, "Lord-Verity");
    const lines: string[] = [];
    vi.spyOn(Math, "random").mockReturnValue(0);
    for (const level of ["log", "info", "warn", "error", "debug"] as const) vi.spyOn(console, level).mockImplementation((...args: unknown[]) => { lines.push(args.map(String).join(" ")); });
    await grant("Lord-Verity", "gift00000005"); await grant("nobody-here", "gift00000006"); await resolve("lord-verity"); await resolve(a.player_id);
    await call("/operator/safety/players/lord-verity/clear-name", "POST", undefined, { schema_version: 1 });
    await call("/operator/players/lord-verity/unknown-route", "POST", undefined, {});
    // Every request line goes through routeTemplate (request-log.ts): a username or id in a path shows as :x.
    const text = lines.join("\n").toLowerCase();
    expect(text).toContain("/operator/players/:x/grant"); expect(text).toContain("/operator/safety/players/:x/clear-name"); expect(text).toContain("/operator/players/:x");
    expect(text).not.toContain("verity"); expect(text).not.toContain("nobody-here"); expect(text).not.toContain(a.player_id.toLowerCase());
  });
});
