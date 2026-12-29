extends Node3D
const PlayerCopy = preload("res://presentation/player_copy.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
## An immutable, read-only view. This scene has no gameplay journal or commit API.
## It plays a room's verified parts from Replays, or, with `leaderboard_chapter`
## set, a leaderboard run (services/leaderboard_replay.gd).
signal closed
const Collection = preload("res://services/shared_replay_collection.gd")
const Registry = preload("res://services/chapter_registry.gd")
const SlotLooks = preload("res://presentation/slot_looks.gd")
const RoomStages = preload("res://services/room_stages.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const Strip = preload("res://presentation/reaction_photo_strip.gd")
const Session = preload("res://services/relay_online_session.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const Safety = preload("res://services/safety_client.gd")
const Soundscape = preload("res://services/soundscape.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")
## Where a tick's input meets a barrier, or a control its pip may not work.
const BarrierRefusals = preload("res://presentation/barrier_refusals.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const LoadProgress = preload("res://services/replay_load_progress.gd")
const LoadingBar = preload("res://presentation/replay_loading_bar.gd")
const ReplayDeck = preload("res://presentation/replay_deck.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const MemoryWait = preload("res://presentation/memory_wait.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
const TurnPaths = preload("res://presentation/kit/turn_paths.gd")
const Typed = preload("res://services/typed_values.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const COMPLETION_DURATION := 3.0
const RunReactionPlayer = preload("res://presentation/run_reaction_player.gd")
const RunReactionStore = preload("res://services/run_reaction_store.gd")
const ReplayChat = preload("res://presentation/replay_chat.gd")
const EndReactionScreen = preload("res://presentation/end_reaction_screen.gd")
## The wait at the end of the watched second turn: the doze and the ring.
var memory_wait := MemoryWait.new()
## Both turns' reactions made during the run (presentation/run_reaction_player.gd).
var run_player := RunReactionPlayer.new()
## Quick lines, and this room's typed ones kept on this phone (presentation/replay_chat.gd).
var replay_chat := ReplayChat.new()
## This stretch's turns whose end-of-turn reaction is to pop, by the tick it pops on.
var _ends: Dictionary = {}
var entry: Dictionary = {}
var sequence: Array = []
## Where in `sequence` it starts playing.
var start_part := 0
var _part_index := 0
## Open turns: the stretch of the part's stage being watched (_stretches),
## and the tick it ends on.
var _stretch := 0
var _end := 0
var _validation_worker: Thread
var _validation_progress := LoadProgress.new()
## What the check found besides valid or not: "outdated" for a part made before its level changed.
var _refusal: Dictionary = {}
var _loading_bar: VBoxContainer
## The stages that play, over the level (presentation/replay_deck.gd).
var deck: Control
var settings: Dictionary = {}
var identity: Callable
var api: Node
## The name this player gave the friend in the replay ("" when none); their
## spirit's badge shows it and the player's own spirit reads "You".
var friend_name := ""
var context_factory: RefCounted
## A leaderboard run of this chapter key, set before the view is added. Its parts
## name no room or player, so they are checked by replay alone, and the view
## offers no photos, no Report or block and no badges. Back leaves to the board.
var leaderboard_chapter := ""
## That run's reactions (services/leaderboard_replay.gd reactions); what this
## phone keeps stands in for any it lacks.
var board_reactions: Dictionary = {}
## This mode's words (_words_for), chosen once in _ready.
var _words: Dictionary = {}
var controls: CanvasLayer
var world: Node3D
var sim: RefCounted
var strip: Control
var soundscape: Node
var mode := "ready"
var running := false
var backgrounded := false
var cursor := 0
var _frames: Array = []
var _display_title := ""
var _binding: Dictionary = {}
var _photos: RefCounted
var _tick_time := 0.0
var _report_popup: CanvasLayer
## Main's toast (the report pop-up says it was received there); unset in a tool.
var toast: Callable
var completion_remaining := 0.0
var _paused_completion := false
## The bridges at the previous tick, for cues that name the bridge that opened.
var _sound_seen: Dictionary = {}
## The watched turn's refusal finder, as the chapter screen keeps one (_cues).
var _refusals := BarrierRefusals.new()

class ReadSession extends Session:
	var photo_targets: Array = []
	var photo_context_factory: RefCounted
	var local_replay_only := true
	func local_photo_key(_room: String, _turn: String, _hash_value: String) -> String: return ""
	func create_photo_controller(local_io: Callable, factory: RefCounted = null) -> RefCounted:
		var supplied: RefCounted = factory if factory != null else photo_context_factory
		if supplied == null: supplied = auxiliary_context_factory()
		var result: RefCounted
		if supplied == null: result = super.create_photo_controller(local_io)
		# The base session now supplies factories even for ordinary rooms. Wrap
		# every one before its request can bypass this scene's transport override.
		else: result = super.create_photo_controller(local_io, ReadFactory.new(self, supplied))
		result.local_replay_only = local_replay_only
		return result
	func transport(request: Dictionary) -> Dictionary:
		if request.get("method") == HTTPClient.METHOD_GET: return await super.transport(request)
		if not _ready() or request.get("owner_player_id") != _owner or request.get("identity_epoch") != _epoch:
			return {"ok": false, "status": 401, "code": "identity_changed"}
		if not _delivery_ack(request): return {"ok": false, "status": 403, "code": "read_only_replay"}
		# The photo controller calls this only after a verified durable local write.
		# A delivery receipt changes neither a photo nor a gameplay contribution.
		return await _call(request.method, request.path, request.body)
	func _delivery_ack(request: Dictionary) -> bool:
		var body: Variant = request.get("body")
		if request.get("method") != HTTPClient.METHOD_POST or not body is Dictionary or body.size() != 3 or not Collection.Coordinator._range(body.get("photo_revision"), 1, 1000000) or not Collection._hash(body.get("sha256")):
			return false
		for target: Dictionary in photo_targets:
			if request.get("path") == "/v2/rooms/" + str(target.room_id) + "/photos/" + str(target.turn_id) + "/ack" and body.get("recording_hash") == target.recording_hash: return true
		return false

class ReadTarget extends RefCounted:
	var _factory: RefCounted
	var _context: RefCounted
	func _init(factory: RefCounted, context: RefCounted) -> void:
		_factory = factory
		_context = context
	func current() -> bool:
		return _factory.current() and _context != null and _context.has_method("current") and _context.current()
	func request(value: Dictionary) -> Dictionary:
		var session: RefCounted = _factory.session()
		if not current() or session == null or not _context.has_method("request"): return _held()
		if value.get("method") != HTTPClient.METHOD_GET and not session._delivery_ack(value): return _held()
		# Strong context/factory locals survive view closure during transport.
		var context := _context
		var response: Dictionary = await context.request(value)
		return response if current() else _held()
	func _held() -> Dictionary:
		return {"ok": false, "ignored": true, "status": 403, "code": "read_only_replay"}

class ReadFactory extends RefCounted:
	var _source: RefCounted
	var _session: WeakRef
	var _generation := -1
	var _identity: Dictionary = {}
	func _init(session: RefCounted, source: RefCounted) -> void:
		_source = source
		_session = weakref(session)
		if session._ready():
			_generation = int(session._generation)
			_identity = session.photo_identity()
	func session() -> RefCounted: return _session.get_ref()
	func current() -> bool:
		var value: RefCounted = session()
		return value != null and _generation >= 0 and value._generation == _generation and value.photo_identity() == _identity and _source != null and _source.has_method("current") and _source.current()
	func for_room(room_id: String, purpose: String) -> RefCounted:
		if not current() or purpose != "photo" or not _source.has_method("for_room"): return null
		var context: Variant = _source.for_room(room_id, purpose)
		return ReadTarget.new(self, context) if context is RefCounted else null

func _ready() -> void:
	_words = _words_for(_board_run())
	_binding = identity.call() if identity.is_valid() else {}
	controls = Controls.new()
	controls.settings = settings.duplicate(true)
	add_child(controls)
	controls.pause_requested.connect(_pause)
	controls.finish_requested.connect(_pause)
	controls.skip_wait_requested.connect(_skip_replay)
	if sequence.is_empty(): sequence = [entry]
	if not _current() or sequence.size() > RoomStages.MAX_STAGES:
		_show_error(_unverified_text())
		return
	sequence = sequence.duplicate(true)
	mode = "loading"
	var card: VBoxContainer = controls.card(_words.loading, "")
	_loading_bar=LoadingBar.new()
	_loading_bar.reduced_motion=bool(settings.get("reduced_motion",false))
	card.add_child(_loading_bar)
	_loading_bar.update_progress(_validation_progress.snapshot())
	card.add_child(controls.button_for("back", _leave))
	# Joined in _process once it ends, or by the reaper after _exit_tree.
	Reaper.ensure()
	_validation_worker = Thread.new()
	var check := Callable(get_script(), "valid_board_sequence").bind(sequence, leaderboard_chapter, _validation_progress, _refusal) if _board_run() \
		else Callable(get_script(), "valid_sequence").bind(sequence, str(_binding.player_id), _validation_progress, _refusal)
	# The worker also loads the chapter's scripts, so the world is made without a load.
	var first: Variant = sequence[0] if not sequence.is_empty() else null
	var room: Variant = (first as Dictionary).get("room") if first is Dictionary else null
	var chapter := str((room as Dictionary).get("chapter_key", "")) if room is Dictionary else ""
	if _validation_worker.start(Callable(get_script(), "_primed_check").bind(check, chapter)) != OK:
		_validation_worker = null
		_show_error(_unverified_text())

func _prepare_replay() -> void:
	entry = sequence[0]
	_display_title = str(Collection.summary(entry).title)
	world = Registry.world_script(entry.room.chapter_key).new()
	world.reduced_motion = bool(settings.get("reduced_motion", false))
	world.big_change_shake = bool(settings.get("haptics", true))
	world.fold_over_frames = true
	add_child(world)
	GraphicsPolicy.apply(world, settings)
	var definition: Dictionary = Registry.definition(entry.room.chapter_key)
	world.load_level(definition)
	world.configure_camera_exploration(_camera_exploration_active, _camera_exploration_allowed)
	controls.watch_view(world)
	world.camera_exploration.frame_applied.connect(_position_replay_photos)
	soundscape = Soundscape.new()
	soundscape.configure(settings)
	add_child(soundscape)
	# A card or menu over the replay muffles its world.
	soundscape.muffle_under(controls)
	world.footstep.connect(func(spirit: String, surface: String): if running: soundscape.play_footstep(spirit, surface))
	world.hopped.connect(func(spirit: String, kind: String): if running: soundscape.play_hop(spirit, kind))
	world.reunion.connect(func(): if running: soundscape.play_reunion())
	soundscape.listen_to(world)
	memory_wait.world = world
	memory_wait.soundscape = soundscape
	memory_wait.reduced_motion = bool(settings.get("reduced_motion", false))
	memory_wait.present_state = func(state: Dictionary, immediate: bool) -> void: world.present(_labelled(state), immediate)
	run_player.world = world
	run_player.hud = controls.hud
	run_player.soundscape = soundscape
	run_player.settings = settings
	run_player.avoid = _chat_avoid
	memory_wait.skipped.connect(_hush)
	replay_chat.bubbles.world = world
	replay_chat.bubbles.hud = controls.hud
	replay_chat.bubbles.settings = settings
	replay_chat.bubbles.avoid = _chat_avoid
	_open_chat()
	if not _board_run():
		_photos = ReadSession.new(api, identity)
		_photos.photo_context_factory = context_factory
		_photos.photo_targets = Collection._verified_photo_turns(entry, _binding.player_id)
		strip = Strip.new()
		strip.configure(_photos)
		strip.report_requested.connect(_report_photo)
		controls.hud.add_child(strip)
		strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deck = ReplayDeck.attach(controls)
	deck.show_run(str(entry.room.chapter_key), sequence.map(func(part: Dictionary) -> int: return int(part.pair.stage_index)))
	deck.stage_chosen.connect(_go_to_stage)
	_start()

func _current() -> bool:
	return identity.is_valid() and _binding.get("ready", false) and identity.call() == _binding

func _board_run() -> bool:
	return not leaderboard_chapter.is_empty()

func _unverified_text() -> String:
	return PlayerCopy.REPLAY_BEFORE_UPDATE if _refusal.get("outdated", false) else _words.unverified

## The viewer's words for a room's replay, or for a leaderboard run.
static func _words_for(board: bool) -> Dictionary:
	if board: return {"loading": PlayerCopy.LEADERBOARD_REPLAY_TITLE, "hud": "LEADERBOARD RUN\n", "message": PlayerCopy.LEADERBOARD_REPLAY_MESSAGE,
		"paused": PlayerCopy.LEADERBOARD_REPLAY_PAUSED, "paused_body": PlayerCopy.LEADERBOARD_REPLAY_PAUSED_BODY, "done": PlayerCopy.LEADERBOARD_REPLAY_DONE, "done_body": PlayerCopy.LEADERBOARD_REPLAY_DONE_BODY,
		"unverified": PlayerCopy.LEADERBOARD_REPLAY_UNVERIFIED, "account_changed": PlayerCopy.LEADERBOARD_REPLAY_ACCOUNT_CHANGED, "error": PlayerCopy.LEADERBOARD_REPLAY_UNAVAILABLE}
	return {"loading": "Shared replay", "hud": "SHARED REPLAY\n", "message": PlayerCopy.SHARED_REPLAY_VIEW_C46191B0894B,
		"paused": PlayerCopy.SHARED_REPLAY_VIEW_91F0B52CD01E, "paused_body": PlayerCopy.SHARED_REPLAY_VIEW_6EE4245DCD7F, "done": PlayerCopy.SHARED_REPLAY_VIEW_DA1E512354C7, "done_body": PlayerCopy.SHARED_REPLAY_VIEW_8432676D063D,
		"unverified": PlayerCopy.SHARED_REPLAY_VIEW_1F82C26A6714, "account_changed": PlayerCopy.SHARED_REPLAY_VIEW_FBCF70672D83, "error": PlayerCopy.SHARED_REPLAY_VIEW_B81950FA86BB}

func _open_chat() -> void:
	replay_chat.open(str(_binding.get("player_id", "")), "" if _board_run() else str(entry.room.get("room_id", "")))

## What a chat bubble stays clear of.
func _chat_avoid() -> Array:
	var rects: Array = []
	for item: Control in [controls.timer_label, controls.chapter_label, controls.hint_label, controls.pause_button, controls.objective_panel, controls.turn_progress, controls.fast_forward_button, controls.skip_wait_button]:
		if is_instance_valid(item) and item.is_visible_in_tree(): rects.append(Rect2(item.global_position - controls.hud.global_position, item.size))
	return rects

## One part, or a chapter's parts in stage order from its first stage, each
## checkpoint nested in the next part's proof.
## Runs on the validation worker: loads chapter's scripts, then checks.
static func _primed_check(check: Callable, chapter: String) -> bool:
	Registry.prime(chapter)
	return check.call()

## `refusal` says "outdated" when a part was made before its level changed.
static func valid_sequence(values: Array, owner: String, progress: RefCounted = null, refusal: Dictionary = {}) -> bool:
	return _valid_parts(values, func(value: Variant) -> bool: return Collection.verify_entry(value, owner, refusal), progress)

## A leaderboard run: every stage of `chapter_key` from its first, each part
## replayed and nested in the next. Its parts carry only the chapter, never a
## room or a player.
static func valid_board_sequence(values: Array, chapter_key: String, progress: RefCounted = null, refusal: Dictionary = {}) -> bool:
	if values.size() != RoomStages.count(Registry.definition(chapter_key)): return false
	return _valid_parts(values, func(value: Variant) -> bool: return _valid_board_part(value, chapter_key, refusal), progress)

static func _valid_board_part(value: Variant, chapter_key: String, refusal: Dictionary) -> bool:
	if not value is Dictionary or value.size() != 3 or not Typed.equal(value.get("schema_version"), 1) or not Collection.Coordinator._pair_bounded(value): return false
	var room: Variant = value.get("room")
	var pair: Variant = value.get("pair")
	if not room is Dictionary or room.size() != 2 or room.get("family") != "chapter" or room.get("chapter_key") != chapter_key or not pair is Dictionary: return false
	if not pair.get("a") is Dictionary or not pair.get("b") is Dictionary or not Typed.equal(pair.a.get("role"), "a") or not Typed.equal(pair.b.get("role"), "b"): return false
	return Collection._verify_entry_proof(value, refusal)

static func _valid_parts(values: Array, verify: Callable, progress: RefCounted) -> bool:
	if values.is_empty() or values.size() > RoomStages.MAX_STAGES: return false
	if progress != null: progress.set_total(values.size()+1)
	for value: Variant in values:
		# A viewer that has left stops between parts.
		if progress != null and progress.cancelled(): return false
		if not verify.call(value): return false
		if progress != null: progress.advance()
	if values.size() == 1:
		if progress != null: progress.advance()
		return true
	var first: Dictionary = values[0]
	var valid: bool = first.room.family == "chapter" and values.size() <= RoomStages.count(Registry.definition(str(first.room.chapter_key)))
	for index in range(values.size()):
		if not valid: break
		var part: Dictionary = values[index]
		# The parts this phone keeps may begin after the first stage; none in between is missing.
		valid = part.room == first.room and int(part.pair.stage_index) == int(first.pair.stage_index) + index
		if valid and index > 0:
			var earlier: Dictionary = values[index - 1]
			valid = earlier.pair.branch <= part.pair.branch and Typed.same(earlier.pair.checkpoint, Registry.previous_checkpoint(first.room.chapter_key, part.pair.checkpoint))
	if valid and progress != null: progress.advance()
	return valid

func _start() -> void:
	_part_index = clampi(start_part, 0, sequence.size() - 1)
	# Only the first play starts there; Replay goes back to the first stage.
	start_part = 0
	_stretch = 0
	_start_part()

## A stage tapped in the deck: every part names where it starts, so it plays at once.
func _go_to_stage(stage: int) -> void:
	if mode not in ["replay", "bloom"] or backgrounded: return
	soundscape.stop_reunion()
	_part_index = stage - int(sequence[0].pair.stage_index)
	_stretch = 0
	_start_part()

func _start_part() -> void:
	if not _current(): identity_invalidated(); return
	entry = sequence[_part_index]
	_display_title = str(Collection.summary(entry).title)
	deck.mark(int(entry.pair.stage_index))
	if _photos != null: _photos.photo_targets = Collection._verified_photo_turns(entry, _binding.player_id)
	completion_remaining = 0.0
	_paused_completion = false
	var pair: Dictionary = entry.pair
	var turns: Array = OpenTurns.pair_turns(pair)
	var stretches := _stretches(turns)
	_stretch = clampi(_stretch, 0, stretches.size() - 1)
	var index := int(stretches[_stretch].turn)
	var memory: Dictionary = turns[index - 1]
	var watched: Dictionary = turns[index]
	# Each turn plays in the look it was played in (presentation/slot_looks.gd).
	if world.has_method("wear_slots"): world.wear_slots(SlotLooks.replay([memory, watched]))
	var engine: Script = Registry.simulation_script(entry.room.chapter_key)
	sim = engine.new()
	var definition := Registry.definition(entry.room.chapter_key)
	if not Registry.reset_simulation(sim, entry.room.chapter_key, definition, str(watched.stage_id), Registry.previous_checkpoint(entry.room.chapter_key, pair.checkpoint), memory, "b", watched, turns.slice(0, index - 1)):
		_show_error(sim.error); return
	world.show_stage(definition.stages[int(pair.stage_index)])
	if world.has_method("wants_turn_paths") and world.wants_turn_paths(): world.present_turn_paths(TurnPaths.of(sim, memory, turns.slice(0, index - 1)))
	_frames = engine.expand_recording_inputs(watched)
	_end = _frames.size() if int(stretches[_stretch].ticks) < 0 else mini(int(stretches[_stretch].ticks), _frames.size())
	# The same identities as the original turn, so its sounds match.
	soundscape.begin_turn(str(entry.room.chapter_key), str(watched.stage_id))
	_sound_seen = ChapterSoundMap.remember(sim.snapshot(), str(entry.room.chapter_key))
	_refusals.begin(str(entry.room.chapter_key), definition, sim.snapshot(), memory)
	sim.catch_assistance = bool(watched.get("catch_assistance", true))
	memory_wait.begin("b", OpenTurnStore.replay_ticks(memory, turns.slice(0, index - 1)), OpenTurnStore.carried(memory))
	memory_wait.begin_replay(_frames.slice(0, _end))
	# Both turns' reactions made during the run, at their ticks (a chapter's recordings name their spirit).
	run_player.begin()
	var tracks := RunReactionStore.new()
	run_player.play(watched, _track(tracks, watched))
	# Carry-over turns: the friend's turn goes on from where this one took it over.
	run_player.play(memory, _track(tracks, memory), "", int(watched.get(OpenTurns.HANDOFF_TICK, 0)))
	_plan_ends(turns, index, stretches)
	if _stretch == 0: _hush()
	replay_chat.begin(turns, index, int(pair.stage_index) == 0 and int(pair.get("branch", 0)) == 0)
	cursor = 0
	_tick_time = 0.0
	memory_wait.show(sim.snapshot(), true)
	_resume()

## The faces and chat lines still up over the pips go with their turn: it was skipped, or another one starts.
func _hush() -> void:
	run_player.clear()
	replay_chat.clear()

## A turn's reactions made during the run.
func _track(kept: RunReactionStore, turn: Dictionary) -> Array:
	var recording_hash := str(turn.get("recording_hash", ""))
	var sent: Array = Typed.as_dict(board_reactions.get("tracks")).get(recording_hash, [])
	return sent if not sent.is_empty() else kept.track(recording_hash)

## Each turn's end-of-turn reaction pops where that turn ends on this stretch's
## clock, or at the stretch's end when the stage finished before it did.
func _plan_ends(turns: Array, index: int, stretches: Array) -> void:
	_ends = {}
	for part: Array in ReplayChat.stretch_turns(turns, index):
		var turn: Dictionary = turns[part[0]]
		var at := int(turn.get("duration_ticks", 0)) - int(part[1])
		if at <= 0: continue
		# The watched turn taken over before its end goes on in the next stretch.
		if part[0] == index and at > _end and _stretch + 1 < stretches.size() and OpenTurnStore.carried(turns[int(stretches[_stretch + 1].turn)]): continue
		at = mini(at, _end)
		if not _ends.has(at): _ends[at] = []
		_ends[at].append(turn)

## The reactions of the turns ending on `tick`, as a chapter screen's replay pops
## them; how long to hold so they are seen, 0 for none.
func _pop_ends(tick: int) -> float:
	if not _ends.has(tick): return 0.0
	return EndReactionScreen.pop_replay({"available": true, "world": world, "hud": controls.hud, "settings": settings, "soundscape": soundscape,
		"chapter_key": entry.room.chapter_key, "definition": Registry.definition(entry.room.chapter_key), "faces": board_reactions.get("faces", {})}, _ends[tick])

## What a stage plays, in order: carry-over turns straight through their
## shared timeline (OpenTurnStore.timeline); before them each later turn whole
## over the one before, so every pass shows (b over a before open turns).
static func _stretches(turns: Array) -> Array:
	var stretches := OpenTurnStore.timeline(turns)
	if stretches.is_empty():
		for index in range(1, turns.size()): stretches.append({"turn": index, "ticks": -1})
	return stretches

## Badges by who each spirit is, from this player's side of the room.
func _labelled(state: Dictionary) -> Dictionary:
	var room: Dictionary = entry.get("room", {})
	var me := str(_binding.get("player_id", ""))
	var slot := "p0" if me == str(room.get("host_id", "")) else "p1" if me == str(room.get("guest_id", "")) else ""
	return Badges.viewer_labels(state, slot, friend_name)

## Shows photos that reached this phone's library while the replay plays.
func refresh_photos() -> void:
	if running and is_instance_valid(strip) and _current(): strip.show_turns(_photos.photo_targets)

func _resume() -> void:
	if not _current(): identity_invalidated(); return
	mode = "bloom" if _paused_completion else "replay"
	running = not _paused_completion
	controls.show_play()
	_update_hud()
	if is_instance_valid(strip): strip.show_turns(_photos.photo_targets)

func _physics_process(delta: float) -> void:
	if not running or backgrounded or not _current(): return
	# Skip to end and Hold to fast-forward go a step every physics tick; plain play keeps its 30 a second.
	if memory_wait.skipping or controls.fast_forward_held():
		_tick_time = 0.0
		_step()
		return
	_tick_time += delta
	while _tick_time >= 1.0 / 30.0 and running:
		_tick_time -= 1.0 / 30.0
		if cursor >= _end: _finished(); break
		_step()

## One step of the replay: Skip to end, Hold to fast-forward or one ordinary tick,
## through the same stepper as a wait and the chapter screen's replay
## (MemoryWait.playback_tick). A skip steps the recorded inputs silently.
func _step() -> void:
	var skipped := memory_wait.skipping
	var sounds := func(state: Dictionary) -> Dictionary: return _cues(_refusals.annotate(state, memory_wait.playback_input()))
	var reached: Dictionary = memory_wait.playback_tick(sim, sounds, _advance, controls.fast_forward_held(), _replaying_now, false)
	if not reached.is_empty(): _update_hud(reached)
	# A skip can end the turn's run inside its silent ticks.
	if running and mode == "replay" and cursor < _end and skipped and bool(sim.get("finished")): cursor = _end
	if running and mode == "replay" and cursor >= _end: _finished()

## One tick by its recorded input, the cursor where a skip left the simulation.
func _advance(_input: Dictionary) -> void:
	cursor = int(sim.get("tick"))
	if cursor >= _end: return
	var input: Dictionary = _frames[cursor]
	var snapshot: Dictionary = _refusals.annotate(sim.step(input), input)
	cursor += 1
	memory_wait.step(snapshot, _cues(snapshot), false)
	run_player.step(int(snapshot.get("tick", cursor)))
	# Skip to end passes the lines by, rather than popping each in one frame.
	if not memory_wait.skipping:
		replay_chat.note(snapshot)
		# Ends on the stretch's last tick wait for _finished, which holds on them.
		if cursor < _end: _pop_ends(cursor)
	_update_hud(snapshot)

func _replaying_now() -> bool:
	return running and mode == "replay" and not backgrounded

## Skip to end (the controls' button): the rest of the replay goes by.
func _skip_replay() -> void:
	if not _replaying_now() or not memory_wait.replaying(): return
	memory_wait.skipping = true
	_update_hud()

## The watched turn's cues, as its chapter screen plays them; never haptics.
## `snapshot` is the tick's, already marked with its pushes into barriers.
func _cues(snapshot: Dictionary) -> Dictionary:
	return ChapterSoundMap.cues(str(entry.room.chapter_key), snapshot, _sound_seen)

func _update_hud(snapshot: Dictionary = {}) -> void:
	var state: Dictionary = (sim.snapshot() if snapshot.is_empty() else snapshot).duplicate()
	state.context_action = {"label": "Replay", "enabled": false}
	state.message = _words.message
	# The stick's spot shows the replay being watched, filling toward its end.
	# Fast-forward and Skip to end beside the wait row; the stick's spot shows the replay filling toward its end.
	if mode == "replay": controls.show_playback(PlayerCopy.REPLAY_WATCHING, memory_wait.replay_ratio(), memory_wait.skipping)
	else: controls.hide_memory_wait()
	controls.update_state(_words.hud + _display_title, float(_end - cursor) / 30.0, state, mode == "replay")
	controls.action_button.hide()
	controls.finish_button.hide()
	deck.set_on(mode in ["replay", "bloom"])

func _pause() -> void:
	if not running and mode != "bloom": return
	_paused_completion = mode == "bloom"
	running = false
	mode = "paused"
	if is_instance_valid(strip):
		strip.clear()
	var card: VBoxContainer = controls.card(_words.paused, _words.paused_body)
	card.add_child(controls.button_for("resume", _resume))
	card.add_child(controls.button_for("replay", _start))
	if not _board_run(): controls.card_report(_open_report)
	card.add_child(controls.button_for("back", _leave))

## The next part of the replay goes on skipping when Skip to end is under way.
func _start_part_skipping() -> void:
	var skipping := memory_wait.skipping
	_start_part()
	memory_wait.skipping = skipping

func _finished() -> void:
	running = false
	# Skip to end passes the stretches by, but the run's last reactions still show.
	var last := _part_index + 1 >= sequence.size() and _stretch + 1 >= _stretches(OpenTurns.pair_turns(entry.pair)).size()
	var hold := _pop_ends(_end) if last or not memory_wait.skipping else 0.0
	if sim.snapshot().get("complete", false):
		mode = "bloom"
		completion_remaining = COMPLETION_DURATION
	elif hold > 0.0:
		# Held still on the bubbles, as a bloom is (pause and resume alike).
		mode = "bloom"
		completion_remaining = hold
	else:
		_show_finished()

func _show_finished() -> void:
	# Open turns: the stage's next stretch first, then the next stage.
	if _stretch + 1 < _stretches(OpenTurns.pair_turns(entry.pair)).size():
		_stretch += 1
		_start_part_skipping()
		return
	if _part_index + 1 < sequence.size():
		_part_index += 1
		_stretch = 0
		_start_part_skipping()
		return
	running = false
	mode = "complete"
	if is_instance_valid(strip): strip.clear()
	var card: VBoxContainer = controls.card(_words.done, _words.done_body)
	card.add_child(controls.button_for("replay", _start))
	if not _board_run(): card.add_child(controls.button(PlayerCopy.REPORT_OR_BLOCK, _open_report))
	card.add_child(controls.button_for("back", _leave))

func _process(delta: float) -> void:
	if is_instance_valid(world): world.set_process(not backgrounded and mode in ["replay", "bloom"])
	PlaybackPace.hold(world, mode in ["paused", "safety"])
	if not backgrounded and mode in ["replay", "bloom"]: memory_wait.advance(delta)
	if not _current():
		if mode != "error": identity_invalidated()
		return
	if mode == "loading" and _validation_worker != null:
		if is_instance_valid(_loading_bar): _loading_bar.update_progress(_validation_progress.snapshot())
		if _validation_worker.is_alive(): return
		var valid: bool = _validation_worker.wait_to_finish()
		_validation_worker = null
		if not valid:
			_show_error(_unverified_text())
			return
		mode="preparing"
		if is_instance_valid(_loading_bar): _loading_bar.update_progress({"phase":"preparing"})
		return
	if mode == "preparing":
		_prepare_replay()
	_position_replay_photos()
	# The bloom's time runs from the goal's ring, which a wait holds to the wake.
	if mode == "bloom" and not backgrounded and not memory_wait.ring_pending():
		completion_remaining = maxf(0.0, completion_remaining - delta)
		if completion_remaining == 0.0: _show_finished()

func _position_replay_photos() -> void:
	if not is_instance_valid(strip): return
	if not running or backgrounded: strip.hide(); return
	strip.show()
	var inverse: Transform2D = strip.get_global_transform_with_canvas().affine_inverse()
	var exclusions: Array[Rect2] = []
	for item: Control in [controls.timer_label, controls.chapter_label, controls.hint_label, controls.pause_button, controls.objective_panel, controls.turn_progress]:
		if item.is_visible_in_tree(): exclusions.append(inverse * item.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, item.size))
	strip.position_over_spirits(world.camera, world.actors, Rect2(Vector2.ZERO, strip.size), exclusions)

func identity_invalidated() -> void:
	running = false
	if _photos != null: _photos.invalidate_identity()
	if is_instance_valid(strip): strip.clear()
	_show_error(_words.account_changed)

func _show_error(message: String) -> void:
	running = false
	mode = "error"
	var card: VBoxContainer = controls.card(_words.error, message)
	card.add_child(controls.button_for("back", _leave))

func _leave() -> void:
	running = false
	if is_instance_valid(strip): strip.clear()
	if _photos != null: _photos.invalidate_identity()
	closed.emit()

func _exit_tree() -> void:
	# Leaving during a slow check never holds this frame: the check is asked to
	# stop and the shared reaper joins its worker once it ends.
	if _validation_worker != null:
		_validation_progress.cancel()
		Reaper.adopt(_validation_worker)
		_validation_worker = null
	if is_instance_valid(strip): strip.clear()
	if _photos != null: _photos.invalidate_identity()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		# Closing emits synchronously and may reveal Main's return menu before
		# this same event reaches it. Consume the viewer's action first.
		get_viewport().set_input_as_handled()
		_pause() if running or mode == "bloom" else _leave()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not BackLayers.reaches(self): return
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(_report_popup): return
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		backgrounded = true
		if running or mode == "bloom": _pause()
		if is_instance_valid(soundscape): soundscape.set_backgrounded(true)
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		backgrounded = false
		if is_instance_valid(soundscape): soundscape.set_backgrounded(false)
	elif what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		_pause() if running or mode == "bloom" else _leave()

func _report_photo(reference: Dictionary) -> void:
	_open_report(reference.photo.duplicate(true))

## Report on the card (or on a photo): the shared report pop-up over the replay.
func _open_report(photo: Variant = null) -> void:
	if not _current() or is_instance_valid(_report_popup) or _board_run(): return
	var peer: String = entry.room.guest_id if entry.room.host_id == _binding.player_id else entry.room.host_id
	var target := {"name": friend_name, "client": Safety.new(api, identity, null, Callable(), context_factory), "room": {"room_family": "relay", "room_id": entry.room.room_id, "peer_id": peer, "photos": []}}
	if photo is Dictionary: target["photo"] = photo
	running = false
	mode = "safety"
	if is_instance_valid(strip): strip.clear()
	controls.visible = false
	_report_popup = ReportPopup.open(self, target, toast, _close_report)

func _close_report() -> void:
	_report_popup = null
	# A block made just now takes the partner's typed lines out of this replay too.
	replay_chat.clear()
	_open_chat()
	var turns: Array = OpenTurns.pair_turns(entry.pair)
	replay_chat.begin(turns, int(_stretches(turns)[_stretch].turn), int(entry.pair.stage_index) == 0 and int(entry.pair.get("branch", 0)) == 0)
	controls.visible = true
	running = true
	_pause()

func _camera_exploration_active() -> bool:
	return not backgrounded and mode in ["replay", "bloom", "complete"] and controls.visible and not controls.overlay.visible

func _camera_exploration_allowed(point: Vector2) -> bool:
	return not world.CameraExploration.ui_blocks(controls, point)
