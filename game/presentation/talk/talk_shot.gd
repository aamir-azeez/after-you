extends Node
## The 3D side of a talk that holds the level: the camera glides from exactly where the level's own stands to the speakers and
## back (talk_camera.gd), the one who speaks turns to the others and they to it, and a talk that asks for it walks them
## together first and home again after. A pip that would hide someone, or be hidden, steps aside before the first line
## (talk_room.gd). Nobody is ever moved at once, and the level itself is not touched: the pips end where the turn has them. Of speakers too far apart for one close view, those
## round whoever's turn it is share it, and the camera goes to another as it speaks or does something. When nobody is round it, the
## level's own view moves along until everybody is in it. A talk with "view": "level" keeps the level's camera as it is.
const VoiceBox = preload("res://presentation/kit/voice_box.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Stock = preload("res://presentation/talk/talk_stock.gd")
const Room = preload("res://presentation/talk/talk_room.gd")
const View = preload("res://presentation/talk/talk_view.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const Moment = preload("res://presentation/talk/talk_moment.gd")
const TOGETHER := 4.2
## The level's own view backs off by this much at most to show everybody of a talk, and shows them this share of the screen in
## from its sides and its top, where Skip and Pause are. Rather than have somebody behind the sticker on the panel it backs off more.
const BACK_OFF := 1.35
const BACK_OFF_STICKER := 1.75
const IN_FROM := Vector2(0.06, 0.1)
## With room for it, that view also keeps them over the answers, which stand this far up its right side.
const UNDER_ANSWERS := 0.46
const GLIDE := 1.1
const CLOSE_IN := 0.8
const BACK := 0.9
## The way back from so far off that the level's own view had none of it.
const FAR_BACK := 1.5
## The last beat of a talk: its words are gone and the view stays on whoever spoke, this long (s) with a stage or the level
## over, or in the middle of play. It stays so much longer at most for an action that is not over, or for somebody who runs off.
const STAYS_OVER := 1.0
const STAYS := 0.4
const STAYS_FOR_ACT := 0.8
const STAYS_FOR_RUN := 1.6
const PIP_TALL := 1.0
## How tall (m) a view two pips share is, about.
const SHARED_TALL := 3.0
## The farthest somebody a big moment's line turns to can stand from its speaker and be in it (m). Two who say it together
## may be as far apart as one view holds (TOGETHER), when that close view has them both.
const APART := 1.6
const PIP_WALK := 1.7
const HURRY := 3.0
const PITCH := 14.0
## The talk panel covers the foot of the screen, so the view everyone shares looks this share of its height lower.
const OVER_PANEL := 0.12
## A look at a spot (glance()): this tall a view (m), aimed this far over it, held this long once there (s).
const GLANCE_TALL := 1.8
const GLANCE_AIM := 0.4
const GLANCE_HOLD := 1.4
## It covers this share; whoever talks, and a pip that only stands by, is above it, with room under its feet for its ring and over its head for a jump
## (feelings.gd), in metres.
const UNDER_PANEL := 0.26
## With the name plate on its top edge it covers this share.
const UNDER_NAME := 0.3
const UNDER_FEET := 0.15
## The panel's sticker has an empty edge this wide round the speaker drawn on it (px, as talk_panel.gd STICKER).
const STICKER_EDGE := 36.0
const OVER_HEAD := 0.45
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
## An arm stretched toward the camera looks this much longer.
const ARM_ROOM := 1.1
## Across a big moment's screen, -1 to 1 toward its words: somebody else is wholly lit up to here, wholly in the dark from there.
const LIT_TO := 0.02
const DARK_FROM := 0.3
## A lamp within this (m) of somebody burns this share as bright while a talk is close, so no pip is bleached by it.
const LAMP_NEAR := 2.5
const LAMP_SOFT := 0.3
## The seconds it takes to go down, and to come back after the talk: no light jumps as the view leaves for the level or a scene.
const LAMP_EASE := 0.8
## How bright a lamp that is down, or on its way, is by itself; on the lamp, for the next talk's sake.
const LAMP_META := &"talk_lamp"
## What rises this far (m) over a speaker's feet and is nearer the camera stands in front of it.
const RISES := 0.25
## Where a face is looked at to see whether it is whole: across its eyes, close enough together that no post fits between two
## of them, and under them. [sideways, up], in shares of how tall it is.
const FACE := [[0.0, 0.64], [0.1, 0.64], [-0.1, 0.64], [0.2, 0.64], [-0.2, 0.64], [0.29, 0.64], [-0.29, 0.64], [0.34, 0.64], [-0.34, 0.64], [0.0, 0.48], [0.14, 0.48], [-0.14, 0.48]]
## The speaker of a big moment is looked at lower down on its two sides as well.
const LOOKED_AT := FACE + [[0.27, 0.25], [-0.27, 0.25]]
## Those points are on whoever is looked at, this far (a share of how tall it is) to the camera's side of where it stands: a
## wall it leans on is behind it.
const ROUND_BODY := 0.38
## A view gone to for a change has nothing before a body either, from its feet up.
const BODY := [[0.0, 0.08], [0.0, 0.3], [0.27, 0.25], [-0.27, 0.25]]
## A pipe behind a face looks as if it came out of it. The face is so far up and so far round, in shares of how tall it is, and
## the pipes within this (m) count.
const FACE_AT := 0.62
const FACE_ROUND := 0.34
const RUN_FAR := 30.0
## A shared view is not held for ever: after this many lines or seconds on one view the next change of speaker moves the
## camera, once, and it rests at least so long after a move.
const LINES := 3
const HELD := 10.0
const REST := 8.0
## It goes nearer only with this many lines to come that everybody need not be seen for, so it is not back at once.
const CALM := 3
## A nearer view is this much of the shared one, the first in which everybody stays whole, turned at most so far (degrees)
## to the speaker's face, or less when a face would be hidden, and moved along to it at most this share of its height. About as
## wide as the shared one (a crowd that fills it) it is worth going to only when it turns by half a SWING or moves along by WORTH.
const NEARER := [0.8, 0.85, 0.9, 0.95, 1.0, 1.06]
const NEAR_ENOUGH := 0.9
const SWING := 15.0
const SWINGS := [1.0, 0.5, 0.0]
const SLIDE := 0.25
const WORTH := 0.1
## To make room for a window everybody gets this much smaller, the first that is enough.
const FARTHER := [1.0, 1.15, 1.3, 1.5, 1.75, 2.0]
## With a thing the talk is about in that view too, a big one goes farther off, and lower where that leaves more of it.
const WITH_THING := [1.0, 1.15, 1.3, 1.5, 1.75, 2.0, 2.3, 2.6, 3.0, 3.4, 3.8]
const WITH_THING_LOWER := [PITCH, 7.0]
## Nor does it push whoever speaks nearer to the screen's side than it was, past this share of the way there from the middle.
const ASIDE := 0.25
## A view that takes in what a line points at, about this tall, may turn so far for it, and back off.
const SPOT_TALL := 1.2
const ROUND := [0.0, 10.0, 20.0, 30.0, 45.0]
const BACKED := [1.0, 1.15, 1.35]
const TAKES_IN := [1.0, 1.1, 1.25, 1.4, 1.6, 1.85]
## A pip or a character turns its face at most this far from the camera's side.
const TURN := deg_to_rad(62.0)
const TURN_CLOSE := deg_to_rad(26.0)
## An action aimed at somebody or something (services/talk_actions.gd aims()) points right at it, and the view comes round
## instead: until the target is no farther round than this and AIM_OFF from the camera's side. Past AIMED whoever does it keeps
## its face so much nearer to the camera, and it never turns farther than MOST_AIMED, where the face is seen from its side.
const AIMED := deg_to_rad(75.0)
const AIM_OFF := deg_to_rad(12.0)
const MOST_AIMED := deg_to_rad(90.0)
## A big moment that leaves the target out of its picture has no point to make with it: whoever aims only leans that way, this far
## round from the camera at most, with both eyes in sight.
const LEANS := deg_to_rad(40.0)
## How far round a view goes for that (degrees), and how much nearer the target it has to get to be worth it.
const AIM_ROUND := ROUND + [60.0, 70.0, 80.0, 90.0, 105.0]
const AIM_MOMENT_TURNS := MOMENT_TURNS + [80.0, 95.0, 110.0]
const AIM_WORTH := deg_to_rad(15.0)
## How many times as tall as a film's standing view the views are that go out from it (_out_to()).
const OUT_TO := [1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0]
## The room (m) such a view leaves to each side of whom it takes in.
const OUT_MARGIN := 1.5
## An action that asks for it (talk_actions.gd "behind"), aimed at somebody farther off than this (m), is seen from behind whoever does it (_from_behind()): with this
## lens, the doer this share of the screen's height, or no wider than that share of its width, its feet there (-1 to 1 across
## and up) and they so far across and up, from as high as puts them there: the first with nothing in the way.
const FAR := 8.0
const BEHIND_LENS := 22.0
const BEHIND_HIGH := 0.46
const BEHIND_WIDE := 0.34
const BEHIND_AT := Vector2(-0.4, -0.38)
const BEHIND_THEM := [0.15, 0.32, 0.0, 0.5]
const BEHIND_THEIR_UP := [0.4, 0.25, 0.55, 0.1]
## Where something stands in the way that close, it goes this many times as far back.
const BEHIND_BACK := [1.0, 1.35, 1.8]
## Two it is aimed at stand at least this far (m) apart across the way to them, one stepping aside for it.
const PART := 1.0
## What a radian of turn weighs against the other things that choose a big moment's view (_moment_view()).
const AIM_TURN_COST := 300.0

## The camera is somewhere else at once, with no way there.
signal jumped

var world: Node3D
var reduced := false
## The level's own (talk_stock.gd), which knows what stands about; one made here knows of nothing.
var stock := Stock.new()
## (pip, spot) -> whether nothing stands on that spot (level_talk.gd open_in()).
var vacant := Callable()
## The pips here who say nothing and stand too far off to share the view: they turn round like those who talk.
var listeners: Array = []
## How much of the screen's top the bar of a scene the talk is had in covers (a share).
var under_bar := 0.0
var _lens: Camera3D
## The camera of a view a film left standing, while the talk's own has gone out from it for an action aimed at a pip it
## does not show (_out_to()); _returning as it is on its way back to hand over again.
var _left: Camera3D
var _returning := false
## The view from behind whoever aims at somebody far off, while the talk is on it, who that is, and the view it came from.
var _behind_view := {}
var _doer := ""
var _behind_from := {}
var _own: Camera3D
var _figures := {}
## Every pip and character standing here, speaking or not.
var _all := {}
## Who is still stepping aside.
var _stepping: Array = []
var _homes := {}
var _walks := {}
var _speaker := ""
## Whom the speaker talks to ("" for whoever stands nearest), and what everybody looks at instead of the speaker.
var _to_whom := ""
var _aside := Vector3.INF
## The view the camera has or is on its way to, how long it has had it, and for how many lines.
var _view := {}
var _held := 0.0
var _lines := 0
## That view is neither the shared one nor one of a big moment or of somebody elsewhere: the camera went there for a change.
var _strayed := false
## The words do not wait for the move that is on.
var _soft := false
## The world's labels are away.
var _hushed := false
## [a room, what stands in it], as last looked up while a talk opens and nothing in the level moves; [] else.
var _looked := []
var _opening := false
var _wide := {}
## Where those who share it stood as it was taken.
var _stood := {}
## The shared view moved over for a window, {} without one (clear_side()).
var _beside := {}
## Who shares that view, and the views of those who speak from elsewhere, by id.
var _round: Array = []
var _elsewhere := {}
## The view has everybody a line with no words asks for (take_in()).
var _taken_in := false
var _close := false
## A big moment is on: its speaker shows its face.
var _close_up := false
## Seconds left of a look at a spot, 0 when not looking, and the view it goes back to: [view, whether that one is _strayed].
var _glance_left := 0.0
var _glanced_from: Array = []
## Where the camera looks from, once it is there.
var _ahead := 0.0
## How far down the level's camera looks, for a glance.
var _down := deg_to_rad(PITCH)
var _leaving := -1.0
## The last beat is on (stay()): how long it lasts, how long it has, and what comes after it. 0 for none.
var _stays := 0.0
var _stayed := 0.0
var _after_stay: Callable
## Seconds the way back takes.
var _way_back := BACK
var _done: Callable
var _hurry := 1.0
## Seconds a talk that kept the level's camera stays after its last word, for a plank that has to fall.
var linger := 0.0
var _badges: Array[Node3D] = []
## Pip's slot -> the point it looks at instead of whoever speaks, while it does something (talk_acts.gd).
var looks := {}
## Those of `looks` who turn to theirs however far round it is, their back to the camera if need be (an action's "round"), only
## while they do it.
var turned_round := {}
## What the aimed actions of the line are at, set before speak() or take_in() (aim_at()): [{"id": who does it, "ids": whom it is
## at, [] for a spot, "each": where each of them is}].
var aiming: Array = []
## [lamp, its own energy] of those turned down.
var _lamps: Array = []

## `figures`: speaker id -> its node ("p0" and "p1" are the world's pips). `walks`: speaker id -> the spot it walks to.
## `floor_at`: (pip, spot) -> whether it can stand there; without it nobody steps aside. `live`: whose turn it is, who steps first.
func open(world_: Node3D, figures: Dictionary, close: bool, walks: Dictionary = {}, floor_at: Callable = Callable(), live: String = "p0") -> void:
	world = world_
	_figures = figures
	_own = world.get_viewport().get_camera_3d()
	if _own != null:
		var level := TalkCamera.of_ortho(_own)
		_ahead = float(level.yaw)
		_down = float(level.pitch)
	for id: String in walks:
		# A pip parted from the other goes there whether it talks or not.
		var walker: Variant = figures.get(id, world.actors.get(id))
		if walker == null: continue
		_homes[id] = world.actor_targets.get(id, walker.global_position)
		_walk(id, walks[id], 1.0)
	_close = close and _own != null and _own.projection == Camera3D.PROJECTION_ORTHOGONAL
	_hush(true)
	var talkers: Variant = world.get("talkers")
	_all = {}
	for found: Dictionary in [talkers if talkers is Dictionary else {}, world.actors, figures]:
		for id: String in found:
			if is_instance_valid(found[id]) and found[id].visible: _all[id] = found[id]
	_round = figures.keys()
	if _close:
		_round = _company(live, walks)
		_wide = _view_of(_round, walks)
		_soften_lamps()
	_opening = true
	if _own != null: _make_room(walks, floor_at, live)
	if _close: _see_the_rest(walks)
	_stood = _places()
	_opening = false
	_looked = []
	if not _wide.is_empty(): _to(_wide, GLIDE)

## Every label of the level is away while anybody talks, however the talk is seen.
func _hush(on: bool) -> void:
	if on == _hushed: return
	_hushed = on
	if is_instance_valid(world) and world.has_method("set_ending_quiet"): world.set_ending_quiet(on, true)

func _soften_lamps() -> void:
	for lamp: OmniLight3D in world.find_children("*", "OmniLight3D", true, false):
		if not _all.values().any(func(figure: Node3D) -> bool: return lamp.global_position.distance_to(figure.global_position) < LAMP_NEAR): continue
		var own: float = lamp.get_meta(LAMP_META, lamp.light_energy)
		lamp.set_meta(LAMP_META, own)
		_lamps.append(lamp)
		_ease_lamp(lamp, own * LAMP_SOFT)

func _ease_lamp(lamp: OmniLight3D, to: float) -> Tween:
	if lamp.has_meta(LAMP_META + "_ease"): (lamp.get_meta(LAMP_META + "_ease") as Tween).kill()
	var ease := lamp.create_tween()
	lamp.set_meta(LAMP_META + "_ease", ease)
	ease.tween_property(lamp, "light_energy", to, 0.0 if reduced else LAMP_EASE).set_trans(Tween.TRANS_SINE)
	return ease

## Everybody who talks when one close view holds them, else those of them it holds round `live`, else nobody.
func _company(live: String, walks: Dictionary) -> Array:
	var ids: Array = _figures.keys()
	if not _view_of(ids, walks).is_empty() or not _figures.has(live): return ids
	var from := _spot(live)
	ids.sort_custom(func(a: String, b: String) -> bool: return from.distance_squared_to(_spot(a)) < from.distance_squared_to(_spot(b)))
	var found: Array = []
	for id: String in ids:
		if _view_of(found + [id], walks).is_empty(): break
		found.append(id)
	return found if found.size() > 1 else []

## Those the close view leaves out get one of their own; with no close view, the level's own takes in everybody, or goes to each.
func _see_the_rest(walks: Dictionary) -> void:
	_elsewhere = {}
	if _round.size() == _figures.size(): return
	if _round.is_empty():
		_wide = _with_bystanders(_level_view(_figures.keys()))
		if _wide.is_empty():
			for id: String in _figures: _elsewhere[id] = _level_view([id])
		elif _wide == TalkCamera.of_ortho(_own): _wide = {}
		return
	for id: String in _figures:
		if id in _round: continue
		_elsewhere[id] = _turned([id], walks, _view_of([id], walks), func(_view: Dictionary) -> Array: return [id])

## `view`, or one that also holds the pips it would show cut off or behind the panel though they say nothing, when they fit.
func _with_bystanders(view: Dictionary) -> Dictionary:
	if view.is_empty(): return view
	var by: Array = world.actors.keys().filter(func(id: String) -> bool:
		return _all.has(id) and not _figures.has(id) and _on_screen(view, _spot(id), _tall(id), _aspect(), _half(id)).intersects(Rect2(-1.0, -1.0, 2.0, 2.0)))
	var held := {} if by.is_empty() else _level_view(_figures.keys() + by)
	return view if held.is_empty() else held

## The level's own view moved along, and backed off if it must, until `ids` stand in it clear of the panel; itself when they
## do, {} when no view near enough holds them.
func _level_view(ids: Array) -> Dictionary:
	var view := TalkCamera.of_ortho(_own)
	var up := Vector3(-sin(view.yaw) * sin(view.pitch), cos(view.pitch), -cos(view.yaw) * sin(view.pitch))
	var across := Vector3(cos(view.yaw), 0, -sin(view.yaw))
	var box := Rect2()
	for index in ids.size():
		var tall := _tall(ids[index])
		var feet: Vector3 = _spot(ids[index]) - view.aim
		var stands := Rect2(feet.dot(across) - tall * 0.5, feet.dot(up) - UNDER_FEET, tall, tall * cos(view.pitch) + UNDER_FEET + OVER_HEAD)
		box = stands if index == 0 else box.merge(stands)
	var under := 0.0
	var shown := Vector2.ZERO
	var high := INF
	var left := 0.0
	# Low in the picture only where the speaker's face on the panel covers nobody, or else where the panel alone doesn't.
	for clear: Array in [[IN_FROM.x, UNDER_ANSWERS, BACK_OFF], [_past_sticker(), UNDER_NAME, BACK_OFF_STICKER], [IN_FROM.x, UNDER_NAME, BACK_OFF], [_past_sticker(), UNDER_PANEL, BACK_OFF_STICKER], [IN_FROM.x, UNDER_PANEL, BACK_OFF]]:
		left = clear[0]
		under = clear[1]
		shown = Vector2(_aspect() * (1.0 - left - IN_FROM.x), 1.0 - under - IN_FROM.y)
		high = maxf(view.tall, maxf(box.size.x / shown.x, box.size.y / shown.y))
		if high <= view.tall * float(clear[2]): break
		high = INF
	if high == INF: return {}
	var room := Rect2(_aspect() * (left - 0.5), under - 0.5, shown.x, shown.y)
	room = Rect2(room.position * high, room.size * high)
	view.aim += across * _into(box.position.x, box.end.x, room.position.x, room.end.x) + up * _into(box.position.y, box.end.y, room.position.y, room.end.y)
	view.tall = high
	return view

## How far a view moves along one way so that `from` to `to` is within `low` to `high` of it.
static func _into(from: float, to: float, low: float, high: float) -> float:
	return minf(from - low, 0.0) if from < low else maxf(to - high, 0.0)

## Where somebody will stand once it has walked.
func _spot(id: String) -> Vector3:
	return _walks[id].to if _walks.has(id) else _all[id].global_position

## Before the first line: nobody hides anybody, and nothing of the level is before a face. A pip steps aside for another; the
## camera goes round for what is left; and a pip still behind something then steps out from behind it.
func _make_room(walks: Dictionary, floor_at: Callable, live: String) -> void:
	var movable: Array = [live, "p1" if live == "p0" else "p0"].filter(func(id: String) -> bool: return floor_at.is_valid() and _all.has(id) and world.actor_targets.has(id) and not walks.has(id))
	_step_aside(movable, floor_at, [])
	if not _wide.is_empty():
		var runs := _runs()
		_wide = _turned(_round, _there(), _wide, _seen_in, func(view: Dictionary) -> int: return _crossed(view, runs))
	var still := movable.filter(func(id: String) -> bool: return not id in _stepping)
	if not still.is_empty(): _step_aside(still, floor_at, covered(_first_view()))
	if movable.size() == 2 and covered(_first_view()).any(func(id: String) -> bool: return id in movable): _step_together(movable, floor_at)

## `view` of `ids`, or as far round from it as it takes for nobody in it to be hidden (Room.turned()). `seen`: (view) -> whose
## faces count, `more`: (view) -> what else speaks against it. What stands about is looked up once for all the turned ones.
func _turned(ids: Array, walks: Dictionary, view: Dictionary, seen: Callable, more: Callable = Callable()) -> Dictionary:
	var views := {float(view.yaw): view}
	var yaw := Room.turned(_stands(), view.yaw, view.pitch, func(to: float) -> int:
		if not views.has(to):
			var room := AABB(TalkCamera.stands(view), Vector3.ZERO)
			for turn: float in Room.TURNS:
				var round_ := _view_of(ids, walks, rad_to_deg(float(view.yaw) + deg_to_rad(turn)))
				views[float(view.yaw) + deg_to_rad(turn)] = round_
				var faces: Array = seen.call(round_)
				if not faces.is_empty(): room = room.merge(_between([round_], faces, 0.5))
			_looked = [room, stock.near(room)]
		var from: Dictionary = views[to]
		return covered(from, seen.call(from)).size() + (int(more.call(from)) if more.is_valid() else 0), ids)
	return views[yaw]

## `out`: who steps because something of the level is before its face.
func _step_aside(movable: Array, floor_at: Callable, out: Array) -> void:
	var view := _first_view()
	var seen := _seen_in(view)
	var pieces: Array = []
	var moved := Room.steps(_stands(), movable, view.yaw, view.pitch, floor_at, func(id: String, to: Vector3) -> bool:
		if not id in seen: return true
		if pieces.is_empty(): pieces.append(_pieces_before([view], seen, Room.STEPS[-1]))
		return not _before(view, pieces[0], to, _tall(id), FACE), out, vacant)
	for id: String in moved:
		if not _homes.has(id): _homes[id] = world.actor_targets[id]
		_stepping.append(id)
		_walk(id, moved[id], 1.0)
	if moved.is_empty() or _wide.is_empty(): return
	var after := _view_of(_round, _there(), rad_to_deg(_wide.yaw))
	if not after.is_empty(): _wide = after

## Both pips from where they stand to a pair of spots, for a face the view still loses with one after the other: every step moves
## the view along.
func _step_together(movable: Array, floor_at: Callable) -> void:
	var stands := _stands()
	for id: String in movable: stands[id][0] = _all[id].global_position
	var first := _first_view()
	var pieces := _pieces_before([first], movable, Room.STEPS[-1] * 2.0)
	var open := func(id: String, to: Vector3) -> bool: return not _before(first, pieces, to, _tall(id), FACE)
	var seen := func(to: Dictionary) -> bool:
		var view := first if _wide.is_empty() else _view_of(_round, _there().merged(to, true), rad_to_deg(first.yaw))
		return not view.is_empty() and movable.all(func(id: String) -> bool: return not _before(view, pieces, to[id], _tall(id), FACE))
	var moved := {}
	# A face that is seen counts for more than a leaf in somebody's side.
	for free: Callable in [vacant, Callable()]:
		if moved.is_empty(): moved = Room.together(stands, movable, first.yaw, first.pitch, floor_at, open, free, seen)
	if moved.is_empty(): return
	for id: String in moved:
		if not _homes.has(id): _homes[id] = world.actor_targets[id]
		if not id in _stepping: _stepping.append(id)
		_walk(id, moved[id], 1.0)
	if not _wide.is_empty(): _wide = _view_of(_round, _there(), rad_to_deg(first.yaw))

## The view a talk starts with: the shared one, or the level's own.
func _first_view() -> Dictionary:
	return _wide if not _wide.is_empty() else TalkCamera.of_ortho(_own)

## One who hides is in nobody's way: the camera does not go round for it, nor does anybody step aside.
func _hides(id: String) -> bool:
	return _all[id].has_method("hiding") and _all[id].hiding()

## Everybody's place, once it has walked, and how tall it is.
func _stands() -> Dictionary:
	var stands := {}
	for id: String in _all:
		if not _hides(id): stands[id] = [_spot(id), _tall(id)]
	return stands

## Where those who walk are going.
func _there() -> Dictionary:
	var there := {}
	for id: String in _walks: there[id] = _walks[id].to
	return there

## Those of `ids`, or of everyone seen in it, whose face something of the level stands in front of in `view`, or in the one now.
func covered(view: Dictionary = _wide, ids: Array = _seen_in(view)) -> Array:
	return [] if view.is_empty() or ids.is_empty() else _faces_covered(view, ids, _pieces_before([view], ids))

## Everybody who shares `view`, and whoever only stands by whole in it; not who hides there (content/story/seats.gd "hides").
func _seen_in(view: Dictionary) -> Array:
	if view.is_empty(): return []
	return _all.keys().filter(func(id: String) -> bool:
		return is_instance_valid(_all[id]) and not _hides(id) and (id in _round or not _holding(view, view.aim, [[_spot(id), _tall(id), _half(id)]], true).is_empty()))

## What may stand between `ids` and any of `views`, wherever they step within `aside` (m).
func _pieces_before(views: Array, ids: Array, aside := 0.5) -> Array:
	var between := _between(views, ids, aside)
	if not _looked.is_empty() and (_looked[0] as AABB).encloses(between): return Stock.within(_looked[1], between)
	var found := stock.near(between)
	if _opening: _looked = [between, found]
	return found

func _between(views: Array, ids: Array, aside: float) -> AABB:
	var between := AABB(_spot(ids[0]), Vector3.ZERO)
	for view: Dictionary in views: between = between.expand(TalkCamera.stands(view))
	for id: String in ids: between = between.expand(_spot(id)).expand(_spot(id) + Vector3(0, _tall(id), 0))
	return between.grow(aside)

## The pipes there are near those who share the view.
func _runs() -> PackedVector3Array:
	return stock.runs(_spot(_round[0]), RUN_FAR) if not _round.is_empty() else PackedVector3Array()

## How many faces of those who share it have a pipe of `runs` behind them in `view`.
func _crossed(view: Dictionary, runs: PackedVector3Array) -> int:
	if runs.is_empty(): return 0
	var eye := TalkCamera.stands(view)
	var count := 0
	for id: String in _round:
		var tall := _tall(id)
		var face := _spot(id) + Vector3(0, tall * FACE_AT, 0) - eye
		var far := face.length()
		for point: Vector3 in runs:
			var to := point - eye
			var along := to.dot(face) / far
			if along > 0.1 and (to * (far / along) - face).length_squared() < tall * tall * FACE_ROUND * FACE_ROUND:
				count += 1
				break
	return count

func _faces_covered(view: Dictionary, ids: Array, pieces: Array) -> Array:
	return _behind(view, ids, pieces, FACE)

## Those of `ids` with something of `pieces` before one of `points` of them in `view`.
func _behind(view: Dictionary, ids: Array, pieces: Array, points: Array) -> Array:
	return ids.filter(func(id: String) -> bool: return _before(view, pieces, _spot(id), _tall(id), points))

## Whether one of `pieces` is before one of `points` of somebody `tall` at `at` in `view`.
static func _before(view: Dictionary, pieces: Array, at: Vector3, tall: float, points: Array) -> bool:
	var eye := TalkCamera.stands(view)
	return points.any(func(point: Array) -> bool: return Stock.between(pieces, eye, _on(at, tall, view.yaw, point)))

## Whether anything of `stock` is before the face of a pip at `spot` in a close view of `aim`, seen from `yaw`.
static func hidden_at(stock: Stock, aim: Vector3, spot: Vector3, yaw: float) -> bool:
	var view := TalkCamera.view(aim, rad_to_deg(yaw), PITCH, SHARED_TALL)
	var between := AABB(TalkCamera.stands(view), Vector3.ZERO).expand(spot).expand(spot + Vector3(0, PIP_TALL, 0)).grow(0.5)
	return _before(view, stock.near(between), spot, PIP_TALL, FACE)

## Where `point` ([sideways, up]) of somebody `tall` who stands at `at` is, on the side of it seen from `yaw`.
static func _on(at: Vector3, tall: float, yaw: float, point: Array) -> Vector3:
	var side := float(point[0])
	return at + (Vector3(cos(yaw), 0, -sin(yaw)) * side + Vector3(sin(yaw), 0, cos(yaw)) * sqrt(maxf(ROUND_BODY * ROUND_BODY - side * side, 0.0)) + Vector3(0, float(point[1]), 0)) * tall

## Whether the line may start: everyone has stepped aside and the camera has arrived, unless it only went for a change.
func there() -> bool:
	return _stepping.is_empty() and (_lens == null or _soft or _lens.arrived())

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
	var stands: Array = ids.map(func(id: String) -> Array: return [walks.get(id, _figures[id].global_position), _tall(id), _half(id)])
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
	high = maxf(high, (top - low) / (1.0 - UNDER_PANEL - under_bar))
	var aim := centre + Vector3(0, 0.36 - high * OVER_PANEL, 0)
	var at_now := (aim - centre).dot(up)
	aim += up * (clampf(at_now, top - high * (0.5 - under_bar), low + high * (0.5 - UNDER_PANEL)) - at_now)
	return _beside_sticker(TalkCamera.view(aim, yaw, PITCH, high), stands)

## `view` moved along until none of `stands` ([where, how tall]) is behind the sticker, when that puts nobody out at the other side.
func _beside_sticker(view: Dictionary, stands: Array) -> Dictionary:
	var sticker := _sticker()
	var over := 0.0
	var free := 1.0 - 2.0 * IN_FROM.x
	for each: Array in stands:
		var seen := _on_screen(view, each[0], each[1], _aspect(), _wide_of(each))
		if seen.intersects(sticker): over = maxf(over, sticker.end.x - seen.position.x)
		free = minf(free, 1.0 - 2.0 * IN_FROM.x - seen.end.x)
	if over <= 0.0 or over > free: return view
	return view.merged({"aim": view.aim - Vector3(cos(view.yaw), 0, -sin(view.yaw)) * over * float(view.tall) * 0.5 * _aspect()}, true)

## Where the speaker drawn on the panel's sticker is on the screen, down to its foot, two units each way (talk_view.gd _fit()).
func _sticker() -> Rect2:
	var wide := _aspect() * 720.0
	var grown := minf(wide / View.BOX.x, 1.0)
	var left := (View.Panel_.STICKER_LEFT + STICKER_EDGE - View.BOX.x * 0.5) * grown * 2.0 / wide
	var top := (View.Panel_.BOTTOM + 14.0 + View.Panel_.STICKER - STICKER_EDGE) * grown / 360.0
	return Rect2(left, -1.0, (View.Panel_.STICKER - 2.0 * STICKER_EDGE) * grown * 2.0 / wide, top)

## Where the panel's sticker ends, as a part of the screen's width (talk_view.gd _fit()).
func _past_sticker() -> float:
	var grown := minf(_aspect() * 720.0 / View.BOX.x, 1.0)
	return 0.5 + (View.Panel_.STICKER_LEFT + View.Panel_.STICKER - View.BOX.x * 0.5) * grown / (_aspect() * 720.0)

func _aspect() -> float:
	var room: Vector2 = world.get_viewport().get_visible_rect().size
	return room.x / maxf(room.y, 1.0)

## `glides`: it shows the way there however far that is.
func _to(state: Dictionary, seconds: float, glides := false) -> void:
	_ahead = state.yaw
	_soft = false
	_strayed = false
	_glance_left = 0.0
	if state != _view:
		_view = state
		_held = 0.0
		_lines = 0
	if _lens == null:
		_lens = TalkCamera.new()
		_lens.name = "TalkCamera"
		# Made for the level's own view: from close by they fill the screen.
		_badges = Badges.put_away(world.actors.values())
		_lens.environment = _own.environment
		_lens.attributes = _own.attributes
		_lens.cull_mask = _own.cull_mask
		world.add_child(_lens)
		var left: Dictionary = world.get_meta(TalkCamera.FROM_META, {})
		world.remove_meta(TalkCamera.FROM_META)
		_lens.cut(left.view if Engine.get_process_frames() - int(left.get("frame", -9)) <= 1 else TalkCamera.of_ortho(_own))
		_lens.current = true
	if reduced or not glides and _lens.far_from(state, _aspect()):
		_lens.cut(state)
		jumped.emit()
	else: _lens.go(state, seconds)

## `id` speaks now, to `to` ("" for whoever stands nearest), of what stands at `aside`, which everybody looks at. `calm`: for
## how many lines, this one first, nobody needs to see everybody. In a big moment the camera goes close to the speaker;
## returns the side its words go: 1 right, -1 left, 0 when it has nobody to go close to. `with`: others that close view
## takes in as well, when they stand near enough.
func speak(id: String, moment: bool, to: String = "", aside: Vector3 = Vector3.INF, calm: int = 0, silent := false, with: Array = []) -> float:
	var other := id != _speaker
	_taken_in = false
	_speaker = id
	_to_whom = to
	_aside = aside
	_close_up = false
	_look_back()
	var ids := _here(id)
	if _from_behind(ids):
		_lines += 1
		return 0.0
	var spread := _spot(ids[0]).distance_to(_spot(ids[1])) if ids.size() > 1 else 0.0
	# Two too far apart to be close to both stay in the view of the talk, and the panel says it.
	if not moment or spread > TOGETHER:
		if _out_to(ids): pass
		elif not ids.is_empty() and _elsewhere.has(ids[0]): _to(_over_there(ids[0]), CLOSE_IN)
		elif _lens != null: _look_round(other and not silent and not ids.is_empty(), calm)
		_lines += 1
		return 0.0
	if ids.is_empty() or _own == null: return 0.0
	for each: String in with:
		if _figures.has(each) and each not in ids and _spot(ids[0]).distance_to(_spot(each)) <= APART: ids.append(each)
	var seen := {}
	var targets := _targets(ids)
	if not targets.is_empty():
		seen = _close_view(ids + targets)
		if not (ids + targets).all(func(each: String) -> bool: return _lit(seen.view, each, seen.side)): seen = {}
	if seen.is_empty(): seen = _close_view(ids)
	# Farther apart than that, a view that cuts one off or hides it behind the other is no close view of both.
	if spread > APART and not _has_both(seen.view, ids.slice(0, 2), seen.side): return speak(id, false, to, aside, calm, silent)
	_close_up = true
	_to(seen.view, CLOSE_IN)
	return seen.side

## The view close to all of `ids`, as _moment_view() has it.
func _close_view(ids: Array) -> Dictionary:
	var at := Vector3.ZERO
	var tall := 0.0
	var half_wide := 0.0
	for each: String in ids:
		at += _spot(each) / ids.size()
		tall = maxf(tall, _tall(each))
	# As wide as all of them together, from their middle.
	for each: String in ids:
		half_wide = maxf(half_wide, _half(each) + Vector2(_spot(each).x - at.x, _spot(each).z - at.z).length())
	return _moment_view(ids, at, tall, half_wide)

## Whom those of `ids` aim at who stand near enough for one view, not in `ids` themselves.
func _targets(ids: Array) -> Array:
	var found: Array = []
	for aim: Dictionary in aiming:
		for each: String in aim.ids:
			if aim.id in ids and each not in ids and each not in found and _all.has(each) and _spot(aim.id).distance_to(_spot(each)) <= TOGETHER: found.append(each)
	return found

## How much farther round than AIMED (radians) the actions of `ids` are aimed in `view`, all of them together: 0 when each can point
## right at its target with its face seen.
func _misses(view: Dictionary, ids: Array) -> float:
	var over := 0.0
	for aim: Dictionary in aiming:
		if not aim.id in ids: continue
		var eye := _yaw_to(_spot(aim.id), TalkCamera.stands(view))
		over += aim.each.map(func(at: Vector3) -> float: return maxf(absf(wrapf(_yaw_to(_spot(aim.id), at) - eye, -PI, PI)) - AIMED - AIM_OFF, 0.0)).max()
	return over

static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)

## The camera of the view a film left standing, which the talk is told over; null when there is none.
func _standing() -> Camera3D:
	if not is_instance_valid(world) or not world.is_inside_tree(): return null
	var film: Camera3D = _left if is_instance_valid(_left) else world.get_viewport().get_camera_3d()
	if not is_instance_valid(film) or film == _lens or film == _own or film.projection != Camera3D.PROJECTION_ORTHOGONAL: return null
	return film

## The talk's camera goes out from `film` to `view`, and hands back to it later (_come_back()).
func _go_from(film: Camera3D, view: Dictionary) -> void:
	var from := TalkCamera.of_ortho(film)
	if _lens == null: world.set_meta(TalkCamera.FROM_META, {"view": from, "frame": Engine.get_process_frames()})
	elif not is_instance_valid(_left): _lens.cut(from)
	_left = film
	_returning = false
	_to(view, CLOSE_IN, true)
	_lens.current = true

## An action of `ids` that asks for it, aimed at somebody far off (FAR): the camera goes just behind and over whoever does it, which is big in
## front, and looks across at them, so it is seen at whom. Back on the first line with no such action. False when there is
## none, or nowhere behind shows both.
func _from_behind(ids: Array) -> bool:
	var view := {}
	var doer := ""
	var film := _standing()
	for aim: Dictionary in aiming:
		if not aim.get("behind", false) or not aim.id in ids or not _all.has(aim.id) or aim.ids.is_empty() or (film == null and _lens == null): continue
		if aim.ids.all(func(each: String) -> bool: return _all.has(each) and _spot(aim.id).distance_to(_spot(each)) > FAR):
			doer = aim.id
			# The pip beside one that is aimed at is seen too, as in _out_to().
			var them: Array = aim.ids.duplicate()
			for each: String in ["p0", "p1"]:
				if not each in them and _all.has(each) and aim.ids.any(func(id: String) -> bool: return _spot(id).distance_to(_spot(each)) <= TOGETHER): them.append(each)
			_part(doer, them)
			view = _over_shoulder(doer, them)
			# Rather the one it is aimed at alone than from far off.
			if view.is_empty() and them.size() > aim.ids.size(): view = _over_shoulder(doer, aim.ids)
			break
	if view.is_empty():
		# A film's own view is gone back to by _out_to().
		if not _behind_view.is_empty() and not is_instance_valid(_left) and not _behind_from.is_empty(): _to(_behind_from, CLOSE_IN, true)
		_behind_view = {}
		_doer = ""
		return false
	if _behind_view.is_empty(): _behind_from = _view if not _view.is_empty() or _own == null else _first_view()
	_behind_view = view
	_doer = doer
	if film != null: _go_from(film, view)
	else: _to(view, CLOSE_IN, true)
	return true

## Whether the talk is on, or on its way to, the view from behind whoever aims.
func _behind_one() -> bool:
	return not _behind_view.is_empty() and _view == _behind_view

## Neither of `them` stands behind the other for `doer`: one takes a step aside, where there is floor for it, and goes back
## as the talk closes.
func _part(doer: String, them: Array) -> void:
	if them.size() != 2 or not world.has_method("has_floor"): return
	var middle := (_spot(them[0]) + _spot(them[1])) * 0.5
	var way := Vector3(middle.x - _spot(doer).x, 0.0, middle.z - _spot(doer).z).normalized().cross(Vector3.UP)
	var apart := (_spot(them[1]) - _spot(them[0])).dot(way)
	if absf(apart) >= PART - 0.01: return
	var side := 1.0 if apart >= 0.0 else -1.0
	# Straight aside that far, else a little more or less, or a little nearer or farther, where something lies there.
	var nearer := way.cross(Vector3.UP)
	for along: float in [0.0, 0.5, -0.5]:
		for much: float in [1.0, 1.25, 0.75, 1.5]:
			for each: Array in [[them[1], side], [them[0], -side]]:
				var id: String = each[0]
				var to := _spot(id) + way * float(each[1]) * (PART - absf(apart)) * much + nearer * along
				if not world.actor_targets.has(id) or not world.has_floor(to) or not stock.clear(to): continue
				send_home(id, world.actor_targets[id])
				_walk(id, to, 1.0)
				return

## How high (m) over a doer's feet, `near` ahead, an eye looks down on them `apart` radians below the far ones, `far` ahead and
## `rise` higher; 0 when no height does.
static func _over_by(near: float, far: float, rise: float, apart: float) -> float:
	var low := 0.0
	# Past this the two come together again.
	var high := sqrt(near * far)
	var between := func(up: float) -> float: return atan(up / near) - atan((up - rise) / far)
	if between.call(high) < apart: return 0.0
	for _step in 24:
		var mid := (low + high) * 0.5
		if between.call(mid) < apart: low = mid
		else: high = mid
	return high

## [how far back, how far up they stand], the closest first.
static func _behind_tries() -> Array:
	var tries: Array = []
	for back: float in BEHIND_BACK:
		for up: float in BEHIND_THEIR_UP: tries.append([back, up])
	return tries

## The view from behind and above `doer` across to `them`, both whole over the panel with nothing before them and neither over
## the other: {} when there is none.
func _over_shoulder(doer: String, them: Array) -> Dictionary:
	var aspect := _aspect()
	var half := tan(deg_to_rad(BEHIND_LENS) * 0.5)
	var foot := _spot(doer)
	var tall := _tall(doer)
	var closest := maxf(tall / (BEHIND_HIGH * 2.0 * half), _half(doer) / (BEHIND_WIDE * half * aspect))
	var middle: Vector3 = them.reduce(func(sum: Vector3, id: String) -> Vector3: return sum + _spot(id) / them.size(), Vector3.ZERO)
	var flat := Vector3(middle.x - foot.x, 0.0, middle.z - foot.z)
	var clear := Rect2(-1.0 + 2.0 * IN_FROM.x, -1.0 + 2.0 * UNDER_PANEL, 2.0 - 4.0 * IN_FROM.x, 2.0 - 2.0 * (UNDER_PANEL + maxf(IN_FROM.y, under_bar)))
	var everybody: Array = [doer] + them
	for each: Array in _behind_tries():
		var depth: float = closest * each[0]
		var their_up: float = each[1]
		var up := _over_by(depth, depth + flat.length(), middle.y - foot.y, atan(their_up * half) + atan(-BEHIND_AT.y * half))
		if up <= 0.0: continue
		for side: float in [1.0, -1.0]:
			for across: float in BEHIND_THEM:
				var pitch := atan(up / depth) - atan(-BEHIND_AT.y * half)
				var beside := -BEHIND_AT.x * side * (depth * cos(pitch) + up * sin(pitch)) * half * aspect
				var ahead := flat.normalized()
				var eye := Vector3.ZERO
				for _again in 4:
					eye = foot - ahead * depth + ahead.cross(Vector3.UP) * beside + Vector3.UP * up
					var to := Vector3(middle.x - eye.x, 0.0, middle.z - eye.z)
					ahead = to.normalized().rotated(Vector3.UP, atan(across * side * half * aspect))
				var look := ahead * cos(pitch) + Vector3.DOWN * sin(pitch)
				var far := (middle - eye).dot(look)
				var view := {"aim": eye + look * far, "yaw": atan2(-ahead.x, -ahead.z), "pitch": pitch, "tall": 2.0 * far * half, "fov": BEHIND_LENS}
				var big := _on_screen(view, foot, tall, aspect, _half(doer))
				if not clear.encloses(big): continue
				if not them.all(func(id: String) -> bool:
					var seen := _on_screen(view, _spot(id), _tall(id), aspect)
					return clear.encloses(seen) and not big.intersects(seen)): continue
				var pieces := _pieces_before([view], everybody, 0.1)
				if _behind(view, [doer], pieces, BODY + FACE).is_empty() and _faces_covered(view, them, pieces).is_empty(): return view
	return {}

## An action of `ids` aimed at a pip that a film's standing view leaves out: the talk's camera goes out from that view until
## it holds both, turned no farther than the pointing asks. It goes back on the first line with no such action, and as the
## talk is over. False when the view stands as it is.
func _out_to(ids: Array) -> bool:
	var film := _standing()
	if film == null: return false
	var from := TalkCamera.of_ortho(film)
	var both: Array = []
	for aim: Dictionary in aiming:
		if not aim.id in ids: continue
		for each: String in aim.ids:
			if each in ["p0", "p1"] and not Rect2(-1, -1, 2, 2).encloses(_on_screen(from, _spot(each), _tall(each), _aspect())):
				for id: String in [aim.id, each]:
					if not id in both: both.append(id)
	# On its way back nothing else moves the camera.
	# The pip beside one that is aimed at is not left cut in half at the edge.
	for each: String in ["p0", "p1"]:
		if not each in both and _all.has(each) and both.any(func(id: String) -> bool: return _spot(id).distance_to(_spot(each)) <= TOGETHER): both.append(each)
	if both.is_empty():
		_come_back()
		return is_instance_valid(_left)
	var view := _out_view(from, both, ids)
	if view.is_empty(): return false
	_go_from(film, view)
	return true

## The nearest view out from `from` that holds all of `both`, facing `doers` on to their targets, no face covered if it can.
func _out_view(from: Dictionary, both: Array, doers: Array) -> Dictionary:
	# In from the sides, clear of the screen's corners, and in the middle rather than where the film looked.
	var marks: Array = _marks(both).map(func(mark: Array) -> Array: return [mark[0], mark[1], float(mark[2]) + OUT_MARGIN])
	var middle: Vector3 = marks.reduce(func(sum: Vector3, mark: Array) -> Vector3: return sum + (mark[0] as Vector3) / marks.size(), Vector3.ZERO)
	var first := {}
	for back: float in OUT_TO:
		var tries: Array = []
		for turn: float in AIM_ROUND:
			for side: float in ([1.0] if turn == 0.0 else [1.0, -1.0]):
				var view := _holding(from.merged({"yaw": float(from.yaw) + deg_to_rad(turn * side), "tall": float(from.tall) * back}, true), middle, marks)
				if not view.is_empty(): tries.append(view)
		if tries.is_empty(): continue
		var pieces := _pieces_before(tries, both)
		for view: Dictionary in _best_aimed(tries, doers):
			if first.is_empty(): first = view
			if _faces_covered(view, both, pieces).is_empty(): return view
	return first

func _come_back() -> void:
	if not is_instance_valid(_left) or _returning: return
	_returning = true
	_to(TalkCamera.of_ortho(_left), CLOSE_IN, true)

## The view of `id`, who speaks or does something too far off for the shared one: with whom it aims at in it when that one is near,
## and turned round only as far as that asks for.
func _over_there(id: String) -> Dictionary:
	var view: Dictionary = _elsewhere[id]
	var targets := _targets([id])
	var missed := _misses(view, [id])
	if reduced or missed == 0.0 and targets.is_empty(): return view
	for ids: Array in ([[id] + targets, [id]] if not targets.is_empty() else [[id]]):
		var tries: Array = []
		for each: Array in _turned_or_backed():
			for side: float in ([1.0] if each[0] == 0.0 else [1.0, -1.0]):
				var round_ := _holding(view.merged({"yaw": float(view.yaw) + deg_to_rad(each[0] * side), "tall": float(view.tall) * each[1]}, true), view.aim, _marks(ids))
				if not round_.is_empty(): tries.append(round_)
		if tries.is_empty(): continue
		var pieces := _pieces_before(tries, ids)
		var stands := _stands()
		for round_: Dictionary in _best_aimed(tries, [id]):
			if ids.size() == 1 and missed - _misses(round_, [id]) < AIM_WORTH: break
			if _faces_covered(round_, ids, pieces).is_empty() and not Room.hidden(stands, round_.yaw, round_.pitch).any(func(pair: Array) -> bool: return pair[0] in ids and pair[1] in ids): return round_
	return view

## [where, how tall, how far to a side] each of `ids` is.
func _marks(ids: Array) -> Array:
	return ids.map(func(id: String) -> Array: return [_spot(id), _tall(id), _half(id)])

## `tries` in the order they show the aimed actions of `ids`: those that miss least first, and else as they were.
func _best_aimed(tries: Array, ids: Array) -> Array:
	if aiming.is_empty(): return tries
	var ranked: Array = []
	for index in tries.size(): ranked.append([snappedf(_misses(tries[index], ids), deg_to_rad(5.0)), index])
	ranked.sort()
	return ranked.map(func(rank: Array) -> Dictionary: return tries[rank[1]])

## Whether two are whole and lit in a big moment's `view`, neither standing before the other.
func _has_both(view: Dictionary, ids: Array, side: float) -> bool:
	return _lit(view, ids[0], side) and _lit(view, ids[1], side) and not _crosses(view, ids[0], ids[1])

## Whether one of two stands before the other in `view`, over the middle of it.
func _crosses(view: Dictionary, one: String, other: String) -> bool:
	var found := _on_screen(view, _spot(one), _tall(one), _aspect())
	return found.grow_individual(-found.size.x * 0.25, 0, -found.size.x * 0.25, 0).intersects(_on_screen(view, _spot(other), _tall(other), _aspect()))

## The aimed actions of the line that comes next. `by`: who does each, its node: one that came in after the talk began is here from now on.
func aim_at(aims: Array, by: Dictionary) -> void:
	aiming = aims
	for id: String in by:
		if not _all.has(id): _all[id] = by[id]

## Those of a speaker ("both" is two) who talk here.
func _here(id: String) -> Array:
	return (["p0", "p1"] if id == "both" else [id]).filter(func(each: String) -> bool: return _figures.has(each))

## Several do something with nobody speaking: all of `ids` are whole in one view, backed off as far as that takes, and it stays
## there whoever starts next.
func take_in(ids: Array) -> void:
	share()
	_taken_in = true
	if _lens == null or _own == null: return
	var marks: Array = _marks((ids + _targets(ids)).filter(func(id: String) -> bool: return _all.has(id)))
	var from: Dictionary = _wide if not _wide.is_empty() else TalkCamera.of_ortho(_own)
	var tries: Array = []
	for back: float in TAKES_IN:
		for turn: float in _rounds():
			for side: float in ([1.0] if turn == 0.0 else [1.0, -1.0]):
				var view := _holding(from.merged({"yaw": float(from.yaw) + deg_to_rad(turn * side), "tall": float(from.tall) * back}, true), from.aim, marks)
				if not view.is_empty(): tries.append(view)
	if tries.is_empty(): return
	tries = _best_aimed(tries, ids)
	var clear := {} if _wide.is_empty() else _clear(tries)
	_to(clear if not clear.is_empty() else tries[0], CLOSE_IN)

## Everybody is in the picture: before a question, a picture or something big.
func share() -> void:
	_taken_in = false
	if _lens == null: return
	var view := _wide if _beside.is_empty() else _beside
	_to(view if not view.is_empty() else TalkCamera.of_ortho(_own), CLOSE_IN)

## The view of a line that is no big moment: the shared one, a nearer one for a change, or one with what the line is about or
## aimed at.
## `other`: somebody else spoke before it, who is here and says something; nobody else is a reason to move. Still all through with
## Reduce motion.
func _look_round(other: bool, calm: int) -> void:
	var shares: bool = _view == _wide or _strayed
	if reduced or _round.is_empty() or not _beside.is_empty() or not shares and aiming.is_empty():
		share()
		return
	if _aside == Vector3.INF and not aiming.is_empty():
		# Where the view is already, or nearest by: no move that is not needed.
		if shares and _points(_view): return
		if _points(_wide):
			share()
			return
	if _aside != Vector3.INF or not aiming.is_empty():
		var with := _toward(_aside)
		if not with.is_empty():
			_stray(with, false)
			return
	if calm <= 0 or not shares:
		share()
		return
	if not other or _held < REST: return
	if _strayed:
		if _lines >= LINES or _held >= HELD or calm == 1:
			share()
			_soft = true
	elif calm >= CALM and (_lines >= LINES or _held >= HELD):
		var near := _nearer()
		if not near.is_empty(): _stray(near, true)

func _stray(view: Dictionary, soft: bool) -> void:
	_to(view, CLOSE_IN)
	_strayed = true
	_soft = soft

## Keeps a side of the screen, the left before the right, clear for a window as tall as `part` of it (talk_window.gd):
## everybody, and `also` (places in the level) where they are in the picture, moves over, smaller only as far as it takes.
## With 0.0 the next line's view is the shared one again. `things` (boxes in the level) are what the talk is about: a view with
## all of them in it too, everybody in the middle of what the window leaves, where one is near enough.
func clear_side(part: float, also: Array = [], things: Array = []) -> void:
	_beside = {}
	if part <= 0.0: return
	if not _wide.is_empty() and not things.is_empty(): _beside = _with_things(part, things)
	if not _beside.is_empty():
		share()
		return
	if not _wide.is_empty(): _beside = _moved_over(part, _whole() + also.map(func(at: Vector3) -> Array: return [at, PIP_TALL]).filter(func(mark: Array) -> bool: return not _holding(_wide, _wide.aim, [mark], true).is_empty()))
	share()

func _with_things(part: float, things: Array) -> Dictionary:
	var marks := _whole()
	for box: AABB in things:
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]: marks.append([box.position + Vector3(box.size.x * corner.x, 0, box.size.z * corner.y), box.size.y, 0.0])
	var across := Vector3(cos(_wide.yaw), 0, -sin(_wide.yaw))
	var free := 2.0 * part / _aspect()
	var widest := 2.0 - free - IN_FROM.x
	for far: float in WITH_THING:
		for pitch: float in WITH_THING_LOWER:
			var view := _holding(_wide.merged({"tall": float(_wide.tall) * far, "pitch": deg_to_rad(pitch)}, true), _wide.aim, marks)
			if view.is_empty(): continue
			var seen := _extent(view, marks)
			if seen.y - seen.x > widest: continue
			# The window on the left, as in every other talk; what is left over is the same on both sides of them.
			var off := (seen.x + seen.y) * 0.5 - (free - IN_FROM.x) * 0.5
			return _holding(view, view.aim + across * off * float(view.tall) * 0.5 * _aspect(), marks)
	return {}

