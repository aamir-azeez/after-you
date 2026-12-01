import { canonicalJson, digest } from "../src/protocol";
import { handoffTick } from "../src/v2/open-turns";
import { checkTicks, packRecording, unpackRecording } from "../src/v2/recording-codec";
import type { ChapterCheckpoint, ChapterRecording } from "../src/v2/chapter-types";

/**
 * Open turns chains for tests (v2/open-turns.ts): each stage as two turns, the first (`a`) and the closing one (`b`), with the
 * flat checkpoint that closes it, built from the native fixtures' first and closing turns (game/tests/fixtures, written by
 * scripts/chapter_fixtures.py) and hashed again. The server never simulates, so the closing turn is the fixture's own last turn
 * handed over from the first, with its end state kept. Every turn is packed, as an open turns room takes no other form.
 */
export type Json = Record<string, any>;
export type OpenStage = { a: Json; b: Json; checkpoint: Json };
const other = (slot: string) => slot === "p0" ? "p1" : "p0";
async function hashed(record: Json): Promise<Json> {
  const { recording_hash: _old, ...body } = record; void _old;
  return { ...body, recording_hash: await digest(canonicalJson(body)) };
}
function listed(record: Json): { actions: Json[]; replay_checks: Json[] } {
  return unpackRecording(record.packed, record.duration_ticks, record.final_state_hash, record.duration_ticks) as unknown as { actions: Json[]; replay_checks: Json[] };
}
/** A fixture turn packed again under a new header (its runs and checks unchanged). */
async function turn(fixture: Json, header: Json): Promise<Json> {
  const { actions, replay_checks } = listed(fixture), known = new Map(replay_checks.map(check => [check.tick, check.state_hash]));
  const checks = checkTicks(fixture.duration_ticks).map(tick => ({ tick, state_hash: known.get(tick) ?? fixture.final_state_hash }));
  return hashed({ ...structuredClone(fixture), ...header, packed: packRecording(actions as never, checks, fixture.duration_ticks) });
}
async function stage(first: Json, closing: Json, end: Json, previous: Json): Promise<OpenStage> {
  const slot = previous.next_first_slot ?? "p0";
  const a = await turn(first, { checkpoint_hash: previous.checkpoint_hash, player_slot: slot });
  const b = await turn(closing, { checkpoint_hash: previous.checkpoint_hash, player_slot: other(slot), source_recording_hash: a.recording_hash,
    handoff_tick: handoffTick(a as ChapterRecording, null), start_hash: a.handoff_hash, handoff_hash: await digest(`world ${previous.checkpoint_hash} 2`) });
  const { proof: _proof, a_recording_hash: _a, b_recording_hash: _b, checkpoint_hash: _hash, ...rest } = structuredClone(end); void _proof; void _a; void _b; void _hash;
  const body = { ...rest, previous_checkpoint_hash: previous.checkpoint_hash, turn_hashes: [a.recording_hash, b.recording_hash], next_first_slot: other(b.player_slot) };
  return { a, b, checkpoint: { ...body, checkpoint_hash: await digest(canonicalJson(body)) } };
}

/** The stages of a chapter from its fixtures' [first turn, closing turn, end checkpoint] triples, in order, from the chapter's opening checkpoint. */
export async function openStages(initial: ChapterCheckpoint, triples: readonly (readonly [Json, Json, Json])[]): Promise<readonly OpenStage[]> {
  const stages: OpenStage[] = []; let previous = initial as unknown as Json;
  for (const [first, closing, end] of triples) { const built = await stage(first, closing, end, previous); stages.push(built); previous = built.checkpoint; }
  return Object.freeze(stages);
}
