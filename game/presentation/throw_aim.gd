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
const TapReach = preload("res://presentation/kit/tap_reach.gd")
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

## The flight a throw of (power, dir) would make now (simulation.gd throw_path, the very
## flight the throw then flies by, where the world draws it: cooperative_world.gd
## throw_path_points): a Callable giving {"points" (global, one a tick from over the pip's
## head to where the landed item is drawn), "feet" (global, where the pip stands in the
## rules), "touch" (the index where its arc comes down; after it, its slide to its rest),
## "lost"}. The arc is drawn through those points and the marker on the last, so the aim
## is the flight by construction; nothing here is anchored on the pip's drawn body, which
## eases after the rules and rides decks and sags on its own.
var path_of := Callable()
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
## The range bands, by power: [offsets in the world's axes, metres from the pip's feet, flat
## on its floor], kept for the aim's life and seen through the camera every frame from where
## the pip stands then, so a camera that follows the pip mid-aim carries the whole drawing
## with the world.
var _bands: Dictionary = {}
## This frame's flight (path_of) for the aim as it stands, asked once a frame.
var _path: Dictionary = {}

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
	_path = _flight(0, _facing)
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
	_path = {}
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
	var dir := _aimed_dir()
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
			sounded.emit("throw_charge", int(round(float(_power) / 100.0 * CHARGE_LIFT)))
	else:
		_offset = sweep_offset(_clock)
		var turns := int(floor(_clock / AIM_SWEEP))
		if turns != _turns:
			_turns = turns
			sounded.emit("throw_aim", 0)
	_path = _flight(_power, _aimed_dir())
	queue_redraw()

## Where the throw goes as the aim stands: toward where the pip faces while the power
## charges, then the swept aim.
func _aimed_dir() -> int:
	return posmod(_facing + _offset, 360) if _phase == "aim" else _facing

## The flight of (power, dir) from path_of; without one (a bare aim), straight from the
## pip's drawn feet, nothing but its reach.
func _flight(power: int, degrees: int) -> Dictionary:
	if path_of.is_valid(): return path_of.call(power, degrees)
	var feet := _pip.global_position if is_instance_valid(_pip) else Vector3.ZERO
	var end := feet + _world.global_basis * _offset_at(degrees, float(Abilities.throw_reach(power))) if is_instance_valid(_world) else feet
	return {"points": PackedVector3Array([feet, end]), "feet": feet, "touch": 1, "lost": false}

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
		_path = _flight(_power, _aimed_dir())
		queue_redraw()
		return
	release()

## A tap over a pass_through control is that control's, not the aim's.
func _has_point(point: Vector2) -> bool:
	var at := get_global_transform() * point
	for control: Control in pass_through:
		if is_instance_valid(control) and control.is_visible_in_tree() and TapReach.takes(control, control.get_global_transform().affine_inverse() * at): return false
	return Rect2(Vector2.ZERO, size).has_point(point)

## Where the throw of `power` and `degrees` comes down: {"point" (on screen, where the
## landed item will be drawn), "lost"}.
func landing(power: int, degrees: int) -> Dictionary:
	var flight := _flight(power, degrees)
	var points: PackedVector3Array = flight.points
	return {"point": _seen(points[points.size() - 1]), "lost": bool(flight.get("lost", false))}

## The offset (metres, in the world's own axes) `reach_cm` from the pip's feet toward
## `degrees`, `dh_cm` above them.
static func _offset_at(degrees: int, reach_cm: float, dh_cm: float = 0.0) -> Vector3:
	return Vector3(cos(deg_to_rad(float(degrees))) * reach_cm, dh_cm, sin(deg_to_rad(float(degrees))) * reach_cm) / 100.0

## Where the camera sees global point `at` now, a little above it.
func _seen(at: Vector3) -> Vector2:
	return _camera.unproject_position(at + Vector3(0, LIFT, 0))

