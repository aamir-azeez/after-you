extends Control
## What every replay shows over the level beside the shared Pause, Fast-forward and Skip:
## the stages of the run that plays (presentation/replay_stages.gd), a tap on one going to
## it, and Older runs where the player has other runs of the level.
##
## The bar tucks itself away once nobody has touched the screen for a while, so it does
## not cover the level, and any touch brings it back. That touch only brings it back:
## what it lands on in the bar is not pressed.
##
## Both replay players put one in their HUD (attach): the chapter screen's
## (presentation/run_replay_flow.gd) and the shared viewer (presentation/shared_replay_view.gd).
signal stage_chosen(stage: int)
signal older_runs_asked

const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ReplayLoadingBar = preload("res://presentation/replay_loading_bar.gd")
const ReplayStages = preload("res://presentation/replay_stages.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
## Seconds without a touch before the bar goes, and how long it takes to go or come.
const IDLE_SECONDS := 3.0
const SLIDE_SECONDS := 0.25
const SLIDE := 48.0
## How long going to a stage may take before the wait shows.
const WAIT_SECONDS := 0.3
const EDGE := 8.0
const PAD := 8
## The room the stick's side and the Fast-forward side of the HUD keep (chapter_controls.gd).
const STICK_SIDE := 204.0
const BUTTON_SIDE := 252.0
const OLDER_SIZE := Vector2(190, 50)
const WAIT_WIDTH := 280.0

var strip: ReplayStages
var bar: PanelContainer
var older_button: Button
var wait_bar: ReplayLoadingBar
var _controls: CanvasLayer
var _on := false
var _awake := false
var _touching := false
var _idle := 0.0
var _waited := -1.0
## The stage just tapped, -1 for none, and whether a frame has shown it picked: building
## a stage takes a moment, and the tap is answered before that.
var _chosen := -1
var _seen := false
var _slide: Tween
## 0 tucked away, 1 in its place.
var _shown := 0.0

static func attach(controls: CanvasLayer) -> Control:
	var deck: Control = new()
	deck._controls = controls
	controls.hud.add_child(deck)
	return deck

func _init() -> void:
	name = "ReplayDeck"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar = PanelContainer.new()
	bar.name = "StageBar"
	bar.add_theme_stylebox_override("panel", ControlTheme.padded(ControlTheme.rounded(Color(UiTokens.BOX, 0.94), 18, UiTokens.PANEL_EDGE), PAD, PAD))
	strip = ReplayStages.new()
	strip.focusable = false
	strip.chosen.connect(_choose)
	bar.add_child(strip)
	add_child(bar)
	bar.minimum_size_changed.connect(_place)
	resized.connect(_place)
	wait_bar = ReplayLoadingBar.new()
	wait_bar.name = "SeekWait"
	wait_bar.visible = false
	wait_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wait_bar)
	set_process(false)
	set_process_input(false)

func _ready() -> void:
	# The Pause pill's own look, so the two read as one row.
	older_button = _controls.button(PlayerCopy.REPLAY_OLDER_RUNS, func() -> void: older_runs_asked.emit(), false)
	older_button.name = "OlderRuns"
	older_button.focus_mode = Control.FOCUS_NONE
	older_button.visible = false
	older_button.custom_minimum_size = OLDER_SIZE
	older_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	add_child(older_button)
	wait_bar.reduced_motion = _reduced()

## The run to show: its level and the stages it holds. One stage alone needs no bar.
func show_run(chapter_key: String, stages: Array) -> void:
	strip.show_stages(chapter_key, stages)
	_show_at(_shown)
	_place.call_deferred()
	_wake()

func _choose(stage: int) -> void:
	strip.mark(stage)
	_chosen = stage
	_seen = false

## The stage that plays now.
func mark(stage: int) -> void:
	strip.mark(stage)

func offer_older(available: bool) -> void:
	older_button.visible = available
	_place()

