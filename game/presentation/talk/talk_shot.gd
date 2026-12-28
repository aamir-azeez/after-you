extends Node
## The 3D side of a talk that holds the level: the camera glides from exactly where the level's own stands to the speakers and
## back (talk_camera.gd), the one who speaks turns to the others and they to it, and a talk that asks for it walks them
## together first and home again after. A pip that would hide someone, or be hidden, steps aside before the first line
## (talk_room.gd). Nobody is ever moved at once, and the level itself is not touched: the pips end where the turn has them. Speakers too far apart, or a talk with "view": "level", keep the level's camera.
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Stock = preload("res://presentation/talk/talk_stock.gd")
const Room = preload("res://presentation/talk/talk_room.gd")
const TOGETHER := 4.2
const GLIDE := 1.1
const CLOSE_IN := 0.8
const BACK := 0.9
const PIP_TALL := 1.0
## The farthest two can stand from each other and share a big moment (m).
const APART := 1.6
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
## How far round from the level's own camera a big moment may be seen from (degrees), the first that shows the speaker whole
## with nothing standing in front.
const MOMENT_TURNS := [16.0, 4.0, 32.0, 48.0, -10.0, 64.0, -24.0, -40.0]
## The speaker stands this share of the view's width in from its middle, a quarter unless another share gets somebody else
## wholly in or out.
const MOMENT_SHIFTS := [0.25, 0.15, 0.33]
## A big moment's view is this many times its speaker's height, aimed this far up it: the head stays clear of Skip and Pause.
## Further back when that is what gets somebody else wholly in or wholly out of the picture.
const MOMENT_HIGHS := [1.5, 1.9, 2.4]
const MOMENT_AIM := 0.62
## Across a big moment's screen, -1 to 1 toward its words: somebody else is wholly lit up to here, wholly in the dark from there.
const LIT_TO := 0.02
const DARK_FROM := 0.3
## A lamp within this (m) of somebody burns this share as bright while a talk is close, so no pip is bleached by it.
const LAMP_NEAR := 2.5
const LAMP_SOFT := 0.3
## What rises this far (m) over a speaker's feet and is nearer the camera stands in front of it.
const RISES := 0.25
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
## Every pip and character standing here, speaking or not.
var _all := {}
## Who is still stepping aside.
var _stepping: Array = []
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
## Seconds a talk that kept the level's camera stays after its last word, for a plank that has to fall.
var linger := 0.0
var _badges: Array[Node3D] = []
## Pip's slot -> the point it looks at instead of whoever speaks, while it does something (talk_acts.gd).
var looks := {}
## [lamp, its own energy] of those turned down.
var _lamps: Array = []

## `figures`: speaker id -> its node ("p0" and "p1" are the world's pips). `walks`: speaker id -> the spot it walks to.
## `floor_at`: (pip, spot) -> whether it can stand there; without it nobody steps aside. `live`: whose turn it is, who steps first.
func open(world_: Node3D, figures: Dictionary, close: bool, walks: Dictionary = {}, floor_at: Callable = Callable(), live: String = "p0") -> void:
	world = world_
	_figures = figures
	_own = world.get_viewport().get_camera_3d()
	if _own != null: _ahead = float(TalkCamera.of_ortho(_own).yaw)
	for id: String in walks:
		if not figures.has(id): continue
		_homes[id] = world.actor_targets.get(id, figures[id].global_position)
		_walk(id, walks[id], 1.0)
	_close = close and _own != null and _own.projection == Camera3D.PROJECTION_ORTHOGONAL
	var talkers: Variant = world.get("talkers")
	_all = {}
	for found: Dictionary in [talkers if talkers is Dictionary else {}, world.actors, figures]:
		for id: String in found:
			if is_instance_valid(found[id]) and found[id].visible: _all[id] = found[id]
	if _close:
		_wide = _view_of(figures.keys(), walks)
		_soften_lamps()
	if _own != null: _make_room(walks, floor_at, live)
	if not _wide.is_empty(): _to(_wide, GLIDE)

func _soften_lamps() -> void:
	for lamp: OmniLight3D in world.find_children("*", "OmniLight3D", true, false):
		if not _all.values().any(func(figure: Node3D) -> bool: return lamp.global_position.distance_to(figure.global_position) < LAMP_NEAR): continue
		_lamps.append([lamp, lamp.light_energy])
		lamp.light_energy *= LAMP_SOFT

## Where somebody will stand once it has walked.
func _spot(id: String) -> Vector3:
	return _walks[id].to if _walks.has(id) else _all[id].global_position

