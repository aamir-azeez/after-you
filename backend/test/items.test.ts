import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { DISPLAY_NAMES_HEADER } from "../src/display-names";
import { USERNAMES_HEADER } from "../src/usernames";
import { POLLEN_HEADER, ITEMS_HEADER } from "../src/pollen/routes";
import { ITEMS, addItems, itemCount } from "../src/pollen/items";
import { MAX_OPS, MAX_REPEAT_OPS, equip, spend as spendDirect } from "../src/pollen/wardrobe";
import { applyLedger, noteFullJourney, walletBalance } from "../src/pollen/wallet";
import { purse } from "../src/pollen/currency";
import { spendEnergy } from "../src/pollen/energy";
import { POLLEN_CLIENT, withConfig } from "./config";

// Items (pollen/items.ts): the starting counts, buying, using, the gift, renaming for a name tag, and that an app which
// does not say it draws items gets what it got before.
type Account = { player_id: string; device_token: string };
type Items = { counts: Record<string, number>; prices: Record<string, Record<string, number>> };
type Receipt = { cost: number; balance: number; fruit_balance?: number; items?: Items; energy?: { energy: number; max: number } };
const SECRET = "synthetic-pollen-secret-for-tests-only-0003";
const ON = { DISPLAY_NAMES_ENABLED: "true", USERNAMES_ENABLED: "true", POLLEN_SECRET: SECRET,
  features: ["POLLEN_EARN", "POLLEN_WARDROBE", "POLLEN_SHOP", "FRUITS", "ITEMS_ENABLED", "ENERGY", "DUELS", "LEADERBOARDS"] };
const OFF = { ...ON, features: ON.features.filter(name => name !== "ITEMS_ENABLED") };
const NEW = { [ITEMS_HEADER]: "1" };
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = NEW, vars: Record<string, unknown> = ON): Promise<Response> {
  const { CONFIG: _, ...rest } = env as Env & { CONFIG?: string };
  return worker.fetch(new Request("https://items.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.83." + (++address % 250), [POLLEN_HEADER]: "1", ...POLLEN_CLIENT,
      [USERNAMES_HEADER]: "1", [DISPLAY_NAMES_HEADER]: "1", ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig(Object.assign(rest, vars)) as Env);
}
async function create(): Promise<Account> { const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201); return made.json<Account>(); }
const inAccount = <T>(account: Account, work: (storage: DurableObjectStorage) => T) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => work(state.storage));
const fund = (account: Account, fruits: number, pollen = 0) => inAccount(account, storage => {
  noteFullJourney(storage, Date.now() + 86_400_000, Date.now());
  if (fruits) applyLedger(storage, [{ key: "fruit:bundle:GPA.items", kind: "fruitbundle", amount: fruits, detail: { bundle: "crate" } }], Date.now());
  storage.sql.exec("UPDATE pollen_wallet SET data=json_set(data,'$.balance',?,'$.earned',?) WHERE id=1", pollen, pollen);
});
const body = (kind: string, id: string, expected_cost = 0, key: string = crypto.randomUUID()) => ({ schema_version: 1, idempotency_key: key, kind, id, expected_cost });
const spend = (account: Account, request: unknown, headers: Record<string, string> = NEW, vars: Record<string, unknown> = ON) => call("/v1/pollen/spend", "POST", account, request, headers, vars);
const read = async (account: Account, headers: Record<string, string> = NEW, vars: Record<string, unknown> = ON) => (await call("/v1/pollen", "GET", account, undefined, headers, vars)).json<{ items?: Items }>();
const code = async (response: Response) => ({ status: response.status, code: (await response.json<{ error?: { code: string } }>()).error?.code });
const claim = (account: Account, username: string, extra: Record<string, unknown> = {}, headers: Record<string, string> = NEW, vars: Record<string, unknown> = ON) =>
  call("/v1/profile/username", "PUT", account, { schema_version: 1, username, ...extra }, headers, vars);

beforeEach(() => { (env as unknown as Record<string, unknown>).POLLEN_SECRET = SECRET; });
afterEach(async () => { delete (env as unknown as Record<string, unknown>).POLLEN_SECRET; await reset(); });

