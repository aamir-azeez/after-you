import { ApiError, HASH_PATTERN, canonicalJson, digest, integer, object } from "../protocol";
import { boundedValue, exact } from "./protocol-bounds";
import { checkRoutesAndLevers, openPhysicalRecording, type TurnLimits } from "./protocol-physical-recording";
import { openTurns, piecesRules, tideRules as tideRulesVersion, type ChapterAdapter, type ChapterCheckpoint, type ChapterRecording } from "./chapter-types";
import { OPEN_CHECKPOINT_KEYS, OPEN_CHECKPOINT_SCHEMA, letGoJoin, openAccepted, openStageEnds, openTurnsProblem } from "./open-turns";
import { checkItemDefinition, checkItems, declaresItems, isItemTerm, itemHolds, type ItemDefinition } from "./protocol-items";
import { lightSignals, type LightStage } from "./light-pieces";
import homeV3Definition from "./long-way-home-v3.json";
import homeV3Initial from "./long-way-home-v3-initial.json";
import homeV4Definition from "./long-way-home-v4.json";
import homeV4Initial from "./long-way-home-v4-initial.json";
import tideV3Definition from "./turn-of-the-tide-v3.json";
import tideV3Initial from "./turn-of-the-tide-v3-initial.json";
import tideV4Definition from "./turn-of-the-tide-v4.json";
import tideV4Initial from "./turn-of-the-tide-v4-initial.json";
import conservatoryV2Definition from "./conservatory-v2.json";
import conservatoryV2Initial from "./conservatory-v2-initial.json";
import conservatoryV3Definition from "./conservatory-v3.json";
import conservatoryV3Initial from "./conservatory-v3-initial.json";
import firstStepsV2Definition from "./first-steps-v2.json";
import firstStepsV2Initial from "./first-steps-v2-initial.json";
import firstStepsV3Definition from "./first-steps-v3.json";
import firstStepsV3Initial from "./first-steps-v3-initial.json";
import theFallsDefinition from "./the-falls.json";
import theFallsInitial from "./the-falls-initial.json";
import theFallsV2Definition from "./the-falls-v2.json";
import theFallsV2Initial from "./the-falls-v2-initial.json";
import fogMarshDefinition from "./fog-marsh.json";
import fogMarshInitial from "./fog-marsh-initial.json";
import fogMarshV2Definition from "./fog-marsh-v2.json";
import fogMarshV2Initial from "./fog-marsh-v2-initial.json";
import relayIslesV3Definition from "./relay-isles-v3.json";
import relayIslesV3Initial from "./relay-isles-v3-initial.json";
import relayIslesV4Definition from "./relay-isles-v4.json";
import relayIslesV4Initial from "./relay-isles-v4-initial.json";
import sleepingLighthouseV3Definition from "./sleeping-lighthouse-v3.json";
import sleepingLighthouseV3Initial from "./sleeping-lighthouse-v3-initial.json";
import sleepingLighthouseV4Definition from "./sleeping-lighthouse-v4.json";
import sleepingLighthouseV4Initial from "./sleeping-lighthouse-v4-initial.json";
import wellV2Definition from "./the-wishing-well-v2.json";
import wellV2Initial from "./the-wishing-well-v2-initial.json";
import wellV3Definition from "./the-wishing-well-v3.json";
import wellV3Initial from "./the-wishing-well-v3-initial.json";

