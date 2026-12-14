import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { POLLEN_CLIENT, withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES, unassistedRelay } from "./relay-chain";
import { POLLEN_HEADER } from "../src/pollen/routes";
import { noteClear, noteDuel, noteJourney, noteSolo, noteTally, noteTurn, statsView, validStats } from "../src/player-stats";
import { noteFullJourney, walletView } from "../src/pollen/wallet";
import { POLLEN_PLAYER_TABLES } from "../src/storage-schema";
import { countingEnv, meterRows } from "./meter";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
// Player stats (PLAYER_STATS): the row's rules on a real Player's storage, then through the Worker with the credits that already run.
// Synthetic identities only.
type Account = { player_id: string; device_token: string };
type Storage = DurableObjectStorage;
const SECRET = "synthetic-pollen-secret-for-tests-only-0001";
const ON = { features: ["POLLEN_EARN", "PLAYER_STATS", "LEADERBOARDS"], POLLEN_SECRET: SECRET };
const NO_STATS = { features: ["POLLEN_EARN", "LEADERBOARDS"], POLLEN_SECRET: SECRET };
const ASK = { [POLLEN_HEADER]: "1", ...POLLEN_CLIENT };
const NOW = Date.UTC(2026, 11, 13, 9), DAY = 86_400_000;
const [{ a: firstA, b: firstB, checkpoint: middle }] = RELAY_STAGES;
let clean = RELAY_STAGES;
const shared = env as unknown as Record<string, unknown>;
let address = 0;
const key = () => crypto.randomUUID();
/** The Players and Rooms read their own env, which in this runtime is the shared test env. */
function configure(vars: { features: string[] }): void { shared.CONFIG = withConfig({ features: vars.features }).CONFIG; shared.POLLEN_SECRET = SECRET; }
beforeEach(async () => { configure(ON); clean = await unassistedRelay(); });
afterEach(async () => { delete shared.CONFIG; delete shared.POLLEN_SECRET; await reset(); });

const plain = (base: Env): Record<string, unknown> => { const { CONFIG: _, ...rest } = base as unknown as Record<string, unknown>; return rest; };
async function call(path: string, method = "GET", account?: Account, body?: unknown, vars: Record<string, unknown> = ON, base: Env = env): Promise<Response> {
  return worker.fetch(new Request("https://stats.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.92." + (++address % 250), ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...ASK },
    body: body === undefined ? undefined : JSON.stringify(body) }), withConfig({ ...plain(base), ...vars }) as unknown as Env);
}
async function create(): Promise<Account> { const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201); return made.json<Account>(); }
async function room(host: Account, guest: Account): Promise<RoomSnapshotV2> {
  const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY });
  const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS });
  expect(joined.status).toBe(200); return joined.json<RoomSnapshotV2>();
}
const body = (current: RoomSnapshotV2, recording: unknown, checkpoint?: unknown) =>
  ({ base_revision: current.revision, branch: current.branch, idempotency_key: key(), recording, ...(checkpoint === undefined ? {} : { checkpoint }) });
async function turn(current: RoomSnapshotV2, account: Account, recording: unknown, checkpoint?: unknown, vars: Record<string, unknown> = ON): Promise<MutationV2> {
  const sent = await call(`/v2/rooms/${current.room_id}/turns`, "POST", account, body(current, recording, checkpoint), vars);
  expect(sent.status).toBe(200); return sent.json<MutationV2>();
}
/** Plays the two-stage Relay Isles chapter together up to its finishing turn; `close` sends that turn (the guest's). */
async function almost(host: Account, guest: Account, vars: Record<string, unknown> = ON, stages = clean) {
  let current = await room(host, guest);
  for (const [account, recording, checkpoint] of [[host, stages[0].a, undefined], [guest, stages[0].b, stages[0].checkpoint], [host, stages[1].a, undefined]] as const) current = (await turn(current, account, recording, checkpoint, vars)).room;
  const last = body(current, stages[1].b, stages[1].checkpoint);
  return { room: current, last, close: async (base: Env = env) => { const sent = await call(`/v2/rooms/${current.room_id}/turns`, "POST", guest, last, vars, base); expect(sent.status).toBe(200); } };
}
async function finish(host: Account, guest: Account, vars: Record<string, unknown> = ON, stages = clean): Promise<{ room: RoomSnapshotV2; last: unknown }> {
  const played = await almost(host, guest, vars, stages);
  await played.close();
  return played;
}
const statsOf = (account: Account) => env.PLAYERS.getByName(account.player_id).playerStats(account.player_id);
const inPlayer = <T>(account: Account, work: (storage: Storage) => Promise<T> | T) => runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_, state) => work(state.storage));
const tables = (account: Account) => inPlayer(account, storage => storage.sql.exec<{ name: string }>("SELECT name FROM sqlite_master WHERE name='player_stats'").toArray().length);

