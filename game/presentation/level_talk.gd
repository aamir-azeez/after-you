extends RefCounted
## A level's talking characters on its screen (relay_preview.gd, or any screen with the same members). The words are data
## (services/talk_script.gd), services/talk_cues.gd says when something is due, services/talk_run.gd walks a talk from line to
## line, and this shows it, all three looks through one player (presentation/talk/talk_view.gd):
##   a talk that holds the level (a panel, a big moment, any question) stops the turn between two ticks, so it takes no turn
##   time, in a duel either; it can be skipped, a pause holds it, and leaving in the middle plays it from the top next time;
##   bubbles in play come up over their speaker while the turn goes on, and Skip ends the ones on screen.
## A talk is over for good once it ended or was skipped (the run's `seen`), unless it is asked for again (tell()).
##
## Online each phone has its own talk, from its own copy of the words: nothing waits for the friend, nothing is sent and the
## recording is unchanged. The player is "orange" of the script and the friend is "blue", whatever their colours. What a
## finished turn had said over it is kept on this phone by its recording hash (services/talk_notes.gd) for its replay.
##
## The friend's replay, before the live turn and then beside it, says that turn's lines every time, heard before or not: the
## ones its note keeps, or without one those a watcher of its own (_theirs) finds as it plays.
##
## Host members it uses: chapter, chapter_key, online_session, world, settings, controls, play_chat, journey, checkpoint, role,
## sim, mode, running, hud, overlay, stick, soundscape, pollen_scope, player_scope(), _pause(), _leave(),
## _waiting_partner_name().
const Registry = preload("res://services/chapter_registry.gd")
const Typed = preload("res://services/typed_values.gd")
const AskElder = preload("res://presentation/ask_elder.gd")
const Whistles = preload("res://services/whistles.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkRun = preload("res://services/talk_run.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkNotes = preload("res://services/talk_notes.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const StoryLayer = preload("res://content/story/layer.gd")
const Personality = preload("res://services/personality.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const TalkView = preload("res://presentation/talk/talk_view.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const TalkStock = preload("res://presentation/talk/talk_stock.gd")
const TalkShot = preload("res://presentation/talk/talk_shot.gd")
const TalkPanel = preload("res://presentation/talk/talk_panel.gd")
const TalkRoom = preload("res://presentation/talk/talk_room.gd")
const EndingWay = preload("res://services/ending_way.gd")
const WaitFraming = preload("res://presentation/wait_framing.gd")
const BadgeLabel = preload("res://presentation/kit/badge_label.gd")
const TalkBubbles = preload("res://presentation/talk/talk_bubbles.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const TalkCorner = preload("res://presentation/talk/talk_corner.gd")
const SoundWord = preload("res://presentation/talk/sound_word.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const TalkActs = preload("res://presentation/talk/talk_acts.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const DisplayNames = preload("res://services/display_names.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const CastNames = preload("res://services/cast_names.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
## The screen's mode while a talk holds the level.
const MODE := "talk"
## The screen's mode while the last bubbles of a finished turn are read, before its card.
const TAIL_MODE := "bubble_tail"
const HOOKS := {"ask_for_name": &"ask_for_name", "give_hint_items": &"give_hint_items"}
## How high (cm) over its floor a lit place is and how far its light goes, when it does not say; and round somebody, in their
## own heights, how far it goes and how clear the dark is there.
const LIT_UP := 90.0
const LIT_WIDE := 160.0
const LIT_ROUND := 1.3
const LIT_CLEAR := 0.6
## About how tall a goal's bell stands (m), for what must not cover it.
const BELL_TALL := 1.2
signal line_due(line: Dictionary)
## A picture the script asks for between two lines: `look` {"kind": "film", "look": its name}. Whoever draws that kind takes it
## (`taken[0] = true`) and calls `done`.
signal picture_due(look: Dictionary, done: Callable, taken: Array)

var host: Node
var cues := TalkCues.new()
var run := TalkRun.new()
var notes := TalkNotes.new()
var bubbles := TalkBubbles.new()
## What everyone does as they talk, and the places the talk file names for it.
var acts := TalkActs.new()
var _spots := {}
## The drawings and what stands about, got ready while the level loads and shared by everything here that draws.
var stock := TalkStock.new()
## Somebody turning up to say one line (visit()): what brings them, and the line until it is up.
var _arrival: CanvasLayer
var _visit_lines: Array = []
## The pips' name tags, put away while somebody visits: they would lie over what is being talked about.
var _tags: Array[Node3D] = []
var _visiting := false
## Seconds the HUD takes to come back after a visit.
const HUD_BACK := 0.2
## What is pushed rocks so far (degrees) to either side, so many times, in so many seconds.
const ROCKS := 2.5
const ROCK_TIMES := 3.0
const ROCK_TIME := 1.8
## The tints and hushes of the level's talks (a story file's "airs"), and the one that is up.
var _airs := {}
var _air: ColorRect
## The round window up over the talk.
var _window: Control
## Who is far away in the level's talks (a story file's "calls"), the one of the talk that is on, the line it waits before, and
## whether it has begun.
var _calls := {}
var _call := {}
var _waits: Dictionary = {}
var _begun := false
## The level's one whistle (whistle/whistle_call.gd).
var _whistle: CanvasLayer
## The black of a film is over the talk (ending_flow.gd): no word starts before it is gone.
var screened := false
## The place in the talk of the line or picture up, from 0.
var _number := 0
## The stage the world shows.
var _place := ""
var view: Control
var shot: Node
var _sounds := {}
var _then: Callable
var _before := {}
## Slot -> its pip's personality, read as a turn or a talk starts, and with it the friend's name.
var _tempers := {}
var _friend := ""
var _fixed := false
var _me := "p0"
var _live := "p0"
## In a talk the friend's pip set off beside the live turn (talk_cues.gd "either"): that pip, "" otherwise.
var _came := ""
## The bubble talks of the turn being played: [[tick, talk id]], and the ones an earlier try of it already showed.
var _said: Array = []
var _shown := {}
var _turn := ""
## The turn's slot: what it said and did is kept there while it is unfinished.
var _slot := ""
## The friend's turn replaying: its recording and pip, the watcher over it, the talks it has said and, for a turn with no note,
## on which of its ticks. _watching: before the live turn; _alongside: beside it, from the friend's tick _from to _till of the
## live one; _carried: the live turn takes over from that playback, with what is up.
var _their_hash := ""
var _their_slot := ""
var _theirs: TalkCues
var _heard := {}
var _found: Array = []
var _hushed := false
var _watching := false
var _alongside := false
var _carried := false
var _from := 0
var _till := 0
## The last tick of the replay that was shown: a jump past it is a skip.
var _last := 0
## The live turn's last tick with a hand on the controls, and the friend's pip's height the tick before.
var _acted := -TICK_RATE
var _their_height := 0
const TICK_RATE := 30
## A replayed turn's bubbles still to come, and whether that turn has a note.
var _again: Array = []
var _noted := false
## The note of the turn that plays back ({} none): its "tempers" and "me".
var _as_then := {}
## Another turn was shown since this one was last played.
var _away := false
## How many stage talks stay owed at once, over every level and room.
const STAGE_TALKS_KEPT := 16
## The full talk this turn has set off and not had to its end: it comes again as the turn goes on, also in a new screen.
var _owed := ""

func _init(screen: Node) -> void:
	host = screen
	cues.line_due.connect(_due)
	# Methods, never lambdas: a lambda that names this object keeps it, and what it holds, alive for good.
	cues.talk_due.connect(_talk_due)
	cues.waited_for.connect(_leave_note)
	run.line_up.connect(_line_up)
	run.hook_due.connect(_hook_due)
	run.ended.connect(_ended)
	bubbles.over.connect(_bubbles_over)
	bubbles.acts = acts
	bubbles.speaks = _heard_from
	acts.figure = figure
	acts.aimed = _aimed
	acts.look = _look_there
	acts.sticker = _sticker_too
	acts.other = _show_doing
	acts.shake = _shake
	acts.glance = _glance
	acts.rock = _rock

## Reads the chapter's talk. A hard run stays quiet, and so does the page that only checks a level's access: it has no world
## yet, and the level sets up again once it has.
func setup() -> void:
	if not is_instance_valid(host.world): return
	var path := Registry.talk(host.chapter_key)
	if path.is_empty(): return
	var level := StoryLayer.told(TalkScript.read(path), Dressing.STORIES.get(host.chapter_key, {}))
	# Somebody asked for a hint still sounds as they do (visit).
	_sounds = level.get("sounds", {})
	if host._hard_on(): return
	_spots = level.get("spots", {})
	_airs = level.get("airs", {})
	_calls = level.get("calls", {})
	cues.at_goal = _at_goal
	var lines := TalkCues.of(level)
	cues.setup(lines)
	if "talk_cast" in host.world: host.world.talk_cast = level.get("cast", {})
	# By who they are here ("orange" is a pip), so a pip's marks are loaded ahead too.
	for look: Array in _looks(lines): Sticker.ask(stock, who(look[0]), look[1])
	warm()

## Has both pips drawn for their stickers while the level loads, as soon as they are in the world: the very first drawing of
## a pip can take long enough to stop a talk in the middle of its first line.
func warm() -> void:
	if not cues.active() or host.world.actors.is_empty(): return
	_cast()
	for slot: String in Cast.PIP_COLOURS:
		if _pip(slot) != null: Sticker.pip_picture(_pip(slot), slot, "normal", str(_tempers.get(slot, "")), _warmed)

## The picture is kept by kit/pip_snapshots.gd for whoever asks next.
func _warmed(_key: String, _texture: Texture2D) -> void:
	pass

func _talk_due(id: String) -> void:
	if not run.due(_id(id)):
		_owed = ""
		return
	if not _watching:
		_owed = id
		_leave_note()
	_hold_for([id], _had)

func _had() -> void:
	if _owed.is_empty(): return
	_owed = ""
	_leave_note()

## Whether a talk holds a turn being played.
func in_turn() -> bool:
	return talking() and not _owed.is_empty()

func _at_goal() -> bool:
	return host.sim != null and host.sim.has_method("stands_at_goal") and host.sim.stands_at_goal()

# --- What the screen tells it ---------------------------------------------

## The talks still to hear as the shown stage opens, before its first turn: the level's own, then the stage's.
func opens() -> bool:
	if not cues.active(): return false
	_look_about(_stage())
	_tell_world()
	return not _opening().is_empty()

func opening(then: Callable) -> void:
	_hold_for(_opening(), then)

func has_opening() -> bool:
	return not cues.held("open").is_empty()

func _opening() -> Array[String]:
	if not host.journey.draft().is_empty() or not _first_turn(): return []
	var stage := _stage()
	return _left((cues.held("open") if int(host.checkpoint.get("stage_index", -1)) == 0 else ([] as Array[String])) + cues.held("stage_open", stage))

## The talks that hold the level and are still to come on this phone, for whoever in it stands somewhere until one is had
## (content/story/seats.gd): the level's opening one only while it is really going to be had.
func ahead() -> Array[String]:
	var opening_ones := cues.held("open")
	var next := _opening()
	return cues.full_ones().filter(func(id: String) -> bool: return id in next if id in opening_ones else run.due(_id(id)))

func _tell_world() -> void:
	if is_instance_valid(host.world) and "talks_ahead" in host.world: host.world.talks_ahead = ahead()

## Whether this player has not played in the shown stage yet.
func _first_turn() -> bool:
	if host.online_session == null: return host.role == "a"
	return not host.journey.has_method("open_turns") or int(host.journey.open_turns().get("turn", 1)) <= 2

func _stage() -> String:
	return str(host.journey.stage_id()) if host.journey.has_method("stage_id") else ""

## Whether the full talk of `moment` ("open", "done", a talk's id) is still to come.
func due(moment: String) -> bool:
	return not cues.talk(moment).is_empty() and run.due(_id(moment))

## A stage is over: what is said about it, then `then`.
func stage_over(stage: String, then: Callable) -> void:
	_played_out = true
	_hold_for(_left(cues.held("stage_done", stage)), _stage_had.bind(stage, then))

func _stage_had(stage: String, then: Callable) -> void:
	if not _stage_talk_due(stage): forget_stage_talk()
	then.call()

## The talk about a finished stage is kept as owed from before the turn that finishes it is saved or sent, so that a level
## left in the middle of it, for good too, or a turn confirmed only later, still has it to give. `turn`: that turn's recording
## hash. One a level and room.
func owe_stage_talk(stage: String, turn: String) -> void:
	if not _stage_talk_due(stage): return
	forget_stage_talk()
	# A room left for good is never opened again, so only the newest few are kept.
	var kept := run.seen.levels().filter(func(id: String) -> bool: return ":after:" in id)
	for id: String in kept.slice(0, maxi(0, kept.size() - STAGE_TALKS_KEPT + 1)): run.seen.forget(id)
	run.seen.mark(_stage_mark() + turn)

func owes_stage_talk(stage: String, turn: String) -> bool:
	return run.seen.seen(_stage_mark() + turn) and _stage_talk_due(stage)

## Drops what this level and room still had to give, but for `turn`'s: it was had, or that turn no longer closes the stage
## the level stands after.
func forget_stage_talk(turn: String = "") -> void:
	var mine := _stage_mark()
	for id: String in run.seen.levels():
		if id.begins_with(mine) and id != mine + turn: run.seen.forget(id)

func _stage_mark() -> String:
	return _id("after:%s:" % host._room_id())

func _stage_talk_due(stage: String) -> bool:
	return not _left(cues.held("stage_done", stage)).is_empty()

## The last stage is done and the ending is next.
func before_ending(then: Callable) -> void:
	_played_out = true
	_hold_for(_left(cues.held("before_ending")), then)

## The closing talk, or `then` at once when there is none left to hear.
func closing(then: Callable) -> void:
	_played_out = true
	var left := _left(cues.held("done"))
	for id: String in cues.held("done"):
		if id not in left: _settle(cues.talk(id))
	_hold_for(left, then)

## However a talk ends, heard, skipped or had long ago, whoever sat down in it sits (services/talk_actions.gd "rest").
func _settle(lines: Array) -> void:
	for line: Dictionary in _spoken(lines, false):
		for act: Dictionary in _does(line): acts.settle(who(str(line.get("speaker", ""))) if act.who.is_empty() else act.who, act.do)

## A room the friend finished while this phone was away still has its closing talk to come: `waited`, this phone last saw it
## unfinished (services/stamp_book.gd waits()). Any other finished game was over before, whatever was heard of the level since.
func left_off(waited: bool) -> bool:
	return waited and due("done")

## Plays a talk once more because the player asked: nothing about it is written.
func tell(id: String, then: Callable) -> void:
	_hold_for([id], then, true)

func turn_began(state: Dictionary) -> void:
	if not cues.active(): return
	if not _carried:
		clear()
		_heard = {}
	_acted = -TICK_RATE
	var turn := _turn_of(state)
	if turn != _turn: _shown = {}
	_said = []
	_owed = ""
	_live_turn(turn, state)
	for id: String in _shown: cues.again(id)
	# A talk left unheard by a restart comes again when its moment does.
	for id: String in cues.full_ones():
		if run.due(_id(id)): cues.again(id)
	cues.turn_began(state)
	_friend_beside(state)
	_leave_note()

## A turn is played on from its middle: after a pause nothing has changed, but a turn saved by an earlier visit, or one
## another was watched in between, needs to know its stage, its speakers and what stands where.
func turn_goes_on(state: Dictionary) -> void:
	if not cues.active(): return
	var turn := _turn_of(state)
	if turn != _turn or _away: _picked_up(turn, state)
	if not _owed.is_empty() and host.mode == "play" and not talking(): _talk_due(_owed)

func _picked_up(turn: String, state: Dictionary) -> void:
	if not _carried:
		clear()
		_heard = {}
	var other := turn != _turn
	_live_turn(turn, state)
	var left := notes.left(_slot) if other else {}
	if other:
		# Gone on with in a new screen: what was said before leaving stays with the turn, and is not said again once heard.
		_shown = {}
		_said = left.get("said", []).filter(func(entry: Array) -> bool: return int(entry[0]) <= int(state.get("tick", 0)))
		for entry: Array in _said:
			if not run.due(_id(str(entry[1]))): _shown[str(entry[1])] = true
		var owed := str(left.get("owed", ""))
		_owed = owed if not owed.is_empty() and run.due(_id(owed)) else ""
	cues.goes_on(state, left.get("did", []))
	_friend_beside(state)

## Kept as it comes, for a turn that is left before it is done. The friend's turn being watched is not this one.
func _leave_note() -> void:
	if not _slot.is_empty() and not _watching: notes.leave(_slot, _said, cues.waited_seen(), _owed)

static func _turn_of(state: Dictionary) -> String:
	return "%s:%d" % [state.get("stage_id", ""), int(state.get("turn_number", 1))]

func _live_turn(turn: String, state: Dictionary) -> void:
	_turn = turn
	_played_out = false
	_slot = TurnTries.slot_for(host.journey, host.chapter_key, host.online_session != null)
	_away = false
	_watching = false
	_alongside = false
	_live = str(state.get("active_slot", "p0"))
	_cast()
	_tell_world()
	_look_about(str(state.get("stage_id", "")))

## The friend's turn starts playing back; `recording` is that turn's.
func watch_began(stage_id: String, recording: Dictionary = {}, state: Dictionary = {}) -> void:
	if not cues.active(): return
	clear()
	_watching = true
	_alongside = false
	_carried = false
	_played_out = false
	_away = true
	_live = str(state.get("active_slot", _live))
	_cast()
	_tell_world()
	_look_about(stage_id)
	_their_turn(str(recording.get("recording_hash", "")), _live)
	_last = 0
	if _noted: return
	_theirs.rest(state)
	for event: String in ["turn", "watch"]: _theirs.raise(event, stage_id, int(state.get("turn_number", 0)))

## A turn goes on from tick `tick`: a watched friend's turn is followed from there.
func _their_turn(recording_hash: String, slot: String) -> void:
	_their_hash = recording_hash
	_their_slot = slot
	_replay(recording_hash)
	_heard = {}
	_found = []
	_hushed = false
	_their_height = 0
	_theirs = TalkCues.new()
	_theirs.setup(cues._cues)
	_theirs.story_only = true
	_theirs.at_goal = _at_goal
	_theirs.line_due.connect(_their_due)
	_theirs.talk_due.connect(_their_talk)

## A talk that holds the level comes in a playback too; beside a live turn only the live pip brings one on.
func _their_talk(id: String) -> void:
	if _watching: _talk_due(id)

func step(state: Dictionary, input: Dictionary = {}) -> void:
	if not cues.active(): return
	# The friend's first, so that what both would say is theirs.
	if _alongside: _their_step(state, input)
	cues.step(state)

## One tick of the friend's turn as it is watched.
func watched(state: Dictionary) -> void:
	if not cues.active() or _theirs == null: return
	var tick := int(state.get("tick", 0))
	if _skips(tick, tick, state): return
	if _noted: replay_step(tick)
	else: _theirs.step(state)

## Whether the replay was skipped to `tick`, the friend's `at`: that stays quiet. Skipped ticks are stepped unseen.
func _skips(tick: int, at: int, state: Dictionary) -> bool:
	var skipped := tick > _last + 1
	_last = tick
	if not skipped: return false
	_hushed = true
	bubbles.clear()
	while not _again.is_empty() and int(_again[0][0]) <= at: _again.pop_front()
	if _theirs != null: _theirs.rest(state)
	return true

## The watched turn is over and the live one takes over, with what is up. `whole`: nothing of it is left to play beside.
func watch_over(whole := false) -> void:
	if _watching:
		_watching = false
		_carried = true
	if whole: _keep_theirs()

## Whether the friend's replay runs beside the turn going on at `state`, and from where it is taken up.
func _friend_beside(state: Dictionary) -> void:
	var carried := _carried
	_carried = false
	var prior: Variant = host.journey.prior_recording() if host.journey.has_method("prior_recording") else null
	var till := int(host.sim.replay_ticks()) if host.sim != null and host.sim.has_method("replay_ticks") else 0
	if not prior is Dictionary or till <= 0:
		if carried: _keep_theirs()
		_theirs = null
		_again = []
		return
	var fresh: bool = not carried or str(prior.get("recording_hash", "")) != _their_hash
	if fresh: _their_turn(str(prior.get("recording_hash", "")), _other(_live))
	_their_slot = _other(_live)
	_till = till
	_from = maxi(0, int(prior.get("duration_ticks", 0)) - till)
	var at := _from + int(state.get("tick", 0))
	# What the playback before this turn said, or would have, is over.
	while at > 0 and not _again.is_empty() and int(_again[0][0]) <= at: _again.pop_front()
	_last = int(state.get("tick", 0))
	_alongside = _last < _till
	if fresh and not _noted:
		var view := _their_view(state, false)
		if at > 0: _theirs.goes_on(view.merged({"turn_number": int(state.get("turn_number", 1)) - 1}, true))
		else: _theirs.turn_began(view.merged({"turn_number": int(state.get("turn_number", 1)) - 1}, true))
	if _noted and at == 0: replay_step(0)

func _their_step(state: Dictionary, input: Dictionary) -> void:
	var tick := int(state.get("tick", 0))
	if float(input.get("move_x", 0.0)) != 0.0 or float(input.get("move_z", 0.0)) != 0.0 or bool(input.get("interact", false)): _acted = tick
	_alongside = tick < _till
	if _skips(tick, _from + tick, state): return
	if _noted: replay_step(_from + tick)
	else: _theirs.step(_their_view(state, tick - _acted >= TICK_RATE))

## `state` as the friend's watcher sees it. The level does not say who did what to it, so it is the friend's while the live
## pip's controls are left alone.
func _their_view(state: Dictionary, idle: bool) -> Dictionary:
	var events: Array = state.get("events", []) if idle else []
	var height := int(state.get("players", {}).get(_their_slot, {}).get("height", 0))
	if _their_height > height + 2: events = events + ["drop"]
	_their_height = height
	return state.merged({"active_slot": _their_slot, "context_action": {}, "events": events, "not_theirs": not idle}, true)

## A line of the friend's replay: once in it, heard before or not.
func _their_due(line: Dictionary) -> void:
	if not line.has("speaker"): return
	var talk := str(line.get("talk", ""))
	if not talk.is_empty():
		if _heard.has(talk) or not _watching and _shown.has(talk): return
		_heard[talk] = true
		if not _noted: _found.append([int(host.sim.get("tick")) + (0 if _watching else _from) if host.sim != null else 0, talk])
	var came := _came
	_came = _their_slot
	_say_replayed(line)
	_came = came

## A line of a turn that plays back. Held fast, lines come quicker than they are read: only the newest waits.
func _say_replayed(line: Dictionary) -> void:
	if PlaybackPace.of(host.world) > 1.0: bubbles.drop_waiting()
	bubbles.replayed = true
	var tempers := _tempers
	var me := _me
	if not _as_then.is_empty():
		_tempers = _as_then.tempers
		_me = _as_then.me
	_say(line)
	_tempers = tempers
	_me = me
	bubbles.replayed = false

## A friend's turn with no note keeps what its replay said, once all of it was shown.
func _keep_theirs() -> void:
	if _theirs != null and not _noted and not _hushed: _keep(_their_hash, _found.slice(0, TalkNotes.MAX_SAID))

## A saved turn plays again: its own bubbles come up on their ticks, said as they were then.
func replaying(recording: Dictionary) -> void:
	if not cues.active(): return
	clear()
	_away = true
	_theirs = null
	_alongside = false
	_last = 0
	_live = str(host.sim.get("active_slot"))
	_cast()
	_replay(str(recording.get("recording_hash", "")))

func _replay(recording_hash: String) -> void:
	var note := notes.of(recording_hash)
	_again = note.get("said", []).duplicate()
	_noted = not note.is_empty()
	# Who talked how then, for its replayed lines only: a live line beside it keeps today's.
	_as_then = note

## One tick of the saved turn as it plays again.
func replayed(tick: int) -> void:
	if not _skips(tick, tick, {}): replay_step(tick)

func replay_step(tick: int) -> void:
	while not _again.is_empty() and int(_again[0][0]) <= tick:
		var lines := cues.talk(str(_again.pop_front()[1]))
		if lines.is_empty() or TalkCues.full(lines[0]): continue
		if _theirs != null: _their_due(lines[0])
		else: _say_replayed(lines[0])

## What the finished turn had said over it, for keep().
func said() -> Array:
	return _said.duplicate(true)

func keep(recording_hash: String, entries: Array) -> void:
	_keep(recording_hash, entries)
	_keep_theirs()
	_shown = {}

func _keep(recording_hash: String, entries: Array) -> void:
	if not entries.is_empty(): notes.keep(recording_hash, {"tempers": _tempers, "me": _me, "said": entries})

func clear() -> void:
	bubbles.clear()

## The screen has something else to show: a talk still going is forgotten, with what was to follow it, and plays from the top
## when it is due again.
func abandon() -> void:
	if run.running: cues.again(run.on().trim_prefix(_id("")))
	run.abandon()
	bubbles.clear()
	_then = Callable()
	_drop()

# --- The hooks -------------------------------------------------------------

## ASK FOR THE NAME, then go on with it or without it: `then` is called with the name the server has checked, or "" for no
## name. The names page opens over the level (presentation/level_account.gd), only online and only where the server takes
## both names; nothing typed is kept or shown before the server's check.
func ask_for_name(then: Callable) -> void:
	var account: Node = host.player_account()
	if account != null: await account.ask_names()
	if is_instance_valid(host): then.call(checked_name())

## THE HINT ITEMS a level gives in a talk (its descriptor's gift): the whistles, the player's at once, online or not
## (services/whistles.gd give). While players have no use for them yet the answer is "", so the line about them is not said.
func give_hint_items(then: Callable) -> void:
	# Taken first: it says whose they are.
	var account: Node = host.player_account()
	Whistles.shared().give(Registry.gift(host.chapter_key))
	if account != null: account.wardrobe_client().sync()
	then.call("whistles" if AskElder.on() else "")

func checked_name() -> String:
	var scope: Dictionary = host.pollen_scope.call() if host.pollen_scope.is_valid() else host.player_scope()
	if scope.is_empty(): return ""
	return str(DisplayNames.shared().own(str(scope.server), str(scope.owner)).get("confirmed", ""))

## The names of the pips' players for the words of a talk (services/cast_names.gd called()): the player's own once it is checked
## and the friend's as their name tag has it, on whichever pip is "orange" in this talk.
func called() -> Dictionary:
	return _called(_friend, _me, _seats()[TalkScript.PLAYER])

## The same for what is read outside a talk (a letter, a goal's line): "orange" is whoever holds this phone, so on the blue pip's
## a letter from {blue_name} to {orange_name} is from the orange pip to the blue one.
func called_here() -> Dictionary:
	var me := _mine()
	return _called(_friend_name(), me, me)

## The name on each pip's tag as it speaks, by slot, whoever the words call orange.
func tags() -> Dictionary:
	var said := _called(_friend, _me, "p0")
	return {"p0": said.orange_name, "p1": said.blue_name}

## A line that stands on the screen while a turn is played, with the names in it. Asked for every tick, so they are read when
## another turn is shown, when the screen changes its mode, and by read_names_again(), never in between.
func standing(text: String) -> String:
	if not CastNames.names_pip(text): return text
	var shown: int = host.sim.get_instance_id() if host.sim != null else 0
	if _standing.is_empty() or _standing.shown != shown or _standing.mode != host.mode: _standing = {"shown": shown, "mode": host.mode, "said": called_here()}
	return CastNames.put(text, _standing.said)

## The name of `slot`'s pip, read as standing() does.
func name_of(slot: String) -> String:
	return standing("{orange_name}" if slot == _mine() else "{blue_name}")

var _standing := {}

## Has the next standing() read the names afresh: a friend may have joined, or changed theirs, within the turn.
func read_names_again() -> void:
	_standing = {}

## The slot of the pip being played: this phone's own in a room, and solo the one the journey's turn steers, also while another
## turn plays back before it. With no turn to play (a saved replay, a finished level) it is the pip of the turn shown.
func _playing() -> String:
	if host.online_session != null: return _mine()
	var slot: String = host.journey.player_slot() if host.mode != "replay" and host.journey != null and host.journey.has_method("player_slot") else ""
	if slot.is_empty() and host.sim != null: slot = str(host.sim.get("active_slot"))
	return "p1" if slot == "p1" else "p0"

## `me`: this player's slot, `orange`: the slot the words call orange. A pip with no player's name has the list's for its own colour.
func _called(friend: String, me: String, orange: String) -> Dictionary:
	var own := DisplayNames.short(checked_name())
	var pips := CastNames.called({"orange_name": own if me == "p0" else friend, "blue_name": friend if me == "p0" else own})
	var first := _playing() == "p0"
	pips[CastNames.PLAYED] = pips.orange_name if first else pips.blue_name
	if host.online_session == null: pips[CastNames.OTHER] = pips.blue_name if first else pips.orange_name
	else: pips[CastNames.OTHER] = friend if not friend.is_empty() else CastNames.UNNAMED
	if orange != "p0": pips.merge({"orange_name": pips.blue_name, "blue_name": pips.orange_name}, true)
	if not own.is_empty(): pips.name = own
	return pips

## "" in solo, and where a name tag has only a stand-in ("a friend", or "A player" for a hidden name): that pip goes by the list's.
func _friend_name() -> String:
	if host.online_session == null or not host.journey.has_method("snapshot"): return ""
	var shown: String = host._waiting_partner_name(host.journey.snapshot())
	return DisplayNames.short(shown) if shown not in [FriendNicknames.FALLBACK, PlayerCopy.PUBLIC_A_PLAYER] else ""

# --- Who is who ------------------------------------------------------------

## Read once as a turn or a talk starts, so a changed personality counts from the next one.
func _cast() -> void:
	_me = _mine()
	_tempers = {_me: Personality.own(host.settings), _other(_me): Personality.SOLO_FRIEND if host.online_session == null else Personality.of_friend(host._partner_personality())}
	_friend = _friend_name()

## A script's speakers as the pips here. "orange" is whoever holds this phone and "blue" the friend, whatever their colours,
## except in a talk whose cue is "fixed" (a picture in it shows which pip did it). "pip" is whose turn it is, "friend" the other.
func _seats() -> Dictionary:
	var you := "p0" if _fixed else _me
	return {TalkScript.PLAYER: you, TalkScript.FRIEND: _other(you), "pip": _got(), "friend": _other(_got())}

## The pip the talk is about: the one being played, or the friend's that got there.
func _got() -> String:
	return _live if _came.is_empty() else _came

## `lines` in the words of the pips here, with every answer already picked that is not this player's to give: they answer for
## their own pip, and in solo for the pip whose turn it is. `asking` false: a bubble in play asks nothing.
func _spoken(lines: Array, asking := true) -> Array:
	var seats := _seats()
	var tempers := {"both": _tempers.get(_me, "")}
	var others: Array = []
	for speaker: String in seats:
		tempers[speaker] = _tempers.get(seats[speaker], "")
		var mine: bool = seats[speaker] == _me or (speaker == "pip" and host.online_session == null)
		if not asking or not mine: others.append(speaker)
	return TalkCues.pages(TalkScript.spoken(lines, tempers, others))

## A sticker that knows the two pips here: what they wear, and how each of them is.
func _sticker() -> Control:
	var made := Sticker.new()
	made.reduced = bool(host.settings.get("reduced_motion", false))
	made.stock = stock
	made.pips = _pip
	made.figure = figure
	made.tempers = _tempers
	return made

func _pip(slot: String) -> Node3D:
	return host.world.actors.get(slot)

## The slot of the pip this phone plays.
func mine() -> String:
	return _mine()

func _mine() -> String:
	if host.online_session == null: return "p0"
	var turns: Dictionary = host.journey.open_turns() if host.journey.has_method("open_turns") else {}
	if turns.has("player_slot"): return str(turns.player_slot)
	# The room is a whole copy: only read where the turns do not say.
	return str(host.journey.snapshot().get("player_slot", "p0")) if host.journey.has_method("snapshot") else "p0"

## The pip that is not this phone's.
func friend_slot() -> String:
	return _other(_mine())

static func _other(slot: String) -> String:
	return "p1" if slot == "p0" else "p0"

## A script's speaker as somebody here: a pip's slot, a character's id, or "both".
func who(speaker: String) -> String:
	return _seats().get(speaker, speaker)

## Where a speaker stands: a pip, or a character the world placed (world.talkers).
func figure(id: String) -> Node3D:
	if not is_instance_valid(host.world): return null
	var figures: Variant = host.world.get("actors") if id in ["p0", "p1", "both"] else host.world.get("talkers")
	var found: Variant = figures.get("p0" if id == "both" else id) if figures is Dictionary else null
	return found if found is Node3D and found.visible else null

func _id(moment: String) -> String:
	return "%s:%s" % [str(host.chapter_key).get_slice("@", 0), moment]

func _left(ids: Array[String]) -> Array[String]:
	return ids.filter(func(id: String) -> bool: return run.due(_id(id)))

# --- Lines in play ---------------------------------------------------------

func _due(line: Dictionary) -> void:
	if line.has("points"): host.controls.point_at(str(line.points))
	if not line.has("speaker"): return
	var talk := str(line.get("talk", ""))
	if not talk.is_empty():
		# The friend's replay has said it.
		if _heard.has(talk): return
		# A retried turn meets it again: it stays in the turn's note and is not said twice.
		if not _shown.has(talk) and not run.due(_id(talk)): return
		if not _said.any(func(entry: Array) -> bool: return entry[1] == talk):
			_said.append([int(host.sim.get("tick")) if host.sim != null else 0, talk])
			_leave_note()
		if _shown.has(talk): return
		_shown[talk] = true
	_say(line)

## Every bubble opens here: a line in play, one of a replayed turn, one over a film or an ending.
func _say(line: Dictionary) -> void:
	# Chatter the player has turned off counts as had: it is not saved up for when the switch is back on.
	if line.get("chatter", false) and Typed.equal(host.settings.get("pip_chatter", true), false):
		_bubbles_over(str(line.get("talk", "")))
		return
	# A line of a film shown inside a talk leaves that talk's own seats alone.
	var held := _fixed
	_fixed = bool(line.get("fixed", false))
	for next: Dictionary in _spoken([line], false):
		for each: Dictionary in [next] + next.get("then", []):
			line_due.emit(each)
			bubbles.add(who(str(each.speaker)), TalkCues.words(each, called()), str(each.get("mood", "normal")), str(line.get("talk", "")), str(each.get("cue", "")), _listeners(each), _does(each), float(line.get("louder", 0.0)), _said_to(each))
	_fixed = held
	_listen()
	_show_bubbles()

## Who else a line moves, by the figure: {id: feeling}.
func _listeners(line: Dictionary) -> Dictionary:
	var found := {}
	for speaker: String in line.get("listeners", {}): found[who(speaker)] = str(line.listeners[speaker])
	return found

## Whom a line names as the one it is said to ("to"), by the figure here, or the place of the talk file it is about; "" for none.
func _said_to(line: Dictionary) -> String:
	var to := str(line.get("to", ""))
	return to if _spots.has(to) else who(to)

## Where the place is that `line` is about, or that something in it is aimed at; INF for none.
func _about(line: Dictionary) -> Vector3:
	for name: String in [str(line.get("to", ""))] + line.get("acts", []).map(func(act: Dictionary) -> String: return act.to):
		if _spots.has(name): return _floor(_spots[name])
	return Vector3.INF

## What the story keeps out of sight until a line is about its place (kit/props.gd "until") comes into view.
func _bring_out(line: Dictionary) -> void:
	var named: Array = [str(line.get("to", ""))] + line.get("acts", []).map(func(act: Dictionary) -> String: return str(act.to))
	for prop: Node in host.world.find_children("Prop_*", "Node3D", true, false):
		if str(prop.get_meta("dressing_spec", {}).get("until", "")) in named.filter(func(name: String) -> bool: return _spots.has(name)): (prop as Node3D).visible = true

## How many lines from `line` on, itself counted, can be had without everybody in the picture: up to the next question,
## picture or something that shakes the view.
func _calm(line: Dictionary) -> int:
	var count := 0
	for next: Dictionary in [line] + run.coming():
		if next.has("picture") or next.has("window") or next.has("hook") or not next.get("replies", []).is_empty(): break
		if next.get("acts", []).any(func(act: Dictionary) -> bool: return _shakes(who(str(act.who) if not str(act.who).is_empty() else str(next.speaker)), act.do)): break
		count += 1
	return count

static func _shakes(id: String, action: String) -> bool:
	return float(TalkActions.row(id, action).get("shake", 0.0)) > 0.0

## What a line asks for (services/talk_actions.gd), by the figures here.
func _does(line: Dictionary) -> Array:
	return TalkCues.acts(line, called()).map(func(act: Dictionary) -> Dictionary: return act.merged({"who": who(str(act.who))}, true))

## Who or what an action of `id` is at (talk_acts.gd aimed), and where it turns to for it: `points` right at it, as far as the
## talk's view allows (talk_shot.gd aimed_at()), else at somebody it keeps its face to the camera, as it does while it talks.
func _aimed(id: String, to: String, points: bool) -> Dictionary:
	var from := figure(id).global_position
	if to == TalkActions.CAMERA:
		var out := _toward_player(from)
		return {"at": out, "ids": [], "each": [out], "room": INF}
	var there := _at_whom(id, to)
	if there.each.is_empty(): return {"at": Vector3.INF, "ids": []}
	var spot: bool = there.ids.is_empty()
	var each_at: Array = there.each
	if is_instance_valid(shot) and points: each_at = each_at.map(func(at: Vector3) -> Vector3: return shot.aimed_at(from, at))
	elif is_instance_valid(shot) and not spot: each_at = each_at.map(func(at: Vector3) -> Vector3: return shot.seen_from(id, from, at))
	var at: Vector3 = (each_at[0] + each_at[-1]) * 0.5
	var free: float = TalkRoom.ahead(from, each_at, _others(id).map(func(each: String) -> Vector3: return figure(each).global_position))
	if spot: return {"at": at, "ids": [], "each": each_at, "bodies": free, "room": minf(free, Vector2(at.x - from.x, at.z - from.z).length())}
	return {"at": at, "ids": there.ids, "each": each_at, "room": free}

## A spot of the talk file, or whoever `to` names, else whoever stands nearest to `id`: {"ids": who, "each": where each is}.
func _at_whom(id: String, to: String) -> Dictionary:
	if _spots.has(to): return {"ids": [], "each": [_floor(_spots[to])]}
	var named := _live if to == TalkActions.YOU else who(to)
	var ids: Array = (["p0", "p1"] if named == "both" else [named]).filter(func(each: String) -> bool: return each != id and figure(each) != null)
	if ids.is_empty():
		var from := figure(id).global_position
		var others := _others(id)
		others.sort_custom(func(a: String, b: String) -> bool: return figure(a).global_position.distance_squared_to(from) < figure(b).global_position.distance_squared_to(from))
		ids = others.slice(0, 1)
	return {"ids": ids, "each": ids.map(func(each: String) -> Vector3: return figure(each).global_position)}

## Everybody who stands here but `id`.
func _others(id: String) -> Array:
	var talkers: Variant = host.world.get("talkers")
	return (["p0", "p1"] + (talkers.keys() if talkers is Dictionary else [])).filter(func(each: String) -> bool: return each != id and figure(each) != null)

## What the view of `line`, said by `id` to `to`, has to show for its aimed actions (talk_shot.gd aim_at()).
func _aims(line: Dictionary, id: String, to: String) -> Array:
	return acts.aims(_does(line), id, to).map(func(aim: Array) -> Dictionary: return _at_whom(aim[0], aim[1]).merged({"id": aim[0], "behind": aim[2]})).filter(func(aim: Dictionary) -> bool: return not aim.each.is_empty())

## A point from `from` straight toward whoever looks: to where a near camera stands, or back along the way a level's looks.
func _toward_player(from: Vector3) -> Vector3:
	var camera: Camera3D = host.world.get_viewport().get_camera_3d()
	if camera == null: return Vector3.INF
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE: return Vector3(camera.global_position.x, from.y, camera.global_position.z)
	return from + Vector3(camera.global_basis.z.x, 0, camera.global_basis.z.z).normalized() * 3.0

func _show_doing(id: String) -> bool:
	return is_instance_valid(shot) and shot.show_doing(id)

func _look_there(slot: String, at: Vector3, whole: bool = false) -> void:
	if not is_instance_valid(shot): return
	if at == Vector3.INF: shot.looks.erase(slot)
	else: shot.looks[slot] = at
	if whole and at != Vector3.INF: shot.turned_round[slot] = true
	else: shot.turned_round.erase(slot)

func _glance(to: String) -> void:
	if not is_instance_valid(shot): return
	if _spots.has(to): return shot.glance(_floor(_spots[to]))
	var seen := figure(who(to))
	if seen == null: return
	shot.glance(seen.global_position)
	if seen.has_method("looked_at"): seen.looked_at()

func _sticker_too(row: Dictionary) -> void:
	if view == null: return
	if row.has("mood") and not str(view.sticker.who).is_empty(): view.sticker.show_speaker(view.sticker.who, row.mood)
	else: view.sticker.beat()

## What the story puts at `place` and says can be pushed (kit/props.gd "pushed") rocks on its keel and comes to rest.
func _rock(place: String) -> void:
	for prop: Node in host.world.find_children("Prop_*", "Node3D", true, false):
		if str(prop.get_meta("dressing_spec", {}).get("pushed", "")) != place or prop.has_meta(&"rocking"): continue
		var rest: Basis = prop.basis
		prop.set_meta(&"rocking", true)
		var tween := prop.create_tween()
		tween.tween_method(func(t: float) -> void: prop.basis = rest * Basis(Vector3.RIGHT, deg_to_rad(ROCKS) * sin(t * TAU * ROCK_TIMES) * sin(t * PI)), 0.0, 1.0, ROCK_TIME)
		tween.tween_callback(prop.remove_meta.bind(&"rocking"))

## Only with Haptics on, like every shake (kit/impacts.gd).
func _shake(gain: float) -> void:
	if not host.world.big_change_shake: return
	if not is_instance_valid(shot) or not shot.kick(gain): host.world.camera_exploration.kick(gain, 0, 0.35)

func _show_bubbles() -> void:
	_ready_acts()
	bubbles.world = host.world
	bubbles.layer = _play_layer()
	bubbles.settings = host.settings
	bubbles.soundscape = host.soundscape
	bubbles.sounds = _sounds
	bubbles.avoid = _in_the_way
	bubbles.room = _room if _in_scene() else Callable()
	bubbles.figure = figure
	bubbles.sticker = _sticker
	bubbles.skip_button = _skip_button
	bubbles.skip_end = host.controls.row_end
	bubbles.show_next()

func _skip_button() -> Button:
	return TalkCorner.skip(bubbles.skip)

func _in_the_way() -> Array:
	return host.play_chat.controls_in_the_way() + host.play_chat.chat_player.rects() + _figure_rects(_play_layer())

## Where everyone standing here is on screen, and each pip's name over it, in the bubbles' own space: no plank lies on them.
func _figure_rects(layer: Control) -> Array:
	var camera: Camera3D = host.world.get_viewport().get_camera_3d() if is_instance_valid(host.world) else null
	if camera == null or not is_instance_valid(layer): return []
	var into := layer.get_global_transform_with_canvas().affine_inverse()
	var found: Array = []
	var talkers: Variant = host.world.get("talkers")
	for stands: Node3D in host.world.actors.values() + (talkers.values() if talkers is Dictionary else []):
		if not stands.is_visible_in_tree() or camera.is_position_behind(stands.global_position): continue
		var tall: float = stands.height() if stands.has_method("height") else TalkShot.PIP_TALL
		var feet := camera.unproject_position(stands.global_position)
		var head := camera.unproject_position(stands.global_position + Vector3(0, tall, 0))
		var wide := absf(feet.y - head.y) * TalkRoom.HALF * 2.0
		found.append(into * Rect2(minf(feet.x, head.x) - wide * 0.5, head.y, wide + absf(feet.x - head.x), feet.y - head.y).abs())
		for badge: Node in stands.find_children("*", "Label3D", true, false):
			if badge is BadgeLabel and badge.is_visible_in_tree() and not badge.text.is_empty(): found.append(into * badge.screen_rect(camera))
	return found

## Calls `then` once every bubble of the finished turn has been typed out and read, with the screen held meanwhile (the turn
## itself is over: nothing of it waits). With none up, or with the play screen hidden, at once.
func after_bubbles(then: Callable) -> void:
	if not bubbles.busy() or not is_instance_valid(host.hud) or not host.hud.visible:
		then.call()
		return
	host.mode = TAIL_MODE
	host.running = false
	host.stick.release()
	bubbles.wrap_up(func() -> void: if host.mode == TAIL_MODE: then.call())

## Resume on the card over those last bubbles, which stood still with the play screen: they are read to their end.
func resume_tail() -> void:
	host.mode = TAIL_MODE
	host.overlay.visible = false
	host.hud.visible = true

## The talk's last bubble went (or was skipped).
func _bubbles_over(talk: String) -> void:
	if not talk.is_empty() and run.due(_id(talk)): run.seen.mark(_id(talk))

## A moment of the ending: its lines (the talk "scene:<id>"), said at once over the scene. The scene's own times space them, and
## its own Skip is the only one.
func scene_line(id: String) -> void:
	_cast()
	for line: Dictionary in cues.talk("scene:" + id):
		if not line.has("speaker"): continue
		if line.has("of"): _sound_word(_spoken([line], false)[0])
		else: _say(line.merged({"talk": ""}, true))

## A line that is the noise of a thing in the level: its word stands beside that, wherever it swings.
func _sound_word(line: Dictionary) -> void:
	var thing := host.world.find_child(str(line.of), true, false) as Node3D
	if thing == null: return
	var layer := _play_layer()
	var word := SoundWord.new(TalkCues.words(line, called()))
	word.name = "SoundWord"
	word.reduced = bool(host.settings.get("reduced_motion", false))
	word.room = _room.bind(layer)
	var beside: Array = line.get("beside", [0.0, 0.0])
	word.grow = float(line.get("grow", 1.0))
	word.side = -1.0 if float(beside[0]) < 0.0 else 1.0
	word.follow = func() -> Variant:
		var camera: Camera3D = layer.get_viewport().get_camera_3d()
		if camera == null or not is_instance_valid(thing) or not camera.is_position_in_frustum(thing.global_position): return null
		return layer.get_global_transform_with_canvas().affine_inverse() * camera.unproject_position(thing.global_position + camera.basis.x * float(beside[0]) + camera.basis.y * float(beside[1]))
	layer.add_child(word)

## Where lines in play may stand on `layer`: all of it, or a scene's picture between its bars.
func _room(layer: Control) -> Rect2:
	return layer.get_global_transform().affine_inverse() * host.ending_flow.shown() if _in_scene() else Rect2(Vector2.ZERO, layer.size)

func _in_scene() -> bool:
	var flow: Variant = host.get("ending_flow")
	return flow != null and flow.playing()

## In play the bubbles hang on the HUD like a chat line. A scene hides the HUD and draws on the overlay.
func _play_layer() -> Control:
	return host.hud if host.hud.visible else host.overlay

# --- The talks that hold the level -----------------------------------------

func talking() -> bool:
	return run.running or view != null

## Plays `ids` one after another over the world, holding the level (host.mode MODE) until they are over, then calls `then`, or
## goes on as it was, or leaves the level when a reply asked to.
func _hold_for(ids: Array[String], then: Callable, asked := false) -> void:
	if talking(): return
	if ids.is_empty():
		if then.is_valid(): then.call()
		return
	if not asked and not run.due(_id(ids[0])):
		_hold_for(ids.slice(1), then)
		return
	_then = _hold_for.bind(ids.slice(1), then, asked)
	clear()
	_cast()
	var source := cues.talk(ids[0])
	_told = source
	_came = _other(_live) if host.sim != null and cues.friends(ids[0], host.sim.snapshot()) else ""
	_fixed = not source.is_empty() and bool(source[0].get("fixed", false))
	var lines := _spoken(source)
	if lines.is_empty():
		_then.call()
		return
	_before = {"mode": host.mode, "running": host.running, "hud": host.hud.visible, "overlay": host.overlay.visible}
	_hold_screen()
	_open(lines)
	run.start(_id(ids[0]), lines, asked)

## Somebody who is not in the level turns up over it to say `line` because the player asked (presentation/ask_elder.gd), and goes
## again: the same hold as any talk, and nothing about it is written. `arrival` (whistle/whistle_call.gd) is the pip calling and
## the speaker's sticker coming to where the panel draws it; a tap on the way there brings them at once.
func visit(arrival: CanvasLayer, line: Dictionary) -> void:
	if talking(): return
	clear()
	_cast()
	_fixed = false
	_then = Callable()
	_live = str(host.sim.get("active_slot"))
	_before = {"mode": host.mode, "running": host.running, "hud": host.hud.visible, "overlay": host.overlay.visible}
	_hold_screen()
	_visiting = true
	_tags = Badges.put_away(host.world.actors.values())
	_arrival = arrival
	_visit_lines = _spoken([line])
	_open(_visit_lines, true)
	view.sticker.modulate.a = 0.0
	view.instead = arrival.skip
	if not arrival.elder_coming.is_connected(_visitor_coming):
		arrival.elder_coming.connect(_visitor_coming)
		arrival.ready_to_talk.connect(_visitor_there)
	arrival.play(_pip(_live), view.reduced, host.soundscape, view.sticker_place())

## Its first call in a level is the long one, whoever makes it.
func whistle() -> CanvasLayer:
	if not is_instance_valid(_whistle):
		_whistle = LazyScripts.fetch("res://presentation/whistle/whistle_call.gd").new()
		_whistle.there = _there
		host.add_child(_whistle)
	return _whistle

## The plank rises to meet them.
func _visitor_coming() -> void:
	if view == null or _visit_lines.is_empty(): return
	var lines := _visit_lines
	_visit_lines = []
	run.start("", lines, true)

func _visitor_there() -> void:
	if view != null:
		view.sticker.modulate.a = 1.0
		view.instead = Callable()
	_end_arrival()

func _end_arrival() -> void:
	_visit_lines = []
	if is_instance_valid(_arrival): _arrival.close()
	_arrival = null

func _hold_screen() -> void:
	host.mode = MODE
	host.running = false
	host.overlay.visible = false
	host.hud.visible = false
	host.stick.release()
	# An open throw aim waits, frozen, until the talk is over.
	if "ability_turn" in host and host.ability_turn.throw_aiming(): host.controls.throw_aim.hold(true)

func _ready_acts() -> void:
	acts.reduced = bool(host.settings.get("reduced_motion", false))
	acts.soundscape = host.soundscape

## `visiting`: whoever speaks is not here, so nobody steps aside for them.
func _open(lines: Array, visiting := false) -> void:
	_ready_acts()
	view = TalkView.new()
	view.acts = acts
	view.reduced = bool(host.settings.get("reduced_motion", false))
	view.soundscape = host.soundscape
	view.sounds = _sounds
	view.players = tags
	view.add_to_group(TalkShot.TalkCamera.SCREEN)
	host.overlay.add_sibling(view)
	host.overlay.get_parent().move_child(view, host.overlay.get_index())
	_fill_air(lines[0])
	_call = {} if visiting else _calls.get(str(lines[0].get("talk", "")), {})
	_begun = false
	_waits = {}
	var skipping := TalkCorner.skip(skip)
	skipping.name = "TalkSkip"
	var pausing: Button = host.controls.button_for("pause", host._pause)
	pausing.name = "TalkPause"
	view.open(_sticker, pausing, skipping)
	view.avoid = _kept_clear
	view.go_on.connect(run.go_on)
	view.picked.connect(run.reply)
	var cast := {}
	for look: Array in _looks(lines): view.warm(who(look[0]), look[1])
	for id: String in _speakers(lines):
		for each: String in (["p0", "p1"] if id == "both" else [id]):
			if figure(each) != null: cast[each] = figure(each)
	# In a scene that plays on behind the talk they are where it put them, and turned as it turns them.
	var placed := visiting or _in_scene()
	var silent := [] if placed else _silent(cast)
	shot = TalkShot.new()
	shot.listeners = silent
	shot.reduced = view.reduced
	shot.under_bar = host.ending_flow.barred() if host.get("ending_flow") != null else 0.0
	_look_about(_place)
	shot.stock = stock
	if not placed: shot.vacant = open_in(host.world, stock)
	shot.jumped.connect(view.cut)
	view.add_child(shot)
	var walks := {}
	for speaker: String in lines[0].get("walk", {}): walks[who(speaker)] = _floor(lines[0].walk[speaker])
	_listen()
	view.there = _there
	if visiting: shot.linger = TalkPanel.FALL
	var stood: Dictionary = host.world.actor_targets.duplicate()
	var aside := {} if not walks.is_empty() or _in_scene() else _parted(stood)
	# The spot aside is theirs from now on, also when the talk is over: they walk there from where they stood.
	host.world.actor_targets.merge(aside, true)
	shot.open(host.world, cast, str(lines[0].get("view", "")) != "level", walks.merged(aside), Callable() if visiting else _can_stand, _got())
	for slot: String in aside: host.world.actor_targets[slot] = stood[slot]

## The pips here who have no line in this talk. When nobody but pips talks, one near enough shares the view (it joins `cast`),
## so whoever talks has the other to turn to; those who do not are given back.
func _silent(cast: Dictionary) -> Array:
	var silent: Array = Cast.PIP_COLOURS.keys().filter(func(slot: String) -> bool: return not cast.has(slot) and _pip(slot) != null and _pip(slot).visible)
	if silent.is_empty() or not cast.keys().all(func(id: String) -> bool: return Cast.PIP_COLOURS.has(id)): return silent
	if silent.size() + cast.size() < 2 or _pip("p0").global_position.distance_to(_pip("p1").global_position) > TalkShot.TOGETHER: return silent
	for slot: String in silent: cast[slot] = _pip(slot)
	return []

## The spot aside of a pip who stands in the other one as a stage is over (`at`: slot -> its spot): both can end it on the goal's one
## spot. Only for show, and the same again for the same two spots, so a talk, the ending after it and what follows all have them there.
func _parted(at: Dictionary) -> Dictionary:
	if not _played_out: return {}
	var pair := {}
	for slot: String in Cast.PIP_COLOURS:
		if at.has(slot) and _pip(slot) != null: pair[slot] = [at[slot], TalkShot.PIP_TALL]
	if _beside.get("of", {}) == pair: return _beside.to
	var camera: Camera3D = host.world.get_viewport().get_camera_3d()
	if camera == null: return {}
	var to := apart(host.world, stock, camera, pair, [_live, _other(_live)], _can_stand)
	if not to.is_empty(): _beside = {"of": pair, "to": to}
	return to

## TalkRoom.parted() in `world`, seen by `camera`: onto a spot with nothing on it, and where its face is seen too if there is one.
static func apart(world: Node, stock_: TalkStock, camera: Camera3D, pair: Dictionary, movable: Array, floor_at: Callable) -> Dictionary:
	var yaw := camera.global_rotation.y
	var free := open_in(world, stock_)
	var seen := func(id: String, spot: Vector3) -> bool: return not TalkShot.hidden_at(stock_, pair[id][0], spot, yaw)
	for open: Callable in [TalkRoom.both(free, seen), free, open_in(world)]:
		var to := TalkRoom.parted(pair, movable, yaw, -camera.global_rotation.x, floor_at, open)
		if not to.is_empty(): return to
	return {}

var _beside := {}
## The stage's last turn is over: nobody plays on from where the pips stand.
var _played_out := false

## `snapshot` as a scene shows it: with nobody in the other's body (_parted).
func parted(snapshot: Dictionary) -> Dictionary:
	if not cues.active() or not is_instance_valid(host.world): return snapshot
	var at := {}
	for slot: Variant in snapshot.get("players", {}):
		var stands: Dictionary = snapshot.players[slot]
		at[str(slot)] = Vector3(float(stands.x) / 100.0, float(stands.get("height", 0)) / 100.0, float(stands.z) / 100.0)
	var to := _parted(at)
	if to.is_empty(): return snapshot
	var shown := snapshot.duplicate()
	shown.players = snapshot.players.duplicate(true)
	for slot: String in to: shown.players[slot].merge({"x": roundi(to[slot].x * 100.0), "z": roundi(to[slot].z * 100.0)}, true)
	return shown

func _there() -> bool:
	return not screened and is_instance_valid(shot) and shot.there()

## Nobody sees the talk just now: its air and its camera are at once where they were going, and for a picture with everybody in view.
func settle() -> void:
	if is_instance_valid(_air):
		_air.line(_number)
		_air.settle()
	if not is_instance_valid(shot): return
	if run.line().has("picture"): shot.share()
	shot.settle()

## The place of the talk file's `spot` as the level stands now.
func _floor(spot: Variant) -> Vector3:
	if spot is String:
		var thing := host.world.find_child(spot, true, false) as Node3D
		return thing.global_position if thing != null else Vector3.INF
	return host.world._floor_point([spot[0], spot[1]], str(spot[2]) if spot.size() > 2 else "")

## Whether pip `slot` can stand at `spot` (m) as the turn has the level. Only asked, for a pip that steps aside to be seen.
func _can_stand(slot: String, spot: Vector3) -> bool:
	return host.sim != null and host.sim.has_method("walkable_at") and host.sim.walkable_at(roundi(spot.x * 100.0), roundi(spot.z * 100.0), slot)

## (id, spot) -> whether nothing of `world` stands on that spot (services/ending_way.gd), nor is drawn there as `drawn`, the
## level's stock, has it.
static func open_in(world: Node, drawn: RefCounted = null) -> Callable:
	var blocks: Array = world.walk_blocks() if world.has_method("walk_blocks") else []
	return func(_id: String, spot: Vector3) -> bool: return EndingWay.clear(blocks, spot) and (drawn == null or drawn.clear(spot))

## What stands about in `stage`, for the big moments: looked up behind the loading card and as a stage's turn starts, and
## as a talk opens only when neither came first.
func _look_about(stage: String) -> void:
	_place = stage
	var talkers: Variant = host.world.get("talkers")
	stock.look_about(host.world, stage, host.world.actors.values() + (talkers.values() if talkers is Dictionary else []))

## Every [speaker, mood] of `lines`, their answers and what follows them included.
static func _looks(lines: Array) -> Array:
	var found: Array = []
	for line: Dictionary in lines:
		var next: Array = _looks(line.get("then", []))
		for reply: Dictionary in line.get("replies", []): next += _looks(reply.get("then", []))
		for act: Dictionary in line.get("acts", []) + line.get("acts_without_name", []):
			var mood := str(TalkActions.row(str(line.speaker), act.do).get("mood", "")) if str(act.who).is_empty() else ""
			if not mood.is_empty(): next.push_front([str(line.speaker), mood])
		if line.has("speaker"):
			for mood: Variant in [line.get("mood", "normal")] + line.get("moods", {}).values(): next.push_front([str(line.speaker), str(mood)])
		for look: Array in next:
			if look not in found: found.append(look)
	return found

func _speakers(lines: Array) -> Array[String]:
	var found: Array[String] = []
	for line: Dictionary in lines:
		var id := who(str(line.get("speaker", "")))
		if line.has("speaker") and id not in found: found.append(id)
		for reply: Dictionary in line.get("replies", []):
			for each: String in _speakers(reply.get("then", [])):
				if each not in found: found.append(each)
	return found

func _line_up(line: Dictionary, _replies: Array) -> void:
	_number = str(line.get("id", "")).get_slice(".", 1).to_int()
	if _call_first(line): return
	var called_up := _in_call()
	if line.has("picture"):
		if called_up and _in_the_window(line.picture): return
		_shut_window()
		# The plank is down before a picture covers it, or it would still stand there as the picture ends.
		view.rest()
		var taken := [false]
		# A film changes the air and the view behind its black (settle()).
		picture_due.emit(line.picture, run.go_on, taken)
		if taken[0]: return
		if is_instance_valid(_air): _air.line(_number)
		shot.share()
		# No words come up under it, unless somebody who isn't here speaks next.
		var next: Array = run.coming()
		if _open_window(line.picture, not next.is_empty() and next[0].has("speaker") and figure(who(str(next[0].speaker))) == null): _window.played.connect(func() -> void: if is_same(run.line(), line): run.go_on())
		else: run.go_on()
		return
	if is_instance_valid(_air): _air.line(_number)
	line_due.emit(line)
	var id := who(str(line.get("speaker", "")))
	_call_back()
	# Whoever is in it speaks from in there; somebody here takes the talk back.
	if _in_call():
		var look: Dictionary = line.get("window", _look_due())
		if not _window.shows(look): _window.turn(look)
	# A window two lines share stays up between them.
	elif not (line.has("window") and is_instance_valid(_window) and _window.shows(line.window)):
		if figure(id) != null or line.has("window"): _shut_window()
		if line.has("window"): _open_window(line.window)
	var mood := str(line.get("mood", "normal"))
	var shown := line
	var text := TalkCues.words(line, called())
	# Nobody is gone close to beside a window that stays up: the panel says it.
	var big := str(line.get("place", "")) == "moment"
	var moment := big and not called_up
	var to := _said_to(line)
	var about := _about(line)
	if about != Vector3.INF: _bring_out(line)
	var plan := TalkVoice.plan(Cast.voices(id)[0], text, mood, _sounds) if not line.has("cue") else {}
	var silent: bool = plan.has("blips") and plan.blips.is_empty()
	# With no words, only what its tags do (talk_view.gd is_beat()): everybody is in the picture.
	var beat := TalkView.is_beat(line, text)
	var side := 0.0
	var aims := _aims(line, id, acts.talks_to(id, to))
	shot.aim_at(aims, aims.reduce(func(by: Dictionary, aim: Dictionary) -> Dictionary: return by.merged({aim.id: figure(aim.id)}), {}))
	if beat: shot.take_in(_does(line).reduce(func(ids: Array, act: Dictionary) -> Array: return ids + (["p0", "p1"] if act.who == "both" else [act.who if not act.who.is_empty() else id]), []))
	# A big moment goes close to everybody its line turns to the player, not to the speaker alone.
	else: side = shot.speak(id, moment, acts.talks_to(id, to) if not _spots.has(to) else "", about, _calm(line), silent,
		_does(line).filter(func(act: Dictionary) -> bool: return act.do == "face_camera").map(func(act: Dictionary) -> String: return act.who))
	# Nobody to go close to, or nobody to hang a bubble on: the panel says it.
	if (big and side == 0.0) or (str(line.get("place", "")) == "bubble" and figure(id) == null):
		shown = line.duplicate()
		shown.place = "panel"
	if not beat: _heard_from(id)
	var seconds := float(plan.get("length", 0.0))
	var listeners := _listeners(line)
	var wait := acts.line(_does(line), id, plan, text, func() -> void:
		for each: String in listeners: _act(each, listeners[each], seconds, false), to)
	# A "beat": they are quiet for so long (seconds) before they say it.
	wait = maxf(wait, float(line.get("beat", 0.0)))
	if is_instance_valid(_arrival): wait = maxf(wait, _arrival.time_left())
	if is_instance_valid(_window): wait = maxf(wait, _window.shuts_in())
	# A sound in a bubble is not said, so whoever makes it goes on with what they were doing (talk_bubbles.gd has the same).
	if not beat and (not line.has("cue") or str(line.get("place", "")) != "bubble"): _act(id, mood, seconds + wait, true)
	# One that is switched off goes as its line is said.
	if not _call.is_empty() and is_instance_valid(_whistle): _whistle.pop(seconds + wait)
	view.say(shown, id, text, side, func() -> Variant: return EndReactions.point_above(host.world.get_viewport().get_camera_3d(), figure(id), view, _tall(id)), wait)

## Whether the call of this talk has somebody in the window. The first look says when it starts, "to" the last line it is up for.
func _in_call() -> bool:
	return is_instance_valid(_window) and not _look_due().is_empty()

## The look of the call at the line that is up.
func _look_due() -> Dictionary:
	var due := {}
	for look: Dictionary in _call.get("looks", []):
		if int(look.get("from", 0)) <= _number: due = {"kind": "window"}.merged(look)
	return due

## A call comes before its first line: the whistle sounds, whoever is called shows, and then `line` is said. True while `line` waits for
## that. The call is over with the line after its last.
func _call_first(line: Dictionary) -> bool:
	if _call.is_empty(): return false
	if not _waits.is_empty():
		# The same line after a pause goes on waiting; another one is not waited for any longer.
		if is_same(line, _waits): return true
		_waits = {}
		_whistle.skip()
	if _begun:
		var last := int(_call.get("to", -1))
		if last >= 0 and _number > last: _shut_window()
		elif _number > 0 and is_instance_valid(_whistle): _whistle.pop()
		return false
	var looks: Array = _call.get("looks", [])
	var way := str(_call.get("whistle", ""))
	# A whistle at a pip's side toots at the first line, also when whoever is called shows later.
	if _number < int(_call.get("from", 0)) or way != "hangs" and not looks.is_empty() and _look_due().is_empty(): return false
	_begun = true
	if way.is_empty():
		_open_window(_look_due())
		return false
	var by := figure(who(str(line.get("speaker", ""))))
	if way == "hangs" or by == null or not _pips_here().has(by): by = _pip(_live)
	if by == null: return false
	_waits = line
	view.instead = whistle().skip
	if not _whistle.tooted.is_connected(_call_shows):
		_whistle.tooted.connect(_call_shows)
		_whistle.answered.connect(_call_answered)
	var seen := 0.0
	if not _look_due().is_empty():
		var window: Script = LazyScripts.fetch("res://presentation/talk/talk_window.gd")
		if not window.sheet(_look_due()).is_empty():
			seen = window.arrives(window.rows(_look_due()), view.reduced)
			# The camera makes room before the whistle sounds: whoever is called springs out of it at once.
			_make_room(window)
	_whistle.call_out(by, way, seen, view.reduced, host.soundscape)
	return true

func _pips_here() -> Array:
	return host.world.actors.values()

func _call_shows() -> void:
	if view != null and not _look_due().is_empty(): _open_window(_look_due())

func _call_answered() -> void:
	if view != null: view.instead = Callable()
	var line := _waits
	_waits = {}
	if not line.is_empty() and is_same(run.line(), line): _line_up(line, run.replies())

## Opens the window of a call that has none for this line: after a film covered it, or for a look that is due after the whistle.
func _call_back() -> void:
	if not _begun or is_instance_valid(_window) or _look_due().is_empty(): return
	var last := int(_call.get("to", -1))
	if last < 0 or _number <= last: _open_window(_look_due())

## A picture of the script during a call: a drawing of somebody far off shows in the same window until it was seen, a film covers the
## window, and anything else is left to whoever draws it, the window staying up.
func _in_the_window(look: Dictionary) -> bool:
	if is_instance_valid(_air): _air.line(_number)
	var kind := str(look.get("kind", ""))
	if kind == "film": return false
	if kind != "window":
		view.rest()
		var taken := [false]
		picture_due.emit(look, _seen_over, taken)
		if not taken[0]: run.go_on()
		return true
	if not _window.drawn(look): return false
	view.rest()
	_window.turn(look)
	var line := run.line()
	_window.played.connect(func() -> void: if is_same(run.line(), line): run.go_on(), CONNECT_ONE_SHOT)
	return true

## A picture the window stayed up for is over: in a view of the film's own it finds its place anew.
func _seen_over() -> void:
	if is_instance_valid(_window) and not host.get_tree().get_nodes_in_group(LazyScripts.fetch("res://presentation/ending_player.gd").STILL).is_empty(): _window.place_again()
	run.go_on()

## What a bubble keeps off: everybody here, what the call is about, and a window that stays up.
func _kept_clear() -> Array:
	var found := _figure_rects(view) + _thing_rects()
	if _in_call() and _window.place().has_area(): found.append(_window.place())
	return found

## The air of the talk whose first line this is, under its screen: a level that opens with it is never seen without.
func _fill_air(first: Dictionary) -> void:
	var airs: Array = _airs.get(str(first.get("talk", "")), [])
	if airs.is_empty(): return
	_air = LazyScripts.fetch("res://presentation/talk/talk_air.gd").new()
	_air.lights = _lights
	_air.add_to_group(TalkShot.TalkCamera.SCREEN)
	view.add_sibling(_air)
	view.get_parent().move_child(_air, view.get_index())
	_air.open(airs, str(first.get("on", "")) in ["open", "stage_open"])

## What an air names as lit (talk_air.gd): a character's id or "pips", "goal", a place of the talk file, or a row of its own
## {"at": [x, z] or [x, z, floor], "up", "wide", "clear"} (cm; how clear the dark is there, 0 to 1).
func _lights(thing: Variant) -> Array:
	if thing is Dictionary: return [[_floor(thing.at) + Vector3(0, float(thing.get("up", LIT_UP)) / 100.0, 0), float(thing.get("wide", LIT_WIDE)) / 100.0, float(thing.get("clear", 1.0))]]
	if _spots.has(thing): return [[_floor(_spots[thing]) + Vector3(0, LIT_UP / 100.0, 0), LIT_WIDE / 100.0, 1.0]]
	if thing == "goal": return _bells().map(func(bell: Node3D) -> Array: return [bell.global_position + Vector3(0, LIT_UP / 100.0, 0), LIT_WIDE / 100.0, 1.0])
	return (["p0", "p1"] if thing == "pips" else [who(thing)]).filter(func(id: String) -> bool: return figure(id) != null).map(func(id: String) -> Array: return [figure(id).global_position + Vector3(0, _tall(id) * 0.5, 0), _tall(id) * LIT_ROUND, LIT_CLEAR])

## Opens `look` when it is a window that is drawn, over the panel's place too when no `words` come while it is up. The talk goes
## on once one between two lines was seen, or at a tap.
func _open_window(look: Dictionary, words := true) -> bool:
	if str(look.get("kind", "")) != "window": return false
	var window: Script = LazyScripts.fetch("res://presentation/talk/talk_window.gd")
	if window.sheet(look).is_empty(): return false
	_window = window.new()
	_window.reduced = view.reduced
	_window.pips = _pip
	_window.there = _there
	_window.around = func() -> Array: return [_bell_rect(), _figure_rects(view) + _thing_rects() + view.taken(words, _most_replies() if not _call.is_empty() else 0)]
	_window.small = bool(_call.get("small", false))
	_window.tiny = bool(look.get("tiny", false))
	var source := host.world.find_child(str(look.get("out_of", "")), true, false) as Node3D if look.has("out_of") else null
	if source != null: _window.out_of = _screen_spot.bind(source)
	elif is_instance_valid(_whistle) and _whistle.out() and not _call.is_empty(): _window.out_of = _whistle.mouthpiece
	view.add_child(_window)
	_window.open(look)
	# A tiny one is small enough to sit over its thing: the camera stays.
	if not _window.tiny: _make_room(window, words)
	return true

## Where `thing` is in the talk screen's space, INF while the camera doesn't see it.
func _screen_spot(thing: Node3D) -> Vector2:
	var camera: Camera3D = host.world.get_viewport().get_camera_3d()
	if not is_instance_valid(thing) or camera.is_position_behind(thing.global_position): return Vector2.INF
	return view.get_global_transform_with_canvas().affine_inverse() * camera.unproject_position(thing.global_position)

## The camera leaves a window that much of the side.
func _make_room(window: Script, words := true) -> void:
	shot.clear_side(window.room(words, bool(_call.get("small", false))), _bells().map(func(bell: Node3D) -> Vector3: return bell.global_position), _things())

## What the call is about ("shows"), as boxes in the level.
func _things() -> Array:
	return Array(_call.get("shows", [])).map(func(id: String) -> Node3D: return host.world.find_child(id, true, false) as Node3D).filter(func(thing: Node3D) -> bool: return thing != null and thing.is_visible_in_tree()).map(func(thing: Node3D) -> AABB: return thing.global_transform * Primitives.bounds(thing))

## Where they are on screen, in the talk screen's space.
func _thing_rects() -> Array:
	var camera: Camera3D = host.world.get_viewport().get_camera_3d()
	var into := view.get_global_transform_with_canvas().affine_inverse()
	var found: Array = []
	for box: AABB in _things():
		var ends := range(8).map(func(index: int) -> Vector3: return box.get_endpoint(index))
		if ends.any(camera.is_position_behind): continue
		var seen := Rect2(into * camera.unproject_position(ends[0]), Vector2.ZERO)
		for end: Vector3 in ends: seen = seen.expand(into * camera.unproject_position(end))
		found.append(seen)
	return found

func _shut_window() -> void:
	if is_instance_valid(_window): _window.close()
	# Also after one that shut by itself.
	if is_instance_valid(shot): shot.clear_side(0.0)
	_window = null

## The most answers any line still to come has.
func _most_replies() -> int:
	var most := run.replies().size()
	for line: Dictionary in run.coming():
		if line.get("replies") is Array: most = maxi(most, line.replies.size())
	return most

## The shown stage's goals.
func _bells() -> Array:
	var pieces: Variant = host.world.get("goal_pieces")
	return (pieces.values() if pieces is Dictionary else []).map(func(piece: RefCounted) -> Variant: return piece.root).filter(func(root: Variant) -> bool: return is_instance_valid(root) and root.is_visible_in_tree())

## The shown stage's goal on screen, in the talk screen's space; no area while the camera doesn't see it.
func _bell_rect() -> Rect2:
	var camera: Camera3D = host.world.get_viewport().get_camera_3d()
	var into := view.get_global_transform_with_canvas().affine_inverse()
	for bell: Node3D in _bells():
		var foot := bell.global_position
		if camera.is_position_behind(foot): continue
		var low := into * camera.unproject_position(foot)
		var high := into * camera.unproject_position(foot + Vector3.UP * BELL_TALL)
		var wide := absf(low.y - high.y) * 0.8
		var found := Rect2(high.x - wide * 0.5, high.y, wide, low.y - high.y).abs()
		if view.get_rect().intersects(found): return found
	return Rect2()

func _tall(id: String) -> float:
	var stands := figure(id)
	return stands.height() * 1.08 if stands != null and stands.has_method("height") else 1.15

## The fog thins round whoever speaks, "" for nobody any more.
func _heard_from(id: String) -> void:
	if not is_instance_valid(host.world) or not host.world.has_method("open_fog_round"): return
	var spots := {}
	for each: String in (["p0", "p1"] if id == "both" else [id]):
		if not id.is_empty() and figure(each) != null: spots[each] = figure(each).global_position + Vector3(0, _tall(each) * 0.5, 0)
	host.world.open_fog_round(spots)

## The characters standing here are heard as they tap (kit/talker.gd), while they have something to say.
func _listen() -> void:
	var talkers: Variant = host.world.get("talkers")
	if not talkers is Dictionary: return
	for talker: Node3D in talkers.values():
		if talker.has_signal(&"tapped") and not talker.is_connected(&"tapped", _tapped): talker.connect(&"tapped", _tapped)

func _tapped(cue: String) -> void:
	if is_instance_valid(host.soundscape) and (run.running or bubbles.busy()): host.soundscape.play_fixed_cue(cue)

## Whoever says a line shows how it feels in the world too, and so does whoever it makes jump ("listeners").
func _act(id: String, mood: String, seconds: float, aloud: bool) -> void:
	for each: String in (["p0", "p1"] if id == "both" else [id]):
		var stands := figure(each)
		if stands != null and stands.has_method("feel"): stands.feel(mood, seconds, aloud, bool(host.settings.get("reduced_motion", false)))

## A card is up over the talk; Resume shows the same line again, or lets the camera go on home when the last one was said.
func pause() -> void:
	if host.get("ending_flow") != null: host.ending_flow.pause_talk(true)
	run.pause()
	if view != null: view.hold(true)
	if is_instance_valid(shot): shot.hold(true)
	if is_instance_valid(_arrival): _arrival.hold(true)
	elif is_instance_valid(_whistle) and _whistle.out(): _whistle.hold(true)

func resume() -> void:
	_hold_screen()
	if host.get("ending_flow") != null: host.ending_flow.pause_talk(false)
	if view != null: view.hold(false)
	if is_instance_valid(shot): shot.hold(false)
	if is_instance_valid(_arrival): _arrival.hold(false)
	elif is_instance_valid(_whistle) and _whistle.out(): _whistle.hold(false)
	run.resume()

func _ended(leaves: bool, _answers: Dictionary) -> void:
	if view == null: return
	if leaves:
		_drop()
		_restore()
		host._leave()
		return
	# Nobody is here to look at once a visitor's plank goes down.
	if _skipped or _visiting: return _go_home()
	# The words go; the view stays with whoever said the last of them, and only then goes back.
	view.rest()
	view.instead = shot.end_stay
	for node: Node in host.get_tree().get_nodes_in_group(TalkShot.Talker.RUNS_OFF): node.run_off()
	shot.stay(TalkShot.STAYS_OVER if _played_out and not _in_scene() else TalkShot.STAYS, _go_home)

## The talk's last beat is over, or it was skipped: everybody and the camera go back, then what comes next.
func _go_home() -> void:
	acts.stop()
	_hush_picture()
	_settle(_told)
	# Whoever a film left somewhere walks home as the camera goes back; after Skip they are simply there.
	LazyScripts.fetch("res://presentation/ending_player.gd").restore_talk_left(host.get_tree(), Callable() if _skipped else shot.send_home)
	_heard_from("")
	_waits = {}
	_shut_window()
	# Skipped as the plank came up: it goes down again with them on it.
	if is_instance_valid(_arrival): _visitor_there()
	view.close()
	shot.close(_skipped, _over)

func _over() -> void:
	var then := _then
	_then = Callable()
	var visited := _visiting
	_drop()
	_tell_world()
	# Another card has the screen (an error, a room that is gone): it stays, and nothing goes on under it.
	if host.mode != MODE: return
	_restore()
	if host.running and "ability_turn" in host and host.ability_turn.throw_aiming(): host.controls.throw_aim.hold(false)
	if visited and host.hud.visible and not bool(host.settings.get("reduced_motion", false)):
		host.hud.modulate.a = 0.0
		host.hud.create_tween().tween_property(host.hud, "modulate:a", 1.0, HUD_BACK)
	# A card that follows eases on from the view the talk ended on, instead of jumping to its own framing.
	if "_shown_framing" in host and is_instance_valid(host.world.get("camera")):
		host._shown_framing = {"frame": Engine.get_process_frames(), "framing": WaitFraming.of(host.world.camera)}
	if then.is_valid(): then.call()

var _skipped := false
## The lines of the talk being told, as the level's file has them.
var _told: Array = []

func skip() -> void:
	_skipped = true
	if run.running: run.skip()
	elif is_instance_valid(shot) and shot.staying(): shot.end_stay()
	elif is_instance_valid(_arrival): _ended(false, {})
	_skipped = false

func _hush_picture() -> void:
	if host.get("ending_flow") != null: host.ending_flow.hush()

func _restore() -> void:
	host.mode = _before.mode
	host.running = _before.running
	host.hud.visible = _before.hud
	host.overlay.visible = _before.overlay

func _drop() -> void:
	Badges.bring_back(_tags)
	_visiting = false
	acts.stop()
	_hush_picture()
	if host.is_inside_tree(): LazyScripts.fetch("res://presentation/ending_player.gd").restore_talk_left(host.get_tree())
	_heard_from("")
	_came = ""
	_end_arrival()
	if is_instance_valid(_whistle): _whistle.close()
	_call = {}
	_waits = {}
	if is_instance_valid(shot): shot.drop()
	shot = null
	if is_instance_valid(view): view.queue_free()
	view = null
	if is_instance_valid(_air): _air.leave()
	_air = null
	_window = null
	screened = false

func _hook_due(hook: String) -> void:
	call(HOOKS[hook], run.hook_answered)