## The left and the right end of `marks` on the screen.
func _extent(view: Dictionary, marks: Array) -> Vector2:
	var found := Vector2(INF, -INF)
	for mark: Array in marks:
		var seen := _on_screen(view, mark[0], mark[1], _aspect(), _wide_of(mark))
		found = Vector2(minf(found.x, seen.position.x), maxf(found.y, seen.end.x))
	return found

func _moved_over(part: float, marks: Array) -> Dictionary:
	var across := Vector3(cos(_wide.yaw), 0, -sin(_wide.yaw))
	for far: float in FARTHER:
		for way: float in [-1.0, 1.0]:
			var view := _holding(_wide.merged({"tall": float(_wide.tall) * far}, true), _wide.aim + across * way * RUN_FAR, marks)
			if view.is_empty(): continue
			var free := 2.0
			for mark: Array in marks:
				var seen := _on_screen(view, mark[0], mark[1], _aspect(), _wide_of(mark))
				free = minf(free, 1.0 + (seen.position.x if way < 0.0 else -seen.end.x))
			if free >= 2.0 * part / _aspect(): return view
	return {}

## Closer to whoever speaks and turned to its face; {} when none shows everybody whole, no face hidden and the speaker no nearer
## to the screen's side, or while somebody hides: what shows of it is set out for the shared view.
func _nearer() -> Dictionary:
	if _all.keys().any(func(id: String) -> bool: return is_instance_valid(_all[id]) and _hides(id)): return {}
	var ids := _here(_speaker).filter(func(id: String) -> bool: return id in _round)
	if ids.is_empty(): return {}
	var at := Vector3.ZERO
	for id: String in ids: at += _spot(id) / ids.size()
	var to := _looks_at(ids[0])
	var across := Vector3(cos(_wide.yaw), 0, -sin(_wide.yaw))
	var most := SLIDE * float(_wide.tall)
	var toward: Vector3 = _wide.aim + across * clampf((at - (_wide.aim as Vector3)).dot(across), -most, most)
	var swing := 0.0
	if ids.size() == 1 and to != Vector3.INF: swing = clampf(wrapf(atan2(to.x - at.x, to.z - at.z) - _wide.yaw, -PI, PI), -deg_to_rad(SWING), deg_to_rad(SWING))
	var tries: Array = []
	for turn: float in SWINGS:
		if swing == 0.0 and turn != 0.0: continue
		for near: float in NEARER:
			var view := _holding(_wide.merged({"yaw": float(_wide.yaw) + swing * turn, "tall": float(_wide.tall) * near}, true), toward, _whole())
			if view.is_empty() or ids.any(func(id: String) -> bool: return _off_middle(view, id) > maxf(_off_middle(_wide, id), ASIDE)): continue
			if near <= NEAR_ENOUGH or absf(swing * turn) >= deg_to_rad(SWING) * 0.5 or (view.aim - _wide.aim).length() >= WORTH * float(_wide.tall): tries.append(view)
			break
	# The closest first, then the one turned the most.
	tries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.tall < b.tall or a.tall == b.tall and absf(a.yaw - _wide.yaw) > absf(b.yaw - _wide.yaw))
	return _clear(tries)