## Before the first line: nobody hides anybody. A pip steps aside; where it cannot, the camera goes round instead.
func _make_room(walks: Dictionary, floor_at: Callable, live: String) -> void:
	var view := _wide if not _wide.is_empty() else TalkCamera.of_ortho(_own)
	var stands := {}
	for id: String in _all: stands[id] = [_spot(id), _tall(id)]
	if floor_at.is_valid():
		var movable: Array = [live, "p1" if live == "p0" else "p0"].filter(func(id: String) -> bool: return _all.has(id) and world.actor_targets.has(id) and not walks.has(id))
		var moved := Room.steps(stands, movable, view.yaw, view.pitch, floor_at)
		for id: String in moved:
			if not _homes.has(id): _homes[id] = world.actor_targets[id]
			_stepping.append(id)
			_walk(id, moved[id], 1.0)
			stands[id] = [moved[id], stands[id][1]]
		if not moved.is_empty() and not _wide.is_empty():
			var there := walks.duplicate()
			there.merge(moved)
			_wide = _view_of(_figures.keys(), there)
	if _wide.is_empty(): return
	var yaw := Room.turned(stands, _wide.yaw, _wide.pitch)
	if yaw != _wide.yaw:
		var there := walks.duplicate()
		for id: String in _stepping: there[id] = _walks[id].to
		_wide = _view_of(_figures.keys(), there, rad_to_deg(yaw))

## Whether the line may start: everyone has stepped aside and the camera has arrived.
func there() -> bool:
	return _stepping.is_empty() and (_lens == null or _lens.arrived())

## The view that shows everyone who talks, {} when they stand too far apart for one.
func _view_of(ids: Array, walks: Dictionary, yaw: float = NAN) -> Dictionary:
	if ids.is_empty(): return {}
	var box := AABB()
	for index in ids.size():
		var at: Vector3 = walks.get(ids[index], _figures[ids[index]].global_position)
		box = AABB(at, Vector3.ZERO) if index == 0 else box.expand(at)
	var spread := Vector2(box.size.x, box.size.z).length()
	if spread > TOGETHER: return {}
	if is_nan(yaw): yaw = rad_to_deg(float(TalkCamera.of_ortho(_own).yaw))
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
		var left: Dictionary = world.get_meta(TalkCamera.FROM_META, {})
		world.remove_meta(TalkCamera.FROM_META)
		_lens.cut(left.view if Engine.get_process_frames() - int(left.get("frame", -9)) <= 1 else TalkCamera.of_ortho(_own))
		_lens.current = true
	if reduced: _lens.cut(state)
	else: _lens.go(state, seconds)

## `id` speaks now. In a big moment the camera goes close to it; returns the side its words go: 1 right, -1 left, 0 when it
## has nobody to go close to.
func speak(id: String, moment: bool) -> float:
	_speaker = id
	_close_up = false
	var ids: Array = ["p0", "p1"] if id == "both" else [id]
	ids = ids.filter(func(each: String) -> bool: return _figures.has(each))
	# Two too far apart to be close to both stay in the view of the talk, and the panel says it.
	if not moment or (ids.size() > 1 and _spot(ids[0]).distance_to(_spot(ids[1])) > APART):
		if _lens != null: _to(_wide if not _wide.is_empty() else TalkCamera.of_ortho(_own), CLOSE_IN)
		return 0.0
	if ids.is_empty() or _own == null: return 0.0
	var at := Vector3.ZERO
	var tall := 0.0
	for each: String in ids:
		at += _spot(each) / ids.size()
		tall = maxf(tall, _tall(each))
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
		var there: Vector3 = _spot(id)
		crowd += signf(_own.unproject_position(there).x - _own.unproject_position(at).x) * (2.0 if (there - at).dot(_own.global_basis.z) > 0.0 else 1.0)
	var first := -signf(crowd) if crowd != 0.0 else 1.0 if _own.unproject_position(at).x <= room.x * 0.5 else -1.0
	var best := {}
	var least := INF
	var tries: Array = []
	# Further back and off the quarter: only looked at when somebody is cut off in every usual view.
	var more: Array = []
	var seen := AABB(at - Vector3(tall, 0, tall) * 0.5, Vector3(tall, tall, tall))
	for far: float in MOMENT_HIGHS:
		var high := tall * far
		for turn: float in MOMENT_TURNS:
			for side: float in [first, -first]:
				var yaw := level_yaw + deg_to_rad(turn * side)
				for shift: float in MOMENT_SHIFTS:
					var across := Vector3(cos(yaw), 0, -sin(yaw)) * high * _aspect() * shift * side
					var view := TalkCamera.view(at + Vector3(0, tall * MOMENT_AIM, 0) + across, rad_to_deg(yaw), MOMENT_PITCH, high)
					(tries if far == MOMENT_HIGHS[0] and shift == MOMENT_SHIFTS[0] else more).append({"view": view, "side": side, "yaw": yaw, "far": far + (0.0 if shift == MOMENT_SHIFTS[0] else 0.01)})
					seen = seen.expand(TalkCamera.stands(view))
	var pieces := stock.near(seen)
	# The speaker whole comes first; then nobody cut off or half in the dark; then the least standing in front of it on its
	# side of the screen, and the closest view. The part that is cheap to tell goes first, so most views need no more.
	var spoiled := false
	for group: Array in [tries, more]:
		if group == more and not spoiled: break
		var ranked: Array = []
		for index in group.size():
			var each: Dictionary = group[index]
			ranked.append([_partly(speaking, at, tall, each.view, each.side) * 100.0 + float(each.far - MOMENT_HIGHS[0]), index])
		ranked.sort()
		for rank: Array in ranked:
			var each: Dictionary = group[rank[1]]
			var score: float = rank[0]
			if score >= least: break
			var covered := _hidden(pieces, speaking, at, tall, each.yaw, TalkCamera.stands(each.view), (least - score) / 10000.0)
			score += covered * 10000.0
			if score >= least: continue
			score += _in_front(pieces, each.view, each.side, at, _aspect())
			if score >= least: continue
			least = score
			best = each
			spoiled = covered > 0.0 or rank[0] >= 100.0
			if score == 0.0: break
	return best

