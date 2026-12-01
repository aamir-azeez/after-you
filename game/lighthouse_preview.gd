extends Node3D
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const SoloReplayLaunch = preload("res://services/solo_replay_launch.gd")
## Offline rehearsal for the authored Lighthouse. Accepted input remains immutable.

const Catalog = preload("res://core/lighthouse/stage_catalog.gd")
const Simulation = preload("res://core/lighthouse/borrowed_light.gd")
const Journey = preload("res://services/lighthouse_journey.gd")
const Loader = preload("res://services/lighthouse_loader.gd")
const World = preload("res://presentation/lighthouse_world.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const LighthouseHud = preload("res://presentation/lighthouse_hud.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")
const LocalSave = preload("res://services/local_save.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Soundscape = preload("res://services/soundscape.gd")
const Purchases = preload("res://services/purchases.gd")
const TesterSwitches = preload("res://services/tester_switches.gd")
const TesterAccess = preload("res://services/tester_access.gd")
const MemoryWait = preload("res://presentation/memory_wait.gd")
const ScreenSwitch = preload("res://services/screen_switch.gd")
const Registry = preload("res://services/chapter_registry.gd")
const SlotLooks = preload("res://presentation/slot_looks.gd")
const SOUND_CHAPTER := "sleeping-lighthouse@1"

var journey: RefCounted = Journey.new()
var sim: RefCounted
var world: Node3D
var controls: CanvasLayer
var soundscape: Node
## The wait for the earlier memory at the end of a second turn.
var memory_wait := MemoryWait.new()
## After the memory ends, the card (or the next replay) waits for the ring and
## then this long, so the player sees the bell ring and the spirits celebrate.
const AFTER_RING_SECONDS := 1.0
var _after_ring: Callable
var _after_ring_left := 0.0
var _sound_bridges: Dictionary = {}
var settings: Dictionary = {}
var checkpoint: Dictionary = {}
var history: Array = []
var prior: Dictionary = {}
var role := "a"
var stage: Dictionary = {}
var running := false
var backgrounded := false
var _retry_cancel: Callable
var mode := "ready"
var action_pressed := false
var review: Dictionary = {}
var replay_frames: Array = []
var replay_cursor := 0
var collection_index := -1
var _replay_collection: Array = []
var moment_replay := false
var _loader: RefCounted = Loader.new()
var _leave_after_load := false
var _loading_label: Label
var _loading_time := 0.0
var _collection_snapshot: Dictionary = {}
# An injected service exercises Android admission in desktop tests. The ordinary
# desktop scene remains a development renderer; Android never skips admission.
var tester_access_factory: Callable
var _tester_access: Node
var _tester_admitted := false
var _tester_checking := false
var _tester_generation := 0
var _api_base_url := ""
var purchase_service_factory: Callable
var _purchases: Node
var _purchase_gate := false
var _access_granted := true
var _access_request := ""
var _access_deadline := 0
var _access_return_mode := "ready"
var _paused_mode := "play"
## Where Back from the chapter letter goes.
var _letter_back := Callable()
var _journal_started := false
var _access_force_refresh := false
var _solo_replay_only := false
var _solo_replay_context: Dictionary = {}
var _solo_replay_context_error := false

func _ready() -> void:
	# Only an open Main made as a solo replay reads the context.
	var injected := SoloReplayLaunch.consume(solo_replay_rules()) if SoloReplayLaunch.claim(false) else {"status": "none"}
	if injected.get("status") == "error":
		_solo_replay_context_error = true
	elif injected.get("status") == "consumed":
		_solo_replay_only = true
		_solo_replay_context = injected.context
		_replay_collection = _solo_replay_context.accepted_pairs.duplicate(true)
		collection_index = int(_solo_replay_context.get("start_stage_index", _solo_replay_context.selected_stage_index))
	if settings.is_empty():
		var saved := LocalSave.new()
		saved.load_data()
		settings = saved.data.settings.duplicate(true)
	soundscape = Soundscape.new()
	soundscape.configure(settings)
	# The pause card holds the world still: its water and calls hush meanwhile.
	soundscape.quiet_while = func() -> bool: return mode == "paused"
	add_child(soundscape)
	world = World.new()
	world.fold_over_frames = true
	add_child(world)
	GraphicsPolicy.apply(world, settings)
	world.footstep.connect(func(spirit: String):
		if running and mode in ["play", "replay"]: soundscape.play_footstep(spirit))
	world.reunion.connect(func():
		if running and mode in ["play", "replay"]: soundscape.play_reunion())
	# A big change buzzes only in the player's own turn (theirs or their memory's).
	world.big_change_haptic = func(duration_ms: int, amplitude: float) -> void:
		if running and mode == "play": soundscape.haptic(duration_ms, amplitude)
	soundscape.listen_to(world)
	world.reduced_motion = bool(settings.get("reduced_motion", false))
	world.big_change_shake = bool(settings.get("haptics", true))
	# Both solo pips are the player's, in their look, on every stage this world builds.
	world.wear_slots(SlotLooks.solo())
	controls = Controls.new()
	controls.settings = settings.duplicate(true)
	add_child(controls)
	controls.pause_requested.connect(_pause)
	controls.letter_requested.connect(_show_chapter_letter)
	controls.offer_letter(SOUND_CHAPTER)
	controls.action_requested.connect(func(): action_pressed = true)
	controls.finish_requested.connect(_finish)
	controls.skip_wait_requested.connect(_skip_memory_wait)
	world.configure_camera_exploration(_camera_exploration_active, _camera_exploration_allowed)
	controls.watch_view(world)
	get_tree().auto_accept_quit = false
	_purchase_gate = PlatformSupport.store_gated() or purchase_service_factory.is_valid() or tester_access_factory.is_valid()
	_access_granted = not _purchase_gate
	if PlatformSupport.store_gated() or tester_access_factory.is_valid():
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string("res://app_config.json")) == OK and parser.data is Dictionary:
			_api_base_url = str(parser.data.get("api_base_url", ""))
		_tester_access = tester_access_factory.call() if tester_access_factory.is_valid() else TesterAccess.new()
		add_child(_tester_access)
	if _purchase_gate:
		_check_access()
	else:
		_begin_journal_load()

func _begin_journal_load() -> void:
	if _journal_started or not _access_granted: return
	_journal_started = true
	if _solo_replay_context_error:
		_show_error(PlayerCopy.LIGHTHOUSE_PREVIEW_A6E5944101F6)
		return
	if _solo_replay_only:
		_play_collection_pair()
		return
	mode = "loading"
	var card := _card("Opening your chapter", PlayerCopy.LIGHTHOUSE_PREVIEW_E52C132C24BE)
	_loading_label = Label.new()
	_loading_label.text = PlayerCopy.LIGHTHOUSE_PREVIEW_DA74C3A728FC
	card.add_child(_loading_label)
	controls.card_home(_leave)
	# Only the worker owns this journal until its thread has been joined. In
	# particular, a getter must not see load_data's partially populated state.
	var started: Error = _loader.start(journey)
	if started != OK:
		_show_error(PlayerCopy.LIGHTHOUSE_PREVIEW_E51024E31751)
		return
	journey = null

## What a solo replay hand-off must hold for the Lighthouse (services/solo_replay_launch.gd).
static func solo_replay_rules() -> Dictionary:
	return {"chapter_key": SOUND_CHAPTER, "stage_ids": Catalog.STAGE_IDS, "pairs_valid": func(pairs: Array) -> bool:
		var checked: Dictionary = Simulation.checkpoint_from_pairs(pairs)
		return checked.get("valid", false) and checked.get("checkpoint") is Dictionary}

func _process(delta: float) -> void:
	# The memory has ended: the ring follows the startled wake.
	if not backgrounded: memory_wait.advance(delta)
	if _after_ring.is_valid() and not backgrounded and not memory_wait.ring_pending():
		_after_ring_left -= delta
		if _after_ring_left <= 0.0:
			var then := _after_ring
			_after_ring = Callable()
			then.call()
	if not _access_request.is_empty() and Time.get_ticks_msec() >= _access_deadline:
		_access_failed(_access_request, "get_customer_info", "timeout", "", false)
	if mode != "loading": return
	_loading_time += delta
	if is_instance_valid(_loading_label):
		var dots := ".".repeat(1 + int(_loading_time * 2.0) % 3) if not settings.get("reduced_motion", false) else "…"
		_loading_label.text = (PlayerCopy.LIGHTHOUSE_PREVIEW_28D04CCA22A1 if _leave_after_load else PlayerCopy.LIGHTHOUSE_PREVIEW_9D2B754AAC3E) + dots
	if not _loader.ready(): return
	var loaded: RefCounted = _loader.take_result()
	if _leave_after_load:
		_leave()
		return
	if loaded == null:
		_show_error(PlayerCopy.LIGHTHOUSE_PREVIEW_E51024E31751)
		return
	journey = loaded
	if not _access_granted:
		mode = "access_hold"
		_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_E338F8CB8B4F)
		return
	_show_ready()

