import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { CHAPTERS } from "../src/v2/chapters";
import type { CheckpointV2 } from "../src/v2/protocol";
import { encodeProof } from "../src/leaderboards/proofs";
import { entryId, pairKey, type LeaderboardRun } from "../src/leaderboards/run";
import { RELAY_FLAG, RELAY_KEY } from "./relay-chain";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { forgetCachedListings } from "../src/duels/public-list";
import { spotFor, type JoinAs } from "../src/duels/public";
import { DIRECTORY_NAME } from "../src/duels/directory";
import { MAX_DUELS_PER_PAIR, MAX_RECENT_DUELS, PUBLIC_OPEN_MS } from "../src/duels/rules";
import type { Duel, DuelView } from "../src/duels/model";
import { POLLEN_CLIENT, configJson } from "./config";
import { countAllRequests } from "./meter";
import { PUBLIC_DUELS_HEADER, PUBLIC_TERMS_VERSION, TERMS_VERSION } from "../src/public-policy";
import spots from "../../game/tests/fixtures/public_duels/spots.json";

// Public duels end to end through the Worker (duels/public.ts, public-routes.ts): the list, posting, joining in any
// order, leaving, the masked rooms, blocks, reports, friend asks and the held extra. Synthetic identities only.
type Account = { player_id: string; device_token: string; recovery_code: string };
type Any = Record<string, unknown>;
type Row = { duel_id: string; board: string; mine: boolean; sides: { steps: number; seats: { open: boolean; label: string | null; you?: true }[] }[] };
const SECRET = "synthetic-pollen-secret-for-tests-only-0003";
const OPERATOR = "o".repeat(43);
const ON = { CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", "DISPLAY_NAMES_ENABLED", RELAY_FLAG] }), POLLEN_SECRET: SECRET, SAFETY_OPERATOR_TOKEN: OPERATOR };
const OFF = { ...ON, CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", RELAY_FLAG] }) };
const RELAY = "relay-isles@3";
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, unknown> = ON, headers: Record<string, string> = {}): Promise<Response> {
  return worker.fetch(new Request("https://public.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2." + (++address % 250), "X-AfterYou-Pollen": "1", ...POLLEN_CLIENT,
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), Object.assign({ ...env }, vars) as Env);
}
async function ok<T = Any>(response: Promise<Response>, status = 200): Promise<T> {
  const answer = await response;
  const text = await answer.text();
  expect(answer.status, text).toBe(status);
  return JSON.parse(text) as T;
}
const errorOf = async (response: Promise<Response>) => (await (await response).json<{ error: Any }>()).error;
async function create(): Promise<Account> { return ok<Account>(call("/v1/identity", "POST", undefined, {}), 201); }
async function befriend(a: Account, b: Account): Promise<void> {
  const { request_id } = await ok<{ request_id: string }>(call("/v1/friends/request", "POST", a, { schema_version: 1, friend_code: b.player_id }));
  await ok(call("/v1/friends/accept", "POST", b, { schema_version: 1, player_id: a.player_id, request_id }));
}
async function partner(a: Account, b: Account): Promise<void> {
  await befriend(a, b);
  await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
  await ok(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }));
}
/** Accepts the public duel rules, as the phone's rules screen does. */
async function acceptRules(account: Account): Promise<void> {
  const knows = { [PUBLIC_DUELS_HEADER]: "1" };
  const { terms_version } = await ok<{ terms_version: string }>(call("/v1/safety/terms", "GET", account, undefined, ON, knows));
  expect(terms_version).toBe(PUBLIC_TERMS_VERSION);
  await ok(call("/v1/safety/terms", "POST", account, { schema_version: 1, terms_version }, ON, knows));
}
/** A player with the community rules accepted; public duels are on by default, so nothing else. */
async function player(): Promise<Account> {
  const account = await create();
  await acceptRules(account);
  return account;
}
const setSwitch = (account: Account, on: boolean) => call("/v1/duels/public/me", "PUT", account, { schema_version: 1, on });
const post = (account: Account, as: JoinAs = "alone", key = crypto.randomUUID(), vars: Record<string, unknown> = ON) =>
  call("/v1/duels/public", "POST", account, { schema_version: 1, idempotency_key: key, board: RELAY, as }, vars);
/** The costly class's 5 a minute (limits.ts) let through, for a test that posts more than that on purpose. */
const UNLIMITED = { ...ON, TESTER_CODE_LIMITER: { limit: async () => ({ success: true }) } };
const join = (account: Account, duel: { duel_id: string }, as: JoinAs = "alone", seat: number | null = null, key = crypto.randomUUID()) =>
  call(`/v1/duels/public/${RELAY}/${duel.duel_id}/join`, "POST", account, { schema_version: 1, idempotency_key: key, as, seat });
const detail = (account: Account, duel: { duel_id: string }) => ok<{ duel: DuelView; held?: Any; pay?: Any }>(call(`/v1/duels/${RELAY}/${duel.duel_id}`, "GET", account));
/** The list as `account` reads it, once the board's change reached the directory (it goes after the board's reply). */
async function listFor(account: Account, until: (rows: Row[]) => boolean = () => true, scope = "all"): Promise<{ rows: Row[]; text: string }> {
  for (let tries = 0; ; tries++) {
    await forgetCachedListings();
    const answer = await call(`/v1/duels/public/list/${scope}/newest/0`, "GET", account);
    const text = await answer.text();
    expect(answer.status, text).toBe(200);
    const rows = (JSON.parse(text) as { rows: Row[] }).rows;
    if (until(rows) || tries >= 20) return { rows, text };
    await new Promise(resolve => setTimeout(resolve, 25));
  }
}
const boardDuel = (id: string) => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) =>
  JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", id).one().data) as Duel);
