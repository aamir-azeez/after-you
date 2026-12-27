extends ColorRect
## What is in the air while a talk is had: a tint over the level under the talk's own screen (fog so thick that nobody shows, a
## dark hour), and no music or ambience. A story file names it ("airs", content/story/layer.gd), level_talk.gd puts it up, and
## it frees itself once it has cleared after the talk.
const SafeArea = preload("res://presentation/safe_area.gd")
const AudioMix = preload("res://services/audio_mix.gd")
## Seconds from one air to the next.
const EASE := 1.4

var _airs: Array = []
var _from := Color.TRANSPARENT
var _to := Color.TRANSPARENT
var _age := EASE
var _leaving := false

func _init() -> void:
	name = "TalkAir"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.TRANSPARENT

## `airs`: the talk's rows. `at_once`: the level opens in the first one, so nobody sees it clear before.
func open(airs: Array, at_once: bool) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.bleed(self)
	_airs = airs
	line(0)
	if not at_once: return
	_age = EASE
	color = _to

## The talk's line or picture with this number, from 0, is up.
func line(number: int) -> void:
	var now := {}
	for air: Dictionary in _airs:
		if int(air.get("from", 0)) <= number: now = air
	_ease_to(now)

func leave() -> void:
	_leaving = true
	_ease_to({})

func _ease_to(air: Dictionary) -> void:
	AudioMix.set_quiet(self, bool(air.get("quiet", false)))
	var next := Color(Color(str(air.get("tint", "000000"))), float(air.get("alpha", 0.0)))
	# Nothing in the air has no colour of its own: what is there only thins out, and what comes only thickens.
	if next.a <= 0.0: next = Color(_to, 0.0)
	if next == _to: return
	_from = Color(next, 0.0) if color.a <= 0.0 else color
	_to = next
	_age = 0.0

func _process(delta: float) -> void:
	_age = minf(_age + delta, EASE)
	color = _from.lerp(_to, smoothstep(0.0, 1.0, _age / EASE))
	if _leaving and _age >= EASE: queue_free()

func _exit_tree() -> void:
	AudioMix.release(self)