## How far from the middle of `view` toward its side somebody stands, 1 at the side.
func _off_middle(view: Dictionary, id: String) -> float:
	return absf(_on_screen(view, _spot(id), _tall(id), _aspect(), _half(id)).get_center().x)

## Whether every aimed action of the line can point right at its target in the shared `view`, or one like it, with whom it is at there too.
func _points(view: Dictionary) -> bool:
	var seen := _seen_in(_wide)
	return _misses(view, seen) == 0.0 and (_view_marks(seen).is_empty() or not _holding(view, view.aim, _view_marks(seen), true).is_empty())

## Whom those of `seen` aim at and the shared view does not show, as marks.
func _view_marks(seen: Array) -> Array:
	return _marks(_targets(seen))

## The view nearest to the shared one that has everybody and `spot` in it (INF for none), and whom the line's actions are at; {}
## when none does. Those actions come first, and one that can't have all of it still points them as well as it can.
func _toward(spot: Vector3) -> Dictionary:
	var seen := _seen_in(_wide)
	var also: Array = [[spot, SPOT_TALL]] if spot != Vector3.INF else []
	var whom := _view_marks(seen)
	var wanted: Array = [also + whom]
	for fewer: Array in ([also, whom, []] if not aiming.is_empty() else []):
		if fewer not in wanted: wanted.append(fewer)
	var missed := _misses(_wide, seen)
	var best := {}
	for marks: Array in wanted:
		var tries: Array = []
		for turn_first: Array in _turned_or_backed():
			for side: float in ([1.0] if turn_first[0] == 0.0 else [1.0, -1.0]):
				var view := _holding(_wide.merged({"yaw": float(_wide.yaw) + deg_to_rad(turn_first[0] * side), "tall": float(_wide.tall) * turn_first[1]}, true), _wide.aim, _whole() + marks)
				if not view.is_empty(): tries.append(view)
		# A view that aims no better and shows nothing more is not looked at.
		if marks.is_empty() or not best.is_empty(): tries = tries.filter(func(view: Dictionary) -> bool: return missed - _misses(view, seen) >= AIM_WORTH)
		var found := _clear(_best_aimed(tries, seen))
		if found.is_empty(): continue
		# What it points at in the picture is not worth pointing somewhere else.
		if missed - _misses(found, seen) >= AIM_WORTH or best.is_empty() and not marks.is_empty():
			best = found
			missed = _misses(found, seen)
		if missed == 0.0: break
	return best

