import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { canonicalJson, digest } from "../src/protocol";
import { MAX_ROOM_V2_ARCHIVE_BYTES, MAX_ROW_BYTES, type RoomV2Archive } from "../src/v2/snapshot";
import { MAX_REPLAY_ARCHIVE_BYTES, factsForArchive, type ReplayArchive } from "../src/v2/replay-transfer";
import { ROOM_V2_TRANSFER_TABLES } from "../src/v2/storage-schema";
import { MAX_PHOTOS } from "../src/v2/photos";
import { MAX_PHOTO_BYTES } from "../src/v2/photo-image";
import { MAX_ROOM_PAIRS, MAX_ROOM_TURNS } from "../src/v2/row-bound";
import { fingerprint } from "../src/v2/open-turns";
import { turnOfTheTideV3 } from "../src/v2/protocol-journey";
import type { ChapterRecording } from "../src/v2/chapter-types";
import { CHAINS, HOST, GUEST, ROOM, newRoom, open, play, playA, value } from "./history-chains";

// Turn of the Tide@3 room sizes. Open turns nest nothing: a room holds one recording in full for each of its branches (the
// newest turn) and a closing turn its partner has not acknowledged, every other turn as its fingerprint, and flat
// checkpoints. The sizes below are structural, from the chapter's widest packed turn (open.recording_bytes).
const tide = CHAINS.find(chain => chain.name === "turn-of-the-tide")!;
const INVITE = "E".repeat(20), WHEN = "2026-10-13T00:00:00.000Z";
const SQLITE_ROW_LIMIT = 2_000_000;
type Json = Record<string, any>;
const bytes = (value: unknown) => new TextEncoder().encode(typeof value === "string" ? value : canonicalJson(value)).byteLength;
/** Every value in the tree, the root included, as replay-transfer.ts counts them. */
const values = (value: unknown): number => 1 + (Array.isArray(value) || (value !== null && typeof value === "object") ? Object.values(value as object).reduce((sum: number, child) => sum + values(child), 0) : 0);
/** replay-transfer.ts MAX_REPLAY_ARCHIVE_NODES, which the client's replay transfer also applies. */
const MAX_REPLAY_ARCHIVE_VALUES = 2_000_000;
const limits = turnOfTheTideV3.limits!, openRules = turnOfTheTideV3.open_turns!;

/** A turn at the chapter's widest: its packed string padded so the record is `recording_bytes` long. Only the structure matters here. */
function widestFull(record: Json): Json {
  const header = bytes({ ...record, packed: "" });
  return { ...record, packed: "A".repeat(openRules.recording_bytes - header) };
}
function roomState(branches: number): Json {
  return { schema_version: 2, room_id: ROOM, revision: 999, branch: branches - 1, stage_index: 2, ...turnOfTheTideV3.key, host_id: HOST, guest_id: GUEST, checkpoint: tide.stages[1].checkpoint,
    a_turn_id: null, completed_pair_ids: [`p${branches - 1}-0`, `p${branches - 1}-1`], invite_code: INVITE, invite_expires_at: WHEN, created_at: WHEN, updated_at: WHEN };
}
const pairRow = (branch: number, stage: 0 | 1): Json => ({ pair_id: `p${branch}-${stage}`, branch, stage_index: stage, a: fingerprint(tide.stages[stage].a as ChapterRecording), b: fingerprint(tide.stages[stage].b as ChapterRecording), checkpoint: tide.stages[stage].checkpoint });
/** The fullest room the rules allow for `branches` branches: every turn row and pair row it may hold as fingerprints and checkpoints, and two full turns a branch. */
function replayArchive(branches: number): ReplayArchive {
  const { invite_code: _invite, ...room } = roomState(branches); void _invite;
  const turns: Json[] = [], pairs: Json[] = [], full = widestFull(tide.stages[1].b), print = fingerprint(tide.stages[1].b as ChapterRecording);
  for (let index = 0; index < MAX_ROOM_TURNS; index++) turns.push({ turn_id: `t${index % branches}-${index % 2}-${"abcdefghijklmnopqrst"[index % 20]}`, player_id: HOST, accepted_revision: 999, recording: index < branches * 2 ? full : print });
  for (let index = 0; index < MAX_ROOM_PAIRS; index++) pairs.push(pairRow(index % branches, (index % 2) as 0 | 1));
  return { schema_version: 1, room, turns, pairs } as unknown as ReplayArchive;
}
const SMALL_TABLES = ["operations", "photo_operations", "pair_reactions", "reaction_operations", "photo_delivery"];
/** Row bytes the RoomV2 snapshot counts: those rows, a full-size photo on every turn up to the photo cap, the replay manifest, and
 * 1 KiB for every receipt, reaction and delivery row each small table may hold. */
