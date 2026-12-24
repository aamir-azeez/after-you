extends RefCounted
## Runs a brand new player's first opening (services/first_opening.gd) over Main: each step in its order, a step that has
## nothing to show left out. Main tells it when Home is up; a step that opens a screen over Home goes on when the player is
## back. The level opens last, before Home is ever used, and the first one back from it is Home itself.
## Someone who came in by a friend's link goes to the friend first: the opening is over, and the level waits in Play Solo.
##
## Host members it uses: saves, mode, invite_link_pending, _chapter_marks, _open_chapter_preview.
const FirstOpening = preload("res://services/first_opening.gd")
const Registry = preload("res://services/chapter_registry.gd")
var host: Node
## Tests and tools build Main by a script of their own (their scene tree has one); only the app itself opens by itself.
var by_itself := true
var step := ""
## This run of the app has opened the level: Main is built again on the way back Home.
static var _level_opened := false

func _init(main: Node = null) -> void:
	host = main

## At launch, once the save and the keepsake ledger are read.
func decide() -> void:
	if host.saves.read_only or not (by_itself and _app_itself()): return
	_keep(FirstOpening.at_launch(host.saves.data.get(FirstOpening.SAVE_KEY), not host.saves.loaded_from.is_empty(), _finished_any(), _level_opened))

func active() -> bool:
	return FirstOpening.active(step)

## Home is up: the next step that has something to show opens over it.
func home_shown() -> void:
	if active(): _go_on.call_deferred()

func _go_on() -> void:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.mode != "home": return
	if not str(host.invite_link_pending).is_empty() or _finished_any(): _keep(FirstOpening.OVER)
	while active():
		var now := step
		if now != FirstOpening.STEPS[-1]: _keep(FirstOpening.after(now))
		if call("_" + now): return

# --- The steps: true when one opened something, false when it has nothing to show -----------------

## How your pip talks, then the one thing it has to put on. Both open over Home and go on when the player is back.
func _wardrobe() -> bool:
	return _pick_personality() or _put_on_pack()

## ELDER CANE'S QUESTION goes here (four pips, each with an answer, pick how yours talks): nothing to show until it is built.
func _pick_personality() -> bool:
	return false

## THE FIRST WARDROBE PAGE goes here: a new pip has Sleep and nothing else to put on. The Wardrobe itself is never opened
## for this, since it offers every other pack too.
func _put_on_pack() -> bool:
	return false

## The two-name page as a step of its own would go here. The level's own characters ask for the name
## (presentation/level_talk.gd ask_for_name), so there is nothing to show.
func _name() -> bool:
	return false

func _school() -> bool:
	var key := Registry.opening_key()
	if key.is_empty(): return false
	_level_opened = true
	host._open_chapter_preview(Registry.solo_scene(key))
	return true

func _finished_any() -> bool:
	return finished_any(host._chapter_marks())

## Whether any level is finished, by solo or friend marks ({key: {"solo", "friend"}}).
static func finished_any(marks: Dictionary) -> bool:
	return marks.values().any(func(mark: Dictionary) -> bool: return bool(mark.get("solo", false)) or bool(mark.get("friend", false)))

func _keep(next: String) -> void:
	if next == step: return
	step = next
	if host.saves.data.get(FirstOpening.SAVE_KEY) != next: host.saves.update_values({FirstOpening.SAVE_KEY: next})

func _app_itself() -> bool:
	return host.get_tree().get_script() == null