describe("the stats row", () => {
  const ROOM = "R".repeat(22), HASH = "ab".repeat(32);
  it("reads as zeros and makes no table until something is noted", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      expect(statsView(storage)).toEqual({ schema_version: 1, time_ticks: 0, games: 0, solo_games: 0, duels: 0, duel_wins: 0, fj_since: null, favourite_level: null, best: {} });
      expect(storage.sql.exec("SELECT 1 FROM sqlite_master WHERE name='player_stats'").toArray()).toEqual([]);
    });
  });
  it("adds a together turn's ticks once, and a together clear as one game with the lowest run time", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      noteTurn(storage, { room_id: ROOM, recording_hash: HASH, ticks: 900 }, NOW);
      noteTurn(storage, { room_id: ROOM, recording_hash: HASH, ticks: 900 }, NOW);
      noteTurn(storage, { room_id: ROOM, recording_hash: "cd".repeat(32), ticks: 100 }, NOW);
      expect(statsView(storage)).toMatchObject({ time_ticks: 1000, games: 0 });
      noteClear(storage, { room_id: ROOM, level_id: "relay-isles", run_ticks: 5000 }, NOW);
      // The same room again, from the other path: no second game, a better run still lowers the best.
      noteClear(storage, { room_id: ROOM, level_id: "relay-isles", run_ticks: 4000 }, NOW);
      noteClear(storage, { room_id: ROOM, level_id: "relay-isles", run_ticks: 4500 }, NOW);
      expect(statsView(storage)).toMatchObject({ games: 1, best: { "relay-isles": 4000 } });
      // A clear that brings no ticks is still a game and never touches the best.
      noteClear(storage, { room_id: "S".repeat(22), level_id: "relay-isles" }, NOW);
      noteClear(storage, { room_id: "T".repeat(22), level_id: "first-steps", run_ticks: 0 }, NOW);
      expect(statsView(storage)).toMatchObject({ games: 3, best: { "relay-isles": 4000 } });
    });
  });
  it("names the most played level the favourite, the first by name on a tie", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      for (const [room, level] of [["a", "relay-isles"], ["b", "first-steps"], ["c", "first-steps"], ["d", "relay-isles"]] as const) noteClear(storage, { room_id: room.repeat(22), level_id: level }, NOW);
      expect(statsView(storage).favourite_level).toBe("first-steps");
      noteClear(storage, { room_id: "e".repeat(22), level_id: "relay-isles" }, NOW);
      expect(statsView(storage).favourite_level).toBe("relay-isles");
    });
  });
  it("counts solo clears with the phone's ticks, bounded, and a retry once", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      noteSolo(storage, { level_id: "first-steps", ticks: 600 }, NOW);
      noteSolo(storage, { level_id: "first-steps", ticks: 600 }, NOW);
      noteSolo(storage, { level_id: "rolling-home", ticks: -5 }, NOW);
      noteSolo(storage, { level_id: "rolling-home", ticks: 1e12 }, NOW);
      noteSolo(storage, { level_id: "Bad Level" }, NOW);
      expect(statsView(storage)).toMatchObject({ solo_games: 2, time_ticks: 600, games: 0, best: {} });
    });
  });
  it("counts a duel for every side and a win for the winner, once per duel", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      noteDuel(storage, { duel_id: "duel-1", won: false }, NOW);
      noteDuel(storage, { duel_id: "duel-1", won: false }, NOW);
      noteDuel(storage, { duel_id: "duel-2", won: true }, NOW);
      noteDuel(storage, { duel_id: "duel-2", won: true }, NOW);
      expect(statsView(storage)).toMatchObject({ duels: 2, duel_wins: 1 });
    });
  });
  it("starts fj_since the first time it sees an active Full Journey, and keeps it", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      noteSolo(storage, { level_id: "first-steps" }, NOW);
      expect(statsView(storage).fj_since).toBeNull();
      noteFullJourney(storage, NOW + 30 * DAY, NOW + DAY);
      noteJourney(storage, NOW + DAY);
      expect(statsView(storage).fj_since).toBe(NOW + DAY);
      noteSolo(storage, { level_id: "rolling-home" }, NOW + 5 * DAY);
      noteJourney(storage, NOW + 6 * DAY);
      expect(statsView(storage).fj_since).toBe(NOW + DAY);
    });
  });
  it("never writes over a row it cannot read, and refuses malformed rows", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      noteSolo(storage, { level_id: "first-steps" }, NOW);
      storage.sql.exec("UPDATE player_stats SET data='{\"v\":2}'");
      expect(() => noteSolo(storage, { level_id: "rolling-home" }, NOW)).toThrow("unsupported_player_stats");
      expect(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data).toBe('{"v":2}');
      const row = { v: 1, xp: 0, xp_day: 0, stages: {}, time_ticks: 0, games: 0, solo_games: 0, duels: 0, duel_wins: 0, fj_since: 0, plays: {}, best: {}, seen: [] };
      expect(validStats(row)).toBe(true);
      for (const bad of [{ ...row, games: -1 }, { ...row, plays: { "Bad Id": 1 } }, { ...row, extra: 1 }, { ...row, seen: Array(17).fill("c:x") }, { ...row, best: Object.fromEntries(Array.from({ length: 65 }, (_, i) => ["l" + i, 1])) }])
        expect(validStats(bad)).toBe(false);
    });
  });
  it("is one Pollen-style lazy table: snapshots refuse it and the account erasure drops it", async () => {
    expect(POLLEN_PLAYER_TABLES.map(table => table.name)).toContain("player_stats");
    const player = await create();
    await inPlayer(player, storage => noteSolo(storage, { level_id: "first-steps" }, NOW));
    expect(await tables(player)).toBe(1);
    expect(await env.PLAYERS.getByName(player.player_id).exportSnapshot("a".repeat(40))).toEqual({ ok: false, status: 400, code: "pollen_snapshot_unsupported" });
    expect((await call("/v1/identity", "DELETE", player)).status).toBe(200);
    expect(await tables(player)).toBe(0);
  });
});

