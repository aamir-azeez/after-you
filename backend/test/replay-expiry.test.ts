import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { notificationAlarmOwned } from "../src/notification-storage";
import { REPLAY_KEEP_MS, replayExpiryDue } from "../src/v2/replay-expiry";
import type { HistoryView } from "../src/v2/history-room";
import { CHAINS, GUEST, HOST, fork, newRoom, open, play, value, type Room } from "./history-chains";
import { configJson } from "./config";
import { meterRows } from "./meter";

// The replay time limit on finished rooms (v2/replay-expiry.ts): a year, on unless REPLAY_EXPIRY_PAUSED.
const shared = env as unknown as Record<string, unknown>;
const ON = configJson({});
const PAUSED = configJson({ features: ["REPLAY_EXPIRY_PAUSED"] });
const relay = CHAINS[0], long = CHAINS[4];
const DAY = 86_400_000;
beforeEach(() => { delete shared.CONFIG; });
afterEach(async () => { delete shared.CONFIG; await reset(); });

type Facts = { alarm: number | null; due: number | null; owned: boolean; held: number; stubs: number; runs: number };
const facts = (room: Room) => runInDurableObject(room, async (_, ctx): Promise<Facts> => {
  const alarm = await ctx.storage.getAlarm();
  const rows = ctx.storage.sql.exec<{ data: string }>("SELECT data FROM turns").toArray();
  const stub = (data: string) => Object.keys(JSON.parse(data)).length === 1;
  return { alarm, due: replayExpiryDue(ctx.storage), owned: notificationAlarmOwned(ctx.storage, "RoomV2", alarm), held: rows.filter(row => !stub(row.data)).length, stubs: rows.filter(row => stub(row.data)).length, runs: rows.filter(row => "packed" in JSON.parse(row.data)).length };
});
/** Moves the clock to run out now, keeping the alarm's marker in step, as time passing would. */
const runOut = (room: Room) => runInDurableObject(room, async (_, ctx) => {
  ctx.storage.sql.exec("UPDATE replay_expiry SET due_at=?", Date.now() - 1);
  ctx.storage.sql.exec("UPDATE notification_alarm SET due_at=?", Date.now() - 1);
  await ctx.storage.setAlarm(Date.now() - 1);
});
const fire = (room: Room) => runInDurableObject(room, async instance => (instance as unknown as { alarm(): Promise<void> }).alarm());
/** A finished room a member then opened, which arms its clock unless the limit is paused. */
async function finished(chain = relay): Promise<Room> {
  const room = newRoom();
  await play(room, await open(room, chain), chain, 0);
  value(await room.snapshot(HOST));
  if (shared.CONFIG !== PAUSED) await expect.poll(async () => (await facts(room)).due, { timeout: 2000 }).not.toBeNull();
  return room;
}
const history = async (room: Room, player: string) => value(await room.history(player, 1)) as HistoryView;