## How many of the others a big moment's `view` would neither show whole and clear of the speaker, nor leave out.
func _partly(speaking: Array, at: Vector3, tall: float, view: Dictionary, side: float) -> int:
	var speaker := _on_screen(view, at, tall, _aspect()).grow(-0.04)
	var screen := Rect2(-1.0, -1.0, 2.0, 2.0)
	var found := 0
	for id: String in _all:
		if id in speaking or not is_instance_valid(_all[id]): continue
		var there := _on_screen(view, _spot(id), _tall(id), _aspect())
		if not there.intersects(screen): continue
		# Measured toward the words.
		var near := there.position.x if side > 0.0 else -there.end.x
		var far := there.end.x if side > 0.0 else -there.position.x
		if near >= DARK_FROM or (near >= -1.0 and far <= LIT_TO and not there.intersects(speaker)): continue
		found += 1
	return found

## Where a figure standing at `at` is on the screen of `view`, two units each way.
static func _on_screen(view: Dictionary, at: Vector3, tall: float, aspect: float) -> Rect2:
	var yaw := float(view.yaw)
	var pitch := float(view.pitch)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var up := back.cross(across)
	var eye := TalkCamera.stands(view)
	var half := tan(deg_to_rad(float(view.fov)) * 0.5)
	var found := Rect2()
	for corner: Array in [[-1.0, 0.0], [1.0, 0.0], [-1.0, 1.0], [1.0, 1.0]]:
		var point := at + across * (tall * Room.HALF * float(corner[0])) + Vector3(0, tall * float(corner[1]), 0)
		var depth := maxf((eye - point).dot(back), 0.1)
		var seen := Vector2((point - eye).dot(across) / (depth * half * aspect), (point - eye).dot(up) / (depth * half))
		found = Rect2(seen, Vector2.ZERO) if found == Rect2() else found.expand(seen)
	return found

## How much of a speaker at `at` something else covers, seen from `eye`: a few points of it, each covered or not. It stops
## counting at `enough`.
func _hidden(pieces: Array, speaking: Array, at: Vector3, tall: float, yaw: float, eye: Vector3, limit: float) -> float:
	var right := Vector3(cos(yaw), 0, -sin(yaw)) * tall
	var hidden := 0.0
	for point: Array in LOOKED_AT:
		var to := at + right * float(point[0]) + Vector3(0, tall * float(point[1]), 0)
		var covered := Stock.between(pieces, eye, to)
		for id: String in _all:
			if id in speaking or covered or not is_instance_valid(_all[id]): continue
			var half := Vector3(Room.HALF, 0, Room.HALF) * _tall(id)
			covered = AABB(_spot(id) - half, Vector3(half.x * 2.0, _tall(id), half.z * 2.0)).intersects_segment(eye, to) != null
		if covered: hidden += 1.0
		if hidden >= limit: break
	return hidden

