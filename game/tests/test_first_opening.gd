extends SceneTree
## A brand new player's first opening (services/first_opening.gd, presentation/first_opening_flow.gd): who gets it, its steps
## in order with the empty ones left out, and every way it ends.
const FirstOpening = preload("res://services/first_opening.gd")
const Flow = preload("res://presentation/first_opening_flow.gd")
const Registry = preload("res://services/chapter_registry.gd")
var checks := 0
var failures := 0

class Saves extends RefCounted:
	var data: Dictionary = {}
	var loaded_from := ""
	var read_only := false
	func update_values(changes: Dictionary) -> bool:
		data.merge(changes, true)
		return true

class Wardrobe extends RefCounted:
	var shown := 0
	func available() -> bool: return true
	func show_wardrobe(_from: String) -> void: shown += 1

class Host extends Node:
	var saves := Saves.new()
	var mode := "home"
	var invite_link_pending := ""
	var wardrobe_flow := Wardrobe.new()
	var marks: Dictionary = {}
	var opened: Array = []
	func _names_scope() -> Dictionary: return {}
	func _chapter_marks() -> Dictionary: return marks
	func _open_chapter_preview(scene: String) -> void: opened.append(scene)

## The flow as the app runs it, whose own scene tree has no script; `picks` stands for a step that has something to show.
class AppFlow extends Flow:
	var picks := false
	func _app_itself() -> bool: return true
	func _pick_personality() -> bool:
		if picks: host.mode = "wardrobe"
		return picks

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_launches()
	await _new_player()
	await _steps()
	await _ways_out()
	print("FIRST OPENING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _launches() -> void:
	var first := FirstOpening.STEPS[0]
	var last := FirstOpening.STEPS[-1]
	for row: Array in [
		[null, false, false, false, first, "a brand new save starts it"],
		[null, true, false, false, "", "a save from before it never gets it"],
		[null, false, true, false, "", "finished levels without a save never get it"],
		[last, true, false, false, last, "an app closed halfway carries on"],
		[last, true, false, true, FirstOpening.OVER, "back Home from the level ends it"],
		[last, true, true, false, FirstOpening.OVER, "progress from an older phone ends it"],
		[FirstOpening.OVER, true, false, false, FirstOpening.OVER, "over stays over"],
		["gone", true, false, false, last, "a step no longer there goes on with the last"]]:
		_same(FirstOpening.at_launch(row[0], row[1], row[2], row[3]), row[4], row[5])
	_same(FirstOpening.after(last), FirstOpening.OVER, "Nothing follows the last step")
	_check(not Registry.opening_key().is_empty() and Registry.solo_only(Registry.opening_key()), "One offered level opens the game")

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
	_same(flow.host.opened, [Registry.solo_scene(Registry.opening_key())], "With nothing to pick, a new player goes straight to the level")
	_same(flow.host.saves.data[FirstOpening.SAVE_KEY], FirstOpening.STEPS[-1], "The save stands at the level until it is left")
	var again := AppFlow.new(flow.host)
	flow.host.saves.loaded_from = "main"
	again.decide()
	await _home(again)
	_check(flow.host.opened.size() == 1 and not again.active(), "Back on Home it does not open again")
	flow.host.free()

func _steps() -> void:
	var flow := _flow()
	flow.picks = true
	await _home(flow)
	_check(flow.host.opened.is_empty() and flow.step == FirstOpening.STEPS[1], "A step with something to show opens first")
	await _home(flow)
	_same(flow.host.opened.size(), 1, "The next one follows when the player is back")
	flow.host.free()

func _ways_out() -> void:
	var linked := _flow()
	linked.host.invite_link_pending = "friend"
	await _home(linked)
	_check(linked.host.opened.is_empty() and linked.step == FirstOpening.OVER, "A friend's link goes first")
	linked.host.free()
	var restored := _flow()
	restored.host.marks = {"first-steps@2": {"solo": true, "friend": false}}
	await _home(restored)
	_check(restored.host.opened.is_empty() and restored.step == FirstOpening.OVER, "Progress that came back ends it")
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

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
