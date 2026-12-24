extends RefCounted
## A level's talking characters on its screen (relay_preview.gd, or any screen with the same members). services/talk_cues.gd
## decides when a line of the chapter's "talk" is due; this passes each one on through the one signal and shows it:
##   a line in play ("place" bubble) is a bubble over its speaker, which never pauses the game or takes a touch;
##   the full talks ("open" before the level's very first turn, "done" after its ending) hold the level until they end and
##   run through services/talk_run.gd: once, skippable, paused and resumed on the same line, from the top again when left in
##   the middle. Here they are the same bubbles, a tap for the next; the talk scene, once built, draws line_up instead.
## The named hooks (HOOKS) are what a line asks the game for. Solo play only.
##
## Host members it uses: chapter, chapter_key, online_session, world, settings, controls, play_chat, journey, checkpoint, role,
## mode, running, hud, overlay, stick, action_button, finish_button, pollen_scope, _leave().
const Registry = preload("res://services/chapter_registry.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkRun = preload("res://services/talk_run.gd")
const QuickChatPlayer = preload("res://presentation/quick_chat_player.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Look = preload("res://presentation/spirit_look.gd")
## The face a pip makes for a line's mood; any other mood keeps its own face.
const FACES := {"joy": Look.JOY, "sad": Look.SAD, "surprised": Look.SURPRISED, "startled": Look.GASP, "thinking": Look.HUH, "mad": Look.ANNOYED}
## Bubbles stay this long, and this much longer per letter: a slow reader gets to the end.
const BUBBLE_SECONDS := 2.4
const SECONDS_PER_LETTER := 0.055
## A full talk's line stays until the tap.
const HELD_SECONDS := 3600.0
## The screen's mode during a full talk.
const MODE := "talk"
## What a talk file calls the two pips, and their colour dots (a placed character brings its own, meta "talk_color").
const PIPS := {"orange": "p0", "blue": "p1"}
const COLORS := {"orange": "peach", "blue": "mint"}
const HOOKS := {"ask_for_name": &"ask_for_name", "give_hint_items": &"give_hint_items"}
signal line_due(line: Dictionary)
## A picture in a full talk is due: whoever shows it (presentation/ending_flow.gd) sets `taken[0]` and calls `done` after it.
signal picture_due(look: Dictionary, done: Callable, taken: Array)

var host: Node
var cues := TalkCues.new()
var _bubbles := QuickChatPlayer.new()
var _layer: Control
var _queue: Array = []
var _busy_until := 0
var run := TalkRun.new()
var _then: Callable
var _before: Dictionary = {}
var _replies: Control

func _init(screen: Node) -> void:
	host = screen
	cues.line_due.connect(_due)
	run.line_up.connect(_line_up)
	run.hook_due.connect(_hook_due)
	run.ended.connect(_ended)

## Reads the chapter's talk. A room, a duel or a hard run stays quiet.
func setup() -> void:
	var path := Registry.talk(host.chapter_key)
	if path.is_empty() or host.online_session != null or host._hard_on(): return
	cues.at_goal = func() -> bool: return host.sim != null and host.sim.has_method("stands_at_goal") and host.sim.stands_at_goal()
	cues.setup(TalkCues.read(path))

# --- What the screen tells it ---------------------------------------------

## Whether the level's opening talk stands in for the first turn's ready card: nothing has been played, and it was not seen.
func opens() -> bool:
	return due("open") and int(host.checkpoint.get("stage_index", -1)) == 0 and host.role == "a" and host.journey.draft().is_empty()

## Whether the full talk of `moment` is still to come.
func due(moment: String) -> bool:
	return not cues.talk(moment).is_empty() and run.due(_id(moment))

func opening(then: Callable) -> void:
	_start_talk("open", then)

## The closing talk, or `then` at once when there is none left to hear.
func closing(then: Callable) -> void:
	if due("done"): _start_talk("done", then)
	else: then.call()

func turn_began(state: Dictionary) -> void:
	clear()
	cues.turn_began(state)

func watch_began(stage_id: String) -> void:
	clear()
	cues.raise("watch", stage_id)

func step(state: Dictionary) -> void:
	cues.step(state)
	if not _queue.is_empty() and Time.get_ticks_msec() >= _busy_until: _bubble(_queue.pop_front())

func clear() -> void:
	_queue.clear()
	_busy_until = 0
	_bubbles.clear()

# --- The hooks -------------------------------------------------------------

## ASK FOR THE NAME, then go on with it or without it: `then` is called with the name the server has checked, or "" for no
## name. The two-name page goes here: only while the phone is online and the server can check a name, within a few seconds;
## offline, refused or late it answers "" and asks another time on Home. Nothing typed is kept or shown before that check.
## Until the page exists this answers with the checked name the game already shows.
func ask_for_name(then: Callable) -> void:
	then.call(checked_name())

## THE HINT ITEMS Elder gives at the end of school go here. Nothing is given yet.
func give_hint_items(then: Callable) -> void:
	then.call("")

func checked_name() -> String:
	var scope: Dictionary = host.pollen_scope.call() if host.pollen_scope.is_valid() else {}
	if scope.is_empty(): return ""
	return str(DisplayNames.shared().own(str(scope.server), str(scope.owner)).get("confirmed", ""))

# --- Lines in play ---------------------------------------------------------

func _due(line: Dictionary) -> void:
	for next: Dictionary in [line] + line.get("then", []):
		line_due.emit(next)
		_queue.append(next)

## A moment of the ending: its line ("on": "scene:<id>"), said at once over the scene. The scene's own times space them.
func scene_line(id: String) -> void:
	for line: Dictionary in cues.talk("scene:" + id):
		line_due.emit(line)
		_bubble(line)

## Where a line's speaker stands: a pip, or a character the world placed (world.talkers).
func speaker(id: String) -> Node3D:
	if not is_instance_valid(host.world): return null
	var figures: Variant = host.world.get("actors") if PIPS.has(id) else host.world.get("talkers")
	var figure: Variant = figures.get(PIPS.get(id, id)) if figures is Dictionary else null
	return figure if figure is Node3D else null

func _bubble(line: Dictionary) -> void:
	if line.has("points"): host.controls.point_at(str(line.points))
	if str(line.text).is_empty(): return
	var seconds := _seconds(str(line.text))
	_busy_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	_say(str(line.speaker), TalkCues.words(line, checked_name()), str(line.get("mood", "normal")), seconds, _play_layer())

static func _seconds(text: String) -> float:
	return BUBBLE_SECONDS + SECONDS_PER_LETTER * text.length()

func _say(who: String, text: String, mood: String, seconds: float, layer: Control) -> void:
	var figure := speaker(who)
	if figure == null: return
	if figure.has_method("say"): figure.call("say", mood, seconds)
	elif FACES.has(mood): figure.call("show_expression", FACES[mood], seconds)
	_bubbles.world = host.world
	_bubbles.hud = layer
	_bubbles.settings = host.settings
	_bubbles.avoid = host.play_chat.controls_in_the_way
	_bubbles.show_over(figure, "talk", str(COLORS.get(who, figure.get_meta("talk_color", ""))), text, seconds)

## In play the bubbles hang on the HUD like a chat line: they take no touch. A scene hides the HUD and draws on the overlay.
func _play_layer() -> Control:
	return host.hud if host.hud.visible else host.overlay

# --- The full talks --------------------------------------------------------

func talking() -> bool:
	return run.running

## Plays the full talk of `moment` over the world, holding the level (host.mode MODE) until it is over, then calls `then`,
## or leaves the level when a reply asked to.
func _start_talk(moment: String, then: Callable) -> void:
	_then = then
	clear()
	_drop_layer()
	_layer = Control.new()
	_layer.name = "TalkLayer"
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.gui_input.connect(_layer_input)
	# Under the HUD's own buttons, so Pause still takes its touches.
	host.hud.add_child(_layer)
	host.hud.move_child(_layer, 0)
	var skip: Button = host.controls.button(PlayerCopy.TALK_SKIP, run.skip, false)
	skip.name = "TalkSkip"
	_layer.add_child(skip)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skip.offset_right = -28.0
	skip.offset_bottom = -24.0
	_before = {"mode": host.mode, "hud": host.hud.visible}
	_hold_screen()
	run.start(_id(moment), cues.talk(moment))

func _hold_screen() -> void:
	host.mode = MODE
	host.running = false
	host.overlay.visible = false
	host.hud.visible = true
	host.stick.release()
	for control: Control in [host.stick, host.action_button, host.finish_button]: control.visible = false

## The pause card is up over the talk; Resume shows the same line again.
func pause() -> void:
	run.pause()
	clear()

func resume() -> void:
	_hold_screen()
	run.resume()

func _id(moment: String) -> String:
	return "%s:%s" % [str(host.chapter_key).get_slice("@", 0), moment]

func _line_up(line: Dictionary, replies: Array) -> void:
	_drop_replies()
	if line.has("picture"):
		var taken := [false]
		clear()
		picture_due.emit(line.picture, run.go_on, taken)
		if not taken[0]: run.go_on()
		return
	line_due.emit(line)
	_rest_faces()
	_say(str(line.speaker), TalkCues.words(line, checked_name()), str(line.get("mood", "normal")), HELD_SECONDS, _layer)
	if not replies.is_empty(): _offer(replies)

## The replies as the game's own buttons, low on the screen: a row, or two rows of two.
func _offer(replies: Array) -> void:
	var grid := GridContainer.new()
	grid.name = "TalkReplies"
	grid.columns = 2 if replies.size() == 4 else replies.size()
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	_layer.add_child(grid)
	for index in replies.size(): grid.add_child(host.controls.button(str(replies[index].text), run.reply.bind(index), index == 0))
	grid.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	grid.grow_vertical = Control.GROW_DIRECTION_BEGIN
	grid.offset_bottom = -24.0
	_replies = grid

func _rest_faces() -> void:
	for id: String in PIPS:
		var pip := speaker(id)
		if pip != null: pip.call("show_expression", Look.NORMAL, 0.0)

func _drop_replies() -> void:
	if is_instance_valid(_replies): _replies.queue_free()
	_replies = null

func _drop_layer() -> void:
	_drop_replies()
	if is_instance_valid(_layer): _layer.queue_free()
	_layer = null

func _ended(leaves: bool, _answers: Dictionary) -> void:
	clear()
	_rest_faces()
	_drop_layer()
	host.mode = _before.mode
	host.hud.visible = _before.hud
	var then: Callable = host._leave if leaves else _then
	_then = Callable()
	then.call()

func _hook_due(hook: String) -> void:
	call(HOOKS[hook], run.hook_answered)

func _layer_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: run.go_on()
