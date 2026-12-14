extends Control
## The Throw ability's aim (core/physical/abilities.gd), over the world: a
## cone opens from the pip toward where it faces; a band sweeps near and far
## until a tap locks the power, then a marker sweeps across the cone until a
## tap locks the aim and it throws (aimed). Only the two locked whole numbers
## reach the simulation, as the recorded use, so the sweep's own timing never
## changes a turn. Drawn in the stick's cream, like the throw marks. An open aim
## ends in a throw or in cancel() (owner, 2026-12-14): the ability button, turned into a
## cancel while aiming, is the only way out, and the screen records it as a use that
## starts the full rest. release() throws along the aim as it stands (the turn's last
## tick), hold() freezes it under a pause and gives the same aim back, and close() is
## only for a turn that is over or a world that is gone. A tap anywhere but the HUD's
## own buttons (pass_through) is the aim's.
const Abilities = preload("res://core/physical/abilities.gd")
const KNOB := Color("dce8cb")
## A throw that would be lost (water, or off the world): the marker and its dots in the
## coral of danger (control_theme.gd DANGER_FILL, not preloaded: that script pulls in the
## touch input), with a cross in the ring, so it shows before the tap.
const LOST := Color("e9b3aa")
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
## The aim was backed out of (cancel()): the item stays in hand.
signal cancelled

## Where a throw of (power, dir) comes down, from the simulation (simulation.gd
## throw_landing, the one landing the throw flies to): a Callable giving {"dx", "dz",
## "dh"} in cm from the pip's feet and "lost". The marker is drawn there, on the floor it
## lands on (the water's face when lost), never on the pip's own height.
var landing_of := Callable()
## The HUD controls a tap still reaches while the aim is open (Pause, and the greyed
## Put down and Finish, which then do nothing): the aim leaves their rects alone.
var pass_through: Array[Control] = []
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
## Frozen under a pause (hold): no sweep, not shown, the same aim when it comes back.
var _held := false
## The range bands, by power: [points in the world's axes, metres from the pip's feet], kept for
## the aim's life and seen through the camera every frame, so a camera that follows the pip
## mid-aim carries the whole drawing with the world.
var _bands: Dictionary = {}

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
	_held = false
	_bands.clear()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = true
	queue_redraw()

## Whether an aim is open (held under a pause too): it ends in a throw, cancel() or close().
func aiming() -> bool:
	return not _phase.is_empty()

## Freezes the aim while the screen is paused (`on`) and gives the same aim back after:
## its phase, power and sweep stay just as they were.
func hold(on: bool) -> void:
	if not aiming(): return
	_held = on
	visible = not on
	if not on:
		_bands.clear()
		queue_redraw()

## The aim as the ground cue shows it (kit/throw_ring.gd, the shape of Abilities.wind_at):
## the ring fills with the power sweep, then the arrow points where the throw will go;
## {} when the aim is closed (thrown, or its turn over).
func wind() -> Dictionary:
	if not aiming(): return {}
	if _phase == "power": return {"phase": "charge", "power": _power, "dir": _facing, "fill": float(_power) / 100.0}
	return {"phase": "aim", "power": _power, "dir": posmod(_facing + _offset, 360), "fill": 1.0}

## Closes the aim without a throw: only for a turn that is over or a world that is gone,
## never a player's choice (that is cancel()).
func close() -> void:
	_phase = ""
	_held = false
	_bands.clear()
	visible = false

## The player backs out of the aim, in either stage: it closes (the ring fades as on a
## throw) and `cancelled` tells the screen to record the use. Nothing is thrown.
func cancel() -> void:
	if not aiming() or _held: return
	close()
	cancelled.emit()

## Throws now along the aim as it stands: the power the sweep shows (while it still
## charges, toward where the pip faces) and the aim's offset. For the turn's last tick.
func release() -> void:
	if not aiming(): return
	var power := _power
	var dir := posmod(_facing + _offset, 360) if _phase == "aim" else _facing
	close()
	aimed.emit(power, dir)

## The power (0 to 100) a sweep shows `seconds` in, and the aim offset (whole degrees inside the cone).
static func sweep_power(seconds: float) -> int:
	return int(round(_ping(seconds / POWER_SWEEP) * 100.0))

static func sweep_offset(seconds: float) -> int:
	return int(round((_ping(seconds / AIM_SWEEP) * 2.0 - 1.0) * Abilities.THROW_CONE_DEG))

static func _ping(t: float) -> float:
	var f := fposmod(t, 2.0)
	return f if f <= 1.0 else 2.0 - f