func _check_access(force_refresh: bool = false) -> void:
	if not _purchase_gate or not _access_request.is_empty() or _tester_checking: return
	# A tester testing as a free player (services/tester_switches.gd) is held as one.
	if TesterSwitches.shared().full_journey_off():
		if running: _pause()
		_access_granted = false
		_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_96528A1A27D4)
		return
	_access_force_refresh = force_refresh
	if is_instance_valid(_tester_access):
		_check_tester_access()
	else:
		_check_purchase_access()

func _check_tester_access() -> void:
	if running: _pause()
	if mode not in ["access_check", "access_hold", "loading"]:
		_access_return_mode = mode
	_access_granted = false
	_tester_admitted = false
	_tester_checking = true
	_tester_generation += 1
	var generation := _tester_generation
	if mode not in ["loading", "save_error"]:
		mode = "access_check"
		var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_95BCA9EBB0C2, PlayerCopy.LIGHTHOUSE_PREVIEW_F16A117F0B10)
		controls.card_home(_leave)
	var result: Dictionary = await _tester_access.load_cached(_api_base_url)
	if generation != _tester_generation or not is_inside_tree(): return
	_tester_checking = false
	if backgrounded: return
	if result.get("ok", false) and result.get("granted", false) and result.get("durable", false):
		_tester_admitted = true
		_access_granted = true
		if not _journal_started: _begin_journal_load()
		elif mode not in ["loading", "save_error"]: _restore_access_view()
	else:
		_check_purchase_access()