## [how far round, how far back] each view goes that is tried for what a line is about: back only once no turn does, or for an aimed
## action the smallest turn first.
func _turned_or_backed() -> Array:
	var found: Array = []
	if aiming.is_empty():
		for back: float in BACKED: found.append_array(ROUND.map(func(turn: float) -> Array: return [turn, back]))
	else:
		for turn: float in AIM_ROUND: found.append_array(BACKED.map(func(back: float) -> Array: return [turn, back]))
	return found

func _rounds() -> Array:
	return ROUND if aiming.is_empty() else AIM_ROUND

## The first of `tries` that hides no face, and nobody's body more than the shared view does, {} for none. What stands about is
## looked up once for them all. A pipe behind a face is better than an action aimed at nobody.
func _clear(tries: Array) -> Dictionary:
	if tries.is_empty(): return {}
	var stands := _stands()
	var hidden := Room.hidden(stands, _wide.yaw, _wide.pitch).size()
	var points: Array = aiming.reduce(func(ids: Array, aim: Dictionary) -> Array: return ids + [aim.id] + aim.ids, [])
	var seen := _seen_in(_wide)
	var pieces := _pieces_before(tries + [_wide], seen)
	var behind := _behind(_wide, seen, pieces, BODY).size()
	var runs := _runs()
	var crossed := _crossed(_wide, runs)
	var crossing := {}
	for view: Dictionary in tries:
		if not crossing.is_empty() and _misses(view, seen) >= AIM_WORTH: break
		var behind_another := Room.hidden(stands, view.yaw, view.pitch)
		# Nobody stands before one who aims at somebody, nor before that one.
		if behind_another.any(func(pair: Array) -> bool: return pair[0] in points and pair[1] in points): continue
		if behind_another.size() > hidden: continue
		var crosses := _crossed(view, runs) > crossed
		if crosses and (aiming.is_empty() or not crossing.is_empty()): continue
		if not _faces_covered(view, seen, pieces).is_empty() or _behind(view, seen, pieces, BODY).size() > behind: continue
		if not crosses: return view
		crossing = view
	return crossing

