import { describe, expect, it } from "vitest";
import { canonicalJson } from "../src/protocol";
import { MAX_ROOM_V2_ARCHIVE_BYTES, MAX_ROW_BYTES } from "../src/v2/snapshot";
import { MAX_REPLAY_ARCHIVE_BYTES, factsForArchive, type ReplayArchive } from "../src/v2/replay-transfer";
import { ROOM_V2_TRANSFER_TABLES } from "../src/v2/storage-schema";
import { MAX_PHOTOS } from "../src/v2/photos";
import { MAX_PHOTO_BYTES } from "../src/v2/photo-image";
import { MAX_ROOM_PAIRS, MAX_ROOM_TURNS } from "../src/v2/row-bound";
import { fingerprint } from "../src/v2/open-turns";
import { boundedTurnValue } from "../src/v2/protocol";
import { sleepingLighthouseV3 } from "../src/v2/protocol-journey";
import type { ChapterRecording } from "../src/v2/chapter-types";
import { CHAINS, GUEST, HOST, ROOM } from "./history-chains";

// sleeping-lighthouse@3 at its structural widest: six stages, the most turn and pair rows a room holds (fingerprints and flat
// checkpoints) and two full turns at the widest packed length a branch. The worst room for a branch cap of B is B branches
// that each fork back to the start and play all six stages: any other fork adds a subset of that.
const lighthouse = CHAINS.find(chain => chain.name === "sleeping-lighthouse")!;
const limits = sleepingLighthouseV3.limits!, openRules = sleepingLighthouseV3.open_turns!;
const INVITE = "E".repeat(20), WHEN = "2026-10-13T00:00:00.000Z", STAGES = lighthouse.stages.length;
const SQLITE_ROW_LIMIT = 2_000_000, MAX_REPLAY_ARCHIVE_VALUES = 2_000_000;
type Json = Record<string, any>;
const bytes = (value: unknown) => new TextEncoder().encode(typeof value === "string" ? value : canonicalJson(value)).byteLength;
const values = (value: unknown): number => 1 + (Array.isArray(value) || (value !== null && typeof value === "object") ? Object.values(value as object).reduce((sum: number, child) => sum + values(child), 0) : 0);
const depth = (value: unknown): number => Array.isArray(value) || (value !== null && typeof value === "object") ? 1 + Math.max(0, ...Object.values(value as object).map(depth)) : 0;

/** A turn at the chapter's widest: its packed string padded so the record is `recording_bytes` long. */
function widestFull(record: Json): Json { return { ...record, packed: "A".repeat(openRules.recording_bytes - bytes({ ...record, packed: "" })) }; }
function roomState(branches: number): Json {
  return { schema_version: 2, room_id: ROOM, revision: 999, branch: branches - 1, stage_index: STAGES, ...sleepingLighthouseV3.key, host_id: HOST, guest_id: GUEST, checkpoint: lighthouse.stages[STAGES - 1].checkpoint,
    a_turn_id: null, completed_pair_ids: lighthouse.stages.map((_, stage) => `p${branches - 1}-${stage}`), invite_code: INVITE, invite_expires_at: WHEN, created_at: WHEN, updated_at: WHEN };
}
const pair = (branch: number, stage: number): Json => ({ pair_id: `p${branch}-${stage}`, branch, stage_index: stage, a: fingerprint(lighthouse.stages[stage].a as ChapterRecording), b: fingerprint(lighthouse.stages[stage].b as ChapterRecording), checkpoint: lighthouse.stages[stage].checkpoint });
function replayArchive(branches: number): ReplayArchive {
  const { invite_code: _invite, ...room } = roomState(branches); void _invite;
  const turns: Json[] = [], pairs: Json[] = [], full = widestFull(lighthouse.stages[STAGES - 1].b), print = fingerprint(lighthouse.stages[STAGES - 1].b as ChapterRecording);
  for (let index = 0; index < MAX_ROOM_TURNS; index++) turns.push({ turn_id: `t${index % branches}-${index % STAGES}-${"abcdefghijklmnopqrst"[index % 20]}`, player_id: HOST, accepted_revision: 999, recording: index < branches * 2 ? full : print });
  for (let index = 0; index < MAX_ROOM_PAIRS; index++) pairs.push(pair(index % branches, index % STAGES));
  return { schema_version: 1, room, turns, pairs } as unknown as ReplayArchive;
}
/** Row bytes the RoomV2 snapshot counts (as in tide-room-limits): the rows, a full-size photo on every turn up to the photo cap, the replay manifest, and
 * 1 KiB for every row each small table may hold. */
