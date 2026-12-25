extends Node
## The 3D side of a talk that holds the level: the camera glides from exactly where the level's own stands to the speakers and
## back (talk_camera.gd), the one who speaks turns to the others and they to it, and a talk that asks for it walks them
## together first and home again after. Nobody is ever moved at once, and the level itself is not touched: the pips end where
## the turn has them. Speakers too far apart, or a talk with "view": "level", keep the level's camera.
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Stock = preload("res://presentation/talk/talk_stock.gd")
const TOGETHER := 4.2
const GLIDE := 1.1
const CLOSE_IN := 0.8
const BACK := 0.9
const PIP_TALL := 1.0
const PIP_WALK := 1.7
const HURRY := 3.0
const PITCH := 14.0
## The talk panel covers the foot of the screen, so the view everyone shares looks this share of its height lower.
const OVER_PANEL := 0.12
## It covers this share; whoever talks, and a pip that only stands by, is above it, with room under its feet for its ring and over its head for a jump
## (feelings.gd), in metres.
const UNDER_PANEL := 0.26
const UNDER_FEET := 0.15
const OVER_HEAD := 0.35
const MOMENT_PITCH := 6.0
## How far round from the level's own camera a big moment may be seen from (degrees), the first that shows the speaker whole.
const MOMENT_TURNS := [16.0, 4.0, 32.0, 48.0]
## Where a speaker is looked at to see whether it is whole: across its face, close enough together that no post fits between
## two of them, and its two sides lower down. [sideways, up], in shares of how tall it is.
const LOOKED_AT := [[0.0, 0.64], [0.1, 0.64], [-0.1, 0.64], [0.2, 0.64], [-0.2, 0.64], [0.29, 0.64], [-0.29, 0.64], [0.38, 0.62], [-0.38, 0.62], [0.27, 0.25], [-0.27, 0.25]]
## A pip or a character turns its face at most this far from the camera's side.
const TURN := deg_to_rad(62.0)
const TURN_CLOSE := deg_to_rad(26.0)

var world: Node3D
var reduced := false
## The level's own (talk_stock.gd), which knows what stands about; one made here knows of nothing.
var stock := Stock.new()
var _lens: Camera3D
var _own: Camera3D
var _figures := {}
var _homes := {}
var _walks := {}
var _speaker := ""
var _wide := {}
var _close := false
## A big moment is on: its speaker shows its face.
var _close_up := false
## Where the camera looks from, once it is there.
var _ahead := 0.0
var _leaving := -1.0
var _done: Callable
var _hurry := 1.0
var _badges: Array[Node3D] = []

## `figures`: speaker id -> its node ("p0" and "p1" are the world's pips). `walks`: speaker id -> the spot it walks to.
func open(world_: Node3D, figures: Dictionary, close: bool, walks: Dictionary = {}) -> void:
	world = world_
	_figures = figures
	_own = world.get_viewport().get_camera_3d()
	if _own != null: _ahead = float(TalkCamera.of_ortho(_own).yaw)
	for id: String in walks:
		if not figures.has(id): continue
		_homes[id] = world.actor_targets.get(id, figures[id].global_position)
		_walk(id, walks[id], 1.0)
	_close = close and _own != null and _own.projection == Camera3D.PROJECTION_ORTHOGONAL
	if _close: _wide = _view_of(figures.keys(), walks)
	if not _wide.is_empty(): _to(_wide, GLIDE)

## The view that shows everyone who talks, {} when they stand too far apart for one.
func _view_of(ids: Array, walks: Dictionary) -> Dictionary:
	if ids.is_empty(): return {}
	var box := AABB()
	for index in ids.size():
		var at: Vector3 = walks.get(ids[index], _figures[ids[index]].global_position)
		box = AABB(at, Vector3.ZERO) if index == 0 else box.expand(at)
	var spread := Vector2(box.size.x, box.size.z).length()
	if spread > TOGETHER: return {}
	var yaw := rad_to_deg(float(TalkCamera.of_ortho(_own).yaw))
	# The screen's up and across. A pip that is in the picture anyway stays whole in it too, speaker or not.
	var lean := deg_to_rad(PITCH)
	var turn := deg_to_rad(yaw)
	var up := Vector3(-sin(turn) * sin(lean), cos(lean), -cos(turn) * sin(lean))
	var across := Vector3(cos(turn), 0, -sin(turn))
	var centre := box.get_center()
	var high := maxf(2.52, (spread + 1.8) / (_aspect() * 0.8))
	var stands: Array = ids.map(func(id: String) -> Array: return [walks.get(id, _figures[id].global_position), _tall(id)])
	for slot: String in world.actors:
		var pip: Node3D = world.actors[slot]
		var off := pip.global_position - centre
		if not slot in ids and pip.visible and absf(off.dot(across)) < high * _aspect() * 0.5 and absf(off.dot(up)) < high * 0.6: stands.append([pip.global_position, PIP_TALL])
	# How far along the screen's up the lowest feet and the highest head are from the middle.
	var low := INF
	var top := -INF
	for each: Array in stands:
		var from: Vector3 = each[0] - centre
		low = minf(low, from.dot(up) - UNDER_FEET)
		top = maxf(top, (from + Vector3(0, float(each[1]) + OVER_HEAD, 0)).dot(up))
	high = maxf(high, (top - low) / (1.0 - UNDER_PANEL))
	var aim := centre + Vector3(0, 0.36 - high * OVER_PANEL, 0)
	var at_now := (aim - centre).dot(up)
	aim += up * (clampf(at_now, top - high * 0.5, low + high * (0.5 - UNDER_PANEL)) - at_now)
	return TalkCamera.view(aim, yaw, PITCH, high)