## [where, how tall, how far to a side] everybody is whom the shared view shows whole.
func _whole() -> Array:
	return _marks(_seen_in(_wide))

## `view` moved along until its middle is as near `toward` as it goes with each of `marks` ([where, how tall, how far to a side]) whole in it:
## over the panel, with room for a jump. {} when they do not all fit. `still`: it may not move at all.
func _holding(view: Dictionary, toward: Vector3, marks: Array, still := false) -> Dictionary:
	var back := Vector3(sin(view.yaw) * cos(view.pitch), sin(view.pitch), cos(view.yaw) * cos(view.pitch))
	var across := Vector3(cos(view.yaw), 0, -sin(view.yaw))
	var up := back.cross(across)
	var eye := TalkCamera.stands(view)
	var half := tan(deg_to_rad(float(view.fov)) * 0.5)
	var low := Vector2(-INF, -INF)
	var high := Vector2(INF, INF)
	for mark: Array in marks:
		var tall: float = mark[1]
		var half_wide := _wide_of(mark)
		for corner: Array in [[-half_wide, -UNDER_FEET], [half_wide, -UNDER_FEET], [-half_wide, tall + OVER_HEAD], [half_wide, tall + OVER_HEAD]]:
			var from: Vector3 = (mark[0] as Vector3) + across * float(corner[0]) + Vector3(0, float(corner[1]), 0) - eye
			var reach := maxf(-from.dot(back), 0.1) * half
			var at := Vector2(from.dot(across), from.dot(up))
			low = low.max(at - Vector2(_aspect(), 1.0 - 2.0 * under_bar) * reach)
			high = high.min(at + Vector2(_aspect(), 1.0 - 2.0 * UNDER_PANEL) * reach)
	if low.x > high.x or low.y > high.y: return {}
	if still: return view if low.x <= 0.0 and high.x >= 0.0 and low.y <= 0.0 and high.y >= 0.0 else {}
	var way := (toward - (view.aim as Vector3)).dot(across)
	return view.merged({"aim": view.aim + across * clampf(way, low.x, high.x) + up * clampf(0.0, low.y, high.y)}, true)