describe("stats through the credits that already run", () => {
  it("counts a chapter played together for both players, with the room's run time, from the finishing turn", async () => {
    const host = await create(), guest = await create();
    const { room: current, last } = await finish(host, guest);
    const [mine, theirs] = [await statsOf(host), await statsOf(guest)];
    expect(mine).toMatchObject({ games: 1, solo_games: 0, duels: 0, duel_wins: 0, favourite_level: "relay-isles" });
    expect(mine!.time_ticks).toBeGreaterThan(0);
    expect(Object.keys(mine!.best)).toEqual(["relay-isles"]);
    expect(mine!.best["relay-isles"]).toBeGreaterThan(0);
    expect(theirs).toMatchObject({ games: 1, favourite_level: "relay-isles", best: mine!.best });
    // Lifetime Pollen, Fruits and money spent are the wallet's and the purse's own numbers.
    const wallet = await inPlayer(host, storage => walletView(storage, Date.now()).earned);
    expect(mine).toMatchObject({ pollen_earned: wallet, fruits_earned: 0, spent_usd_cents: 0 });
    expect(wallet).toBeGreaterThan(0);
    // A retried finishing turn, and the same turn claimed again, change nothing.
    const before = await inPlayer(host, storage => storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
    expect((await call(`/v2/rooms/${current.room_id}/turns`, "POST", guest, last)).status).toBe(200);
    expect((await call("/v1/pollen/clear-claims", "POST", host, { schema_version: 1, claims: [{ room_id: current.room_id }] })).status).toBe(200);
    expect(await inPlayer(host, storage => storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data)).toBe(before);
  });
  it("counts an assisted run as a game but keeps no best time, as the boards keep no assisted run", async () => {
    const host = await create(), guest = await create();
    await finish(host, guest, ON, RELAY_STAGES);
    expect(await statsOf(host)).toMatchObject({ games: 1, best: {} });
  });
  it("keeps the best of several runs per level and counts every game", async () => {
    const host = await create(), guest = await create();
    await finish(host, guest);
    const first = (await statsOf(host))!.best["relay-isles"];
    await finish(host, guest);
    const both = (await statsOf(host))!;
    expect(both.games).toBe(2);
    expect(both.best["relay-isles"]).toBeLessThanOrEqual(first);
  });
  it("counts a solo clear claim with its ticks, and refuses ticks that are not a number", async () => {
    const player = await create();
    const claim = (extra: Record<string, unknown>) => call("/v1/pollen/clear-claims", "POST", player, { schema_version: 1, claims: [{ level_id: "first-steps", ...extra }] });
    expect((await claim({ ticks: 1800 })).status).toBe(200);
    expect((await claim({ ticks: 1800 })).status).toBe(200);
    expect((await claim({ ticks: "soon" })).status).toBe(400);
    expect(await statsOf(player)).toMatchObject({ solo_games: 1, time_ticks: 1800, games: 0, favourite_level: "first-steps", best: {} });
  });
  it("counts a duel the player played in a room once, loser or winner, and a win once", async () => {
    const player = await create();
    const ended = (duel_id: string, won: boolean) => env.PLAYERS.getByName(player.player_id).duelRoomPay("R".repeat(22), { duel_id, won });
    await ended("duel-a", false); await ended("duel-a", false);
    await ended("duel-b", true); await ended("duel-b", true);
    expect(await statsOf(player)).toMatchObject({ duels: 2, duel_wins: 1 });
    // A read with no duel in it writes nothing.
    const quiet = await create();
    await env.PLAYERS.getByName(quiet.player_id).duelRoomPay("R".repeat(22));
    expect(await tables(quiet)).toBe(0);
    // A public duel's settle notes its end in the same request.
    const settled = await env.PLAYERS.getByName(player.player_id).settlePublicDuel(player.player_id, { duel_id: "duel-c", room_id: "R".repeat(22), decided_ms: Date.now(), paid: true, finished: true },
      { duel_id: "duel-c", opponent: "public:duel-c", decided_ms: Date.now() });
    expect(settled.extra.ok).toBe(true);
    expect(await statsOf(player)).toMatchObject({ duels: 3, duel_wins: 2 });
    await env.PLAYERS.getByName(player.player_id).settlePublicDuel(player.player_id, { duel_id: "duel-d", room_id: null, decided_ms: Date.now(), paid: false });
    expect(await statsOf(player)).toMatchObject({ duels: 3 });
  });
  it("writes and reads nothing while PLAYER_STATS is off", async () => {
    configure(NO_STATS);
    const host = await create(), guest = await create();
    await finish(host, guest, NO_STATS);
    for (const account of [host, guest]) { expect(await statsOf(account)).toBeNull(); expect(await tables(account)).toBe(0); }
    await call("/v1/pollen/clear-claims", "POST", host, { schema_version: 1, claims: [{ level_id: "first-steps", ticks: 10 }] }, NO_STATS);
    expect(await tables(host)).toBe(0);
  });
  it("adds no Player request and the measured rows to a turn", async () => {
    const host = await create(), guest = await create();
    const play = async (vars: { features: string[] }) => {
      configure(vars);
      const current = await room(host, guest);
      const first = (await turn(current, host, firstA, undefined, vars)).room;
      const metered = countingEnv(plain(env) as unknown as Env);
      const stubs = { player: env.PLAYERS.getByName(guest.player_id) };
      const sent = body(first, firstB, middle);
      const { rows } = await meterRows(stubs, async () => { const response = await call(`/v2/rooms/${first.room_id}/turns`, "POST", guest, sent, vars, metered.env); expect(response.status).toBe(200); });
      return { rows: rows.player.written, calls: metered.calls };
    };
    // The first credit in each Player makes its tables, so each runs once before the measured turn.
    await play(NO_STATS); await play(ON);
    const off = await play(NO_STATS), on = await play(ON);
    console.log("player stats rows per turn", JSON.stringify({ off, on, extra: on.rows - off.rows }));
    expect(on.calls).toEqual(off.calls);
    expect(on.rows - off.rows).toBe(1);
  });
  it("adds one stats row to each player on the turn that finishes a chapter, and no request", async () => {
    const host = await create(), guest = await create();
    const play = async (vars: { features: string[] }) => {
      configure(vars);
      const played = await almost(host, guest, vars), metered = countingEnv(plain(env) as unknown as Env);
      const stubs = { host: env.PLAYERS.getByName(host.player_id), guest: env.PLAYERS.getByName(guest.player_id) };
      const { rows } = await meterRows(stubs, () => played.close(metered.env));
      return { rows: [rows.host.written, rows.guest.written], calls: metered.calls.filter(name => name.startsWith("PLAYERS.credit")).sort() };
    };
    await play(NO_STATS); await play(ON);
    const off = await play(NO_STATS), on = await play(ON);
    console.log("player stats rows on a finishing turn", JSON.stringify({ off, on }));
    expect(on.calls).toEqual(off.calls);
    // The caller's own credit and the partner's clear each write the row once.
    expect(on.rows.map((rows, index) => rows - off.rows[index])).toEqual([1, 1]);
  });
  it("adds no row and no request for PLAYER_LEVELS XP on a stage-closing turn and on the chapter-finishing turn", async () => {
    const host = await create(), guest = await create();
    const LEVELS = { ...ON, features: [...ON.features, "PLAYER_LEVELS"] };
    const closing = async (vars: { features: string[] }) => {
      configure(vars);
      const current = await room(host, guest);
      const first = (await turn(current, host, firstA, undefined, vars)).room;
      const metered = countingEnv(plain(env) as unknown as Env);
      const sent = body(first, firstB, middle);
      const { rows } = await meterRows({ player: env.PLAYERS.getByName(guest.player_id) }, async () => { expect((await call(`/v2/rooms/${first.room_id}/turns`, "POST", guest, sent, vars, metered.env)).status).toBe(200); });
      return { rows: rows.player.written, calls: metered.calls };
    };
    const finishing = async (vars: { features: string[] }) => {
      configure(vars);
      const played = await almost(host, guest, vars), metered = countingEnv(plain(env) as unknown as Env);
      const { rows } = await meterRows({ host: env.PLAYERS.getByName(host.player_id), guest: env.PLAYERS.getByName(guest.player_id) }, () => played.close(metered.env));
      return { rows: [rows.host.written, rows.guest.written], calls: metered.calls.filter(name => name.startsWith("PLAYERS.credit")).sort() };
    };
    await closing(ON); await closing(LEVELS); await finishing(ON); await finishing(LEVELS);
    const [off, on, fOff, fOn] = [await closing(ON), await closing(LEVELS), await finishing(ON), await finishing(LEVELS)];
    console.log("player level rows", JSON.stringify({ stage_off: off, stage_on: on, finish_off: fOff, finish_on: fOn }));
    expect(on.calls).toEqual(off.calls); expect(on.rows).toBe(off.rows);
    expect(fOn.calls).toEqual(fOff.calls); expect(fOn.rows).toEqual(fOff.rows);
  });
});

describe("the solo tally", () => {
  const tally = (seq: number, ticks: number, plays: Record<string, number>) => ({ seq, ticks, plays });
  it("counts once per seq, bounds ticks by the real time since the last tally, and pays nothing", async () => {
    const player = await create();
    await inPlayer(player, storage => {
      noteTally(storage, tally(1, 4_000_000_000, { "first-steps": 3 }), NOW);
      // A first tally is held to a week of play; a retry of the same seq changes nothing.
      expect(statsView(storage)).toMatchObject({ time_ticks: 7 * DAY / 1000 * 30, solo_games: 3 });
      noteTally(storage, tally(1, 500, { "first-steps": 3 }), NOW + 5000);
      expect(statsView(storage)).toMatchObject({ time_ticks: 7 * DAY / 1000 * 30, solo_games: 3 });
      // A minute later the next tally may add at most a minute of ticks.
      noteTally(storage, tally(2, 99_999, { "first-steps": 1, "Bad Id": 5, "rolling-home": 2 }), NOW + 60_000);
      const row = JSON.parse(storage.sql.exec<{ data: string }>("SELECT data FROM player_stats").one().data);
      expect(row).toMatchObject({ time_ticks: 7 * DAY / 1000 * 30 + 1800, solo_games: 6, plays: { "first-steps": 4, "rolling-home": 2 }, xp: 0, stages: {}, best: {}, games: 0, tally_at: NOW + 60_000 });
      expect(validStats(row)).toBe(true);
    });
  });
  it("rides on clear-claims with or without claims, keeps only chapters, and is ignored by an old client or while stats are off", async () => {
    const player = await create();
    const send = (extra: Record<string, unknown>, claims: unknown[] = [], vars: Record<string, unknown> = ON) => call("/v1/pollen/clear-claims", "POST", player, { schema_version: 1, claims, ...extra }, vars);
    const answer = await (await send({ tally: tally(7, 900, { "first-steps": 2, "not-a-chapter": 4 }) })).json<{ tally?: { seq: number }; results: unknown[] }>();
    expect(answer).toMatchObject({ tally: { seq: 7 }, results: [] });
    expect((await send({ tally: tally(7, 900, { "first-steps": 2 }) })).status).toBe(200);
    expect(await statsOf(player)).toMatchObject({ solo_games: 2, time_ticks: 900 });
    // A damaged tally is refused whole; a request without one is as before, with no claims still refused.
    expect((await send({ tally: { seq: 8, ticks: -1, plays: {} } })).status).toBe(400);
    expect((await send({})).status).toBe(400);
    expect((await send({}, [{ level_id: "first-steps", ticks: 60 }])).status).toBe(200);
    // Off, the tally is ignored and nothing is written.
    configure(NO_STATS);
    const off = await (await send({ tally: tally(9, 10, { "first-steps": 1 }) }, [], NO_STATS)).json<{ tally?: unknown }>();
    expect(off.tally).toBeUndefined();
    configure(ON);
    expect(await statsOf(player)).toMatchObject({ solo_games: 3, time_ticks: 960 });
  });
});
