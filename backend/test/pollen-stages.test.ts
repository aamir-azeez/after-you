import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { POLLEN_CLIENT, configJson, withConfig } from "./config";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES, unassistedRelay } from "./relay-chain";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import { POLLEN_HEADER } from "../src/pollen/routes";
import { creditTurn, type PollenReceipt, type WalletView } from "../src/pollen/wallet";
import { price } from "../src/pollen/earn";
import { RATES, type Rates } from "../src/pollen/rates";
import { creditDuelExtra, creditDuelWin, duelRoomPay } from "../src/pollen/duel-pay";
import { partnerFacts, validTurnFacts, type TurnFacts } from "../src/pollen/turn-facts";
import { isoWeek } from "../src/pollen/week";
import { countingEnv } from "./meter";
import type { Outcome } from "../src/protocol";

// Stage pay (STAGE_POLLEN, POLLEN-RULES.md "Stage pay", PROPOSED): a completed stage pays both members once from the closing
// turn's frozen facts, the stage's pricing and weekly bank, retries and claims that pay once, the partner's receipt on its room
// read, the duel loss pay per completed stage and the repeat win taper. Synthetic identities only.
type Account = { player_id: string; device_token: string; recovery_code: string };
type Reply = MutationV2 & { pollen?: PollenReceipt | { schema_version: 1; pending: true } | { schema_version: 1; stage_pay: true } };
const SECRET = "synthetic-pollen-secret-for-tests-only-0001";
const STAGES = { features: ["POLLEN_EARN", "STAGE_POLLEN", "PLAYER_STATS", "PLAYER_LEVELS"], POLLEN_SECRET: SECRET }, ASK = { [POLLEN_HEADER]: "1", ...POLLEN_CLIENT };
const DAY = 86_400_000;
const [{ a: firstA, b: firstB, checkpoint: middle }, { a: secondA, b: secondB, checkpoint: final }] = RELAY_STAGES;
const key = () => crypto.randomUUID();
let address = 0;

async function call(path: string, method = "GET", account?: Account, body?: unknown, base: Env = env, headers: Record<string, string> = ASK): Promise<Response> {
  // The objects read the shared env's CONFIG (set below); the Worker's is folded from the same flags.
  const { CONFIG: _shared, ...vars } = base as Env & { CONFIG?: string }; void _shared;
  const configured = withConfig({ ...vars, ...STAGES }) as unknown as Env;
  return worker.fetch(new Request("https://pollen.test" + path, { method,
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.92." + (++address % 250),
      ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body) }), configured);
}
async function counted(path: string, method: string, account: Account, body: unknown) {
  const meter = countingEnv({ ...env });
  const response = await call(path, method, account, body, meter.env);
  return { response, calls: meter.calls };
}
const shared = env as unknown as Record<string, unknown>;
beforeEach(() => { shared.POLLEN_SECRET = SECRET; shared.CONFIG = configJson({ features: STAGES.features }); });
afterEach(async () => { delete shared.POLLEN_SECRET; delete shared.CONFIG; vi.restoreAllMocks(); await reset(); });

async function create(): Promise<Account> {
  const made = await call("/v1/identity", "POST", undefined, {}); expect(made.status).toBe(201);
  return made.json<Account>();
}
async function room(host: Account, guest: Account): Promise<RoomSnapshotV2> {
  const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY });
  expect(made.status).toBe(200);
  const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS }); expect(joined.status).toBe(200);
  return joined.json<RoomSnapshotV2>();
}
const turnBody = (current: RoomSnapshotV2, recording: unknown, checkpoint?: unknown, extra: Record<string, unknown> = {}) =>
  ({ base_revision: current.revision, branch: current.branch, idempotency_key: key(), recording, ...(checkpoint === undefined ? {} : { checkpoint }), ...extra });