func _create_purchase_service() -> void:
	if is_instance_valid(_purchases): return
	_purchases = purchase_service_factory.call() if purchase_service_factory.is_valid() else Purchases.new()
	add_child(_purchases)
	_purchases.completed.connect(_access_completed)
	_purchases.failed.connect(_access_failed)
	_purchases.customer_info_changed.connect(_access_changed)
	_purchases.review_verification_started.connect(func(id: String):
		if id == _access_request: _access_deadline = Time.get_ticks_msec() + 30000)

func _check_purchase_access() -> void:
	_create_purchase_service()
	if running: _pause()
	if mode not in ["access_check", "access_hold", "loading"]:
		_access_return_mode = mode
	_access_granted = false
	_access_deadline = Time.get_ticks_msec() + (30000 if _purchases.needs_review_verification() else 10000)
	# Native RevenueCat retains the configured identity across scene changes.
	# A direct Android scene launch without configuration fails closed here.
	_access_request = _purchases.refresh_customer_info_fresh() if _access_force_refresh else _purchases.refresh_customer_info()
	if mode not in ["loading", "save_error"]:
		mode = "access_check"
		var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_95BCA9EBB0C2, PlayerCopy.LIGHTHOUSE_PREVIEW_0F9E017C15F7)
		controls.card_home(_leave)

func _entitled(payload: Dictionary) -> bool:
	return payload.get("schema_version") == 1 and _purchases.entitled_payload(payload) and not TesterSwitches.shared().full_journey_off()

func _access_completed(id: String, operation: String, payload: Dictionary) -> void:
	if _tester_admitted: return
	if id != _access_request or operation != "get_customer_info" or id.is_empty(): return
	_access_request = ""
	_access_granted = _entitled(payload)
	if not _access_granted:
		_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_96528A1A27D4)
	elif not _journal_started:
		_begin_journal_load()
	elif mode not in ["loading", "save_error"]:
		_restore_access_view()

func _access_failed(id: String, operation: String, _code: String, _message: String, _cancelled: bool) -> void:
	if _tester_admitted: return
	if id != _access_request or operation != "get_customer_info" or id.is_empty(): return
	_purchases.invalidate_review_access()
	_access_request = ""
	_access_granted = false
	_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_2485A17DBAB1)

func _access_changed(payload: Dictionary) -> void:
	if _tester_admitted: return
	# Request results emit this before completed; only that matched result may
	# grant admission. An unsolicited explicit loss safely suspends current play.
	if not _access_request.is_empty() or not _access_granted or _entitled(payload): return
	if running: _pause()
	_access_return_mode = mode
	_access_granted = false
	_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_1453A93A9BD0)

func _show_access_hold(message: String) -> void:
	# Let the existing save-error card preserve/retry its live interval. Its
	# continuation also checks admission; losing access never discards the draft.
	if mode in ["loading", "save_error"]: return
	mode = "access_hold"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_EDEB09A271C8, message)
	card.add_child(controls.button("Check purchase again", func(): _check_access(true)))
	controls.card_home(_leave)

func _require_access() -> bool:
	if _access_granted: return true
	_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_8215C097B885)
	return false

func _restore_access_view() -> void:
	match _access_return_mode:
		"paused": _show_paused(_paused_mode)
		"review": _show_review()
		"moment":
			mode = "moment"
			controls.show_moment("back" if moment_replay else "review")
		"collection": _show_collection()
		_: _show_ready()

func _card(title: String, text: String) -> VBoxContainer:
	running = false
	action_pressed = false
	for original: String in [
		PlayerCopy.LIGHTHOUSE_JOURNEY_7D1ED48EEACE,
		PlayerCopy.LIGHTHOUSE_JOURNEY_E16BEB3ABB12,
		PlayerCopy.LIGHTHOUSE_JOURNEY_1393CFB1623B,
		"Unknown contribution role.",
	]:
		text = text.replace(original, original.replace("contribution", "turn"))
	return controls.card(title, text)