function snapshotRowBytes(branches: number): number {
  let rowid = 0;
  const row = (value: Json) => bytes({ rowid: String(++rowid), ...value });
  const archive = replayArchive(branches);
  let total = row({ id: 1, data: JSON.stringify(roomState(branches)) });
  for (const turn of archive.turns) total += row({ turn_id: turn.turn_id, player_id: turn.player_id, accepted_revision: turn.accepted_revision, data: JSON.stringify(turn.recording) });
  for (const entry of archive.pairs) total += row({ pair_id: entry.pair_id, data: JSON.stringify(entry) });
  const photo = row({ turn_id: "t31-1-b", data: JSON.stringify({ schema_version: 1, turn_id: "t31-1-b", owner_player_id: HOST, recording_hash: "f".repeat(64), photo_revision: 256, sha256: "f".repeat(64),
    width: 960, height: 960, byte_length: MAX_PHOTO_BYTES, jpeg_base64: "A".repeat(Math.ceil(MAX_PHOTO_BYTES / 3) * 4), updated_at: WHEN }) });
  total += Math.min(MAX_PHOTOS, archive.turns.length) * photo;
  total += row({ id: 1, data: JSON.stringify({ schema_version: 1, manifest: factsForArchive(archive, 999, "f".repeat(64)), acked_player_ids: [HOST, GUEST], transferred: false }) });
  for (const table of ROOM_V2_TRANSFER_TABLES) if (SMALL_TABLES.includes(table.name)) total += table.maxRows * 1024;
  return total;
}
/** The widest row of each small table, every field at its longest. */
function widestSmallRows(): number[] {
  const hash = "f".repeat(64), key = "k".repeat(80), rowid = "9223372036854775807", request = { request_key: `${HOST}:${key}`, request_hash: hash };
  const reaction = { schema_version: 1, pair_id: "p31-1", player_id: HOST, a_hash: hash, b_hash: hash, reaction_revision: 256, reaction: "sparkles" };
  return [
    { rowid, ...request, receipt: JSON.stringify({ schema_version: 2, room_id: ROOM, idempotency_key: key, request_hash: hash, operation: "turns", accepted_revision: 999, branch: 31, stage_index: 1,
      stage_id: "set-the-tide", turn_id: "t31-1-b", recording_hash: hash, pair_id: "p31-1", checkpoint_hash: hash }) },
    { rowid, ...request, receipt: JSON.stringify({ schema_version: 1, room_id: ROOM, idempotency_key: key, request_hash: hash, operation: "photo_upload", turn_id: "t31-1-b", recording_hash: hash, photo_revision: 256, photo_hash: hash }) },
    { rowid, reaction_key: `p31-1:${HOST}`, data: JSON.stringify(reaction) },
    { rowid, ...request, receipt: JSON.stringify({ ...reaction, room_id: ROOM, idempotency_key: key, request_hash: hash }) },
    { rowid, turn_id: "t31-1-b", data: JSON.stringify({ schema_version: 1, turn_id: "t31-1-b", recording_hash: hash, photo_revision: 256, sha256: hash, intended_player_ids: [HOST, GUEST], acked_player_ids: [HOST, GUEST], removed: false }) },
  ].map(bytes);
}

/** Pads one stored row with trailing whitespace to exactly `size` bytes. */
async function pad(stub: ReturnType<typeof newRoom>, table: "room" | "turns" | "pairs", key: string | number, size: number): Promise<void> {
  const column = table === "room" ? "id" : table === "turns" ? "turn_id" : "pair_id";
  await runInDurableObject(stub, async (_, ctx) => {
    const raw = ctx.storage.sql.exec<{ data: string }>(`SELECT data FROM ${table} WHERE ${column}=?`, key).one().data.trimEnd();
    expect(bytes(raw)).toBeLessThanOrEqual(size);
    ctx.storage.sql.exec(`UPDATE ${table} SET data=? WHERE ${column}=?`, raw + " ".repeat(size - bytes(raw)), key);
  });
}
const parsed = (text: string): RoomV2Archive => JSON.parse(text) as RoomV2Archive;
afterEach(async () => { await reset(); });