async function turn(current: RoomSnapshotV2, account: Account, recording: unknown, checkpoint?: unknown, extra: Record<string, unknown> = {}): Promise<Reply> {
  const sent = await call(`/v2/rooms/${current.room_id}/turns`, "POST", account, turnBody(current, recording, checkpoint, extra));
  expect(sent.status).toBe(200); return sent.json<Reply>();
}
const wallet = async (account: Account) => (await call("/v1/pollen", "GET", account)).json<WalletView>();
const receipt = (reply: Reply): PollenReceipt => { expect(reply.pollen).toHaveProperty("earned"); return reply.pollen as PollenReceipt; };
const bloomed = (turn: PollenReceipt["turn"]) => turn!.amount * turn!.bloom + turn!.boost;

describe("stage pay through the Worker", () => {
  it("pays nothing for the first turn, then both members once for the stage with two Player credits", async () => {
    const host = await create(), guest = await create();
    let current = await room(host, guest);
    const first = await counted(`/v2/rooms/${current.room_id}/turns`, "POST", host, turnBody(current, firstA, undefined, { tries: 1 }));
    expect(first.response.status).toBe(200);
    expect(first.calls.filter(name => name.startsWith("PLAYERS.credit"))).toEqual([]);
    const opened = await first.response.json<Reply>();
    // The phone is told the turn pays nothing itself, so it neither claims it nor shows a line.
    expect(opened.pollen).toEqual({ schema_version: 1, stage_pay: true });
    current = opened.room;
    const close = await counted(`/v2/rooms/${current.room_id}/turns`, "POST", guest, turnBody(current, firstB, middle, { tries: 1 }));
    expect(close.calls.filter(name => name.startsWith("PLAYERS.credit"))).toEqual(["PLAYERS.creditTurn", "PLAYERS.creditTurn"]);
    const closed = await close.response.json<Reply>(), paid = receipt(closed);
    // Both turns were first tries, so the stage was cleared without a restart.
    expect(paid.turn).toMatchObject({ kind: "bank", stage: true, base: 93, bonuses: ["first_try"], amount: 116 });
    expect(await wallet(guest)).toMatchObject({ balance: paid.earned, bank: 11 });
    const hostWallet = await wallet(host);
    expect(hostWallet.bank).toBe(11);
    // The host's own receipt rides on their room read, on the Player call auth makes anyway.
    const read = await counted(`/v2/rooms/${current.room_id}`, "GET", host, undefined);
    expect(read.calls.filter(name => name.startsWith("PLAYERS."))).toEqual(["PLAYERS.authorizeRoom"]);
    const view = await read.response.json<{ pollen?: { schema_version: 1; stages: Record<string, PollenReceipt> } }>();
    const theirs = view.pollen!.stages[firstB.recording_hash];
    expect(theirs.turn).toMatchObject({ kind: "bank", stage: true, base: 93, bonuses: ["first_try"], amount: 116 });
    expect(theirs.balance).toBe(hostWallet.balance);
    expect(hostWallet.balance).toBe(bloomed(theirs.turn));
    // A phone that does not ask for Pollen reads the room as before.
    expect(await (await call(`/v2/rooms/${current.room_id}`, "GET", host, undefined, env, {})).json()).not.toHaveProperty("pollen");
  });
  it("gives the partner the stage's XP with its Pollen on their next room read and on a claim", async () => {
    const host = await create(), guest = await create();
    let current = await room(host, guest);
    current = (await turn(current, host, firstA, undefined, { tries: 1 })).room;
    const closed = receipt(await turn(current, guest, firstB, middle, { tries: 1 }));
    expect(closed.xp).toMatchObject({ gain: expect.any(Number) });
    expect(closed.xp!.gain).toBeGreaterThan(0);
    const read = await (await call(`/v2/rooms/${current.room_id}`, "GET", host)).json<{ pollen?: { stages: Record<string, PollenReceipt> } }>();
    const theirs = read.pollen!.stages[firstB.recording_hash];
    expect(theirs.turn).toMatchObject({ stage: true });
    expect(theirs.xp).toMatchObject({ gain: closed.xp!.gain, total: closed.xp!.gain });
    const claim = { schema_version: 1, claims: [{ room_id: current.room_id, recording_hash: firstB.recording_hash }] };
    const claimed = await (await call("/v1/pollen/turn-claims", "POST", host, claim)).json<{ results: { receipt?: PollenReceipt }[] }>();
    expect(claimed.results[0].receipt!.xp).toMatchObject({ gain: closed.xp!.gain });
  });
  it("credits a stage once per member on a retried commit and on either member's claim", async () => {
    const host = await create(), guest = await create();
    let current = await room(host, guest);
    current = (await turn(current, host, firstA)).room;
    const body = turnBody(current, firstB, middle, { tries: 2 });
    const one = receipt(await (await call(`/v2/rooms/${current.room_id}/turns`, "POST", guest, body)).json<Reply>());
    const two = receipt(await (await call(`/v2/rooms/${current.room_id}/turns`, "POST", guest, body)).json<Reply>());
    // The host sent no count, so the stage's tries are unknown: no First try.
    expect(one.turn).toMatchObject({ base: 93, bonuses: [], amount: 93 });
    expect(two).toEqual(one);
    const claim = { schema_version: 1, claims: [{ room_id: current.room_id, recording_hash: firstB.recording_hash }] };
    const before = await wallet(host);
    // Out of order: the host claims the closing turn the guest played; it answers what the commit already paid.
    for (let round = 0; round < 2; round++) {
      const claimed = await (await call("/v1/pollen/turn-claims", "POST", host, claim)).json<{ results: { status: string; receipt?: PollenReceipt }[] }>();
      expect(claimed.results).toMatchObject([{ status: "credited", receipt: { earned: before.balance, turn: { stage: true } } }]);
    }
    expect(await wallet(host)).toEqual(before);
    expect(await wallet(guest)).toMatchObject({ balance: one.earned, bank: 11 });
    // A stranger's claim of the same turn is refused.
    const stranger = await create();
    const refused = await (await call("/v1/pollen/turn-claims", "POST", stranger, claim)).json<{ results: { status: string; code?: string }[] }>();
    expect(refused.results[0]).toMatchObject({ status: "refused" });
  });
  it("pays a stage at most once per room: completed again on a later branch it pays nothing and credits no one", async () => {
    const host = await create(), guest = await create();
    let current = await room(host, guest);
    current = (await turn(current, host, firstA, undefined, { tries: 1 })).room;
    const paid = await turn(current, guest, firstB, middle, { tries: 1 });
    receipt(paid);
    const [hostBefore, guestBefore] = [await wallet(host), await wallet(guest)];
    current = paid.room;
    // Back to the first stage on a new branch (a start over, a hard slip or any fork), then that stage again with
    // a different closing turn: the room already paid it, so it freezes no facts and asks no Player for a credit.
    const forked = await call(`/v2/rooms/${current.room_id}/fork`, "POST", host, { base_revision: current.revision, branch: current.branch, stage_index: 0, idempotency_key: key() });
    expect(forked.status).toBe(200);
    current = (await forked.json<MutationV2>()).room;
    const [again] = await unassistedRelay();
    current = (await turn(current, host, again.a, undefined, { tries: 1 })).room;
    const closing = await counted(`/v2/rooms/${current.room_id}/turns`, "POST", guest, turnBody(current, again.b, again.checkpoint, { tries: 1 }));
    expect(closing.response.status).toBe(200);
    expect(closing.calls.filter(name => name.startsWith("PLAYERS.credit"))).toEqual([]);
    expect((await closing.response.json<Reply>()).pollen).toEqual({ schema_version: 1, stage_pay: true });
    expect(await wallet(host)).toEqual(hostBefore);
    expect(await wallet(guest)).toEqual(guestBefore);
    // A claim of the new closing turn pays nothing either.
    const claim = { schema_version: 1, claims: [{ room_id: current.room_id, recording_hash: again.b.recording_hash }] };
    await call("/v1/pollen/turn-claims", "POST", host, claim);
    expect(await wallet(host)).toEqual(hostBefore);
  });
  it("pays a stage in a Hard room even after the same level paid in a normal room, once each, and pays nothing after a Hard start over", async () => {
    const host = await create(), guest = await create();
    let normal = await room(host, guest);
    normal = (await turn(normal, host, firstA, undefined, { tries: 1 })).room;
    const first = receipt(await turn(normal, guest, firstB, middle, { tries: 1 }));
    expect(first.turn).toMatchObject({ stage: true, base: 93, bonuses: ["first_try"], amount: 116 });
    const afterNormal = await wallet(host);
    // A new Hard room of the same level and the same two players: the same stage pays again, with the Hard bonus, at full bank rate.
    const HARD = { ...ASK, "X-AfterYou-Hard-Mode": "1" };
    const made = await call("/v2/rooms", "POST", host, { idempotency_key: key(), ...RELAY_KEY, mode: "hard" }, env, HARD);
    expect(made.status).toBe(200);
    const joined = await call("/v2/rooms/join", "POST", guest, { invite_code: (await made.json<RoomSnapshotV2>()).invite_code, supported_simulation_versions: JOIN_VERSIONS }, env, HARD);
    expect(joined.status).toBe(200);
    let hard = await joined.json<RoomSnapshotV2>();
    const send = async (current: RoomSnapshotV2, account: Account, recording: unknown, checkpoint?: unknown) => {
      const sent = await call(`/v2/rooms/${current.room_id}/turns`, "POST", account, turnBody(current, recording, checkpoint, { tries: 1 }), env, HARD);
      expect(sent.status).toBe(200); return sent.json<Reply>();
    };
    hard = (await send(hard, host, firstA)).room;
    const closed = await send(hard, guest, firstB, middle), paid = receipt(closed);
    expect(paid.turn).toMatchObject({ stage: true, base: 93, bonuses: ["first_try", "hard"], bonus_percent: 75, amount: 163, kind: "bank" });
    const afterHard = await wallet(host);
    expect(afterHard.bank).toBe(afterNormal.bank - 1);
    expect(afterHard.balance).toBeGreaterThan(afterNormal.balance + 150);
    // Starting the Hard run over (a slip) and finishing that stage again pays nothing more.
    hard = closed.room;
    const slip = await call(`/v2/rooms/${hard.room_id}/hard-reset`, "POST", host, { base_revision: hard.revision, branch: hard.branch, idempotency_key: key(), reason: "failed_turn", stage_index: hard.stage_index, role: hard.active_role }, env, HARD);
    expect(slip.status).toBe(200);
    hard = (await slip.json<{ room: RoomSnapshotV2 }>()).room;
    const [again] = await unassistedRelay();
    hard = (await send(hard, host, again.a)).room;
    const closing = await call(`/v2/rooms/${hard.room_id}/turns`, "POST", guest, turnBody(hard, again.b, again.checkpoint, { tries: 1 }), env, HARD);
    expect(closing.status).toBe(200);
    expect((await closing.json<Reply>()).pollen).toEqual({ schema_version: 1, stage_pay: true });
    expect(await wallet(host)).toEqual(afterHard);
  });
  it("pays the partner's stage and first clear through a claim when the commit could not reach them", async () => {
    const host = await create(), guest = await create();
    let current = await room(host, guest);
    for (const [account, recording, checkpoint] of [[host, firstA, undefined], [guest, firstB, middle], [host, secondA, undefined]] as const) current = (await turn(current, account, recording, checkpoint)).room;
    const paidBefore = (await wallet(host)).balance;
    const failing = { ...env, PLAYERS: new Proxy(env.PLAYERS, { get(target, name) {
      if (name !== "getByName") { const value = Reflect.get(target, name); return typeof value === "function" ? value.bind(target) : value; }
      return (id: string) => new Proxy(target.getByName(id), { get(stub, method) {
        if (method === "creditTurn" && id === host.player_id) return () => Promise.reject(new Error("player_unreachable"));
        const value = Reflect.get(stub, method);
        return typeof method !== "string" || typeof value !== "function" ? value : (...args: unknown[]) => (stub as unknown as Record<string, (...a: unknown[]) => unknown>)[method](...args);
      } });
    } }) } as unknown as Env;
    const finish = await call(`/v2/rooms/${current.room_id}/turns`, "POST", guest, turnBody(current, secondB, final), failing);
    const done = receipt(await finish.json<Reply>());
    expect(done.clears.map(line => line.kind)).toEqual(["clear"]);
    expect((await wallet(host)).balance).toBe(paidBefore);
    const claim = { schema_version: 1, claims: [{ room_id: current.room_id, recording_hash: secondB.recording_hash }] };
    const claimed = await (await call("/v1/pollen/turn-claims", "POST", host, claim)).json<{ results: { status: string; receipt?: PollenReceipt }[] }>();
    const got = claimed.results[0].receipt!;
    expect(got.turn).toMatchObject({ stage: true, base: 93 });
    expect(got.clears).toEqual([{ kind: "clear", level_id: "relay-isles", amount: 1200, boost_percent: 0, boost: 0, total: 1200 }]);
    expect((await wallet(host)).balance).toBe(paidBefore + got.earned);
  });
});

