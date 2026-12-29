extends RefCounted
## "Ask Elder Cane" in a level: the button beside Pause (chapter_controls.gd show_elder). The hint of a stage is a list of steps of
## any length (services/level_words.gd steps), and each step costs one whistle (services/whistles.gd). The first is asked for by
## the button itself: the pip toots, Elder turns up and says it (level_talk.gd visit), and the turn's clock stands still. After
## that the button opens the hint card (hint_card.gd): the steps heard so far to read again, free, and the next one to ask for.
##
## On with the story (content/chapters/index.gd STORY), when no hint is shown for free any more: solo, friend rooms, Hard and
## duels alike. The turn's clock counts the simulation's ticks, so a hint stops it just as a pause does. Nothing of it is in
## the simulation, a recording or a checkpoint.
const Index = preload("res://content/chapters/index.gd")
const Items = preload("res://services/items.gd")
const Whistles = preload("res://services/whistles.gd")
const Registry = preload("res://services/chapter_registry.gd")
const CastNames = preload("res://services/cast_names.gd")
const LevelWords = preload("res://services/level_words.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ELDER := "elder"

## The level (relay_preview.gd).
var level: Node
var _call: CanvasLayer
## What is asked at every redraw, worked out once a turn: the place, its steps and its run.
var _at := []
var _steps := PackedStringArray()
var _place := ""
var _run := ""
var _names_pip := false
var _filled_for := ""
var _filled := PackedStringArray()

static func on() -> bool:
	return Index.story_on()

func _init(owner_level: Node) -> void:
	level = owner_level

## Every step of the hint for the pip and stage being played, in the wording being played.
func steps() -> PackedStringArray:
	var raw := _raw_steps()
	if not _names_pip: return raw
	var names: String = level.level_talk.standing(CastNames.OTHER_TOKEN + CastNames.PLAYED_TOKEN)
	if names != _filled_for:
		_filled_for = names
		# Each step on its own: the words with no name take a capital where they start a sentence.
		_filled = PackedStringArray(Array(raw).map(level.level_talk.standing))
	return _filled

## The steps as the words have them, looked up once a turn; one may still name a pip's player.
func _raw_steps() -> PackedStringArray:
	var at := [int(level.checkpoint.get("stage_index", -1)), level.role]
	if at == _at: return _steps
	_at = at
	_steps = PackedStringArray()
	_names_pip = false
	if at[0] < 0 or at[0] >= level.definition.stages.size(): return _steps
	var stage: Dictionary = level.definition.stages[at[0]]
	var solo: bool = level.online_session == null
	_place = "%s|%s" % [stage.id, level.role]
	_run = _run_key()
	_steps = LevelWords.steps(level.chapter_key, str(Registry.stage_presentation(level.chapter_key, stage).get("hint_" + level.role, "")), solo)
	_names_pip = Array(_steps).any(CastNames.names_pip)
	_filled_for = ""
	return _steps

## Whose heard steps these are: a solo level's normal and Hard runs keep their own, and each room (a duel's and a Hard one
## too) its own.
func _run_key() -> String:
	if level.online_session != null: return "room|" + str(level.journey.snapshot().get("room_id", ""))
	return ("hard|" if level._hard_on() else "solo|") + level.chapter_key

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
	level.controls.show_elder(shown, Whistles.shared().count() if shown else 0, heard() if shown else 0, steps().size() if shown else 0, ask)

## The level went back to its first stage: a new run.
func level_restarted() -> void:
	if on(): Whistles.shared().forget_run(_run_key())

## The button's tap.
func ask() -> void:
	if not _can_ask(): return
	level.level_talk.read_names_again()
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
	if is_instance_valid(level.player_host): level.player_host.wardrobe_client().sync()
	_call = level.level_talk.whistle()
	var step := heard()
	level.level_talk.visit(_call, {"id": "hint", "speaker": ELDER, "mood": "normal", "text": steps()[step - 1], "view": "level", "count": [step, steps().size()]})

## Stops the turn for a card over the level. False, with nothing stopped, when the turn could not be saved.
func _stop_turn() -> bool:
	if not level._persist_draft(): return false
	level._hand_solo_time()
	level.play_chat.close_picker()
	level.stick.release()
	# An open throw aim waits, frozen, as under a pause; _start_play lets it sweep on.
	if level.ability_turn.throw_aiming(): level.controls.throw_aim.hold(true)
	level.mode = "paused"
	level.running = false
	level.hud.visible = false
	return true

## A card has come up over the level: the turn waits behind it, and goes on as it closes.
func _wait_behind(card: Control) -> void:
	if level.mode == "play" and _stop_turn(): card.closed.connect(_play_on)

func _play_on() -> void:
	if is_instance_valid(level) and level.is_inside_tree() and level.mode == "paused": level._start_play()

func _open_card() -> void:
	if not _stop_turn(): return
	var card: Script = LazyScripts.fetch("res://presentation/hint_card.gd")
	var shown: Control = card.open(level.controls.ui, steps(), heard(), Whistles.shared().count(), next)
	shown.closed.connect(_play_on)

## None left: the one buy card, or why it can't open now.
func _buy() -> void:
	if OfflineHold.refuse(level._toast): return
	var host: Node = level.player_host
	if not is_instance_valid(host):
		level._toast(PlayerCopy.ITEM_PLAY_ONCE_WHISTLES)
		return
	# A solo level may have to make and link the player's friend code first (level_account.gd), and then goes on by itself.
	if host.has_method("ready_to_buy") and not await _get_ready(host): return
	if host.wardrobe_client().scope().is_empty():
		level._toast(_why("items_disabled"))
		return
	var buying: Script = LazyScripts.fetch("res://presentation/item_buy.gd")
	# Every card it opens, also the one it opens again after a pack or a new price, stops the turn.
	buying.open(level.controls.ui, host, Items.WHISTLE, update, null, 1, false, _wait_behind)

## True once the buy card may open. While there is something to wait for, a card says so and holds the turn; closing it
## gives the turn back and no buy card follows.
func _get_ready(host: Node) -> bool:
	var wait: Variant = null
	if host.set_up_needed():
		if not _stop_turn(): return false
		wait = InGameModal.open(level.controls.ui, "BuyWait", PlayerCopy.PLATFORM_GAMES_CHECKING)
		wait.closed.connect(_play_on)
	var why: String = await host.ready_to_buy(wait)
	if not is_instance_valid(level) or not level.is_inside_tree(): return false
	if typeof(wait) != TYPE_NIL:
		# The player closed it, or the level moved on behind it.
		if not is_instance_valid(wait) or wait.is_queued_for_deletion(): return false
		var held: bool = level.mode == "paused"
		wait.close()
		if not held: return false
	if not why.is_empty():
		level._toast(why)
		return false
	update()
	# Not while the turn has moved on, or when the server's count still holds one.
	return _can_ask() and Whistles.shared().count() == 0

static func _why(code: String) -> String:
	return LazyScripts.fetch("res://presentation/item_buy.gd").error_line(code)