export const LONG_WAY_HOME_V3_HASH = "93329a8c837484310f78b76c2f88b62c76c2f8faa76698c30d1a26caad26a77f";
export const TURN_OF_THE_TIDE_V3_HASH = "3cb847f8f042023ee00b736a3b7be1757cf0befdb6cdefc130aa0a92ae0d9c1e";
export const TURN_OF_THE_TIDE_V4_HASH = "0000000000000000000000000000000000000000000000000000000000000000";
export const LONG_WAY_HOME_V4_HASH = "0eeead5c30852eb7d618a617f16098d17cbdc557360646b0eb410d6984de08f4";
export const CONSERVATORY_V3_HASH = "46636c3fd7941427e9ef790d6e1be8221075217e41e536055a650ef90946f25b";
export const CONSERVATORY_V2_HASH = "7623b7eeea4e9d756b1dd2134c9aa2e6a0aa4378a90998f8394a0123ec71068a";
export const FIRST_STEPS_V2_HASH = "a6034e7ff5b9e947af75a005fbb199c8bc2adf0d2eac5648193ba8e51b652e03";
export const FIRST_STEPS_V3_HASH = "59586caf48bc1a73b304a620ddc6b76aa4b139cfd1252f6c5f531aeb95f0e41f";
export const THE_FALLS_HASH = "e8f80db8baaae01d06e57bd5f3585ad26db8db3c5cad0ca71dfa529e0635db33";
export const THE_FALLS_V2_HASH = "0000000000000000000000000000000000000000000000000000000000000000";
export const RELAY_ISLES_V3_HASH = "8b21a03f210a5dc3933446f360e854c6282f30c93dc0f58ac1beb68869861384";
export const RELAY_ISLES_V4_HASH = "f337ccc180f0532257c99adffcac6ebafb6af4ba5e9f38f6fd7adaa66e5dd659";
export const WISHING_WELL_V2_HASH = "d5663eeadef0ac4e72b3d6d8521320d24e691345240ccc4fbb3822bfe5aa35b4";
export const WISHING_WELL_V3_HASH = "0000000000000000000000000000000000000000000000000000000000000000";
export const FOG_MARSH_HASH = "bdce489f1a3fee758900c5a463f761ada89d31b7ddb567087cf61a38bb636812";
export const FOG_MARSH_V2_HASH = "0000000000000000000000000000000000000000000000000000000000000000";
export const SLEEPING_LIGHTHOUSE_V3_HASH = "438534fdccc2d5d1fafc36e91f830004a32201f12dc514859e1c764d5f7ed5e7";
export const SLEEPING_LIGHTHOUSE_V4_HASH = "de994fc1304bc7691e3f7edac3c847988929ade58bac68ee646749f5a0d16e3d";
type Surface = { id: string; rect_cm: number[]; height_cm?: number; owner_slot?: string; axis?: string; from_height_cm?: number; to_height_cm?: number };
export type Marker = { id: string; position_cm: number[]; surface_id: string; height_cm: number; radius_cm: number; owner_slot?: string; plate?: boolean; plate_cm?: number[] };
export type Predicate = { all?: Predicate[]; any?: Predicate[]; not?: Predicate; control_id?: string; value?: string; lever_id?: string; pad_id?: string; signal_id?: string; item_id?: string; carried?: boolean; spot_id?: string };
type Control = Marker & { values: string[]; initial: string; kind?: string; optics?: LightStage["controls"][number]["optics"] };
type Stage = { id: string; version: number; first_player_slot: string; turn_cap?: number; controls: Control[]; levers: Marker[]; pressure_pads: Marker[];
  gates: { route_id: string; when?: Predicate }[]; entry_latch_routes: string[]; goal: Marker; goal_policy: { kind?: string; when?: Predicate };
  /** Rules 20 (chapter-types.ts PIECES_RULES): stones that hold one pip; platform stops are plain gated crossings. */
  sinking?: string[];
  /** Light pieces (light-pieces.ts): the stage's light and the lamps lit only while a when holds. */
  optical_field?: LightStage["optical_field"]; lit_when?: Record<string, Predicate>;
  source_policy: { kind: string; when?: Predicate; endpoint?: Marker; branches?: { pad_id: string }[] } };