// Unit level: pricing, the weekly bank and duel pay, on a real Player's storage with a fixed clock.
const OWNER = "W".repeat(22), PARTNER = "P".repeat(22), ROOM = "R".repeat(22);
const MONDAY = Date.UTC(2026, 9, 26, 9);
let serial = 0;
const hash = () => (++serial).toString(16).padStart(64, "0");
function stage(extra: Partial<TurnFacts> = {}, at = MONDAY): TurnFacts {
  return { schema_version: 1, room_id: ROOM, recording_hash: hash(), turn_id: "t0-0-b", player_id: OWNER, accepted_at: at, week: isoWeek(at),
    level_id: "first-steps", stage_id: "first-path", role: "a", ticks: 900, tries: null, premium: false, hard: false, host: true, together: true,
    complete: false, subscriber: false, partner_subscriber: false, boost_percent: 0, stage: true, partner_id: PARTNER, ...extra };
}
const value = <T>(outcome: Outcome<T>): T => { if (!outcome.ok) throw new Error(outcome.code); return outcome.value; };
const inPlayer = <T>(work: (storage: DurableObjectStorage) => Promise<T> | T) => runInDurableObject(env.PLAYERS.getByName("stage-" + (++serial)), async (_, state) => work(state.storage));
const credit = (storage: DurableObjectStorage, facts: TurnFacts, now = facts.accepted_at) => creditTurn(storage, { POLLEN_SECRET: SECRET }, facts.player_id, facts, now, () => true);

