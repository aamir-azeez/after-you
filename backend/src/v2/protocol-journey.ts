import { ApiError, HASH_PATTERN, canonicalJson, digest, integer, object } from "../protocol";
import { boundedValue, exact, MAX_CHECKPOINT_BYTES } from "./protocol-relay";
import { checkRoutesAndLevers, checkTurnBounds, openPhysicalRecording, physicalRecording, physicalAccepted as accepted, scaledLimits, turnLimits, type TurnLimits } from "./protocol-physical-recording";
import { openTurns, piecesRules, tideRules as tideRulesVersion, type ChapterAdapter, type ChapterCheckpoint, type ChapterRecording } from "./chapter-types";
import { OPEN_CHECKPOINT_KEYS, OPEN_CHECKPOINT_SCHEMA, openAccepted, openStageEnds, openTurnsProblem } from "./open-turns";
import { checkItemDefinition, checkItems, declaresItems, isItemTerm, itemHolds, type ItemDefinition } from "./protocol-items";
import { lightSignals, type LightStage } from "./light-pieces";
import conservatoryDefinition from "./conservatory.json";
import conservatoryInitial from "./conservatory-initial.json";
import homeDefinition from "./long-way-home.json";
import homeInitial from "./long-way-home-initial.json";
import homeV2Definition from "./long-way-home-v2.json";
import homeV2Initial from "./long-way-home-v2-initial.json";
import tideDefinition from "./turn-of-the-tide.json";
import tideInitial from "./turn-of-the-tide-initial.json";
import tideV2Definition from "./turn-of-the-tide-v2.json";
import tideV2Initial from "./turn-of-the-tide-v2-initial.json";
import homeV3Definition from "./long-way-home-v3.json";
import homeV3Initial from "./long-way-home-v3-initial.json";
import tideV3Definition from "./turn-of-the-tide-v3.json";
import tideV3Initial from "./turn-of-the-tide-v3-initial.json";
import conservatoryV2Definition from "./conservatory-v2.json";
import conservatoryV2Initial from "./conservatory-v2-initial.json";
import firstStepsV2Definition from "./first-steps-v2.json";
import firstStepsV2Initial from "./first-steps-v2-initial.json";
import theFallsDefinition from "./the-falls.json";
import theFallsInitial from "./the-falls-initial.json";
import fogMarshDefinition from "./fog-marsh.json";
import fogMarshInitial from "./fog-marsh-initial.json";
import relayIslesV3Definition from "./relay-isles-v3.json";
import relayIslesV3Initial from "./relay-isles-v3-initial.json";
import sleepingLighthouseV3Definition from "./sleeping-lighthouse-v3.json";
import sleepingLighthouseV3Initial from "./sleeping-lighthouse-v3-initial.json";
import wellV2Definition from "./the-wishing-well-v2.json";
import wellV2Initial from "./the-wishing-well-v2-initial.json";