type Definition = { id: string; version: number; simulation_version: number; premium: boolean; islands: Surface[]; bridges: Surface[]; stairs: Surface[]; stages: Stage[]; turn_limits?: TurnLimits };
function need(value: unknown, code: string): asserts value { if (!value) throw new ApiError(422, code); }
function near(player: Record<string, unknown>, marker: Marker): boolean {
  return player.surface_id === marker.surface_id && player.height === marker.height_cm &&
    (Number(player.x) - marker.position_cm[0]) ** 2 + (Number(player.z) - marker.position_cm[1]) ** 2 <= marker.radius_cm ** 2;
}

/** A pip at the stage goal: inside its radius, or on its own half (p0 west, p1 east) of the goal's squircle plate
 * (|x/a|^4 + |z/b|^4 <= 1, whole centimetres, a and b in plate_cm) when the goal counts one (the client's core/goal_plate.gd). */
function atGoal(player: Record<string, unknown>, goal: Marker, slot: string): boolean {
  if (!goal.plate) return near(player, goal);
  const dx = Number(player.x) - goal.position_cm[0], dz = Number(player.z) - goal.position_cm[1];
  if (slot === "p0" ? dx > 0 : dx < 0) return false;
  const a4 = BigInt(goal.plate_cm![0]) ** 4n, b4 = BigInt(goal.plate_cm![1]) ** 4n;
  return player.surface_id === goal.surface_id && player.height === goal.height_cm && BigInt(dx) ** 4n * b4 + BigInt(dz) ** 4n * a4 <= a4 * b4;
}

/** A gate tree on an end state, as the client's Seven.predicate: all, any, not (rules 20),
 * a selector's value, a lever on, a beam signal lit, a pad held (by either pip on open controls). */
export function gateHolds(value: Predicate, state: { controls: Record<string, unknown>; levers: Record<string, unknown>; light: Record<string, boolean>;
  players: Record<string, unknown>; stage: Pick<Stage, "pressure_pads">; open: boolean; items?: Parameters<typeof itemHolds>[1] }): boolean {
  const { controls, levers, light, players, stage, open } = state, holds = (child: Predicate): boolean => gateHolds(child, state);
  if (value.all) return value.all.every(holds);
  if (value.any) return value.any.some(holds);
  if (value.not) return !holds(value.not);
  if (value.control_id) return controls[value.control_id] === value.value;
  if (value.lever_id) return levers[value.lever_id] === true;
  if (value.signal_id) return light[value.signal_id] === true;
  if (value.pad_id) { const pad = stage.pressure_pads.find(pad => pad.id === value.pad_id); return !!pad && (open ? near(object(players.p0), pad) || near(object(players.p1), pad) : near(object(players[pad.owner_slot!]), pad)); }
  if (isItemTerm(value)) return itemHolds(value, state.items ?? {});
  return true;
}

/** Rules 20: both pips on one sinking stone, which sinks it, so no stage ends that way. */
export function sunkTogether(stage: Pick<Stage, "sinking">, players: Record<string, unknown>): boolean {
  const p0 = object(players.p0).surface_id, p1 = object(players.p1).surface_id;
  return p0 === p1 && (stage.sinking ?? []).includes(String(p0));
}