describe("stage pricing", () => {
  it("pays each tier's stage base, with First try only for a stage cleared without a restart", () => {
    const at = (level: string, tries: number | null) => price({ facts: stage({ level_id: level, tries }), bank: true, tail_index: 0, bloom: 1 });
    expect([at("first-steps", null), at("turn-of-the-tide", null)].map(line => line.base)).toEqual([93, 154]);
    expect(at("first-steps", 1)).toMatchObject({ stage: true, bonuses: ["first_try"], amount: 116, total: 116 });
    expect(at("first-steps", 2)).toMatchObject({ bonuses: [], amount: 93 });
    // A paid chapter's Hard host with Full Journey, and its guest at the guest tier.
    const hard = price({ facts: stage({ level_id: "long-way-home", premium: true, hard: true, subscriber: true, boost_percent: 10 }), bank: true, tail_index: 0, bloom: 3 });
    expect(hard).toMatchObject({ base: 216, bonuses: ["hard"], amount: 324, bloom: 1, boost: 32, total: 356 });
    const guest = price({ facts: partnerFacts(stage({ level_id: "long-way-home", premium: true, hard: true, subscriber: true, boost_percent: 10 })), bank: true, tail_index: 0, bloom: 1 });
    // The Hard bonus is paid to both members of a Hard friend room for a stage, in any chapter (owner-pending, POLLEN-RULES.md "Hard rooms").
    expect(guest).toMatchObject({ base: 173, bonuses: ["hard"], amount: 260, boost: 26 });
    expect(price({ facts: stage({ hard: true }), bank: true, tail_index: 0, bloom: 1 })).toMatchObject({ base: 93, bonuses: ["hard"], bonus_percents: [50], amount: 140 });
    expect(price({ facts: stage({ hard: true, tries: 1 }), bank: true, tail_index: 0, bloom: 1 })).toMatchObject({ bonuses: ["first_try", "hard"], amount: 163 });
    // A turn's facts still price as before.
    const { stage: _s, partner_id: _p, ...turn } = stage(); void _s; void _p;
    expect(price({ facts: turn, bank: true, tail_index: 0, bloom: 1 })).not.toHaveProperty("stage");
    expect(price({ facts: turn, bank: true, tail_index: 0, bloom: 1 }).base).toBe(89);
  });
  it("keeps a weekly slot for Hard apart from the same stage in normal rooms, and pays each once at the bank rate", async () => {
    await inPlayer(async storage => {
      const normal = value(await credit(storage, stage())).turn!, hard = value(await credit(storage, stage({ hard: true }))).turn!;
      expect([normal.kind, normal.amount, normal.reason]).toEqual(["bank", 93, undefined]);
      expect([hard.kind, hard.amount, hard.bonuses, hard.reason]).toEqual(["bank", 140, ["hard"], undefined]);
      // Each mode's slot is paid now: the same stage again, in either mode, pays the tail.
      const [again, hardAgain] = [value(await credit(storage, stage())).turn!, value(await credit(storage, stage({ hard: true }))).turn!];
      expect([again.kind, again.reason, hardAgain.kind, hardAgain.reason]).toEqual(["after_bank", "repeat", "after_bank", "repeat"]);
    });
  });
  it("reads pace from the whole stage's best time", () => {
    const paced: Rates = { ...RATES, pace: { ...RATES.pace, stage_best_ticks: { "first-steps|first-path": 1000 } } };
    const at = (ticks: number) => price({ facts: stage({ ticks }), bank: true, tail_index: 0, bloom: 1 }, paced).bonuses;
    expect([at(1200), at(1500), at(1501), at(799)]).toEqual([["gold_pace"], ["silver_pace"], [], []]);
    // A turn's role best never prices a stage.
    expect(price({ facts: stage({ ticks: 1000 }), bank: true, tail_index: 0, bloom: 1 }, { ...RATES, pace: { ...RATES.pace, best_ticks: { "first-steps|first-path|a": 1000 } } }).bonuses).toEqual([]);
  });
  it("gives the partner the same stage from their own side, and checks the shape", () => {
    const facts = stage({ subscriber: true, boost_percent: 10 });
    const theirs = partnerFacts(facts);
    expect(theirs).toMatchObject({ player_id: PARTNER, partner_id: OWNER, role: "b", host: false, subscriber: false, partner_subscriber: true, boost_percent: 10, ticks: 900 });
    expect(partnerFacts(theirs)).toEqual(facts);
    expect(validTurnFacts(facts) && validTurnFacts(theirs)).toBe(true);
    expect(validTurnFacts({ ...facts, partner_id: OWNER })).toBe(false);
    expect(validTurnFacts({ ...facts, together: false })).toBe(false);
    const { stage: _s, ...noStage } = facts; void _s;
    expect(validTurnFacts(noStage)).toBe(false);
  });
});

