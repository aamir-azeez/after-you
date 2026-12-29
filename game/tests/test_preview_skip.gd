extends SceneTree
## The Preview of a turn (relay_preview.gd mode "replay") has the doze wait's
## Fast-forward and Skip to end: the same ChapterControls widgets and the same
## MemoryWait steppers. Presentation only: every way through the replay must
## leave the simulation, its recording, the world's last picture and the cues
## that sound exactly as watching it straight through does, and a Skip pressed
## out of order or twice must change nothing more.
## Waits are on exact state (ticks, modes), never on time.
const MemoryWait = preload("res://presentation/memory_wait.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/cooperative/simulation.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")

const KEY := "high-and-low@2"
const STAGE := "upper-path"
const STILL := {"move_x": 0.0, "move_z": 0.0, "interact": false}
const FRAME := 1.0 / 60.0
const MAX_TICKS := 2000

var checks := 0
var failures := 0
var checkpoint: Dictionary
var turns: Array = []

## Records every cue that actually sounds, with its pitch.
class CueLog extends "res://services/soundscape.gd":
	var played: Array = []
	func _play_cue(key: String, step: float, gain: float, _live_play: bool) -> void:
		played.append({"key": key, "step": step, "gain": gain})

class WorldStub extends Node3D:
	var presented: Array = []
	func present(state: Dictionary, _immediate: bool = false) -> void: presented.append(state)
	func present_stage(_stage: Dictionary) -> void: pass
	func present_history(_checkpoint: Dictionary) -> void: pass

class ControlsStub extends CanvasLayer:
	func show_elder(_available: bool, _have: int, _heard: int, _total: int, _ask: Callable) -> void: pass
	var held := false
	var playbacks := 0
	var shown_skipping := false
	var memory_waits := 0
	var stick := Control.new()
	func update_state(_title: String, _remaining: float, _state: Dictionary, _live: bool) -> void: pass
	func show_memory_wait(_text: String, _ratio: float, _skipping: bool = false, _skippable: bool = true) -> void: memory_waits += 1
	func show_playback(_text: String, _ratio: float, skipping: bool = false) -> void:
		playbacks += 1
		shown_skipping = skipping
	func hide_memory_wait() -> void: pass
	func fast_forward_held() -> bool: return held
	func dim_stick(_dim: bool) -> void: pass
	func card_home(_action: Callable) -> Button: return null
	func card_back(_action: Callable, _label: String) -> Button: return null
	func card_picture(_action: Callable) -> Button: return null
	func centre_card_title() -> void: pass
	func show_tries(_tries: int) -> void: pass
	func show_penalty(_seconds: int) -> void: pass

## The chapter screen with its card, save and ending left out.
class Preview extends "res://relay_preview.gd":
	var ended := 0
	var completed := 0
	var cards: Array = []
	func _persist_draft(_after_retry: String = "play", _periodic: bool = false) -> bool: return true
	func _card(_title: String, _body: String) -> VBoxContainer:
		running = false
		var card := VBoxContainer.new()
		cards.append(card)
		return card
	func _action_button(_action_id: String, _callback: Callable, _primary: Variant = null) -> Button: return Button.new()
	func _add_safety_flag() -> void: pass
	func _add_redo_action(_card: VBoxContainer, _ids: Array = []) -> void: pass
	# The screen is never in the tree here: its readiness is its flags alone.
	func _replay_ready() -> bool: return not backgrounded and not _leaving and not _room_context_lost
	func _replay_ended() -> void:
		ended += 1
		running = false
	func _begin_completion(from_replay: bool) -> void:
		completed += 1
		_completion_is_replay = from_replay
		mode = "bloom"
		running = false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok

