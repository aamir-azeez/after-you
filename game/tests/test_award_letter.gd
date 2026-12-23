extends SceneTree
## The one-time award letter (content/award_letter.gd, Main._service_award_letter):
## a fresh save and an older save each see it once on Home, closing it keeps the
## flag saved so it never returns (also after a restart), the switch off never
## shows it, and it waits while Home is busy (a card up, or not on Home at all).
## The letter opens only once Home has settled (Main._home_settling: the stage
## folding in and the screen switch done), so the waits below follow that state.
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const AwardLetter = preload("res://content/award_letter.gd")
## Frames a wait may run before it counts as a real failure; a slow machine stays far inside it.
const WAIT_LIMIT := 3000

var checks := 0
var failures := 0
var _paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var original_touch := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	await _once("a fresh save", _storage())
	await _once("an existing save", _storage({"completed": {"first-steps@2": true}}))
	await _off()
	await _busy()
	await _read_only()
	_check(AwardLetter.due({}) and not AwardLetter.due({AwardLetter.SAVE_KEY: true}), "The flag alone decides whether it is due")
	Input.emulate_touch_from_mouse = original_touch
	for path: String in _paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU AWARD LETTER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _storage(saved: Variant = null) -> Storage:
	var path := "user://award-letter-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	_paths.append(path)
	var storage := Storage.new(path)
	storage.data.settings.haptics = false
	storage.data.settings.reduced_motion = true
	if saved is Dictionary:
		storage.data.merge(saved, true)
		_check(storage.flush(), "Prepare the save")
	return storage

func _boot(storage: Storage, read_only: bool = false) -> Array:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	viewport.handle_input_locally = true
	root.add_child(viewport)
	var app := Main.new()
	app.saves = storage
	viewport.add_child(app)
	# Main has loaded the save by now; a save that cannot be written is marked after that.
	if read_only: storage.read_only = true
	app.set_physics_process(false)
	app.identity_loading = false
	await _frames(3)
	return [viewport, app]

func _frames(count: int) -> void:
	for i in range(count): await process_frame

## Waits until the condition holds, up to WAIT_LIMIT frames. Returns whether it held.
func _until(condition: Callable) -> bool:
	for i in range(WAIT_LIMIT):
		if condition.call(): return true
		await process_frame
	return condition.call()

## Home has finished settling: on Home, and nothing is folding or switching screens.
func _home_settled(app: Node) -> bool:
	return app.mode == "home" and not app._home_settling()

## The game has decided about the letter once Home has settled; one more frame lets
## that settled frame's _process run the letter check.
func _decided(app: Node) -> void:
	await _until(func() -> bool: return _home_settled(app))
	await process_frame

func _letter(app: Node) -> Control:
	var node: Variant = app._award_letter
	return node if is_instance_valid(node) and not node.is_queued_for_deletion() else null

func _wait_for_letter(app: Node) -> Control:
	await _until(func() -> bool: return _letter(app) != null)
	return _letter(app)

func _saved_flag(storage: Storage) -> Variant:
	var loaded := Storage.new(storage.path)
	loaded.load_data()
	return loaded.data.get(AwardLetter.SAVE_KEY)

func _close(made: Array) -> void:
	var viewport: SubViewport = made[0]
	viewport.queue_free()
	await _until(func() -> bool: return not is_instance_valid(viewport))

func _once(label: String, storage: Storage) -> void:
	var made := await _boot(storage)
	var app: Node = made[1]
	var letter := await _wait_for_letter(app)
	_check(app.mode == "home" and letter != null, "%s sees the letter on first Home" % label)
	_check(letter != null and letter.back_button != null and letter.back_button.get_parent() != null, "%s: the letter has its Back" % label)
	_check(storage.data.get(AwardLetter.SAVE_KEY) == true and _saved_flag(storage) == true, "%s: the flag is saved as it opens" % label)
	if letter != null: letter.back_button.pressed.emit()
	await _until(func() -> bool: return _letter(app) == null)
	_check(_letter(app) == null, "%s: Back closes it" % label)
	_check(_saved_flag(storage) == true, "%s: the flag stays saved after closing" % label)
	app._show_home()
	await _decided(app)
	_check(_letter(app) == null, "%s: it does not come back on Home" % label)
	await _close(made)
	var again := await _boot(storage)
	await _decided(again[1])
	_check(again[1].mode == "home" and _letter(again[1]) == null, "%s: a restart does not bring it back" % label)
	await _close(again)

func _off() -> void:
	AwardLetter.enabled = false
	var storage := _storage()
	var made := await _boot(storage)
	await _decided(made[1])
	_check(made[1].mode == "home" and _letter(made[1]) == null, "With the switch off it never shows")
	_check(not storage.data.has(AwardLetter.SAVE_KEY), "With the switch off nothing is saved")
	AwardLetter.enabled = true
	await _close(made)

func _busy() -> void:
	# Not on Home (a chapter, a screen, the first-run flows): it waits, flag untouched.
	var storage := _storage()
	var made := await _boot(storage)
	var app: Node = made[1]
	app.mode = "settings"
	app._clear_overlay()
	# Off Home the service returns at its first check, so one frame is the whole decision.
	await process_frame
	_check(_letter(app) == null and not storage.data.has(AwardLetter.SAVE_KEY), "It never shows away from Home")
	# A card over Home keeps it waiting; it comes once the card is gone.
	app._show_home()
	app._open_whats_new_card()
	await _decided(app)
	_check(app._whats_new_card != null and _letter(app) == null, "It waits while another Home card is up")
	app._whats_new_card.close(false)
	await _until(func() -> bool: return app._whats_new_card == null or not is_instance_valid(app._whats_new_card))
	_check(await _wait_for_letter(app) != null, "It shows after the other card is gone")
	await _close(made)

func _read_only() -> void:
	var storage := _storage()
	var made := await _boot(storage, true)
	await _decided(made[1])
	_check(_letter(made[1]) == null, "A save that cannot be written never shows it (it would repeat)")
	await _close(made)

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
