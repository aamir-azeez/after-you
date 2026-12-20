import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { fruitHistory } from "../src/pollen/fruit-ops";
import { historyView, walletView } from "../src/pollen/wallet";
import { purse } from "../src/pollen/currency";
import { MAX_OPERATOR_GRANT } from "../src/pollen/operator-grant";
import { countingEnv } from "./meter";

// Synthetic identities only.
const OPERATOR = "o".repeat(43);
let address = 0;
afterEach(async () => { await reset(); });

type Account = { player_id: string; device_token: string };
type Reply = { schema_version: 1; granted: boolean; balance: number; fruit_balance: number };
async function create(): Promise<Account> {
  const made = await worker.fetch(new Request("https://grant.test/v1/identity", { method: "POST", headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.90." + (++address % 250) }, body: "{}" }), env);
  return made.json<Account>();
}
const grant = (player: string, body: unknown, token: string | null = OPERATOR, base: Env = env) =>
  worker.fetch(new Request(`https://grant.test/operator/players/${player}/grant`, { method: "POST",
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.91." + (++address % 250), ...(token ? { Authorization: "Bearer " + token } : {}) }, body: JSON.stringify(body) }),
  { ...base, SAFETY_OPERATOR_TOKEN: OPERATOR } as Env);
const id = () => "g" + crypto.randomUUID().replaceAll("-", "");

describe("operator grant", () => {
  it("needs the operator credential, never a player's", async () => {
    const a = await create();
    expect((await grant(a.player_id, { grant_id: id(), pollen: 5 }, null)).status).toBe(401);
    expect((await grant(a.player_id, { grant_id: id(), pollen: 5 }, a.device_token)).status).toBe(401);
  });
  it("credits Pollen and Fruits in the wallet and its history, and replies with the balances", async () => {
    const a = await create(), grant_id = id();
    const response = await grant(a.player_id, { grant_id, pollen: 120, fruits: 7 });
    expect(response.status).toBe(200);
    expect(await response.json<Reply>()).toEqual({ schema_version: 1, granted: true, balance: 120, fruit_balance: 7 });
    await runInDurableObject(env.PLAYERS.getByName(a.player_id), async (_, state) => {
      expect(walletView(state.storage, Date.now())).toMatchObject({ balance: 120, earned: 0 });
      expect(purse(state.storage, "fruits")).toEqual({ balance: 7, earned: 0 });
      expect(historyView(state.storage, Date.now()).entries[0]).toMatchObject({ kind: "operator_grant", amount: 120 });
      expect(fruitHistory(state.storage)[0]).toMatchObject({ kind: "operator_grant", amount: 7 });
    });
  });
  it("pays a retried grant_id once and answers the same balances", async () => {
    const a = await create(), grant_id = id();
    await grant(a.player_id, { grant_id, pollen: 50, fruits: 2 });
    const again = await (await grant(a.player_id, { grant_id, pollen: 50, fruits: 2 })).json<Reply>();
    expect(again).toEqual({ schema_version: 1, granted: false, balance: 50, fruit_balance: 2 });
    const next = await (await grant(a.player_id, { grant_id: id(), pollen: 1 })).json<Reply>();
    expect(next).toMatchObject({ granted: true, balance: 51, fruit_balance: 2 });
  });
  it("takes exactly the cap, and refuses bad input with 400", async () => {
    const a = await create();
    const top = await grant(a.player_id, { grant_id: id(), pollen: MAX_OPERATOR_GRANT, fruits: MAX_OPERATOR_GRANT });
    expect(await top.json<Reply>()).toMatchObject({ balance: 1_000_000, fruit_balance: 1_000_000 });
    for (const body of [{ pollen: 5 }, { grant_id: "short", pollen: 5 }, { grant_id: id() }, { grant_id: id(), pollen: 0 }, { grant_id: id(), pollen: -1 }, { grant_id: id(), pollen: 1.5 },
      { grant_id: id(), pollen: "5" }, { grant_id: id(), fruits: MAX_OPERATOR_GRANT + 1 }, { grant_id: id(), pollen: 5, extra: 1 }, [], null])
      expect((await grant(a.player_id, body)).status, JSON.stringify(body)).toBe(400);
  });
  it("answers 404 for a player nobody made, with one Player request", async () => {
    expect((await grant("A".repeat(22), { grant_id: id(), pollen: 5 })).status).toBe(404);
    const a = await create(), meter = countingEnv(env);
    expect((await grant(a.player_id, { grant_id: id(), pollen: 5 }, OPERATOR, meter.env)).status).toBe(200);
    expect(meter.calls.filter(call => call.includes("PLAYERS"))).toHaveLength(1);
  });
});