func _show_ready() -> void:
	if not _require_access(): return
	if _loader.busy() or journey == null: return
	mode = "ready"
	_replay_collection = []
	collection_index = -1
	if journey.read_only:
		_show_error(journey.last_error)
		return
	if journey.chapter_complete() or journey.stage_id().is_empty():
		_show_collection()
		return
	history = journey.pairs()
	checkpoint = journey.checkpoint()
	prior = journey.prior_recording()
	role = journey.role()
	stage = Catalog.definition(journey.stage_id())
	if not _reset_live(): return
	_present_start()
	var stories := {
		"borrowed-light": PlayerCopy.LIGHTHOUSE_PREVIEW_D440E74DF0F5,
		"missing-piece": PlayerCopy.LIGHTHOUSE_PREVIEW_CE1F31A96F44,
		"two-promises": PlayerCopy.LIGHTHOUSE_PREVIEW_2AE14AF079B6,
		"after-the-first-bell": PlayerCopy.LIGHTHOUSE_PREVIEW_C185D90B91A1,
		"what-carried-you": PlayerCopy.LIGHTHOUSE_PREVIEW_612A0AE45618,
		"a-welcome-left-on": PlayerCopy.LIGHTHOUSE_PREVIEW_074801ACE153
	}
	var story: String = stories.get(str(stage.stage_id), PlayerCopy.LIGHTHOUSE_PREVIEW_E0D798FAD321)
	var card := _card("%d / %d  ·  %s" % [int(checkpoint.stage_index) + 1, Journey.TOTAL_STAGES, stage.title], story + "\n\n" + PlayerCopy.from_canonical(str(stage["hint_" + role])) + PlayerCopy.LIGHTHOUSE_PREVIEW_ECE405F055AB)
	if not journey.draft().is_empty():
		card.add_child(controls.button_for("resume", _resume_draft))
	card.add_child(controls.button_for("record", _begin))
	if role == "b":
		card.add_child(controls.button("Re-record the earlier turn", func(): _confirm_checkpoint(int(journey.checkpoint().stage_index))))
	if not history.is_empty() or not journey.archived_attempts().is_empty():
		card.add_child(controls.button_for("replays", _watch_collection))
	controls.card_home(_leave)

func _reset_live(resume_draft: bool = false) -> bool:
	if not _require_access(): return false
	if _loader.busy() or journey == null: return false
	_collection_snapshot = {}
	sim = journey.create_live_simulation(resume_draft)
	if sim == null:
		_show_error(journey.last_error)
		return false
	_begin_sound_turn()
	_begin_memory_wait(journey.role(), journey.prior_recording())
	return true

func _present_start() -> void:
	world.load_level(stage)
	world.present_history(checkpoint)
	_wait().show(sim.snapshot(), true)

func _begin() -> void:
	if not _reset_live(): return
	review = {}
	collection_index = -1
	_present_start()
	_start_play()

func _start_play() -> void:
	if not _require_access(): return
	mode = "play"
	controls.show_play()
	running = true
	_update_hud(sim.snapshot())

func _resume_draft() -> void:
	if not _require_access(): return
	if _loader.busy() or journey == null: return
	var draft: Dictionary = journey.draft()
	if journey.read_only:
		_show_error(journey.last_error)
		return
	if draft.is_empty() or not _reset_live(true): return
	for input: Dictionary in Simulation.expand_recording_inputs(draft):
		var stepped: Dictionary = sim.step(input)
		_wait().step_silently(stepped, _turn_sounds(stepped))
	_present_start()
	if sim.finished:
		review = draft
		_show_review()
	else:
		_start_play()

func _physics_process(_delta: float) -> void:
	if not running or backgrounded or not _access_granted: return
	var input: Dictionary
	if mode == "replay":
		if replay_cursor >= replay_frames.size():
			_replay_ended()
			return
		input = replay_frames[replay_cursor]
		replay_cursor += 1
	elif _fast_forward_wait():
		return
	else:
		var move: Vector2 = controls.stick.value
		var keyboard := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
		if keyboard.length() > 0: move = keyboard.limit_length()
		var right: Vector3 = world.camera.global_basis.x
		var forward: Vector3 = world.camera.global_basis.z
		var direction := (Vector3(right.x, 0, right.z).normalized() * move.x + Vector3(forward.x, 0, forward.z).normalized() * move.y).limit_length()
		input = {"move_x": direction.x, "move_z": direction.z, "interact": action_pressed}
		action_pressed = false
	advance_input(input)

func advance_input(input: Dictionary) -> void:
	if not _access_granted: return
	# Real touch input and controlled input-driven tests share this one path.
	if not running or backgrounded or mode not in ["play", "replay"]: return
	var state: Dictionary = sim.step(input)
	if not str(sim.error).is_empty():
		_show_error(str(sim.error))
		return
	_wait().step(state, _turn_sounds(state), mode == "play")
	_update_hud(state)
	if mode == "play" and int(state.tick) % 30 == 0 and not _save_draft(): return
	if state.finished:
		if state.get("beacon", {}).get("lit", false): _show_final_moment()
		elif mode == "replay": _once_rung(_replay_ended)
		else: _finish()

