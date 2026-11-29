import { checkRoutesAndLevers, openPhysicalRecording, physicalRecording, physicalAccepted as accepted } from "./protocol-physical-recording";
import { ApiError, HASH_PATTERN, canonicalJson, digest, integer, object } from "../protocol";
import { boundedValue, exact, MAX_CHECKPOINT_BYTES } from "./protocol-relay";
import { comfortRules, openControls, openTurns, sharedBall, type ChapterAdapter, type ChapterCheckpoint, type ChapterRecording } from "./chapter-types";
import { OPEN_CHECKPOINT_KEYS, OPEN_CHECKPOINT_SCHEMA, openAccepted, openBallProblem, openStageEnds, openTurnsProblem } from "./open-turns";
import highDefinition from "./high-and-low.json";
import highInitial from "./high-and-low-initial.json";
import rollingDefinition from "./rolling-home.json";
import rollingInitial from "./rolling-home-initial.json";
import houseDefinition from "./a-house-for-two.json";
import houseInitial from "./a-house-for-two-initial.json";
import wellDefinition from "./the-wishing-well.json";
import wellInitial from "./the-wishing-well-initial.json";
import highV2Definition from "./high-and-low-v2.json";
import highV2Initial from "./high-and-low-v2-initial.json";
import rollingV2Definition from "./rolling-home-v2.json";
import rollingV2Initial from "./rolling-home-v2-initial.json";
import houseV2Definition from "./a-house-for-two-v2.json";
import houseV2Initial from "./a-house-for-two-v2-initial.json";

export const HIGH_AND_LOW_HASH = "233aed81c13323217c915a88a9e38bea85ec607b0a850f1cb14dbd7ca921786f";
export const ROLLING_HOME_HASH = "a329a4713d4265dbc7073bfdb3ce2790b2048571374e53ac2b0e0623192482f3";
export const HOUSE_HASH = "0a42185e8ce24dba36c9af6036f19e0ecd6e809be06132351cf6e0cfaae0e2ac";
export const WISHING_WELL_HASH = "d7a4fe1b5b14a724d2e009a2e508488a9b79c8a74a72bdddbfc554a923f2be06";
export const HIGH_AND_LOW_V2_HASH = "5abbdf1d32260e301a63eb595eed9190d7b00b95b527ec9683d95cbacb179f22";
export const ROLLING_HOME_V2_HASH = "664c226ad84f0d60df652d68320c301ed1b245cefb29a27936ee0c30b38bd868";
export const HOUSE_V2_HASH = "713a33b8bbf1dc83693610b4110022761fafe3ea8bdcd8aeb9a32f050174dd2a";

type Surface = { id: string; rect_cm: number[]; height_cm?: number; owner_slot?: string; axis?: string; from_height_cm?: number; to_height_cm?: number };
type Marker = { id: string; position_cm: number[]; surface_id: string; radius_cm: number; owner_slot?: string; prop_id?: string; plate?: boolean; plate_cm?: number[] };
type Definition = {
  id: string; version: number; simulation_version: number; premium: boolean; turn_limits?: unknown; islands: Surface[]; bridges: Surface[]; stairs: Surface[];
  props: (Marker & { kind: string })[];
  stages: { id: string; version: number; first_player_slot: string; turn_cap?: number; gates: { route_id: string }[]; levers: Marker[]; ball_pads: Marker[]; pressure_pads: Marker[];
    goal: Marker; goal_policy: { kind: string; prop_id?: string; socket_id?: string };
    source_policy: { kind: string; pad_id?: string; ball_pad_id?: string; prop_id?: string }; handoff?: Marker }[];
};
const CHECKPOINT_KEYS = ["schema_version", "level_id", "level_version", "definition_hash", "stage_index", "completed_stage_id", "next_stage_id", "players", "mechanisms", "previous_checkpoint_hash", "a_recording_hash", "b_recording_hash", "checkpoint_hash", "proof"];
function need(value: unknown, code: string): asserts value { if (!value) throw new ApiError(422, code); }
function inside(p: Record<string, unknown>, marker: Marker, radius = marker.radius_cm): boolean {
  return p.surface_id === marker.surface_id && (Number(p.x) - marker.position_cm[0]) ** 2 + (Number(p.z) - marker.position_cm[1]) ** 2 <= radius ** 2;
}

/** A player at the stage goal: inside its radius, or on its own half (p0 west, p1 east) of the goal's squircle plate
 * (|x/a|^4 + |z/b|^4 <= 1, whole centimetres, a and b in plate_cm) when the goal counts one (the client's core/goal_plate.gd). */