func _process(delta: float) -> void:
	if not aiming() or _held: return
	if not is_instance_valid(_pip) or not is_instance_valid(_camera):
		close()
		return
	_clock += delta
	if _phase == "power":
		_power = sweep_power(_clock)
		var step := _power / CHARGE_STEP
		if step != _step:
			_step = step
			for key: int in _bands.keys():
				if key != 0 and key != 100: _bands.erase(key)
			sounded.emit("throw_charge", int(round(float(_power) / 100.0 * CHARGE_LIFT)))
	else:
		_offset = sweep_offset(_clock)
		var turns := int(floor(_clock / AIM_SWEEP))
		if turns != _turns:
			_turns = turns
			sounded.emit("throw_aim", 0)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not aiming() or _held: return
	# One finger is one tap: a phone sends a touch and the mouse press Godot makes from it
	# (DEVICE_ID_EMULATION), and only the touch counts, so the power lock never throws too.
	var mouse: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION
	var tapped: bool = mouse or (event is InputEventScreenTouch and event.pressed)
	if not tapped: return
	accept_event()
	if _phase == "power":
		_phase = "aim"
		_clock = AIM_SWEEP * 0.5
		_turns = int(floor(_clock / AIM_SWEEP))
		_offset = 0
		return
	release()

## A tap over a pass_through control is that control's, not the aim's.
func _has_point(point: Vector2) -> bool:
	var at := get_global_transform() * point
	for control: Control in pass_through:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(at): return false
	return Rect2(Vector2.ZERO, size).has_point(point)

## Where the throw of `power` and `degrees` comes down: {"point" (on screen, at its real
## height), "lost"}.
func landing(power: int, degrees: int) -> Dictionary:
	if not landing_of.is_valid(): return {"point": _point(degrees, float(Abilities.throw_reach(power))), "lost": false}
	var rest: Dictionary = landing_of.call(power, degrees)
	var along := Vector3(float(rest.dx), float(rest.dh), float(rest.dz)) / 100.0
	return {"point": _seen(along), "lost": bool(rest.get("lost", false))}

## The screen point `reach_cm` from the pip toward `degrees`, `dh_cm` above its feet.
func _point(degrees: int, reach_cm: float, dh_cm: float = 0.0) -> Vector2:
	return _seen(_offset_at(degrees, reach_cm, dh_cm))

## The offset (metres, in the world's own axes) `reach_cm` from the pip's feet toward
## `degrees`, `dh_cm` above them.
static func _offset_at(degrees: int, reach_cm: float, dh_cm: float = 0.0) -> Vector3:
	return Vector3(cos(deg_to_rad(float(degrees))) * reach_cm, dh_cm, sin(deg_to_rad(float(degrees))) * reach_cm) / 100.0

## Where the camera sees `offset` (the world's own axes) from the pip's feet now, a little
## above the ground: the pip, the world's turn and the camera as they are this frame.
func _seen(offset: Vector3) -> Vector2:
	return _camera.unproject_position(_pip.global_position + _world.global_basis * offset + Vector3(0, LIFT, 0))

## How far above (below) the pip's feet a throw of `power` toward `degrees` comes down:
## the floor the band crosses there, as the marker stands on it.
func _drop_cm(power: int, degrees: int) -> float:
	return float(landing_of.call(power, degrees).get("dh", 0)) if landing_of.is_valid() else 0.0

func _draw() -> void:
	if not aiming() or not is_instance_valid(_pip) or not is_instance_valid(_camera) or not is_instance_valid(_world): return
	var origin := _seen(Vector3.ZERO)
	var faint := Color(KNOB, 0.35)
	var far_band := _band_points(100)
	draw_line(origin, far_band[0], faint, 2.0, true)
	draw_line(origin, far_band[far_band.size() - 1], faint, 2.0, true)
	draw_polyline(_band_points(0), faint, 2.0, true)
	draw_polyline(far_band, faint, 2.0, true)
	draw_polyline(_band_points(_power), Color(KNOB, 0.9), 6.0 if _phase == "power" else 3.0, true)
	if _phase == "aim":
		var down := landing(_power, posmod(_facing + _offset, 360))
		var to: Vector2 = down.point
		var ink := LOST if bool(down.lost) else KNOB
		for index in range(1, 8): draw_circle(origin.lerp(to, float(index) / 8.0), 2.5, Color(ink, 0.8))
		draw_circle(to, 9.0, Color(ink, 0.9), false, 3.0, true)
		if not bool(down.lost):
			draw_circle(to, 3.0, KNOB)
			return
		for corner: Vector2 in [Vector2(5, 5), Vector2(5, -5)]: draw_line(to - corner, to + corner, ink, 3.0, true)

## The band a throw of `power` reaches across the cone, each point on the floor it
## crosses there (the cone and bands sit on the ground the marker does), on screen as the
## camera sees it this frame. Its world points are kept by power for the aim's life, and
## while the power charges only the band in view is asked again, once per charge step, so a
## slow phone is not hit every frame; only the cheap projection runs each frame.
func _band_points(power: int) -> PackedVector2Array:
	if not _bands.has(power):
		var offsets: Array[Vector3] = []
		var cone := Abilities.THROW_CONE_DEG
		var reach := float(Abilities.throw_reach(power))
		for degrees in range(_facing - cone, _facing + cone + 1, 5): offsets.append(_offset_at(degrees, reach, _drop_cm(power, posmod(degrees, 360))))
		_bands[power] = offsets
	var points := PackedVector2Array()
	for offset: Vector3 in _bands[power]: points.append(_seen(offset))
	return points
