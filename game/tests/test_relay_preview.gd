extends SceneTree

const RecordedRules = preload("res://tests/recorded_rules.gd")
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const ReunionAudio = preload("res://tests/reunion_audio_checks.gd")

class FailingStorage:
	extends "res://services/local_save.gd"
	var failures_remaining := 0
	func update_values(changes: Dictionary, erase_keys: Array = []) -> bool:
		if failures_remaining > 0:
			failures_remaining -= 1
			last_error = "Synthetic transient storage failure."
			return false
		return super.update_values(changes, erase_keys)

var checks := 0
var failures := 0
var paths: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _handed_controls()
	var path := _new_path("full-flow")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var app := Preview.new()
	app.journey = Journey.new(path)
	app.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	viewport.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	await process_frame
	_check(app.mode == "ready" and app.stage.id == "relay", "A new preview begins at the first relay stage")
	_check(app.world.crossing_pieces.size() == 2 and app.world.actors.size() == 2, "The first stage's two bridge views and both stable player slots are built")
	var audio_errors := ReunionAudio.chapter(app)
	_check(audio_errors.is_empty(), "Relay reunion audio: " + str(audio_errors))
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		viewport.size = size
		await process_frame
		await process_frame
		_check_controls(app.overlay, Rect2(Vector2.ZERO, size))
	viewport.size = Vector2i(1280, 720)
	# Asymmetric display insets are reproduced without pretending this desktop
	# viewport is Android. Content stays inset while the backdrop covers it all.
	for insets: Vector4 in [Vector4(72, 0, 0, 0), Vector4(0, 12, 48, 20)]:
		app.ui.offset_left = insets.x
		app.ui.offset_top = insets.y
		app.ui.offset_right = -insets.z
		app.ui.offset_bottom = -insets.w
		await process_frame
		_check(app.modal_shade.get_global_rect().is_equal_approx(Rect2(0, 0, 1280, 720)), "Modal dimming covers the viewport despite asymmetric safe insets")
	app._resize()
	app._begin()
	app.world.camera_exploration.zoom_ratio = 0.8
	app.controls._process(0.0)
	_check(app.controls.reset_view_button.is_visible_in_tree(), "Zooming the real chapter view reveals Reset view")
	app.controls.reset_view_button.pressed.emit()
	_check(is_equal_approx(app.world.camera_exploration.zoom_ratio, 1.0) and not app.controls.reset_view_button.visible, "Reset view restores the real chapter view")
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]:
		app._begin()
		var record := _fixture(name)
		_check(app.role == record.role and app.stage.id == record.stage_id, "Ready selects the correct role and stage for " + name)
		_to_play(app)
		_feed(app, record)
		if app.mode == "play": app._finish()
		if app.mode == "bloom":
			app._process(Preview.COMPLETION_DURATION)
		_check(app.mode == "review", "A completed rehearsal opens review: " + name)
		_check(app.journey.role() == record.role, "Reaching review does not commit automatically: " + name)
		var before_preview := _save_bytes(path)
		if record.completed:
			var completed_tick: int = app.sim.tick
			var completed_review: Dictionary = app.review.duplicate(true)
			_press(app,"Try again")
			_check(app.mode=="confirm_retry" and app.sim.tick==completed_tick,"Completed Relay B Retry asks before dropping its rehearsal")
			_press(app,"Cancel")
			_check(app.mode=="review" and app.review==completed_review and Canonical.same(_save_bytes(path),before_preview),"Relay Retry Cancel preserves the exact completed draft")
			_press(app,"Try again")
			app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			_check(app.mode=="review" and app.sim.tick==completed_tick,"Relay native Back uses the guarded Cancel route")
		app._preview_turn()
		app._physics_process(1.0 / 30.0)
		var interrupted_tick: int = app.sim.tick
		app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		_check(app.mode == "paused" and not app.running, "Backgrounding a preview pauses replay: " + name)
		app._physics_process(1.0 / 30.0)
		_check(app.sim.tick == interrupted_tick and Canonical.same(_save_bytes(path), before_preview), "Paused replay does not advance or write primary/backup/tmp bytes: " + name)
		app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		_check(_find_button(app.overlay, "Try again") != null, "A paused Preview offers the review card's Retry: " + name)
		if record.completed:
			var reviewed: Dictionary = app.review.duplicate(true)
			_press(app, "Try again")
			_check(app.mode == "confirm_retry" and app.sim.tick == interrupted_tick, "Retry from a paused Preview asks before dropping the completed turn")
			_press(app, "Cancel")
			_check(app.mode == "paused" and app.review == reviewed and _find_button(app.overlay, "Resume") != null and Canonical.same(_save_bytes(path), before_preview), "Its Cancel goes back to the paused Preview with the draft untouched")
		_press(app, "Resume")
		var iterations := 0
		var paused_bloom := false
		while app.mode in ["replay", "bloom"] and iterations < 650:
			if app.mode == "bloom" and not paused_bloom:
				# Paused in the Preview's closing bloom: Retry is offered there too.
				paused_bloom = true
				app._pause()
				_check(app.mode == "paused" and _find_button(app.overlay, "Try again") != null, "A paused Preview's closing bloom offers Retry: " + name)
				_press(app, "Resume")
			if app.mode == "bloom": app._process(Preview.COMPLETION_DURATION)
			else: app._physics_process(1.0 / 30.0)
			iterations += 1
		_check(paused_bloom or not record.completed, "A turn that closes its stage ends its Preview in the bloom: " + name)
		_check(app.mode == "review", "Preview returns to the same draft's review: " + name)
		_check(Canonical.same(_save_bytes(path), before_preview), "Preview and background/return preserve every save-generation byte: " + name)
		app._accept()
		_check(app.mode != "error", "Explicit Save accepts the verified draft: " + name)
		if name == "relay-c":
			_check(app.mode == "ready" and app.journey.stage_id() == "garden" and app.overlay.find_child("TurnNewsHeading", true, false) != null, "A kept stage heads the next turn's page")
			var reopened := Journey.new(path)
			reopened.load_data()
			_check(not reopened.read_only and reopened.stage_id() == "garden", "Checkpoint is actually durable on reopening")
			app._show_ready()
	_check(app.journey.chapter_complete() and app.mode == "complete", "All six turns complete the local chapter")
	var final_state: Dictionary = app.sim.snapshot()
	_check(app.world._completion_view and final_state.complete, "The completed view shows both pips celebrating the verified finish")
	app.replay_pair_index = 0
	var before_collection := _save_bytes(path)
	app._play_collection_pair()
	app._physics_process(1.0 / 30.0)
	app._pause()
	_check(app.mode == "paused" and _find_button(app.overlay, "Try again") == null and _find_button(app.overlay, "Resume") != null, "Pausing a saved pair's replay offers no Retry: there is no turn to retry")
	_press(app, "Resume")
	var replay_ticks := 0
	while app.mode in ["replay", "bloom"] and replay_ticks < 1250:
		if app.mode == "bloom": app._process(Preview.COMPLETION_DURATION)
		else: app._physics_process(1.0 / 30.0)
		replay_ticks += 1
	_check(app.mode == "complete" and replay_ticks > 0 and replay_ticks < 1250, "Collection replays both pairs through their own checkpoints")
	app._show_ready()
	_check(app.mode == "complete" and app.world._completion_view, "Reopening completed progress restores the saved scene")
	_check(app.journey.pairs().size() == 2, "Watching the chapter does not append or overwrite recorded pairs")
	_check(Canonical.same(_save_bytes(path), before_collection), "Whole-chapter replay and completed view write no save-generation bytes")
	var old_state: Dictionary = app.journey._state.duplicate(true)
	_press(app, "Start over")
	_press_in(app.ui.find_child("StartOverConfirm", true, false), "Cancel")
	await process_frame
	_check(app.mode == "complete" and Canonical.same(_save_bytes(path), before_collection), "Cancelling Start over preserves completed progress")
	_press(app, "Start over")
	_press_in(app.ui.find_child("StartOverConfirm", true, false), "Start over")
	await process_frame
	_check(app.mode == "ready" and app.journey.pairs().is_empty() and app.journey.stage_id() == "relay", "Confirmed Start over starts a fresh playable chapter")
	var archive := path + ".attempt-" + Canonical.digest(old_state) + ".json"
	paths.append(archive)
	var after_retry := _save_bytes(path)
	_press(app, "Replays")
	_check(app.mode == "replay_collection", "Replays remains accessible before completing the first new stage")
	var waited := 0
	while app.run_replays._scan != null and app.run_replays._scan.scan_pending() and waited < 4000:
		app.run_replays.service()
		waited += 1
		await process_frame
	var older: Button = app.overlay.find_child("RunTitle", true, false)
	_check(older != null and app.overlay.find_children("RunTitle", "Button", true, false).size() == 1, "The run before this one has a card")
	if older != null: older.pressed.emit()
	_check(app.mode == "replay", "Selecting an archived attempt opens its exact replay")
	replay_ticks = 0
	while app.mode in ["replay", "bloom"] and replay_ticks < 1250:
		# The next stage waits for its start to be worked out.
		if app.run_replays.standing():
			app.run_replays.service()
			await process_frame
		elif app.mode == "bloom": app._process(Preview.COMPLETION_DURATION)
		else: app._physics_process(1.0 / 30.0)
		replay_ticks += 1
	_check(app.mode == "ready" and app.journey.stage_id() == "relay", "Archived replay returns to the new attempt")
	_check(Canonical.same(_save_bytes(path), after_retry), "Archived replay never restores over the new attempt")
	_resume_and_storage_failures(app)
	viewport.queue_free()
	await process_frame
	for generated_path: String in paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(generated_path + suffix):
				DirAccess.remove_absolute(generated_path + suffix)
	print("AFTER YOU RELAY PREVIEW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _handed_controls() -> void:
	for left_handed: bool in [false, true]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(1600, 720)
		root.add_child(viewport)
		var app := Preview.new()
		app.journey = Journey.new(_new_path("handed-controls"))
		app.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": left_handed}
		viewport.add_child(app)
		app.set_physics_process(false)
		app.set_process(false)
		app._begin()
		await process_frame
		await process_frame
		_check(app.stick.size.is_equal_approx(Vector2(192, 192)), "Both handedness modes preserve the enlarged joystick hit area")
		_check(app.action_button.size.x >= 210 and app.finish_button.size.x >= 210, "Mirroring controls preserves action-button width")
		_check(Rect2(0, 0, 1600, 720).encloses(app.stick.get_global_rect()), "The active joystick is inside the viewport")
		_check((app.stick.get_global_rect().get_center().x > 800) == left_handed, "Handedness puts the joystick on the chosen side")
		_check_controls(app.hud, Rect2(0, 0, 1600, 720))
		viewport.queue_free()
		await process_frame


func _resume_and_storage_failures(app: Node3D) -> void:
	var path := _new_path("retry-resume")
	var storage := FailingStorage.new(path)
	app.journey = Journey.new(path, storage)
	app.journey.load_data()
	app._show_ready()
	app._begin()
	# Keep one durable interval, then force the next pause save to fail. The
	# failure is injected before any write and is consumed only once.
	for tick in range(31):
		app.advance_input({})
	var before_failure := _save_bytes(path)
	var unsaved_tick: int = app.sim.tick
	var unsaved_record: Dictionary = app.sim.export_recording()
	storage.failures_remaining = 1
	app._pause()
	_check(app.mode == "save_error" and not app.running, "A failed pause save visibly offers retry instead of discarding the live turn")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode == "save_error" and not app._leaving and app.is_inside_tree(), "Back on the solo save-error card keeps it instead of leaving unsaved")
	_check(app.sim.tick == unsaved_tick and Canonical.same(app.sim.export_recording(), unsaved_record), "Transient write failure retains the exact unsaved live interval")
	_check(Canonical.same(_save_bytes(path), before_failure), "Transient write failure leaves all existing generation bytes unchanged")
	_check(app.journey.role() == "a" and app.journey.pairs().is_empty(), "A failed draft save cannot advance accepted progress")
	_press(app, "Retry save")
	_check(app.mode == "play" and app.running and app.sim.tick == unsaved_tick, "The actual retry control saves then resumes at the same live tick")
	var reopened := Journey.new(path)
	reopened.load_data()
	_check(not reopened.read_only and Canonical.same(reopened.draft(), unsaved_record), "Successful retry is durable and replay-verifiable on a fresh coordinator")
	# A commit failure is separate from draft durability. The review stays
	# present and the earlier role must not change until its own retry wins.
	app._begin()
	var first := _fixture("relay-a")
	_to_play(app)
	_feed(app, first)
	if app.mode == "play": app._finish()
	_check(app.mode == "review", "A viable recorded turn reaches review before commit-failure injection")
	var reviewed: Dictionary = app.review.duplicate(true)
	var before_commit := _save_bytes(path)
	storage.failures_remaining = 1
	_press(app, "Save turn")
	_check(app.mode == "save_error" and app.journey.role() == "a" and app.journey.prior_recording().is_empty(), "A failed explicit commit keeps the earlier role unaccepted")
	_check(Canonical.same(app.review, reviewed) and Canonical.same(_save_bytes(path), before_commit), "Commit failure preserves the exact review and existing generation bytes")
	_press(app, "Retry save")
	_check(app.mode == "ready" and app.journey.role() == "b" and Canonical.same(app.journey.prior_recording(), reviewed), "The commit retry control accepts the same contribution exactly once")
	reopened = Journey.new(path)
	reopened.load_data()
	_check(not reopened.read_only and reopened.role() == "b" and reopened.pairs().is_empty(), "The committed earlier turn remains durable without fabricating a completed pair")
	# Resume a later player's partially recorded turn using a new coordinator
	# reading the real local file, with the exact accepted A still attached.
	app._begin()
	var receiver_inputs := _inputs(_fixture("relay-b"))
	_to_play(app)
	var start_tick: int = app.sim.tick
	var partial_ticks := start_tick + mini(47, receiver_inputs.size() - start_tick - 1)
	for index in range(start_tick, partial_ticks):
		app.advance_input(receiver_inputs[index])
	app._pause()
	var partial: Dictionary = app.sim.export_recording()
	var partial_state: Dictionary = app.sim.snapshot()
	var old_instance: int = app.sim.get_instance_id()
	var resume_bytes := _save_bytes(path)
	app.journey = Journey.new(path)
	app.journey.load_data()
	app._show_ready()
	_press(app, "Resume")
	_check(app.mode == "play" and app.running and app.sim.tick == partial_ticks, "Resume rehearsal restores the exact mid-stage tick from disk")
	_check(app.sim.get_instance_id() != old_instance and Canonical.same(app.sim.export_recording(), partial) and Canonical.same(app.sim.snapshot(), partial_state), "Resume recreates a registered engine by replaying the saved actions rather than reusing its old object")
	_check(app.journey.role() == "b" and Canonical.same(app.journey.prior_recording(), reviewed), "Resuming a later turn retains the exact accepted earlier contribution")
	_check(Canonical.same(_save_bytes(path), resume_bytes), "Opening and resuming a rehearsal do not rewrite save generations")
	app.advance_input(receiver_inputs[partial_ticks])
	app._pause()
	_check(app.mode == "paused" and app.journey.draft().duration_ticks == partial_ticks + 1, "A resumed engine remains eligible for live autosave after one more real input")