func _aspect() -> float:
	var room: Vector2 = world.get_viewport().get_visible_rect().size
	return room.x / maxf(room.y, 1.0)

func _to(state: Dictionary, seconds: float) -> void:
	_ahead = state.yaw
	if _lens == null:
		_lens = TalkCamera.new()
		_lens.name = "TalkCamera"
		# Made for the level's own view: from close by they fill the screen.
		_badges = Badges.put_away(world.actors.values())
		if world.has_method("set_ending_quiet"): world.set_ending_quiet(true)
		_lens.environment = _own.environment
		_lens.attributes = _own.attributes
		_lens.cull_mask = _own.cull_mask
		world.add_child(_lens)
		_lens.cut(TalkCamera.of_ortho(_own))
		_lens.current = true
	if reduced: _lens.cut(state)
	else: _lens.go(state, seconds)

## `id` speaks now. In a big moment the camera goes close to it; returns the side its words go: 1 right, -1 left, 0 when it
## has nobody to go close to.
func speak(id: String, moment: bool) -> float:
	_speaker = id
	_close_up = false
	if not moment:
		if _lens != null: _to(_wide if not _wide.is_empty() else TalkCamera.of_ortho(_own), CLOSE_IN)
		return 0.0
	var ids: Array = ["p0", "p1"] if id == "both" else [id]
	ids = ids.filter(func(each: String) -> bool: return _figures.has(each))
	if ids.is_empty() or _own == null: return 0.0
	var at := Vector3.ZERO
	var tall := 0.0
	for each: String in ids:
		at += _figures[each].global_position / ids.size()
		tall = maxf(tall, _tall(each))
	if ids.size() > 1 and _figures[ids[0]].global_position.distance_to(_figures[ids[1]].global_position) > 1.6: at = _figures[ids[0]].global_position
	var seen := _moment_view(ids, at, tall)
	_close_up = true
	_to(seen.view, CLOSE_IN)
	return seen.side

## The view close to a big moment's speaker, a quarter of the screen in from its own side, and the side its words go: where
## nobody else stands, so the others leave the picture past the speaker, or else from wherever nothing stands in front of it.
func _moment_view(speaking: Array, at: Vector3, tall: float) -> Dictionary:
	var room: Vector2 = world.get_viewport().get_visible_rect().size
	var level_yaw := float(TalkCamera.of_ortho(_own).yaw)
	var crowd := 0.0
	for id: String in _figures:
		if id in speaking or not is_instance_valid(_figures[id]): continue
		var there: Vector3 = _figures[id].global_position
		crowd += signf(_own.unproject_position(there).x - _own.unproject_position(at).x) * (2.0 if (there - at).dot(_own.global_basis.z) > 0.0 else 1.0)
	var first := -signf(crowd) if crowd != 0.0 else 1.0 if _own.unproject_position(at).x <= room.x * 0.5 else -1.0
	var high := tall * 1.32
	var best := {}
	var least := INF
	var tries: Array = []
	var seen := AABB(at - Vector3(tall, 0, tall) * 0.5, Vector3(tall, tall, tall))
	for turn: float in MOMENT_TURNS:
		for side: float in [first, -first]:
			var yaw := level_yaw + deg_to_rad(turn * side)
			var across := Vector3(cos(yaw), 0, -sin(yaw)) * high * _aspect() * 0.25 * side
			var view := TalkCamera.view(at + Vector3(0, tall * 0.5, 0) + across, rad_to_deg(yaw), MOMENT_PITCH, high)
			tries.append({"view": view, "side": side, "yaw": yaw})
			seen = seen.expand(TalkCamera.stands(view))
	var pieces := stock.near(seen)
	for each: Dictionary in tries:
		var hidden := _hidden(pieces, speaking, at, tall, each.yaw, TalkCamera.stands(each.view), least)
		if hidden >= least: continue
		least = hidden
		best = each
		if hidden == 0: break
	return best