describe("the replay time limit", () => {
  it("is paused by REPLAY_EXPIRY_PAUSED: a finished room arms nothing and keeps its replays", async () => {
    shared.CONFIG = PAUSED;
    const room = await finished();
    expect(await facts(room)).toMatchObject({ alarm: null, due: null, owned: true, stubs: 0 });
  });

  it("is on by default and arms a year when a member first opens the finished room, shares the alarm, keeps export working, and never deletes on a read", async () => {
    shared.CONFIG = ON;
    const before = Date.now();
    const room = await finished();
    const armed = await facts(room);
    expect(armed.due).toBeGreaterThanOrEqual(before + REPLAY_KEEP_MS);
    expect(armed).toMatchObject({ alarm: armed.due, owned: true, stubs: 0 });
    // Export still accepts the room's alarm as owned.
    expect((await room.exportSnapshot("d".repeat(40))).ok).toBe(true);
    // Reads only read.
    for (let i = 0; i < 3; i++) value(await room.snapshot(HOST));
    expect(await facts(room)).toMatchObject({ due: armed.due, stubs: 0 });
  });

  it("at the end, with both phones on attempt history, keeps only hashes, the listing and the times, and costs one alarm", async () => {
    shared.CONFIG = ON;
    const room = await finished(long);
    for (const who of [HOST, GUEST]) await history(room, who);
    const listed = value(await room.lobbySnapshot(HOST));
    await runOut(room);
    const { rows } = await meterRows({ room }, () => fire(room));
    // Measured 2026-10-29 on the six stage level it had then: one Durable Object request (the alarm), 413 rows read and 44 written.
    expect(rows.room.written).toBeLessThan(80);
    expect(rows.room.read).toBeLessThan(600);
    const after = await facts(room);
    // An open turns room keeps each turn as its fingerprint (no runs); only the last closing turn, kept in full until the partner acknowledges it, still carries them.
    expect(after).toMatchObject({ alarm: null, due: null, owned: true });
    expect(after.runs).toBeLessThanOrEqual(1);
    expect(after.stubs + after.held).toBe(long.stages.length * 2);
    // Listing, times and hashes stay; the room now reads as finished with its replays gone.
    const relisted = value(await room.lobbySnapshot(HOST)) as { room_id: string; created_at: string; updated_at: string };
    expect([relisted.room_id, relisted.created_at, relisted.updated_at]).toEqual([listed.room_id, listed.created_at, listed.updated_at]);
    expect(await room.snapshot(HOST)).toMatchObject({ ok: false, code: "replay_transferred" });
    const attempts = (await history(room, GUEST)).attempts;
    expect(attempts.every(item => item.state === "offloaded" && /^[a-f0-9]{64}$/.test(item.digest))).toBe(true);
    expect((await room.exportSnapshot("d".repeat(40))).ok).toBe(true);
  });

  it("at the end, with an older phone, completes the replay transfer as if both saved it, and a phone that saved it can send it back", async () => {
    shared.CONFIG = ON;
    const room = await finished();
    // The host's phone saved the archive (replay transfer); the guest's never did.
    const saved = value(await room.replayTransfer(HOST));
    const key = { schema_version: 1, epoch: saved.manifest.epoch, archive_hash: saved.manifest.archive_hash };
    value(await room.acknowledgeReplayTransfer(HOST, key));
    await runOut(room);
    await fire(room);
    expect(await facts(room)).toMatchObject({ due: null, alarm: null, owned: true, held: 0 });
    expect(value(await room.replayTransfer(GUEST, false))).toMatchObject({ transferred: true, archive: null });
    expect(await room.snapshot(HOST)).toMatchObject({ ok: false, code: "replay_transferred" });
    // The host's phone puts it back.
    expect(await room.restoreReplayTransfer(HOST, { ...key, archive: saved.archive })).toMatchObject({ ok: true });
    expect((await facts(room)).stubs).toBe(0);
  });

  it("shares the alarm with a waiting turn hint, and a failing clock tries again in an hour without blocking export", async () => {
    shared.CONFIG = configJson({ features: ["NOTIFICATIONS_ENABLED"] });
    const room = await finished();
    const armed = await facts(room);
    // The finishing turn queued a hint for the partner: the alarm is the earlier of the two.
    expect(armed.due).not.toBeNull();
    expect(armed.alarm).toBeLessThan(armed.due!);
    expect(armed.owned).toBe(true);
    // The alarm fires for the hint: the clock waits, the hint's schedule keeps both.
    await fire(room);
    const later = await facts(room);
    expect(later).toMatchObject({ due: armed.due, owned: true, stubs: 0 });
    expect(later.alarm === null || later.alarm <= armed.due!).toBe(true);
    // A clock that fails (a broken replay transfer row) is moved an hour on, and the room stays exportable.
    await runInDurableObject(room, async (_, ctx) => {
      ctx.storage.sql.exec("CREATE TABLE IF NOT EXISTS replay_transfer (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)");
      ctx.storage.sql.exec("INSERT OR REPLACE INTO replay_transfer VALUES (1,'not json')");
    });
    await runOut(room);
    await fire(room);
    const retried = await facts(room);
    expect(retried.due).toBeGreaterThan(Date.now() + 3_000_000);
    expect(retried).toMatchObject({ owned: true, stubs: 0 });
  });

  it("leaves a room that is not finished any more, arms rooms finished before the switch on their next read, and does nothing while paused", async () => {
    shared.CONFIG = ON;
    const forked = await finished();
    await fork(forked, value(await forked.snapshot(HOST)), 1);
    await runOut(forked);
    await fire(forked);
    expect(await facts(forked)).toMatchObject({ due: null, stubs: 0, owned: true });

    shared.CONFIG = PAUSED;
    const older = await finished();
    expect((await facts(older)).due).toBeNull();
    shared.CONFIG = ON;
    value(await older.snapshot(GUEST));
    await expect.poll(async () => (await facts(older)).due, { timeout: 2000 }).toBeGreaterThan(Date.now() + REPLAY_KEEP_MS - DAY);
    expect((await facts(older)).owned).toBe(true);

    // Paused when the clock runs out: nothing goes, and the clock does.
    await runOut(older);
    shared.CONFIG = PAUSED;
    await fire(older);
    expect(await facts(older)).toMatchObject({ due: null, stubs: 0, alarm: null, owned: true });
  });

  it("drops the clock when the room is erased, and a restored room starts without one", async () => {
    shared.CONFIG = ON;
    const room = await finished();
    const archive = value(await room.exportSnapshot("d".repeat(40)));
    const target = newRoom();
    expect(await target.restoreSnapshot(archive, "R".repeat(22))).toMatchObject({ ok: true });
    expect(await facts(target)).toMatchObject({ due: null, alarm: null, owned: true, stubs: 0 });
    // Both members leave: the room is erased with its clock.
    for (const who of [HOST, GUEST]) value(await room.leaveFinished(who));
    expect(await facts(room)).toMatchObject({ due: null, alarm: null, owned: true });
  });
});