## Runs `then` now, or once a ring held for the friend's arrival has sounded
## and the celebration has had a moment on screen.
func _once_rung(then: Callable) -> void:
	if not memory_wait.ring_pending():
		then.call()
		return
	running = false
	_after_ring = then
	_after_ring_left = AFTER_RING_SECONDS

## Mirror, lens and beacon events reuse the chapters' cues.
## Maps one tick's events to cues and who caused each one (shared with @2).
func _turn_sounds(state: Dictionary) -> Dictionary:
	return ChapterSoundMap.lighthouse(state, _sound_bridges)

## The simulation is back at tick zero: its cues restart their identities.
func _begin_sound_turn() -> void:
	var state: Dictionary = sim.snapshot()
	_sound_bridges = ChapterSoundMap.remember(state)
	if is_instance_valid(soundscape): soundscape.begin_turn(SOUND_CHAPTER, str(state.get("stage_id", "")))

## The wait, pointed at this screen's current world and soundscape.
func _wait() -> RefCounted:
	memory_wait.world = world
	memory_wait.soundscape = soundscape
	return memory_wait

## The simulation is back at tick zero for `turn_role`, following `prior_recording`.
func _begin_memory_wait(turn_role: String, prior_recording: Variant) -> void:
	_after_ring = Callable()
	_wait().reduced_motion = bool(settings.get("reduced_motion", false))
	memory_wait.auto_skip = MemoryWait.skip_waits(settings)
	memory_wait.begin(turn_role, MemoryWait.prior_ticks(prior_recording))
	if is_instance_valid(controls) and controls.has_method("hide_memory_wait"): controls.hide_memory_wait()

## Hold to fast-forward and a Skip under way, one physics tick of each
## (MemoryWait.fast_forward_tick, skip_tick). True when it used this tick.
func _fast_forward_wait() -> bool:
	if not controls.has_method("fast_forward_held"): return false
	# Always skip waits presses Skip, through the same checks as a tap. A
	# draft that cannot be saved first shows its problem and ends this tick.
	if memory_wait.auto_skip_due():
		_skip_memory_wait()
		if not running: return true
	if memory_wait.skipping and mode == "play":
		var reached: Dictionary = _wait().skip_tick(sim, _turn_sounds, advance_input)
		if not reached.is_empty(): _update_hud(reached)
		return true
	var holding: bool = mode == "play" and memory_wait.waiting() and controls.fast_forward_held()
	controls.dim_stick(holding)
	if holding: _wait().fast_forward_tick(advance_input, _playing_turn)
	return holding

func _playing_turn() -> bool:
	return running and mode == "play" and not backgrounded

## Skip to end: the rest of the memory goes by on the next physics ticks.
## The draft is saved first, so an app closed mid-skip keeps the press.
func _skip_memory_wait() -> void:
	if not running or backgrounded or mode != "play" or not memory_wait.waiting() or not _access_granted: return
	if not _save_draft(): return
	memory_wait.skipping = true
	_update_hud(sim.snapshot())

func _update_hud(state: Dictionary) -> void:
	# A solo Lighthouse turn waits for the player's own earlier memory.
	if not controls.has_method("show_memory_wait"): pass
	elif mode == "play" and memory_wait.waiting(): controls.show_memory_wait(PlayerCopy.MEMORY_WAIT_SOLO, memory_wait.remaining_ratio(), memory_wait.skipping)
	else: controls.hide_memory_wait()
	# A replay is watched: the stick's spot fills toward its end.
	if not controls.has_method("show_watching"): pass
	elif mode == "replay": controls.show_watching(float(replay_cursor) / maxf(1.0, replay_frames.size()))
	else: controls.hide_watching()
	var display := LighthouseHud.display(state, stage)
	controls.update_state("THE SLEEPING LIGHTHOUSE\n%d / %d  ·  %s" % [int(checkpoint.stage_index) + 1, Journey.TOTAL_STAGES, "Replay" if mode == "replay" else stage.title], float(Simulation.MAX_TICKS - int(state.tick)) / Simulation.TICK_RATE, display, mode == "play")

func _save_draft(after_retry: String = "play") -> bool:
	if sim.tick == 0: return true
	if journey.save_live_draft(sim): return true
	_show_save_problem(journey.last_error, after_retry)
	return false

func _finish() -> void:
	if mode == "moment":
		_continue_final_moment()
		return
	if mode != "play": return
	review = sim.export_recording()
	if not _save_draft("review"): return
	_once_rung(_show_review)