## `id` does something while somebody else speaks: whoever the view of the talk leaves out is shown at it. Whether it goes there.
func show_doing(id: String) -> bool:
	if _taken_in or _close_up or _round.is_empty() or not _elsewhere.has(id): return false
	_to(_over_there(id), CLOSE_IN)
	return true

## The view close to a big moment's speaker, a quarter of the screen in from its own side, and the side its words go: where
## nobody else stands, so the others leave the picture past the speaker, or else from wherever nothing stands in front of it.
func _moment_view(speaking: Array, at: Vector3, tall: float, half_wide: float) -> Dictionary:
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
		for turn: float in (MOMENT_TURNS if aiming.is_empty() else AIM_MOMENT_TURNS):
			for side: float in [first, -first]:
				var yaw := level_yaw + deg_to_rad(turn * side)
				# Those one of them aims at may stand behind one another from here, and take up less of the picture.
				if not aiming.is_empty(): half_wide = _across(speaking, at, yaw)
				for shift: float in MOMENT_SHIFTS:
					# As far back as its arms take, between where it stands and the screen's near side.
					var high := maxf(tall * far, half_wide * ARM_ROOM / ((0.5 - shift) * _aspect()))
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
			# Two who speak together are the picture: the smaller view of them wins over one that backs off to have a bystander
			# whole, so half a metre of it outweighs two of those.
			var back := float(each.view.tall) * 500.0 if speaking.size() > 1 else float(each.far - MOMENT_HIGHS[0])
			# Both faces: a view with one of the two before the other loses to any that has them side by side.
			if speaking.size() > 1 and _crosses(each.view, speaking[0], speaking[1]): back += 1500.0
			if not aiming.is_empty():
				half_wide = _across(speaking, at, each.yaw)
				back += rad_to_deg(_misses(each.view, speaking)) * 200.0 + _overlaps(each.view, speaking) * 3000.0 + absf(wrapf(each.yaw - level_yaw, -PI, PI)) * AIM_TURN_COST
			ranked.append([_partly(speaking, at, tall, half_wide, each.view, each.side) * 100.0 + back, index])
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
			var beside := _faces_covered(each.view, _lit_beside(speaking, each.view, each.side), pieces).size()
			score += beside * 100.0
			if score >= least: continue
			least = score
			best = each
			spoiled = covered > 0.0 or beside > 0 or rank[0] >= 100.0
			if score == 0.0: break
	return best

