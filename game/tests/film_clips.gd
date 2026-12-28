extends RefCounted
## Who goes through what in a scene (services/ending_scene.gd), found from what is really drawn as it plays in its level: a
## pip or a character whose body goes into solid scenery, into the edge of a floor or into somebody else, and a thing that is
## carried or moved going through scenery.
##
## A body is a star: from its middle to the outermost points of each mesh it is drawn with, posed as it is that moment. Where
## something solid lies across one of those lines, more than MARGIN before its end, the body is in it that deep. So it needs
## no data, and a claw or a cap counts as much as a chest. Feet are left out: they stand on things.
##
## They do have to: a pip that walks has a floor of the level under it, or the top of something solid that is drawn there,
## the scene's own things too, all the way along: under its middle and under each side of its feet, so it never goes along the
## very edge or cuts a corner over the drop. A hop, a carried pip and a cut to a later spot are no walk; a walk in little hops is.
## A character has it under every foot it stands or walks on.
##
## And no view is there for a single frame: a talk had in the scene has its camera (presentation/talk/talk_camera.gd) here too.
##
## Nobody is somewhere else from one frame to the next while it is looked at (a cut, or a full wash, may hide that), and a thing that
## stands in for another of its model takes over where that one is.
##
## What is meant to touch says so in its scene: "touches": [[who, what], ...], a role ("carrier", "other"), "pips" or a prop's id,
## and a role, a prop's id or the name a finding gives the scenery ("*": anything there).
const ClipFaults = preload("res://tests/clip_faults.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
## How deep (m) counts; how much of a body over its feet (m) is left out; the seconds between two looks and between two frames.
const MARGIN := 0.07
const FEET := 0.09
const LOOK := 0.1
const FRAME := 0.05
## What of a pip is its body, the rest being its ring, its shadow and its sparkles.
const PIP_PARTS := ["Torso", "Head", "LeftFoot", "RightFoot"]
const CELL := 2.0
## A thing this small (m, corner to corner) is held by the hand it goes through.
const SMALL := 0.12
## What a pip with nothing under it is in, and how far (m) over or under its feet its floor may be.
const NO_FLOOR := "no floor"
const STEP_UP := 0.16
## How far out from its middle (m) its feet stand, as the rules have it.
const FOOTING := preload("res://core/physical/pip_contact.gd").FOOT_CM / 100.0
## A foot this near its character's own height (m) is down.
const PLANTED := 0.02
## A view that is there for one frame: how far (half the screen's height) it is from the one before and the one after, and how
## much further than the view went just before and just after.
const FLASH := "view for one frame"
const FLASH_FAR := 0.1
const FLASH_SUDDEN := 3.0
## Somewhere else in one frame: how far (m) for somebody, for a thing that takes another's place, and how far a view goes in a cut.
const JUMP := "one frame"
const JUMP_FAR := 0.5
const SWAP_FAR := 0.15
const CUT_FAR := 0.6
const WASHED := 0.95
## Half a phone's width in halves of its height, with room.
const WIDE := 2.4
## A talk's own view of a pip: how high it looks, its angles, how much it shows, and the seconds it takes to get there and stays.
const TALK_AIM := 0.5
const TALK_VIEW := [20.0, 18.0, 2.4]
const TALK_GOES := 0.9
const TALK_STAYS := 1.2
## Where a pip's feet touch (m from its middle), so the gap between two planks is no hole.
const SOLES := [Vector3.ZERO, Vector3(0.06, 0.0, 0.0), Vector3(-0.06, 0.0, 0.0), Vector3(0.0, 0.0, 0.06), Vector3(0.0, 0.0, -0.06)]

var world: Node3D
## The talk's camera while there is one, the seconds that is left to look, what goes on after it, and each frame's view.
var _lens: Camera3D
var _look_left := 0.0
var _after: Callable
var _views: Array[Dictionary] = []
## When a foot of each character was last over nothing.
var _over_nothing := {}
## Where everybody and every model prop to be seen was a frame ago.
var _were := {}
var _ended := {}
var _still: Array = []
var _cells := {}
static var _outers := {}
static var _triangles := {}

func _init(of: Node3D) -> void:
	world = of
	var skip: Array = world.actors.values() + world.talkers.values()
	for mesh: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if ClipFaults._under_any(mesh, skip) or not _solid(mesh): continue
		var box := mesh.global_transform * mesh.get_aabb()
		# Rides along with the film's own things: a level's node a scene moves is looked up again each time.
		_still.append({"mesh": mesh, "box": box})
		for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for z in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
				var cell := Vector2i(x, z)
				if not _cells.has(cell): _cells[cell] = []
				_cells[cell].append(_still.size() - 1)

## Plays `data` from where the pips stand and says what goes through what: [{who, what, from, until, depth, at, spot}], seconds of
## the scene, metres of the level. `ended`: the pips stand where a turn ended, so what one of them is in there (the post of a
## goal it is on) is the play's doing, for as long as it stands there.
func play(data: Dictionary, snapshot: Dictionary, ended := false) -> Array:
	var player := EndingPlayer.new()
	world.add_child(player)
	player.set_process(false)
	_views = []
	_over_nothing = {}
	_were = {}
	_after = Callable()
	player.talk_due.connect(func(_id: String, over: Callable) -> void: _open_talk(player, over))
	if not player.start(world, data, snapshot): return [{"who": "the scene", "what": "nothing: it does not start", "from": 0.0, "until": 0.0, "depth": 0.0}]
	_ended = {}
	for role: String in (EndingScene.ROLES if ended else []): _ended[role] = player.compiled.actors[role].start
	data = EndingScene.whole(data)
	var touches: Array = data.get("touches", [])
	var found := {}
	var since := LOOK
	var frames := 0
	while player.playing and frames < 4000:
		frames += 1
		if since >= LOOK - 0.001 and not _after.is_valid():
			since = 0.0
			_look(player, data, touches, found)
		if not _after.is_valid(): _feet(player, found)
		player.advance(FRAME)
		_see(player, found)
		_leaps(player, found)
		_talk(player)
		if not player._hold.is_empty(): player.answer()
		since += FRAME
	if player.playing: player.stop()
	player.free()
	if is_instance_valid(_lens): _lens.free()
	return found.values()

## One line for a finding.
static func told(hit: Dictionary) -> String:
	if hit.what == FLASH: return "a view for one frame at %.2f s (%.2f of half the screen away)" % [hit.from, hit.depth]
	if hit.what == JUMP: return "%s jumps %.2f m in one frame at %.2f s (to %.2v, %.2v in the view)" % [hit.who, hit.depth, hit.from, hit.spot, hit.seen]
	if hit.what == NO_FLOOR: return "%s on no floor %.1f to %.1f s (%.2v)" % [hit.who, hit.from, hit.until, hit.spot]
	return "%s in %s %.1f to %.1f s (%d cm at %.1f s, %.2v)" % [hit.who, hit.what, hit.from, hit.until, roundi(hit.depth * 100.0), hit.get("at", 0.0), hit.get("spot", Vector3.ZERO)]

## A talk begins in the scene: its camera stands where the level's does and goes to the pips (presentation/talk/talk_shot.gd _to).
func _open_talk(player: Node, over: Callable) -> void:
	if not is_instance_valid(_lens):
		_lens = TalkCamera.new()
		world.add_child(_lens)
		_lens.set_process(false)
	_lens.cut(TalkCamera.of_ortho(world.camera))
	_lens.current = true
	_say(player, over)

func _say(player: Node, over: Callable) -> void:
	var at: Vector3 = (world.actors[player.slots.carrier] as Node3D).global_position
	_lens.go(TalkCamera.view(at + Vector3.UP * TALK_AIM, TALK_VIEW[0], TALK_VIEW[1], TALK_VIEW[2]), TALK_GOES)
	_after = over
	_look_left = TALK_STAYS

## A frame of the talk: it looks, has the scene's next picture drawn, and is over after the last.
func _talk(player: Node) -> void:
	if is_instance_valid(_lens): _lens._process(FRAME)
	if not _after.is_valid(): return
	_look_left -= FRAME
	if _look_left > 0.0: return
	var over := _after
	_after = Callable()
	if player.draws(): player.draw_picture(_say.bind(player, over))
	else: over.call()

## Notes a view that was there for one frame only.
func _see(player: Node, found: Dictionary) -> void:
	var camera := world.get_viewport().get_camera_3d()
	if camera == null: return
	var lens := camera == _lens
	var height: float = (world.actors[player.slots.carrier] as Node3D).global_position.y
	_views.append({"to": camera.global_transform.affine_inverse(), "half": tan(deg_to_rad(camera.fov) * 0.5) if lens else camera.size * 0.5, "near": lens, "t": player.t,
		"aim": _lens.now.aim if lens else TalkCamera.of_ortho(camera, height).aim, "tall": float(_lens.now.tall) if lens else camera.size, "basis": camera.global_basis})
	if _views.size() > 5: _views.remove_at(0)
	if _views.size() < 5: return
	var went: Array = range(4).map(func(index: int) -> float: return _apart(_views[index], _views[index + 1]))
	if went[1] < FLASH_FAR or went[2] < FLASH_FAR or went[0] * FLASH_SUDDEN > went[1] or went[3] * FLASH_SUDDEN > went[2]: return
	found[[FLASH, found.size()]] = {"who": FLASH, "what": FLASH, "from": _views[2].t, "until": _views[2].t, "depth": maxf(went[1], went[2])}

## Whether a view as wide as a phone's shows `spot` now, with a body's room round it.
func _in_view(spot: Vector3) -> bool:
	var seen := _on_screen(_views[-1], spot)
	return absf(seen.x) < WIDE and absf(seen.y) < 1.2

## Notes whoever is somewhere else than a frame ago, and each prop that takes the place of one like it from somewhere else.
func _leaps(player: Node, found: Dictionary) -> void:
	var now := {}
	for role: String in EndingScene.ROLES:
		var actor: Node3D = world.actors[player.slots[role]]
		if actor.is_visible_in_tree() and _alpha(player, role) > 0.5: now[role] = actor.global_position
	for id: String in player.compiled_specs:
		var node: Variant = player._placed.get(id, player._props.get(id))
		if not is_instance_valid(node) or not (node as Node3D).is_visible_in_tree(): continue
		if node.has_method("act") or player.compiled_specs[id].has("model"): now[id] = (node as Node3D).global_position
	var were := _were
	_were = now
	# A film inside a talk starts behind black.
	if were.is_empty() or player.t <= FRAME * 1.5: return
	if _views.size() > 1 and _apart(_views[-2], _views[-1]) > CUT_FAR: return
	var one_of := func(id: String) -> Array: return [player.compiled_specs.get(id, {}).get("model"), player.compiled_specs.get(id, {}).get("part")]
	for who: String in now:
		var far := 0.0
		if not _in_view(now[who]) and not (were.has(who) and _in_view(were[who])): continue
		if were.has(who):
			if not player.compiled_specs.get(who, {}).has("model"): far = now[who].distance_to(were[who])
			if far < JUMP_FAR: continue
		else:
			var gone: Array = were.keys().filter(func(id: String) -> bool: return not now.has(id) and one_of.call(id)[0] != null and one_of.call(id) == one_of.call(who))
			if gone.is_empty(): continue
			far = gone.map(func(id: String) -> float: return now[who].distance_to(were[id])).min()
			if far < SWAP_FAR: continue
		if float(EndingScene.state(player.compiled, player.t).screen.tint_alpha) > WASHED: return
		found[[JUMP, who, found.size()]] = {"who": who, "what": JUMP, "from": player.t, "until": player.t, "depth": far, "spot": now[who], "seen": _on_screen(_views[-1], now[who])}

## How far what one view shows is from where the other shows it, in halves of the screen's height.
static func _apart(one: Dictionary, other: Dictionary) -> float:
	var far := 0.0
	for view: Dictionary in [one, other]:
		for way: Vector3 in [Vector3.ZERO, view.basis.x * view.tall * 0.4, view.basis.y * view.tall * 0.4]:
			far = maxf(far, _on_screen(one, view.aim + way).distance_to(_on_screen(other, view.aim + way)))
	return far

static func _on_screen(view: Dictionary, point: Vector3) -> Vector2:
	var at: Vector3 = view.to * point
	return Vector2(at.x, at.y) / (float(view.half) * (maxf(-at.z, 0.01) if view.near else 1.0))

## Notes each pip that walks on nothing just now, and each character with nothing under a foot that is down.
func _feet(player: Node, found: Dictionary) -> void:
	for role: String in EndingScene.ROLES:
		var walk := _walk(player.compiled.actors[role].moves, player.t)
		if walk.is_empty(): continue
		var at := EndingScene.position_of(player.compiled, role, player.t)
		var along: float = (player.t - float(walk.at)) / float(walk.time)
		at.y -= float(walk.get("arc", 0.0)) * 4.0 * along * (1.0 - along)
		# A hop from stone to stone, from the crouch at one rim to the other's.
		if player._stone_hops.apply_probe(Vector2(at.x, at.z)) != Vector2.ZERO: continue
		if (_on_a_floor(at) or _on_a_top(player, world.to_global(at))) and [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK].all(func(side: Vector3) -> bool:
			var foot := at + side * FOOTING
			return _on_a_floor(foot, true) or _on_a_top(player, world.to_global(foot))): continue
		_note(player.t, role, {NO_FLOOR: {"depth": STEP_UP, "spot": world.to_global(at)}}, [], found)
	for id: String in player._placed:
		var node: Variant = player._placed[id]
		if not is_instance_valid(node) or not node.has_method("act") or not node.is_visible_in_tree() or not _down(player, id): continue
		for foot: Array in (node as Node3D).get_child(0).get_meta(ContactShadows.WALKS_META, []):
			var spot := (foot[0] as Node3D).global_transform * (foot[1] as Vector3)
			if spot.y > (node as Node3D).global_position.y + PLANTED or _on_a_floor(world.to_local(spot)) or _on_a_top(player, spot, node): continue
			# Over nothing for one frame it is on its way from one rung to the next.
			var before: float = _over_nothing.get(id, -INF)
			_over_nothing[id] = player.t
			if player.t - before > 0.0 and player.t - before < FRAME * 1.5: _note(player.t, id, {NO_FLOOR: {"depth": STEP_UP, "spot": spot}}, [], found)

## Whether character `id` stands or walks just now: it is in no leap and not afloat.
static func _down(player: Node, id: String) -> bool:
	if player.compiled_specs[id].has("floats"): return false
	for move: Dictionary in player.compiled.props[id].moves:
		if float(move.get("arc", 0.0)) > 0.0 and player.t >= float(move.at) and player.t <= float(move.at) + float(move.time): return false
	return true

## The leg somebody walks just now, {} for none.
static func _walk(moves: Array, t: float) -> Dictionary:
	var now := {}
	for move: Dictionary in moves:
		if float(move.at) <= t: now = move
	if now.is_empty() or t > float(now.at) + float(now.time) or float(now.time) <= 0.0: return {}
	return now if now.get("walk", false) or (not bool(now.carried) and str(now.ease) == "linear" and float(now.get("arc", 0.0)) <= 0.0) else {}

## Whether a floor to walk on is at `at`; `drawn`, or what is drawn of it past where a pip's middle may go, as steep as a ladder.
func _on_a_floor(at: Vector3, drawn := false) -> bool:
	var spot := Vector2(at.x, at.z) * 100.0
	return WalkReach.walkable(world.current_level).any(func(surface: Dictionary) -> bool:
		var r: Array = world.drawn_rect(surface) if drawn else surface.rect_cm
		return spot.x >= r[0] and spot.x <= r[2] and spot.y >= r[1] and spot.y <= r[3] and absf(WalkReach.height_at(surface, spot) / 100.0 - at.y) <= STEP_UP + (FOOTING if drawn else 0.0))

## `character`: who stands there, for somebody may stand on somebody else.
func _on_a_top(player: Node, at: Vector3, character: Node3D = null) -> bool:
	var up := Vector3.UP * STEP_UP
	var there := AABB(at - up, up * 2.0).grow(0.07)
	var tops: Array = _near(there, {}).map(func(each: Array) -> MeshInstance3D: return each[0])
	for node: Variant in player._props.values() + player._placed.values():
		if is_instance_valid(node) and node is Node3D and (not node.has_method("act") or character != null and node != character): tops.append_array(_parts(node, []).filter(_solid))
	return tops.any(func(mesh: MeshInstance3D) -> bool:
		if not (mesh.global_transform * mesh.get_aabb()).intersects(there): return false
		var shape := _shape(mesh.mesh)
		var into := mesh.global_transform.affine_inverse()
		return shape != null and SOLES.any(func(sole: Vector3) -> bool: return not shape.intersect_segment(into * (at + sole + up), into * (at + sole - up)).is_empty()))

func _look(player: Node, data: Dictionary, touches: Array, found: Dictionary) -> void:
	var bodies := {}
	for role: String in EndingScene.ROLES:
		var actor: Node3D = world.actors[player.slots[role]]
		if actor.is_visible_in_tree() and _alpha(player, role) > 0.5: bodies[role] = _parts(actor, PIP_PARTS)
	var things := {}
	for id: String in data.get("props", {}):
		var node: Variant = player._placed.get(id, player._props.get(id))
		if not is_instance_valid(node) or not (node as Node3D).is_visible_in_tree(): continue
		if node.has_method("act"): bodies[id] = _parts(node, [])
		else: things[id] = _parts(node, []).filter(_solid)
	for id: String in world.talkers:
		var talker: Node3D = world.talkers[id]
		if talker.is_visible_in_tree() and talker not in player._placed.values(): bodies[id] = _parts(talker, [])
	# Everything that is somewhere else now than where the level built it.
	var moved := {}
	for id: String in player._placed:
		if is_instance_valid(player._placed[id]):
			for mesh: MeshInstance3D in _parts(player._placed[id], []): moved[mesh] = id
	for who: String in bodies:
		var star := _star(bodies[who], FEET)
		if star.is_empty(): continue
		var hits := {}
		if not _left(player, who): _against(star, _near(star.box, moved), hits)
		for other: String in bodies:
			if other != who and not (_left(player, who) and _left(player, other)): _against(star, bodies[other].map(func(mesh: MeshInstance3D) -> Array: return [mesh, other]), hits)
		for id: String in things: _against(star, things[id].map(func(mesh: MeshInstance3D) -> Array: return [mesh, id]), hits)
		_note(player.t, who, hits, touches, found)
	for id: String in things:
		if things[id].is_empty() or not _goes(player, id): continue
		var star := _star(things[id], -INF)
		if star.is_empty() or star.box.size.length() < SMALL: continue
		var hits := {}
		_against(star, _near(star.box, moved), hits)
		# On its way from one to another it goes round them; in somebody's hands or on them it touches them.
		if _flies(player, id):
			for who: String in bodies: _against(star, bodies[who].map(func(mesh: MeshInstance3D) -> Array: return [mesh, who]), hits)
		_note(player.t, id, hits, touches, found)

## Whether the pip stands where the play left it.
func _left(player: Node, who: String) -> bool:
	return _ended.has(who) and EndingScene.position_of(player.compiled, who, player.t).distance_to(_ended[who]) < 0.02

func _alpha(player: Node, role: String) -> float:
	var now: Dictionary = EndingScene.state(player.compiled, player.t).actors[role]
	return 0.0 if bool(now.get("hidden", false)) else float(now.get("alpha", 1.0))

## Whether the scene moves the thing just now, or has somebody carry it.
func _goes(player: Node, id: String) -> bool:
	var moves: Array = player.compiled.props[id].moves
	return moves.any(func(move: Dictionary) -> bool: return player.t >= move.at and player.t <= move.at + move.time) or (not moves.is_empty() and player.t >= moves[-1].at and not str(moves[-1].get("follow", "")).is_empty())

## Whether the thing is in the middle of a move of its own.
func _flies(player: Node, id: String) -> bool:
	return player.compiled.props[id].moves.any(func(move: Dictionary) -> bool: return move.time > 0.0 and player.t >= move.at + move.time * 0.25 and player.t <= move.at + move.time * 0.75)

func _note(t: float, who: String, hits: Dictionary, touches: Array, found: Dictionary) -> void:
	for what: String in hits:
		if touches.any(func(pair: Array) -> bool: return _is(pair[0], who) and _is(pair[1], what) or _is(pair[0], what) and _is(pair[1], who)): continue
		# Two who stand in each other are one finding.
		if found.has([what, who]): continue
		var key := [who, what]
		if not found.has(key): found[key] = {"who": who, "what": what, "from": t, "until": t, "depth": 0.0}
		found[key].until = t
		if hits[what].depth > found[key].depth: found[key].merge({"depth": hits[what].depth, "at": t, "spot": world.to_local(hits[what].spot)}, true)

static func _is(named: String, id: String) -> bool:
	return named == id or named == "*" or named == "pips" and id in EndingScene.ROLES

## The meshes `node` is drawn with; `only` those under a node of one of these names, all with none.
static func _parts(node: Node3D, only: Array) -> Array:
	var all: Array = node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else [])
	return all.filter(func(mesh: MeshInstance3D) -> bool:
		if mesh.mesh == null or not mesh.is_visible_in_tree() or mesh.mesh is PlaneMesh or mesh.mesh is TorusMesh: return false
		if only.is_empty(): return not ClipFaults.SKIP_NAMES.any(func(word: String) -> bool: return str(mesh.name).contains(word))
		return str(mesh.name) in only or str(mesh.get_parent().name) in only)