func _show_final_moment() -> void:
	moment_replay = mode == "replay"
	if not moment_replay:
		review = sim.export_recording()
		if not _save_draft("review"): return
	# The moment holds the scene: a ring waiting for the wake sounds now.
	memory_wait.ring_now()
	mode = "moment"
	running = false
	action_pressed = false
	controls.show_moment("back" if moment_replay else "review")

func _continue_final_moment() -> void:
	if not _require_access(): return
	if moment_replay: _replay_ended()
	else: _show_review()

func _show_review() -> void:
	if not _require_access(): return
	mode = "review"
	var verified: Dictionary = Simulation.verify_recording(review, prior, history)
	var can_save: bool = bool(verified.get("valid", false)) and bool(verified.get("snapshot", {}).get("can_commit", false))
	var text := PlayerCopy.LIGHTHOUSE_PREVIEW_1DCB9397C29B
	if not can_save:
		text += "\n\n" + PlayerCopy.from_canonical(str(verified.get("snapshot", {}).get("commit_reason", verified.get("error", PlayerCopy.LIGHTHOUSE_PREVIEW_C4ECAD3A922E))))
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_55F78D8AD9A5, text)
	card.add_child(controls.button_for("preview", _preview_turn))
	var accept: Button = controls.button_for("save", _accept)
	accept.disabled = not can_save
	card.add_child(accept)
	card.add_child(controls.button_for("retry", _retry_review))
	controls.card_home(_leave)

## From the review card, or (`paused_over`) from the pause card over its Preview.
func _retry_review(paused_over: String = "") -> void:
	var from_pause := mode == "paused" and _previewing_review(paused_over)
	if (mode != "review" and not from_pause) or backgrounded or not _require_access(): return
	var verified: Dictionary = Simulation.verify_recording(review, prior, history)
	if not verified.get("valid",false) or not verified.get("snapshot",{}).get("complete",false):
		_begin()
		return
	var recording := review.duplicate(true)
	var first := prior.duplicate(true)
	var saved_history := history.duplicate(true)
	var start: Dictionary = journey.checkpoint()
	var saved_journey: RefCounted = journey
	var source_stage: String = journey.stage_id()
	var source_role: String = journey.role()
	mode = "confirm_retry"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_E1352BA6D9BA, "")
	var card_reference: WeakRef = weakref(card)
	var current := func() -> bool:
		var current_card: Variant = card_reference.get_ref()
		return is_instance_valid(current_card) and current_card.is_inside_tree() and mode == "confirm_retry" and not backgrounded and journey == saved_journey and review == recording and prior == first and history == saved_history and journey.stage_id() == source_stage and journey.role() == source_role and journey.checkpoint() == start
	card.add_child(controls.button_for("retry",func():
		if current.call() and _require_access(): _begin()))
	_retry_cancel = func():
		if not current.call() or not _require_access(): return
		if from_pause: _show_paused(paused_over)
		else: _show_review()
	card.add_child(controls.button_for("cancel",_retry_cancel))

func _accept() -> void:
	if not _require_access(): return
	if mode not in ["review", "save_error"]: return
	if not journey.accept_recording(review):
		_show_save_problem(journey.last_error, "commit")
		return
	if role == "a":
		_show_ready()
		return
	mode = "checkpoint"
	var card := _card("Stage saved.", PlayerCopy.LIGHTHOUSE_PREVIEW_6CF2C14A314C)
	card.add_child(controls.button_for("continue", _show_ready))
	card.add_child(controls.button_for("replays", _watch_collection))
	card.add_child(controls.button_for("retry", _choose_checkpoint))
	controls.card_home(_leave)

func _preview_turn() -> void:
	_start_replay(review, prior, history)

func _start_replay(recording: Dictionary, source: Dictionary, prefix: Array) -> void:
	if not _require_access(): return
	_collection_snapshot = {}
	sim = Simulation.new()
	if not sim.reset(str(recording.role), source, prefix, int(recording.simulation_version)):
		_show_error(str(sim.error))
		return
	_begin_sound_turn()
	_begin_memory_wait(str(recording.role), source)
	var checked: Dictionary = Simulation.verify_recording(recording, source, prefix)
	if not checked.valid:
		_show_error(str(checked.error))
		return
	checkpoint = Simulation.checkpoint_from_pairs(prefix).checkpoint
	stage = Catalog.definition(str(recording.stage_id))
	_present_start()
	mode = "replay"
	replay_frames = Simulation.expand_recording_inputs(recording)
	replay_cursor = 0
	controls.show_play()
	_update_hud(sim.snapshot())
	running = true

func _replay_ended() -> void:
	running = false
	if collection_index >= 0:
		collection_index += 1
		if collection_index < _collection_pairs().size(): _play_collection_pair()
		elif _solo_replay_only: _leave()
		else: _show_ready()
	else:
		_show_review()

