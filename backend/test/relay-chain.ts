import { relayIslesV3 } from "../src/v2/protocol-journey";
import { canonicalJson, digest } from "../src/protocol";
import { openStages, type Json, type OpenStage } from "./open-chain";
import relayA from "../../game/tests/fixtures/journey/relay-isles-v3-relay-a.json";
import relayC from "../../game/tests/fixtures/journey/relay-isles-v3-relay-c.json";
import relayEnd from "../../game/tests/fixtures/journey/relay-isles-v3-relay-checkpoint.json";
import gardenA from "../../game/tests/fixtures/journey/relay-isles-v3-garden-a.json";
import gardenC from "../../game/tests/fixtures/journey/relay-isles-v3-garden-c.json";
import gardenEnd from "../../game/tests/fixtures/journey/relay-isles-v3-final-checkpoint.json";

/**
 * The test chapter: Relay Isles@3, the simplest kept chapter (two stages, free, no controls). Tests that only need a room
 * name it by RELAY_KEY (its creation flag is on in every test env, test/config.ts withConfig); tests that play turns take
 * RELAY_STAGES: each stage as two turns (`a` and the closing `b`) and the flat checkpoint that closes it (test/open-chain.ts).
 */
export const RELAY_KEY = { ...relayIslesV3.key };
export { JOIN_VERSIONS, RELAY_FLAG } from "./relay-chain-key";
export type { Json };
export type RelayStage = OpenStage;
export const RELAY_STAGES: readonly RelayStage[] = await openStages(relayIslesV3.initial(), [[relayA, relayC, relayEnd], [gardenA, gardenC, gardenEnd]]);

async function rerecord(input: Json): Promise<Json> { const body = { ...input }; delete body.recording_hash; return { ...input, recording_hash: await digest(canonicalJson(body)) }; }
async function rehash(input: Json): Promise<Json> { const body = { ...input }; delete body.checkpoint_hash; delete body.proof; return { ...input, checkpoint_hash: await digest(canonicalJson(body)) }; }
/**
 * The Relay Isles chain with catch assistance off, every hash and link redone, as a board or a duel counts only such runs.
 * The server checks structure and hashes, not physics, so it accepts them; only the offline replay (the Godot job) would
 * find they no longer replay.
 */
export async function unassistedRelay(): Promise<RelayStage[]> {
  const stages: RelayStage[] = [];
  let previous = RELAY_STAGES[0].a.checkpoint_hash as string;
  for (const stage of RELAY_STAGES) {
    const a = await rerecord({ ...stage.a, catch_assistance: false, checkpoint_hash: previous });
    const b = await rerecord({ ...stage.b, catch_assistance: false, checkpoint_hash: previous, source_recording_hash: a.recording_hash });
    const checkpoint = await rehash({ ...stage.checkpoint, previous_checkpoint_hash: previous, turn_hashes: [a.recording_hash, b.recording_hash] });
    stages.push({ a, b, checkpoint }); previous = checkpoint.checkpoint_hash as string;
  }
  return stages;
}
/** A phone's own copy of a finished run: each stage's turns nested again under the room's flat checkpoint (WIRE.md section 10). */
export function nest(initial: unknown, stages: readonly RelayStage[]): Json {
  let nested = initial as Json;
  for (const stage of stages) nested = { ...stage.checkpoint, proof: { checkpoint: nested, turns: [stage.a, stage.b] } };
  return nested;
}