## How much of the speaker's side of the screen is taken up by what stands in front of it (a post, a prop): the screen is two
## units each way, the words' side does not count, and neither does what stays down by the floor. `side` 1: words on the right.
static func _in_front(pieces: Array, view: Dictionary, side: float, at: Vector3, aspect: float) -> float:
	var yaw := float(view.yaw)
	var pitch := float(view.pitch)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var up := back.cross(across)
	var eye := TalkCamera.stands(view)
	var half := tan(deg_to_rad(float(view.fov)) * 0.5)
	var nearer := (eye - at).dot(back) - 0.35
	var region := Rect2(-1.0, -0.8, 1.1, 1.8) if side > 0.0 else Rect2(-0.1, -0.8, 1.1, 1.8)
	var taken := 0.0
	for piece: Array in pieces:
		var own: Transform3D = (piece[1] as Transform3D).affine_inverse()
		var box: AABB = piece[2]
		var screen := Rect2()
		var top := -INF
		var front := true
		for corner in 8:
			var point := own * box.get_endpoint(corner)
			var depth := (eye - point).dot(back)
			if depth <= 0.1 or depth > nearer:
				front = false
				break
			top = maxf(top, point.y)
			var seen := Vector2((point - eye).dot(across) / (depth * half * aspect), (point - eye).dot(up) / (depth * half))
			screen = Rect2(seen, Vector2.ZERO) if corner == 0 else screen.expand(seen)
		if front and top > at.y + RISES: taken += screen.intersection(region).get_area()
	return taken

func _tall(id: String) -> float:
	var figure: Node3D = _all.get(id, _figures.get(id))
	return float(figure.height()) if figure.has_method("height") else PIP_TALL

func head(id: String) -> Variant:
	var figure: Variant = _figures.get("p0" if id == "both" else id)
	return figure.global_position + Vector3(0, _tall("p0" if id == "both" else id) * 1.06, 0) if is_instance_valid(figure) else null

## Everyone goes home and the camera with them, then `done`. `now`: the talk was skipped, so it is quick.
func close(now: bool, done: Callable) -> void:
	_done = done
	_speaker = ""
	_hurry = HURRY if now else 1.0
	_stepping.clear()
	for id: String in _homes: _walk(id, _homes[id], _hurry)
	for figure: Variant in _figures.values():
		if is_instance_valid(figure) and "attend" in figure: figure.attend = Vector3.INF
	_leaving = 0.0
	if _lens != null: _to(TalkCamera.of_ortho(_own), BACK / _hurry)

## A small shake of the talk's camera, `gain` strong (kit/big_change.gd); false when the level's own is looking.
func kick(gain: float) -> bool:
	if not is_instance_valid(_lens): return false
	_lens.kick(gain)
	return true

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
		if at.distance_to(_walks[id].to) < 0.001:
			_walks.erase(id)
			_stepping.erase(id)
	if _leaving < 0.0:
		_face()
		return
	_leaving += delta
	if not _walks.is_empty() or _leaving < (linger if reduced or _lens == null else BACK / _hurry): return
	_finish()

## Everyone looks at who speaks, and that one at whoever it speaks with, never away from the camera.
func _face() -> void:
	for id: String in _figures:
		var figure: Node3D = _figures[id]
		if not is_instance_valid(figure) or not figure.visible or _walks.has(id): continue
		var to := _looks_at(id)
		if to == Vector3.INF: continue
		var seen := seen_from(id, figure.global_position, to)
		if "attend" in figure: figure.attend = seen
		elif "facing_target" in figure: figure.facing_target = atan2(seen.x - figure.global_position.x, seen.z - figure.global_position.z)

## Where `id` at `from` turns to for `to`: as far away, and never so far round that its face is lost to the camera.
func seen_from(id: String, from: Vector3, to: Vector3) -> Vector3:
	var turn := TURN_CLOSE if _close_up and _speaker in [id, "both"] else TURN
	var away := to - from
	var yaw := _ahead + clampf(wrapf(atan2(away.x, away.z) - _ahead, -PI, PI), -turn, turn)
	return from + Vector3(sin(yaw), 0, cos(yaw)) * Vector2(away.x, away.z).length()

func _looks_at(id: String) -> Vector3:
	if looks.has(id): return looks[id]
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
	for lamp: Array in _lamps:
		if is_instance_valid(lamp[0]): (lamp[0] as OmniLight3D).light_energy = lamp[1]
	_lamps = []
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
	_all = {}
	_stepping = []
	_homes = {}
	_walks = {}