func _watch_collection() -> void:
	if not _require_access(): return
	var archives: Array = journey.archived_attempts()
	if not archives.is_empty():
		mode = "replay_collection"
		var card := _card("Replays", PlayerCopy.LIGHTHOUSE_PREVIEW_E569853CE1C8)
		if not journey.pairs().is_empty():
			card.add_child(controls.button("Replays · %d / %d" % [journey.pairs().size(), Journey.TOTAL_STAGES], func(): _watch_pairs(journey.pairs())))
		for attempt: Dictionary in archives:
			var date := Time.get_datetime_string_from_unix_time(int(attempt.modified)).replace("T", " ")
			card.add_child(controls.button("%s · %d / %d" % [date, attempt.stage_count, Journey.TOTAL_STAGES], func():
				var saved: Array = journey.archived_pairs(str(attempt.id))
				if saved.is_empty(): _show_error(journey.last_error)
				else: _watch_pairs(saved)))
		card.add_child(controls.button_for("back", _show_ready))
		return
	_watch_pairs(journey.pairs())

func _watch_pairs(pairs: Array) -> void:
	_replay_collection = pairs.duplicate(true)
	collection_index = 0
	_play_collection_pair()

func _collection_pairs() -> Array:
	return _replay_collection.duplicate(true) if not _replay_collection.is_empty() else journey.pairs()

func _play_collection_pair() -> void:
	if not _require_access(): return
	var pairs: Array = _collection_pairs()
	if collection_index < 0 or collection_index >= pairs.size():
		_show_error(PlayerCopy.LIGHTHOUSE_PREVIEW_A6E5944101F6)
		return
	var pair: Dictionary = pairs[collection_index]
	_start_replay(pair.b, pair.a, pairs.slice(0, collection_index))

func _show_collection() -> void:
	if not _require_access(): return
	var pairs: Array = journey.pairs()
	sim = null
	_collection_snapshot = {}
	if not pairs.is_empty():
		var last: Dictionary = pairs[-1]
		var prefix: Array = pairs.slice(0, pairs.size() - 1)
		var verified: Dictionary = Simulation.verify_recording(last.b, last.a, prefix)
		if not verified.valid:
			_show_error(str(verified.error))
			return
		checkpoint = Simulation.checkpoint_from_pairs(prefix).checkpoint
		stage = Catalog.definition(str(last.b.stage_id))
		# A still collection needs the already-proved final snapshot, not a new
		# six-hundred-tick reconstruction of an engine that will never advance.
		_collection_snapshot = verified.snapshot.duplicate(true)
		_collection_snapshot.events = []
		world.load_level(stage)
		world.present_history(checkpoint)
		world.present(_collection_snapshot, true)
	mode = "collection"
	var finished: bool = journey.chapter_complete()
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_7F3B08F42FED if finished else PlayerCopy.LIGHTHOUSE_PREVIEW_6814210D664E, PlayerCopy.LIGHTHOUSE_PREVIEW_E569853CE1C8 if finished else PlayerCopy.LIGHTHOUSE_PREVIEW_F30B72C714F1 % [pairs.size(), Journey.TOTAL_STAGES])
	if not pairs.is_empty(): card.add_child(controls.button_for("replays", _watch_collection))
	if not pairs.is_empty(): card.add_child(controls.button_for("retry", _choose_checkpoint))
	controls.card_home(_leave)

func presentation_state() -> Dictionary:
	return _collection_snapshot.duplicate(true) if mode == "collection" else sim.snapshot() if sim != null else {}

func _choose_checkpoint() -> void:
	if not _require_access(): return
	mode = "choose_checkpoint"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_F87CE3CA6999, PlayerCopy.LIGHTHOUSE_PREVIEW_8C7F45D78BE8)
	for index in range(journey.pairs().size()):
		var definition: Dictionary = Catalog.definition(Catalog.STAGE_IDS[index])
		card.add_child(controls.button("%d  ·  %s" % [index + 1, definition.title], func(): _confirm_checkpoint(index)))
	card.add_child(controls.button("Keep the current journey", _show_ready))

func _confirm_checkpoint(index: int) -> void:
	if not _require_access(): return
	mode = "confirm_checkpoint"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_E1352BA6D9BA, PlayerCopy.LIGHTHOUSE_PREVIEW_64EA954F32D2)
	card.add_child(controls.button("Start a new attempt here", func():
		if not _require_access(): return
		if journey.fork_from_stage(index):
			_show_ready()
		else:
			mode = "fork_error"
			var problem := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_D06E66B5EA98, journey.last_error)
			problem.add_child(controls.button("Keep the current journey", _show_ready))
	))
	card.add_child(controls.button("Keep the current journey", _show_ready))

func _pause() -> void:
	if mode == "moment":
		_continue_final_moment()
		return
	if not running: return
	var previous := mode
	if previous == "play" and not _save_draft(): return
	_show_paused(previous)

