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
## A "talk" step in it is had by the level's own characters (presentation/level_talk.gd), each once until the scene has been
## watched, however often a jump is missed. play_film() plays the same kind of scene, marked "film", as a level opens (the
## descriptor's "opening", once on this phone) or as a picture inside a talk ({"kind": "film", "look": its name}).
##
## Host (relay_preview.gd) members it uses: chapter (the descriptor),
## chapter_key, world, sim, overlay, hud, soundscape, settings, controls
## (title_font), mode, _hard_on().
const LazyScripts = preload("res://services/lazy_scripts.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const TalkCurtain = preload("res://presentation/talk/talk_curtain.gd")
const MODE := "ending"
## A pip this near (m) to where the level has it as a scene ends was left there by the scene.
const SAME_PLACE := 0.1
## The steps that only put somebody somewhere.
const STAGING := ["pose", "wait"]

var host: Node
## The watched list; tests give it their own file.
var seen := EndingSeen.new()
var _player: Node
## The black a film inside a talk plays between, while there is one.
var _curtain: Control
## The wait for a talk's sound picture, and its cue.
var _heard: Tween
var _heard_cue := ""
var _then: Callable
var _mode_before := ""
var _snapshot: Dictionary = {}
var _auto_played := false
## The talks had in the scene so far, kept while a missed jump plays it again.
var _told: Dictionary = {}
## What a film hid to play, to show again.
var _covered: Dictionary = {}
## The level's own talks a scene may have by the step's id, said once for good: the opening one (a film plays once), and the closing ones in the
## level's ending, when they were never heard: a scene seen in an older version has them still to come, and once is enough. Any other is
## asked for by its id.
const CLOSING_TALKS := {"before_ending": &"before_ending", "done": &"closing"}

func _init(screen: Node) -> void:
	host = screen
	var talk: Variant = screen.get("level_talk")
	if talk != null and talk.has_signal("picture_due"): talk.picture_due.connect(picture)

## The chapter's scene data, or {} when it has none (or it does not load).
func scene() -> Dictionary:
	return _read(str(host.chapter.get("ending", "")))

func _read(name: String) -> Dictionary:
	if name.is_empty(): return {}
	# A level that is one file keeps its scene in it, as its ENDING.
	var path := name if name.begins_with("res://") else "res://content/endings/%s.gd" % name
	if not ResourceLoader.exists(path): return {}
	var script: Variant = LazyScripts.fetch(path)
	var data: Variant = script.get_script_constant_map().get("ENDING" if name == path else "DATA", {}) if script is Script else {}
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

## The finale (the friend's closing turn, the talks around the scene, the scene) still due on this phone, for this chapter (and
## this room): marked as the chapter finishes and forgotten once it has played through, so leaving in the middle never drops it.
func owed() -> bool:
	return not host._hard_on() and seen.seen(_due())

func owe(still: bool = true) -> void:
	if host._hard_on(): return
	if still: seen.mark(_due())
	else: seen.forget(_due())

func _due() -> String:
	return _due_key(level(), str(host._room_id()))

static func _due_key(level_id: String, room_id: String) -> String:
	return level_id + ":due:" + room_id

## owed() for a room that is not open (presentation/room_hub_flow.gd).
static func finale_owed(chapter_key: String, room_id: String) -> bool:
	return EndingSeen.new().seen(_due_key(chapter_key.get_slice("@", 0), room_id))

## The friend's closing turn has not been watched to its end on this phone, so it comes before the finale however often the level
## is left meanwhile.
func unwatched() -> bool:
	return not host._hard_on() and seen.seen(_turn_due())

func owe_turn(still: bool = true) -> void:
	if host._hard_on(): return
	if still: seen.mark(_turn_due())
	else: seen.forget(_turn_due())

func _turn_due() -> String:
	return _due() + ":turn"

## Back to the lobby over the scene: it ends where it is, unseen, and may play by itself again.
func abandon() -> void:
	_then = Callable()
	uncurtain()
	if not playing(): return
	_auto_played = false
	_told = {}
	_player.stop()

## A talk is paused or left while the black of a film is on its way: it goes at once and nothing starts behind the card. The
## talk's Resume asks for the same picture again, from the top.
func uncurtain() -> void:
	if not is_instance_valid(_curtain) or is_instance_valid(_player): return
	var fell := _falling()
	# It may have one more frame to go: that one must not start the film.
	_curtain.set_process(false)
	_curtain.queue_free()
	_curtain = null
	host.get("level_talk").screened = false
	if fell: _hold_talk(false)

func playing() -> bool:
	return is_instance_valid(_player) and _player.playing or _falling()

## How much of the screen's top the bar of a scene takes that a talk is had in (a share).
func barred() -> float:
	return _player.barred() if is_instance_valid(_player) and _player.playing else 0.0

## The black is on its way down and the film has not begun.
func _falling() -> bool:
	return is_instance_valid(_curtain) and _curtain.falling() and not is_instance_valid(_player)

## The picture of the scene that plays, between its bars.
func shown() -> Rect2:
	return _player.between_bars()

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
	_snapshot = _now()
	var player := _stage_player(seen.seen(level()))
	player.told = _told
	# The level's track sounds through the scene, even when it was resting between plays.
	if is_instance_valid(host.soundscape) and host.soundscape.has_method("start_scene_music"): host.soundscape.start_scene_music(str(host.chapter_key))
	# Its pips' steps and hops count from the scene's start, so a rewatch sounds the same.
	if is_instance_valid(host.soundscape) and host.soundscape.has_method("restart_steps"): host.soundscape.restart_steps()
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
	# The level's characters may have a line in it.
	var talk: Variant = host.get("level_talk")
	if talk != null: player.line_due.connect(talk.scene_line)
	player.talk_due.connect(_talk)
	player.failed.connect(_failed, CONNECT_ONE_SHOT)
	return true

## The turn as it stands, with the pips where the level's talks have them.
func _now() -> Dictionary:
	if host.sim == null: return {}
	var talk: Variant = host.get("level_talk")
	return talk.parted(host.sim.snapshot()) if talk != null and talk.has_method("parted") else host.sim.snapshot()

func _stage_player(skippable: bool) -> Node:
	var player: Node = EndingPlayer.new()
	player.name = "EndingPlayer"
	player.skippable = skippable
	player.reduced_motion = bool(host.settings.get("reduced_motion", false))
	player.soundscape = host.soundscape
	if is_instance_valid(host.controls) and host.controls.get("title_font") is Font: player.caption_font = host.controls.title_font
	host.add_child(player)
	return player

## A "talk" step: the level's talk with that id, then the scene goes on. A scene watched before has it again.
func _talk(id: String, then: Callable) -> void:
	var talk: Variant = host.get("level_talk")
	if talk == null or talk.talking():
		then.call()
		return
	var heard: bool = _player.skippable and not (talk.has_method("due") and talk.due(id))
	var closing: StringName = &"opening" if id == "open" else &"" if heard else CLOSING_TALKS.get(id, &"")
	if closing != &"" and talk.has_method(closing): talk.call(closing, then)
	elif talk.has_method("tell"): talk.tell(id, then)
	else: then.call()

# --- Films -----------------------------------------------------------------

## Whether the shown stage starts with the chapter's opening film: its first stage's first turn, once on this phone.
func opens() -> bool:
	if str(host.chapter.get("opening", "")).is_empty() or host._hard_on() or int(host.checkpoint.get("stage_index", -1)) != 0: return false
	if not host.journey.draft().is_empty() or seen.seen(level() + OPENING): return false
	if host.online_session == null: return host.role == "a"
	return not host.journey.has_method("open_turns") or int(host.journey.open_turns().get("turn", 1)) <= 2

const OPENING := ":opening"

## The film, then `then`, which calls opened() once whatever belongs to the opening is had: left before that, it plays again
## next time. One that can't play never holds the level up again.
func opening(then: Callable) -> void:
	if play_film(str(host.chapter.opening), then): return
	opened()
	then.call()

func opened() -> void:
	seen.mark(level() + OPENING)

## A talk's picture (level_talk.gd picture_due): taken when it is a film, a sound ("look" is its cue), or one the ending it is
## had in draws itself, and `done` is called after it.
func picture(look: Variant, done: Callable, taken: Array) -> void:
	if not look is Dictionary: return
	match str(look.get("kind", "")):
		"film": taken[0] = play_film(str(look.get("look", "")), done)
		"sound": taken[0] = _sound(str(look.get("look", "")), done)
		"": taken[0] = _draw(done)

## The words wait while it is heard out; a card up meanwhile asks for the picture again, from the start. A talk that has
## gone on since (Skip, leaving, another line) is not gone on again: that would cut the next one's first line.
func _sound(cue: String, done: Callable) -> bool:
	if not SoundCues.CUES.has(cue): return false
	hush()
	_heard_cue = cue
	if is_instance_valid(host.soundscape): host.soundscape.play_fixed_cue(cue)
	var run: Object = host.level_talk.run
	var line: Dictionary = run.line()
	_heard = host.create_tween()
	_heard.tween_interval((LazyScripts.fetch(str(SoundCues.CUES[cue].clip)) as AudioStream).get_length())
	_heard.tween_callback(func() -> void: if is_same(run.line(), line): done.call())
	return true

## A sound picture still being heard is over: its sound stops and nothing waits for it.
func hush() -> void:
	if _heard == null or not _heard.is_valid(): return
	_heard.kill()
	if is_instance_valid(host.soundscape) and host.soundscape.has_method("stop_cue"): host.soundscape.stop_cue(_heard_cue)

## A card is up over the talk, or gone: a film on its way and a sound picture are put aside (Resume asks for them again), and
## a scene that stands still for the talk holds whoever is acting in it.
func pause_talk(on: bool) -> void:
	if on:
		uncurtain()
		hush()
	if is_instance_valid(_player): _player.set_process(not (on and _player.stands_still()))

func _draw(done: Callable) -> bool:
	if not playing() or _falling() or not _player.draws(): return false
	# A film has put by what was over the world already: that is still what it puts back at its end.
	var before := _covered
	_cover()
	var mode: String = host.mode
	host.mode = MODE
	_player.draw_picture(func() -> void:
		host.mode = mode
		_uncover()
		_covered = before
		done.call())
	return true

## Plays the film content/endings/<name>.gd over what is shown, always skippable, and puts everything back as it was before
## `then`. False (and `then` is not called) when there is no such film. Inside a talk the screen goes black first, from the
## talk's own view, and again at the film's end.
func play_film(name: String, then: Callable) -> bool:
	if playing() or not is_instance_valid(host.world): return false
	var data := _read(name)
	if not bool(data.get("film", false)): return false
	# "friend" casts the friend's pip, whichever of the two that is on this phone.
	var talk: Variant = host.get("level_talk")
	if talk != null and str(data.get("cast", {}).get("fallback", "")) == "friend":
		data = data.duplicate(true)
		data.cast.fallback = talk.friend_slot()
	if talk == null or not talk.talking(): return _start_film(data, then)
	if EndingPlayer.go_on(host.world, data):
		then.call()
		return true
	_hold_talk(true)
	# What it says stays up until nobody sees it go.
	if is_instance_valid(talk.get("view")): talk.view.visible = true
	talk.screened = true
	if not is_instance_valid(_curtain):
		_curtain = TalkCurtain.new()
		host.overlay.add_sibling(_curtain)
	_curtain.shut(_film_in_talk.bind(data, then))
	return true

func _film_in_talk(data: Dictionary, then: Callable) -> void:
	var talk: Variant = host.get("level_talk")
	if not is_instance_valid(host.world) or not talk.talking():
		_lift()
		return
	talk.settle()
	if _start_film(data, then):
		# One that only sets the stage, or turns the view to where it then stays, has nothing to show: it is over behind the
		# same black, or that would blink twice.
		var does: Array = data.get("steps", []).map(func(step: Dictionary) -> String: return str(step.get("do", "")))
		var keeps: bool = data.get("keeps", false)
		var still: Array = STAGING + (["camera"] if keeps else [])
		if (keeps or "pose" in does) and does.all(func(step: String) -> bool: return step in still): _player.skip()
		else: _curtain.lift(Callable())
		return
	_hold_talk(false)
	then.call()
	_lift()

## The talk goes on: whatever it shows next is there already as the black goes.
func _lift() -> void:
	if playing() or not is_instance_valid(_curtain): return
	var talk: Variant = host.get("level_talk")
	talk.settle()
	_curtain.lift(_lifted)

func _lifted() -> void:
	host.get("level_talk").screened = false
	_curtain.queue_free()
	_curtain = null

func _start_film(data: Dictionary, then: Callable) -> bool:
	var player := _stage_player(true)
	player.curtain = _curtain if is_instance_valid(_curtain) else null
	_cover()
	var shown := _now().duplicate()
	var talk: Variant = host.get("level_talk")
	if talk != null and talk.has_method("mine"): shown["me"] = talk.mine()
	if not player.start(host.world, data, shown, host.overlay):
		player.queue_free()
		_uncover()
		return false
	_player = player
	_then = then
	_mode_before = host.mode
	host.mode = MODE
	if talk != null: player.line_due.connect(talk.scene_line)
	player.talk_due.connect(_talk)
	player.finished.connect(_film_over, CONNECT_ONE_SHOT)
	return true

func _film_over(_watched: bool) -> void:
	_player.queue_free()
	_player = null
	host.mode = _mode_before
	_uncover()
	var then := _then
	_then = Callable()
	if then.is_valid(): then.call()
	_lift()

## Everything over the world is put by for a film: the HUD, the cards, a talk's words and its hold on who looks where.
func _cover() -> void:
	_covered = {"hud": host.hud.visible, "overlay": host.overlay.visible, "cards": host.overlay.get_children().filter(func(card: Node) -> bool: return card is CanvasItem and card.visible)}
	for card: CanvasItem in _covered.cards: card.visible = false
	host.hud.visible = false
	host.overlay.visible = true
	_hold_talk(true)

func _uncover() -> void:
	for card: Variant in _covered.cards:
		if is_instance_valid(card): card.visible = true
	host.hud.visible = _covered.hud
	host.overlay.visible = _covered.overlay
	_covered = {}
	_hold_talk(false)

func _hold_talk(held: bool) -> void:
	var talk: Variant = host.get("level_talk")
	if talk == null or not talk.talking(): return
	if is_instance_valid(talk.get("view")): talk.view.hold(held)
	if is_instance_valid(talk.get("shot")): talk.shot.set_process(not held)

## Back during the scene: ends it where it is (a first viewing is not marked
## seen, so it stays a must-watch). A first viewing of a finale still owed goes to the chapter's page instead, so it stays owed.
## True when a scene was playing; a talk on its way to one is paused instead.
func back() -> bool:
	if not playing() or _falling(): return false
	if _player.talking(): return false
	# Out of a film inside a talk by way of its black.
	if is_instance_valid(_curtain): _player.skip()
	elif not _player.skippable and owed() and host.has_method("_hold_finale"):
		abandon()
		host._hold_finale()
	else: _player.stop()
	return true

func _finished(watched: bool) -> void:
	if watched: seen.mark(level())
	_told = {}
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
	if not is_instance_valid(host.world) or _snapshot.is_empty(): return
	var stood := {}
	for slot: String in host.world.actors:
		var actor: Node3D = host.world.actors[slot]
		stood[slot] = [actor.position, actor.facing.rotation.y]
	host.world.present(_snapshot, true)
	# A pip the scene left where it plays on still faces the way it did, and turns from there.
	for slot: String in stood:
		var actor: Node3D = host.world.actors[slot]
		if actor.position.distance_to(stood[slot][0]) > SAME_PLACE: continue
		actor.facing.rotation.y = stood[slot][1]
		actor.facing_target = stood[slot][1]
