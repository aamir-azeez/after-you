extends RefCounted
## Runs a brand new player's first opening (services/first_opening.gd) over Main: the level opens before Home is ever used,
## and the first one back from it is Home itself. Main tells it when Home is up. A phone's secure store answers the launch
## identity read frames later, and no level opens while it is out, so the opening waits for it.
## Someone who came in by a friend's link goes to the friend first: the opening is over, and the level waits in Play Solo.
##
## Host members it uses: saves, mode, invite_link_pending, _chapter_marks, _chapter_open_busy, _open_chapter_preview.
const FirstOpening = preload("res://services/first_opening.gd")
const Registry = preload("res://services/chapter_registry.gd")
var host: Node
## Tests and tools build Main by a script of their own (their scene tree has one); only the app itself opens by itself.
var by_itself := true
var value := ""
var _waiting := false
## This run of the app has opened the level: Main is built again on the way back Home.
static var _level_opened := false

func _init(main: Node = null) -> void:
	host = main

## At launch, once the save and the keepsake ledger are read.
func decide() -> void:
	if host.saves.read_only or Registry.opening_key().is_empty() or not (by_itself and _app_itself()): return
	_keep(FirstOpening.at_launch(host.saves.data.get(FirstOpening.SAVE_KEY), not host.saves.loaded_from.is_empty(), _finished_any(), _level_opened))

func active() -> bool:
	return value == FirstOpening.LEVEL

## Home is up: the level opens over it.
func home_shown() -> void:
	if active() and not _waiting: _open.call_deferred()

func _open() -> void:
	if _waiting or not _at_home(): return
	_waiting = true
	# Waited out without a word: the player asked for nothing yet.
	while _at_home() and host._chapter_open_busy(): await host.get_tree().process_frame
	_waiting = false
	if not active() or not _at_home(): return
	var key := Registry.opening_key()
	if _level_opened or key.is_empty() or not str(host.invite_link_pending).is_empty() or _finished_any():
		_keep(FirstOpening.OVER)
		return
	_level_opened = true
	host._open_chapter_preview(Registry.solo_scene(key))

func _at_home() -> bool:
	return is_instance_valid(host) and host.is_inside_tree() and host.mode == "home"

func _finished_any() -> bool:
	return FirstOpening.finished_any(host._chapter_marks())

func _keep(next: String) -> void:
	if next == value: return
	value = next
	if host.saves.data.get(FirstOpening.SAVE_KEY) != next: host.saves.update_values({FirstOpening.SAVE_KEY: next})

func _app_itself() -> bool:
	return host.get_tree().get_script() == null