const rewriteDuel = (id: string, change: (duel: Duel) => void) => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => {
  const duel = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", id).one().data) as Duel;
  change(duel);
  ctx.storage.sql.exec("UPDATE duels SET data=? WHERE duel_id=?", JSON.stringify(duel), id);
});
const shared = env as unknown as Record<string, unknown>;
beforeEach(async () => { shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); await forgetCachedListings(); });
afterEach(async () => { delete shared.POLLEN_SECRET; await reset(); });

describe("spot rules", () => {
  it("answer the shared table the phone reads too", () => {
    for (const item of spots.cases) {
      const answer = spotFor(item.seats, item.as as JoinAs, item.wanted);
      expect(answer, item.name).toEqual("seat" in item ? { seat: item.seat } : { reason: item.reason });
    }
  });
});

describe("public duels", () => {
  it("are absent while PUBLIC_DUELS is off, and the lobby and capability say nothing of them", async () => {
    const a = await create();
    for (const [path, method, body] of [["/v1/duels/public/list/all/newest/0", "GET"], ["/v1/duels/public", "POST", { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, as: "alone" }],
      ["/v1/duels/public/me", "PUT", { schema_version: 1, on: true }]] as [string, string, unknown?][]) expect((await call(path, method, a, body, OFF)).status, path).toBe(method === "PUT" ? 405 : 404);
    const lobby = await ok<Any>(call("/v1/duels", "GET", a, undefined, OFF));
    expect(lobby).not.toHaveProperty("public");
    const caps = await ok<Any>(call("/v2/capabilities", "GET", a, undefined, OFF, { "X-AfterYou-Duels": "1" }));
    expect(caps).not.toHaveProperty("public_duels_version");
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, ON, { "X-AfterYou-Duels": "1" }))).toMatchObject({ public_duels_version: 1 });
  });

  it("show the public duel rules only to phones that know them, so older phones keep the rules and photo checks they know", async () => {
    const a = await create();
    expect(await ok<Any>(call("/v1/safety/config", "GET", a))).toMatchObject({ terms_version: TERMS_VERSION });
    expect(await ok<Any>(call("/v1/safety/config", "GET", a, undefined, ON, { [PUBLIC_DUELS_HEADER]: "1" }))).toMatchObject({ terms_version: PUBLIC_TERMS_VERSION });
    expect(await ok<Any>(call("/v1/safety/config", "GET", a, undefined, OFF, { [PUBLIC_DUELS_HEADER]: "1" }))).toMatchObject({ terms_version: TERMS_VERSION });
    // An older phone's acceptance stands for photos; it never covers the newer rules, and the lobby says so.
    await ok(call("/v1/safety/terms", "POST", a, { schema_version: 1, terms_version: TERMS_VERSION }));
    expect(await ok<Any>(call("/v1/safety/terms", "GET", a))).toMatchObject({ accepted: true });
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ rules: false, partner_rules: null });
    expect(await ok<Any>(call("/v1/safety/terms", "GET", a, undefined, ON, { [PUBLIC_DUELS_HEADER]: "1" }))).toMatchObject({ accepted: false });
    expect((await errorOf(call("/v1/duels/public/me", "PUT", a, { schema_version: 1, on: true })))).toMatchObject({ code: "terms_acceptance_required" });
    // An older phone posting the newer rules is refused; the newer acceptance covers the older rules.
    expect((await call("/v1/safety/terms", "POST", a, { schema_version: 1, terms_version: PUBLIC_TERMS_VERSION })).status).toBe(409);
    const blocks = await ok<Any>(call("/v1/safety/blocks", "GET", a));
    expect(Object.keys(blocks).sort()).toEqual(["blocked_players", "schema_version"]);
    expect(await ok<Any>(call("/v1/safety/blocks", "GET", a, undefined, ON, { [PUBLIC_DUELS_HEADER]: "1" }))).toMatchObject({ duel_blocks: [] });
  });

  it("send no acceptance time beside rules not accepted, so a phone that accepted only the photo rules can read the public ones and accept them", async () => {
    // game/services/safety_client.gd valid_terms: exactly four keys, a time only beside accepted true, null otherwise.
    const phoneTakes = (v: Any, version: string) => Object.keys(v).length === 4 && v.schema_version === 1 && v.terms_version === version && typeof v.accepted === "boolean" &&
      (v.accepted ? typeof v.accepted_at === "string" && v.accepted_at.length >= 20 && v.accepted_at.length <= 40 : v.accepted_at === null);
    const knows = { [PUBLIC_DUELS_HEADER]: "1" };
    const b = await create();
    const photo = await ok<Any>(call("/v1/safety/terms", "POST", b, { schema_version: 1, terms_version: TERMS_VERSION }));
    expect(phoneTakes(photo, TERMS_VERSION)).toBe(true);
    expect(await ok<Any>(call("/v1/safety/terms", "GET", b))).toEqual(photo);
    const config = await ok<Any>(call("/v1/safety/config", "GET", b, undefined, ON, knows));
    const unaccepted = await ok<Any>(call("/v1/safety/terms", "GET", b, undefined, ON, knows));
    expect(unaccepted).toEqual({ schema_version: 1, terms_version: PUBLIC_TERMS_VERSION, accepted: false, accepted_at: null });
    expect(phoneTakes(unaccepted, String(config.terms_version))).toBe(true);
    const accepted = await ok<Any>(call("/v1/safety/terms", "POST", b, { schema_version: 1, terms_version: config.terms_version }, ON, knows));
    expect(phoneTakes(accepted, PUBLIC_TERMS_VERSION) && accepted.accepted).toBe(true);
    expect(accepted.accepted_at).not.toBe(photo.accepted_at);
    expect(await ok<Any>(call("/v1/safety/terms", "GET", b, undefined, ON, knows))).toEqual(accepted);
    await ok(call("/v1/duels/public/me", "PUT", b, { schema_version: 1, on: true }, ON, knows));
  });

  it("serve the rules and privacy pages that say public duels are on unless turned off only while public duels are on", async () => {
    const page = async (path: string, vars: Record<string, unknown>) => (await call(path, "GET", undefined, undefined, vars)).text();
    for (const path of ["/privacy", "/community-rules"]) expect(await page(path, OFF), path).not.toMatch(/public duel/i);
    const rules = await page("/community-rules", ON), privacy = await page("/privacy", ON);
    expect(rules).toContain(`Version ${PUBLIC_TERMS_VERSION}. After You is for playing with friends. In public duels you can also play people you don't know yet.`);
    expect(rules).toContain("You agree to these rules before your first public duel.");
    expect(rules).toContain("Public duels are on unless you turn them off in Settings, for example on a child's phone.");
    expect(rules).not.toMatch(/turn them on|turning on public duels/);
    expect(privacy).toContain("Public duels let you duel players you don't know. They are on unless you turn them off in Settings, for example on a child's phone.");
    expect(privacy).toContain("In a public duel, players you don't know see your name only if you turn on Show my name");
    expect(privacy).toContain("room reference metadata (for a public duel, the duel and seat)");
    // Today's page otherwise: everything else on it is unchanged.
    expect(privacy.replace(/<p>Public duels let you[^]*?<\/p>| In a public duel, players[^"<]*?there\.| \(for a public duel, the duel and seat\)/g, "")).toBe(await page("/privacy", OFF));
  });

  it("are on by default and stored only when switched off, need the rules for every post and join, and a paused player can neither post nor join", async () => {
    const a = await create();
    // Never touched: on, with nothing stored, and the first post asks for the rules.
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ on: true, paused: false });
    expect((await errorOf(post(a))).code).toBe("terms_acceptance_required");
    expect((await errorOf(setSwitch(a, true))).code).toBe("terms_acceptance_required");
    // The Member object makes its table only on its first write (lazy-storage.ts).
    const member = () => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(a.player_id), async (_, ctx) =>
      ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='lb_member'").toArray().length
        ? ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").toArray()[0]?.data ?? null : null);
    expect(await member()).toBeNull();
    // Off is kept, needs no rules, and stops posting; on again needs the rules and stores nothing.
    expect(await ok<Any>(setSwitch(a, false))).toEqual({ schema_version: 1, on: false, show_name: false, paused: false });
    expect(JSON.parse((await member())!)).toMatchObject({ public_off: true });
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ on: false });
    await acceptRules(a);
    expect((await errorOf(post(a))).code).toBe("public_duels_off");
    expect(await ok<Any>(setSwitch(a, true))).toMatchObject({ on: true });
    expect(JSON.parse((await member())!)).not.toHaveProperty("public_off");
    await ok(post(a));
    const b = await player();
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", b))).public).toMatchObject({ version: 1, on: true, paused: false, partner_on: null, running: 0, rules: true, partner_rules: null });
    // A first post writes the Member row the pause goes into.
    await ok(post(b));
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(b.player_id), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE lb_member SET data=json_set(data,'$.public_paused',json('true')) WHERE id=1");
    });
    expect((await errorOf(post(b))).code).toBe("public_paused");
    // A post or join that was on its way when the player was paused (or switched off) learns it with its pointer, in the same request.
    const ref = { duel_id: "f".repeat(32), board: RELAY, at: Date.now(), public: true as const };
    expect(await env.LEADERBOARD_MEMBERS.getByName(b.player_id).addPublicRef(b.player_id, ref, Date.now())).toEqual({ open: false });
    expect(await env.LEADERBOARD_MEMBERS.getByName(a.player_id).addPublicRef(a.player_id, ref, Date.now())).toEqual({ open: true });
  });

  it("post to the list with no id in it, and a retried post answers the same duel", async () => {
    const [a, reader] = await Promise.all([player(), player()]);
    const key = crypto.randomUUID();
    const first = (await ok<{ duel: DuelView }>(post(a, "alone", key))).duel;
    expect((await ok<{ duel: DuelView }>(post(a, "alone", key))).duel.duel_id).toBe(first.duel_id);
    expect(first.public).toMatchObject({ seats_open: 3 });
    expect(first.sides[0].seats).toEqual([{ open: false, you: true, label: null }, { open: true, you: false, label: null }]);
    const { rows, text } = await listFor(reader, found => found.length > 0);
    expect(rows.map(row => row.duel_id)).toEqual([first.duel_id]);
    expect(rows[0]).toMatchObject({ mine: false, sides: [{ seats: [{ open: false, label: null }, { open: true, label: null }] }, { seats: [{ open: true }, { open: true }] }] });
    expect(text).not.toContain(a.player_id);
    const own = await listFor(a, found => found.length > 0);
    expect(own.rows[0]).toMatchObject({ mine: true, sides: [{ seats: [{ you: true }, { open: true }] }, {}] });
    // One chapter's scope lists it; another chapter's does not.
    expect((await listFor(reader, found => found.length > 0, RELAY)).rows).toHaveLength(1);
    expect((await listFor(reader, () => true, `${CHAPTERS[1].adapter.key.level_id}@${CHAPTERS[1].adapter.key.level_version}`)).rows).toHaveLength(0);
  });

  it("seat a lone joiner beside the poster first, answer a repeat with the same duel, and take a whole pair for a party", async () => {
    const [poster, lone, p1, p2] = await Promise.all([player(), player(), player(), player()]);
    await partner(p1, p2);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    const joined = (await ok<{ duel: DuelView }>(join(lone, posted))).duel;
    expect(joined.mine).toBe(0);
    expect(joined.sides[0].seats).toEqual([{ open: false, you: false, label: null }, { open: false, you: true, label: null }]);
    // A stranger's id never shows; the partner seat reads as taken, its member null.
    expect(joined.sides[0].members).toEqual([null, lone.player_id]);
    expect((await ok<{ duel: DuelView }>(join(lone, posted))).duel.duel_id).toBe(posted.duel_id);
    const party = (await ok<{ duel: DuelView }>(join(p1, posted, "party"))).duel;
    expect(party.mine).toBe(1);
    // A party knows each other: ids shown on their own side, strangers still hidden.
    expect(party.sides[1]!.members.sort()).toEqual([p1.player_id, p2.player_id].sort());
    expect(party.sides[0].members).toEqual([null, null]);
    expect(party.public?.seats_open).toBe(0);
    expect(JSON.stringify(party)).not.toContain(poster.player_id);
    // Full: off the list.
    expect((await listFor(lone, found => found.length === 0)).rows).toHaveLength(0);
    // Maya is told at once; the party's duel is on her lobby.
    expect((await ok<{ duels: DuelView[] }>(call("/v1/duels", "GET", p2))).duels.map(view => view.duel_id)).toContain(posted.duel_id);
  });

  it("let only one of two parties take the last pair spot, and the loser gets spot_taken every time", async () => {
    const [poster, lone, p1, p2, q1, q2] = await Promise.all([player(), player(), player(), player(), player(), player()]);
    await partner(p1, p2); await partner(q1, q2);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await ok(join(lone, posted));
    const answers = await Promise.all([join(p1, posted, "party"), join(q1, posted, "party")]);
    const statuses = answers.map(answer => answer.status).sort();
    expect(statuses).toEqual([200, 409]);
    const loser = answers[0].status === 409 ? q1 : p1;
    const lost = await errorOf(join(answers[0].status === 409 ? p1 : q1, posted, "party"));
    expect(lost).toMatchObject({ code: "spot_taken", row: null });
    void loser;
  });

  it("refuse a join after the spots closed, and end the duel as nobody_joined with no win or loss", async () => {
    const [poster, late] = await Promise.all([player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await rewriteDuel(posted.duel_id, duel => { duel.public!.open_until_ms = Date.now() - 1; duel.public!.posted_ms -= PUBLIC_OPEN_MS; });
    expect((await errorOf(join(late, posted))).code).toBe("spot_taken");
    const view = (await detail(poster, posted)).duel;
    expect([view.status, view.result?.reason, view.result?.outcome]).toEqual(["unfinished", "nobody_joined", "none"]);
  });

  it("read a list page again for auth and the reader's Member row only, and read their own blocks afresh once a block changes their safety token", async () => {
    const [poster, reader] = await Promise.all([player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await listFor(reader, rows => rows.some(row => row.duel_id === posted.duel_id));
    const page = () => countAllRequests(env, async () => ok<{ rows: Row[] }>(call("/v1/duels/public/list/all/newest/0", "GET", reader)));
    // The listing is cached in this isolate too, so a page read again is auth and the Member row: 2 requests (it was 3).
    const again = await page();
    expect(again.value.rows.map(row => row.duel_id)).toContain(posted.duel_id);
    expect(again.calls.sort()).toEqual(["LEADERBOARD_MEMBERS.read", "PLAYERS.authorizeNamed"]);
    // A block (here of the poster, through the seat) gives the reader a new token: the next page reads their blocks and hides the duel.
    await ok(join(reader, posted));
    await ok(call(`/v1/duels/public/${RELAY}/${posted.duel_id}/block`, "POST", reader, { schema_version: 1, seat: 0 }));
    const second = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await forgetCachedListings();
    const after = await page();
    expect(after.calls).toContain("SAFETY_PROFILES.blocks");
    expect(after.value.rows.map(row => row.duel_id)).not.toContain(second.duel_id);
  });

  it("block by seat, leaving the duel for your own partner, list the block by handle only, and hide the blocker's duels from the blocked", async () => {
    const [poster, lone, reader] = await Promise.all([player(), player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await ok(join(lone, posted));
    const blocked = await ok<{ blocked: boolean; left: boolean }>(call(`/v1/duels/public/${RELAY}/${posted.duel_id}/block`, "POST", lone, { schema_version: 1, seat: 0 }));
    expect(blocked).toEqual({ schema_version: 1, blocked: true, left: true });
    const list = await ok<{ blocked_players: string[]; duel_blocks: { handle: string; label: string | null }[] }>(call("/v1/safety/blocks", "GET", lone, undefined, ON, { [PUBLIC_DUELS_HEADER]: "1" }));
    expect(list.blocked_players).toEqual([]);
    // An older phone never sees the id either, only without the handles.
    expect(await ok<Any>(call("/v1/safety/blocks", "GET", lone))).toEqual({ schema_version: 1, blocked_players: [] });
    expect(list.duel_blocks).toHaveLength(1);
    expect(JSON.stringify(list)).not.toContain(poster.player_id);
    // The poster's next post never lists for the player who blocked them, or for the poster from theirs.
    const again = (await ok<{ duel: DuelView }>(post(poster))).duel;
    expect((await listFor(reader, rows => rows.some(row => row.duel_id === again.duel_id))).rows.map(row => row.duel_id)).toContain(again.duel_id);
    expect((await listFor(lone)).rows.map(row => row.duel_id)).not.toContain(again.duel_id);
    expect((await errorOf(join(lone, again))).code).toBe("spot_taken");
    await ok(call(`/v1/safety/blocks/duel/${list.duel_blocks[0].handle}`, "DELETE", lone));
    expect((await ok<{ duel_blocks: unknown[] }>(call("/v1/safety/blocks", "GET", lone, undefined, ON, { [PUBLIC_DUELS_HEADER]: "1" }))).duel_blocks).toEqual([]);
  });

  const memberRow = (account: Account) => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(account.player_id), async (_, ctx) =>
    ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").toArray()[0]?.data ?? null);
  const DAY = 86_400_000;
  type Member = { public_paused?: true; public_until?: number; public_held?: true; public_warned_at?: number; public_strikes: { n: number; at: number } };
  /** Moves a player's pause end, last warning and strike clock back by `ms`, as if that much time had passed. */
  const rewind = (account: Account, ms: number) => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(account.player_id), async (_, ctx) => {
    const row = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").one().data);
    if (row.public_until) row.public_until -= ms;
    if (row.public_warned_at) row.public_warned_at -= ms;
    if (row.public_strikes) row.public_strikes.at -= ms;
    ctx.storage.sql.exec("UPDATE lb_member SET data=? WHERE id=1", JSON.stringify(row));
  });
  /** Three different reporters at the real clock, straight on the member (the routes' countReport does the same). */
  const threeReports = async (account: Account) => {
    let last: { state: Member } | null = null;
    for (const from of ["a", "b", "c"]) last = { ...(await env.LEADERBOARD_MEMBERS.getByName(account.player_id).publicReport(from + "-reporter", Date.now())) } as unknown as { state: Member };
    return last!.state;
  };
  const stateOf = async (account: Account) => JSON.parse((await memberRow(account))!) as Member;

  it("pause lengths climb a ladder: warning, 3, 7, 14, 30, 180, 365 days, then 365 for every further one", async () => {
    const target = await player();
    await ok(post(target));
    const steps = [0, 3, 7, 14, 30, 180, 365, 365, 365];
    for (const [index, days] of steps.entries()) {
      const before = Date.now(), state = await threeReports(target);
      expect(state.public_strikes.n, String(index)).toBe(index + 1);
      if (days === 0) {
        expect(state.public_paused).toBeUndefined();
        expect(state.public_warned_at).toBeGreaterThanOrEqual(before);
      } else {
        expect(state.public_paused).toBe(true);
        expect(state.public_until! - before).toBeGreaterThanOrEqual(days * DAY);
        expect(state.public_until! - before).toBeLessThan(days * DAY + 60_000);
        await rewind(target, days * DAY); // The pause is over; the strike's clean time is not (only just started).
        expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public.paused).toBe(false);
      }
    }
  });

  it("a pause is still on before its end, ends on its own with the counted reports cleared, and takes three fresh reporters to start again", async () => {
    const target = await player();
    await ok(post(target));
    await threeReports(target); // warning
    await threeReports(target); // 3 days
    await rewind(target, 3 * DAY - 60_000);
    expect((await errorOf(post(target))).code).toBe("public_paused");
    await rewind(target, 120_000);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public.paused).toBe(false);
    await ok(post(target));
    // Two reporters are not enough again: the old three were cleared.
    for (const from of ["a-reporter", "b-reporter"]) await env.LEADERBOARD_MEMBERS.getByName(target.player_id).publicReport(from, Date.now());
    expect((await stateOf(target)).public_paused).toBeUndefined();
    expect((await env.LEADERBOARD_MEMBERS.getByName(target.player_id).publicReport("c-reporter", Date.now())).paused_now).toBe(true);
    expect((await stateOf(target)).public_strikes.n).toBe(3);
  });

  it("strikes drop one after 6 clean months, reset after 12, and a new strike restarts the clock", async () => {
    const [six, twelve, between] = await Promise.all([player(), player(), player()]);
    for (const account of [six, twelve, between]) { await ok(post(account)); await threeReports(account); await threeReports(account); await rewind(account, 3 * DAY); }
    // Two strikes each; the clock runs from the end of the last pause.
    await rewind(six, 184 * DAY);
    expect((await threeReports(six)).public_strikes.n).toBe(2); // 2 - 1 + 1: the third strike is only the 2nd step, a 3 day pause
    expect((await stateOf(six)).public_until! - Date.now()).toBeLessThan(3 * DAY + 60_000);
    await rewind(twelve, 366 * DAY);
    expect((await threeReports(twelve)).public_strikes.n).toBe(1); // back to a warning
    expect((await stateOf(twelve)).public_paused).toBeUndefined();
    // Five months clean, then a new strike: its clock starts then, so five more months later nothing has dropped.
    await rewind(between, 150 * DAY);
    const struck = await threeReports(between); // 3rd strike, 7 days
    expect(struck.public_strikes.n).toBe(3);
    await rewind(between, 7 * DAY + 150 * DAY);
    expect((await threeReports(between)).public_strikes.n).toBe(4);
  });

  it("an operator hold keeps a pause with no end, and a clear lifts it and takes the strike back", async () => {
    const [target, held] = await Promise.all([player(), player()]);
    const operator = (account: Account, body: Record<string, unknown>) =>
      ok<Any>(call(`/operator/safety/players/${account.player_id}/public-unpause`, "POST", undefined, { schema_version: 1, ...body }, ON, { Authorization: "Bearer " + OPERATOR }));
    for (const account of [target, held]) { await ok(post(account)); await threeReports(account); await threeReports(account); }
    expect(await operator(held, { hold: true })).toMatchObject({ held: true });
    await rewind(held, 400 * DAY);
    expect(await stateOf(held)).toMatchObject({ public_paused: true, public_held: true });
    expect((await errorOf(post(held))).code).toBe("public_paused");
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", held))).public.paused).toBe(true);
    await operator(held, {});
    expect(await stateOf(held)).toMatchObject({ public_strikes: { n: 1 } });
    expect((await stateOf(held)).public_paused).toBeUndefined();
    // Clearing a timed pause takes its strike back too: one warning left, then a repeat is the 3 day step again.
    await operator(target, {});
    expect((await threeReports(target)).public_strikes.n).toBe(2);
  });

  it("a pause stored the old way, with no end, starts at the first read after the deploy", async () => {
    const target = await player();
    await ok(post(target));
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(target.player_id), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE lb_member SET data=json_set(data,'$.public_paused',json('true')) WHERE id=1");
    });
    expect((await errorOf(post(target))).code).toBe("public_paused");
    const state = await stateOf(target);
    expect(state.public_until! - Date.now()).toBeLessThan(3 * DAY + 60_000);
    expect(state.public_until! - Date.now()).toBeGreaterThan(3 * DAY - 60_000);
    await rewind(target, 3 * DAY + 1000);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public.paused).toBe(false);
  });

  it("count reports from three different players in a week as a pause that takes the player's duels off the list", async () => {
    const [target, r1, r2, r3, reader] = await Promise.all([player(), player(), player(), player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(target))).duel;
    for (const reporter of [r1, r2, r3]) await ok(join(reporter, posted));
    const second = (await ok<{ duel: DuelView }>(post(target))).duel;
    const reportRound = async () => {
      for (const [reporter, again] of [[r1, false], [r1, true], [r2, false], [r3, false]] as [Account, boolean][]) {
        const receipt = await ok<Any>(call(`/v1/duels/public/${RELAY}/${posted.duel_id}/report`, "POST", reporter, { schema_version: 1, idempotency_key: crypto.randomUUID(), seat: 0, reason: "harassment" }));
        expect(receipt, String(again)).toMatchObject({ received: true });
      }
    };
    // The first three reporters are a warning: no pause, the counted reports clear, and the status says when.
    await reportRound();
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public).toMatchObject({ paused: false, warned_at: expect.any(Number) });
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", r1))).public).not.toHaveProperty("warned_at");
    expect(JSON.parse((await memberRow(target))!)).toMatchObject({ public_strikes: { n: 1 } });
    await reportRound();
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public).toMatchObject({ paused: true });
    expect((await listFor(reader, rows => !rows.some(row => row.duel_id === second.duel_id))).rows.map(row => row.duel_id)).not.toContain(second.duel_id);
    expect((await errorOf(post(target))).code).toBe("public_paused");
    // An operator's clear puts them back.
    await ok(call(`/operator/safety/players/${target.player_id}/public-unpause`, "POST", undefined, { schema_version: 1 }, ON, { Authorization: "Bearer " + OPERATOR }));
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public).toMatchObject({ paused: false });
    expect((await listFor(reader, rows => rows.some(row => row.duel_id === second.duel_id))).rows.map(row => row.duel_id)).toContain(second.duel_id);
  });

  it("never seat a player who switched off: their open duels leave the list, a join is refused, and neither a pause clear nor another player's change lists them", async () => {
    const [poster, other, lone, reader] = await Promise.all([player(), player(), player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    const shared = (await ok<{ duel: DuelView }>(post(other))).duel;
    await ok(join(poster, shared));
    expect((await listFor(reader, rows => rows.length === 2)).rows).toHaveLength(2);
    await ok(setSwitch(poster, false));
    // Both duels holding the poster are off the list, and the board refuses a join to either.
    expect((await listFor(reader, rows => rows.length === 0)).rows).toEqual([]);
    expect((await errorOf(join(lone, posted))).code).toBe("spot_taken");
    expect((await errorOf(join(lone, shared))).code).toBe("spot_taken");
    expect((await boardDuel(posted.duel_id)).public!.seats[0]).toMatchObject({ hidden: true });
    // A pause and its clear on the other player in the shared duel leave the poster's mark alone.
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(other.player_id), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE lb_member SET data=json_set(data,'$.public_paused',json('true')) WHERE id=1");
    });
    await ok(call(`/operator/safety/players/${other.player_id}/public-unpause`, "POST", undefined, { schema_version: 1 }, ON, { Authorization: "Bearer " + OPERATOR }));
    // The poster's own pause clear, while switched off, keeps them off the list too.
    await ok(call(`/operator/safety/players/${poster.player_id}/public-unpause`, "POST", undefined, { schema_version: 1 }, ON, { Authorization: "Bearer " + OPERATOR }));
    expect((await listFor(reader, () => true)).rows).toEqual([]);
    // On again: both come back.
    await ok(setSwitch(poster, true));
    expect((await listFor(reader, rows => rows.length === 2)).rows.map(row => row.duel_id).sort()).toEqual([posted.duel_id, shared.duel_id].sort());
    expect((await ok<{ duel: DuelView }>(join(lone, posted))).duel.duel_id).toBe(posted.duel_id);
    // A seat whose player switched off and then gave it back before entering starts clear for the next one.
    await ok(setSwitch(lone, false));
    expect((await boardDuel(posted.duel_id)).public!.seats[1]).toMatchObject({ hidden: true });
    await ok(call(`/v1/duels/${RELAY}/${posted.duel_id}/leave`, "POST", lone, { schema_version: 1 }));
    expect((await boardDuel(posted.duel_id)).public!.seats[1]).toEqual({ label: null });
    expect((await listFor(reader, rows => rows.some(row => row.duel_id === posted.duel_id))).rows.map(row => row.duel_id)).toContain(posted.duel_id);
    // An on sent again (its reply lost after a failed hiding) settles the marks again, though the switch did not change.
    await rewriteDuel(shared.duel_id, duel => { duel.public!.seats[0].hidden = true; });
    await forgetCachedListings();
    await ok(setSwitch(other, true));
    expect((await boardDuel(shared.duel_id)).public!.seats[0]).not.toHaveProperty("hidden");
  });

  it("hold a party's partner to the same switch and rules, and the lobby says whether the partner is open", async () => {
    const [a, b, poster] = await Promise.all([player(), create(), player()]);
    await befriend(a, b);
    await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
    // The accept's own answer says the rules are not accepted yet, so Maya's phone asks for them right after.
    expect((await ok<{ public: Any }>(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }))).public).toMatchObject({ rules: false, partner_rules: true });
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    // Maya never opened public duels: her switch is on by default, but she has not accepted the rules, and the lobby
    // says so from the party read it makes anyway, so the phone greys a party post or join before the tap.
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ on: true, partner_on: true, rules: true, partner_rules: false });
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", b))).public).toMatchObject({ rules: false, partner_rules: true });
    expect((await errorOf(post(a, "party"))).code).toBe("partner_rules_required");
    expect((await errorOf(join(a, posted, "party"))).code).toBe("partner_rules_required");
    await acceptRules(b);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ rules: true, partner_rules: true });
    await ok(setSwitch(b, false));
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ partner_on: false });
    expect((await errorOf(join(a, posted, "party"))).code).toBe("partner_public_off");
    await ok(setSwitch(b, true));
    expect((await ok<{ duel: DuelView }>(join(a, posted, "party"))).duel.mine).toBe(1);
  });

  it("keep each player's accepted rules on their Member row, written again when lost and never by an older phone", async () => {
    const [a, b] = await Promise.all([player(), create()]);
    await partner(a, b);
    const stored = (id: string) => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(id), async (_, ctx) =>
      (JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").toArray()[0]?.data ?? "{}") as Any).rules_version ?? null);
    expect(await stored(a.player_id)).toBe(PUBLIC_TERMS_VERSION);
    // An older phone accepts the rules it knows: nothing for public duels is written.
    await ok(call("/v1/safety/terms", "POST", b, { schema_version: 1, terms_version: TERMS_VERSION }));
    expect(await stored(b.player_id)).toBeNull();
    // The copy lost after the SafetyProfile took the rules: the lobby greys, the next accept or post writes it again.
    await acceptRules(b);
    const drop = (id: string) => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(id), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE lb_member SET data=json_remove(data,'$.rules_version') WHERE id=1");
    });
    await drop(b.player_id);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ partner_rules: false });
    await acceptRules(b);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ partner_rules: true });
    await drop(b.player_id);
    await ok(post(a, "party"));
    expect(await stored(b.player_id)).toBe(PUBLIC_TERMS_VERSION);
    // With public duels off the lobby has no public part at all, and an accept then writes nothing.
    const c = await create();
    expect((await ok<Any>(call("/v1/duels", "GET", c, undefined, OFF))).public).toBeUndefined();
    await ok(call("/v1/safety/terms", "POST", c, { schema_version: 1, terms_version: TERMS_VERSION }, OFF, { [PUBLIC_DUELS_HEADER]: "1" }));
    expect(await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(c.player_id), async (_, ctx) =>
      ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='lb_member'").toArray().length)).toBe(0);
  });

  it("send a friend request by seat only once the duel is over, which the asker's own list does not show until accepted", async () => {
    const [poster, lone] = await Promise.all([player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await ok(join(lone, posted));
    const ask = () => call(`/v1/duels/public/${RELAY}/${posted.duel_id}/friend`, "POST", lone, { schema_version: 1, seat: 0 });
    expect((await errorOf(ask())).code).toBe("duel_not_over");
    await rewriteDuel(posted.duel_id, duel => { duel.status = "unfinished"; duel.result = { winner: null, reason: "stalled", decided_ms: Date.now(), margin_ticks: null }; });
    expect(await ok<Any>(ask())).toEqual({ schema_version: 1, sent: true });
    const asker = await (await call("/v1/friends", "GET", lone)).text();
    expect(asker).not.toContain(poster.player_id);
    const asked = await ok<{ friends: { player_id: string; status: string; request_id: string }[] }>(call("/v1/friends", "GET", poster));
    expect(asked.friends).toEqual([expect.objectContaining({ player_id: lone.player_id, status: "incoming" })]);
    await ok(call("/v1/friends/accept", "POST", poster, { schema_version: 1, player_id: lone.player_id, request_id: asked.friends[0].request_id }));
    expect(await (await call("/v1/friends", "GET", lone)).text()).toContain(poster.player_id);
  });

  it("share one limit of 30 with friend duels and ghost races: posts past it are refused, and so is a friend challenge or a race", async () => {
    const [a1, a2, b1, b2] = await Promise.all([player(), player(), player(), player()]);
    await partner(a1, a2); await partner(b1, b2); await befriend(a1, b1);
    for (let index = 0; index < MAX_DUELS_PER_PAIR; index++) await ok(post(a1, "alone", crypto.randomUUID(), UNLIMITED));
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a1))).public).toMatchObject({ running: MAX_DUELS_PER_PAIR });
    expect((await errorOf(post(a1, "alone", crypto.randomUUID(), UNLIMITED))).code).toBe("duel_limit_reached");
    const challenge = call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY });
    expect((await errorOf(challenge)).code).toBe("duel_limit_reached");
    // A ranked run on the board to race.
    const members: [string, string] = ["x".repeat(22), "y".repeat(22)], checkpoint = { stage_index: 2, marker: 1 } as never as CheckpointV2;
    const ranked: LeaderboardRun = { schema_version: 1, board: RELAY, entry_id: await entryId("z".repeat(22), 0), pair_key: await pairKey(...members), members, ticks: 300, finished_at: new Date(1000).toISOString(), finished_ms: 1000,
      chapter: { ...RELAY_KEY }, simulation_version: 20, checkpoint, proof: await encodeProof(checkpoint) };
    const stub = env.LEADERBOARD_BOARDS.getByName(RELAY);
    await stub.submit(RELAY, ranked);
    await stub.standings(RELAY, [{ entry_id: ranked.entry_id, eligible: true, reason: "", members: [{ show: false, name: null, rev: 0 }, { show: false, name: null, rev: 0 }] }]);
    const work = (await stub.pendingWork()).replay.find(item => item.entry_id === ranked.entry_id)!;
    await stub.verdicts(RELAY, [{ entry_id: ranked.entry_id, proof_hash: work.proof_hash, valid: true, measured_ticks: 300, reason: "" }], 1);
    await forgetViews(boardKeys());
    const race = call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: ranked.entry_id });
    expect((await errorOf(race)).code).toBe("duel_limit_reached");
  });

  it("refuse a post from a player who started the most duels this week", async () => {
    const a1 = await player(), now = Date.now();
    const refs = Array.from({ length: MAX_RECENT_DUELS }, (_, index) => ({ duel_id: index.toString(16).padStart(32, "c"), board: RELAY, at: now }));
    await env.LEADERBOARD_MEMBERS.getByName(a1.player_id).partyApply(a1.player_id, { kind: "add_duels", refs }, now);
    expect((await errorOf(post(a1, "alone", crypto.randomUUID(), UNLIMITED))).code).toBe("duel_limit_reached");
  });

  it("keep the directory's rows only while listed, and drop an erased player's rows", async () => {
    const [poster, lone] = await Promise.all([player(), player()]);
    const posted = (await ok<{ duel: DuelView }>(post(poster))).duel;
    await listFor(lone, rows => rows.length === 1);
    await ok(call("/v1/identity", "DELETE", poster));
    const rows = await runInDurableObject(env.PUBLIC_DUEL_DIRECTORY.getByName(DIRECTORY_NAME), async (_, ctx) => ctx.storage.sql.exec<{ data: string }>("SELECT data FROM listings").toArray());
    expect(rows.map(row => row.data).join()).not.toContain(poster.player_id);
    expect((await listFor(lone, found => found.length === 0)).rows).toHaveLength(0);
    void posted;
  });

  describe("the profile Report by seat (POST /v1/safety/report, room_family duel)", () => {
    const seatReport = (account: Account, duel: { duel_id: string }, seat: number, key = crypto.randomUUID()) =>
      call("/v1/safety/report", "POST", account, { schema_version: 1, idempotency_key: key, room_family: "duel", room_id: duel.duel_id.slice(0, 22), reason: "harassment", photo: null, duel: { board: RELAY, duel_id: duel.duel_id, seat } });
    const DAY = 86_400_000;

    it("resolves the seat on the server, never returns the id, and counts toward the pause like an in-duel report", async () => {
      const [target, reporter, other] = await Promise.all([player(), player(), player()]);
      const posted = (await ok<{ duel: DuelView }>(post(target))).duel;
      await ok(join(reporter, posted));
      const key = crypto.randomUUID();
      const receipt = await ok<Any>(seatReport(reporter, posted, 0, key));
      expect(receipt).toMatchObject({ received: true });
      expect(JSON.stringify(receipt)).not.toContain(target.player_id);
      // The same key again is the same receipt.
      expect(await ok<Any>(seatReport(reporter, posted, 0, key))).toEqual(receipt);
      // It is counted: the target's row notes the reporter.
      const row = JSON.parse((await memberRow(target))!) as Any;
      expect(JSON.stringify(row)).toContain("public_reports");
      // The stored report names the resolved player.
      const stored = await runInDurableObject(env.SAFETY_INBOX.getByName("moderation-v1"), async (_, ctx) => JSON.stringify([...ctx.storage.sql.exec("SELECT data FROM safety_reports").toArray()]));
      expect(stored).toContain(target.player_id);
      void other;
    });

    it("refuses with report_needs_match for a wrong duel, a reporter who did not sit in it, and an old duel", async () => {
      const [target, reporter, outsider] = await Promise.all([player(), player(), player()]);
      const posted = (await ok<{ duel: DuelView }>(post(target))).duel;
      await ok(join(reporter, posted));
      const wrong = { duel_id: "f".repeat(32) };
      expect((await errorOf(seatReport(reporter, wrong, 0))).code).toBe("report_needs_match");
      expect((await errorOf(seatReport(outsider, posted, 0))).code).toBe("report_needs_match");
      await rewriteDuel(posted.duel_id, duel => { duel.updated_ms -= 31 * DAY; });
      expect((await errorOf(seatReport(reporter, posted, 0))).code).toBe("report_needs_match");
    });
  });
});
