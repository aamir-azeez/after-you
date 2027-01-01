class_name RelayRoomCoordinator
extends RefCounted
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Reaper = preload("res://services/worker_reaper.gd")
## Bundled RoomV2 chapters, each with its own stage count; it never reads the solo journey or stores credentials.
## Inject synchronous identity()->{ready,player_id,epoch}, load(scope)->
## {ok,found,value?,error?}, save(scope,value)->{ok,error?}; save must be atomic.
## Async transport(request)->RoomsApi-shaped response. Request has method/path/
## body/owner_player_id/identity_epoch. Its adapter must check that owner+epoch
## before dispatch and capture that identity's headers, never use another owner.
## The caller must invalidate_identity() before recovery/deletion/account change.

const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Keepsakes = preload("res://services/home_keepsakes.gd")
const RoomStages = preload("res://services/room_stages.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const Frozen = preload("res://services/frozen_simulation.gd")
const Typed = preload("res://services/typed_values.gd")
const StageFloors = preload("res://core/stage_floors.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const RecordingCodec = preload("res://core/v2/recording_codec.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const EndReactionStore = preload("res://services/end_reaction_store.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const RunReactionStore = preload("res://services/run_reaction_store.gd")
const RunReactionTrack = preload("res://services/run_reaction_track.gd")
const ReactionCatalog = preload("res://services/reaction_catalog.gd")
const FacePacks = preload("res://services/face_packs.gd")
## The server's answers to a turn carrying a pack face it will not take: the
## pack is not owned (backend src/v2/face-packs.ts), or a server from before
## the pack faces does not know the face. Either way it kept nothing, so the
## turn goes again without its pack faces (_resend_without_pack_faces).
const FACE_PACK_REFUSALS := {403: ["face_pack_not_owned"], 400: ["invalid_end_reaction", "invalid_run_reactions"]}
const HardRoomClient = preload("res://services/hard_room_client.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const KnownCheckpoints = preload("res://core/physical/known_checkpoints.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Personality = preload("res://services/personality.gd")
const PERSONALITY_KEY := "partner_personality"
## Open turns fingerprints (WIRE.md section 4): an open turns room's view. Earlier
## turns of the stage are hashes, the newest and a closing turn come in full, and
## this phone plays and checks over its own copies (services/open_turn_store.gd).
const OPEN_VIEW_KEYS := ["turn", "cap", "must_finish", "pass_bytes", "turn_hashes", "newest", "closing"]
## In _missing_turns: the room's earlier stages are not proved here and their pair rows are wanted.
const EARLIER_STAGES := "earlier-stages"
## Whole-journal bytes, the same as RelayOnlineStore.VALUE_BYTES.
const MAX_BYTES := 8388608
## Journal values under comfort rules (8 and up), Turn of the Tide's long turns included.
const COMFORT_JOURNAL_NODES := 720000
## Journal values for any other chapter, per two of its stages: a journal holds
## up to seven copies of the chapter's proof chain, and a chain grows by one
## nested pair per stage. Two-stage chapters keep exactly the old 140k.
const JOURNAL_NODES_PER_TWO_STAGES := 140000
## One fetched or remembered pair is a single server pairs row (MAX_ROW_BYTES,
## 1.5 MiB). The widest Turn of the Tide pair is about 823 KB and 87.5k values.
const MAX_PAIR_BYTES := 2097152
const MAX_PAIR_NODES := 220000
const MAX_HELD := 4
const STATE_KEYS := ["schema_version", "api_version", "owner_player_id", "room_id", "snapshot", "draft", "held_drafts", "pending", "last_receipt", "auth_required"]
## Beside them once the room played every ability (_note_packed), so a restart still knows before the first read.
const ABILITY_SET_KEY := "ability_set"
const SNAPSHOT_KEYS := ["schema_version", "room_id", "revision", "branch", "stage_index", "level_id", "level_version", "definition_hash", "host_id", "guest_id", "checkpoint", "a_turn_id", "completed_pair_ids", "invite_expires_at", "created_at", "updated_at", "api_version", "active_role", "first_player_id", "active_player_id", "player_slot", "stage_id", "recording_a", "validation"]
const RECEIPT_KEYS := ["schema_version", "room_id", "idempotency_key", "request_hash", "operation", "accepted_revision", "branch", "stage_index", "stage_id", "turn_id", "recording_hash", "pair_id", "checkpoint_hash"]

var last_error := ""
var last_code := ""
var read_only := false
var supported_simulation_versions: Dictionary = {}
var accepted_pair_cache: Callable
## (partner_id: String, name: Variant, room_id: String) -> void: the room partner's display name
## that came beside an accepted read or turn reply (null when they have none).
var partner_name_sink: Callable
## (room_id: String, recording_hash: String, pollen: Variant) -> void: an accepted turn's Pollen
## credit that came beside its reply (null when none came, as after a reconcile).
var pollen_sink: Callable
## (room_id: String) -> void: this player saw the room's chapter finished (a read of a finished room).
var pollen_finished_sink: Callable
## (room_id: String, pollen: Dictionary, closing: String) -> void: a room read's stage receipts while the
## server pays per stage (backend wallet.ts stageReceipts), with the hash of the turn that closed the latest
## stage ("" when the checkpoint names none), so a stage's line reaches the member who did not close it.
var pollen_stages_sink: Callable
## (partner_id: String, look: Variant) -> void: the room partner's look that came beside an
## accepted read or turn reply (rooms_api.gd keeps turns' own looks itself).
var partner_look_sink: Callable
## How the room partner's pip talks, as the last read or turn reply said (rooms_api.gd "partner_personality"); null while the
## server hasn't (services/personality.gd of_friend). Kept with the saved room, since a poll of an unchanged room says nothing.
var partner_personality: Variant = null
## (room_id: String, revision: int, branch: int, redo: Variant) -> void: the redo state a poll
## carried beside the room it held or read (X-AfterYou-Poll-Redo), unchecked.
var redo_sink: Callable
## (recording_hash: String) -> void: this player's own turn was accepted, to keep the look it was played in.
var own_turn_look_sink: Callable
var restore_replay_transfer: Callable
var recover_replay_operation: Callable
var _replay_recovering := false
var _transport: Callable
var _load: Callable
var _save: Callable
var _identity: Callable
var _keys: Callable
var _chapter_key := ""
var _level: Dictionary = {}
var _simulation: Script
var _state: Dictionary = {}
var _owner := ""
var _epoch := -1
var _room := ""
## The room said `packed_recordings` beside a reply (backend src/v2/packed-rooms.ts):
## both members read packed turns, so this phone records its turns packed. A
## room never stops being packed; another room starts unknown.
var _packed_room := false
## Whether both members read quick chat (the room said `chat_room`, services/rooms_api.gd).
var _chat_room := false
## The set of abilities both members' apps play (the room said `ability_set`, services/rooms_api.gd).
var _ability_set := AbilityCatalog.FIRST_SET
var _scope := ""
var _generation := 0
var _serial := 0
var _busy := 0
## The request id of the last read that only notes what rides beside the room (the chat check). It never replaces
## _state, so the turn being played is still saved while it is out.
var _noting := 0
var _live_simulation: WeakRef
var _live_context: Dictionary = {}
var _draft_replay_verified := true
var _remote_hold := false
var _gone := false
var _last_refresh_result: Dictionary = {}
var _background_save: Callable
var _draft_writer: Thread
var _draft_write_task: RefCounted
var _draft_write_next: Dictionary = {}
var _draft_write_generation := -1
## Turn replay checks already made, by their exact inputs: {key: {checked,
## derived}} (see _checked_turn). Replaying a long turn took a second or more
## on this thread, and a review, its Save, the request Save writes and the room
## the reply returns each checked the same turn again. Only valid checks are kept.
var _proven_turns: Dictionary = {}
const PROVEN_TURNS := 8
## The snapshot verify_room_snapshot last proved and what that proof read
## (_verify_context), so accepting the same snapshot next checks it once:
## opening a room verifies its answer, then accepts it (services/relay_online_session.gd).
var _verified: Dictionary = {}
## How long the last turn check took here, per replayed tick, so a screen can
## tell ahead whether a check is worth a wait card (as RelayJourney does).
var _last_check_usec := 0
var _last_check_ticks := 0
const CHECK_USEC_PER_TICK := 1000
## Open turns fingerprints: this room's turn copies, and what its last view
## needs that this phone lacks: turns by hash, and (a phone that lost its
## copies) the room's earlier flat checkpoints, read once from its pair rows.
var turn_store_root := OpenTurnStore.ROOT
var _turns: RefCounted
var _missing_turns: Array = []
## The last room, draft or recording checked here failed only because a turn in
## it was made before its level changed (two_pair_proof.gd "outdated").
var _before_update := false
## What the player is told once for each room an unfinished turn was dropped
## from, by room id (take_note). Kept until it is told: opening a room binds it
## more than once.
var _notes: Dictionary = {}
## Keeps a copy of a room's file before anything old leaves it: func(scope) ->
## bool (relay_online_store.gd keep_scope). Nothing is written over such a room
## until its copy is confirmed, so without this it is only read.
var keep_old_room: Callable
var _old_room_unkept := false
var _unproved: Dictionary = {}
var _earlier_checkpoints: Array = []

class DraftWrite:
	extends RefCounted
	var save: Callable
	var scope: String
	var value: Dictionary
	func _init(writer: Callable, target: String, frozen: Dictionary) -> void:
		save = writer
		scope = target
		value = frozen
	func run() -> Variant:
		# No simulation, identity callback, coordinator or scene-tree access.
		return save.call(scope, value)


func _init(transport: Callable, load_store: Callable, save_store: Callable, identity_owner: Callable, key_factory: Callable = Callable(), background_save: Callable = Callable()) -> void:
	_transport = transport
	_load = load_store
	_save = save_store
	_identity = identity_owner
	_keys = key_factory
	# Opt in only with a serialized, worker-safe storage adapter. Generic
	# injected callbacks retain the original synchronous save behavior.
	_background_save = background_save


func poll_live_draft_save() -> bool:
	return true if _draft_writer == null or _draft_writer.is_alive() else finish_live_draft_save()


func finish_live_draft_save() -> bool:
	if _draft_writer == null: return true
	var result: Variant = _draft_writer.wait_to_finish()
	var next := _draft_write_next
	var generation := _draft_write_generation
	_draft_writer = null
	_draft_write_task = null
	_draft_write_next = {}
	_draft_write_generation = -1
	if generation != _generation or not _guard(): return false
	# A periodic capture checked on its worker reports why it was refused.
	if result is Dictionary and result.has("code"): return _error(str(result.code), str(result.message))
	if not result is Dictionary or not result.get("ok", false):
		return _error("storage_write_failed", PlayerCopy.RELAY_ROOM_COORDINATOR_5DADE5ECBD15)
	if next.is_empty() and result.get("next") is Dictionary: next = result.next
	_accept_persisted(next)
	_draft_replay_verified = false
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _draft_writer != null:
		# The writer owns only its frozen value and storage adapter. Join before
		# releasing the final coordinator, even without a presentation owner.
		_draft_writer.wait_to_finish()
		_draft_writer = null
		_draft_write_task = null


func invalidate_identity() -> void:
	# Account deletion removes its namespace only after this invalidation.
	# An older writer must never recreate a file after that cleanup.
	finish_live_draft_save()
	_clear_chapter()
	_retire_live()
	_notes = {}
	_last_refresh_result = {}
	_generation += 1
	_busy = 0
	_replay_recovering = false
	_proven_turns.clear()
	_verified = {}
	_replace = {}
	_turns = null
	_missing_turns = []
	_unproved = {}
	_earlier_checkpoints = []
	_state = {}
	_owner = ""
	_epoch = -1
	_room = ""
	_packed_room = false
	_chat_room = false
	partner_personality = null
	_ability_set = AbilityCatalog.FIRST_SET
	_scope = ""
	read_only = false
	_remote_hold = false
	_gone = false
	_error("identity_changed", PlayerCopy.RELAY_ROOM_COORDINATOR_D83FB37B5CFC)


func bind_room(room_id: String) -> bool:
	if not finish_live_draft_save(): return false
	var identity := _current_identity()
	if identity.is_empty() or not Typed.valid_id(room_id):
		return _error("identity_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_86B1462AD35E)
	if _owner != "" and (identity.player_id != _owner or int(identity.epoch) != _epoch):
		invalidate_identity()
	if _busy != 0 or _replay_recovering:
		return _error("request_busy", PlayerCopy.RELAY_ROOM_COORDINATOR_51FA87EA6C7A)
	var keep_remote_hold: bool = _remote_hold and _owner == identity.player_id and _epoch == int(identity.epoch) and _room == room_id
	_generation += 1
	_owner = identity.player_id
	_last_refresh_result = {}
	_epoch = int(identity.epoch)
	if room_id != _room:
		_packed_room = false
		_chat_room = false
		partner_personality = null
		_ability_set = AbilityCatalog.FIRST_SET
		_chat_probes = 0
	_room = room_id
	_scope = "relay-room-v2:" + _owner + ":" + _room
	_turns = OpenTurnStore.new(_owner, _room, turn_store_root)
	_turns.trust_all()
	_missing_turns = []
	_unproved = {}
	_earlier_checkpoints = []
	_clear_chapter()
	_state = _empty_state()
	_replace = {}
	_proven_turns.clear()
	_verified = {}
	_retire_live()
	_draft_replay_verified = true
	read_only = false
	# Reloading the same cache cannot undo a known remote rejection.
	_gone = _gone and keep_remote_hold
	_remote_hold = keep_remote_hold
	_before_update = false
	_old_room_unkept = false
	var loaded: Variant = _load.call(_scope)
	if not loaded is Dictionary or not loaded.get("ok", false):
		return _hold("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_C4AFE12FC876)
	# A room kept here from before its level's definition changed (Registry.retired)
	# can never replay on this build: it binds as if never kept, so it holds no
	# other room, and its bytes stay where they are, unread and unwritten.
	if loaded.get("found", false) and not (loaded.get("value") is Dictionary and loaded.value.get("snapshot") is Dictionary and Registry.retired(loaded.value.snapshot)):
		var value: Variant = loaded.get("value")
		if not _valid_state(value):
			value = _without_outdated(value) if _before_update else null
			if value == null: return _hold("invalid_saved_room", PlayerCopy.RELAY_ROOM_COORDINATOR_604A0BACD534)
			_old_room_unkept = true
		if not value.is_empty():
			_state = value.duplicate(true)
			# 0.9.0 held a turn for good on any 4xx, a firewall's own page too (rooms_api.gd): such a turn goes again.
			if not _state.pending.is_empty() and _state.pending.held and _state.pending.error_code == RoomsApi.NO_CODE:
				_state.pending.held = false
				_state.pending.error_code = ""
			if _state.has(ABILITY_SET_KEY): _ability_set = AbilityCatalog.BACK_ITEMS_SET
			partner_personality = _state.get(PERSONALITY_KEY)
			_sync_chapter()
	_clear_error()
	return true


## A saved room that failed only on turns made before its level changed: {} when
## the room's own turns are among them (it binds as if never kept, as a retired
## one does), else the room without the unfinished and unsent turns that no
## longer play. null when anything else in it is wrong too.
func _without_outdated(value: Dictionary) -> Variant:
	if not value.snapshot.is_empty() and not _valid_snapshot(value.snapshot): return {} if _before_update else null
	var next := value.duplicate(true)
	if not next.pending.is_empty() and _outdated(_valid_pending, next.pending): next.pending = {}
	if _outdated(_valid_draft, next.draft): next.draft = {}
	if next.held_drafts is Array: next.held_drafts = next.held_drafts.filter(func(held: Variant) -> bool: return not _outdated(_valid_draft, held))
	if not _valid_state(next): return null
	# A turn kept aside before this was never the player's to go on with: it goes quietly.
	if not Typed.same(next.pending, value.pending) or not Typed.same(next.draft, value.draft): _notes[_room] = PlayerCopy.DRAFT_BEFORE_UPDATE
	return next

## Whether `value` fails its check only for a turn made before its level changed.
func _outdated(check: Callable, value: Variant) -> bool:
	_before_update = false
	return not check.call(value) and _before_update

## The line about an unfinished turn dropped from this room, once; "" when there
## is none. The old turn leaves the room's file here at the latest, so the next
## launch says nothing. When it cannot, nothing is lost and the next save tries.
func take_note() -> String:
	var line := str(_notes.get(_room, ""))
	_notes.erase(_room)
	if not line.is_empty() and _old_room_unkept:
		var error := [last_code, last_error]
		if not _persist(_state):
			last_code = error[0]
			last_error = error[1]
	return line

## Whether the last room checked here holds a turn made before its level changed.
func before_update() -> bool:
	return _before_update

func chapter_key() -> String:
	return _chapter_key if _guard() else ""

func _clear_chapter() -> void:
	_chapter_key = ""
	_level = {}
	_simulation = null

func _sync_chapter() -> void:
	# Only called after full loaded-state validation or an accepted persisted
	# snapshot. Candidate verifiers use local descriptors and never mutate this.
	_chapter_key = Registry.resolve(_state.get("snapshot"))
	# A chapter whose proof remembers verified checkpoints keeps them for restarts.
	Proofs.prepare_traces()
	_level = Registry.definition(_chapter_key)
	_simulation = Registry.simulation_script(_chapter_key)

## Play my turn again (presentation/redo_flow.gd): while it lasts this phone plays the room as it
## stood before its own saved first turn (the same stage, checkpoint, revision and branch, with no
## first turn), and the turn it saves replaces that one in one request (backend commitTurn
## `replaces`). Memory only: leaving, another room or a room that moved ends it, and the saved
## turn stays as it was.
var _replace: Dictionary = {}

func begin_replace() -> bool:
	if not finish_live_draft_save() or not _guard() or _state.auth_required or read_only or _busy != 0 or _remote_hold or not _state.pending.is_empty(): return false
	var room: Dictionary = _state.snapshot
	# The latest turn is this player's: their first turn, or (open turns) their latest pass.
	if room.is_empty() or not Typed.equal(room.get("active_role"), "b") or Typed.equal(room.get("active_player_id"), _owner) or not room.get("recording_a") is Dictionary: return false
	var latest: Dictionary = _memory(room).prior
	if not Typed.equal(latest.get("player_slot"), room.get("player_slot")): return false
	var before := room.duplicate(true)
	before.active_player_id = _owner
	if _open_view(room): return _begin_open_replace(room, before)
	before.active_role = "a"
	before.a_turn_id = null
	before.recording_a = null
	if not _valid_snapshot(before): return false
	_retire_live()
	_replace = {"origin": room.duplicate(true), "room": before}
	return true

## begin_replace on an open turns room's view: its latest turn goes, and the
## one before it is the newest again, from this phone's copies.
func _begin_open_replace(room: Dictionary, before: Dictionary) -> bool:
	var view: Dictionary = before.open_turns
	view.turn_hashes.pop_back()
	view.must_finish = false
	view.erase("wanted")
	view.closing = null
	if view.turn_hashes.is_empty():
		before.active_role = "a"
		before.a_turn_id = null
		before.recording_a = null
		view.newest = null
		view.turn = 1
	else:
		var newest: Dictionary = _turns.turn(int(room.stage_index), str(view.turn_hashes[-1])) if _turns != null else {}
		if newest.is_empty(): return false
		view.newest = newest
		view.turn = view.turn_hashes.size() + 1
	if not _valid_snapshot(before): return false
	_retire_live()
	_replace = {"origin": room.duplicate(true), "room": before}
	return true

## Start over, agreed (presentation/redo_flow.gd): this phone's copies of the old run in this
## room go as the server's did: its unsent draft, the turns it kept aside and the last receipt.
func forget_run() -> bool:
	if not finish_live_draft_save() or not _guard() or read_only or _busy != 0 or not _state.pending.is_empty(): return false
	var next := _state.duplicate(true)
	next.draft = {}
	next.held_drafts = []
	next.last_receipt = {}
	_replace = {}
	_retire_live()
	return _persist(next)

func end_replace() -> void:
	if _replace.is_empty(): return
	_retire_live()
	_replace = {}

func replacing() -> bool:
	return not _replace.is_empty() and _guard() and _state.pending.is_empty() and Typed.same(_replace.origin, _state.snapshot)

## The room a turn is played on: the real one, or the one before this player's saved first turn.
func _room_now() -> Dictionary:
	return _replace.room if replacing() else _state.get("snapshot", {})

## Whether `room` is an open turns room as the server sends it (WIRE.md section 4).
static func _open_view(room: Variant) -> bool:
	return room is Dictionary and room.get("open_turns") is Dictionary and room.open_turns.has("turn_hashes")

## The memory a turn on `room` plays over: {prior, chain, first} as
## OpenTurns.memory gives them, with the stage's first turn. An open turns
## room's turns come from this phone's copies and the newest turn its view
## carries; while any is missing all three are empty and "missing" names them.
func _memory(room: Dictionary) -> Dictionary:
	if not _open_view(room):
		var memory := OpenTurns.memory(room)
		memory["first"] = room.recording_a if room.get("recording_a") is Dictionary else {}
		return memory
	if _turns == null: return {"prior": {}, "chain": [], "first": {}, "missing": []}
	var found: Dictionary = _turns.stage_turns(room)
	var turns: Array = found.turns
	if turns.is_empty(): return {"prior": {}, "chain": [], "first": {}, "missing": found.missing}
	return {"prior": turns[-1], "chain": turns.slice(0, turns.size() - 1), "first": turns[0], "missing": []}

## A room view with what may change without a new revision left out: the closing
## turn goes back to its fingerprint once acknowledged, and the turns the partner
## wants come and go (WIRE.md sections 3 and 9).
static func _comparable(room: Variant) -> Variant:
	if not _open_view(room): return room
	var value: Dictionary = room.duplicate(true)
	value.open_turns.erase("closing")
	value.open_turns.erase("wanted")
	return value

## The checkpoint before `checkpoint`: from its proof, or this phone's proved copies (open turns fingerprints).
func _previous_checkpoint(chapter: String, value: Dictionary) -> Dictionary:
	if value.get("proof") is Dictionary or _turns == null: return Registry.previous_checkpoint(chapter, value)
	return _turns.previous(chapter, value)


func busy() -> bool:
	return _replay_recovering or _busy != 0 or _draft_writer != null


func snapshot() -> Dictionary:
	return _room_now().duplicate(true) if _guard() and not _state.auth_required else {}


func pending() -> Dictionary:
	return _state.pending.duplicate(true) if _guard() else {}


## pending() without the copy, only to read (services/unsent_turns.gd).
func waiting_request() -> Dictionary:
	return _state.pending if _guard() else {}


func last_receipt() -> Dictionary:
	# Optional post-turn features can identify the accepted operation without
	# reaching into mutable gameplay storage or treating a draft as accepted.
	return _state.last_receipt.duplicate(true) if _guard() and not _state.auth_required else {}


func last_refresh_result() -> Dictionary:
	# Transport scheduling metadata only; never retain response bodies or secrets.
	return _last_refresh_result.duplicate() if _guard() else {}


func held_drafts() -> Array:
	return _state.held_drafts.duplicate(true) if _guard() else []


func checkpoint() -> Dictionary:
	return snapshot().get("checkpoint", {}).duplicate(true)


## The room's checkpoint nesting every completed stage (each stage's proof
## {checkpoint, turns}), for replays and posted runs. An open turns room's
## checkpoint is flat on the server, so it is rebuilt from this phone's copies
## ({} while any is missing here).
func full_checkpoint() -> Dictionary:
	var value := checkpoint()
	if value.is_empty() or value.has("proof") or _turns == null: return value
	return _turns.nested(_chapter_key, value)


func role() -> String:
	return str(snapshot().get("active_role", ""))


func stage_id() -> String:
	return str(snapshot().get("stage_id", ""))


## The memory the next turn replays: the stage's latest turn (open turns), or its first.
func prior_recording() -> Dictionary:
	return _memory(snapshot()).prior.duplicate(true)

## Open turns: the stage's turns before the memory, oldest first ([] before open turns).
func memory_chain() -> Array:
	return _memory(snapshot()).chain.duplicate(true)

## Carry-over turns: the friend's turn this player's next turn shows before
## its hand-off (OpenTurnStore.playback): {"stage_id", "checkpoint" (where that
## stage started), "turns" (the friend's turn last, its stage's turns before
## it), "ticks" (-1: to its end)}, or {} when there is nothing to watch or a
## turn is missing here.
func playback() -> Dictionary:
	var room := snapshot()
	if not _open_view(room) or _turns == null: return {}
	var memory := _memory(room)
	var turns: Array = memory.chain + [memory.prior] if not memory.prior.is_empty() else []
	var closed: Array = []
	var start: Dictionary = room.checkpoint
	if turns.is_empty() and int(room.stage_index) > 0:
		closed = OpenTurns.proof_turns(room.checkpoint.get("proof")) if room.checkpoint.has("proof") else _turns.checkpoint_turns(room.checkpoint)
		start = _previous_checkpoint(_chapter_key, room.checkpoint)
	var shown := OpenTurnStore.playback(turns, closed)
	if shown.is_empty() or start.is_empty(): return {}
	shown["stage_id"] = str(shown.turns[-1].get("stage_id", room.stage_id))
	shown["checkpoint"] = start
	return shown

## Open turns: the room's turn count view ({} before open turns): turn, cap,
## must_finish, the viewer's player_slot and the stage_index. Cheap enough for
## every tick of the turn HUD (kit/turn_line.gd): it copies none of the room's turns.
func open_turns() -> Dictionary:
	if not _guard() or _state.auth_required: return {}
	var room: Dictionary = _room_now()
	var value: Variant = room.get("open_turns")
	if not value is Dictionary: return {}
	return {"turn": int(value.get("turn", 0)), "cap": int(value.get("cap", 0)), "must_finish": bool(value.get("must_finish", false)), "player_slot": str(room.get("player_slot", "")), "stage_index": int(room.get("stage_index", -1))}


func chapter_complete() -> bool:
	return role() == "complete"


func my_turn() -> bool:
	var room := snapshot()
	return not _remote_hold and not room.is_empty() and room.active_player_id == _owner and _state.pending.is_empty()



func draft() -> Dictionary:
	if not finish_live_draft_save(): return {}
	if not _guard() or _state.auth_required or _state.draft.is_empty() or _room_now().is_empty():
		return {}
	if not _verify_saved_draft():
		return {}
	return _state.draft.recording.duplicate(true) if _same_context(_state.draft.origin, _room_now()) else {}


func save_draft(recording: Dictionary) -> bool:
	if not finish_live_draft_save(): return false
	if not my_turn() or read_only:
		return _error("draft_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_09FED8C87561)
	if not recording.is_empty() and not _valid_recording(recording, _room_now()):
		return _error("invalid_recording", PlayerCopy.RELAY_ROOM_COORDINATOR_56C2B84DDCD8)
	var next := _state.duplicate(true)
	next.draft = {} if recording.is_empty() else {"origin": _room_now().duplicate(true), "recording": recording.duplicate(true)}
	var saved := _persist(next)
	if saved:
		_retire_live()
		_draft_replay_verified = true
	return saved


func create_live_simulation(resume_draft: bool = false) -> RefCounted:
	if not finish_live_draft_save(): return null
	# Only this producer may skip repeated ancestor replay during autosave.
	# Recovery, another room, a replaced context or reset retires the instance.
	if not my_turn() or read_only or _busy != 0:
		_error("rehearsal_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_D879B5A3D87C)
		return null
	var room: Dictionary = _room_now()
	var memory := _memory(room)
	var prior: Dictionary = memory.prior
	var simulation: RefCounted = _simulation.new()
	var saved: Dictionary = draft() if resume_draft else {}
	if saved.is_empty():
		saved = {"simulation_version": int(room.get("simulation_version", _level.simulation_version))}
	if read_only: return null
	if not Registry.reset_simulation(simulation, _chapter_key, _level, room.stage_id, room.checkpoint, prior, room.active_role, saved, memory.chain):
		_error("invalid_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_8F47C70FEFCA)
		return null
	# Open turns: the turn the room says must finish the stage offers no pass.
	if room.get("open_turns") is Dictionary and "pass_allowed" in simulation: simulation.pass_allowed = not bool(room.open_turns.get("must_finish", false))
	if "packed_recordings" in simulation: simulation.packed_recordings = packed_room()
	if "chat_enabled" in simulation: simulation.chat_enabled = chat_room()
	# Fixed for the turn: a seat noted while it plays counts from the next one.
	if "ability_set" in simulation: simulation.ability_set = _ability_set
	_live_simulation = weakref(simulation)
	_live_context = {"generation": _generation, "owner": _owner, "epoch": _epoch, "room": _room,
		"origin": room.duplicate(true), "level_ref": simulation.level,
		"checkpoint_ref": simulation.get("_checkpoint"), "prior_ref": simulation.get("_prior")}
	_clear_error()
	return simulation


func save_live_draft(simulation: RefCounted, periodic: bool = false) -> bool:
	# Keep every existing save interval. A previous transaction is joined before
	# accepting another, and pause/finish/commit still wait for durable storage.
	# A periodic save while the last one is still being written is skipped, as
	# in solo play: the next one holds everything this one would, and waiting
	# here stalled the frame once a second on a slow phone.
	if periodic and _draft_writer != null and _draft_writer.is_alive(): return true
	if not finish_live_draft_save(): return false
	# The exact internal engine exports draft-only state. Loading/resuming and
	# committing still replay it. Caller-supplied dictionaries use save_draft.
	if not my_turn() or read_only or (_busy != 0 and _busy != _noting) or simulation == null or _live_simulation == null or _live_simulation.get_ref() != simulation or simulation.get_script() != _simulation or _live_context.is_empty():
		return _error("unregistered_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_52D3BB714BCD)
	if _live_context.generation != _generation or _live_context.owner != _owner or _live_context.epoch != _epoch or _live_context.room != _room or not _same_context(_live_context.origin, _room_now()):
		return _error("stale_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_054B1FA46C85)
	# Reference equality detects resetting the same instance, even back to
	# identical values; full comparisons also catch mutations keeping old hashes.
	if not is_same(simulation.get("level"), _live_context.level_ref) or not is_same(simulation.get("_checkpoint"), _live_context.checkpoint_ref) or not is_same(simulation.get("_prior"), _live_context.prior_ref):
		return _error("reset_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_53B70FA2233F)
	var room: Dictionary = _room_now()
	var prior: Dictionary = _memory(room).prior
	# A periodic capture is checked, exported and written on the worker: all of
	# that grows with the turn's recording, and on the main thread it hitched
	# once a second, more as the turn went on.
	if periodic and _background_save.is_valid() and str(simulation.get("error")).is_empty() and simulation.get("role") == room.active_role:
		if not _guard() or read_only:
			return _error("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C)
		if not _old_room_kept(): return _error("storage_write_failed", PlayerCopy.RELAY_ROOM_COORDINATOR_5DADE5ECBD15)
		var base: Dictionary = _state.duplicate()
		base.draft = {}
		var job := {"simulation": Frozen.of(simulation), "family": _simulation, "level": _level, "room": room, "prior": prior, "state": base, "scope": _scope, "save": _background_save}
		_draft_write_generation = _generation
		_draft_writer = Thread.new()
		# A static function and private copies: no coordinator crosses to the worker.
		if _draft_writer.start(Callable(get_script(), "_capture_draft").bind(job)) == OK: return true
		_draft_writer = null
		_draft_write_generation = -1
		return _error("storage_write_failed", PlayerCopy.RELAY_ROOM_COORDINATOR_5DADE5ECBD15)
	if not str(simulation.get("error")).is_empty() or simulation.get("role") != room.active_role or not StageFloors.plays(simulation, _level, _simulation.stage_by_id(_level, room.stage_id)) or not Typed.same(simulation.get("_checkpoint"), room.checkpoint) or not Typed.same(simulation.get("_prior"), prior):
		return _error("changed_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_B17841629D7A)
	var recording: Dictionary = simulation.export_recording()
	if not _bounded(recording) or not _simulation.recording_error(_level, recording, room.checkpoint).is_empty() or recording.get("role") != room.active_role or recording.get("source_recording_hash") != prior.get("recording_hash", ""):
		return _error("invalid_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_710CC18E05E5)
	var next := _state.duplicate(true)
	next.draft = {"origin": room.duplicate(true), "recording": recording.duplicate(true)}
	var saved := _persist(next, periodic)
	if saved:
		_draft_replay_verified = false
	return saved


## The worker of a periodic capture: the checks save_live_draft makes, the
## export, the journal bound and the write, on a still copy of the engine and
## values the coordinator only ever replaces. Reads only its job.
static func _capture_draft(job: Dictionary) -> Dictionary:
	var simulation: RefCounted = job.simulation
	var family: Script = job.family
	var level: Dictionary = job.level
	var room: Dictionary = job.room
	var prior: Dictionary = job.prior
	if not StageFloors.plays(simulation, level, family.stage_by_id(level, room.stage_id)) or not Typed.same(simulation.get("_checkpoint"), room.checkpoint) or not Typed.same(simulation.get("_prior"), prior):
		return {"ok": false, "code": "changed_rehearsal", "message": PlayerCopy.RELAY_ROOM_COORDINATOR_B17841629D7A}
	var recording: Dictionary = simulation.export_recording()
	if not _bounded(recording) or not family.recording_error(level, recording, room.checkpoint).is_empty() or recording.get("role") != room.active_role or recording.get("source_recording_hash") != prior.get("recording_hash", ""):
		return {"ok": false, "code": "invalid_rehearsal", "message": PlayerCopy.RELAY_ROOM_COORDINATOR_710CC18E05E5}
	var next: Dictionary = job.state.duplicate(true)
	next.draft = {"origin": room.duplicate(true), "recording": recording.duplicate(true)}
	if not _journal_bounded(next):
		return {"ok": false, "code": "storage_unavailable", "message": PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C}
	var written: Variant = job.save.call(job.scope, next.duplicate(true))
	if not written is Dictionary or not written.get("ok", false): return {"ok": false}
	return {"ok": true, "next": next}


func refresh() -> bool:
	if not finish_live_draft_save(): return false
	_last_refresh_result = {}
	var known := _known_room_headers()
	var response := await _request(HTTPClient.METHOD_GET, _room_path(), {}, known)
	if not known.is_empty() and response.get("ok", false) and response.get("data") is Dictionary and response.data.has("unchanged"):
		if _unchanged_reply(response.data):
			_note_redo(response)
			_note_packed(response)
			var confirmed := _confirm_unchanged(response)
			if confirmed: _keep_passed_turn()
			return confirmed
		# A small reply that does not match what this phone holds: read the whole room once.
		response = await _request(HTTPClient.METHOD_GET, _room_path())
	if response.get("ignored", false):
		return false
	var status := int(response.get("status", 0))
	_last_refresh_result = {"status": status, "retry_after_ms": clampi(int(response.get("retry_after_ms", 0)), 0, 86400000), "terminal": status in [401, 403, 404, 410]}
	if not response.get("ok", false):
		if status in [403, 404, 410]:
			# Only an exact-room lookup establishes this hold. Missing operation
			# receipts and historical pairs have separate recovery semantics.
			_remote_hold = true
			_retire_live()
			# The other member closed the room or erased their account. A phone
			# waiting in a room still in play, with nothing of its own left here
			# (no rehearsal, no unsent turn), says so instead of waiting for a turn
			# that never comes. A rehearsal keeps the recoverable hold above, and
			# a finished room keeps its finished scene and replays.
			if _ordinary_room_gone(status, str(response.get("code", ""))) and _state.draft.is_empty() and _state.pending.is_empty() and str(_state.snapshot.get("active_role", "")) != "complete": _gone = true
		return _network_error(response)
	var accepted := _accept_snapshot(response.get("data"))
	# Open turns fingerprints: turns this phone lost come back first (recover_turns).
	if not accepted and last_code == "turns_missing": accepted = await recover_turns()
	if accepted:
		await _send_back_wanted(response.get("data"))
		_note_redo(response)
		_note_end_reactions(response)
		_note_partner_name(response)
		_note_partner_look(response)
		_note_packed(response)
		# Stage pay: this member's stage receipts ride beside the read (rooms_api.gd takes them out of the room).
		if response.get("pollen") is Dictionary and pollen_stages_sink.is_valid(): pollen_stages_sink.call(_room, response.pollen, _closing_hash())
		# A finished room: its first clear waits to be claimed, unless this player's own turn finished it.
		if chapter_complete() and pollen_finished_sink.is_valid(): pollen_finished_sink.call(_room)
		_keep_passed_turn()
	return accepted

## After every read of the room: a turn the server refused (held) that the room has since moved past can never be taken.
## It is kept as a rehearsal, as Keep rehearsal keeps it, so the room goes on as it is now, and the player hears so once
## (take_note). A turn refused in a room that has not moved stays held, and one the friend's join turned back is made
## again (_recover_guest_join).
func _keep_passed_turn() -> void:
	if read_only or _state.pending.is_empty() or not _state.pending.held or _pending_guest_join_recovery(): return
	if int(_state.snapshot.revision) <= int(_state.pending.body.base_revision) or drop_stale_hard_turn(): return
	var turn: bool = _state.pending.operation == "turns"
	if not archive_held_submission():
		# Nothing was written: the turn stays held, and the next read tries again.
		_clear_error()
		return
	if turn: _notes[_room] = PlayerCopy.ROOM_TURN_KEPT if my_turn() or chapter_complete() else PlayerCopy.ROOMS_API_C28981B82853


## The turn that closed the room's latest stage: the last of an open turns
## checkpoint's turn_hashes, or "" (no stage closed yet, or a checkpoint that names none).
func _closing_hash() -> String:
	var hashes: Variant = checkpoint().get("turn_hashes")
	return str(hashes.back()) if hashes is Array and not hashes.is_empty() and int(snapshot().get("stage_index", 0)) > 0 else ""

## The room's end reactions that came beside an accepted read or turn reply
## (rooms_api.gd takes them out of the room), kept on this phone, and with them
## the friend's latest reactions made during a run.
func _note_end_reactions(response: Dictionary) -> void:
	if response.get("end_reactions") is Dictionary: EndReactionStore.new().note_room(_room, response.end_reactions)
	if response.get("run_reactions") is Dictionary: RunReactionStore.new().note(response.run_reactions)


## The redo state a poll carried, for the room as this phone now holds it.
func _note_redo(response: Dictionary) -> void:
	if not response.has("redo") or not redo_sink.is_valid() or _state.is_empty() or _state.snapshot.is_empty(): return
	redo_sink.call(str(_state.snapshot.get("room_id", "")), int(_state.snapshot.revision), int(_state.snapshot.branch), response.redo)


## The room partner's display name that came beside an accepted reply
## (rooms_api.gd takes it out of the room), for the names this phone keeps.
func _note_packed(response: Dictionary) -> void:
	var told: Variant = response.get(PERSONALITY_KEY)
	if told is String and told in Personality.LIST and told != partner_personality:
		partner_personality = told
		if not read_only and not _state.is_empty(): _persist(_state.duplicate(true))
	if Typed.equal(response.get("packed_recordings"), true) and RoomsApi.packed_supported: _packed_room = true
	if _ability_set != AbilityCatalog.BACK_ITEMS_SET and Typed.equal(response.get(ABILITY_SET_KEY), AbilityCatalog.BACK_ITEMS_SET):
		_ability_set = AbilityCatalog.BACK_ITEMS_SET
		if not read_only and not _state.is_empty(): _persist(_state.duplicate(true))
	if Typed.equal(response.get("chat_room"), true) and RoomsApi.chat_supported and not _chat_room:
		_chat_room = true
		# A queue-made room notes its seats as each phone reads it, so the second seat can land after this turn's simulation was
		# made: the live turn takes chat from then on (its button and typed bar show without a restart).
		var live: Variant = _live_simulation.get_ref() if _live_simulation != null else null
		if live != null and "chat_enabled" in live: live.chat_enabled = true

## A room's first read (the session's probe) says the same as a later poll: what both members read.
func note_first_read(response: Dictionary) -> void:
	_note_packed(response)

## A room the match queue made notes each phone's chat seat on that phone's first read, so the first phone to read it can be done
## reading before the second seat lands, and a phone that sits on the room page or plays its turn does not poll. This asks the
## room once for its chat word (a small unchanged reply when nothing else moved), at most every CHAT_PROBE_MS and CHAT_PROBES times
## a room, and says whether the room is a chat room now. It never takes the reply as the room's state.
const CHAT_PROBE_MS := 4000
const CHAT_PROBES := 20
var _chat_probes := 0
var _chat_probe_at := 0
## Whether probe_chat_room() would read now. Cheap enough to ask every frame: it copies nothing.
func chat_probe_due() -> bool:
	if _chat_room or not RoomsApi.chat_supported or _room.is_empty() or _busy != 0 or read_only or _chat_probes >= CHAT_PROBES or Time.get_ticks_msec() < _chat_probe_at: return false
	return _guard() and not _state.auth_required and _room_now().get("guest_id") != null

func probe_chat_room() -> bool:
	if _chat_room: return chat_room()
	if not chat_probe_due(): return false
	_chat_probe_at = Time.get_ticks_msec() + CHAT_PROBE_MS
	_chat_probes += 1
	var room := _room
	var response := await _request(HTTPClient.METHOD_GET, _room_path(), {}, _known_room_headers(), true)
	if room == _room and response.get("ok", false): _note_packed(response)
	return chat_room()

## Whether this room records quick chat lines: both members' apps read them (core/physical/chat_lines.gd).
func chat_room() -> bool:
	return _chat_room and RoomsApi.chat_supported

## Whether this phone records the room's turns packed (core/v2/recording_codec.gd).
## Open turns record packed whatever this says (core/physical/runtime.gd).
func packed_room() -> bool:
	return _packed_room and RoomsApi.packed_supported

func _note_partner_name(response: Dictionary) -> void:
	if not response.has("partner_name") or not partner_name_sink.is_valid() or _state.is_empty(): return
	var snapshot: Dictionary = _state.snapshot
	var partner: Variant = snapshot.get("guest_id") if snapshot.get("host_id") == _owner else snapshot.get("host_id")
	if partner is String and not partner.is_empty(): partner_name_sink.call(partner, response.partner_name, _room)


## The room partner's look that came beside an accepted reply (rooms_api.gd takes it out of the room).
func _note_partner_look(response: Dictionary) -> void:
	if not response.has("partner_look") or not partner_look_sink.is_valid() or _state.is_empty(): return
	var snapshot: Dictionary = _state.snapshot
	var partner: Variant = snapshot.get("guest_id") if snapshot.get("host_id") == _owner else snapshot.get("host_id")
	if partner is String and not partner.is_empty(): partner_look_sink.call(partner, response.partner_look)


## The face the turn waiting to send carries, or "". A screen shows it fixed:
## a resend repeats the very same body.
func pending_reaction() -> String:
	if _state.is_empty() or _state.pending.is_empty() or not _state.pending.body is Dictionary: return ""
	var face: Variant = _state.pending.body.get("end_reaction")
	return face if EndReactionStore.is_face(face) else ""

## The recording hash of the turn waiting to send, or "" (a fork carries none).
func pending_recording_hash() -> String:
	if _state.is_empty() or _state.pending.is_empty() or not _state.pending.body is Dictionary: return ""
	var recording: Variant = _state.pending.body.get("recording")
	var recording_hash: Variant = recording.get("recording_hash") if recording is Dictionary else null
	return recording_hash if recording_hash is String else ""


## A poll names the verified revision and branch it holds, so a room that has
## not moved answers small (X-AfterYou-Known-Room). Only an ordinary room with
## a stored snapshot asks; recovering sign-in needs the full room to persist.
func _known_room_headers() -> PackedStringArray:
	if _state.is_empty() or _state.snapshot.is_empty() or _state.auth_required: return PackedStringArray()
	return PackedStringArray(["X-AfterYou-Known-Room: %d.%d" % [int(_state.snapshot.revision), int(_state.snapshot.branch)]])


## True only for the exact small reply about the very snapshot this phone holds.
func _unchanged_reply(value: Dictionary) -> bool:
	if _state.is_empty() or _state.snapshot.is_empty() or not _exact(value, ["schema_version", "unchanged", "revision", "branch", "updated_at"]): return false
	var held: Dictionary = _state.snapshot
	return _range(value.schema_version, 1, 1) and value.unchanged is bool and value.unchanged and _range(value.revision, 0, 9007199254740991) and _range(value.branch, 0, 31) and int(value.revision) == int(held.revision) and int(value.branch) == int(held.branch) and value.updated_at is String and value.updated_at == held.updated_at


## Nothing changed: the stored, already-verified snapshot stays as it is, with
## no verification, no save and no new snapshot for the screen to redraw.
func _confirm_unchanged(response: Dictionary) -> bool:
	if not finish_live_draft_save() or not _guard(): return false
	_last_refresh_result = {"status": int(response.get("status", 200)), "retry_after_ms": clampi(int(response.get("retry_after_ms", 0)), 0, 86400000), "terminal": false}
	_remote_hold = false
	_gone = false
	_clear_error()
	return true


## `tries`: how many tries the turn took (services/turn_tries.gd), sent beside
## the recording when the server reads counts; 0 sends none. `face`: the
## player's end-of-run reaction (services/end_reaction_store.gd), sent beside it
## when the server takes them; "" sends none. `track`: the reactions made during
## the run (services/run_reaction_track.gd), sent beside it when the caller knows
## the server takes them; [] sends none.
func commit(recording: Dictionary, tries: int = 0, face: String = "", track: Array = []) -> bool:
	if not finish_live_draft_save(): return false
	if not my_turn() or read_only or _busy != 0:
		return _error("commit_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_BBE0446F0FDD)
	# The turn's replay check (and a second turn's next checkpoint) runs on a
	# worker unless the review already made it, while the room counts as busy;
	# the checks below then find it made. Nothing is decided on the worker.
	var checked: Dictionary = {}
	var job := turn_check_job(recording)
	if not job.is_empty():
		var generation := _generation
		_serial += 1
		var proving := _serial
		_busy = proving
		var result: Variant = await Reaper.run(turn_check_runner().bind(job), true)
		if _busy == proving: _busy = 0
		if generation != _generation: return false
		if not finish_live_draft_save(): return false
		if not my_turn() or read_only or _busy != 0:
			return _error("commit_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_BBE0446F0FDD)
		# A failed check is not kept, so it is used here rather than made again.
		if result is Dictionary and adopt_turn_check(job, result): checked = result.checked
	if checked.is_empty(): checked = _verify_recording(recording, _room_now())
	# Open turns: a pass is saved unfinished, once its memory is over, unless this turn must finish the stage.
	var open: Variant = _room_now().get("open_turns")
	var passing: bool = recording.get("role") == "b" and Typed.equal(recording.get("completed"), false) and open is Dictionary
	if passing and (bool(open.get("must_finish", false)) or JSON.stringify(recording).to_utf8_buffer().size() > int(open.get("pass_bytes", 0))):
		return _error("incomplete_recording", PlayerCopy.RELAY_ROOM_COORDINATOR_D74CA6BA0A5A)
	if not checked.valid or not (checked.get("snapshot", {}).get("can_commit", false) or (passing and checked.get("ready", false))):
		return _error("incomplete_recording", PlayerCopy.RELAY_ROOM_COORDINATOR_D74CA6BA0A5A)
	var body := {"base_revision": _room_now().revision, "idempotency_key": _new_key(), "branch": _room_now().branch, "recording": recording.duplicate(true)}
	var open_view := _open_view(_room_now())
	if recording.role == "b" and not passing:
		var derived: Dictionary = _derived_checkpoint(_room_now(), recording)
		if not derived.valid:
			return _error("invalid_checkpoint", PlayerCopy.RELAY_ROOM_COORDINATOR_FF537A6505A8)
		# Open turns fingerprints: the checkpoint goes flat; this phone keeps it proved.
		body["checkpoint"] = KnownCheckpoints.flat(derived.checkpoint) if open_view else derived.checkpoint
		if open_view and not _turns.keep_checkpoint(derived.checkpoint): return _error("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C)
	# Open turns fingerprints: this upload tells the server both phones hold the
	# turns it plays over, so they and this turn are on this phone's disk first.
	if open_view and not _keep_own_turns(_room_now(), recording): return _error("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C)
	if tries > 0: body["tries"] = mini(tries, TurnTries.MAX_TRIES)
	# A pack face goes only while it can be picked now (services/face_packs.gd).
	if EndReactionStore.is_face(face) and FacePacks.can_pick(face): body["end_reaction"] = face
	var line := QuickChat.picked_line(str(recording.get("recording_hash", "")))
	if chat_room() and not line.is_empty(): body["end_line"] = ChatLines.code_of(line)
	var reactions := RunReactionTrack.parse(track, int(recording.get("duration_ticks", 0))).filter(func(entry: Dictionary) -> bool: return FacePacks.can_pick(str(entry.id)))
	if not reactions.is_empty(): body["run_reactions"] = reactions
	if replacing(): body["replaces"] = str(_memory(_replace.origin).prior.recording_hash)
	if not _prepare_pending("turns", body):
		return false
	# The pending turn now carries the replacement; a refusal keeps it as any refused turn.
	_replace = {}
	return await _send_pending()


func fork(stage_index: int) -> bool:
	if not finish_live_draft_save(): return false
	if _replay_recovering: return false
	if not _guard() or read_only or _state.auth_required or _state.snapshot.is_empty() or not _state.pending.is_empty() or _busy != 0 or (_remote_hold and last_code != "replay_transferred"):
		return _error("fork_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_827CAA5E0407)
	if not RoomStages.within(stage_index, _level) or stage_index > int(_state.snapshot.stage_index) or (stage_index == int(_state.snapshot.stage_index) and _state.snapshot.a_turn_id == null):
		return _error("nothing_to_fork", PlayerCopy.RELAY_ROOM_COORDINATOR_CFE2D14056BD)
	if _guard() and _state.pending.is_empty() and _busy == 0 and _state.snapshot.get("active_role") == "complete" and restore_replay_transfer.is_valid():
		var generation := _generation
		_replay_recovering = true
		var restored: Dictionary = await restore_replay_transfer.call(_room)
		if generation == _generation: _replay_recovering = false
		if generation != _generation or not _guard(): return false
		if not restored.get("ok", false): return _network_error(restored)
		if not await refresh(): return false
	if not _guard() or read_only or _remote_hold or _state.auth_required or _state.snapshot.is_empty() or not _state.pending.is_empty() or _busy != 0:
		return _error("fork_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_827CAA5E0407)
	var room: Dictionary = _state.snapshot
	if not RoomStages.within(stage_index, _level) or stage_index > int(room.stage_index) or (stage_index == int(room.stage_index) and room.a_turn_id == null):
		return _error("nothing_to_fork", PlayerCopy.RELAY_ROOM_COORDINATOR_CFE2D14056BD)
	var body := {"base_revision": room.revision, "idempotency_key": _new_key(), "branch": room.branch, "stage_index": stage_index}
	if not _prepare_pending("fork", body):
		return false
	return await _send_pending()


func reconcile() -> bool:
	if not finish_live_draft_save(): return false
	if not _guard() or read_only or _state.pending.is_empty() or _busy != 0:
		return _error("pending_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_A65FC7EDAE81)
	var response := await _request(HTTPClient.METHOD_GET, _room_path() + "/operations/" + str(_state.pending.body.idempotency_key))
	if response.get("status") == 410 and response.get("code") == "replay_transferred": response = await _recover_transferred_pending()
	if response.get("ignored", false):
		return false
	if response.get("ok", false):
		return _accept_sent(response)
	if int(response.get("status", 0)) == 404 and response.get("code") == "operation_not_found" and _pending_guest_join_recovery():
		return await _recover_guest_join()
	if int(response.get("status", 0)) == 404 and response.get("code") == "operation_not_found":
		if not _state.pending.held: return await _send_pending()
		# The refused turn never landed, which says nothing about the room: its read settles the turn when it moved on.
		var refused: String = _state.pending.error_code
		if not await refresh(): return false
		if _state.pending.is_empty(): return true
		# The room still waits for this very turn: the server's reason stands.
		return _network_error({"status": 422, "code": refused}, true)
	return _network_error(response)


func archive_held_submission() -> bool:
	if not finish_live_draft_save(): return false
	if not _guard() or read_only or _state.auth_required or _busy != 0 or _state.pending.is_empty() or not _state.pending.held:
		return _error("pending_unresolved", PlayerCopy.RELAY_ROOM_COORDINATOR_327B5AC5686B)
	var next := _state.duplicate(true)
	if next.pending.operation == "turns":
		_make_room_for_held(next)
		next.held_drafts.append({"origin": next.pending.origin.duplicate(true), "recording": next.pending.body.recording.duplicate(true)})
	next.pending = {}
	next.draft = {}
	return _persist(next)


## A hard room's held turn that belongs to a run which started again: refused
## as stale, and the room has since moved past the room it was played on (a
## new branch, or a slip the room counted since). It goes, with its draft,
## and is never kept as a held draft (services/hard_run.gd). Every other held
## turn, a guest join's rebase among them, takes the usual held path. True
## when it went.
func drop_stale_hard_turn() -> bool:
	if not _guard() or read_only or _busy != 0 or _state.pending.is_empty() or not _state.pending.held or _state.pending.error_code != "stale_revision": return false
	var now: Variant = _state.snapshot.get("hard")
	var then: Variant = _state.pending.origin.get("hard")
	if not now is Dictionary or not then is Dictionary or _pending_guest_join_recovery(): return false
	if int(_state.snapshot.branch) == int(_state.pending.origin.branch) and int(now.failures) <= int(then.failures): return false
	if not finish_live_draft_save(): return false
	var next := _state.duplicate(true)
	next.pending = {}
	next.draft = {}
	return _persist(next)

## A hard room's run as its snapshot says ({schema_version, failures, over,
## last}), or null for any other room; read without copying the room.
func hard_view() -> Variant:
	if not _guard() or _state.auth_required: return null
	var hard: Variant = _state.snapshot.get("hard")
	return hard.duplicate(true) if hard is Dictionary else null

## Whether this room is a duel's room (its snapshot's `duel`): no turn in it uses Forgiving catches.
func duel_room() -> bool:
	return _guard() and not _state.auth_required and Typed.equal(_state.snapshot.get("duel"), true)

## A room the server returned for one of this room's own side requests (a
## hard room's reset), taken as a refresh would take it.
func adopt_snapshot(value: Variant) -> bool:
	return _accept_snapshot(value)


func fetch_pair(pair_id: String) -> Dictionary:
	if not _pattern(pair_id, "^p[0-9]{1,2}-" + RoomStages.DIGIT + "$") or not RoomStages.within(int(pair_id.get_slice("-", 1)), _level):
		_error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_C3C090053E04)
		return {}
	var response := await _request(HTTPClient.METHOD_GET, _room_path() + "/pairs/" + pair_id)
	if response.get("ignored", false):
		return {}
	if not response.get("ok", false):
		_network_error(response)
		return {}
	var pair: Variant = response.get("data")
	if not _pair_bounded(pair) or not pair is Dictionary or not _exact(pair, ["pair_id", "branch", "stage_index", "a", "b", "checkpoint"]) or not Typed.equal(pair.pair_id, pair_id) or not _range(pair.branch, 0, 31) or not RoomStages.within(pair.stage_index, _level) or not pair.checkpoint is Dictionary:
		_error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_E6C7811105B3)
		return {}
	# Open turns fingerprints: the row holds fingerprints and a flat checkpoint; this phone's copies fill it.
	if OpenTurns.pinned(_level) and _turns != null and not pair.checkpoint.has("proof"): pair = _turns.pair(_chapter_key, pair)
	if pair.is_empty():
		_error("turns_missing", PlayerCopy.OPEN_TURNS_MISSING)
		return {}
	var proof: Variant = pair.checkpoint.get("proof")
	if not proof is Dictionary or Registry.previous_checkpoint(_chapter_key, pair.checkpoint).is_empty() or not pair.a is Dictionary or not pair.b is Dictionary:
		_error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_806EA219BFEC)
		return {}
	var derived: Dictionary = CheckpointPairs.derive(_simulation, _level, Registry.previous_checkpoint(_chapter_key, pair.checkpoint), pair)
	if not derived.valid or not Typed.same(derived.get("checkpoint", {}), pair.checkpoint) or pair.stage_index != int(pair.checkpoint.stage_index) - 1 or pair_id != "p%d-%d" % [int(pair.branch), int(pair.stage_index)]:
		_error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_35B4466C889C)
		return {}
	_clear_error()
	return pair.duplicate(true)


## Open turns fingerprints: the turns the last room view needs that this phone
## lacks, by hash ([] when it lacks none).
func missing_turns() -> Array:
	return _missing_turns.filter(func(item: Variant) -> bool: return item != EARLIER_STAGES)

## Open turns fingerprints: gets back what the last room view needs and this
## phone lost (a reinstall, a new phone), then takes that view. When its
## earlier stages were never proved here, their pair rows first (each flat
## checkpoint names its stage's turns); then the partner's copies through the
## server (WIRE.md section 9): what the server holds in full comes back at once,
## the rest once the partner's phone sends them back on its next poll. A Play
## Games or Game Center backup has already put back what it held
## (services/platform_games/cloud_replay_sources.gd). True once the view is taken.
func recover_turns() -> bool:
	if _unproved.is_empty() or _turns == null or not _guard(): return false
	var view: Dictionary = _unproved.duplicate(true)
	if EARLIER_STAGES in _missing_turns and not await _read_earlier_checkpoints(view): return false
	if _valid_snapshot(view): return _accept_snapshot(view)
	var wanted := missing_turns()
	if wanted.is_empty(): return false
	var stages := _turn_stages(view)
	var response := await _request(HTTPClient.METHOD_POST, _room_path() + "/turn-copies/want", {"schema_version": 1, "recording_hashes": wanted.slice(0, 128)})
	if response.get("ignored", false): return false
	if not response.get("ok", false):
		_network_error(response)
		return false
	var data: Variant = response.get("data")
	var kept: Array = []
	if data is Dictionary and data.get("copies") is Array:
		for copy: Variant in data.copies:
			if not OpenTurnStore.full(copy) or not copy.recording_hash in wanted or not stages.has(copy.recording_hash): continue
			if _turns.keep_turn(int(stages[copy.recording_hash]), copy): kept.append(copy.recording_hash)
	if not kept.is_empty():
		var acked := await _request(HTTPClient.METHOD_POST, _room_path() + "/turn-copies/ack", {"schema_version": 1, "recording_hashes": kept})
		if acked.get("ignored", false): return false
	_unproved = view
	if not _valid_snapshot(view):
		_unproved = view
		return _error("turns_missing", _refused_room() if _before_update else PlayerCopy.OPEN_TURNS_MISSING)
	return _accept_snapshot(view)

## Which stage each turn the view or its earlier checkpoints name plays: {hash: stage index}.
func _turn_stages(view: Dictionary) -> Dictionary:
	var stages := {}
	for value: Dictionary in _earlier_checkpoints + [view.checkpoint]:
		for wanted: Variant in value.get("turn_hashes", []): stages[str(wanted)] = int(value.stage_index) - 1
	for wanted: Variant in view.open_turns.turn_hashes: stages[str(wanted)] = int(view.stage_index)
	return stages

## The flat checkpoints of the stages before `view`'s own, from its pair rows,
## each linked to the one before by hash and the last to the view's checkpoint.
func _read_earlier_checkpoints(view: Dictionary) -> bool:
	var stage := int(view.checkpoint.get("stage_index", 0))
	# A reinstalled phone has no chapter bound until it takes the room: the view names it.
	var chapter := Registry.resolve(view)
	var chain: Array = []
	for offset in range(stage - 1):
		var row := await _pair_row(str(view.completed_pair_ids[offset]), Registry.definition(chapter))
		if row.is_empty(): return false
		chain.append(row.checkpoint)
	for index in range(chain.size()):
		var expected: String = Registry.initial_checkpoint(chapter).checkpoint_hash if index == 0 else chain[index - 1].checkpoint_hash
		if int(chain[index].get("stage_index", -1)) != index + 1 or chain[index].get("previous_checkpoint_hash") != expected: return _error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_35B4466C889C)
	if not chain.is_empty() and view.checkpoint.get("previous_checkpoint_hash") != chain[-1].checkpoint_hash: return _error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_35B4466C889C)
	_earlier_checkpoints = chain
	return true

## A pair row as the server keeps it, its shape checked only ({} on failure).
func _pair_row(pair_id: String, level: Dictionary) -> Dictionary:
	if not _pattern(pair_id, "^p[0-9]{1,2}-" + RoomStages.DIGIT + "$") or not RoomStages.within(int(pair_id.get_slice("-", 1)), level):
		_error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_C3C090053E04)
		return {}
	var response := await _request(HTTPClient.METHOD_GET, _room_path() + "/pairs/" + pair_id)
	if response.get("ignored", false): return {}
	if not response.get("ok", false):
		_network_error(response)
		return {}
	var pair: Variant = response.get("data")
	if not _pair_bounded(pair) or not pair is Dictionary or not _exact(pair, ["pair_id", "branch", "stage_index", "a", "b", "checkpoint"]) or not Typed.equal(pair.pair_id, pair_id) or not _range(pair.branch, 0, 31) or not RoomStages.within(pair.stage_index, level) or not pair.checkpoint is Dictionary or pair_id != "p%d-%d" % [int(pair.branch), int(pair.stage_index)] or Typed.as_int(pair.checkpoint.get("stage_index"), -1) != int(pair.stage_index) + 1:
		_error("invalid_pair", PlayerCopy.RELAY_ROOM_COORDINATOR_E6C7811105B3)
		return {}
	return pair

## Open turns fingerprints: sends back, from this phone's copies, the turns the
## partner's phone asked for (the view's open_turns.wanted, WIRE.md section 9).
## Best effort: a failure waits for the next poll and never stops play.
func _send_back_wanted(view: Variant) -> void:
	if not _open_view(view) or not view.open_turns.get("wanted") is Array or view.open_turns.wanted.is_empty() or _turns == null: return
	var turns: Array = []
	for wanted: Variant in view.open_turns.wanted:
		var found: Dictionary = _turns.find_turn(str(wanted))
		if not found.is_empty(): turns.append(found.record)
	var batches := OpenTurnStore.send_back_batches(turns)
	for batch: Array in batches:
		var sent := await _request(HTTPClient.METHOD_POST, _room_path() + "/turn-copies", {"schema_version": 1, "turns": batch})
		if not sent.get("ok", false): return

func _prepare_pending(operation: String, body: Dictionary) -> bool:
	var next := _state.duplicate(true)
	next.pending = {"operation": operation, "body": body.duplicate(true), "request_hash": _request_hash(operation, body), "origin": _room_now().duplicate(true), "held": false, "error_code": ""}
	if not _valid_pending(next.pending):
		return _error("invalid_pending", PlayerCopy.RELAY_ROOM_COORDINATOR_CF423F666E23)
	var saved := _persist(next)
	if saved:
		_retire_live()
	return saved


func _send_pending(recover_guest_join: bool = true) -> bool:
	if not _guard() or _state.pending.is_empty() or _state.pending.held:
		return false
	var response := await _request(HTTPClient.METHOD_POST, _room_path() + "/" + str(_state.pending.operation), _state.pending.body)
	if response.get("ignored", false):
		return false
	if not response.get("ok", false):
		if response.get("status") == 410 and response.get("code") == "replay_transferred" and recover_replay_operation.is_valid():
			var recovered := await _recover_transferred_pending()
			if recovered.get("ok", false): return _accept_sent(recovered)
			# The original request remains durable. Reconcile can send that exact
			# body after a definitive missing-receipt result; never rekey here.
			return _network_error(recovered)
		if str(response.get("code", "")) in FACE_PACK_REFUSALS.get(int(response.get("status", 0)), []) and _pending_pack_faces():
			return await _resend_without_pack_faces(response)
		_network_error(response, true)
		if recover_guest_join and int(response.get("status", 0)) == 409 and response.get("code") == "stale_revision" and _pending_guest_join_recovery():
			return await _recover_guest_join()
		return false
	return _accept_sent(response)

## A sent turn's receipt; once it is accepted, the face the turn carried is kept
## under its recording, with any faces that came beside the reply.
func _accept_sent(response: Dictionary) -> bool:
	var face := pending_reaction()
	var body: Variant = _state.pending.get("body") if not _state.pending.is_empty() else null
	var turn: bool = not _state.pending.is_empty() and _state.pending.get("operation") == "turns"
	var recording_hash := str(body.recording.get("recording_hash", "")) if body is Dictionary and body.get("recording") is Dictionary else ""
	var accepted := _accept_receipt(response.get("data"))
	if accepted:
		if not face.is_empty(): EndReactionStore.new().keep(recording_hash, face)
		if body is Dictionary and body.get("run_reactions") is Array: RunReactionStore.new().keep(recording_hash, body.run_reactions)
		_note_end_reactions(response)
		_note_partner_name(response)
		_note_partner_look(response)
		_note_packed(response)
		if turn and not recording_hash.is_empty() and own_turn_look_sink.is_valid(): own_turn_look_sink.call(recording_hash)
		# The turn's Pollen credit (rooms_api.gd takes it out of the reply), or none to claim later.
		if turn and not recording_hash.is_empty() and pollen_sink.is_valid(): pollen_sink.call(_room, recording_hash, response.get("pollen"), chapter_complete())
	return accepted

## The pending closing turn's checkpoint with its proof (an open turns body carries it flat).
func _pending_checkpoint() -> Dictionary:
	var body: Dictionary = _state.pending.body
	if body.checkpoint.has("proof") or not _open_view(_state.pending.origin): return body.checkpoint.duplicate(true)
	var derived := _derived_checkpoint(_state.pending.origin, body.recording)
	return derived.checkpoint.duplicate(true) if derived.get("valid", false) else body.checkpoint.duplicate(true)

## Open turns fingerprints: `recording` and every turn of `room`'s stage it
## plays over, kept on this phone. False when any cannot be.
func _keep_own_turns(room: Dictionary, recording: Dictionary) -> bool:
	if _turns == null: return false
	var stage := int(room.stage_index)
	for wanted: Variant in room.open_turns.turn_hashes:
		if not _turns.has_turn(stage, str(wanted)) and not (OpenTurnStore.full(room.open_turns.newest) and room.open_turns.newest.recording_hash == wanted and _turns.keep_turn(stage, room.open_turns.newest)): return false
	return _turns.keep_turn(stage, recording)

## Open turns fingerprints: the full turns an accepted room view carries (its
## newest, and a closing turn), kept before the view is, so the poll that
## acknowledges them never runs ahead of this phone's copy.
func _keep_view_turns(room: Dictionary) -> bool:
	if not _open_view(room) or _turns == null: return true
	var view: Dictionary = room.open_turns
	if OpenTurnStore.full(view.newest) and not _turns.keep_turn(int(room.stage_index), view.newest): return false
	var closing_stage := int(room.checkpoint.get("stage_index", 0)) - 1
	if OpenTurnStore.full(view.closing) and closing_stage >= 0 and not _turns.keep_turn(closing_stage, view.closing): return false
	# A finished room: its final checkpoint, for the run this phone posts (WIRE.md section 10).
	if Typed.equal(room.get("active_role"), "complete") and not _turns.keep_final(room.checkpoint): return false
	return true

## Whether the turn waiting to send carries a pack face, as its end reaction
## or in its run reactions.
func _pending_pack_faces() -> bool:
	if not _guard() or _state.pending.is_empty() or _state.pending.operation != "turns" or not _state.pending.body is Dictionary: return false
	var body: Dictionary = _state.pending.body
	if ReactionCatalog.is_paid_face(body.get("end_reaction")): return true
	return body.get("run_reactions") is Array and (body.run_reactions as Array).any(func(entry: Variant) -> bool: return entry is Dictionary and ReactionCatalog.is_paid_face(entry.get("id")))

## The server refused the turn for a pack face (FACE_PACK_REFUSALS: not owned,
## or a server that does not know it). Nothing was kept, so the same turn goes
## again at once without the pack faces: the recording, checkpoint and tries are unchanged, and a new key
## binds the new body, kept durably before it is sent. The turn is never lost
## to a face.
func _resend_without_pack_faces(refusal: Dictionary) -> bool:
	var rejected: Dictionary = _state.pending.duplicate(true)
	var body: Dictionary = rejected.body.duplicate(true)
	if ReactionCatalog.is_paid_face(body.get("end_reaction")): body.erase("end_reaction")
	if body.get("run_reactions") is Array:
		var kept: Array = (body.run_reactions as Array).filter(func(entry: Variant) -> bool: return not (entry is Dictionary and ReactionCatalog.is_paid_face(entry.get("id"))))
		if kept.is_empty(): body.erase("run_reactions")
		else: body.run_reactions = kept
	body.idempotency_key = _new_key()
	var next := _state.duplicate(true)
	next.pending = {"operation": "turns", "body": body, "request_hash": _request_hash("turns", body), "origin": rejected.origin.duplicate(true), "held": false, "error_code": ""}
	if body.idempotency_key == rejected.body.idempotency_key or not _valid_pending(next.pending) or not _persist(next):
		return _network_error(refusal, true)
	return await _send_pending()

func _recover_transferred_pending() -> Dictionary:
	if _replay_recovering or not _guard() or _state.pending.is_empty() or not recover_replay_operation.is_valid(): return {"ok": false, "code": "replay_transferred", "status": 410}
	var generation := _generation
	var request: Dictionary = _state.pending.duplicate(true)
	_replay_recovering = true
	var result: Dictionary = await recover_replay_operation.call(_room, str(request.body.idempotency_key), _valid_receipt.bind(request))
	if generation == _generation: _replay_recovering = false
	if generation != _generation or not _guard() or not Typed.same(request, _state.pending): return {"ok": false, "ignored": true, "code": "identity_changed"}
	return result


## Joining changes the initial room revision even if the host is already
## recording A. Only an ordinary first turn from before any friend was in can be
## made again over the room as it is after the join.
static func made_before_join(request: Dictionary, owner: String) -> bool:
	if request.is_empty() or request.operation != "turns": return false
	var origin: Dictionary = request.origin
	return request.body.base_revision == 0 and request.body.branch == 0 and request.body.recording.role == "a" and origin.revision == 0 and origin.branch == 0 and origin.stage_index == 0 and origin.host_id == owner and origin.guest_id == null and origin.active_player_id == owner and origin.active_role == "a" and origin.a_turn_id == null and origin.recording_a == null and origin.completed_pair_ids.is_empty()


func _pending_guest_join_recovery() -> bool:
	# An uncertain delivery must always keep its exact request and key.
	if not _guard() or read_only or _state.auth_required or _state.pending.is_empty():
		return false
	var request: Dictionary = _state.pending
	return request.held and request.error_code == "stale_revision" and made_before_join(request, _owner)


func _recover_guest_join() -> bool:
	if not _pending_guest_join_recovery(): return false
	var rejected: Dictionary = _state.pending.duplicate(true)
	var response := await _request(HTTPClient.METHOD_GET, _room_path())
	if response.get("ignored", false) or not _pending_guest_join_recovery() or not Typed.same(_state.pending, rejected): return false
	if not response.get("ok", false): return _network_error(response)
	var room: Variant = response.get("data")
	if not _valid_snapshot(room):
		_remote_hold = true
		return _error("invalid_snapshot", _refused_room())
	return rebase_on_join(room) and await _send_pending(false)


## Saves the first turn the server turned back as the new request `room` takes,
## its read just after the friend joined. For a room that is not open,
## services/unsent_turns.gd asks once the server has refused it.
func rebase_on_join(room: Dictionary) -> bool:
	if read_only or _busy != 0: return false
	var next := rebased_on_join(room)
	if next.is_empty() or not _persist(next): return false
	_remote_hold = false
	_gone = false
	return true


## The room's state with that new request, {} when more than the join changed. It saves nothing.
func rebased_on_join(room: Dictionary) -> Dictionary:
	if not _guard() or not made_before_join(_state.pending, _owner) or not _valid_snapshot(room) or room.revision != 1 or room.guest_id == null: return {}
	var rejected: Dictionary = _state.pending
	var joined: Dictionary = rejected.origin.duplicate(true)
	joined.revision = 1
	joined.guest_id = room.guest_id
	joined.updated_at = room.updated_at
	if not Typed.same(joined, room): return {}
	# A later refresh may already have verified a turn or fork while the held
	# request remained recoverable. An old join projection cannot roll it back.
	if not Typed.same(_state.snapshot, rejected.origin) and not Typed.same(_state.snapshot, room): return {}
	# Keep the rejected request intact until its replacement is durably written.
	# Recording bytes and gameplay context do not change; a new key binds the
	# new revision so later lost-response recovery can still retry exactly.
	var next := _state.duplicate(true)
	var body: Dictionary = rejected.body.duplicate(true)
	body.base_revision = 1
	body.idempotency_key = _new_key()
	if body.idempotency_key == rejected.body.idempotency_key: return {}
	next.snapshot = room.duplicate(true)
	next.pending = {"operation":"turns", "body":body, "request_hash":_request_hash("turns", body), "origin":room.duplicate(true), "held":false, "error_code":""}
	return next if _valid_pending(next.pending) else {}


func _accept_receipt(value: Variant) -> bool:
	if not finish_live_draft_save(): return false
	if not _guard() or _state.pending.is_empty() or not _bounded(value) or not value is Dictionary or not _exact(value, ["receipt", "room"]) or not _valid_receipt(value.get("receipt"), _state.pending):
		return _error("receipt_mismatch", PlayerCopy.RELAY_ROOM_COORDINATOR_F62B6C5636FD)
	if not _valid_snapshot(value.room):
		_remote_hold = true
		return _error("invalid_snapshot", PlayerCopy.RELAY_ROOM_COORDINATOR_84E284188722)
	if int(value.room.revision) < int(value.receipt.accepted_revision):
		return _error("receipt_mismatch", PlayerCopy.RELAY_ROOM_COORDINATOR_44F9E57FF773)
	var completed_chapter := ""
	var completed_count := 0
	var retired_proof: Dictionary = {}
	if _state.pending.operation == "turns" and _state.pending.body.recording.role == "b" and _state.pending.body.has("checkpoint"):
		# A receipt can arrive after a partner has already forked. Its exact
		# accepted native-verified B proof still earns the completed prefix.
		completed_chapter = Registry.resolve(_state.pending.origin)
		completed_count = int(_state.pending.body.checkpoint.stage_index)
		if int(value.room.branch) != int(_state.pending.origin.branch) or (not _state.snapshot.is_empty() and int(_state.snapshot.branch) != int(_state.pending.origin.branch)):
			retired_proof = {"owner": _owner, "epoch": _epoch, "origin": _state.pending.origin.duplicate(true), "receipt": value.receipt.duplicate(true),
				"pair": {"pair_id": value.receipt.pair_id, "branch": value.receipt.branch, "stage_index": value.receipt.stage_index,
					"a": _memory(_state.pending.origin).first.duplicate(true), "b": _state.pending.body.recording.duplicate(true), "checkpoint": _pending_checkpoint()}}
	var next := _state.duplicate(true)
	# A later response can confirm the old receipt without rolling back a newer
	# already-verified snapshot obtained by a previous refresh.
	if next.snapshot.is_empty() or int(value.room.revision) >= int(next.snapshot.revision):
		if not next.snapshot.is_empty() and int(value.room.revision) == int(next.snapshot.revision) and not Typed.same(_comparable(value.room), _comparable(next.snapshot)):
			return _error("snapshot_conflict", PlayerCopy.RELAY_ROOM_COORDINATOR_666CD1F2C6F9)
		next.snapshot = value.room.duplicate(true)
		if not _keep_view_turns(value.room): return _error("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C)
	next.last_receipt = value.receipt.duplicate(true)
	next.pending = {}
	next.draft = {}
	next.auth_required = false
	var saved := _persist(next)
	if saved:
		_retire_live()
		_draft_replay_verified = true
		_remote_hold = false
		_gone = false
		if not completed_chapter.is_empty(): Keepsakes.record_friend_prefix(completed_chapter, completed_count)
		# Keep already accepted evidence when the current room moved to a fork.
		# This auxiliary cache failure can never roll back the gameplay receipt.
		if not retired_proof.is_empty() and accepted_pair_cache.is_valid(): accepted_pair_cache.call(retired_proof)
	return saved


func _accept_snapshot(value: Variant) -> bool:
	if not finish_live_draft_save(): return false
	# A waiting phone polls the same room every few seconds. The stored snapshot
	# already passed full verification when it was accepted or loaded, so an
	# identical copy skips the checkpoint and recording re-simulation.
	var guarded := _guard()
	# Open turns: a closing turn acknowledged, or a want, changes the view without a new revision.
	var identical: bool = guarded and not _state.snapshot.is_empty() and Typed.same(_comparable(value), _comparable(_state.snapshot))
	if not guarded or (not identical and not _take_verified(value) and not _valid_snapshot(value)):
		# Open turns fingerprints: a view this phone cannot check yet for want of its own copies.
		if guarded and not _missing_turns.is_empty():
			_unproved = value.duplicate(true)
			return _error("turns_missing", PlayerCopy.OPEN_TURNS_MISSING)
		_remote_hold = true
		return _error("invalid_snapshot", _refused_room())
	_unproved = {}
	if not _state.snapshot.is_empty():
		if int(value.revision) < int(_state.snapshot.revision) or int(value.branch) < int(_state.snapshot.branch):
			return _error("stale_snapshot", PlayerCopy.RELAY_ROOM_COORDINATOR_FE7E854E465F)
		if int(value.revision) == int(_state.snapshot.revision) and not Typed.same(_comparable(value), _comparable(_state.snapshot)):
			return _error("snapshot_conflict", PlayerCopy.RELAY_ROOM_COORDINATOR_666CD1F2C6F9)
		# An identical GET confirms availability without producing another save
		# generation. Its stored copy passed full native verification and revision checks.
		# Auth recovery must persist; a receipt must separately resolve pending.
		if identical and not _state.auth_required:
			_remote_hold = false
			_gone = false
			_clear_error()
			return true
	var next := _state.duplicate(true)
	# A hard room that started again keeps no draft of the old run.
	if not next.draft.is_empty() and not _same_context(next.draft.origin, value) and value.get("hard") is Dictionary:
		next.draft = {}
	if not next.draft.is_empty() and not _same_context(next.draft.origin, value):
		if not _verify_saved_draft():
			return false
		_make_room_for_held(next)
		next.held_drafts.append(next.draft.duplicate(true))
		next.draft = {}
	next.snapshot = value.duplicate(true)
	next.auth_required = false
	if not _keep_view_turns(value): return _error("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C)
	var saved := _persist(next)
	if saved:
		_remote_hold = false
		_gone = false
	if saved and not _live_context.is_empty() and not _same_context(_live_context.origin, next.snapshot):
		_retire_live()
	return saved


func _request(method: int, path: String, body: Dictionary = {}, headers: PackedStringArray = PackedStringArray(), notes_only: bool = false) -> Dictionary:
	if not _guard() or read_only or _busy != 0:
		return {"ignored": true}
	_serial += 1
	var request_id := _serial
	var generation := _generation
	var owner := _owner
	var epoch := _epoch
	_busy = request_id
	if notes_only: _noting = request_id
	var request := {"method": method, "path": path, "body": body.duplicate(true), "owner_player_id": owner, "identity_epoch": epoch}
	if not headers.is_empty(): request["headers"] = headers
	var response: Variant = await _transport.call(request)
	if _busy == request_id:
		_busy = 0
	var identity := _current_identity()
	if generation != _generation or owner != _owner or epoch != _epoch:
		return {"ignored": true}
	if identity.is_empty() or identity.player_id != owner or int(identity.epoch) != epoch:
		invalidate_identity()
		return {"ignored": true}
	return response if response is Dictionary else {"ok": false, "status": 0, "code": "invalid_response"}


func _network_error(response: Dictionary, definitive_rejection: bool = false) -> bool:
	if not finish_live_draft_save(): return false
	if not _guard():
		return false
	var status := int(response.get("status", 0))
	var code := str(response.get("code", "connection_interrupted"))
	if not _token(code, -1, 80):
		code = "connection_interrupted"
	if _ordinary_room_gone(status, code) and not _state.pending.is_empty():
		return _settle_gone_room(code)
	var next := _state.duplicate(true)
	var changed := false
	if status == 401:
		_retire_live()
		next.auth_required = true
		changed = true
	# A failed lookup says nothing about whether an earlier POST was accepted.
	if definitive_rejection and refused_for_good(status, code) and not next.pending.is_empty():
		next.pending.held = true
		next.pending.error_code = code
		changed = true
	if changed and not _persist(next):
		return false
	var message := PlayerCopy.RELAY_ROOM_COORDINATOR_98C0DD025DA0
	if status == 401:
		message = PlayerCopy.RELAY_ROOM_COORDINATOR_F33051125010
	elif code == "v2_mutations_disabled":
		message = PlayerCopy.RELAY_ROOM_COORDINATOR_6B85BEE93D9C
	elif code == "host_unlock_required":
		message = PlayerCopy.ROOMS_API_93CCDC2D04DB
	elif code == "entitlement_unavailable":
		message = PlayerCopy.ROOMS_API_5E389F16D75A
	elif status == 429:
		# The wait the server asked for, for the next try (room_refresh_flow.gd).
		_last_refresh_result = {"status": status, "retry_after_ms": clampi(int(response.get("retry_after_ms", 0)), 0, 86400000), "terminal": false}
		message = RoomsApi.error_message(code, HTTPClient.METHOD_POST, "", status, int(response.get("retry_after_ms", 0))) + " " + PlayerCopy.ROOM_TURN_KEPT
	elif definitive_rejection and code in PlayerCopy.ERR_NEEDS_UPDATE:
		message = PlayerCopy.TURN_PHONE_NEEDS_UPDATE
	elif status in [409, 422] and RoomsApi.error_message(code) != PlayerCopy.ERR_UNKNOWN:
		# The server's own reason: a full room history, a friend who left, a finished run, an unfinished turn.
		message = RoomsApi.error_message(code, HTTPClient.METHOD_POST, "", status)
	elif status == 409:
		message = PlayerCopy.RELAY_ROOM_COORDINATOR_073A691CD782
	elif status >= 500 or (status == 0 and code == "connection_interrupted"):
		message = RoomsApi.error_message(code, HTTPClient.METHOD_POST, "", status, int(response.get("retry_after_ms", 0))) + " " + PlayerCopy.ROOM_TURN_KEPT
	elif _ordinary_room_gone(status, code):
		message = PlayerCopy.RELAY_ROOM_COORDINATOR_DEB2573FA986
	elif status in [404, 410]:
		# Something in the room was not found (a receipt, a memory): the room itself is still there.
		message = RoomsApi.error_message(code, HTTPClient.METHOD_GET, "", status)
	return _error(code, message)


## Whether this answer to a sent turn is the server's last word on it. A revoked
## credential, a rate limit or an outage says nothing about the turn, and
## restoring the host's access can admit the same exact request later.
static func refused_for_good(status: int, code: String) -> bool:
	return status >= 400 and status < 500 and status not in [401, 408, 429] and code != "host_unlock_required" and code not in PlayerCopy.ERR_RETRY_HELPS


## The server no longer has this room for this player: the other member closed
## it, an account was erased, or this player left it. Every request on the
## room answers this way from then on, so nothing sent here can be accepted.
static func _room_gone_response(status: int, code: String) -> bool:
	return (status == 404 and code == "room_not_found") or (status == 410 and code in ["room_deleted", "room_closed"])

## A gone-room answer: the room was closed, left or removed.
func _ordinary_room_gone(status: int, code: String) -> bool:
	return _room_gone_response(status, code)

## The phone keeps the MAX_HELD newest old turns of a room. One more lets the
## oldest go, so a room whose friend asked for many redos still takes its new
## state and still keeps a refused turn; a full list used to stop both.
static func _make_room_for_held(next: Dictionary) -> void:
	while next.held_drafts.size() >= MAX_HELD: next.held_drafts.pop_front()

## True once a turn this phone sent (or was about to send) found the room gone.
func room_gone() -> bool:
	return _guard() and _gone

## A turn sent to a gone room can never be accepted. It moves to the room's
## local history (still on this phone), so it no longer holds other rooms. The
## rehearsal draft and the rest of the journal stay exactly as they were.
func _settle_gone_room(code: String) -> bool:
	if _state.pending.is_empty(): return false
	var next := _state.duplicate(true)
	if next.pending.operation == "turns":
		_make_room_for_held(next)
		next.held_drafts.append({"origin": next.pending.origin.duplicate(true), "recording": next.pending.body.recording.duplicate(true)})
	next.pending = {}
	if not _persist(next): return false
	_gone = true
	_remote_hold = true
	_retire_live()
	return _error(code, PlayerCopy.ROOMS_API_A7ACF38988EE)

## Whether the room's file still holds something old this state left out (_without_outdated).
func leaves_old_out() -> bool:
	return _old_room_unkept

## Whether the room's file may be written over: always, but for one something
## old was left out of, which is copied first.
func _old_room_kept() -> bool:
	if _old_room_unkept and keep_old_room.is_valid() and keep_old_room.call(_scope): _old_room_unkept = false
	return not _old_room_unkept


func _persist(next: Dictionary, periodic: bool = false) -> bool:
	if not finish_live_draft_save(): return false
	if not _guard() or read_only or not _journal_bounded(next):
		return _error("storage_unavailable", PlayerCopy.RELAY_ROOM_COORDINATOR_66CFB3646B2C)
	if not _old_room_kept(): return _error("storage_write_failed", PlayerCopy.RELAY_ROOM_COORDINATOR_5DADE5ECBD15)
	if _ability_set == AbilityCatalog.BACK_ITEMS_SET: next[ABILITY_SET_KEY] = _ability_set
	if partner_personality != null: next[PERSONALITY_KEY] = partner_personality
	if periodic and _background_save.is_valid():
		_draft_write_generation = _generation
		_draft_write_next = next.duplicate(true)
		_draft_write_task = DraftWrite.new(_background_save, _scope, _draft_write_next)
		# Joined before this coordinator is freed: polled when done, or in
		# PREDELETE from its own fields (never through a self method there).
		_draft_writer = Thread.new()
		if _draft_writer.start(_draft_write_task.run) == OK: return true
		_draft_writer = null
		_draft_write_task = null
		_draft_write_next = {}
		_draft_write_generation = -1
		return _error("storage_write_failed", PlayerCopy.RELAY_ROOM_COORDINATOR_5DADE5ECBD15)
	var generation := _generation
	var result: Variant = _save.call(_scope, next.duplicate(true))
	if generation != _generation or not _guard():
		return false
	if not result is Dictionary or not result.get("ok", false):
		return _error("storage_write_failed", PlayerCopy.RELAY_ROOM_COORDINATOR_5DADE5ECBD15)
	_accept_persisted(next)
	return true


func _accept_persisted(next: Dictionary) -> void:
	_state = next.duplicate(true)
	_sync_chapter()
	_clear_error()
	if not _state.snapshot.is_empty() and not _state.auth_required and _state.snapshot.get("guest_id") != null:
		Keepsakes.record_friend_prefix(_chapter_key, int(_state.snapshot.stage_index))


## A saved room's keys: STATE_KEYS, the ability set only as the one later set, and a partner's personality only as a listed one.
static func state_shaped(value: Dictionary) -> bool:
	var keys := STATE_KEYS.duplicate()
	if value.has(ABILITY_SET_KEY):
		if not Typed.equal(value[ABILITY_SET_KEY], AbilityCatalog.BACK_ITEMS_SET): return false
		keys.append(ABILITY_SET_KEY)
	if value.has(PERSONALITY_KEY):
		if value[PERSONALITY_KEY] not in Personality.LIST: return false
		keys.append(PERSONALITY_KEY)
	return _exact(value, keys)


func _valid_state(value: Variant) -> bool:
	if not _journal_bounded(value) or not value is Dictionary or not state_shaped(value) or not Typed.equal(value.schema_version, 1) or not Typed.equal(value.api_version, 2) or not Typed.equal(value.owner_player_id, _owner) or not Typed.equal(value.room_id, _room) or not value.auth_required is bool:
		return false
	if not value.snapshot is Dictionary or (not value.snapshot.is_empty() and not _valid_snapshot(value.snapshot)) or not value.pending is Dictionary or (not value.pending.is_empty() and not _valid_pending(value.pending)):
		return false
	var candidate_chapter := Registry.resolve(value.snapshot)
	for evidence: Variant in [value.draft, value.pending]:
		if evidence is Dictionary and not evidence.is_empty() and Registry.resolve(evidence.get("origin")) != candidate_chapter:
			return false
	if not _valid_draft(value.draft) or not value.held_drafts is Array or value.held_drafts.size() > MAX_HELD:
		return false
	for held: Variant in value.held_drafts:
		if not _valid_draft(held) or held.is_empty() or Registry.resolve(held.origin) != candidate_chapter:
			return false
	return value.last_receipt is Dictionary and (value.last_receipt.is_empty() or _exact(value.last_receipt, RECEIPT_KEYS))


## Why a room read from the server is not taken: a turn in it is from before
## its level changed, or it is wrong in another way.
func _refused_room() -> String:
	return PlayerCopy.JOIN_BEFORE_UPDATE if _before_update else PlayerCopy.RELAY_ROOM_COORDINATOR_97B931D8DEE0


func _valid_snapshot(value: Variant) -> bool:
	_missing_turns = []
	_before_update = false
	if not _bounded(value) or not value is Dictionary:
		return false
	var chapter := Registry.resolve(value)
	var level := Registry.definition(chapter)
	var engine := Registry.simulation_script(chapter)
	var keys := SNAPSHOT_KEYS.duplicate()
	if value.has("invite_code"):
		keys.append("invite_code")
	# A hard room (services/hard_mode.gd) says so, and how its run has gone.
	if value.has("hard"):
		keys.append("hard")
		if not HardRoomClient.valid_view(value.hard, value): return false
	# A duel's room says so: its turns never use Forgiving catches (services/forgiving_catches.gd).
	if value.has("duel"):
		keys.append("duel")
		if not Typed.equal(value.duel, true): return false
	if value.has("simulation_version"):
		keys.append("simulation_version")
		if not Registry.plays(chapter, value.simulation_version): return false
	# Open turns (core/physical/open_turns.gd): exactly the chapters that play them say how far the stage has gone.
	var open: bool = OpenTurns.rules(int(value.get("simulation_version", level.get("simulation_version", 0))))
	if open:
		keys.append("open_turns")
		if not _valid_open_view(value.get("open_turns")): return false
	if not _exact(value, keys) or not Typed.equal(value.api_version, 2) or not Typed.equal(value.schema_version, 2) or chapter.is_empty() or (not _chapter_key.is_empty() and chapter != _chapter_key) or not Typed.equal(value.validation, "structural_client_replay_required") or not Typed.equal(value.room_id, _room):
		return false
	if not Typed.valid_id(value.host_id) or (value.guest_id != null and (not Typed.valid_id(value.guest_id) or value.guest_id == value.host_id)) or _owner not in [value.host_id, value.guest_id]:
		return false
	# A room's stage index runs to its chapter's stage count, which means complete.
	var stages := RoomStages.count(level)
	if not _range(value.revision, 0, 9007199254740991) or not _range(value.branch, 0, 31) or not _range(value.stage_index, 0, stages):
		return false
	var index := int(value.stage_index)
	# Open turns fingerprints: a flat checkpoint this phone has not proved yet is proved from its turns first.
	if open and value.checkpoint is Dictionary and not _learn_checkpoint(chapter, level, engine, value):
		return false
	if not value.checkpoint is Dictionary or not engine.verify_checkpoint(level, value.checkpoint).valid or value.checkpoint.stage_index != index:
		return false
	if not value.completed_pair_ids is Array or value.completed_pair_ids.size() != index or (index > 0 and value.guest_id == null):
		return false
	for offset in range(index):
		if not _pattern(value.completed_pair_ids[offset], "^p[0-9]{1,2}-%d$" % offset) or int(str(value.completed_pair_ids[offset]).substr(1).get_slice("-", 0)) > int(value.branch):
			return false
	for name: String in ["created_at", "updated_at", "invite_expires_at"]:
		if not value[name] is String or value[name].length() < 10 or value[name].length() > 40:
			return false
	if not Typed.equal(value.player_slot, ("p0" if Typed.equal(value.host_id, _owner) else "p1")) or (Typed.equal(value.host_id, _owner) and (not value.has("invite_code") or not _pattern(value.invite_code, "^[A-F0-9]{20}$"))) or (not Typed.equal(value.host_id, _owner) and value.has("invite_code")):
		return false
	if index == stages:
		return Typed.equal(value.stage_id, "") and Typed.equal(value.active_role, "complete") and value.first_player_id == null and value.active_player_id == null and value.a_turn_id == null and value.recording_a == null and (not open or (Typed.equal(value.open_turns.turn, 0) and value.open_turns.turn_hashes.is_empty() and value.open_turns.newest == null))
	var stage: Dictionary = level.stages[index]
	# Carry-over turns: a later stage starts with whoever did not close the one before (the checkpoint's next_first_slot).
	var first_slot := OpenTurnStore.first_slot(stage, value.checkpoint) if value.checkpoint is Dictionary else str(stage.first_player_slot)
	var first: Variant = value.host_id if first_slot == "p0" else value.guest_id
	var second: Variant = value.guest_id if first_slot == "p0" else value.host_id
	if not Typed.equal(value.stage_id, stage.id) or not Typed.equal(value.first_player_id, first):
		return false
	# Open turns: the stage's turns so far (WIRE.md section 4), each the next
	# pip's, each replaying over the one before, from this phone's copies.
	var hashes: Array = value.open_turns.turn_hashes if open else []
	if open and ((value.recording_a == null) != hashes.is_empty() or (value.open_turns.newest == null) != hashes.is_empty()): return false
	if open and not hashes.is_empty() and (not OpenTurnStore.fingerprint(value.recording_a) or value.recording_a.recording_hash != hashes[0] or value.open_turns.newest.recording_hash != hashes[-1]): return false
	var stage_turns: Array = []
	if open and not hashes.is_empty():
		var memory := _memory(value)
		if memory.first.is_empty():
			_missing_turns = memory.get("missing", [])
			return false
		stage_turns = memory.chain + [memory.prior]
	var opening: Variant = stage_turns[0] if open and not stage_turns.is_empty() else value.recording_a
	var passes: Array = stage_turns.slice(1) if open else []
	var turn := 1 if value.recording_a == null else 2 + passes.size()
	if open and (not Typed.equal(value.open_turns.turn, turn) or not Typed.equal(value.open_turns.cap, OpenTurns.cap(stage)) or turn > OpenTurns.cap(stage)): return false
	if value.recording_a == null:
		return value.a_turn_id == null and passes.is_empty() and Typed.equal(value.active_role, "a") and Typed.equal(value.active_player_id, first)
	if not value.recording_a is Dictionary or not Typed.equal(value.a_turn_id, "t%d-%d-a" % [int(value.branch), index]) or not Typed.equal(value.active_role, "b") or not Typed.equal(value.active_player_id, first if turn % 2 == 1 else second):
		return false
	if not Typed.equal(opening.get("simulation_version"), value.get("simulation_version", level.simulation_version)): return false
	var verified: Dictionary = _checked_turn(chapter, value.checkpoint, {}, opening)
	if not Typed.equal(opening.get("role"), "a") or not verified.valid or not verified.get("snapshot", {}).get("can_commit", false): return false
	if passes.is_empty(): return true
	# The latest pass's check replays every earlier pass as its memory, each required ready, so one check covers them all.
	for later: Variant in passes:
		if not later is Dictionary or not Typed.equal(later.get("role"), "b"): return false
	var turns: Array = [opening] + passes
	var checked: Dictionary = _checked_turn(chapter, value.checkpoint, turns[-2], turns[-1], turns.slice(0, turns.size() - 2))
	return checked.get("valid", false) and checked.get("ready", false)


## An open turns room's view (WIRE.md section 4, and its section 9 wants).
static func _valid_open_view(view: Variant) -> bool:
	if not view is Dictionary or not (_exact(view, OPEN_VIEW_KEYS) or _exact(view, OPEN_VIEW_KEYS + ["wanted"])): return false
	if not _range(view.turn, 0, OpenTurns.MAX_CAP) or not _range(view.cap, 0, OpenTurns.MAX_CAP) or not view.must_finish is bool or not _range(view.pass_bytes, 0, MAX_BYTES): return false
	if not _hashes(view.turn_hashes, OpenTurns.MAX_CAP) or (view.has("wanted") and not _hashes(view.wanted, 128)): return false
	return (view.newest == null or OpenTurnStore.full(view.newest)) and (view.closing == null or OpenTurnStore.full(view.closing))

static func _hashes(value: Variant, maximum: int) -> bool:
	return value is Array and value.size() <= maximum and value.all(func(item: Variant) -> bool: return _pattern(item, "^[a-f0-9]{64}$"))

## Open turns fingerprints: proves `room`'s flat checkpoint when this phone has
## not yet (its closing turn comes in the view, the rest from this phone's
## copies, the stage before by hash). A phone that lost its copies proves the
## room's earlier stages too, from the flat checkpoints recover_turns read from
## the pair rows. False with _missing_turns set when something is missing here.
func _learn_checkpoint(chapter: String, level: Dictionary, engine: Script, room: Dictionary) -> bool:
	var value: Dictionary = room.checkpoint
	if value.has("proof") or _turns == null or int(value.get("stage_index", 0)) < 1: return true
	var wanted := str(value.get("checkpoint_hash", ""))
	if not _turns.checkpoint(wanted).is_empty(): return true
	if KnownCheckpoints.known(wanted): return _turns.keep_checkpoint(value)
	var chain: Array = _earlier_checkpoints.filter(func(item: Dictionary) -> bool: return int(item.stage_index) < int(value.stage_index)) + [value]
	# A stage before this one never proved here, and its pair rows not read yet: recover_turns reads them first.
	if int(chain[0].stage_index) > 1 and _turns.previous(chapter, chain[0]).is_empty():
		_missing_turns = [EARLIER_STAGES]
		return false
	var learned: Dictionary = _turns.learn_chain(engine, level, chapter, chain, room.open_turns.get("closing"))
	if learned.valid: return true
	_before_update = learned.get("outdated", false)
	_missing_turns = learned.get("missing", [])
	return false

func _valid_draft(value: Variant) -> bool:
	return value is Dictionary and (value.is_empty() or (_exact(value, ["origin", "recording"]) and _valid_snapshot(value.origin) and _valid_recording(value.recording, value.origin)))


func _verify_recording(recording: Variant, origin: Dictionary) -> Dictionary:
	if not _bounded(recording) or not recording is Dictionary or origin.is_empty() or not Typed.equal(origin.active_player_id, _owner) or not Typed.equal(recording.get("role"), origin.active_role) or Typed.equal(origin.active_role, "complete"):
		return {"valid": false}
	var chapter := Registry.resolve(origin)
	if chapter.is_empty(): return {"valid": false}
	if not Typed.equal(recording.get("simulation_version"), origin.get("simulation_version", Registry.definition(chapter).simulation_version)): return {"valid": false}
	var memory := _memory(origin)
	return _checked_turn(chapter, origin.checkpoint, memory.prior, recording, memory.chain)


## engine.verify_recording(level, recording, checkpoint, prior) for this
## chapter, made once per exact inputs: a check is a pure replay, so the same
## inputs give the same answer. A valid one is kept (_proven_turns).
## `chain`: open turns only, the stage's turns before `prior`.
func _checked_turn(chapter: String, checkpoint: Dictionary, prior: Dictionary, recording: Dictionary, chain: Array = []) -> Dictionary:
	var key := _turn_key(chapter, checkpoint, prior, recording, chain)
	var known: Dictionary = _proven_turns.get(key, {})
	if not known.is_empty(): return known.checked.duplicate(true)
	var started := Time.get_ticks_usec()
	var checked: Dictionary = Registry.simulation_script(chapter).verify_recording(Registry.definition(chapter), recording, checkpoint, prior, chain) if not chain.is_empty() else Registry.simulation_script(chapter).verify_recording(Registry.definition(chapter), recording, checkpoint, prior)
	_note_check_time(Time.get_ticks_usec() - started, recording, prior)
	_remember_turn(key, checked, {})
	_before_update = checked.get("outdated", false)
	return checked


## engine.derive_checkpoint for a second turn from `origin`, made once per
## exact inputs, like _checked_turn.
func _derived_checkpoint(origin: Dictionary, recording: Dictionary) -> Dictionary:
	var chapter := Registry.resolve(origin)
	var memory := _memory(origin)
	var known: Dictionary = _proven_turns.get(_turn_key(chapter, origin.checkpoint, memory.prior, recording, memory.chain), {})
	if not known.get("derived", {}).is_empty(): return known.derived.duplicate(true)
	# Open turns: the passes between the first turn and this one are in the checkpoint too.
	var passes: Array = (memory.chain + [memory.prior]).slice(1)
	var derived: Dictionary = Registry.simulation_script(chapter).derive_checkpoint(Registry.definition(chapter), origin.checkpoint, memory.first, recording, passes) if not passes.is_empty() else Registry.simulation_script(chapter).derive_checkpoint(Registry.definition(chapter), origin.checkpoint, memory.first, recording)
	if not known.is_empty() and derived.get("valid", false): known.derived = derived.duplicate(true)
	return derived


## Every input a turn check reads: the chapter, its starting checkpoint, the
## partner's first turn ({} for none) and the turn, each by its whole content.
static func _turn_key(chapter: String, checkpoint: Dictionary, prior: Dictionary, recording: Dictionary, chain: Array = []) -> String:
	var parts := PackedStringArray([chapter, Canonical.digest(checkpoint), Canonical.digest(prior), Canonical.digest(recording)])
	if not chain.is_empty(): parts.append(Canonical.digest(chain))
	return "|".join(parts)


func _remember_turn(key: String, checked: Dictionary, derived: Dictionary) -> void:
	if not checked.get("valid", false): return
	_proven_turns.erase(key)
	_proven_turns[key] = {"checked": checked.duplicate(true), "derived": derived.duplicate(true) if derived.get("valid", false) else {}}
	while _proven_turns.size() > PROVEN_TURNS: _proven_turns.erase(_proven_turns.keys()[0])


func _note_check_time(usec: int, recording: Dictionary, prior: Dictionary) -> void:
	_last_check_usec = usec
	_last_check_ticks = int(recording.get("duration_ticks", 0)) + int(prior.get("duration_ticks", 0))


## A turn's replay check from this room's snapshot, and for a second turn the
## checkpoint after it, for a worker (run_turn_check): relay_preview starts it
## when the turn ends, and commit() runs it when nothing has. {} when it is made
## already, or when the turn is not this player's to save here (the checks that
## follow then say why). The job holds private copies only.
func turn_check_job(recording: Dictionary) -> Dictionary:
	if not _guard() or read_only or _state.auth_required or _room_now().is_empty() or recording.is_empty(): return {}
	var origin: Dictionary = _room_now()
	if not _bounded(recording) or not Typed.equal(origin.active_player_id, _owner) or not Typed.equal(recording.get("role"), origin.active_role) or Typed.equal(origin.active_role, "complete"): return {}
	var chapter := Registry.resolve(origin)
	if chapter.is_empty() or not Typed.equal(recording.get("simulation_version"), origin.get("simulation_version", Registry.definition(chapter).simulation_version)): return {}
	var memory := _memory(origin)
	var prior: Dictionary = memory.prior
	var key := _turn_key(chapter, origin.checkpoint, prior, recording, memory.chain)
	# Open turns: a pass derives no checkpoint.
	var second: bool = recording.role == "b" and recording.get("completed") != false
	var known: Dictionary = _proven_turns.get(key, {})
	if not known.is_empty() and (not second or not known.derived.is_empty()): return {}
	# The checkpoint's proofs are remembered across threads (the room's proof memo).
	return {"key": key, "family": Registry.simulation_script(chapter), "level": Registry.definition(chapter), "checkpoint": origin.checkpoint.duplicate(true),
		"prior": prior.duplicate(true), "chain": memory.chain.duplicate(true), "first": memory.first.duplicate(true),
		"recording": recording.duplicate(true), "second": second}


## The static worker that runs turn_check_job()'s job.
func turn_check_runner() -> Callable:
	return Callable(get_script(), "run_turn_check")


## The worker: the same verify_recording, and derive_checkpoint for a second
## turn, that this coordinator's checks make. Reads only the job.
static func run_turn_check(job: Dictionary) -> Dictionary:
	var started := Time.get_ticks_usec()
	var family: Script = job.family
	var chain: Array = job.get("chain", [])
	var checked: Dictionary = family.verify_recording(job.level, job.recording, job.checkpoint, job.prior, chain) if not chain.is_empty() else family.verify_recording(job.level, job.recording, job.checkpoint, job.prior)
	var derived: Dictionary = {}
	if job.second and checked.get("valid", false) and checked.get("snapshot", {}).get("can_commit", false):
		# Open turns: the turns between the first and this one go in its checkpoint.
		var passes: Array = (chain + [job.prior]).slice(1)
		derived = family.derive_checkpoint(job.level, job.checkpoint, job.first, job.recording, passes) if not passes.is_empty() else family.derive_checkpoint(job.level, job.checkpoint, job.prior, job.recording)
	return {"checked": checked, "derived": derived, "usec": Time.get_ticks_usec() - started}


## Keeps a worker's check while the room still stands where its job was made
## (a failed one is never kept). True when it does stand there.
func adopt_turn_check(job: Dictionary, result: Dictionary) -> bool:
	if job.is_empty() or not result.get("checked") is Dictionary or not _guard() or _room_now().is_empty(): return false
	var origin: Dictionary = _room_now()
	var memory := _memory(origin)
	var prior: Dictionary = memory.prior
	if _turn_key(Registry.resolve(origin), origin.checkpoint, prior, job.recording, memory.chain) != str(job.key): return false
	_note_check_time(int(result.get("usec", 0)), job.recording, prior)
	_remember_turn(str(job.key), result.checked, result.get("derived", {}) if result.get("derived") is Dictionary else {})
	return true


## The check relay_preview's review shows for `recording` from this room's
## snapshot: the same verify_recording it made before, made once.
func verify_turn(recording: Dictionary) -> Dictionary:
	if not _guard() or _room_now().is_empty() or Typed.equal(_room_now().active_role, "complete"): return {"valid": false}
	var origin: Dictionary = _room_now()
	var memory := _memory(origin)
	return _checked_turn(Registry.resolve(origin), origin.checkpoint, memory.prior, recording, memory.chain)


## How long checking this turn should take here (the last check's time per
## replayed tick, a second turn replaying its partner's too).
func expected_check_usec(recording: Dictionary) -> int:
	var prior: Variant = _state.get("snapshot", {}).get("recording_a")
	var ticks := int(recording.get("duration_ticks", 0)) + (int(prior.get("duration_ticks", 0)) if prior is Dictionary and recording.get("role") == "b" else 0)
	if _last_check_ticks > 0: return int(float(_last_check_usec) / _last_check_ticks * ticks)
	return ticks * CHECK_USEC_PER_TICK


func _valid_recording(recording: Variant, origin: Dictionary) -> bool:
	return bool(_verify_recording(recording, origin).get("valid", false))


func _valid_pending(value: Variant) -> bool:
	if not value is Dictionary or not _exact(value, ["operation", "body", "request_hash", "origin", "held", "error_code"]) or value.operation not in ["turns", "fork"] or not value.held is bool or not value.error_code is String or value.error_code.length() > 80 or not value.body is Dictionary or not _valid_snapshot(value.origin):
		return false
	var body: Dictionary = value.body
	var keys := ["base_revision", "idempotency_key", "branch", "recording"] if value.operation == "turns" else ["base_revision", "idempotency_key", "branch", "stage_index"]
	# Open turns: a pass is a later turn that does not finish the stage, so it carries no checkpoint.
	var passing: bool = Typed.equal(value.operation, "turns") and body.get("recording") is Dictionary and Typed.equal(body.recording.get("role"), "b") and Typed.equal(body.recording.get("completed"), false) and value.origin.get("open_turns") is Dictionary
	if Typed.equal(value.operation, "turns") and body.get("recording") is Dictionary and Typed.equal(body.recording.get("role"), "b") and not passing:
		keys.append("checkpoint")
	if Typed.equal(value.operation, "turns") and body.has("tries"):
		if not Typed.whole_number(body.tries) or int(body.tries) < 1 or int(body.tries) > TurnTries.MAX_TRIES: return false
		keys.append("tries")
	if Typed.equal(value.operation, "turns") and body.has("end_reaction"):
		if not EndReactionStore.is_face(body.end_reaction): return false
		keys.append("end_reaction")
	if Typed.equal(value.operation, "turns") and body.has("end_line"):
		if ChatLines.parse_code(body.end_line).is_empty(): return false
		keys.append("end_line")
	if Typed.equal(value.operation, "turns") and body.has("replaces"):
		if not _pattern(body.replaces, "^[a-f0-9]{64}$") or not body.get("recording") is Dictionary or not Typed.equal(body.recording.get("role"), "a"): return false
		keys.append("replaces")
	if Typed.equal(value.operation, "turns") and body.has("run_reactions"):
		if not body.recording is Dictionary or RunReactionTrack.parse(body.run_reactions, int(body.recording.get("duration_ticks", 0))).is_empty(): return false
		keys.append("run_reactions")
	if not _exact(body, keys) or not _token(body.idempotency_key, -1, 80) or body.idempotency_key.length() < 16 or not Typed.equal(body.base_revision, value.origin.revision) or not Typed.equal(body.branch, value.origin.branch) or not Typed.equal(value.request_hash, _request_hash(value.operation, body)):
		return false
	if value.operation == "fork":
		return RoomStages.within(body.stage_index, Registry.definition(Registry.resolve(value.origin))) and body.stage_index <= value.origin.stage_index and (body.stage_index < value.origin.stage_index or value.origin.a_turn_id != null)
	var checked := _verify_recording(body.recording, value.origin)
	if not checked.valid or not (checked.get("snapshot", {}).get("can_commit", false) or (passing and checked.get("ready", false))):
		return false
	if body.recording.role == "a" or passing:
		return true
	var derived: Dictionary = _derived_checkpoint(value.origin, body.recording)
	var expected: Dictionary = derived.get("checkpoint", {})
	return derived.valid and Typed.same(KnownCheckpoints.flat(expected) if _open_view(value.origin) else expected, body.checkpoint)


func _valid_receipt(value: Variant, request: Dictionary) -> bool:
	if not value is Dictionary or not _exact(value, RECEIPT_KEYS) or not Typed.equal(value.schema_version, 2) or not Typed.equal(value.room_id, _room) or not Typed.equal(value.idempotency_key, request.body.idempotency_key) or not Typed.equal(value.request_hash, request.request_hash) or not Typed.equal(value.operation, request.operation) or not Typed.equal(value.accepted_revision, int(request.body.base_revision) + 1):
		return false
	var branch := int(request.body.branch)
	var index := int(request.origin.stage_index)
	var expected_checkpoint: String = request.origin.checkpoint.checkpoint_hash
	if request.operation == "fork":
		branch += 1
		index = int(request.body.stage_index)
		var source: Dictionary = request.origin.checkpoint
		while int(source.stage_index) > index:
			source = _previous_checkpoint(Registry.resolve(request.origin), source)
			if source.is_empty(): return false
		expected_checkpoint = source.checkpoint_hash
		if value.turn_id != null or value.recording_hash != null or value.pair_id != null:
			return false
	else:
		var recording: Dictionary = request.body.recording
		# A replaced first turn goes back to the start of its stage on a new branch first.
		if request.body.has("replaces"): branch += 1
		# Open turns: a turn's id has its number's letter (a, b, c ...), the server's turnId.
		var letter := str(recording.role)
		var view: Variant = request.origin.get("open_turns")
		if view is Dictionary and _range(view.get("turn"), 1, OpenTurns.MAX_CAP): letter = OpenTurns.LETTERS[int(view.turn) - 1]
		if not Typed.equal(value.turn_id, "t%d-%d-%s" % [branch, index, letter]) or not Typed.equal(value.recording_hash, recording.recording_hash) or not Typed.equal(value.pair_id, ("p%d-%d" % [branch, index] if request.body.has("checkpoint") else null)):
			return false
		# Open turns: a pass closes no stage, so the room keeps its checkpoint.
		if request.body.has("checkpoint"):
			expected_checkpoint = request.body.checkpoint.checkpoint_hash
	return Typed.equal(value.branch, branch) and Typed.equal(value.stage_index, index) and Typed.equal(value.stage_id, Registry.definition(Registry.resolve(request.origin)).stages[index].id) and Typed.equal(value.checkpoint_hash, expected_checkpoint)


func _same_context(first: Dictionary, second: Dictionary) -> bool:
	for name: String in ["room_id", "branch", "stage_id", "definition_hash", "simulation_version", "active_role", "active_player_id"]:
		if first.get(name) != second.get(name):
			return false
	return Typed.same(first.checkpoint, second.checkpoint) and Typed.same(first.recording_a, second.recording_a) and Typed.same(_comparable(first).get("open_turns"), _comparable(second).get("open_turns"))


func _guard() -> bool:
	if _owner == "" or _state.is_empty():
		return false
	var identity := _current_identity()
	if identity.is_empty() or identity.player_id != _owner or int(identity.epoch) != _epoch:
		invalidate_identity()
		return false
	return true


func _current_identity() -> Dictionary:
	var value: Variant = _identity.call()
	if not value is Dictionary or value.get("ready") != true or not Typed.valid_id(value.get("player_id")) or not _range(value.get("epoch"), 0, 9007199254740991):
		return {}
	return {"player_id": value.player_id, "epoch": int(value.epoch)}


func _empty_state() -> Dictionary:
	return {"schema_version": 1, "api_version": 2, "owner_player_id": _owner, "room_id": _room, "snapshot": {}, "draft": {}, "held_drafts": [], "pending": {}, "last_receipt": {}, "auth_required": false}


func _retire_live() -> void:
	finish_live_draft_save()
	_live_simulation = null
	_live_context = {}


func _verify_saved_draft() -> bool:
	if _draft_replay_verified or _state.draft.is_empty():
		return true
	if not _valid_draft(_state.draft):
		return _hold("invalid_saved_rehearsal", PlayerCopy.RELAY_ROOM_COORDINATOR_2ACABC11D0D5)
	_draft_replay_verified = true
	return true


func _room_path() -> String:
	return "/v2/rooms/" + _room


func _new_key() -> String:
	return str(_keys.call()) if _keys.is_valid() else RoomsApi.new_key()


static func _request_hash(operation: String, body: Dictionary) -> String:
	var value := body.duplicate(true)
	value["operation"] = operation
	return Canonical.digest(value)


static func _bounded(value: Variant, bytes: int = 1048576) -> bool:
	return _bounded_nodes(value, bytes, 140000)


static func _pair_bounded(value: Variant) -> bool:
	return _bounded_nodes(value, MAX_PAIR_BYTES, MAX_PAIR_NODES)


static func _journal_bounded(value: Variant) -> bool:
	# Four retained drafts, one current draft and an unresolved B submission may
	# each include the same native proof. Comfort journals need more nodes; the
	# widest Turn of the Tide one is about 451k values and 4.25 MB. A chapter
	# with more stages gets its node cap from its own stage count: the widest
	# six-stage Lighthouse journal (every record in every nested proof widened
	# to 600 one-tick runs; test_lighthouse_v2_room) is about 295k values and
	# 2.85 MB, under its 420k values and the unchanged 8 MiB byte cap. Individual
	# proofs, old journals and the retained count stay fixed.
	var room: Variant = value.get("snapshot") if value is Dictionary else null
	var checkpoint: Variant = room.get("checkpoint") if room is Dictionary else null
	# A room omits its version when it plays its chapter's own pinned rules (9+).
	var chapter := Registry.resolve(room) if room is Dictionary else ""
	var level := Registry.definition(chapter)
	var rules: Variant = room.get("simulation_version", level.get("simulation_version")) if room is Dictionary else null
	var comfort: bool = Registry.plays(chapter, rules) and int(rules) >= 8 and checkpoint is Dictionary and _range(checkpoint.get("schema_version"),6,7)
	return _bounded_nodes(value, MAX_BYTES, COMFORT_JOURNAL_NODES if comfort else journal_nodes(level))

## The node cap of a non-comfort journal for this chapter definition.
static func journal_nodes(level: Dictionary) -> int:
	return JOURNAL_NODES_PER_TWO_STAGES * maxi(2, RoomStages.count(level)) / 2


static func _bounded_nodes(value: Variant, bytes: int, maximum_nodes: int) -> bool:
	var pending: Array = [{"value": value, "depth": 0}]
	var nodes := 0
	while not pending.is_empty():
		var item: Dictionary = pending.pop_back()
		nodes += 1
		if nodes > maximum_nodes or int(item.depth) > 24:
			return false
		var v: Variant = item.value
		if v is Dictionary:
			for key: Variant in v:
				if not key is String or key.length() > 80:
					return false
				pending.append({"value": v[key], "depth": int(item.depth) + 1, "key": key})
		elif v is Array:
			for child: Variant in v:
				pending.append({"value": child, "depth": int(item.depth) + 1})
		elif v is String:
			# A packed record's runs and checks are one string (core/v2/recording_codec.gd); the byte bound still holds.
			if v.length() > (RecordingCodec.MAX_PACKED_CHARS if item.get("key") == RecordingCodec.PACKED_KEY else 512):
				return false
		elif not (v == null or v is bool or _range(v, -9007199254740991, 9007199254740991)):
			return false
		if pending.size() > maximum_nodes:
			return false
	return JSON.stringify(value).to_utf8_buffer().size() <= bytes


static func _range(value: Variant, low: int, high: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) and value >= low and value <= high


static func _token(value: Variant, length: int = -1, maximum: int = 80) -> bool:
	if not value is String or value.is_empty() or value.length() > maximum or (length >= 0 and value.length() != length):
		return false
	for character: String in value:
		if character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-":
			return false
	return true


static func _pattern(value: Variant, expression: String) -> bool:
	if not value is String or value.length() > 80:
		return false
	var pattern := RegEx.new()
	return pattern.compile(expression) == OK and pattern.search(value) != null


static func _exact(value: Dictionary, keys: Array) -> bool:
	return value.size() == keys.size() and keys.all(func(key: String) -> bool: return value.has(key))


func _error(code: String, message: String) -> bool:
	last_code = code
	last_error = message
	return false


func _hold(code: String, message: String) -> bool:
	read_only = true
	return _error(code, message)


func _clear_error() -> void:
	last_error = ""
	last_code = ""

func observe_room_binding() -> Dictionary:
	# Identity only, including during a pending request or a read-only hold.
	# This observation never restores a journal or grants gameplay authority.
	var identity := _current_identity()
	if identity.is_empty() or identity.player_id != _owner or int(identity.epoch) != _epoch or not Typed.valid_id(_room): return {}
	return {"owner":_owner,"epoch":_epoch,"room_id":_room}

func observe_state() -> Dictionary:
	# Inspect only already-verified memory. Do not call _guard or replay a draft:
	# readiness must not invalidate, restore, write diagnostics or touch disk.
	if read_only or _busy != 0 or _draft_writer != null or _owner.is_empty() or _state.is_empty() or _state.auth_required: return {}
	var identity := _current_identity()
	if identity.is_empty() or identity.player_id != _owner or int(identity.epoch) != _epoch: return {}
	var saved_draft: Dictionary = {}
	var draft_ready: bool = _state.draft.is_empty() or _draft_replay_verified
	if draft_ready and not _state.draft.is_empty() and _same_context(_state.draft.origin,_state.snapshot):
		saved_draft = _state.draft.recording.duplicate(true)
	return {"snapshot":_state.snapshot.duplicate(true),"draft":saved_draft,
		"draft_ready":draft_ready,"pending":_state.pending.duplicate(true)}

func playback_context() -> Dictionary:
	# Pure observation of already-verified memory. Never restore a journal.
	var binding := observe_room_binding()
	if binding.is_empty() or _state.is_empty() or _state.auth_required or read_only: return {}
	var room: Dictionary = _state.snapshot
	# A finished room the server no longer answers for (replay_transferred, or gone) keeps its replays.
	if room.is_empty() or (_remote_hold and str(room.get("active_role", "")) != "complete"): return {}
	return {"binding":binding,"generation":_generation,
		"room":{"revision":room.revision,"branch":room.branch,"level_id":room.level_id,
			"level_version":room.level_version,"definition_hash":room.definition_hash,
			"simulation_version":room.get("simulation_version",_level.get("simulation_version")),
			"host_id":room.host_id,"guest_id":room.guest_id,"player_slot":room.player_slot,
			"checkpoint_hash":room.checkpoint.checkpoint_hash,
			"recording_hash":(room.open_turns.newest.get("recording_hash","") if room.open_turns.newest is Dictionary else "") if _open_view(room) else OpenTurns.memory(room).prior.get("recording_hash","")}}

func verify_room_snapshot(value: Variant) -> bool:
	# A navigation probe can use the complete native validator without accepting
	# a cache generation or changing the visible room.
	_verified = {}
	if not _guard() or read_only or not _valid_snapshot(value): return false
	_verified = {"context": _verify_context(), "value": (value as Dictionary).duplicate(true)}
	return true

## Everything _valid_snapshot reads besides the snapshot itself.
func _verify_context() -> Array:
	return [_generation, _owner, _epoch, _room, _chapter_key]

## Whether verify_room_snapshot just proved this exact snapshot here. Taken
## once: the proof is dropped whatever the answer.
func _take_verified(value: Variant) -> bool:
	var proven := _verified
	_verified = {}
	return not proven.is_empty() and value is Dictionary and proven.context == _verify_context() and proven.value == value

func accept_room_snapshot(value: Variant) -> bool:
	return _accept_snapshot(value)