## The envelope on the play screen: the chapter's letter over the pause card.
func _show_chapter_letter() -> void:
	if not running or mode not in ["play", "replay"]: return
	var previous := mode
	if previous == "play" and not _save_draft(): return
	_show_paused(previous)
	_letter_back = _show_paused.bind(previous)
	mode = "letter"
	controls.show_letter(PlayerCopy.SLEEPING_LIGHTHOUSE_TITLE, SOUND_CHAPTER, _letter_back)

func _show_paused(previous: String) -> void:
	_paused_mode = previous
	mode = "paused"
	soundscape.stop_reunion()
	var card := _card("Take your time.", PlayerCopy.LIGHTHOUSE_PREVIEW_175EB75F4213)
	if previous == "play":
		card.add_child(controls.button_for("resume", _start_play))
		card.add_child(controls.button_for("retry", _begin))
	else:
		card.add_child(controls.button_for("resume", _continue_replay))
		# A Preview from the review card keeps that card's Retry; its Cancel comes back here.
		if _previewing_review(previous): card.add_child(controls.button_for("retry", _retry_review.bind(previous)))
	controls.card_home(_leave)

## Watching this turn back from its review card (Preview), as against saved pairs.
func _previewing_review(previous: String) -> bool:
	return previous == "replay" and collection_index < 0 and not review.is_empty()

func _continue_replay() -> void:
	if not _require_access(): return
	mode = "replay"
	controls.show_play()
	running = true

func _show_error(text: String) -> void:
	mode = "error"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_CE5202BED332, text)
	if _start_over_offered(): card.add_child(controls.button_for("start_over", _start_over))
	controls.card_home(_leave)

## Start over on an @1 save that could not be verified, as relay_preview.gd's:
## the save moves aside whole (LighthouseJourney.start_over) and, with no @1
## journey left to continue, the current Lighthouse opens fresh.
func _start_over_offered() -> bool:
	return journey != null and not _loader.busy() and journey.read_only and journey.can_start_over()

func _start_over() -> void:
	if mode != "error" or not _start_over_offered(): return
	if not journey.start_over():
		_show_error(journey.last_error)
		return
	mode = "leaving"
	ScreenSwitch.to_file(get_tree(), Registry.open_scene(Registry.LIGHTHOUSE_V2))

func _show_save_problem(text: String, after_retry: String) -> void:
	mode = "save_error"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_DC7EDE5D9A53, text + PlayerCopy.LIGHTHOUSE_PREVIEW_2750E557B7DE)
	card.add_child(controls.button_for("retry_save", func():
		if after_retry == "commit": _accept()
		elif _save_draft(after_retry):
			if not _access_granted:
				mode = "paused"
				_paused_mode = "play"
				_access_return_mode = "paused"
				_show_access_hold(PlayerCopy.LIGHTHOUSE_PREVIEW_2C7C82DE5758)
				return
			if after_retry == "review" or sim.finished:
				review = sim.export_recording()
				_show_review()
			else: _start_play()
	))
	if _purchase_gate: card.add_child(controls.button("Check purchase again", func(): _check_access(true)))
	card.add_child(controls.button_for("leave_unsaved", _leave))

func _leave() -> void:
	_tester_generation += 1
	_tester_checking = false
	if is_instance_valid(_tester_access): _tester_access.invalidate()
	_access_request = ""
	_access_granted = false
	if _loader.busy():
		_leave_after_load = true
		_loader.cancel()
		return
	ScreenSwitch.to_home(get_tree())

func _exit_tree() -> void:
	_tester_generation += 1
	_tester_checking = false
	if is_instance_valid(_tester_access): _tester_access.invalidate()
	_access_request = ""
	_access_granted = false
	# Normal Back joins only completed work in _process. A forced scene teardown
	# still must not destroy a running thread or release its save-path ownership.
	if _loader != null:
		_loader.finish()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE and mode == "play": action_pressed = true
		elif event.physical_keycode == KEY_ESCAPE:
			if mode == "confirm_retry":
				if _retry_cancel.is_valid(): _retry_cancel.call()
			elif mode == "letter": _letter_back.call()
			else: _pause() if running or mode == "moment" else _leave()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		backgrounded = true
		if is_instance_valid(soundscape): soundscape.set_backgrounded(true)
		if is_instance_valid(controls) and running: _pause()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		var was_backgrounded := backgrounded
		backgrounded = false
		if is_instance_valid(soundscape): soundscape.set_backgrounded(false)
		if was_backgrounded and _purchase_gate: _check_access()
	elif what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		if is_instance_valid(controls):
			if mode == "confirm_retry":
				if _retry_cancel.is_valid(): _retry_cancel.call()
			else: _pause() if running or mode == "moment" else _leave()

func _camera_exploration_active() -> bool:
	return not backgrounded and mode in ["play", "replay", "moment"] and controls.visible and not controls.overlay.visible

func _camera_exploration_allowed(point: Vector2) -> bool:
	return not world.CameraExploration.ui_blocks(controls, point)
