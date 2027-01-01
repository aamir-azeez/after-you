import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import type { CheckpointV2 } from "../src/v2/protocol";
import { encodeProof } from "../src/leaderboards/proofs";
import { entryId, pairKey, type LeaderboardRun } from "../src/leaderboards/run";
import { RELAY_FLAG, RELAY_KEY } from "./relay-chain";
import { boardKeys } from "../src/leaderboards/boards";
import { forgetViews } from "../src/leaderboards/view-cache";
import { MAX_DUELS_PER_PAIR } from "../src/duels/rules";
import type { Duel } from "../src/duels/model";
import { madePublicDuel } from "./public-duel";
import { POLLEN_CLIENT, configJson } from "./config";
import { PUBLIC_DUELS_HEADER, PUBLIC_TERMS_VERSION, TERMS_VERSION } from "../src/public-policy";

// Public duels end to end through the Worker (duels/public.ts, public-routes.ts), as the match queue makes them: the
// switch and the rules a queue join needs, pauses, leaving, blocks, reports and friend asks by seat. Synthetic identities only.
type Account = { player_id: string; device_token: string; recovery_code: string };
type Any = Record<string, unknown>;
const SECRET = "synthetic-pollen-secret-for-tests-only-0003";
const OPERATOR = "o".repeat(43);
const ON = { CONFIG: configJson({ features: ["LEADERBOARDS", "DUELS", "POLLEN_EARN", "PUBLIC_DUELS", "MATCH_QUEUE_DUELS", "DISPLAY_NAMES_ENABLED", RELAY_FLAG] }), POLLEN_SECRET: SECRET, SAFETY_OPERATOR_TOKEN: OPERATOR };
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
/** A duel queue join (queue/routes.ts), which holds its players to the switch, the pause and the rules (public-routes.ts joiners). */
const queueJoin = (account: Account) => call("/v1/queue/duel", "POST", account, { schema_version: 1, idempotency_key: crypto.randomUUID(), levels: [RELAY] });
/** A public duel the way the queue makes one (public-duel.ts), `players` seated in order. */
const made = (players: Account[], acquainted = players.length >= 2) => madePublicDuel(players.map(account => account.player_id), RELAY, acquainted);
const rewriteDuel = (id: string, change: (duel: Duel) => void) => runInDurableObject(env.LEADERBOARD_BOARDS.getByName(RELAY), async (_, ctx) => {
  const duel = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM duels WHERE duel_id=?", id).one().data) as Duel;
  change(duel);
  ctx.storage.sql.exec("UPDATE duels SET data=? WHERE duel_id=?", JSON.stringify(duel), id);
});
const shared = env as unknown as Record<string, unknown>;
beforeEach(async () => { shared.POLLEN_SECRET = SECRET; await forgetViews(boardKeys()); });
afterEach(async () => { delete shared.POLLEN_SECRET; await reset(); });