## Whether a replay this deck belongs to is on screen. Cheap to call every tick.
func set_on(on: bool) -> void:
	if on == _on: return
	_on = on
	visible = on
	set_process_input(on)
	set_process(on)
	if on: _wake()
	else:
		set_waiting(false)
		_chosen = -1
		_show_at(0.0)
		_awake = false

## A stage was asked for that is not worked out yet: the wait shows if it lasts.
func set_waiting(waiting: bool) -> void:
	if not waiting:
		_waited = -1.0
		wait_bar.visible = false
	elif _waited < 0.0:
		_waited = 0.0
		_wake()

func tucked() -> bool:
	return not _awake

## Whether the bar takes taps now.
func open_to_taps() -> bool:
	return _awake and bar.mouse_behavior_recursive != Control.MOUSE_BEHAVIOR_DISABLED

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	var press := event is InputEventScreenTouch or event is InputEventMouseButton
	if press: _touching = event.is_pressed()
	elif not (event is InputEventScreenDrag): return
	_idle = 0.0
	if press and event.is_pressed(): _wake()
	# The touch that woke the bar is over: the next one may press it.
	elif press and _awake: _take_taps.call_deferred()

func _process(delta: float) -> void:
	# A card over the level is no time spent watching.
	if not is_visible_in_tree(): return
	if _chosen >= 0:
		if _seen:
			var stage := _chosen
			_chosen = -1
			stage_chosen.emit(stage)
		_seen = true
	if _waited >= 0.0:
		_waited += delta
		if _waited >= WAIT_SECONDS:
			if not wait_bar.visible:
				wait_bar.visible = true
				wait_bar.update_progress({"phase": "preparing"})
				_place()
		return
	if not _awake or _touching: return
	_idle += delta
	if _idle >= IDLE_SECONDS: _tuck()

func _wake() -> void:
	_idle = 0.0
	if _awake or not _on: return
	_awake = true
	# Deaf until the touch that brought it back has ended.
	bar.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if _touching else Control.MOUSE_BEHAVIOR_INHERITED
	_move_to(1.0)

func _take_taps() -> void:
	if _awake and not _touching: bar.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED

func _tuck() -> void:
	_awake = false
	bar.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_move_to(0.0)

func _move_to(shown: float) -> void:
	if _slide != null: _slide.kill()
	_slide = null
	if _reduced() or not is_inside_tree():
		_show_at(shown)
		return
	_slide = create_tween()
	_slide.tween_method(_show_at, _shown, shown, SLIDE_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _show_at(shown: float) -> void:
	if _slide != null and not _on: _slide.kill()
	_shown = shown
	bar.modulate.a = shown
	bar.visible = shown > 0.0 and strip.stages().size() > 1
	# The hint line sits where the bar does.
	if is_instance_valid(_controls.hint_label): _controls.hint_label.modulate.a = 1.0 - shown if bar.visible else 1.0
	_place()

func _place() -> void:
	if not is_inside_tree() or size.x <= 0.0: return
	var left_handed: bool = bool(_controls.settings.get("left_handed", false))
	var from := BUTTON_SIDE if left_handed else STICK_SIDE
	var room := size.x - STICK_SIDE - BUTTON_SIDE
	var wide := minf(room, strip.full_width() + PAD * 2)
	var tall := bar.get_combined_minimum_size().y
	bar.size = Vector2(wide, tall)
	bar.position = Vector2(from + (room - wide) * 0.5, size.y - EDGE - tall + (1.0 - _shown) * SLIDE)
	wait_bar.size.x = WAIT_WIDTH
	wait_bar.position = Vector2((size.x - WAIT_WIDTH) * 0.5, size.y - EDGE - tall - wait_bar.get_combined_minimum_size().y - 4.0)
	if older_button != null:
		older_button.offset_right = _controls.row_end()
		older_button.offset_left = older_button.offset_right - OLDER_SIZE.x
		older_button.offset_top = _controls.pause_button.offset_top
		older_button.offset_bottom = older_button.offset_top + OLDER_SIZE.y

func _reduced() -> bool:
	return _controls != null and bool(_controls.settings.get("reduced_motion", false))