/** Builds a journey chapter from its definition (every chapter below; test/open-turns-long.test.ts builds a five stage open turns chapter with it, and test/carried-items.test.ts its witnesses). */
export function journeyAdapter(definition: Definition, initial: ChapterCheckpoint, definitionHash: string, maxBranches?: number): ChapterAdapter {
  const key = Object.freeze({ level_id: definition.id, level_version: definition.version, definition_hash: definitionHash });
  // Rules 20's carried items (protocol-items.ts): only a definition that lists them keeps mechanisms.items.
  checkItemDefinition(definition as unknown as ItemDefinition);
  const withItems = declaresItems(definition);
  // Every journey chapter plays open turns (18 to 20, open-turns.ts): a stage takes turns until its goal holds; their bounds and parser are every family's (openPhysicalRecording).
  const pinned = definition.simulation_version, supported: readonly number[] = [pinned];
  if (!openTurns(pinned)) throw new Error("journey chapters play open turns");
  // Tide rules (13 and 19) latch no route: a player may end a stage on a stub only while one of this stage's gates for it holds on the end state.
  const tideRules = tideRulesVersion(pinned);
  const opened = openPhysicalRecording(definition, key, 7, supported, maxBranches), openLimits = opened.open, limits = opened.limits;
  maxBranches = openLimits.branches;
  async function checkpoint(value: unknown, previous: ChapterCheckpoint, a: ChapterRecording, b: ChapterRecording, passes: readonly ChapterRecording[] = []): Promise<ChapterCheckpoint> {
    boundedValue(value, limits.checkpoint_bytes, limits.checkpoint_values);
    const c = object(value); exact(c, OPEN_CHECKPOINT_KEYS);
    need(c.level_id === key.level_id && c.level_version === key.level_version && c.definition_hash === key.definition_hash, "unsupported_chapter");
    const index = previous.stage_index + 1, stage = definition.stages[index - 1];
    need(c.schema_version === OPEN_CHECKPOINT_SCHEMA && c.stage_index === index && stage && index <= definition.stages.length && c.completed_stage_id === stage.id && c.next_stage_id === (definition.stages[index]?.id ?? ""), "checkpoint_stage_mismatch");
    // The first turn, any passes in order, then the closing turn: each over the one before it, from this stage's start.
    // Open turns: the turns before the closing one are the room's stored rows, usually fingerprints; every check below reads header fields only.
    const all = [a, ...passes, b];
    // The room checks every turn's rules version against its own.
    need(supported.includes(a.simulation_version) && all.every(turn => turn.simulation_version === a.simulation_version) && a.role === "a" && all.slice(1).every(turn => turn.role === "b") &&
      all.every((turn, i) => openAccepted(turn) && (i === 0 || turn.completed === (i === all.length - 1))), "checkpoint_recording_mismatch");
    need(c.previous_checkpoint_hash === previous.checkpoint_hash && all.every((turn, i) => turn.checkpoint_hash === previous.checkpoint_hash && turn.stage_id === stage.id &&
      (i === 0 || turn.source_recording_hash === all[i - 1].recording_hash)), "checkpoint_source_mismatch");
    // The next pip each turn, chained by hand-off, within the stage's cap; the turns by hash, no proof.
    const problem = openTurnsProblem(openLimits, index - 1, stage, previous, all, c);
    need(!problem, problem);
    const mechanisms = object(c.mechanisms), prior = object(object(previous).mechanisms);
    exact(mechanisms, ["latched_bridges", "props", "levers", "controls", ...(withItems ? ["items"] : [])]); exact(object(mechanisms.props), []);
    const items = withItems ? checkItems(mechanisms.items, definition as unknown as ItemDefinition) : {};
    // Controls by id: a control repeated in both stages (the same entry) is
    // listed once, may change while its stage plays, and is held otherwise.
    const controls = object(mechanisms.controls), priorControls = object(prior.controls);
    const ids = [...new Set(definition.stages.flatMap(s => s.controls.map(control => control.id)))];
    exact(controls, ids);
    for (const id of ids) {
      need(typeof controls[id] === "string", "checkpoint_control_mismatch");
      const value = controls[id] as string, current = stage.controls.find(control => control.id === id);
      if (current) need(current.values.includes(value), "checkpoint_control_mismatch");
      else need(controls[id] === priorControls[id] && definition.stages.some(s => s.controls.some(control => control.id === id && control.values.includes(value))), "checkpoint_control_mismatch");
    }
    const { routes, previousRoutes, levers } = checkRoutesAndLevers(mechanisms, prior, definition.stages, index);
    if (tideRules) need(routes.length === 0, "checkpoint_mechanism_mismatch");
    const players = object(c.players), stubs: string[] = []; exact(players, ["p0", "p1"]);
    for (const [slot, value] of Object.entries(players)) {
      const p = object(value); exact(p, ["x", "z", "height", "surface_id"]);
      const x = integer(p.x, -10_000, 10_000), z = integer(p.z, -10_000, 10_000), height = integer(p.height, 0, 10_000);
      const surface = [...definition.islands, ...definition.bridges, ...definition.stairs].find(surface => surface.id === p.surface_id);
      need(surface && x >= surface.rect_cm[0] && x <= surface.rect_cm[2] && z >= surface.rect_cm[1] && z <= surface.rect_cm[3] && (!surface.owner_slot || surface.owner_slot === slot), "checkpoint_surface_mismatch");
      if (!definition.islands.includes(surface)) { if (tideRules) stubs.push(surface.id); else need(routes.includes(surface.id), "checkpoint_surface_mismatch"); }
      const axis = surface.axis === "z" ? 1 : 0, coordinate = axis === 0 ? x : z;
      const expectedHeight = surface.from_height_cm === undefined ? surface.height_cm : Math.round(surface.from_height_cm +
        (surface.to_height_cm! - surface.from_height_cm) * (coordinate - surface.rect_cm[axis]) / (surface.rect_cm[axis + 2] - surface.rect_cm[axis]));
      need(height === expectedHeight, "checkpoint_surface_mismatch");
    }
    // The stage's light on the end state (light-pieces.ts): a lamp's lit_when reads no signal.
    const light = lightSignals(stage, controls, when => gateHolds(when as Predicate, { controls, levers, light: {}, players, stage, open: true, items }));
    const predicate = (value: Predicate = {}): boolean => gateHolds(value, { controls, levers, light, players, stage, open: true, items });
    for (const id of stubs) need(stage.gates.some(gate => gate.route_id === id && predicate(gate.when)), "checkpoint_surface_mismatch");
    if (piecesRules(definition.simulation_version)) need(!sunkTogether(stage, players), "checkpoint_surface_mismatch");
    // The stage ends only with both pips in its goal area and its objective holding (open-turns.ts openStageEnds).
    need(openStageEnds(slot => atGoal(object(players[slot]), stage.goal, slot), predicate(stage.goal_policy.when)), "checkpoint_goal_mismatch");
    if (!tideRules) for (const gate of stage.gates) {
      const open = previousRoutes.includes(gate.route_id) || predicate(gate.when);
      need(!open || routes.includes(gate.route_id), "checkpoint_mechanism_mismatch");
      if (!open && !stage.entry_latch_routes.includes(gate.route_id)) need(!routes.includes(gate.route_id), "checkpoint_mechanism_mismatch");
    }
    const { checkpoint_hash, proof: ignoredProof, ...body } = c; void ignoredProof;
    need(typeof checkpoint_hash === "string" && HASH_PATTERN.test(checkpoint_hash) && await digest(canonicalJson(body)) === checkpoint_hash, "checkpoint_hash_mismatch");
    return c as ChapterCheckpoint;
  }
  return { key, recording_version: 7, simulation_version: pinned, supported_simulation_versions: supported, premium: definition.premium, require_supported_simulation_on_join: true, ...letGoJoin(definition),
    stages: definition.stages, initial: () => structuredClone(initial), recording: opened.recording, checkpoint, accepted: openAccepted, limits, max_branches: maxBranches, open_turns: openLimits };
}
/** Open turns (18): every pad, lever and selector worked by either player. */
export const longWayHomeV3 = journeyAdapter(homeV3Definition, homeV3Initial, LONG_WAY_HOME_V3_HASH);
/** Long Way Home@3 with crossings that let go: each open only while its control holds it, whoever has walked it. */
export const longWayHomeV4 = journeyAdapter(homeV4Definition, homeV4Initial, LONG_WAY_HOME_V4_HASH);
/** Open turns on the tide rules (19): every control worked by either player. Seven branches. */
export const turnOfTheTideV3: ChapterAdapter = journeyAdapter(tideV3Definition, tideV3Initial, TURN_OF_THE_TIDE_V3_HASH, 7);
/** Turn of the Tide@3 with pips that bonk into each other. */
export const turnOfTheTideV4: ChapterAdapter = journeyAdapter(tideV4Definition, tideV4Initial, TURN_OF_THE_TIDE_V4_HASH, 7);
/** Open turns (18): the court's two forks on a balcony only the first player reaches, and the first turn ending at the court-wait spot on the court. */
export const conservatoryV2 = journeyAdapter(conservatoryV2Definition, conservatoryV2Initial, CONSERVATORY_V2_HASH);
/** Conservatory@2 with crossings that let go, and a hatch that also waits for the high light. */
export const conservatoryV3 = journeyAdapter(conservatoryV3Definition, conservatoryV3Initial, CONSERVATORY_V3_HASH);
/** Open turns with the new pieces (20): First Steps on the journey rules, its lift a weight lift, its seed a
 * carried item on a solid pedestal, thrown from the loft or carried down. */
