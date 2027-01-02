import { env } from "cloudflare:workers";
import type { Outcome } from "../src/protocol";
import type { RoomSnapshotV2, RoomV2 } from "../src/v2/room";
import { firstStepsV2, levelNext, turnOfTheTideV3 } from "../src/v2/protocol-journey";
import { highAndLowV2 } from "../src/v2/protocol-cooperative";
import { openStages } from "./open-chain";
import { RELAY_STAGES } from "./relay-chain";
import { JOIN_VERSIONS } from "./relay-chain-key";
import steps0A from "../../game/tests/fixtures/journey/first-steps-v2-a-little-lift-a.json";
import steps0C from "../../game/tests/fixtures/journey/first-steps-v2-a-little-lift-c.json";
import steps0End from "../../game/tests/fixtures/journey/first-steps-v2-a-little-lift-checkpoint.json";
import steps1A from "../../game/tests/fixtures/journey/first-steps-v2-a-place-to-grow-a.json";
import steps1C from "../../game/tests/fixtures/journey/first-steps-v2-a-place-to-grow-c.json";
import steps1End from "../../game/tests/fixtures/journey/first-steps-v2-a-place-to-grow-checkpoint.json";
import high0A from "../../game/tests/fixtures/cooperative/high-and-low-v2-upper-path-a.json";
import high0C from "../../game/tests/fixtures/cooperative/high-and-low-v2-upper-path-c.json";
import high0End from "../../game/tests/fixtures/cooperative/high-and-low-v2-upper-path-checkpoint.json";
import high1A from "../../game/tests/fixtures/cooperative/high-and-low-v2-down-and-around-a.json";
import high1C from "../../game/tests/fixtures/cooperative/high-and-low-v2-down-and-around-c.json";
import high1End from "../../game/tests/fixtures/cooperative/high-and-low-v2-down-and-around-checkpoint.json";
import tide0A from "../../game/tests/fixtures/journey/turn-of-the-tide-v3-set-the-tide-a.json";
import tide0C from "../../game/tests/fixtures/journey/turn-of-the-tide-v3-set-the-tide-c.json";
import tide0End from "../../game/tests/fixtures/journey/turn-of-the-tide-v3-set-the-tide-checkpoint.json";
import tide1A from "../../game/tests/fixtures/journey/turn-of-the-tide-v3-slack-water-a.json";
import tide1C from "../../game/tests/fixtures/journey/turn-of-the-tide-v3-slack-water-c.json";
import tide1End from "../../game/tests/fixtures/journey/turn-of-the-tide-v3-slack-water-checkpoint.json";
/** One played-through lineage of a chapter: each stage's records and the checkpoint they reach. */
import next0A from "../../game/tests/fixtures/journey/next-one-a.json";
import next0C from "../../game/tests/fixtures/journey/next-one-f.json";
import next0End from "../../game/tests/fixtures/journey/next-one-checkpoint.json";
import next1A from "../../game/tests/fixtures/journey/next-two-a.json";
import next1C from "../../game/tests/fixtures/journey/next-two-d.json";
import next1End from "../../game/tests/fixtures/journey/next-two-checkpoint.json";
import next2A from "../../game/tests/fixtures/journey/next-three-a.json";
import next2C from "../../game/tests/fixtures/journey/next-three-f.json";
import next2End from "../../game/tests/fixtures/journey/next-three-checkpoint.json";
import next3A from "../../game/tests/fixtures/journey/next-four-a.json";
import next3C from "../../game/tests/fixtures/journey/next-four-d.json";
import next3End from "../../game/tests/fixtures/journey/next-four-checkpoint.json";
import next4A from "../../game/tests/fixtures/journey/next-five-a.json";
import next4C from "../../game/tests/fixtures/journey/next-five-f.json";
import next4End from "../../game/tests/fixtures/journey/next-five-checkpoint.json";

export type Json = Record<string, any>;
export type Stage = { a: Json; b: Json; checkpoint: Json };
export type Chain = { name: string; key: { level_id: string; level_version: number; definition_hash: string }; stages: Stage[] };
const chain = (name: string, stages: Stage[]): Chain => ({ name, key: { level_id: stages[0].a.level_id, level_version: stages[0].a.level_version, definition_hash: stages[0].a.definition_hash }, stages });
/** Every adapter family that plays open turns: Relay Isles@3, First Steps@2, High and Low@2, Turn of the Tide@3 and the five stages of level-next@1, each stage as two turns (test/open-chain.ts). */
export const CHAINS: Chain[] = [
  chain("relay-isles", [...RELAY_STAGES]),
  chain("first-steps", [...await openStages(firstStepsV2.initial(), [[steps0A, steps0C, steps0End], [steps1A, steps1C, steps1End]])]),
  chain("high-and-low", [...await openStages(highAndLowV2.initial(), [[high0A, high0C, high0End], [high1A, high1C, high1End]])]),
  chain("turn-of-the-tide", [...await openStages(turnOfTheTideV3.initial(), [[tide0A, tide0C, tide0End], [tide1A, tide1C, tide1End]])]),
  chain("level-next", [...await openStages(levelNext.initial(), [[next0A, next0C, next0End], [next1A, next1C, next1End], [next2A, next2C, next2End], [next3A, next3C, next3End], [next4A, next4C, next4End]])])
];
export const HOST = "H".repeat(22), GUEST = "G".repeat(22), ROOM = "R".repeat(22), INVITE = "AB".repeat(10);
export { JOIN_VERSIONS };
export type Room = DurableObjectStub<RoomV2>;
export const newRoom = (): Room => env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId());
export function value<T>(outcome: Outcome<T>): T { if (!outcome.ok) throw new Error(`${outcome.status} ${outcome.code}`); return outcome.value; }
export type Players = { host: string; guest: string };
const DEFAULT_PLAYERS: Players = { host: HOST, guest: GUEST };
export const owner = (recording: Json, players = DEFAULT_PLAYERS) => recording.player_slot === "p0" ? players.host : players.guest;
export async function open(room: Room, selected: Chain, roomId = ROOM): Promise<RoomSnapshotV2> {
  value(await room.initialize(roomId, HOST, INVITE, selected.key));
  return value(await room.join(GUEST, INVITE, JOIN_VERSIONS));
}
export async function playA(room: Room, state: RoomSnapshotV2, stage: Stage, players = DEFAULT_PLAYERS): Promise<RoomSnapshotV2> {
  return value(await room.commit(owner(stage.a, players), { base_revision: state.revision, branch: state.branch, idempotency_key: crypto.randomUUID(), recording: stage.a })).room;
}
export async function playB(room: Room, state: RoomSnapshotV2, stage: Stage, players = DEFAULT_PLAYERS): Promise<RoomSnapshotV2> {
  return value(await room.commit(owner(stage.b, players), { base_revision: state.revision, branch: state.branch, idempotency_key: crypto.randomUUID(), recording: stage.b, checkpoint: stage.checkpoint })).room;
}
/** Plays stages [from, to) from the room's current stage. */
export async function play(room: Room, state: RoomSnapshotV2, selected: Chain, from: number, to = selected.stages.length, players = DEFAULT_PLAYERS): Promise<RoomSnapshotV2> {
  for (let index = from; index < to; index++) state = await playB(room, await playA(room, state, selected.stages[index], players), selected.stages[index], players);
  return state;
}
export async function fork(room: Room, state: RoomSnapshotV2, stageIndex: number, player = HOST): Promise<RoomSnapshotV2> {
  return value(await room.fork(player, { base_revision: state.revision, branch: state.branch, stage_index: stageIndex, idempotency_key: crypto.randomUUID() })).room;
}