export const CONSERVATORY_HASH = "c680ff2a6b359cc2fa501812ebe0be038ddae5d645a094e300626820de170a91";
export const LONG_WAY_HOME_HASH = "7a90a4a6cb1ab74b27c12c2ed8219d2bbfcd6fd2fe09dc377ae986748ebab064";
export const LONG_WAY_HOME_V2_HASH = "3c8cc4e1f4372f9628f9fc15d0542705f9635660b56dc8722b9d10d86a3d41de";
export const TURN_OF_THE_TIDE_HASH = "b1f2631f1d53f1af716d0df965a123b0eb40b60366bfa5a3aa7c9b23f5e66574";
export const TURN_OF_THE_TIDE_V2_HASH = "0d4e986d91faced3e3ae23ab78cd81f8b613d66560770e54929b2a9028ce3841";
export const LONG_WAY_HOME_V3_HASH = "96f76802aafb96e708ddf4e7549d329d540821a06ebda850943e0afbe5a43630";
export const TURN_OF_THE_TIDE_V3_HASH = "168ac29afc5c9e1f3d7ae4de8466c650699f347ac9fcf7db11f6c12625239058";
export const CONSERVATORY_V2_HASH = "043278f2fc6b8e555481e2dd8ecda88f70532574e2b35e2ad2408a4a1aaa9d11";
export const FIRST_STEPS_V2_HASH = "a6034e7ff5b9e947af75a005fbb199c8bc2adf0d2eac5648193ba8e51b652e03";
export const THE_FALLS_HASH = "a549dd1303893ce39eaecd26a3179fa86f9164a6d0fe2843d0638cadd408d545";
export const RELAY_ISLES_V3_HASH = "d43f1c807417322f6c0e4ca4eabf799d82ca2243c95404046012875c458a067b";
export const WISHING_WELL_V2_HASH = "5b34ff358c2b81d7c64a20fb391acf456ec0cbb3da766ecc68d01f2142882383";
export const FOG_MARSH_HASH = "52596d302dcc58a8dceed5bf4b902aba5dde1fb029e6175bd75438222fb7c46f";
export const SLEEPING_LIGHTHOUSE_V3_HASH = "56d9e744b6c98ec4b87e153144711aa337f326fcfd4a1eae2d8f9243e64724ea";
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
const CHECKPOINT_KEYS = ["schema_version", "level_id", "level_version", "definition_hash", "stage_index", "completed_stage_id", "next_stage_id", "players", "mechanisms", "previous_checkpoint_hash", "a_recording_hash", "b_recording_hash", "checkpoint_hash", "proof"];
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
  // A definition declaring rules 9 or later plays only those; older ones keep 7 and 8.
  const pinned = definition.simulation_version >= 9 ? definition.simulation_version : 0;
  const supported: readonly number[] = pinned ? [pinned] : [7, 8];
  // Tide rules (10 and 13) latch no route: a player may end a stage on a
  // stub only while one of this stage's gates for it holds on the end state.
  const tideRules = tideRulesVersion(definition.simulation_version);
  // Open turns (18 to 20, open-turns.ts): a stage takes turns until its goal holds; their bounds and parser are every family's (openPhysicalRecording).
  const open = openTurns(definition.simulation_version);
  const opened = open ? openPhysicalRecording(definition, key, 7, supported, maxBranches) : undefined;
  const openLimits = opened?.open;
  // Longer turns, when the definition declares them, carry bounds grown to fit.
  const turns = turnLimits(definition);
  const limits = opened ? opened.limits : turns ? scaledLimits(turns) : undefined;
  if (openLimits) maxBranches = openLimits.branches;
  else if (limits) checkTurnBounds(limits, maxBranches);
  const recording = opened ? opened.recording : physicalRecording(definition, key, 7, supported, undefined, turns, limits, false);
  const isAccepted = open ? openAccepted : accepted;
  async function checkpoint(value: unknown, previous: ChapterCheckpoint, a: ChapterRecording, b: ChapterRecording, passes: readonly ChapterRecording[] = []): Promise<ChapterCheckpoint> {
    boundedValue(value, limits?.checkpoint_bytes ?? MAX_CHECKPOINT_BYTES, limits?.checkpoint_values);
    const shape = openLimits ? { schema: OPEN_CHECKPOINT_SCHEMA, keys: OPEN_CHECKPOINT_KEYS } : { schema: 7, keys: CHECKPOINT_KEYS };
    const c = object(value); exact(c, shape.keys);
    need(c.level_id === key.level_id && c.level_version === key.level_version && c.definition_hash === key.definition_hash, "unsupported_chapter");
    const index = previous.stage_index + 1, stage = definition.stages[index - 1];
    need(c.schema_version === shape.schema && c.stage_index === index && stage && index <= definition.stages.length && c.completed_stage_id === stage.id && c.next_stage_id === (definition.stages[index]?.id ?? ""), "checkpoint_stage_mismatch");
    // The first turn, any passes in order, then the closing turn: each over the one before it, from this stage's start.
    // Open turns: the turns before the closing one are the room's stored rows, usually fingerprints; every check below reads header fields only.
    const all = [a, ...passes, b];
    need(supported.includes(a.simulation_version) && all.every(turn => turn.simulation_version === a.simulation_version) && a.role === "a" && all.slice(1).every(turn => turn.role === "b") &&
      all.every((turn, i) => isAccepted(turn) && (i === 0 || turn.completed === (i === all.length - 1))) && (open || passes.length === 0), "checkpoint_recording_mismatch");
    // Open turns nest no earlier stage: the room checks every turn's rules version against its own.
    if (previous.stage_index > 0 && !open) {
      const prior = object(object(previous).proof);
      need(object(prior.a).simulation_version === a.simulation_version, "checkpoint_recording_mismatch");
    }
    need(c.previous_checkpoint_hash === previous.checkpoint_hash && all.every((turn, i) => turn.checkpoint_hash === previous.checkpoint_hash && turn.stage_id === stage.id &&
      (i === 0 || turn.source_recording_hash === all[i - 1].recording_hash)), "checkpoint_source_mismatch");
    if (openLimits) {
      // Open turns: the next pip each turn, chained by hand-off, within the stage's cap; the turns by hash, no proof.
      const problem = openTurnsProblem(openLimits, index - 1, stage, previous, all, c);
      need(!problem, problem);
    } else {
      const proof = object(c.proof);
      need(c.a_recording_hash === a.recording_hash && c.b_recording_hash === b.recording_hash, "checkpoint_source_mismatch");
      exact(proof, ["checkpoint", "a", "b"]);
      need(canonicalJson(proof.checkpoint) === canonicalJson(previous) && canonicalJson(proof.a) === canonicalJson(a) && canonicalJson(proof.b) === canonicalJson(b), "checkpoint_proof_mismatch");
    }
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
    const source = object(players[stage.first_player_slot]), receiver = object(players[stage.first_player_slot === "p0" ? "p1" : "p0"]);
    // The stage's light on the end state (light-pieces.ts): a lamp's lit_when reads no signal.
    const light = lightSignals(stage, controls, when => gateHolds(when as Predicate, { controls, levers, light: {}, players, stage, open, items }));
    const predicate = (value: Predicate = {}): boolean => gateHolds(value, { controls, levers, light, players, stage, open, items });
    for (const id of stubs) need(stage.gates.some(gate => gate.route_id === id && predicate(gate.when)), "checkpoint_surface_mismatch");
    if (piecesRules(definition.simulation_version)) need(!sunkTogether(stage, players), "checkpoint_surface_mismatch");
    if (openLimits) {
      // Open turns: the stage ends only with both pips in its goal area and its objective holding (open-turns.ts openStageEnds).
      need(openStageEnds(slot => atGoal(object(players[slot]), stage.goal, slot), predicate(stage.goal_policy.when)), "checkpoint_goal_mismatch");
    } else {
      need(atGoal(receiver, stage.goal, stage.first_player_slot === "p0" ? "p1" : "p0") && predicate(stage.goal_policy.when), "checkpoint_goal_mismatch");
      const policy = stage.source_policy;
      need(policy.kind === "choice_pad" ? policy.branches!.some(branch => predicate({ pad_id: branch.pad_id })) :
        predicate(policy.when) && (!policy.endpoint || near(source, policy.endpoint)), "checkpoint_source_position_mismatch");
      if (definition.id === "conservatory" && index === 1) need(source.surface_id === "court", "checkpoint_source_position_mismatch");
    }
    // The first turn's own part (here, every gate it opened) is not asked again on open turns.
    if (definition.id === "long-way-home" && index === 1 && !openLimits) need(stage.gates.every(gate => routes.includes(gate.route_id)), "checkpoint_mechanism_mismatch");
    if (!tideRules) for (const gate of stage.gates) {
      const open = previousRoutes.includes(gate.route_id) || predicate(gate.when);
      need(!open || routes.includes(gate.route_id), "checkpoint_mechanism_mismatch");
      if (!open && !stage.entry_latch_routes.includes(gate.route_id)) need(!routes.includes(gate.route_id), "checkpoint_mechanism_mismatch");
    }
    const { checkpoint_hash, proof: ignoredProof, ...body } = c; void ignoredProof;
    need(typeof checkpoint_hash === "string" && HASH_PATTERN.test(checkpoint_hash) && await digest(canonicalJson(body)) === checkpoint_hash, "checkpoint_hash_mismatch");
    return c as ChapterCheckpoint;
  }
  return { key, recording_version: 7, simulation_version: pinned || 7, supported_simulation_versions: supported, premium: definition.premium, require_supported_simulation_on_join: true,
    stages: definition.stages, initial: () => structuredClone(initial), recording, checkpoint, accepted: isAccepted, ...(limits ? { limits } : {}), ...(maxBranches === undefined ? {} : { max_branches: maxBranches }),
    ...(openLimits ? { open_turns: openLimits } : {}) };
}
export const conservatory = journeyAdapter(conservatoryDefinition, conservatoryInitial, CONSERVATORY_HASH);
export const longWayHome = journeyAdapter(homeDefinition, homeInitial, LONG_WAY_HOME_HASH);
/** The harder finale. Pinned to rules 9 by its definition, so 0.5.x guests are refused on join. */
export const longWayHomeV2 = journeyAdapter(homeV2Definition, homeV2Initial, LONG_WAY_HOME_V2_HASH);
/** Free; pinned to rules 9 by its definition, so 0.5.x guests are refused on join.
 * Seven branches keep its widest replay archive and room snapshot under their caps. */