function snapshotRowBytes(branches: number): number {
  let rowid = 0;
  const row = (value: Json) => bytes({ rowid: String(++rowid), ...value });
  const archive = replayArchive(branches);
  let total = row({ id: 1, data: JSON.stringify(roomState(branches)) });
  for (const turn of archive.turns) total += row({ turn_id: turn.turn_id, player_id: turn.player_id, accepted_revision: turn.accepted_revision, data: JSON.stringify(turn.recording) });
  for (const entry of archive.pairs) total += row({ pair_id: entry.pair_id, data: JSON.stringify(entry) });
  const photo = row({ turn_id: "t31-5-b", data: JSON.stringify({ schema_version: 1, turn_id: "t31-5-b", owner_player_id: HOST, recording_hash: "f".repeat(64), photo_revision: 256, sha256: "f".repeat(64),
    width: 960, height: 960, byte_length: MAX_PHOTO_BYTES, jpeg_base64: "A".repeat(Math.ceil(MAX_PHOTO_BYTES / 3) * 4), updated_at: WHEN }) });
  total += Math.min(MAX_PHOTOS, archive.turns.length) * photo;
  total += row({ id: 1, data: JSON.stringify({ schema_version: 1, manifest: factsForArchive(archive, 999, "f".repeat(64)), acked_player_ids: [HOST, GUEST], transferred: false }) });
  for (const table of ROOM_V2_TRANSFER_TABLES) if (["operations", "photo_operations", "pair_reactions", "reaction_operations", "photo_delivery"].includes(table.name)) total += table.maxRows * 1024;
  return total;
}

describe("sleeping-lighthouse@3 room sizes", () => {
  it("keeps the widest checkpoint, closing turn body and stored rows inside the chapter's bounds", () => {
    const final = lighthouse.stages[STAGES - 1].checkpoint, closing = widestFull(lighthouse.stages[STAGES - 1].b);
    expect(bytes(final)).toBeLessThanOrEqual(limits.checkpoint_bytes); expect(values(final)).toBeLessThanOrEqual(limits.checkpoint_values);
    expect(bytes(closing)).toBe(openRules.recording_bytes);
    const body = { base_revision: 999, idempotency_key: "k".repeat(80), branch: 31, recording: closing, checkpoint: final };
    expect(() => boundedTurnValue(body, limits)).not.toThrow();
    expect(depth(body)).toBeLessThanOrEqual(16);
    const rows = [JSON.stringify(roomState(32)), JSON.stringify(pair(31, STAGES - 1)), JSON.stringify(closing)].map(bytes);
    for (const size of rows) expect(size * 1.5).toBeLessThanOrEqual(MAX_ROW_BYTES);
    expect(MAX_ROW_BYTES).toBeLessThan(SQLITE_ROW_LIMIT);
  });

  it("caps the room's branches so the fullest replay archive and room snapshot fit", () => {
    const branches = sleepingLighthouseV3.max_branches!;
    expect(branches).toBe(7);
    expect(MAX_ROOM_TURNS).toBeGreaterThanOrEqual(branches * STAGES);
    expect(branches * STAGES).toBeLessThanOrEqual(MAX_ROOM_PAIRS);
    const archive = replayArchive(branches);
    expect(bytes(archive)).toBeLessThanOrEqual(MAX_REPLAY_ARCHIVE_BYTES);
    expect(values(archive)).toBeLessThanOrEqual(MAX_REPLAY_ARCHIVE_VALUES);
    expect(snapshotRowBytes(branches)).toBeLessThanOrEqual(MAX_ROOM_V2_ARCHIVE_BYTES - 16 * 1024);
  });
});