## How far (m) those of `ids` reach to either side of `at`, seen from `yaw`.
func _across(ids: Array, at: Vector3, yaw: float) -> float:
	return ids.map(func(id: String) -> float: return absf((_spot(id) - at).dot(Vector3(cos(yaw), 0, -sin(yaw)))) + _half(id)).max()

## How many of the aimed actions of `ids` have their target before or behind whoever does them in `view`.
func _overlaps(view: Dictionary, ids: Array) -> int:
	var count := 0
	for aim: Dictionary in aiming:
		if not aim.id in ids: continue
		var by := _on_screen(view, _spot(aim.id), _tall(aim.id), _aspect())
		count += aim.ids.filter(func(id: String) -> bool: return id in ids and by.grow_individual(-by.size.x * 0.25, 0, -by.size.x * 0.25, 0).intersects(_on_screen(view, _spot(id), _tall(id), _aspect()))).size()
	return count

## How many of the others a big moment's `view` would neither show whole and clear of the speaker, nor leave out.
func _partly(speaking: Array, at: Vector3, tall: float, half_wide: float, view: Dictionary, side: float) -> int:
	var speaker := _on_screen(view, at, tall, _aspect(), half_wide).grow(-0.04)
	var screen := Rect2(-1.0, -1.0, 2.0, 2.0)
	var found := 0
	# Of two who say it together, neither may stand in the dark for the words: that is worse than any bystander half in it.
	if speaking.size() > 1: found = speaking.filter(func(id: String) -> bool: return not _lit(view, id, side)).size() * 20
	for id: String in _all:
		if id in speaking or not is_instance_valid(_all[id]): continue
		var there := _on_screen(view, _spot(id), _tall(id), _aspect(), _half(id))
		if not there.intersects(screen): continue
		# Measured toward the words.
		var near := there.position.x if side > 0.0 else -there.end.x
		var far := there.end.x if side > 0.0 else -there.position.x
		if near >= DARK_FROM or (near >= -1.0 and far <= LIT_TO and not there.intersects(speaker)): continue
		found += 1
	return found

## Whether `id` is whole in a big moment's `view` and short of the words: in the shade's soft edge at most, no head under the text.
func _lit(view: Dictionary, id: String, side: float) -> bool:
	var there := _on_screen(view, _spot(id), _tall(id), _aspect())
	return Rect2(-1.0, -1.0, 2.0, 2.0).encloses(there) and (there.end.x if side > 0.0 else -there.position.x) <= Moment.column_from(side, _aspect())

## The others one sees in a big moment's `view`, on the side of it that is not dark for the words.
func _lit_beside(speaking: Array, view: Dictionary, side: float) -> Array:
	return _all.keys().filter(func(id: String) -> bool:
		if id in speaking or not is_instance_valid(_all[id]): return false
		var there := _on_screen(view, _spot(id), _tall(id), _aspect(), _half(id))
		return there.intersects(Rect2(-1.0, -1.0, 2.0, 2.0)) and (there.position.x if side > 0.0 else -there.end.x) < DARK_FROM)

## Where a figure standing at `at`, `half_wide` (m) to a side, is on the screen of `view`, two units each way.
static func _on_screen(view: Dictionary, at: Vector3, tall: float, aspect: float, half_wide := NAN) -> Rect2:
	if is_nan(half_wide): half_wide = tall * Room.HALF
	var yaw := float(view.yaw)
	var pitch := float(view.pitch)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var up := back.cross(across)
	var eye := TalkCamera.stands(view)
	var half := tan(deg_to_rad(float(view.fov)) * 0.5)
	var found := Rect2()
	for corner: Array in [[-1.0, 0.0], [1.0, 0.0], [-1.0, 1.0], [1.0, 1.0]]:
		var point := at + across * (half_wide * float(corner[0])) + Vector3(0, tall * float(corner[1]), 0)
		var depth := maxf((eye - point).dot(back), 0.1)
		var seen := Vector2((point - eye).dot(across) / (depth * half * aspect), (point - eye).dot(up) / (depth * half))
		found = Rect2(seen, Vector2.ZERO) if found == Rect2() else found.expand(seen)
	return found

## How much of a speaker at `at` something else covers, seen from `eye`: a few points of it, each covered or not. It stops
## counting at `enough`.
func _hidden(pieces: Array, speaking: Array, at: Vector3, tall: float, yaw: float, eye: Vector3, limit: float) -> float:
	var hidden := 0.0
	# Two are each looked at where they stand, not between them.
	var looked: Array = [[at, tall]] if speaking.size() < 2 else speaking.map(func(id: String) -> Array: return [_spot(id), _tall(id)])
	for seat: Array in looked:
		for point: Array in LOOKED_AT:
			var to := _on(seat[0], seat[1], yaw, point)
			var covered := Stock.between(pieces, eye, to)
			for id: String in _all:
				if id in speaking or covered or not is_instance_valid(_all[id]): continue
				var half := Vector3(Room.HALF, 0, Room.HALF) * _tall(id)
				covered = AABB(_spot(id) - half, Vector3(half.x * 2.0, _tall(id), half.z * 2.0)).intersects_segment(eye, to) != null
			if covered: hidden += 1.0
			if hidden >= limit: return hidden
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

## How far somebody reaches to either side (m): a figure whose arms go out says so itself (kit/talker.gd).
func _half(id: String) -> float:
	var figure: Node3D = _all.get(id, _figures.get(id))
	return maxf(_tall(id) * Room.HALF, figure.arms() if figure.has_method("arms") else 0.0)

## The same of a mark, [where, how tall] and maybe how far to a side.
static func _wide_of(mark: Array) -> float:
	return mark[2] if mark.size() > 2 else float(mark[1]) * Room.HALF

func head(id: String) -> Variant:
	var figure: Variant = _figures.get("p0" if id == "both" else id)
	return figure.global_position + Vector3(0, _tall("p0" if id == "both" else id) * 1.06, 0) if is_instance_valid(figure) else null