describe("items", () => {
  it("are one table: a price for 1, 5 and 12 and a start for every row", () => {
    for (const item of ITEMS) expect(Object.keys(item.prices)).toEqual(["1", "5", "12"]);
    expect(Object.fromEntries(ITEMS.map(item => [item.id, [item.currency, Object.values(item.prices), item.start]]))).toEqual({
      name_tag: ["fruits", [4, 18, 40], 1], whistle: ["pollen", [250, 1000, 2250], 3], sprout_refill: ["fruits", [20, 90, 200], 0] });
  });
  it("read as the starting counts with nothing written, only for an app that asks while they are on", async () => {
    const account = await create();
    expect((await read(account)).items).toMatchObject({ counts: { name_tag: 1, whistle: 3, sprout_refill: 0 }, prices: { whistle: { "1": 250 } } });
    expect(await read(account, {})).not.toHaveProperty("items");
    expect(await read(account, NEW, OFF)).not.toHaveProperty("items");
    // The Fruits' own first read may make the purse; no item row is written by reading.
    expect(await inAccount(account, storage => storage.sql.exec("SELECT 1 FROM currency_purse WHERE kind GLOB 'item:*'").toArray().length)).toBe(0);
    for (const [headers, vars] of [[{}, ON], [NEW, OFF]] as const) expect(await code(await spend(account, body("use_item", "whistle"), headers, vars))).toEqual({ status: 503, code: "items_disabled" });
  });
  it("never charge a repeated key again, however many other receipts came after, and keep a bounded number", async () => {
    const account = await create();
    await inAccount(account, storage => {
      addItems(storage, "whistle", 1000);
      const op = (n: number) => ({ key: "op-" + String(n).padStart(20, "0"), hash: n.toString(16).padStart(64, "0") });
      const use = (n: number) => { const done = spendDirect(storage, op(n), { kind: "use_item", id: "whistle" }, 0, n, () => true); if (!done.ok) throw new Error(done.code); return done.value; };
      const first = use(1);
      // Newer looks, then as many newer uses as are kept beside it: the first key still answers its receipt and takes nothing.
      for (let n = 0; n < MAX_OPS + 1; n++) equip(storage, op(10_000 + n), {}, 10_000 + n, 10_000 + n, () => true, undefined, []);
      for (let n = 2; n <= MAX_REPEAT_OPS; n++) use(n);
      const held = itemCount(storage, "whistle");
      expect(use(1)).toEqual(first);
      expect(itemCount(storage, "whistle")).toBe(held);
      use(MAX_REPEAT_OPS + 1);
      expect(storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM pollen_ops WHERE json_extract(data,'$.kind')='use_item'").one().n).toBe(MAX_REPEAT_OPS);
    });
  });
  it("buy a pack and use one once per key, refusing a stale price, a short balance and none left", async () => {
    const account = await create();
    await fund(account, 30, 350);
    expect(await code(await spend(account, body("buy_item", "name_tag:5", 17)))).toEqual({ status: 409, code: "pollen_price_changed" });
    expect(await code(await spend(account, body("buy_item", "whistle:5", 1000)))).toEqual({ status: 402, code: "pollen_short" });
    expect(await code(await spend(account, body("buy_item", "name_tag:2", 8)))).toEqual({ status: 404, code: "unknown_item" });
    const buy = body("buy_item", "name_tag:5", 18);
    for (let n = 0; n < 2; n++) expect(await (await spend(account, buy)).json<Receipt>()).toMatchObject({ cost: 18, fruit_balance: 12, items: { counts: { name_tag: 6 } } });
    expect(await (await spend(account, body("buy_item", "whistle:1", 250))).json<Receipt>()).toMatchObject({ balance: 100, items: { counts: { whistle: 4 } } });
    const use = body("use_item", "whistle");
    for (let n = 0; n < 2; n++) expect((await (await spend(account, use)).json<Receipt>()).items!.counts.whistle).toBe(3);
    for (let n = 0; n < 3; n++) expect((await spend(account, body("use_item", "whistle"))).status).toBe(200);
    expect(await code(await spend(account, body("use_item", "whistle")))).toEqual({ status: 402, code: "items_short" });
    expect(await inAccount(account, storage => [itemCount(storage, "whistle"), itemCount(storage, "name_tag"), walletBalance(storage, Date.now()), purse(storage, "fruits").balance])).toEqual([0, 6, 100, 12]);
  });
  it("give Pip School's 3 whistles once", async () => {
    const account = await create();
    for (let n = 0; n < 2; n++) expect((await (await spend(account, body("item_gift", "pip_school"))).json<Receipt>()).items!.counts.whistle).toBe(6);
    expect(await code(await spend(account, body("item_gift", "other")))).toEqual({ status: 404, code: "unknown_item" });
  });
  it("fill duel energy with a sprout refill, only below the top, while the old Fruit refill stays", async () => {
    const account = await create();
    await fund(account, 60);
    expect(await code(await spend(account, body("use_item", "sprout_refill")))).toEqual({ status: 409, code: "energy_full" });
    await inAccount(account, storage => { spendEnergy(storage, "duel-a", Date.now()); });
    expect(await code(await spend(account, body("use_item", "sprout_refill")))).toEqual({ status: 402, code: "items_short" });
    expect((await spend(account, body("buy_item", "sprout_refill:1", 20))).status).toBe(200);
    const filled = await (await spend(account, body("use_item", "sprout_refill"))).json<Receipt>();
    expect(filled).toMatchObject({ items: { counts: { sprout_refill: 0 } } });
    expect(filled.energy!.energy).toBe(filled.energy!.max);
    // The app out before items: 20 Fruits, straight into the meter.
    await inAccount(account, storage => { spendEnergy(storage, "duel-b", Date.now()); });
    expect(await (await spend(account, body("energy", "energy", 20), {})).json<Receipt>()).toMatchObject({ cost: 20, fruit_balance: 20 });
  });
  it("rename for a name tag: the first name free, each rename one tag, never twice for one tap", async () => {
    const account = await create();
    const view = async () => (await call("/v1/profile/username", "GET", account)).json<{ name_tags?: number; name_tag_cost?: number }>();
    expect(await view()).toMatchObject({ name_tags: 1, name_tag_cost: 0 });
    expect((await claim(account, "tag.one", { name_tags: 1 })).status).toBe(200);
    expect(await view()).toMatchObject({ name_tags: 1, name_tag_cost: 1 });
    expect((await claim(account, "tag.two", { name_tags: 1 })).status).toBe(200);
    // The same tap again, and capitals alone, take nothing.
    expect((await claim(account, "tag.two", { name_tags: 1 })).status).toBe(200);
    expect((await claim(account, "Tag.Two", { name_tags: 0 })).status).toBe(200);
    expect(await inAccount(account, storage => itemCount(storage, "name_tag"))).toBe(0);
    expect(await code(await claim(account, "tag.three", { name_tags: 0 }))).toEqual({ status: 402, code: "items_short" });
    await inAccount(account, storage => { applyLedger(storage, [{ key: "fruit:bundle:GPA.tags", kind: "fruitbundle", amount: 4, detail: {} }], Date.now()); });
    expect((await spend(account, body("buy_item", "name_tag:1", 4))).status).toBe(200);
    // A late send that showed another count takes nothing.
    expect(await code(await claim(account, "tag.three", { name_tags: 5 }))).toEqual({ status: 409, code: "name_change_price" });
    expect(await code(await claim(account, "tag.three", { name_tags: 1 }, NEW, OFF))).toEqual({ status: 409, code: "name_change_price" });
    expect((await claim(account, "tag.three", { name_tags: 1 })).status).toBe(200);
  });
  it("take one tag for one save of the names page, whether it changes the display name, the username or both", async () => {
    const account = await create();
    const save = (username: string, display_name: string, name_tags: number, vars?: Record<string, unknown>) => claim(account, username, { display_name, name_tags }, NEW, vars);
    const view = async () => (await call("/v1/profile/username", "GET", account)).json<Record<string, unknown>>();
    const tags = () => inAccount(account, storage => itemCount(storage, "name_tag"));
    const give = (count: number) => inAccount(account, storage => { addItems(storage, "name_tag", count); });
    expect(await view()).toMatchObject({ name_tags: 1, name_tag_cost: 0, display_name_tag_cost: 0 });
    expect((await save("two.names", "Fern", 1)).status).toBe(200);
    expect(await view()).toMatchObject({ name_tags: 1, name_tag_cost: 1, display_name_tag_cost: 1 });
    // The display name alone: shown as free it is refused, then one tag, and the same tap again none.
    expect(await code(await save("two.names", "Moss", 0))).toEqual({ status: 409, code: "name_change_price" });
    for (let n = 0; n < 2; n++) expect((await save("two.names", "Moss", 1)).status).toBe(200);
    expect(await tags()).toBe(0);
    expect(await code(await save("two.names", "Reed", 0))).toEqual({ status: 402, code: "items_short" });
    await give(3);
    expect((await save("both.names", "Reed", 3)).status).toBe(200);
    expect(await tags()).toBe(2);
    expect((await save("last.names", "Reed", 2)).status).toBe(200);
    expect(await tags()).toBe(1);
    // Still hidden after it: refused before the tag, whichever name it leaves.
    expect((await env.PLAYERS.getByName(account.player_id).hideName(account.player_id, Date.now())).ok).toBe(true);
    expect(await code(await save("last.names", "Clover", 1))).toEqual({ status: 409, code: "names_hidden" });
    expect(await code(await save("other.names", "Reed", 1))).toEqual({ status: 409, code: "names_hidden" });
    expect(await tags()).toBe(1);
    expect((await save("other.names", "Clover", 1)).status).toBe(200);
    expect(await tags()).toBe(0);
  });
  it("leave the older app's renaming as it was: two free, then 1,000 Pollen, no tag touched", async () => {
    const account = await create();
    await fund(account, 0, 1500);
    const old = await (await call("/v1/profile/username", "GET", account, undefined, {})).json<Record<string, unknown>>();
    expect(old).not.toHaveProperty("name_tags");
    expect((await claim(account, "old.one", { pollen_price: 0 }, {})).status).toBe(200);
    expect((await claim(account, "old.two", { pollen_price: 0 }, {})).status).toBe(200);
    expect(await code(await claim(account, "old.three", {}, {}))).toEqual({ status: 409, code: "name_change_price" });
    expect((await claim(account, "old.three", { pollen_price: 1000 }, {})).status).toBe(200);
    expect(await inAccount(account, storage => [walletBalance(storage, Date.now()), itemCount(storage, "name_tag")])).toEqual([500, 1]);
    // An app with items that showed no count is refused on this route too, whatever Pollen price it shows.
    await fund(account, 0, 1500);
    const before = await inAccount(account, storage => walletBalance(storage, Date.now()));
    expect((await claim(account, "new.app", { pollen_price: 1000 }, NEW)).status).not.toBe(200);
    expect((await claim(account, "new.app", {}, NEW)).status).not.toBe(200);
    expect(await inAccount(account, storage => [walletBalance(storage, Date.now()), itemCount(storage, "name_tag")])).toEqual([before, 1]);
  });
  it("rename for a tag on the display name route too, the old body unchanged", async () => {
    const account = await create();
    const put = (display_name: string, revision: number, extra: Record<string, unknown> = { name_tags: 1 }, headers: Record<string, string> = NEW) =>
      call("/v1/profile/name", "PUT", account, { schema_version: 1, display_name, revision, ...extra }, headers, { ...ON, USERNAMES_ENABLED: "false" });
    expect((await put("Fern", 1)).status).toBe(200);
    expect((await read(account, NEW, { ...ON, USERNAMES_ENABLED: "false" })).items).toMatchObject({ name_tag_cost: 1 });
    expect((await put("Moss", 2)).status).toBe(200);
    expect((await put("Moss", 2)).status).toBe(200);
    expect(await inAccount(account, storage => itemCount(storage, "name_tag"))).toBe(0);
    expect(await code(await put("Reed", 3, { name_tags: 0 }))).toEqual({ status: 402, code: "items_short" });
    // An app with items that had not read its wallet sends no count: never renamed for Pollen or free.
    expect(await code(await put("Reed", 3, { pollen_price: 0 }))).toEqual({ status: 402, code: "items_short" });
    expect(await code(await put("Reed", 3, {}))).toEqual({ status: 402, code: "items_short" });
    // An older app is priced as ever: two names set, so this one costs Pollen, not a tag.
    expect(await code(await put("Reed", 3, { pollen_price: 0 }, {}))).toEqual({ status: 409, code: "name_change_price" });
  });
});
