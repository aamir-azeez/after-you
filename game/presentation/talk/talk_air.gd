extends ColorRect
## What is in the air while a talk is had: a tint over the level under the talk's own screen (fog so thick that nobody shows, a
## dark hour), and no music or ambience. A story file names it ("airs", content/story/layer.gd), level_talk.gd puts it up, and
## it frees itself once it has cleared after the talk. What an air names as "lit" shows through it: a soft round hole goes
## along with each.
const SafeArea = preload("res://presentation/safe_area.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SHADER := "res://presentation/talk/talk_air.gdshader"
## Seconds from one air to the next.
const EASE := 1.4
## As many holes as the shader has.
const MOST := 6

## (what an air names as lit) -> [[where it is (m), how wide its light goes round it (m), how clear (0 to 1)], ...].
var lights: Callable
## What was lit so far -> how far its hole is open, 0 to 1.
var _lit := {}
var _now: Array = []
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
	if at_once: settle()

## At once as it is going to be.
func settle() -> void:
	_age = EASE
	color = _to
	for thing: Variant in _lit: _lit[thing] = 1.0 if thing in _now else 0.0
	_let_through()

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
	# A dark that goes keeps its holes till it is gone.
	if float(air.get("alpha", 0.0)) > 0.0:
		_now = air.get("lit", [])
		for thing: Variant in _now: _lit.get_or_add(thing, 0.0)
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
	for thing: Variant in _lit: _lit[thing] = move_toward(_lit[thing], 1.0 if thing in _now else 0.0, delta / EASE)
	_let_through()
	if _leaving and _age >= EASE: queue_free()

## Where the holes are on the screen now.
func _let_through() -> void:
	if _lit.is_empty() or not lights.is_valid() or not is_inside_tree(): return
	if material == null:
		var made := ShaderMaterial.new()
		made.shader = LazyScripts.fetch(SHADER)
		material = made
	var holes := PackedVector4Array()
	var camera := get_viewport().get_camera_3d()
	var into := get_global_transform_with_canvas().affine_inverse()
	for thing: Variant in _lit:
		if _lit[thing] <= 0.0 or camera == null: continue
		for light: Array in lights.call(thing):
			if holes.size() == MOST or camera.is_position_behind(light[0]): continue
			var middle := into * camera.unproject_position(light[0])
			var edge := into * camera.unproject_position(light[0] + camera.global_basis.x * float(light[1]))
			holes.append(Vector4(middle.x, middle.y, middle.distance_to(edge), float(light[2]) * smoothstep(0.0, 1.0, _lit[thing])))
	var count := holes.size()
	holes.resize(MOST)
	(material as ShaderMaterial).set_shader_parameter("holes", holes)
	(material as ShaderMaterial).set_shader_parameter("count", count)

func _exit_tree() -> void:
	AudioMix.release(self)