## Runs the friend's turn back up to the hand-off, leaving the live pip's controls on.
func _to_play(app: Node3D) -> void:
	var guard := 0
	while app.mode == "watch" and guard < 6000:
		app._physics_process(1.0 / 30.0)
		guard += 1
	if app._glancing: app._end_glance()
	_check(app.mode == "play" and app.running, "The hand-off gives the live pip its controls")


## Plays a recorded turn's inputs from the current tick. Every tick feeds its own
## recorded input, also while the pip dozes, so the recording keeps its hash.
func _feed(app: Node3D, record: Dictionary) -> void:
	var frames := _inputs(record)
	var guard := 0
	while app.mode == "play" and app.running and int(app.sim.tick) < frames.size() and guard < 6000:
		guard += 1
		app.advance_input(frames[int(app.sim.tick)])


func _inputs(record: Dictionary) -> Array:
	return Registry.simulation_script(Registry.RELAY).expand_recording_inputs(record)


func _press(app: Node3D, text: String) -> void:
	var button := _find_button(app.overlay, text)
	_check(button != null and not button.disabled, "The visible UI offers an enabled " + text + " control")
	if button != null and not button.disabled:
		# Exercise the actual connected button callable; do not substitute its
		# internal operation directly. Touch geometry belongs to native QA.
		button.pressed.emit()


## Presses a button inside one card (a modal over the page).
func _press_in(card: Node, text: String) -> void:
	var button := _find_button(card, text) if card != null else null
	_check(button != null, "The card offers " + text)
	if button != null: button.pressed.emit()


func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text and node.is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _save_bytes(path: String) -> Dictionary:
	var result: Dictionary = {}
	for suffix: String in ["", ".tmp", ".backup"]:
		result[suffix] = FileAccess.get_file_as_bytes(path + suffix) if FileAccess.file_exists(path + suffix) else null
	return result


func _new_path(label: String) -> String:
	var path := "user://relay-preview-" + label + "-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	paths.append(path)
	return path


func _check_controls(node: Node, bounds: Rect2) -> void:
	if node is Button and node.is_visible_in_tree():
		_check(bounds.encloses(node.get_global_rect()), "Visible preview button fits the viewport: " + str(node.text))
	for child in node.get_children():
		_check_controls(child, bounds)


func _fixture(name: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-" + name + ".json")) != OK:
		_check(false, "Fixture is readable: " + name)
		return {}
	return json.data


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
