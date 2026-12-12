extends Control
## The Throw ability's aim (core/physical/abilities.gd), over the world: a
## cone opens from the pip toward where it faces; a band sweeps near and far
## until a tap locks the power, then a marker sweeps across the cone until a
## tap locks the aim and it throws (aimed). Only the two locked whole numbers
## reach the simulation, as the recorded use, so the sweep's own timing never
## changes a turn. Drawn in the stick's cream, like the throw marks.
const Abilities = preload("res://core/physical/abilities.gd")
const KNOB := Color("dce8cb")
## Seconds for one sweep across, each way.
const POWER_SWEEP := 1.1
const AIM_SWEEP := 1.3
## What the world shows a little higher than the ground (metres).
const LIFT := 0.06

## A sound the aim makes, for the screen's soundscape: a cue name and the semitones it is lifted.
signal sounded(cue: String, lift: int)
## The power sweep's blips: one every this much of the 0 to 100 power, rising up to
## CHARGE_LIFT semitones across the band.
const CHARGE_STEP := 12
const CHARGE_LIFT := 7

signal aimed(power: int, dir: int)

## Where a throw of (power, dir) comes down, from the simulation: a Callable giving
## {"dx", "dz", "dh"} in cm from the pip's feet. The marker is drawn there, on the floor it
## lands on, never on the pip's own height.
var landing_of := Callable()
var _world: Node3D
var _camera: Camera3D
var _pip: Node3D
var _facing := 0
var _phase := ""
var _clock := 0.0
var _power := 0
var _offset := 0
## The blip step the power sweep last sounded, and the aim sweep's last turn-round.
var _step := -1
var _turns := 0

func _init() -> void:
	name = "ThrowAim"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

## Opens the aim at the pip `pip` of `world`, seen by `camera`, facing whole
## degrees `facing` (0 along +x, 90 along +z).
func start(world: Node3D, camera: Camera3D, pip: Node3D, facing: int) -> void:
	_world = world
	_camera = camera
	_pip = pip
	_facing = posmod(facing, 360)
	_phase = "power"
	_clock = 0.0
	_power = 0
	_offset = 0
	_step = -1
	_turns = 0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = true
	queue_redraw()

func aiming() -> bool:
	return visible and not _phase.is_empty()

## The aim as the ground cue shows it (kit/throw_ring.gd, the shape of Abilities.wind_at):
## the ring fills with the power sweep, then the arrow points where the throw will go;
## {} when the aim is closed (a release or a cancel).
func wind() -> Dictionary:
	if not aiming(): return {}
	if _phase == "power": return {"phase": "charge", "power": _power, "dir": _facing, "fill": float(_power) / 100.0}
	return {"phase": "aim", "power": _power, "dir": posmod(_facing + _offset, 360), "fill": 1.0}

## Closes the aim without a throw.
func cancel() -> void:
	_phase = ""
	visible = false

## The power (0 to 100) a sweep shows `seconds` in, and the aim offset (whole degrees inside the cone).
static func sweep_power(seconds: float) -> int:
	return int(round(_ping(seconds / POWER_SWEEP) * 100.0))

static func sweep_offset(seconds: float) -> int:
	return int(round((_ping(seconds / AIM_SWEEP) * 2.0 - 1.0) * Abilities.THROW_CONE_DEG))

static func _ping(t: float) -> float:
	var f := fposmod(t, 2.0)
	return f if f <= 1.0 else 2.0 - f

func _process(delta: float) -> void:
	if not aiming(): return
	if not is_instance_valid(_pip) or not is_instance_valid(_camera):
		cancel()
		return
	_clock += delta
	if _phase == "power":
		_power = sweep_power(_clock)
		var step := _power / CHARGE_STEP
		if step != _step:
			_step = step
			sounded.emit("throw_charge", int(round(float(_power) / 100.0 * CHARGE_LIFT)))
	else:
		_offset = sweep_offset(_clock)
		var turns := int(floor(_clock / AIM_SWEEP))
		if turns != _turns:
			_turns = turns
			sounded.emit("throw_aim", 0)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not aiming(): return
	var tapped: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if not tapped: return
	accept_event()
	if _phase == "power":
		_phase = "aim"
		_clock = AIM_SWEEP * 0.5
		_turns = int(floor(_clock / AIM_SWEEP))
		_offset = 0
		return
	var power := _power
	var dir := posmod(_facing + _offset, 360)
	cancel()
	aimed.emit(power, dir)

## Where the throw of the current power and aim comes down, on screen, at its real height.
func landing_point(power: int, degrees: int) -> Vector2:
	if not landing_of.is_valid(): return _point(degrees, float(Abilities.throw_reach(power)))
	var rest: Dictionary = landing_of.call(power, degrees)
	var along := Vector3(float(rest.dx), float(rest.dh), float(rest.dz)) / 100.0
	return _camera.unproject_position(_pip.global_position + _world.global_basis * along + Vector3(0, LIFT, 0))

func _point(degrees: int, reach_cm: float) -> Vector2:
	var along := Vector3(cos(deg_to_rad(float(degrees))), 0.0, sin(deg_to_rad(float(degrees)))) * reach_cm / 100.0
	var at := _pip.global_position + _world.global_basis * along + Vector3(0, LIFT, 0)
	return _camera.unproject_position(at)

func _draw() -> void:
	if not aiming() or not is_instance_valid(_pip) or not is_instance_valid(_camera) or not is_instance_valid(_world): return
	var cone := Abilities.THROW_CONE_DEG
	var near := float(Abilities.THROW_MIN_CM)
	var far := float(Abilities.THROW_MAX_CM)
	var origin := _camera.unproject_position(_pip.global_position + Vector3(0, LIFT, 0))
	var faint := Color(KNOB, 0.35)
	draw_line(origin, _point(_facing - cone, far), faint, 2.0, true)
	draw_line(origin, _point(_facing + cone, far), faint, 2.0, true)
	_band(near, faint, 2.0)
	_band(far, faint, 2.0)
	var reach := float(Abilities.throw_reach(_power))
	_band(reach, Color(KNOB, 0.9), 6.0 if _phase == "power" else 3.0)
	if _phase == "aim":
		var to := landing_point(_power, posmod(_facing + _offset, 360))
		for index in range(1, 8): draw_circle(origin.lerp(to, float(index) / 8.0), 2.5, Color(KNOB, 0.8))
		draw_circle(to, 9.0, Color(KNOB, 0.9), false, 3.0, true)
		draw_circle(to, 3.0, KNOB)

func _band(reach_cm: float, ink: Color, width: float) -> void:
	var points := PackedVector2Array()
	var cone := Abilities.THROW_CONE_DEG
	for degrees in range(_facing - cone, _facing + cone + 1, 5): points.append(_point(degrees, reach_cm))
	draw_polyline(points, ink, width, true)