describe("the weekly bank by stages", () => {
  it("pays full rate once per chapter, stage and pip a week, 12 stages, then the tail", async () => {
    await inPlayer(async storage => {
      const first = value(await credit(storage, stage()));
      expect(first.turn).toMatchObject({ kind: "bank", stage: true, base: 93 });
      // The same stage again that week (another room, or a retry with a new closing turn) pays the tail.
      expect(value(await credit(storage, stage({ room_id: "S".repeat(22) }))).turn).toMatchObject({ kind: "after_bank", reason: "repeat", total: 10, stage: true });
      // The other pip of the same stage is its own slot, as a turn's role was.
      expect(value(await credit(storage, stage({ role: "b", host: false }))).turn!.kind).toBe("bank");
      for (let index = 0; index < 10; index++) expect(value(await credit(storage, stage({ stage_id: "stage-" + index }))).turn!.kind).toBe("bank");
      expect(value(await credit(storage, stage({ stage_id: "stage-x" }))).turn).toMatchObject({ kind: "after_bank", reason: "bank_empty", total: 10 });
    });
  });
  it("credits one closing turn once in each member's wallet", async () => {
    const facts = stage();
    const [mine, again] = await inPlayer(async storage => [value(await credit(storage, facts)), value(await credit(storage, facts))]);
    expect(again).toEqual(mine);
    const theirs = await inPlayer(async storage => value(await credit(storage, partnerFacts(facts))));
    expect(theirs.turn).toMatchObject({ kind: "bank", stage: true, base: 93 });
  });
});