export const firstStepsV2 = journeyAdapter(firstStepsV2Definition as Definition, firstStepsV2Initial, FIRST_STEPS_V2_HASH);
/** First Steps@2 with pips that bonk into each other. */
export const firstStepsV3 = journeyAdapter(firstStepsV3Definition as Definition, firstStepsV3Initial, FIRST_STEPS_V3_HASH);
/** The new pieces with carried items (20): four stages carrying the pipsport up the falls. Unreleased. */
export const theFalls = journeyAdapter(theFallsDefinition, theFallsInitial, THE_FALLS_HASH);
/** The Falls@1 with pips that bonk into each other. */
export const theFallsV2 = journeyAdapter(theFallsV2Definition, theFallsV2Initial, THE_FALLS_V2_HASH);
/** The new pieces with carried items (20): three stages catching the pipsport in the marsh and carrying it home. Unreleased. */
export const fogMarsh = journeyAdapter(fogMarshDefinition, fogMarshInitial, FOG_MARSH_HASH);
/** Fog Marsh@1 with pips that bonk into each other. */
export const fogMarshV2 = journeyAdapter(fogMarshV2Definition, fogMarshV2Initial, FOG_MARSH_V2_HASH);
/** Open turns with the new pieces (20): the Relay Isles on the journey rules, the seed a carried item on a solid
 * pedestal, placed in a solid nest and thrown over the garden's rope bridge. */
