extends SceneTree

const Actions = preload("res://presentation/action_buttons.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const RelayPreview = preload("res://relay_preview.gd")
const LighthousePreview = preload("res://lighthouse_preview.gd")
const RelayJournal = preload("res://services/relay_journey.gd")
const LighthouseJournal = preload("res://services/lighthouse_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LighthouseSimulation = preload("res://core/lighthouse/borrowed_light.gd")
const Purchases = preload("res://services/purchases.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")

# Admission is local and deterministic. This test exercises controls, not an
# SDK transaction or server entitlement, and makes no live service requests.
class LocalAccess extends Purchases:
	func _connect_native() -> bool: return true
	func refresh_customer_info() -> String: return "action-buttons-access"
	func entitled_payload(payload: Dictionary) -> bool:
		return payload == {"schema_version": 1, "entitlements": {"full_journey": {"active": true}}}
	func answer() -> void:
		customer_info = {"schema_version": 1, "entitlements": {"full_journey": {"active": true}}}
		completed.emit("action-buttons-access", "get_customer_info", customer_info)

var checks := 0
var failures := 0
var paths: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _shared_buttons()
	await _one_primary()
	await _letter_button()
	await _relay_scene(Registry.RELAY, "v2", "relay", "garden-a")
	await _relay_scene(Registry.FIRST_STEPS, "first_steps", "a-little-lift", "a-place-to-grow-a")
	await _lighthouse_scene()
	for path: String in paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU ACTION BUTTONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _shared_buttons() -> void:
	# These words are the public vocabulary, not a copy of icon/style internals.
	var expected := {"retry": "Try again", "resume": "Resume", "preview": "Preview", "save": "Save turn", "record": "Record", "finish": "Finish", "pause": "Pause", "continue": "Continue", "back": "Back", "retry_save": "Retry save"}
	for action_id: String in expected:
		var button: Button = Actions.create(action_id, func(): pass)
		_check(button.text == expected[action_id], "The shared action has its short text label: " + action_id)
		_check(button.icon != null and button.icon.get_width() > 0, "The action icon is a separate usable texture: " + action_id)
		_check(button.get_meta("action_id", "") == action_id, "Semantic metadata identifies the actual action: " + action_id)
		_check(button.custom_minimum_size.y >= 50 and button.mouse_filter == Control.MOUSE_FILTER_PASS and button.focus_mode == Control.FOCUS_ALL, "Touch size, card scrolling and keyboard focus remain available: " + action_id)
		button.free()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.handle_input_locally = true
	root.add_child(viewport)
	var calls := {"count": 0}
	var retry: Button = Actions.create("retry", func(): calls.count += 1)
	retry.position = Vector2(32, 32)
	retry.size = Vector2(210, 56)
	viewport.add_child(retry)
	await _settle()
	retry.disabled = true
	for _index in range(4):
		Actions.apply(retry, "resume")
		Actions.apply(retry, "retry")
	_check(retry.disabled and retry.text == "Try again", "Repeated presentation changes never re-enable an unavailable action")
	_check(retry.pressed.get_connections().size() == 1, "Repeated apply retains exactly the original callback connection")
	_click(viewport, retry.get_global_rect().get_center())
	await _settle()
	_check(calls.count == 0, "Real pointer input cannot activate the disabled Retry button")
	retry.disabled = false
	Actions.apply(retry, "retry")
	_check(not retry.disabled, "Applying presentation also preserves an enabled state")
	_click(viewport, retry.get_global_rect().get_center())
	await _settle()
	_check(calls.count == 1, "A real Retry click calls the original callback exactly once after repeated apply")
	var controls := ChapterControls.new()
	viewport.add_child(controls)
	var factory_calls := {"count": 0}
	var factory_button: Button = controls.button_for("retry", func(): factory_calls.count += 1)
	_check(factory_button.text == "Try again" and factory_button.icon != null and factory_button.get_meta("action_id", "") == "retry", "ChapterControls delegates semantic actions to the shared factory")
	factory_button.pressed.emit()
	_check(factory_calls.count == 1, "ChapterControls preserves the supplied action callback")
	factory_button.free()
	viewport.queue_free()
	await _settle()


## Every card has exactly one primary (white) action, the first that wants it:
## no card of the shared buttons shows two.
func _one_primary() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var controls := ChapterControls.new()
	controls.settings = {"reduced_motion": true}
	viewport.add_child(controls)
	await _settle()
	# The saved-turn card of the owner's screenshot: Resume leads, Record and the plain Redo row go quiet.
	var card: VBoxContainer = controls.card("Your turn is saved", "")
	card.add_child(controls.button_for("resume", func(): pass))
	card.add_child(controls.button_for("record", func(): pass))
	card.add_child(controls.button("Play last turn again", func(): pass))
	card.add_child(controls.button_for("replays", func(): pass))
	await _settle()
	var primaries := _primaries(card)
	_check(primaries.size() == 1 and primaries[0].get_meta("action_id", "") == "resume", "A card with Resume and Record shows one white action, Resume")
	_check(_fill(card, "record") != Actions.PRIMARY_FILL and _fill(card, "resume") == Actions.PRIMARY_FILL, "Record is drawn as an ordinary action under Resume")
	# Every shared action together on one card still has one primary; every card a screen builds from them does too.
	card = controls.card("Every action", "")
	for action_id: String in Actions.DEFINITIONS: card.add_child(controls.button_for(action_id, func(): pass))
	await _settle()
	_check(_primaries(card).size() == 1, "Every shared action on one card: exactly one primary")
	# Without a Resume, Record is the primary.
	card = controls.card("No draft", "")
	card.add_child(controls.button_for("record", func(): pass))
	card.add_child(controls.button_for("replays", func(): pass))
	await _settle()
	_check(_primaries(card).size() == 1 and _primaries(card)[0].get_meta("action_id", "") == "record", "Record leads a card with no Resume")
	# A hidden button never takes the primary from the one on screen.
	card = controls.card("Hidden", "")
	var hidden: Button = controls.button_for("resume", func(): pass)
	hidden.visible = false
	card.add_child(hidden)
	card.add_child(controls.button_for("record", func(): pass))
	await _settle()
	_check(_primaries(card).size() == 1 and _primaries(card)[0].get_meta("action_id", "") == "record", "A hidden action does not count as the card's primary")
	viewport.queue_free()
	await _settle()

func _primaries(card: Control) -> Array:
	return card.find_children("*", "Button", true, false).filter(func(button: Button) -> bool: return button.visible and bool(button.get_meta("primary", false)))

func _fill(card: Control, action_id: String) -> Color:
	for button: Button in card.find_children("*", "Button", true, false):
		if button.get_meta("action_id", "") == action_id: return (button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	return Color.TRANSPARENT

## The chapter letter's envelope on the play screen: bottom left, inside the safe
## area and clear of the stick, the action buttons and the hint line (both hands).
func _letter_button() -> void:
	for left_handed in [false, true]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(1280, 720)
		root.add_child(viewport)
		var controls := ChapterControls.new()
		controls.settings = {"reduced_motion": true, "left_handed": left_handed}
		viewport.add_child(controls)
		await _settle()
		var button: Button = controls.letter_button
		_check(not button.visible, "The envelope stays away from a chapter with no letter until it is offered")
		controls.offer_letter(Registry.RELAY)
		controls.show_play()
		await _settle()
		var rect := button.get_global_rect()
		_check(button.visible and button.is_visible_in_tree() and rect.position.x < 120.0 and rect.end.y > 360.0 and rect.size.x >= 44.0, "The envelope sits at the bottom left (left handed %s): %s" % [left_handed, str(rect)])
		_check(controls.ui.get_global_rect().encloses(rect), "The envelope stays inside the safe area (left handed %s)" % left_handed)
		for other: Control in [controls.stick, controls.action_button, controls.finish_button, controls.hint_label, controls.pause_button]:
			_check(not rect.intersects(other.get_global_rect()), "The envelope clears %s (left handed %s)" % [other.name, left_handed])
		var asked := {"count": 0}
		controls.letter_requested.connect(func(): asked.count += 1)
		button.pressed.emit()
		_check(asked.count == 1, "Tapping the envelope asks for the letter")
		viewport.queue_free()
		await _settle()


func _relay_scene(chapter: String, fixture_directory: String, first_stage: String, next_recording: String) -> void:
	var path := _new_path(chapter.replace("@", "-"))
	_check(Retained.seed(path,chapter),"Old control fixtures retain their authored simulation pin")
	var seed := RelayJournal.new(path, null, chapter)
	seed.load_data()
	var seeded := seed.accept_recording(_fixture(fixture_directory + "/" + first_stage + "-a.json"))
	seeded = seed.accept_recording(_fixture(fixture_directory + "/" + first_stage + "-b.json")) and seeded
	_check(seeded and seed.pairs().size() == 1, "The controls test begins with a real verified saved checkpoint: " + chapter)
	if not seeded: return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var app := RelayPreview.new()
	app.chapter_key = chapter
	app.journey = RelayJournal.new(path, null, chapter)
	app.settings = _settings()
	viewport.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.world.set_process(false)
	await _settle()
	app.backgrounded = false
	_check(app.mode == "ready" and app.journey.pairs().size() == 1, "The actual scene opens at the retained checkpoint: " + chapter)
	if app.mode == "ready":
		var simulation: Script = Registry.simulation_script(chapter)
		var inputs: Array = simulation.expand_recording_inputs(_fixture(fixture_directory + "/" + next_recording + ".json"))
		_exercise_scene(app, path, inputs, chapter)
	viewport.queue_free()
	await _settle()


func _lighthouse_scene() -> void:
	var path := _new_path("lighthouse")
	var fixture := _fixture("lighthouse/first-two-v3.json")
	var seed := LighthouseJournal.new(path)
	seed.load_data()
	var seeded := seed.accept_recording(fixture.pairs[0].a)
	seeded = seed.accept_recording(fixture.pairs[0].b) and seeded
	_check(seeded and seed.pairs().size() == 1, "Lighthouse begins with an actual verified saved checkpoint")
	if not seeded: return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var access := LocalAccess.new()
	var app := LighthousePreview.new()
	app.journey = LighthouseJournal.new(path)
	app.settings = _settings()
	app.purchase_service_factory = func(): return access
	viewport.add_child(app)
	app.set_physics_process(false)
	app.world.set_process(false)
	_check(app.mode == "access_check", "Lighthouse controls do not bypass the existing admission boundary")
	access.answer()
	var deadline := Time.get_ticks_msec() + 30000
	while app.mode == "loading" and Time.get_ticks_msec() < deadline: await process_frame
	_check(app.mode == "ready" and app.journey != null, "The local admission answer and real journal loader reach ready")
	app.set_process(false)
	app.backgrounded = false
	if app.mode == "ready":
		_exercise_scene(app, path, LighthouseSimulation.expand_recording_inputs(fixture.pairs[1].a), "Lighthouse")
	viewport.queue_free()
	await _settle()


func _exercise_scene(app: Node3D, path: String, inputs: Array, chapter: String) -> void:
	var accepted_bytes := _accepted_bytes(app.journey)
	if not _press_action(app.controls.overlay, "record", chapter): return
	for index in range(20): app.advance_input(inputs[index])
	var live_tick: int = app.sim.tick
	var live_record: Dictionary = app.sim.export_recording()
	app.controls.pause_button.pressed.emit()
	_check(app.mode == "paused" and not app.running and live_tick == 20, "The actual Pause callback holds a partial recording: " + chapter)
	_check(_accepted_bytes(app.journey) == accepted_bytes, "Pause cannot alter accepted pairs or checkpoint bytes: " + chapter)
	var saved_before_resume := _save_bytes(path)
	if not _press_action(app.controls.overlay, "resume", chapter): return
	_check(app.mode == "play" and app.running and app.sim.tick == live_tick and Canonical.same(app.sim.export_recording(), live_record), "Resume retains the exact tick and recorded inputs: " + chapter)
	_check(_save_bytes(path) == saved_before_resume, "Resume rewrites no primary, backup or temporary save bytes: " + chapter)
	app.controls.pause_button.pressed.emit()
	var saved_before_retry := _save_bytes(path)
	var draft_before_retry: Dictionary = app.journey.draft()
	if not _press_action(app.controls.overlay, "retry", chapter): return
	_check(app.mode == "play" and app.running and app.sim.tick == 0, "Retry starts this current turn again from tick zero: " + chapter)
	_check(_accepted_bytes(app.journey) == accepted_bytes, "Retry preserves accepted recordings and the current checkpoint bytes: " + chapter)
	_check(_save_bytes(path) == saved_before_retry and Canonical.same(app.journey.draft(), draft_before_retry), "Starting Retry keeps the last durable draft until new input is saved: " + chapter)
	for index in range(7): app.advance_input(inputs[index])
	app.controls.pause_button.pressed.emit()
	_check(app.mode == "paused" and int(app.journey.draft().get("duration_ticks", -1)) == 7, "The new rehearsal saves only its seven new ticks, not the old twenty: " + chapter)
	_check(_accepted_bytes(app.journey) == accepted_bytes, "Saving the retried draft leaves all accepted progress unchanged: " + chapter)
	var reopened: RefCounted = LighthouseJournal.new(path) if chapter == "Lighthouse" else RelayJournal.new(path, null, app.chapter_key)
	reopened.load_data()
	_check(not reopened.read_only and int(reopened.draft().get("duration_ticks", -1)) == 7 and _accepted_bytes(reopened) == accepted_bytes, "A fresh journal reads the new draft and the exact old checkpoint: " + chapter)


func _press_action(node: Node, action_id: String, chapter: String) -> bool:
	var button := _find_action(node, action_id)
	var available: bool = button != null and not button.disabled
	_check(available, "The real scene exposes an enabled semantic " + action_id + " action: " + chapter)
	if available: button.pressed.emit()
	return available


func _find_action(node: Node, action_id: String) -> Button:
	if node is Button and node.is_visible_in_tree() and node.get_meta("action_id", "") == action_id: return node
	for child: Node in node.get_children():
		var found := _find_action(child, action_id)
		if found != null: return found
	return null


func _accepted_bytes(journal: RefCounted) -> PackedByteArray:
	return JSON.stringify(Canonical.normalized({"pairs": journal.pairs(), "checkpoint": journal.checkpoint(), "prior": journal.prior_recording()})).to_utf8_buffer()


func _save_bytes(path: String) -> Dictionary:
	var result: Dictionary = {}
	for suffix: String in ["", ".tmp", ".backup"]:
		result[suffix] = FileAccess.get_file_as_bytes(path + suffix) if FileAccess.file_exists(path + suffix) else null
	return result


func _fixture(name: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string("res://tests/fixtures/" + name)) != OK or not json.data is Dictionary:
		_check(false, "The independent recording fixture is readable: " + name)
		return {}
	return json.data


func _settings() -> Dictionary:
	return {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}


func _new_path(label: String) -> String:
	var path := "user://test-action-buttons-" + label + "-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	paths.append(path)
	return path


func _click(viewport: SubViewport, point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		viewport.push_input(event, true)


func _settle() -> void:
	await process_frame
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