## {from: its middle, ends: the outermost points of `meshes`, box}, in the world's space; {} for nothing over `feet`.
static func _star(meshes: Array, feet: float) -> Dictionary:
	var ends := PackedVector3Array()
	for mesh: MeshInstance3D in meshes: ends.append_array(mesh.global_transform * _outer(mesh.mesh))
	if ends.is_empty(): return {}
	var box := AABB(ends[0], Vector3.ZERO)
	for end: Vector3 in ends: box = box.expand(end)
	var low := box.position.y + feet
	var kept := PackedVector3Array()
	for end: Vector3 in ends:
		if end.y > low: kept.append(end)
	return {"from": box.get_center(), "ends": kept, "box": box}

## The furthest corners of a mesh each way, in its own space.
static func _outer(mesh: Mesh) -> PackedVector3Array:
	var id := mesh.get_instance_id()
	if _outers.has(id): return _outers[id]
	var found := PackedVector3Array()
	var corners := PackedVector3Array()
	for surface in mesh.get_surface_count(): corners.append_array(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var way := Vector3(x, y, z)
				if way == Vector3.ZERO or corners.is_empty(): continue
				var best := corners[0]
				for corner: Vector3 in corners:
					if corner.dot(way) > best.dot(way): best = corner
				if best not in found: found.append(best)
	_outers[id] = found
	return found

## The level's own solids by `box`, as [[mesh, what it is called]].
func _near(box: AABB, moved: Dictionary) -> Array:
	var near: Array = []
	var seen := {}
	for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
			for index: int in _cells.get(Vector2i(x, z), []):
				if seen.has(index): continue
				seen[index] = true
				var mesh: Variant = _still[index].mesh
				if (_still[index].box as AABB).intersects(box) and is_instance_valid(mesh) and mesh.is_visible_in_tree() and not moved.has(mesh): near.append([mesh, ""])
	return near

## Adds to `hits` {what: {"depth": the deepest the star is in it, "spot": the point of it that is}}.
func _against(star: Dictionary, solids: Array, hits: Dictionary) -> void:
	for each: Array in solids:
		var mesh: MeshInstance3D = each[0]
		if not (mesh.global_transform * mesh.get_aabb()).intersects(star.box): continue
		var shape := _shape(mesh.mesh)
		if shape == null: continue
		var into := mesh.global_transform.affine_inverse()
		var from: Vector3 = into * (star.from as Vector3)
		for end: Vector3 in star.ends:
			var hit := shape.intersect_segment(from, into * end)
			if hit.is_empty(): continue
			var depth: float = (mesh.global_transform * (hit.position as Vector3)).distance_to(end)
			if depth <= MARGIN: continue
			var what: String = each[1] if not str(each[1]).is_empty() else called(mesh)
			if not hits.has(what) or depth > hits[what].depth: hits[what] = {"depth": depth, "spot": end}

static func _shape(mesh: Mesh) -> TriangleMesh:
	var id := mesh.get_instance_id()
	if not _triangles.has(id): _triangles[id] = mesh.generate_triangle_mesh()
	return _triangles[id]

static func _solid(mesh: MeshInstance3D) -> bool:
	if mesh.mesh == null or not mesh.is_visible_in_tree(): return false
	if mesh.mesh is TorusMesh or mesh.mesh is QuadMesh or mesh.mesh is PlaneMesh or mesh.mesh is PointMesh or mesh.mesh is TextMesh: return false
	for word: String in ClipFaults.SKIP_NAMES:
		if str(mesh.name).contains(word) or str(mesh.get_parent().name).contains(word): return false
	var size := mesh.global_transform.basis.get_scale().abs() * mesh.get_aabb().size
	return minf(size.x, minf(size.y, size.z)) >= ClipFaults.FLAT and ClipFaults._opaque(mesh)

## What a piece of scenery is called: the kind of dressing it is part of, else the names it has in the level.
static func called(mesh: MeshInstance3D) -> String:
	var node: Node = mesh
	while node != null:
		if node.has_meta("dressing_spec"): return str(node.get_meta("dressing_spec").kind)
		node = node.get_parent()
	return ClipFaults._part(mesh.get_parent()) + "/" + ClipFaults._part(mesh)