export const relayIslesV3 = journeyAdapter(relayIslesV3Definition as Definition, relayIslesV3Initial, RELAY_ISLES_V3_HASH);
/** Relay Isles@3 with pips that bonk into each other. */
export const relayIslesV4 = journeyAdapter(relayIslesV4Definition as Definition, relayIslesV4Initial, RELAY_ISLES_V4_HASH);
/** Open turns with the new pieces and light pieces (20): the six Lighthouse stages on the journey rules, its bridges held by
 * light (light-pieces.ts), its lens a carried item thrown to Rest Rock. Seven branches, as every open chapter. */
export const sleepingLighthouseV3 = journeyAdapter(sleepingLighthouseV3Definition as unknown as Definition, sleepingLighthouseV3Initial, SLEEPING_LIGHTHOUSE_V3_HASH, 7);
/** The Sleeping Lighthouse@3 with pips that bonk into each other. */
export const sleepingLighthouseV4 = journeyAdapter(sleepingLighthouseV4Definition as unknown as Definition, sleepingLighthouseV4Initial, SLEEPING_LIGHTHOUSE_V4_HASH, 7);
/** Open turns with the new pieces (20): the Wishing Well on the journey rules, shorter walks, the old crane's swinging bucket
 * over the garden plank with its brake board, and the winch handle thrown up from the well. */
export const wishingWellV2 = journeyAdapter(wellV2Definition as Definition, wellV2Initial, WISHING_WELL_V2_HASH);
/** The Wishing Well@2 with pips that bonk into each other. */
export const wishingWellV3 = journeyAdapter(wellV3Definition as Definition, wellV3Initial, WISHING_WELL_V3_HASH);