function atGoal(p: Record<string, unknown>, goal: Marker, slot: string): boolean {
  if (!goal.plate) return inside(p, goal);
  const dx = Number(p.x) - goal.position_cm[0], dz = Number(p.z) - goal.position_cm[1];
  if (slot === "p0" ? dx > 0 : dx < 0) return false;
  const a4 = BigInt(goal.plate_cm![0]) ** 4n, b4 = BigInt(goal.plate_cm![1]) ** 4n;
  return p.surface_id === goal.surface_id && BigInt(dx) ** 4n * b4 + BigInt(dz) ** 4n * a4 <= a4 * b4;
}

/** One bounded structural adapter for the shared native physical simulation.
 * Proof bytes are retained for native deterministic replay; the server does not simulate physics. */
export function adapter(definition: Definition, initial: ChapterCheckpoint, definitionHash: string): ChapterAdapter {
  const key = Object.freeze({ level_id: definition.id, level_version: definition.version, definition_hash: definitionHash });
  function catalog(value: Record<string, unknown>): void { need(value.level_id === key.level_id && value.level_version === key.level_version && value.definition_hash === key.definition_hash, "unsupported_chapter"); }
  // A definition declaring rules 9+ plays only those rules; published chapters keep 6/8.
  const pinned = definition.simulation_version >= 9 ? definition.simulation_version : 0;
  const supported: readonly number[] = pinned ? [pinned] : [6, 8];
  // Open turns (18 and 21, open-turns.ts): a stage takes turns until both players stand at its goal; bounds and parser as every family's.
  const opened = openTurns(definition.simulation_version) ? openPhysicalRecording(definition, key, 6, supported) : undefined;
  const recording = opened ? opened.recording : physicalRecording(definition, key, 6, supported);
  async function checkpoint(value: unknown, previous: ChapterCheckpoint, a: ChapterRecording, b: ChapterRecording, passes: readonly ChapterRecording[] = []): Promise<ChapterCheckpoint> {
    if (opened) return openCheckpoint(value, previous, [a, ...passes, b]);
    boundedValue(value, MAX_CHECKPOINT_BYTES);
    const c = object(value); exact(c, CHECKPOINT_KEYS); catalog(c);
    const index = previous.stage_index + 1, stage = definition.stages[index - 1];
    need(c.schema_version === 6 && c.stage_index === index && stage && index <= definition.stages.length && c.completed_stage_id === stage.id && c.next_stage_id === (definition.stages[index]?.id ?? ""), "checkpoint_stage_mismatch");
    need(supported.includes(a.simulation_version) && b.simulation_version === a.simulation_version && a.role === "a" && b.role === "b" && accepted(a) && accepted(b), "checkpoint_recording_mismatch");
    if (previous.stage_index > 0) need(object(object(object(previous).proof).a).simulation_version === a.simulation_version, "checkpoint_recording_mismatch");
    need(c.previous_checkpoint_hash === previous.checkpoint_hash && c.a_recording_hash === a.recording_hash && c.b_recording_hash === b.recording_hash &&
      a.checkpoint_hash === previous.checkpoint_hash && b.checkpoint_hash === previous.checkpoint_hash && b.source_recording_hash === a.recording_hash &&
      a.stage_id === stage.id && b.stage_id === stage.id, "checkpoint_source_mismatch");
    const proof = object(c.proof); exact(proof, ["checkpoint", "a", "b"]);
    need(canonicalJson(proof.checkpoint) === canonicalJson(previous) && canonicalJson(proof.a) === canonicalJson(a) && canonicalJson(proof.b) === canonicalJson(b), "checkpoint_proof_mismatch");
    const mechanisms = object(c.mechanisms); exact(mechanisms, ["latched_bridges", "props", "levers"]);
    const completedStages = definition.stages.slice(0, index), routes = [...new Set(completedStages.flatMap(stage => stage.gates.map(gate => gate.route_id)))].sort();
    need(canonicalJson(mechanisms.latched_bridges) === canonicalJson(routes), "checkpoint_mechanism_mismatch");
    const levers = object(mechanisms.levers), leverIds = [...new Set(completedStages.flatMap(stage => stage.levers.map(lever => lever.id)))];
    exact(levers, leverIds); need(Object.values(levers).every(value => value === true), "checkpoint_mechanism_mismatch");
    const players = object(c.players); exact(players, ["p0", "p1"]);
    const surfacePosition = (value: unknown, slot?: string) => onSurface(value, routes, slot);
    for (const [slot, value] of Object.entries(players)) { exact(object(value), ["x", "z", "height", "surface_id"]); surfacePosition(value, slot); }
    const first = object(players[stage.first_player_slot]), second = object(players[stage.first_player_slot === "p0" ? "p1" : "p0"]);
    // A pushed ball reaches its cradle before the player behind it does.
    if (stage.goal_policy.kind !== "ball_home") need(atGoal(second, stage.goal, stage.first_player_slot === "p0" ? "p1" : "p0"), "checkpoint_goal_mismatch");
    if (stage.source_policy.kind === "hold_switch") {
      // Open controls (12): the pad holds for either player.
      const pad = stage.pressure_pads.find(pad => pad.id === stage.source_policy.pad_id)!;
      need(inside(first, pad) || (openControls(a.simulation_version) && inside(second, pad)), "checkpoint_source_position_mismatch");
    }
    const props = object(mechanisms.props); exact(props, definition.props.map(prop => prop.id));
    for (const definitionProp of definition.props) {
      const prop = object(props[definitionProp.id]); exact(prop, ["status", "holder_slot", "socket_id", "x", "z", "height", "surface_id"]); surfacePosition(prop);
      const fitted = stage.goal_policy.kind === "ball_home";
      // A chapter may repurpose one ball on two plates. The accepted source
      // plate is explicit; published one-plate chapters retain the same guard.
      const destination = fitted ? stage.goal : stage.ball_pads.find(pad => pad.prop_id === definitionProp.id &&
        (stage.source_policy.ball_pad_id === undefined || pad.id === stage.source_policy.ball_pad_id));
      // Only this pinned House finale leaves the claimed weight behind to ring
      // a bell. Existing free-on-pad / fitted-in-cradle chapters stay exact.
      const claimed = definition.id === "a-house-for-two" && definition.version === 1 && stage.id === "the-room-below";
      const holder = claimed ? (stage.first_player_slot === "p0" ? "p1" : "p0") : "";
      const radius = destination ? (comfortRules(a.simulation_version) ? destination.radius_cm : destination.radius_cm - definitionProp.radius_cm) : 0;
      need(destination && prop.status === (claimed ? "claimed" : fitted ? "fitted" : "free") && prop.holder_slot === holder && prop.socket_id === (fitted ? destination.id : "") && inside(prop, destination, radius), "checkpoint_prop_mismatch");
      if (comfortRules(a.simulation_version) && fitted) need(prop.x === destination.position_cm[0] && prop.z === destination.position_cm[1], "checkpoint_prop_mismatch");
    }
    return hashed(c);
  }
  /** A player or prop where it stands: inside a floor of the definition, at that floor's height, on a crossing only while it is latched. */
  function onSurface(value: unknown, routes: readonly unknown[], slot?: string): Record<string, unknown> {
    const p = object(value), x = integer(p.x, -10_000, 10_000), z = integer(p.z, -10_000, 10_000), height = integer(p.height, 0, 10_000);
    const surface = [...definition.islands, ...definition.bridges, ...definition.stairs].find(surface => surface.id === p.surface_id);
    need(surface && x >= surface.rect_cm[0] && x <= surface.rect_cm[2] && z >= surface.rect_cm[1] && z <= surface.rect_cm[3], "checkpoint_surface_mismatch");
    need(!surface.owner_slot || surface.owner_slot === slot, "checkpoint_surface_mismatch");
    if (definition.bridges.includes(surface) || definition.stairs.includes(surface)) need(routes.includes(surface.id), "checkpoint_surface_mismatch");
    const axis = surface.axis === "z" ? 1 : 0, coordinate = axis === 0 ? x : z;
    const expectedHeight = surface.from_height_cm === undefined ? surface.height_cm :
      surface.from_height_cm + Math.round((surface.to_height_cm! - surface.from_height_cm) * (coordinate - surface.rect_cm[axis]) / (surface.rect_cm[axis + 2] - surface.rect_cm[axis]));
    need(height === expectedHeight, "checkpoint_surface_mismatch"); return p;
  }
  async function hashed(c: Record<string, unknown>): Promise<ChapterCheckpoint> {
    const { checkpoint_hash, proof: ignoredProof, ...body } = c; void ignoredProof;
    need(typeof checkpoint_hash === "string" && HASH_PATTERN.test(checkpoint_hash) && await digest(canonicalJson(body)) === checkpoint_hash, "checkpoint_hash_mismatch");
    return c as ChapterCheckpoint;
  }
  /** Open turns (open-turns.ts): the stage's turns by hash and a flat checkpoint, as the journey's. Both players end at the bell, and the
   * first turn's own part is not asked again. A route latches only where it was open at the end, so the routes are the earlier ones plus
   * any of this stage's gates; levers keep their values but this stage's. The turns are stored rows, so only header fields are read.
   * The shared ball (21, openBallProblem): a ball home stage ends with its ball in the cradle and both players on the cradle's floor. */
  async function openCheckpoint(value: unknown, previous: ChapterCheckpoint, all: readonly ChapterRecording[]): Promise<ChapterCheckpoint> {
    const { open, limits } = opened!;
    boundedValue(value, limits.checkpoint_bytes, limits.checkpoint_values);
    const c = object(value); exact(c, OPEN_CHECKPOINT_KEYS); catalog(c);
    const index = previous.stage_index + 1, stage = definition.stages[index - 1];
    need(c.schema_version === OPEN_CHECKPOINT_SCHEMA && c.stage_index === index && stage && c.completed_stage_id === stage.id && c.next_stage_id === (definition.stages[index]?.id ?? ""), "checkpoint_stage_mismatch");
    need(all.every(turn => turn.simulation_version === pinned) && all[0].role === "a" && all.slice(1).every(turn => turn.role === "b") &&
      all.every((turn, i) => openAccepted(turn) && (i === 0 || turn.completed === (i === all.length - 1))), "checkpoint_recording_mismatch");
    need(c.previous_checkpoint_hash === previous.checkpoint_hash && all.every((turn, i) => turn.checkpoint_hash === previous.checkpoint_hash && turn.stage_id === stage.id &&
      (i === 0 || turn.source_recording_hash === all[i - 1].recording_hash)), "checkpoint_source_mismatch");
    const problem = openTurnsProblem(open, index - 1, stage, previous, all, c);
    need(!problem, problem);
    const mechanisms = object(c.mechanisms), prior = object(object(previous).mechanisms); exact(mechanisms, ["latched_bridges", "props", "levers"]);
    const { routes } = checkRoutesAndLevers(mechanisms, prior, definition.stages, index);
    const players = object(c.players); exact(players, ["p0", "p1"]);
    for (const [slot, player] of Object.entries(players)) { exact(object(player), ["x", "z", "height", "surface_id"]); onSurface(player, routes, slot); }
    const props = object(mechanisms.props); exact(props, definition.props.map(prop => prop.id));
    const ball = sharedBall(pinned), home = ball && stage.goal_policy.kind === "ball_home";
    need((stage.goal_policy.kind === "ring" || home) && openStageEnds(slot => home ? object(players[slot]).surface_id === stage.goal.surface_id : atGoal(object(players[slot]), stage.goal, slot), true), "checkpoint_goal_mismatch");
    need(ball || definition.props.length === 0, "checkpoint_prop_mismatch");
    if (ball) {
      const problem = openBallProblem(props, object(prior.props), definition.props, stage, value => {
        exact(object(value), ["status", "holder_slot", "socket_id", "x", "z", "height", "surface_id"]); return onSurface(value, routes);
      });
      need(!problem, problem);
    }
    return hashed(c);
  }
  return { key, recording_version: 6, simulation_version: pinned || 6, supported_simulation_versions: supported, premium: definition.premium, require_supported_simulation_on_join: true,
    stages: definition.stages, initial: () => structuredClone(initial), recording, checkpoint, accepted: opened ? openAccepted : accepted,
    ...(opened ? { limits: opened.limits, max_branches: opened.open.branches, open_turns: opened.open } : {}) };
}

export const highAndLow = adapter(highDefinition, highInitial, HIGH_AND_LOW_HASH);
export const rollingHome = adapter(rollingDefinition, rollingInitial, ROLLING_HOME_HASH);
export const houseForTwo = adapter(houseDefinition, houseInitial, HOUSE_HASH);
/** Free; pinned to rules 9 by its definition, so 0.5.x guests are refused on join. */
export const wishingWell = adapter(wellDefinition, wellInitial, WISHING_WELL_HASH);
/** Open turns (18): High and Low@1 with a lever atop the stair and one in the garden, so both players end at each bell. Unreleased. */
export const highAndLowV2 = adapter(highV2Definition, highV2Initial, HIGH_AND_LOW_V2_HASH);
/** Open turns with the shared ball (21): both players push the ball, a player holds each bridge for the other, and the last stage
 * ends with the ball in its cradle and both players home. Unreleased. */
export const rollingHomeV2 = adapter(rollingV2Definition, rollingV2Initial, ROLLING_HOME_V2_HASH);
/** Open turns with the shared ball (21): both players at each bell, a held step at the loft stairs and at the lower hall's passage. Unreleased. */
export const houseForTwoV2 = adapter(houseV2Definition, houseV2Initial, HOUSE_V2_HASH);
