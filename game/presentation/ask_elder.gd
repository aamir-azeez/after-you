extends RefCounted
## "Ask Elder Cane" in a level: the button beside Pause (chapter_controls.gd show_elder). The hint of a stage is a list of steps of
## any length (services/level_words.gd steps), and each step costs one whistle (services/whistles.gd). The first is asked for by
## the button itself: the pip toots, Elder turns up and says it (level_talk.gd visit), and the turn's clock stands still. After
## that the button opens the hint card (hint_card.gd): the steps heard so far to read again, free, and the next one to ask for.
##
## On with the story (content/chapters/index.gd STORY), when no hint is shown for free any more. Solo and friend rooms; not in
## Hard or a duel. Nothing of it is in the simulation, a recording or a checkpoint.
const Index = preload("res://content/chapters/index.gd")
const Items = preload("res://services/items.gd")
const Whistles = preload("res://services/whistles.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelWords = preload("res://services/level_words.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ELDER := "elder"

## The level (relay_preview.gd).
var level: Node
var _call: CanvasLayer
## What is asked at every redraw, worked out once a turn: the place, its steps ([] in Hard and in a duel) and its run.
var _at := []
var _steps := PackedStringArray()
var _place := ""
var _run := ""

static func on() -> bool:
	return Index.story_on()

func _init(owner_level: Node) -> void:
	level = owner_level

## Every step of the hint for the pip and stage being played, in the wording being played.
func steps() -> PackedStringArray:
	var at := [int(level.checkpoint.get("stage_index", -1)), level.role]
	if at == _at: return _steps
	_at = at
	_steps = PackedStringArray()
	if at[0] < 0 or at[0] >= level.definition.stages.size() or level._hard_on() or level._duel_room(): return _steps
	var stage: Dictionary = level.definition.stages[at[0]]
	var solo: bool = level.online_session == null
	_place = "%s|%s" % [stage.id, level.role]
	_run = _run_key()
	_steps = LevelWords.steps(level.chapter_key, str(Registry.stage_presentation(level.chapter_key, stage).get("hint_" + level.role, "")), solo)
	return _steps

func _run_key() -> String:
	return "solo|" + level.chapter_key if level.online_session == null else "room|" + str(level.journey.snapshot().get("room_id", ""))

## The steps of this place already paid for. A newer build may have fewer steps than were heard.
func heard() -> int:
	var all := steps().size()
	return mini(Whistles.shared().heard(_run, _place), all)

func _can_ask() -> bool:
	return on() and level.mode == "play" and level.running and level.journey != null and not level.memory_wait.waiting() and not steps().is_empty()

## After each redraw of the HUD.
func update() -> void:
	if not on(): return
	var shown := _can_ask()
	level.controls.show_elder(shown, Whistles.shared().count() if shown else 0, shown and heard() > 0, ask)

## The level went back to its first stage: a new run. A Hard one has no hints of its own to forget.
func level_restarted() -> void:
	if on() and not level._hard_on(): Whistles.shared().forget_run(_run_key())

## The button's tap.
func ask() -> void:
	if not _can_ask(): return
	if heard() == 0: next()
	else: _open_card()

## One whistle for the next step.
func next() -> void:
	if not _can_ask() or heard() >= steps().size(): return
	if Whistles.shared().count() < 1:
		_buy()
		return
	# As a pause does: what was played is on the phone before anything else happens.
	if not level._persist_draft(): return
	if not Whistles.shared().blow(_run, _place):
		level._toast(_why(""))
		return
	if is_instance_valid(level.elder_host): level.elder_host.wardrobe_client().sync()
	if _call == null:
		_call = LazyScripts.fetch("res://presentation/whistle/whistle_call.gd").new()
		level.add_child(_call)
	var step := heard()
	level.level_talk.visit(_call, {"id": "hint", "speaker": ELDER, "mood": "normal", "text": steps()[step - 1], "view": "level", "dots": [step, steps().size()]})

## Stops the turn for a card over the level. `shown` is that card: closing it plays on.
func _hold_for(card: Callable) -> void:
	if not level._persist_draft(): return
	level._hand_solo_time()
	level.play_chat.close_picker()
	level.stick.release()
	level.mode = "paused"
	level.running = false
	level.hud.visible = false
	var shown: Control = card.call()
	if shown == null: _play_on()
	else: shown.closed.connect(_play_on)

func _play_on() -> void:
	if is_instance_valid(level) and level.is_inside_tree() and level.mode == "paused": level._start_play()

func _open_card() -> void:
	var card: Script = LazyScripts.fetch("res://presentation/hint_card.gd")
	_hold_for(func() -> Control: return card.open(level.controls.ui, steps(), heard(), Whistles.shared().count(), next))

## None left: the one buy card, or why it can't open now.
func _buy() -> void:
	if OfflineHold.refuse(level._toast): return
	var host: Node = level.elder_host
	if not is_instance_valid(host) or host.wardrobe_client().scope().is_empty():
		level._toast(_why("items_disabled"))
		return
	var buying: Script = LazyScripts.fetch("res://presentation/item_buy.gd")
	_hold_for(func() -> Control: return buying.open(level.controls.ui, host, Items.WHISTLE, update, null, 1, false))

static func _why(code: String) -> String:
	return LazyScripts.fetch("res://presentation/item_buy.gd").error_line(code)