describe("duels with stage pay", () => {
  it("pays a lost duel per completed stage, and a forfeit before any stage nothing", async () => {
    await inPlayer(async storage => {
      // A friend duel's stages carry the premium; a pair that lost after two stages keeps both.
      const one = value(await credit(storage, stage({ duel: true })));
      const two = value(await credit(storage, stage({ duel: true, stage_id: "second" })));
      const pay = duelRoomPay(storage, ROOM);
      expect(pay).toMatchObject({ turns: 2, duel_percent: 50, total: one.turn!.total + two.turn!.total });
      expect(one.turn).toMatchObject({ amount: 93, duel: 47 });
      // Another duel room where the pair gave up before finishing a stage: no stage, no claim, nothing.
      expect(duelRoomPay(storage, "Z".repeat(22))).toMatchObject({ turns: 0, total: 0, held: 0 });
    });
  });
  it("holds a public duel's premium per stage and pays it at the end, or nothing for a forfeit", async () => {
    await inPlayer(async storage => {
      value(await credit(storage, stage({ duel: true, duel_held: true })));
      const held = duelRoomPay(storage, ROOM).held;
      expect(held).toBe(47);
      const paid = value(creditDuelExtra(storage, { duel_id: "duel-1", room_id: ROOM, decided_ms: MONDAY, paid: true }, MONDAY, () => true));
      expect(paid).toMatchObject({ amount: 47, held: 47, paid: true });
      // A side that gave up with no stage done has nothing held, so nothing is written.
      const none = value(creditDuelExtra(storage, { duel_id: "duel-2", room_id: "Z".repeat(22), decided_ms: MONDAY, paid: false, reason: "forfeit" }, MONDAY, () => true));
      expect(none).toMatchObject({ amount: 0, held: 0 });
    });
  });
  it("tapers repeat wins over the same pair in a week, and keeps the old rule while off", async () => {
    const wins = (taper: boolean, opponent: string) => inPlayer(storage => Array.from({ length: 4 }, (_, index) =>
      value(creditDuelWin(storage, { duel_id: `duel-${taper}-${index}`, opponent, decided_ms: MONDAY + index }, MONDAY + DAY, () => true, RATES, { taper }))));
    const on = await wins(true, "pair-a");
    // 250, 125, then 63 (62.5 rounded half up); the third paid win reaches the weekly cap of 3.
    expect(on.map(win => [win.amount, win.reason ?? null])).toEqual([[250, null], [125, "repeat_pair"], [63, "repeat_pair"], [0, "weekly_cap"]]);
    expect(on.map(win => win.counted)).toEqual([true, true, true, false]);
    const off = await wins(false, "pair-b");
    expect(off.map(win => [win.amount, win.reason ?? null])).toEqual([[250, null], [0, "same_pair"], [0, "same_pair"], [0, "same_pair"]]);
    // Past the list a repeat pays 0 with the old reason, and a retry answers the same.
    const short: Rates = { ...RATES, duels: { ...RATES.duels, repeat_win_percents: [100] } };
    await inPlayer(storage => {
      value(creditDuelWin(storage, { duel_id: "x-1", opponent: "pair-c", decided_ms: MONDAY }, MONDAY, () => true, short, { taper: true }));
      const second = value(creditDuelWin(storage, { duel_id: "x-2", opponent: "pair-c", decided_ms: MONDAY }, MONDAY, () => true, short, { taper: true }));
      expect([second.amount, second.reason]).toEqual([0, "same_pair"]);
      expect(value(creditDuelWin(storage, { duel_id: "x-2", opponent: "pair-c", decided_ms: MONDAY }, MONDAY, () => true, short, { taper: true }))).toEqual(second);
    });
  });
});