describe("Turn of the Tide room sizes", () => {
  it("bounds a stored row at 1.5 MiB: under the SQLite row limit, and 1.5x the widest tide room, pair and turn rows", () => {
    expect(MAX_ROW_BYTES).toBe(1_572_864);
    expect(MAX_ROW_BYTES).toBeLessThan(SQLITE_ROW_LIMIT);
    const roomRow = bytes(JSON.stringify(roomState(32))), widestPair = limits.checkpoint_bytes + 2 * limits.recording_bytes! + 16_384, turnRow = bytes(JSON.stringify(widestFull(tide.stages[1].b)));
    expect(turnRow).toBe(openRules.recording_bytes);
    // A stored pair row holds a checkpoint and two fingerprints, far under the widest the bounds allow (two full turns).
    expect(bytes(JSON.stringify(pairRow(31, 1)))).toBeLessThan(widestPair);
    for (const size of [roomRow, widestPair, turnRow]) expect(size * 1.5).toBeLessThanOrEqual(MAX_ROW_BYTES);
  });

  it("exports and restores a tide room whose rows reach the bound, and refuses one byte more", async () => {
    const stub = newRoom();
    const state = await play(stub, await open(stub, tide), tide, 0);
    expect(state.stage_index).toBe(2);
    await pad(stub, "room", 1, 64 * 1024);
    await pad(stub, "pairs", "p0-1", limits.checkpoint_bytes + 2 * limits.recording_bytes!);
    await pad(stub, "turns", "t0-1-b", MAX_ROW_BYTES);
    const archive = value(await stub.exportSnapshot("d".repeat(40))), target = newRoom();
    expect(await target.restoreSnapshot(archive, ROOM)).toMatchObject({ ok: true });
    expect(parsed(value(await target.exportSnapshot("d".repeat(40)))).payload.tables).toEqual(parsed(archive).payload.tables);
    expect(value(await target.snapshot(GUEST))).toEqual(value(await stub.snapshot(GUEST)));
    expect(value(await target.pairRecording(GUEST, "p0-1"))).toMatchObject({ checkpoint: tide.stages[1].checkpoint });
    // One byte over: restore of a rehashed archive refuses it, and so does export.
    const over = parsed(archive), turns = over.payload.tables.find(table => table.name === "turns")!;
    const row = turns.rows.find(entry => entry.turn_id === "t0-1-b")!; row.data = String(row.data) + " ";
    over.checksum.value = await digest(canonicalJson(over.payload));
    expect(await newRoom().restoreSnapshot(canonicalJson(over), ROOM)).toMatchObject({ ok: false, code: "snapshot_too_large" });
    await pad(stub, "turns", "t0-1-b", MAX_ROW_BYTES + 1);
    expect(await stub.exportSnapshot("d".repeat(40))).toMatchObject({ ok: false, code: "snapshot_too_large" });
  });

  it("caps the tide at seven branches: the fullest replay archive and room snapshot fit", () => {
    expect(turnOfTheTideV3.max_branches).toBe(7);
    expect(Math.max(...widestSmallRows())).toBeLessThanOrEqual(1024);
    const branches = turnOfTheTideV3.max_branches!, archive = replayArchive(branches);
    expect(bytes(archive)).toBeLessThanOrEqual(MAX_REPLAY_ARCHIVE_BYTES);
    expect(values(archive)).toBeLessThanOrEqual(MAX_REPLAY_ARCHIVE_VALUES);
    // Some 16 KiB of envelope, table schemas and checksum ride on top of the rows.
    expect(snapshotRowBytes(branches)).toBeLessThanOrEqual(MAX_ROOM_V2_ARCHIVE_BYTES - 16 * 1024);
  });

  it("lets a tide room fork six times, then reports its history full", async () => {
    const stub = newRoom();
    let state = await open(stub, tide);
    for (let branch = 0; branch < 7; branch++) {
      state = await playA(stub, state, tide.stages[0]);
      const forked = await stub.fork(HOST, { base_revision: state.revision, branch: state.branch, stage_index: 0, idempotency_key: crypto.randomUUID() });
      if (branch < 6) state = value(forked).room;
      else expect(forked).toMatchObject({ ok: false, code: "room_history_full" });
    }
    expect(state.branch).toBe(6);
  });
});
