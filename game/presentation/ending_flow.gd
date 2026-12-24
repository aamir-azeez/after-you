extends RefCounted
## A chapter screen's ending scene (services/ending_scene.gd): the descriptor's
## "ending" played in the screen's own world once its last turn is done, before
## the completion card; a room's other phone, open in the room as the friend's
## closing turn lands, plays that turn back first, then the same scene. The first time on this phone it plays through with no
## skip (services/ending_seen.gd); after that a tap skips it, and the finished
## chapter's card offers it again (room action "ending"). A missed Jump prompt shows the fell-in-the-water card, whose Try again
## plays the scene over from its start; nothing of the prompts is recorded, saved or sent. Hard runs, replays
## and a finished chapter reopened later never start it by themselves.
##
## Host (relay_preview.gd) members it uses: chapter (the descriptor),
## chapter_key, world, sim, overlay, hud, soundscape, settings, controls
## (title_font), mode, _hard_on().
const LazyScripts = preload("res://services/lazy_scripts.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const MODE := "ending"

var host: Node
## The watched list; tests give it their own file.
var seen := EndingSeen.new()
var _player: Node
var _then: Callable
var _mode_before := ""
var _snapshot: Dictionary = {}
var _auto_played := false

func _init(screen: Node) -> void:
	host = screen

## The chapter's scene data, or {} when it has none (or it does not load).
func scene() -> Dictionary:
	var name := str(host.chapter.get("ending", ""))
	if name.is_empty(): return {}
	var path := "res://content/endings/%s.gd" % name
	if not ResourceLoader.exists(path): return {}
	var script: Variant = LazyScripts.fetch(path)
	var data: Variant = script.get_script_constant_map().get("DATA", {}) if script is Script else {}
	return data if data is Dictionary and EndingScene.check(data).is_empty() else {}

## Whether the chapter's scene has the talk `id` in it, so nobody plays that before or after the scene.
func has_talk(id: String) -> bool:
	return scene().get("steps", []).any(func(step: Dictionary) -> bool: return step.do == "talk" and step.id == id)

func level() -> String:
	return str(host.chapter_key).get_slice("@", 0)

## Whether the finished chapter's card offers the scene again.
func offered() -> bool:
	return not host._hard_on() and not scene().is_empty()

## Whether this phone asks for the scene's one-button prompt: the pip a hold
## asks of (`slot`) is steered here, so only the player who steers it sees it.
## Solo and local play, one person steering both, always ask. Online, the other
## player's phone just plays it.
func asked(slot: String) -> bool:
	if host.get("online_session") == null: return true
	var journey: Variant = host.get("journey")
	if journey == null or not journey.has_method("open_turns"): return true
	var mine := str(journey.open_turns().get("player_slot", ""))
	return mine.is_empty() or mine == slot

func playing() -> bool:
	return is_instance_valid(_player) and _player.playing

## The scene by itself, after the last turn: once per screen, however often its
## card is drawn again. False when it does not play (see play()).
func play_once(then: Callable) -> bool:
	if _auto_played: return false
	_auto_played = play(then)
	return _auto_played

## Plays the scene, then calls `then`. False (and `then` is not called) when
## there is nothing to play: the caller goes on at once.
func play(then: Callable) -> bool:
	if playing() or host._hard_on() or not is_instance_valid(host.world): return false
	var data := scene()
	if data.is_empty(): return false
	_snapshot = host.sim.snapshot() if host.sim != null else {}
	var player: Node = EndingPlayer.new()
	player.name = "EndingPlayer"
	player.skippable = seen.seen(level())
	player.reduced_motion = bool(host.settings.get("reduced_motion", false))
	player.soundscape = host.soundscape
	# The level's track sounds through the scene, even when it was resting between plays.
	if is_instance_valid(host.soundscape) and host.soundscape.has_method("start_scene_music"): host.soundscape.start_scene_music(str(host.chapter_key))
	# Its pips' steps and hops count from the scene's start, so a rewatch sounds the same.
	if is_instance_valid(host.soundscape) and host.soundscape.has_method("restart_steps"): host.soundscape.restart_steps()
	if is_instance_valid(host.controls) and host.controls.get("title_font") is Font: player.caption_font = host.controls.title_font
	host.add_child(player)
	for child: Node in host.overlay.get_children():
		host.overlay.remove_child(child)
		child.queue_free()
	host.hud.visible = false
	if not player.start(host.world, data, _snapshot, host.overlay):
		player.queue_free()
		return false
	player.asked_of = {"carrier": asked(player.slots.carrier), "other": asked(player.slots.other)}
	_player = player
	_then = then
	_mode_before = host.mode
	host.mode = MODE
	player.finished.connect(_finished, CONNECT_ONE_SHOT)
	player.failed.connect(_failed, CONNECT_ONE_SHOT)
	return true

## Back during the scene: ends it where it is (a first viewing is not marked
## seen, so it stays a must-watch). True when a scene was playing.
func back() -> bool:
	if not playing(): return false
	_player.stop()
	return true

func _finished(watched: bool) -> void:
	if watched: seen.mark(level())
	_hand_back()
	var then := _then
	_then = Callable()
	if then.is_valid(): then.call()

## A missed jump: the player has already handed the world back; the fell-in-the-water card follows, and its Try again plays
## the scene over from its start (a fresh play, the same as the first). Not watched, so nothing is marked seen, and nothing
## of the miss is kept: no recording, save or request.
func _failed(slot: String) -> void:
	_hand_back()
	var then := _then
	_then = Callable()
	host.show_ending_fall(slot, func() -> void: play(then))

func _hand_back() -> void:
	var player := _player
	_player = null
	if is_instance_valid(player): player.queue_free()
	host.mode = _mode_before
	host.overlay.visible = false
	if is_instance_valid(host.world) and not _snapshot.is_empty(): host.world.present(_snapshot, true)