## The view goes to look at `at` while the words go on, then back to where it was. Nothing in a talk that keeps the level's
## camera, or with Reduce motion. Looked down on as the level does, so nothing low in front hides what it looks at.
func glance(at: Vector3) -> void:
	if reduced or _lens == null: return
	if _glance_left <= 0.0: _glanced_from = [_view, _strayed]
	_to(TalkCamera.view(at + Vector3(0, GLANCE_AIM - GLANCE_TALL * OVER_PANEL, 0), rad_to_deg(_ahead), rad_to_deg(_down), GLANCE_TALL), GLIDE, true)
	_glance_left = GLIDE + GLANCE_HOLD
	_soft = true

func _look_back() -> void:
	if _glance_left <= 0.0: return
	_to(_glanced_from[0], CLOSE_IN, true)
	_strayed = _glanced_from[1]

## Pip `id` walks to `at` as the talk closes, unless it is on its way home from farther back already.
func send_home(id: String, at: Vector3) -> void:
	if not _homes.has(id): _homes[id] = at

## The last beat of a talk: `seconds` on the view as it is, then `then`, once.
func stay(seconds: float, then: Callable) -> void:
	_come_back()
	_stays = seconds
	_stayed = 0.0
	_after_stay = then

func staying() -> bool:
	return _stays > 0.0

## Over now: its time is up, or somebody tapped.
func end_stay() -> void:
	if not staying(): return
	_stays = 0.0
	var then := _after_stay
	_after_stay = Callable()
	then.call()

## The seconds a last beat goes on past its own, for what somebody here is in the middle of.
func _stays_for() -> float:
	var longest := 0.0
	for figure: Variant in _all.values():
		if not is_instance_valid(figure): continue
		if figure.is_in_group(Talker.RUNS_OFF) and figure.walking(): return STAYS_FOR_RUN
		if figure.has_method("acting") and figure.acting(): longest = STAYS_FOR_ACT
	return longest

## Everyone goes home and the camera with them, then `done`. `now`: the talk was skipped, so it is quick, and at once from far off.
func close(now: bool, done: Callable) -> void:
	_done = done
	_speaker = ""
	_hurry = HURRY if now else 1.0
	_stepping.clear()
	for id: String in _homes: _walk(id, _homes[id], _hurry)
	for figure: Variant in _figures.values():
		if is_instance_valid(figure) and "attend" in figure: figure.attend = Vector3.INF
	_leaving = 0.0
	_way_back = BACK / _hurry
	if _lens == null: return
	var home := TalkCamera.of_ortho(_own)
	if not now and _lens.far_from(home, _aspect()): _way_back = FAR_BACK
	_to(home, _way_back, not now)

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
		# Nobody walks off in the middle of a move, as it gets down from its head: walking would end it at once.
		if _leaving >= 0.0 and _figures.get(id) != null and _figures[id].has_method("acting") and _figures[id].acting(): continue
		var at: Vector3 = world.actor_targets[id]
		world.actor_targets[id] = at.move_toward(_walks[id].to, float(_walks[id].speed) * delta)
		if at.distance_to(_walks[id].to) < 0.001:
			_walks.erase(id)
			_stepping.erase(id)
	if _returning and is_instance_valid(_lens) and _lens.arrived():
		_returning = false
		if is_instance_valid(_left): _left.current = true
		_left = null
	if _leaving < 0.0:
		if _glance_left > 0.0:
			if _glance_left > delta: _glance_left -= delta
			else:
				_look_back()
				_soft = true
		elif _lens != null and _lens.arrived(): _held += delta
		_face()
		if staying():
			_stayed += delta
			if _stayed >= _stays and _stayed >= _stays + _stays_for(): end_stay()
		return
	_leaving += delta
	if not _walks.is_empty() or _leaving < (linger if reduced or _lens == null else _way_back): return
	_finish()

## Everyone looks at who speaks, or at what their voice comes out of, and that one at whoever it speaks with, never away from the camera.
func _face() -> void:
	for id: String in _figures.keys() + listeners:
		var figure: Variant = _one(id)
		if not is_instance_valid(figure) or not figure.visible or _walks.has(id): continue
		# A turn all the way round is for its action alone (talk_actions.gd "round").
		if turned_round.has(id) and not figure.acting():
			turned_round.erase(id)
			looks.erase(id)
		var to := _looks_at(id)
		# Nobody to look at: whoever sees the talk.
		if to == Vector3.INF: to = figure.global_position + Vector3(sin(_ahead), 0, cos(_ahead))
		# What an action looks at is chosen with the view (level_talk.gd _aimed()).
		var seen := to if looks.has(id) else seen_from(id, figure.global_position, to, figure.open_to() if figure.has_method("open_to") else TURN)
		if "attend" in figure: figure.attend = seen
		elif "facing_target" in figure: figure.facing_target = atan2(seen.x - figure.global_position.x, seen.z - figure.global_position.z)

## Where `id` at `from` turns to for `to`: as far away, and never so far round that its face is lost to the camera, also when
## that is one a film left standing (ending_player.gd "keeps").
func seen_from(id: String, from: Vector3, to: Vector3, most: float = TURN) -> Vector3:
	# Seen from behind, it is turned right to them.
	if id == _doer and _behind_one(): return to
	# In a big moment that shows whom it is at, too, its speaker goes on turned to them.
	var turn := minf(most, TURN_CLOSE if _close_up and _speaker in [id, "both"] and aiming.is_empty() else TURN)
	var away := to - from
	var looking := world.get_viewport().get_camera_3d() if is_instance_valid(world) and world.is_inside_tree() else null
	var ahead := _ahead if looking == null or looking == _lens or looking == _own else float(TalkCamera.of_ortho(looking).yaw)
	var yaw := ahead + clampf(wrapf(atan2(away.x, away.z) - ahead, -PI, PI), -turn, turn)
	return from + Vector3(sin(yaw), 0, cos(yaw)) * Vector2(away.x, away.z).length()

## Where one who stands at `from` turns to for an action aimed at `to`: right there, or nearly, as far round as its face is still seen from the side.
func aimed_at(from: Vector3, to: Vector3) -> Vector3:
	# Seen from behind, it points right at them.
	if _behind_one(): return to
	var looking := world.get_viewport().get_camera_3d() if is_instance_valid(world) and world.is_inside_tree() else null
	var eye := _ahead
	if looking != null and looking != _lens and looking != _own: eye = float(TalkCamera.of_ortho(looking).yaw)
	elif _lens != null: eye = _yaw_to(from, TalkCamera.stands(_glanced_from[0] if _glance_left > 0.0 else _view))
	var round_ := wrapf(_yaw_to(from, to) - eye, -PI, PI)
	var out := _close_up and not _on_screen(_view, to, PIP_TALL, _aspect(), 0.0).intersects(Rect2(-1, -1, 2, 2))
	if absf(round_) <= (LEANS if out else AIMED): return to
	var yaw := eye + signf(round_) * (LEANS if out else clampf(absf(round_) - AIM_OFF, AIMED, MOST_AIMED))
	return from + Vector3(sin(yaw), 0, cos(yaw)) * Vector2(to.x - from.x, to.z - from.z).length()

## Somebody who talks or listens, null for nobody who still stands here.
func _one(id: String) -> Variant:
	return _figures.get(id, _all.get(id))

func _looks_at(id: String) -> Vector3:
	if looks.has(id): return looks[id]
	if _aside != Vector3.INF and (_speaker != id or _to_whom.is_empty()): return _aside
	var speaking := _here(_speaker)
	var whom := _to_whom if id in speaking else _speaker
	var toward := _middle(_here(whom), id)
	if toward != Vector3.INF: return toward
	# Who isn't here is heard out of something that is.
	var voice: Node3D = VoiceBox.of(whom)
	if voice != null: return voice.global_position
	var nearest := Vector3.INF
	for other: String in _figures.keys() + listeners:
		if other == id or not is_instance_valid(_one(other)): continue
		var at: Vector3 = _one(other).global_position
		if nearest == Vector3.INF or at.distance_squared_to(_one(id).global_position) < nearest.distance_squared_to(_one(id).global_position): nearest = at
	return nearest

## The middle of those of `ids` who stand here, `but` left out; INF for nobody.
func _middle(ids: Array, but: String) -> Vector3:
	var found: Array = ids.filter(func(id: String) -> bool: return id != but and is_instance_valid(_figures[id]))
	return found.reduce(func(sum: Vector3, id: String) -> Vector3: return sum + _figures[id].global_position / found.size(), Vector3.ZERO) if not found.is_empty() else Vector3.INF

## The level's own camera is back in one step from where this one stands.
func _finish() -> void:
	_leaving = -1.0
	drop()
	var done := _done
	_done = Callable()
	if done.is_valid(): done.call()

## The camera is where it was going, with nobody looking: what is seen next is a new view, which has its whole rest, and holds
## everybody where a film left them.
func settle() -> void:
	_held = 0.0
	_lines = 0
	if _take_again() and _strayed and not aiming.is_empty():
		# The line has begun already, with a view of where they stood before.
		_view = _wide
		_strayed = false
		_look_round(false, 0)
	if _lens != null and not _view.is_empty(): _lens.cut(_view)

func _places() -> Dictionary:
	var places := {}
	for id: String in _round: places[id] = _spot(id)
	return places

## The shared view anew, once somebody who shares it stands elsewhere than when it was taken. Whether it was.
func _take_again() -> bool:
	if not _close or _wide.is_empty() or _stood.keys().all(func(id: String) -> bool: return _spot(id).distance_to(_stood[id]) < ASIDE): return false
	_stood = _places()
	var now := _view_of(_round, _there())
	if now.is_empty(): return false
	var shared := _view == _wide
	var runs := _runs()
	_wide = _turned(_round, _there(), now, _seen_in, func(view: Dictionary) -> int: return _crossed(view, runs))
	_looked = []
	if shared: _view = _wide
	return true

## Lets go of everything at once (the screen is leaving, or the talk is over).
func drop() -> void:
	set_process(false)
	for lamp: Variant in _lamps:
		if is_instance_valid(lamp) and lamp.is_inside_tree(): _ease_lamp(lamp, lamp.get_meta(LAMP_META)).tween_callback(lamp.remove_meta.bind(LAMP_META))
	_lamps = []
	for id: String in _homes:
		if is_instance_valid(world) and world.actor_targets.has(id): world.actor_targets[id] = _homes[id]
	if is_instance_valid(_lens):
		Badges.bring_back(_badges)
		_lens.current = false
		if is_instance_valid(_own) and _own.is_inside_tree(): _own.current = true
		_lens.queue_free()
	_lens = null
	_hush(false)
	_figures = {}
	_all = {}
	listeners = []
	_stood = {}
	_round = []
	_elsewhere = {}
	_stepping = []
	_homes = {}
	_walks = {}