describe("public duels", () => {
  it("are absent while PUBLIC_DUELS is off, and the lobby and capability say nothing of them", async () => {
    const a = await create();
    for (const [path, method, body] of [["/v1/duels/public/list/all/newest/0", "GET"], ["/v1/duels/public/me", "PUT", { schema_version: 1, on: true }]] as [string, string, unknown?][])
      expect((await call(path, method, a, body, OFF)).status, path).toBe(method === "PUT" ? 405 : 404);
    const lobby = await ok<Any>(call("/v1/duels", "GET", a, undefined, OFF));
    expect(lobby).not.toHaveProperty("public");
    const caps = await ok<Any>(call("/v2/capabilities", "GET", a, undefined, OFF, { "X-AfterYou-Duels": "1" }));
    expect(caps).not.toHaveProperty("public_duels_version");
    expect(await ok<Any>(call("/v2/capabilities", "GET", a, undefined, ON, { "X-AfterYou-Duels": "1" }))).toMatchObject({ public_duels_version: 1 });
  });

  it("answer the old list read with an empty list, and no longer post or take a spot", async () => {
    const [a, poster] = await Promise.all([player(), player()]);
    const duel = await made([poster]);
    for (const scope of ["all", RELAY]) expect(await ok<Any>(call(`/v1/duels/public/list/${scope}/newest/0`, "GET", a))).toEqual({ schema_version: 1, page: 0, rows: [], next: null });
    expect(await ok<Any>(call("/v1/duels/public/list/all/almost_full/3", "GET", a))).toMatchObject({ page: 3, rows: [], next: null });
    expect((await call("/v1/duels/public", "POST", a, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, as: "alone" })).status).toBe(404);
    expect((await call(`/v1/duels/public/${RELAY}/${duel.duel_id}/join`, "POST", a, { schema_version: 1, idempotency_key: crypto.randomUUID(), as: "alone", seat: null })).status).toBe(404);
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
    expect(privacy).toContain("In a public duel, players you don't know see your name");
    for (const vars of [OFF, ON]) expect(await page("/privacy", vars)).toContain("Your friends and the people you play with can see how you chose for your pip to talk.");
    expect(privacy).toContain("room reference metadata (for a public duel, the duel and seat)");
    // Today's page otherwise: everything else on it is unchanged.
    expect(privacy.replace(/<p>Public duels let you[^]*?<\/p>| In a public duel, players[^"<]*?there\.| \(for a public duel, the duel and seat\)/g, "")).toBe(await page("/privacy", OFF));
  });

  it("are on by default and stored only when switched off, need the rules for every queue join, and a paused player cannot join", async () => {
    const a = await create();
    // Never touched: on, with nothing stored, and the first queue join asks for the rules.
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ on: true, paused: false });
    expect((await errorOf(queueJoin(a))).code).toBe("terms_acceptance_required");
    expect((await errorOf(setSwitch(a, true))).code).toBe("terms_acceptance_required");
    // The Member object makes its table only on its first write (lazy-storage.ts).
    const member = () => runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(a.player_id), async (_, ctx) =>
      ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='lb_member'").toArray().length
        ? ctx.storage.sql.exec<{ data: string }>("SELECT data FROM lb_member WHERE id=1").toArray()[0]?.data ?? null : null);
    expect(await member()).toBeNull();
    // Off is kept, needs no rules, and stops queue joins; on again needs the rules and stores nothing.
    expect(await ok<Any>(setSwitch(a, false))).toEqual({ schema_version: 1, on: false, show_name: true, paused: false });
    expect(JSON.parse((await member())!)).toMatchObject({ public_off: true });
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ on: false });
    await acceptRules(a);
    expect((await errorOf(queueJoin(a))).code).toBe("public_duels_off");
    expect(await ok<Any>(setSwitch(a, true))).toMatchObject({ on: true });
    expect(JSON.parse((await member())!)).not.toHaveProperty("public_off");
    await ok(queueJoin(a));
    const b = await player();
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", b))).public).toMatchObject({ version: 1, on: true, paused: false, partner_on: null, running: 0, rules: true, partner_rules: null });
    // A first queue join writes the Member row the pause goes into.
    await ok(queueJoin(b));
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(b.player_id), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE lb_member SET data=json_set(data,'$.public_paused',json('true')) WHERE id=1");
    });
    expect((await errorOf(queueJoin(b))).code).toBe("public_paused");
  });

  it("block by seat, leaving the duel for your own partner, and list the block by handle only", async () => {
    const [poster, lone, b1, b2] = await Promise.all([player(), player(), player(), player()]);
    const duel = await made([poster, lone, b1, b2], false);
    const blocked = await ok<{ blocked: boolean; left: boolean }>(call(`/v1/duels/public/${RELAY}/${duel.duel_id}/block`, "POST", lone, { schema_version: 1, seat: 0 }));
    expect(blocked).toEqual({ schema_version: 1, blocked: true, left: true });
    const list = await ok<{ blocked_players: string[]; duel_blocks: { handle: string; label: string | null }[] }>(call("/v1/safety/blocks", "GET", lone, undefined, ON, { [PUBLIC_DUELS_HEADER]: "1" }));
    expect(list.blocked_players).toEqual([]);
    // An older phone never sees the id either, only without the handles.
    expect(await ok<Any>(call("/v1/safety/blocks", "GET", lone))).toEqual({ schema_version: 1, blocked_players: [] });
    expect(list.duel_blocks).toHaveLength(1);
    expect(JSON.stringify(list)).not.toContain(poster.player_id);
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
    await made([target]);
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
    await made([target]);
    await threeReports(target); // warning
    await threeReports(target); // 3 days
    await rewind(target, 3 * DAY - 60_000);
    expect((await errorOf(queueJoin(target))).code).toBe("public_paused");
    await rewind(target, 120_000);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public.paused).toBe(false);
    await made([target]);
    // Two reporters are not enough again: the old three were cleared.
    for (const from of ["a-reporter", "b-reporter"]) await env.LEADERBOARD_MEMBERS.getByName(target.player_id).publicReport(from, Date.now());
    expect((await stateOf(target)).public_paused).toBeUndefined();
    expect((await env.LEADERBOARD_MEMBERS.getByName(target.player_id).publicReport("c-reporter", Date.now())).paused_now).toBe(true);
    expect((await stateOf(target)).public_strikes.n).toBe(3);
  });

  it("strikes drop one after 6 clean months, reset after 12, and a new strike restarts the clock", async () => {
    const [six, twelve, between] = await Promise.all([player(), player(), player()]);
    for (const account of [six, twelve, between]) { await made([account]); await threeReports(account); await threeReports(account); await rewind(account, 3 * DAY); }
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
    for (const account of [target, held]) { await made([account]); await threeReports(account); await threeReports(account); }
    expect(await operator(held, { hold: true })).toMatchObject({ held: true });
    await rewind(held, 400 * DAY);
    expect(await stateOf(held)).toMatchObject({ public_paused: true, public_held: true });
    expect((await errorOf(queueJoin(held))).code).toBe("public_paused");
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
    await made([target]);
    await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(target.player_id), async (_, ctx) => {
      ctx.storage.sql.exec("UPDATE lb_member SET data=json_set(data,'$.public_paused',json('true')) WHERE id=1");
    });
    expect((await errorOf(queueJoin(target))).code).toBe("public_paused");
    const state = await stateOf(target);
    expect(state.public_until! - Date.now()).toBeLessThan(3 * DAY + 60_000);
    expect(state.public_until! - Date.now()).toBeGreaterThan(3 * DAY - 60_000);
    await rewind(target, 3 * DAY + 1000);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public.paused).toBe(false);
  });

  it("count reports from three different players in a week as a warning, then a pause that stops the player's queue joins", async () => {
    const [target, r1, r2, r3] = await Promise.all([player(), player(), player(), player()]);
    const duel = await made([target, r1, r2, r3]);
    const reportRound = async () => {
      for (const [reporter, again] of [[r1, false], [r1, true], [r2, false], [r3, false]] as [Account, boolean][]) {
        const receipt = await ok<Any>(call(`/v1/duels/public/${RELAY}/${duel.duel_id}/report`, "POST", reporter, { schema_version: 1, idempotency_key: crypto.randomUUID(), seat: 0, reason: "harassment" }));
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
    expect((await errorOf(queueJoin(target))).code).toBe("public_paused");
    // An operator's clear lifts it.
    await ok(call(`/operator/safety/players/${target.player_id}/public-unpause`, "POST", undefined, { schema_version: 1 }, ON, { Authorization: "Bearer " + OPERATOR }));
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", target))).public).toMatchObject({ paused: false });
  });

  it("hold a party's partner to the same switch and rules, and the lobby says whether the partner is open", async () => {
    const [a, b] = await Promise.all([player(), create()]);
    await befriend(a, b);
    await ok(call("/v1/duels/party/invite", "POST", a, { schema_version: 1, friend: b.player_id }));
    // The accept's own answer says the rules are not accepted yet, so Maya's phone asks for them right after.
    expect((await ok<{ public: Any }>(call("/v1/duels/party/accept", "POST", b, { schema_version: 1, from: a.player_id }))).public).toMatchObject({ rules: false, partner_rules: true });
    // Maya never opened public duels: her switch is on by default, but she has not accepted the rules, and the lobby
    // says so from the party read it makes anyway.
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ on: true, partner_on: true, rules: true, partner_rules: false });
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", b))).public).toMatchObject({ rules: false, partner_rules: true });
    expect((await errorOf(queueJoin(a))).code).toBe("partner_rules_required");
    await acceptRules(b);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ rules: true, partner_rules: true });
    await ok(setSwitch(b, false));
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a))).public).toMatchObject({ partner_on: false });
    expect((await errorOf(queueJoin(a))).code).toBe("partner_public_off");
    await ok(setSwitch(b, true));
    await ok(queueJoin(a));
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
    await ok(queueJoin(a));
    expect(await stored(b.player_id)).toBe(PUBLIC_TERMS_VERSION);
    // With public duels off the lobby has no public part at all, and an accept then writes nothing.
    const c = await create();
    expect((await ok<Any>(call("/v1/duels", "GET", c, undefined, OFF))).public).toBeUndefined();
    await ok(call("/v1/safety/terms", "POST", c, { schema_version: 1, terms_version: TERMS_VERSION }, OFF, { [PUBLIC_DUELS_HEADER]: "1" }));
    expect(await runInDurableObject(env.LEADERBOARD_MEMBERS.getByName(c.player_id), async (_, ctx) =>
      ctx.storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='lb_member'").toArray().length)).toBe(0);
  });

  it("send a friend request by seat only once the duel is over, which the asker's own list does not show until accepted", async () => {
    const [poster, lone, b1, b2] = await Promise.all([player(), player(), player(), player()]);
    const posted = await made([poster, lone, b1, b2]);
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

  it("share one limit of 30 with friend duels and ghost races: a friend challenge past it is refused, and so is a race", async () => {
    const [a1, a2, b1, b2] = await Promise.all([player(), player(), player(), player()]);
    await partner(a1, a2); await partner(b1, b2); await befriend(a1, b1);
    for (let index = 0; index < MAX_DUELS_PER_PAIR; index++) await made([a1, a2, b1, b2]);
    expect((await ok<{ public: Any }>(call("/v1/duels", "GET", a1))).public).toMatchObject({ running: MAX_DUELS_PER_PAIR });
    const challenge = call("/v1/duels/challenge", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), friend: b1.player_id, board: RELAY });
    expect((await errorOf(challenge)).code).toBe("duel_limit_reached");
    // A ranked run on the board to race.
    const members: [string, string] = ["x".repeat(22), "y".repeat(22)], checkpoint = { stage_index: 2, marker: 1 } as never as CheckpointV2;
    const ranked: LeaderboardRun = { schema_version: 1, board: RELAY, entry_id: await entryId("z".repeat(22), 0), pair_key: await pairKey(...members), members, ticks: 300, finished_at: new Date(1000).toISOString(), finished_ms: 1000,
      chapter: { ...RELAY_KEY }, simulation_version: 20, checkpoint, proof: await encodeProof(checkpoint) };
    const stub = env.LEADERBOARD_BOARDS.getByName(RELAY);
    await stub.submit(RELAY, ranked);
    await stub.standings(RELAY, [{ entry_id: ranked.entry_id, eligible: true, reason: "", members: [{ name: null, rev: 0 }, { name: null, rev: 0 }] }]);
    const work = (await stub.pendingWork()).replay.find(item => item.entry_id === ranked.entry_id)!;
    await stub.verdicts(RELAY, [{ entry_id: ranked.entry_id, proof_hash: work.proof_hash, valid: true, measured_ticks: 300, reason: "" }], 1);
    await forgetViews(boardKeys());
    const race = call("/v1/duels/ghost", "POST", a1, { schema_version: 1, idempotency_key: crypto.randomUUID(), board: RELAY, source: "board", entry_id: ranked.entry_id });
    expect((await errorOf(race)).code).toBe("duel_limit_reached");
  });

  describe("the profile Report by seat (POST /v1/safety/report, room_family duel)", () => {
    const seatReport = (account: Account, duel: { duel_id: string }, seat: number, key = crypto.randomUUID()) =>
      call("/v1/safety/report", "POST", account, { schema_version: 1, idempotency_key: key, room_family: "duel", room_id: duel.duel_id.slice(0, 22), reason: "harassment", photo: null, duel: { board: RELAY, duel_id: duel.duel_id, seat } });
    const DAY = 86_400_000;

    it("resolves the seat on the server, never returns the id, and counts toward the pause like an in-duel report", async () => {
      const [target, reporter, other] = await Promise.all([player(), player(), player()]);
      const posted = await made([target, reporter]);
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
      const posted = await made([target, reporter]);
      const wrong = { duel_id: "f".repeat(32) };
      expect((await errorOf(seatReport(reporter, wrong, 0))).code).toBe("report_needs_match");
      expect((await errorOf(seatReport(outsider, posted, 0))).code).toBe("report_needs_match");
      await rewriteDuel(posted.duel_id, duel => { duel.updated_ms -= 31 * DAY; });
      expect((await errorOf(seatReport(reporter, posted, 0))).code).toBe("report_needs_match");
    });
  });
});