func _run() -> void:
	checkpoint = Registry.initial_checkpoint(KEY)
	var played: Dictionary = Witness.play(KEY, {STAGE: Witness.routes(KEY)[STAGE]})
	if _check(played.pairs.size() >= 1 and played.pairs[0].turns.size() >= 2, "The witness plays the stage's turns"):
		turns = played.pairs[0].turns
		for way: String in ["play", "fast_forward", "skip", "skip_early", "skip_twice", "skip_then_hold"]:
			_test_turn(way, turns.size() - 1)
		_test_turn("skip", 1)
		_test_turn("play", 1)
		_test_out_of_order()
		_test_stretches()
		_test_real_controls()
	print("AFTER YOU PREVIEW SKIP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A screen ready to replay turn `index` of the stage over the one before it.
func _make(controls: Node) -> Dictionary:
	var preview := Preview.new()
	# Every tick a skip or a held Fast-forward wants goes in the one frame, so the counts below are exact.
	preview.memory_wait.step_budget_usec = 1 << 40
	preview.memory_wait.skip_budget_usec = 1 << 40
	var sound := CueLog.new()
	var world := WorldStub.new()
	preview.chapter_key = KEY
	preview.chapter = Registry.descriptor(KEY)
	preview.definition = Registry.definition(KEY)
	preview._simulation = Simulation
	preview.checkpoint = checkpoint.duplicate(true)
	preview.settings = {"haptics": false, "reduced_motion": false, "skip_waits": true}
	preview.controls = controls
	preview.soundscape = sound
	preview.world = world
	preview.overlay = Control.new()
	preview.hud = Control.new()
	preview.sim = Simulation.new()
	preview.role = "b"
	return {"preview": preview, "controls": controls, "sound": sound, "world": world}

func _begin(run: Dictionary, index: int) -> void:
	var preview: Preview = run.preview
	preview._replay_chain = turns.slice(0, index - 1)
	run.sound.begin_turn(KEY, STAGE)
	preview._start_replay(turns[index], checkpoint, turns[index - 1])
	preview._replay_chain = []

func _free(run: Dictionary) -> void:
	for card: Node in run.preview.cards: card.free()
	for part: String in ["overlay", "hud"]:
		var node: Variant = run.preview.get(part)
		if is_instance_valid(node): node.free()
	for part: String in ["controls", "sound", "world", "preview"]:
		if is_instance_valid(run[part]) and run[part].get_parent() == null: run[part].free()
	if is_instance_valid(run.preview): run.preview.free()

## The cues' key, pitch and gain, as one comparable line per cue.
static func _lines(log: CueLog) -> Array:
	var lines: Array = []
	for cue: Dictionary in log.played: lines.append("%s %.4f %.4f" % [cue.key, cue.step, cue.gain])
	return lines

## What a replay of turn `index` leaves behind, by way of playing it.
func _outcome(way: String, index: int) -> Dictionary:
	var controls := ControlsStub.new()
	var run := _make(controls)
	var preview: Preview = run.preview
	_begin(run, index)
	_check(preview.mode == "replay" and preview.running and preview.memory_wait.replaying(), way + ": the replay of turn %d starts and counts its ticks" % index)
	_check(controls.playbacks > 0 and not controls.shown_skipping, way + ": the replay shows the wait row with Fast-forward and Skip")
	controls.held = way == "fast_forward"
	if way == "skip":
		preview._skip_memory_wait()
		_check(preview.memory_wait.skipping, way + ": the very first tap on Skip registers")
	var ticks := 0
	while preview.mode == "replay" and preview.running and ticks < MAX_TICKS:
		if way == "skip_early" and ticks == 7: preview._skip_memory_wait()
		if way == "skip_twice" and ticks == 3:
			preview._skip_memory_wait()
			preview._skip_memory_wait()
		if way == "skip_then_hold" and ticks == 5:
			controls.held = true
			preview._skip_memory_wait()
			controls.held = true
		preview._physics_process(1.0 / 30.0)
		ticks += 1
	_check(ticks < MAX_TICKS, way + ": the replay of turn %d ends" % index)
	# The wake's ring, if the turn dozed, sounds by the frame clock: run it out exactly.
	var frames := 0
	while preview.memory_wait.ring_pending() and frames < 600:
		preview.memory_wait.advance(FRAME)
		frames += 1
	var recording: Dictionary = preview.sim.export_recording()
	var result := {"hash": preview.sim.state_hash(), "recording": JSON.stringify(recording), "ticks": ticks, "cues": _lines(run.sound),
		"last": JSON.stringify(run.world.presented[-1]) if not run.world.presented.is_empty() else "", "cursor": preview.replay_cursor,
		"completed": preview.completed, "ended": preview.ended, "skipping": preview.memory_wait.skipping, "frames": preview.replay_frames.size(),
		"waiting_after": preview.memory_wait.replaying()}
	_free(run)
	return result

var _references: Dictionary = {}

## Whether `got` is some first cues of `all`, then its last ones.
func _heard_then_end(got: Array, all: Array) -> bool:
	if got.size() > all.size(): return false
	for head in range(got.size() + 1):
		if got.slice(0, head) == all.slice(0, head) and got.slice(head) == all.slice(all.size() - (got.size() - head)):
			return true
	return false

func _test_turn(way: String, index: int) -> void:
	if not _references.has(index):
		_references[index] = _outcome("reference", index)
	var reference: Dictionary = _references[index]
	if way == "play" and not reference.has("seen"):
		reference["seen"] = true
		_check(reference.cursor == reference.frames and reference.completed + reference.ended == 1, "play: turn %d ran its %d ticks and ended once" % [index, reference.frames])
		return
	var got := _outcome(way, index)
	var label := "%s, turn %d" % [way, index]
	_check(got.hash == reference.hash, label + ": the final state is the one watching it straight through leaves")
	_check(got.recording == reference.recording, label + ": the recording is byte-identical")
	_check(got.last == reference.last, label + ": the world's last picture is the same")
	_check(got.completed == reference.completed and got.ended == reference.ended and got.completed + got.ended == 1, label + ": the replay ends once, the same way")
	_check(got.cursor == reference.cursor, label + ": the cursor is at the turn's end")
	if way == "fast_forward":
		_check(got.cues == reference.cues, label + ": every cue sounds, in the same order and pitch")
		_check(got.ticks < reference.ticks, label + ": Fast-forward plays it in fewer frames (%d < %d)" % [got.ticks, reference.ticks])
	else:
		# What sounded before the skip is the start of what sounds watching it; a skip then goes by
		# in silence, and only what sounds after it is left, as it would have sounded.
		_check(_heard_then_end(got.cues, reference.cues), label + ": what sounds is the start of what sounds watching it, then its end (%d of %d cues)" % [got.cues.size(), reference.cues.size()])
		_check(got.ticks <= 3 or way != "skip", label + ": Skip goes straight to the end (%d frames)" % got.ticks)
		_check(got.ticks < reference.ticks, label + ": the skip is quicker than watching (%d < %d)" % [got.ticks, reference.ticks])

## Taps that come at the wrong time or twice change nothing.
func _test_out_of_order() -> void:
	var index := turns.size() - 1
	var controls := ControlsStub.new()
	var run := _make(controls)
	var preview: Preview = run.preview
	# Before any replay: nothing to skip.
	preview.mode = "ready"
	preview.running = true
	preview._skip_memory_wait()
	_check(not preview.memory_wait.skipping, "A Skip before a replay is ignored")
	_begin(run, index)
	for _tap in range(3): preview._skip_memory_wait()
	_check(preview.memory_wait.skipping, "Three taps are one skip")
	# A pause over a skip keeps it; the rest of it goes on after Resume.
	preview.running = false
	preview._skip_memory_wait()
	_check(preview.memory_wait.skipping, "A tap while paused changes nothing")
	preview.running = true
	var ticks := 0
	while preview.mode == "replay" and preview.running and ticks < MAX_TICKS:
		preview._physics_process(1.0 / 30.0)
		ticks += 1
	_check(preview.completed + preview.ended == 1, "The skipped replay ends once")
	preview._skip_memory_wait()
	_check(not preview.memory_wait.skipping, "A Skip after the replay ended is ignored")
	_free(run)

## A stage's replay plays its stretches in turn; one Skip goes through them all,
## the same as watching them.
func _test_stretches() -> void:
	var stretches := OpenTurnStore.timeline(turns)
	if not _check(stretches.size() >= 2, "The stage has carry-over stretches to replay (%d)" % stretches.size()): return
	var results: Array = []
	for skip: bool in [false, true]:
		var controls := ControlsStub.new()
		var run := _make(controls)
		var preview: Preview = run.preview
		run.sound.begin_turn(KEY, STAGE)
		preview._replay_stretches = stretches
		preview._replay_turns = turns
		preview._replay_from = checkpoint
		preview._replay_stretch = 0
		preview._play_stretch()
		if skip: preview._skip_memory_wait()
		var ticks := 0
		while preview.mode == "replay" and preview.running and ticks < MAX_TICKS:
			preview._physics_process(1.0 / 30.0)
			ticks += 1
		results.append({"hash": preview.sim.state_hash(), "stretch": preview._replay_stretch, "ticks": ticks, "done": preview.completed + preview.ended})
		_free(run)
	_check(results[0].hash == results[1].hash and results[0].stretch == results[1].stretch, "One Skip goes through every stretch to the same end as watching them")
	_check(results[0].stretch == stretches.size() - 1 and results[1].done == 1, "The skipped stage replay reached its last stretch and ended once")
	_check(results[1].ticks < results[0].ticks, "The skip through the stretches is quicker (%d < %d)" % [results[1].ticks, results[0].ticks])

## The real widgets: Fast-forward and Skip are the doze wait's own buttons, a tap
## on Skip reaches the replay, and they go away when it ends.
func _test_real_controls() -> void:
	var controls: CanvasLayer = ChapterControls.new()
	root.add_child(controls)
	controls.show_play()
	var run := _make(controls)
	var preview: Preview = run.preview
	controls.skip_wait_requested.connect(preview._skip_memory_wait)
	_begin(run, turns.size() - 1)
	_check(controls.fast_forward_button.visible and controls.skip_wait_button.visible and controls.memory_wait_shown(), "The replay shows the doze wait's Fast-forward and Skip buttons")
	preview._physics_process(1.0 / 30.0)
	controls.skip_wait_button.pressed.emit()
	_check(preview.memory_wait.skipping and controls.fast_forwarding(), "Tapping Skip skips and shows the fast-forward mark")
	var ticks := 0
	while preview.mode == "replay" and preview.running and ticks < MAX_TICKS:
		preview._physics_process(1.0 / 30.0)
		ticks += 1
	_check(preview.completed + preview.ended == 1, "The skipped replay ends once")
	preview._update_hud(preview.sim.snapshot())
	_check(not controls.fast_forward_button.visible and not controls.skip_wait_button.visible and not controls.memory_wait_shown(), "Fast-forward and Skip go when the replay is over")
	for card: Node in preview.cards: card.free()
	for part: String in ["overlay", "hud"]:
		var node: Variant = preview.get(part)
		if is_instance_valid(node): node.free()
	run.sound.free()
	run.world.free()
	preview.free()
	controls.free()
