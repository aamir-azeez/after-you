import { checkRoutesAndLevers, openPhysicalRecording } from "./protocol-physical-recording";
import { ApiError, HASH_PATTERN, canonicalJson, digest, integer, object } from "../protocol";
import { boundedValue, exact } from "./protocol-bounds";
import { openTurns, sharedBall, type ChapterAdapter, type ChapterCheckpoint, type ChapterRecording } from "./chapter-types";
import { OPEN_CHECKPOINT_KEYS, OPEN_CHECKPOINT_SCHEMA, letGoJoin, openAccepted, openBallProblem, openStageEnds, openTurnsProblem } from "./open-turns";
import highV2Definition from "./high-and-low-v2.json";
import highV2Initial from "./high-and-low-v2-initial.json";
import highV3Definition from "./high-and-low-v3.json";
import highV3Initial from "./high-and-low-v3-initial.json";
import rollingV2Definition from "./rolling-home-v2.json";
import rollingV2Initial from "./rolling-home-v2-initial.json";
import rollingV3Definition from "./rolling-home-v3.json";
import rollingV3Initial from "./rolling-home-v3-initial.json";
import houseV2Definition from "./a-house-for-two-v2.json";
import houseV2Initial from "./a-house-for-two-v2-initial.json";
import houseV3Definition from "./a-house-for-two-v3.json";
import houseV3Initial from "./a-house-for-two-v3-initial.json";

export const HIGH_AND_LOW_V2_HASH = "23556bb3296a418814812b62ecac76abed79c692906bd5b3442ad840d3e475e0";
export const HIGH_AND_LOW_V3_HASH = "ebc8ae61f3aa4589cfd8713b9f0e26467cc0126e1bfed8590bffef722b9c185c";
export const ROLLING_HOME_V2_HASH = "8ae035f2980bdb13ebcce60d3f173c2995547d477fac9e3b93c67ef6ab5b2220";
export const ROLLING_HOME_V3_HASH = "0000000000000000000000000000000000000000000000000000000000000000";
export const HOUSE_V2_HASH = "ffc80fe74a8867236f27997278d4ba1c49f480981fbc9b3e3526a43fc0303f1d";
export const HOUSE_V3_HASH = "0000000000000000000000000000000000000000000000000000000000000000";

type Surface = { id: string; rect_cm: number[]; height_cm?: number; owner_slot?: string; axis?: string; from_height_cm?: number; to_height_cm?: number };
type Marker = { id: string; position_cm: number[]; surface_id: string; radius_cm: number; owner_slot?: string; prop_id?: string; plate?: boolean; plate_cm?: number[] };
type Definition = {
  id: string; version: number; simulation_version: number; premium: boolean; turn_limits?: unknown; islands: Surface[]; bridges: Surface[]; stairs: Surface[];
  props: (Marker & { kind: string })[];
  stages: { id: string; version: number; first_player_slot: string; turn_cap?: number; gates: { route_id: string }[]; levers: Marker[]; ball_pads: Marker[]; pressure_pads: Marker[];
    goal: Marker; goal_policy: { kind: string; prop_id?: string; socket_id?: string };
    source_policy: { kind: string; pad_id?: string; ball_pad_id?: string; prop_id?: string }; handoff?: Marker; bell?: Marker }[];
};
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
  // Every cooperative chapter plays open turns (18 and 21, open-turns.ts): a stage takes turns until both players stand at its goal.
  const pinned = definition.simulation_version, supported: readonly number[] = [pinned];
  if (!openTurns(pinned)) throw new Error("cooperative chapters play open turns");
  const opened = openPhysicalRecording(definition, key, 6, supported), { open, limits } = opened;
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
  async function checkpoint(value: unknown, previous: ChapterCheckpoint, a: ChapterRecording, b: ChapterRecording, passes: readonly ChapterRecording[] = []): Promise<ChapterCheckpoint> {
    const all = [a, ...passes, b];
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
    need((stage.goal_policy.kind === "ring" || home) && openStageEnds(slot => home ? (stage.bell ? atGoal(object(players[slot]), stage.bell, slot) : object(players[slot]).surface_id === stage.goal.surface_id) : atGoal(object(players[slot]), stage.goal, slot), true), "checkpoint_goal_mismatch");
    need(ball || definition.props.length === 0, "checkpoint_prop_mismatch");
    if (ball) {
      const problem = openBallProblem(props, object(prior.props), definition.props, stage, value => {
        exact(object(value), ["status", "holder_slot", "socket_id", "x", "z", "height", "surface_id"]); return onSurface(value, routes);
      });
      need(!problem, problem);
    }
    return hashed(c);
  }
  return { key, recording_version: 6, simulation_version: pinned, supported_simulation_versions: supported, premium: definition.premium, require_supported_simulation_on_join: true, ...letGoJoin(definition),
    stages: definition.stages, initial: () => structuredClone(initial), recording: opened.recording, checkpoint, accepted: openAccepted,
    limits, max_branches: open.branches, open_turns: open };
}

/** Open turns (18): the first High and Low with a lever atop the stair and one in the garden, so both players end at each bell. */
export const highAndLowV2 = adapter(highV2Definition, highV2Initial, HIGH_AND_LOW_V2_HASH);
/** High and Low@2 with crossings that let go: each open only while its control holds it, whoever has walked it. */
export const highAndLowV3 = adapter(highV3Definition, highV3Initial, HIGH_AND_LOW_V3_HASH);
/** Open turns with the shared ball (21): both players push the ball, a player holds each bridge for the other, and the last stage
 * ends with the ball in its cradle and both players home. */
export const rollingHomeV2 = adapter(rollingV2Definition, rollingV2Initial, ROLLING_HOME_V2_HASH);
/** Rolling Home@2 with pips that bonk into each other. */
export const rollingHomeV3 = adapter(rollingV3Definition, rollingV3Initial, ROLLING_HOME_V3_HASH);
/** Open turns with the shared ball (21): both players at each bell, a held step at the loft stairs and at the lower hall's passage. */
export const houseForTwoV2 = adapter(houseV2Definition, houseV2Initial, HOUSE_V2_HASH);
/** A House for Two@2 with pips that bonk into each other. */
export const houseForTwoV3 = adapter(houseV3Definition, houseV3Initial, HOUSE_V3_HASH);
