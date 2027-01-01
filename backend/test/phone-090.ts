import { canonicalJson, digest } from "../src/protocol";

/**
 * The rules a 0.9.0 phone (v0.9.0 game/services/relay_room_coordinator.gd _valid_snapshot and _valid_open_view) holds an open
 * turns room in play to before it opens it. 0.9.0 is out in the stores, so these stay as they are, whatever the app does now.
 * What the phone plays again on its engine is not here; every turn it plays is hashed.
 */
type Rec = Record<string, any>;
const ROOM_KEYS = ["schema_version", "room_id", "revision", "branch", "stage_index", "level_id", "level_version", "definition_hash", "host_id", "guest_id", "checkpoint", "a_turn_id",
  "completed_pair_ids", "invite_expires_at", "created_at", "updated_at", "api_version", "active_role", "first_player_id", "active_player_id", "player_slot", "stage_id", "recording_a", "validation"];
const OPEN_KEYS = ["turn", "cap", "must_finish", "pass_bytes", "turn_hashes", "newest", "closing"];
const MAX_CAP = 20, MAX_BYTES = 8_388_608;
const range = (value: unknown, low: number, high: number) => Number.isInteger(value) && Number(value) >= low && Number(value) <= high;
const hash = (value: unknown) => typeof value === "string" && /^[a-f0-9]{64}$/.test(value);
const keys = (value: Rec, known: string[], maybe: string[]) => known.every(key => key in value) && Object.keys(value).every(key => known.includes(key) || maybe.includes(key));
const inputs = (turn: Rec) => "packed" in turn || "actions" in turn;
const full = (turn: unknown) => turn !== null && typeof turn === "object" && inputs(turn) && hash((turn as Rec).recording_hash);
const own = async ({ recording_hash, ...body }: Rec) => recording_hash === await digest(canonicalJson(body));

/** Every rule `view`, as `player` reads it, breaks; `copies` are the stage's turns that phone holds, by hash. */
export async function refusedBy090(view: Rec, player: string, copies: Rec[], turnCap: number): Promise<string[]> {
  const open: Rec = view.open_turns ?? {}, hashes: string[] = open.turn_hashes ?? [], turn = hashes.length + 1, host = view.host_id === player;
  const first = (view.checkpoint.next_first_slot ?? "p0") === "p0" ? view.host_id : view.guest_id, second = first === view.host_id ? view.guest_id : view.host_id;
  const chain = hashes.map((name, index) => index === hashes.length - 1 ? open.newest : copies.find(copy => copy.recording_hash === name));
  const rules: Record<string, boolean> = {
    room_keys: keys(view, ROOM_KEYS, ["invite_code", "simulation_version", "open_turns"]) && ("invite_code" in view) === host,
    versions: view.api_version === 2 && view.schema_version === 2 && view.validation === "structural_client_replay_required" && (!("simulation_version" in view) || range(view.simulation_version, 1, 21)),
    numbers: range(view.revision, 0, Number.MAX_SAFE_INTEGER) && range(view.branch, 0, 31) && view.checkpoint.stage_index === view.stage_index,
    pairs: view.completed_pair_ids.length === view.stage_index && view.completed_pair_ids.every((id: string, at: number) => new RegExp(`^p[0-9]{1,2}-${at}$`).test(id) && Number(id.slice(1).split("-")[0]) <= view.branch),
    open_keys: keys(open, OPEN_KEYS, ["wanted"]),
    open_numbers: range(open.turn, 0, MAX_CAP) && range(open.cap, 0, MAX_CAP) && typeof open.must_finish === "boolean" && range(open.pass_bytes, 0, MAX_BYTES) && hashes.length <= MAX_CAP && hashes.every(hash),
    full_turns: [open.newest, open.closing].every(value => value === null || full(value)),
    turn: open.turn === turn && open.cap === turnCap && turn <= turnCap,
    slots: view.player_slot === (host ? "p0" : "p1") && view.first_player_id === first && view.active_player_id === (turn % 2 === 1 ? first : second) && view.active_role === (turn === 1 ? "a" : "b"),
    first_turn: turn === 1 ? view.recording_a === null && view.a_turn_id === null && open.newest === null
      : !inputs(view.recording_a) && view.recording_a.recording_hash === hashes[0] && view.a_turn_id === `t${view.branch}-${view.stage_index}-a` && open.newest?.recording_hash === hashes.at(-1),
    copies_held: chain.every(full),
  };
  rules.played_over = rules.copies_held && chain.every((value, at) => at === 0 ? value!.role === "a" : value!.role === "b" && value!.source_recording_hash === hashes[at - 1]);
  rules.hashes = rules.copies_held && (await Promise.all(chain.map(value => own(value!)))).every(Boolean);
  return Object.keys(rules).filter(name => !rules[name]);
}