export const turnOfTheTide: ChapterAdapter = journeyAdapter(tideDefinition, tideInitial, TURN_OF_THE_TIDE_HASH, 7);
/** Free; pinned to tide rules (10) by its definition, so guests whose client never offered 10 are refused on join.
 * No route latches: a stub a player ends on must be open on the end state.
 * Seven branches, as @1, keep its widest replay archive and room snapshot under their caps. */
export const turnOfTheTideV2: ChapterAdapter = journeyAdapter(tideV2Definition, tideV2Initial, TURN_OF_THE_TIDE_V2_HASH, 7);
/** Open controls (12): Long Way Home@2 with every pad, lever and selector worked by either player. Unreleased. */
export const longWayHomeV3 = journeyAdapter(homeV3Definition, homeV3Initial, LONG_WAY_HOME_V3_HASH);
/** Open controls on the tide rules (13): Turn of the Tide@2 with every control worked by either player.
 * Seven branches, as @1 and @2. Unreleased. */
export const turnOfTheTideV3: ChapterAdapter = journeyAdapter(tideV3Definition, tideV3Initial, TURN_OF_THE_TIDE_V3_HASH, 7);
/** Open controls (12): Conservatory@1 with the court's two forks on a balcony only the first player reaches,
 * and the first turn ending at the court-wait spot on the court. Unreleased. */
