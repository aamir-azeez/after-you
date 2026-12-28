extends SceneTree
## A brand new player's first opening (services/first_opening.gd, presentation/first_opening_flow.gd): who gets it, when the
## level opens (after a phone's late identity read, once, without a toast), and every way it ends. Also the other answers that
## hang on the same: Home's "next" outline, and the level's gift. With no level that opens the game (it is part of the story,
## and that is off) nothing opens and nothing is written; tests/test_story_opening.gd runs the rest with the story on.
const FirstOpening = preload("res://services/first_opening.gd")
const Flow = preload("res://presentation/first_opening_flow.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const KeepsakeLayer = preload("res://presentation/home_keepsake_layer.gd")
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const Whistles = preload("res://services/whistles.gd")
const States = preload("res://services/home_keepsake_states.gd")
var checks := 0
var failures := 0

class Saves extends RefCounted:
	var data: Dictionary = {}
	var loaded_from := ""
	var read_only := false
	func update_values(changes: Dictionary) -> bool:
		data.merge(changes, true)
		return true

class Host extends Node:
	var saves := Saves.new()
	var mode := "home"
	var invite_link_pending := ""
	var marks: Dictionary = {}
	var opened: Array = []
	var busy := false
	func _chapter_open_busy() -> bool: return busy
	func _chapter_marks() -> Dictionary: return marks
	func _open_chapter_preview(scene: String) -> void: opened.append(scene)

## The flow as the app runs it, whose own scene tree has no script.
class AppFlow extends Flow:
	func _app_itself() -> bool: return true

## The real Main, with its own busy rule and toast; only the level's scene change is left out.
class App extends Main:
	var opened: Array = []
	var refused := 0
	var marks: Dictionary = {}
	func _chapter_marks() -> Dictionary: return marks
	func _open_chapter_preview(scene: String, _replay_context: Dictionary = {}, _hard: Dictionary = {}) -> void:
		if _chapter_open_busy(): refused += 1
		else: opened.append(scene)

## A phone's secure store: each read is answered only when the test says so.
class LateSecrets extends Node:
	signal completed(id: String, operation: String, payload: Dictionary)
	signal failed(id: String, operation: String, code: String)
	var asked: Array[String] = []
	func is_available() -> bool: return true
	func get_secret(_name: String) -> String:
		asked.append("late-%d" % asked.size())
		return asked[-1]
	func put_secret(_name: String, _value: String) -> String: return "late-put"
	func remove_secret(_name: String) -> String: return "late-remove"
	## Nothing kept: a brand new install. Works offline, as the store is on the phone.
	func answer() -> void: completed.emit(asked[-1], "get", {"found": false, "value": null})

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_launches()
	if Registry.opening_key().is_empty():
		await _none()
		print("FIRST OPENING: %d checks, %d failures" % [checks, failures])
		quit(1 if failures else 0)
		return
	_check(Registry.solo_only(Registry.opening_key()) and not Registry.gift(Registry.opening_key()).is_empty(), "One offered level opens the game, and gives something")
	await _new_player()
	await _late_identity()
	await _ways_out()
	_home_next()
	print("FIRST OPENING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _launches() -> void:
	var level := FirstOpening.LEVEL
	for row: Array in [
		[null, false, false, false, level, "a brand new save starts it"],
		[null, true, false, false, "", "a save from before it never gets it"],
		[null, false, true, false, "", "finished levels without a save never get it"],
		[level, true, false, false, level, "an app closed before it was left carries on"],
		[level, true, false, true, FirstOpening.OVER, "back Home from the level ends it"],
		[level, true, true, false, FirstOpening.OVER, "progress from an older phone ends it"],
		[FirstOpening.OVER, true, false, false, FirstOpening.OVER, "over stays over"]]:
		_same(FirstOpening.at_launch(row[0], row[1], row[2], row[3]), row[4], row[5])

## No level opens the game: a new player starts on Home, with no trace of one.
func _none() -> void:
	var held: Array = Registry.keys().filter(func(key: String) -> bool: return bool(Index.data(key).opens_game))
	_check(not Index.story_on() and not held.is_empty(), "Only the story's own level opens the game, and it is off: %s" % [held])
	for key: String in held:
		_check(key not in Registry.offered_keys() and key not in Registry.shared_keys(), "%s is in no list" % key)
		_check(States.entries().all(func(entry: Dictionary) -> bool: return entry.key != key), "%s has no keepsake on Home" % key)
		_check(str(Index.data(key).home_keepsake.builder) not in KeepsakeLayer.builder_paths(), "%s's keepsake is not even loaded" % key)
	var flow := _flow()
	await _home(flow)
	_check(flow.host.opened.is_empty() and flow.host.saves.data.is_empty() and not flow.active(), "Nothing opens by itself and nothing is written")
	flow.host.free()

func _flow(saved: Variant = null) -> AppFlow:
	Flow._level_opened = false
	var host := Host.new()
	if saved != null:
		host.saves.data[FirstOpening.SAVE_KEY] = saved
		host.saves.loaded_from = "main"
	root.add_child(host)
	var flow := AppFlow.new(host)
	flow.decide()
	return flow

func _home(flow: Flow) -> void:
	flow.host.mode = "home"
	flow.home_shown()
	await process_frame
	await process_frame

func _new_player() -> void:
	var flow := _flow()
	await _home(flow)
	_same(flow.host.opened, [Registry.solo_scene(Registry.opening_key())], "A new player goes straight to the level")
	_same(flow.host.saves.data[FirstOpening.SAVE_KEY], FirstOpening.LEVEL, "The save stands at the level until it is left")
	var again := AppFlow.new(flow.host)
	flow.host.saves.loaded_from = "main"
	again.decide()
	await _home(again)
	_check(flow.host.opened.size() == 1 and not again.active(), "Back on Home it does not open again")
	flow.host.free()

## Real Main, as a phone launches it: Home is drawn, then the identity read starts and is answered frames later.
func _late_identity() -> void:
	Flow._level_opened = false
	var directory := "user://first-opening-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(directory)
	var app := App.new()
	app.saves = Storage.new(directory.path_join("journey.json"))
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	var secrets := LateSecrets.new()
	app.add_child(secrets)
	app.secrets = secrets
	secrets.completed.connect(app._secret_completed)
	var ledger: RefCounted = Whistles.new(directory.path_join("whistles.json"))
	Whistles.use_shared(ledger)
	app.first_opening = AppFlow.new(app)
	app.first_opening.decide()
	app._show_home()
	app._load_saved_identity()
	for _frame in range(8): await process_frame
	_check(app.identity_loading and app.opened.is_empty() and app.refused == 0, "Nothing is tried while the identity read is out")
	secrets.answer()
	await process_frame
	secrets.answer()
	for _frame in range(3): await process_frame
	_same(app.opened, [Registry.solo_scene(Registry.opening_key())], "The level opens once the read ends")
	_check(app.refused == 0 and not app.toast.showing() and app.toast.waiting_lines().is_empty(), "Without a refusal or a toast")
	app._show_home()
	for _frame in range(3): await process_frame
	_check(app.opened.size() == 1 and app.first_opening.value == FirstOpening.OVER, "It opens once")
	_check(not ledger.given(Registry.gift(Registry.opening_key())), "No gift before the school is finished")
	app.marks = {Registry.opening_key(): {"solo": true}}
	app.identity_loading = true
	app._show_home()
	_check(not ledger.given(Registry.gift(Registry.opening_key())), "nor while the identity read is out")
	app.identity_loading = false
	app._show_home()
	var once: int = ledger.count()
	app._show_home()
	_same([once, ledger.count()], [6, 6], "A school finished with its talk skipped gives it on Home, once")
	Whistles.use_shared(null)
	app.queue_free()
	await process_frame
	for name: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(name))
	DirAccess.remove_absolute(directory)

func _ways_out() -> void:
	var linked := _flow()
	linked.host.invite_link_pending = "friend"
	await _home(linked)
	_check(linked.host.opened.is_empty() and linked.value == FirstOpening.OVER, "A friend's link goes first")
	linked.host.free()
	var restored := _flow()
	restored.host.marks = {"first-steps@2": {"solo": true, "friend": false}}
	await _home(restored)
	_check(restored.host.opened.is_empty() and restored.value == FirstOpening.OVER, "Progress that came back ends it")
	restored.host.free()
	var older := _flow("")
	older.host.saves.data.clear()
	older.decide()
	await _home(older)
	_check(older.host.opened.is_empty() and older.host.saves.data.is_empty(), "An existing player is left alone, and nothing is written for them")
	older.host.free()
	var tool := Flow.new(Host.new())
	root.add_child(tool.host)
	tool.decide()
	_check(not tool.active(), "Main built by a test or a tool opens nothing by itself")
	tool.host.free()

## Home's "next" outline is the opening level for a new player alone.
func _home_next() -> void:
	var opening := Registry.opening_key().get_slice("@", 0)
	var other: Dictionary = States.entries().filter(func(entry: Dictionary) -> bool: return entry.id != opening)[0]
	_same(_next_outline([]), opening, "A new player's next keepsake is the opening level's")
	var finished: Array = other.places.map(func(place: String) -> Dictionary: return {"id": place, "solo": true, "friend": false})
	var next := _next_outline(finished)
	_check(not next.is_empty() and next != opening, "With any level finished it is another one, not %s" % next)

func _next_outline(earned: Array) -> String:
	for item: Dictionary in States.states(States.entries(), earned, {}, false, true).items:
		if item.look == "next": return item.id
	return ""

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