## How much of a speaker at `at` something else covers, seen from `eye`: a few points of it, each covered or not. It stops
## counting at `enough`.
func _hidden(pieces: Array, speaking: Array, at: Vector3, tall: float, yaw: float, eye: Vector3, enough: float) -> float:
	var right := Vector3(cos(yaw), 0, -sin(yaw)) * tall
	var hidden := 0.0
	for point: Array in LOOKED_AT:
		var to := at + right * float(point[0]) + Vector3(0, tall * float(point[1]), 0)
		var covered := Stock.between(pieces, eye, to)
		for id: String in _figures:
			if id in speaking or covered or not is_instance_valid(_figures[id]): continue
			covered = AABB(_figures[id].global_position - Vector3(0.36, 0, 0.36), Vector3(0.72, _tall(id), 0.72)).intersects_segment(eye, to) != null
		if covered: hidden += 1.0
		if hidden >= enough: break
	return hidden

func _tall(id: String) -> float:
	return float(_figures[id].height()) if _figures[id].has_method("height") else PIP_TALL

func head(id: String) -> Variant:
	var figure: Variant = _figures.get("p0" if id == "both" else id)
	return figure.global_position + Vector3(0, _tall("p0" if id == "both" else id) * 1.06, 0) if is_instance_valid(figure) else null

## Everyone goes home and the camera with them, then `done`. `now`: the talk was skipped, so it is quick.
func close(now: bool, done: Callable) -> void:
	_done = done
	_speaker = ""
	_hurry = HURRY if now else 1.0
	for id: String in _homes: _walk(id, _homes[id], _hurry)
	for figure: Variant in _figures.values():
		if is_instance_valid(figure) and "attend" in figure: figure.attend = Vector3.INF
	_leaving = 0.0
	if _lens != null: _to(TalkCamera.of_ortho(_own), BACK / _hurry)

func _walk(id: String, to: Vector3, hurry: float) -> void:
	if reduced or not world.actor_targets.has(id):
		if world.actor_targets.has(id): _walks[id] = {"to": to, "speed": PIP_WALK * HURRY}
		elif _figures[id].has_method("walk_to"): _figures[id].walk_to(to, _figures[id].WALK * hurry)
		return
	_walks[id] = {"to": to, "speed": PIP_WALK * hurry}

## A pause: the camera and whoever walks stop where they are, on the way back too, and go on from there.
func hold(on: bool) -> void:
	set_process(not on)
	if is_instance_valid(_lens): _lens.set_process(not on)

func _process(delta: float) -> void:
	if not is_instance_valid(world): return
	for id: String in _walks.keys():
		var at: Vector3 = world.actor_targets[id]
		world.actor_targets[id] = at.move_toward(_walks[id].to, float(_walks[id].speed) * delta)
		if at.distance_to(_walks[id].to) < 0.001: _walks.erase(id)
	if _leaving < 0.0:
		_face()
		return
	_leaving += delta
	if not _walks.is_empty() or _leaving < (0.0 if reduced or _lens == null else BACK / _hurry): return
	_finish()

## Everyone looks at who speaks, and that one at whoever it speaks with, never away from the camera.
func _face() -> void:
	for id: String in _figures:
		var figure: Node3D = _figures[id]
		if not is_instance_valid(figure) or not figure.visible or _walks.has(id): continue
		var to := _looks_at(id)
		if to == Vector3.INF: continue
		var turn := TURN_CLOSE if _close_up and _speaker in [id, "both"] else TURN
		var away := to - figure.global_position
		var yaw := _ahead + clampf(wrapf(atan2(away.x, away.z) - _ahead, -PI, PI), -turn, turn)
		if "attend" in figure: figure.attend = figure.global_position + Vector3(sin(yaw), 0, cos(yaw)) * 2.0
		elif "facing_target" in figure: figure.facing_target = yaw

func _looks_at(id: String) -> Vector3:
	if _speaker != id and _figures.has(_speaker): return _figures[_speaker].global_position
	var nearest := Vector3.INF
	for other: String in _figures:
		if other == id or not is_instance_valid(_figures[other]): continue
		var at: Vector3 = _figures[other].global_position
		if nearest == Vector3.INF or at.distance_squared_to(_figures[id].global_position) < nearest.distance_squared_to(_figures[id].global_position): nearest = at
	return nearest

## The level's own camera is back in one step from where this one stands.
func _finish() -> void:
	_leaving = -1.0
	drop()
	var done := _done
	_done = Callable()
	if done.is_valid(): done.call()

## Lets go of everything at once (the screen is leaving, or the talk is over).
func drop() -> void:
	set_process(false)
	for id: String in _homes:
		if is_instance_valid(world) and world.actor_targets.has(id): world.actor_targets[id] = _homes[id]
	if is_instance_valid(_lens):
		Badges.bring_back(_badges)
		if is_instance_valid(world) and world.has_method("set_ending_quiet"): world.set_ending_quiet(false)
		_lens.current = false
		if is_instance_valid(_own) and _own.is_inside_tree(): _own.current = true
		_lens.queue_free()
	_lens = null
	_figures = {}
	_homes = {}
	_walks = {}