## Where the pip stands in the rules this frame (global).
func _feet() -> Vector3:
	return _path.get("feet", _pip.global_position) if not _path.is_empty() else _pip.global_position

## Gap (px) between the arc's dots, and how far from the pip's feet the first one sits.
const DOT_GAP := 16.0

func _draw() -> void:
	if not aiming() or not is_instance_valid(_pip) or not is_instance_valid(_camera) or not is_instance_valid(_world): return
	if _path.is_empty(): _path = _flight(_power, _aimed_dir())
	var feet := _feet()
	var origin := _seen(feet)
	var faint := Color(KNOB, 0.35)
	var far_band := _band_points(100, feet)
	draw_line(origin, far_band[0], faint, 2.0, true)
	draw_line(origin, far_band[far_band.size() - 1], faint, 2.0, true)
	draw_polyline(_band_points(0, feet), faint, 2.0, true)
	draw_polyline(far_band, faint, 2.0, true)
	if _phase == "power":
		draw_polyline(_band_points(_power, feet), Color(KNOB, 0.9), 6.0, true)
		return
	draw_polyline(_band_points(_power, feet), Color(KNOB, 0.55), 3.0, true)
	# Where the sweep points now, on the band: it moves with the sweep however the landing
	# below snaps to a holder or a crossing's end.
	draw_circle(_seen(feet + _world.global_basis * _offset_at(_aimed_dir(), float(Abilities.throw_reach(_power)))), 4.0, Color(KNOB, 0.9))
	var lost := bool(_path.get("lost", false))
	var ink := LOST if lost else KNOB
	var points: PackedVector3Array = _path.get("points", PackedVector3Array())
	if points.is_empty(): return
	var touch := clampi(int(_path.get("touch", points.size() - 1)), 0, points.size() - 1)
	var arc := PackedVector2Array()
	for index in range(touch + 1): arc.append(_seen(points[index]))
	_dots(arc, Color(ink, 0.85))
	# A slide from where the arc comes down to its rest (a crossing's end, a holder): a line.
	if touch < points.size() - 1:
		var slide := PackedVector2Array()
		for index in range(touch, points.size()): slide.append(_seen(points[index]))
		draw_polyline(slide, Color(ink, 0.85), 2.5, true)
	var to := _seen(points[points.size() - 1])
	draw_circle(to, 9.0, Color(ink, 0.9), false, 3.0, true)
	if not lost:
		draw_circle(to, 3.0, KNOB)
		return
	for corner: Vector2 in [Vector2(5, 5), Vector2(5, -5)]: draw_line(to - corner, to + corner, ink, 3.0, true)

## Round dots DOT_GAP apart along the screen polyline `line`, the first a gap off its start.
func _dots(line: PackedVector2Array, ink: Color) -> void:
	var due := DOT_GAP
	for index in range(1, line.size()):
		var from := line[index - 1]
		var length := from.distance_to(line[index])
		var along := due
		while along <= length:
			draw_circle(from.lerp(line[index], along / length), 2.5, ink)
			along += DOT_GAP
		due = along - length

## The band a throw of `power` reaches across the cone, flat on the floor the pip stands on
## at `feet` (global), on screen as the camera sees it this frame. Its offsets are kept by
## power for the aim's life; only the cheap projection runs each frame. The band shows the
## reach; where each throw really lands is the arc and its marker.
func _band_points(power: int, feet: Vector3) -> PackedVector2Array:
	if not _bands.has(power):
		var offsets: Array[Vector3] = []
		var cone := Abilities.THROW_CONE_DEG
		var reach := float(Abilities.throw_reach(power))
		for degrees in range(_facing - cone, _facing + cone + 1, 5): offsets.append(_offset_at(degrees, reach))
		_bands[power] = offsets
	var points := PackedVector2Array()
	for offset: Vector3 in _bands[power]: points.append(_seen(feet + _world.global_basis * offset))
	return points