export const conservatoryV2 = journeyAdapter(conservatoryV2Definition, conservatoryV2Initial, CONSERVATORY_V2_HASH);
/** Open turns with the new pieces (20): First Steps on the journey rules, its lift a weight lift, its seed a
 * carried item on a solid pedestal, thrown from the loft or carried down. first-steps@1 keeps its own adapter. Unreleased. */
export const firstStepsV2 = journeyAdapter(firstStepsV2Definition as Definition, firstStepsV2Initial, FIRST_STEPS_V2_HASH);
/** The new pieces with carried items (20): four stages carrying the pipsport up the falls. Unreleased. */
export const theFalls = journeyAdapter(theFallsDefinition, theFallsInitial, THE_FALLS_HASH);
/** The new pieces with carried items (20): three stages catching the pipsport in the marsh and carrying it home. Unreleased. */
export const fogMarsh = journeyAdapter(fogMarshDefinition, fogMarshInitial, FOG_MARSH_HASH);
/** Open turns with the new pieces (20): the Relay Isles on the journey rules, the seed a carried item on a solid
 * pedestal, placed in a solid nest and thrown over the garden's rope bridge. relay-isles@2 keeps its own adapter. Unreleased. */
export const relayIslesV3 = journeyAdapter(relayIslesV3Definition as Definition, relayIslesV3Initial, RELAY_ISLES_V3_HASH);
/** Open turns with the new pieces and light pieces (20): the six Lighthouse stages on the journey rules, its bridges held by
 * light (light-pieces.ts), its lens a carried item thrown to Rest Rock. Seven branches, as every open chapter. Unreleased. */
export const sleepingLighthouseV3 = journeyAdapter(sleepingLighthouseV3Definition as unknown as Definition, sleepingLighthouseV3Initial, SLEEPING_LIGHTHOUSE_V3_HASH, 7);
/** Open turns with the new pieces (20): the Wishing Well on the journey rules, shorter walks, the old crane's swinging bucket
 * over the garden plank with its brake board, and the winch handle thrown up from the well. the-wishing-well@1 keeps its
 * cooperative adapter. Unreleased. */
export const wishingWellV2 = journeyAdapter(wellV2Definition as Definition, wellV2Initial, WISHING_WELL_V2_HASH);
