extends "res://presentation/journey_world.gd"
## Every space level's world (content/space/levels.gd): the journey world, with a planet and its moons behind it, small
## rocks and lost things floating round it, and the rocket and glass garden where the level puts them. Whatever a pip
## lands on gives a little. A level's dressing says how all of it looks under "space". Everything here is presentation.
const Models = preload("res://presentation/kit/models.gd")
const Kit = preload("res://content/space/kit.gd")
const Adrift = preload("res://content/space/adrift.gd")
const Paper = preload("res://presentation/kit/paper.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const FogMarshEnding = preload("res://content/endings/fog_marsh.gd")
const ROCKET := "res://assets/models/marsh_rocket.glb"
const ROCKET_SCALE := 0.3
const HOME := "res://assets/models/home_remodel.glb"
const PLANET := preload("res://presentation/kit/planet.gdshader")
const RING := preload("res://presentation/kit/planet_ring.gdshader")
const ROCK := {"rock": Color("8d86a3"), "rock_dark": Color("6d6787"), "moss": Color("7fa564")}
const BARE_ROCK := {"rock": Color("4f4a66"), "rock_dark": Color("3b3750"), "moss": Color("3b3750")}
const PAPER_PAGE := "res://presentation/kit/paper_page.gd"
## A stage opens on the whole of it for this long (s), and is seen whole again at its finish, from at least this many times the
## play view's height; the picture leaves this much air round it.
const OPENING := 3.4
const WHOLE_VIEW := 2.0
const WHOLE_AIR := 1.06
## The HUD's title, turns badge and timer lie over the top of the view: a pip's name tag stands at most HUD_TAG view heights
## above the middle and a bubble by the pips at most HUD_BUBBLE, both measured to HUD_NEAR (m) from the live pip.
const HUD_TAG := 0.25
const HUD_BUBBLE := 0.36
const HUD_NEAR := 4.5
## The most of a whole view's height under its middle that the floors take.
const WHOLE_UNDER := 0.47
## How far the planet slides against the camera: nearly not at all.
const PLANET_PARALLAX := 0.06
const PLANET_LOOK := {"at": [3.6, 1.35], "size": 2.05, "light": "e0a173", "dark": "b8657a", "bands": 5.0, "ring": "default"}
const MOONS := [{"at": [-6.9, 0.65], "size": 0.42, "light": "cfd6ea", "dark": "8f97bd"}, {"at": [-9.6, -0.35], "size": 0.17, "light": "a8d9c4", "dark": "5f8f9a", "bands": 3.0}]
## A landing's give: how deep (a share of the prop's height), how springy and how quickly it settles.
const GIVE := 0.10
const GIVE_RATE := 17.0
const GIVE_FADE := 5.0
## How far a drifting thing rocks (radians).
const TILT := 0.09
## A prop or a car in front of a pip fades like a floor does: looked for this far toward the camera (m), in front of these
## heights over the pip's feet. A shape thinner than SCREEN_THIN across both ways (a rope, a pole) hides nobody.
const SCREEN_REACH := 8.0
const SCREEN_AT := [0.3, 0.65]
const SCREEN_THIN := 0.15
## A solid prop at least this high (cm) could hide a pip, so it stays out of the folded scenery to fade on its own.
const SCREEN_TOP := 40
## A floor's deck is this thick (m): what hangs under it can fade while the deck itself stays solid.
const DECK_THICK := 0.3
## How fast the far landmark flies off once a last scene brings its near double (screen heights a second).
const FLY_OFF := 1.3

var _sky_far: Node3D
var _drifters: Array = []
var _springs: Dictionary = {}
## The dressing's own builds that carry an "id": held whole, so an ending can fly them out (struck).
var _named: Dictionary = {}
## {a raised floor: what the level built on it}: a pile that holds a floor up hides a pip as well as the floor does.
var _built_on: Dictionary = {}
## {a raised floor: whether its deck, not only what is under it, stands before a pip} and {a raised floor: how it is cut now}.
var _deck_hides: Dictionary = {}
var _cut: Dictionary = {}
## The props and cars that can fade ({"node", "meshes", "stops": the floors it is while ridden}) and which are faded.
var _screens: Array = []
var _screened: Dictionary = {}
var _quiet := false
var _solid_props: Dictionary = {}
var _sky_at := Vector3.ZERO
var _middle := 0.0
var _landmark_leaves := false
## Builds that come down or go up on their ropes as the goal lights: {"node", "from", "to" (m), "left" (the share of the way still to go), "waits"}.
var _flown: Array = []
## How far up out of sight they go, and how fast (the way left shrinks by this share a second).
const ALOFT := 7.0
const FLIES := 3.2

func show_stage(stage: Dictionary) -> void:
	if str(stage.get("id", "")) == displayed_stage_id: return
	_drifters.clear()
	_springs.clear()
	_solid_props.clear()
	_whole = {}
	_opening = false
	_free_cover()
	_flown.clear()
	_named.clear()
	_built_on.clear()
	_deck_hides.clear()
	_cut.clear()
	_screens.clear()
	_screened.clear()
	await super.show_stage(stage)
	_build_sky()
	_build_rocks()
	_build_drifters()
	_build_own()
	_build_ribbons()
	_build_sights(str(stage.get("id", "")))
	footprints.wet.clear()
	for prop: Node in terrain.find_children("Prop_*", "Node3D", true, false):
		var spec: Dictionary = prop.get_meta("dressing_spec", {})
		var wet := float(Sets.row(str(spec.get("kind", ""))).get("wet", 0.0))
		if wet > 0.0: footprints.wet.append({"at": (prop as Node3D).global_position, "radius": wet, "color": Color(str(spec.color))})
		if not spec.is_empty() and not spec.has("from") and not Kit.solid(spec).is_empty(): _solid_props["scenery-%s-%d-%d-" % [spec.kind, int(spec.at[0]), int(spec.at[1])]] = prop
		if _can_hide(spec): _screen(prop as Node3D, [])
	if new_pieces != null:
		for entry: Dictionary in new_pieces.platforms(): _screen(entry.piece.root, entry.stops)

static func _can_hide(spec: Dictionary) -> bool:
	return not spec.is_empty() and not spec.has("from") and Kit.solid(spec).any(func(circle: Array) -> bool: return circle.size() > 3 and int(circle[3]) >= SCREEN_TOP)

func _screen(node: Node3D, stops: Variant) -> void:
	_screens.append({"node": node, "stops": stops, "meshes": node.find_children("*", "MeshInstance3D", true, false)})

## Fades whatever prop or car stands between the camera and a pip, and brings it back once the pip is clear.
func _advance_screens() -> void:
	var toward := camera_from().normalized() * SCREEN_REACH
	for screen: Dictionary in _screens:
		var node: Variant = screen.node
		if not is_instance_valid(node): continue
		var hides := not _quiet and _hides_a_pip(screen, toward)
		if hides == _screened.has(node): continue
		if hides: _screened[node] = true
		else: _screened.erase(node)
		Cutaway.set_faded(node, hides)

func _hides_a_pip(screen: Dictionary, toward: Vector3) -> bool:
	for slot: String in actors:
		var actor: SpiritVisual = actors[slot]
		if not actor.visible or str(_floors.get(slot, "")) in screen.stops: continue
		# Its feet where it is drawn: mid jump its node stays down on what it is over, with its ring.
		var feet := actor.global_position + Vector3.UP * actor.hop_lift
		if feet.distance_squared_to((screen.node as Node3D).global_position) > SCREEN_REACH * SCREEN_REACH: continue
		for mesh: Variant in screen.meshes:
			if not is_instance_valid(mesh) or not (mesh as MeshInstance3D).is_visible_in_tree(): continue
			var box: AABB = (mesh as MeshInstance3D).global_transform * (mesh as MeshInstance3D).get_aabb()
			if maxf(box.size.x, box.size.z) < SCREEN_THIN or minf(box.size.x, box.size.z) < SCREEN_THIN and box.size.y < SCREEN_THIN: continue
			for over: float in SCREEN_AT:
				var from := feet + Vector3.UP * over
				if box.intersects_segment(from, from + toward): return true
	return false

## Every crossing at its own height: the shared deck builder lays each at the ground.
func _build_bridge(definition: Dictionary) -> void:
	var before := terrain.get_child_count()
	super._build_bridge(definition)
	for index in range(before, terrain.get_child_count()): (terrain.get_child(index) as Node3D).position.y += float(definition.get("height_cm", 0)) / 100.0

## Props that give stay out of the folded scenery, and so does all that drifts.
const GIVING := ["Prop_tree", "Prop_crate*", "Prop_b*", "Prop_moon_tree", "Prop_moss_puff", "Prop_cloud", "Drift*", "PaperCroc", "TentRow", "WetPaint", "PassingShade"]

func _static_keep() -> Array:
	var kept := super._static_keep()
	for named: String in GIVING: kept += terrain.find_children(named, "Node3D", true, false)
	for prop: Node in terrain.find_children("Prop_*", "Node3D", true, false):
		var spec: Dictionary = prop.get_meta("dressing_spec", {})
		if Sets.row(str(spec.get("kind", ""))).has("loose") or _can_hide(spec): kept.append(prop)
	# What a last scene may put away stays whole, or hiding it would hide nothing.
	for goal: RefCounted in goal_pieces.values(): kept += _goal_props(goal)
	return kept + _anchored()

## The dressing's props with a name of their own ("anchor"), one of `names` when given.
func _anchored(names: Array = []) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in terrain.find_children("*", "Node3D", true, false):
		var named := str(node.get_meta("dressing_spec", {}).get("anchor", ""))
		if not named.is_empty() and (names.is_empty() or named in names): found.append(node)
	return found

## The planet behind it all, and its moons, from the dressing's "space": {"planet", "moons"}.
func _build_sky() -> void:
	if is_instance_valid(_sky_far): _sky_far.queue_free()
	# A look with a sky of its own (content/dressing/skies.gd) brings its planets with it.
	if Look.preset(look_name()).has("vista"): return
	var sky: Dictionary = dressing.get("space", {})
	var planet: Dictionary = PLANET_LOOK.merged(sky.get("planet", {}), true)
	_sky_at = Vector3(planet.at[0], planet.at[1], -60.0)
	_middle = _bounds().get_center().x
	_sky_far = Node3D.new()
	_sky_far.name = "Planet"
	camera.add_child(_sky_far)
	_sky_far.position = _sky_at
	_ball(float(planet.size), Color(planet.light), Color(planet.dark), float(planet.bands), Vector3.ZERO)
	if not str(planet.ring).is_empty():
		var ring := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * float(planet.size) * 4.3
		ring.mesh = plane
		var look := ShaderMaterial.new()
		look.shader = RING
		if str(planet.ring) != "default": look.set_shader_parameter("tint", Color(planet.ring))
		ring.material_override = look
		ring.rotation = Vector3(0.42, 0.0, -0.32)
		_sky_far.add_child(ring)
	for moon: Dictionary in sky.get("moons", MOONS): _ball(float(moon.size), Color(moon.light), Color(moon.dark), float(moon.get("bands", 0.0)), Vector3(moon.at[0], moon.at[1], 0.0))

func _ball(radius: float, light: Color, dark: Color, bands: float, at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 64
	mesh.rings = 32
	ball.mesh = mesh
	var look := ShaderMaterial.new()
	look.shader = PLANET
	look.set_shader_parameter("light", light)
	look.set_shader_parameter("dark", dark)
	look.set_shader_parameter("bands", bands)
	ball.material_override = look
	ball.position = at
	ball.rotation.z = -0.32
	_sky_far.add_child(ball)

func _drifter(node: Node3D, at: Vector3, bob: float, turn: float, slide := Vector3.ZERO, tilt := TILT) -> void:
	node.position = at
	_drifters.append({"node": node, "at": at, "bob": bob, "turn": turn, "slide": slide, "tilt": tilt, "phase": float(_drifters.size()) * 1.7})

## Every floor of the stage, in metres across and in depth.
func _bounds() -> Rect2:
	var found := Rect2()
	for island: Dictionary in _ground():
		var r: Array = island.rect_cm
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
		found = rect if found.size == Vector2.ZERO else found.merge(rect)
	return Rect2(found.position / 100.0, found.size / 100.0)

func _ground() -> Array: return current_level.get("islands", [])

## A kit prop that is no part of the level's dressing: nothing places it, checks its footing or stands on it.
static func _loose(spec: Dictionary, parent: Node3D, height: float, lit: bool) -> Node3D:
	var prop := Props.build(spec, parent, height, lit)
	for name: String in ["dressing_kind", "dressing_spec"]:
		if prop != null and prop.has_meta(name): prop.remove_meta(name)
	return prop

## The small rocks round the floors (content/space/adrift.gd lays them out): those a pip can get to hold still under it, with
## grass and flowers. The rest drift, bare, dark and tumbled so none passes for ground.
func _build_rocks() -> void:
	var rocks: Array = _adrift().get("rocks", [])
	for index in range(rocks.size()):
		var rock: Array = rocks[index]
		var held := int(rock[4]) == 1
		var size := float(rock[3]) / 100.0
		var holder := Node3D.new()
		holder.name = "DriftRock%d" % index
		terrain.add_child(holder)
		var stone := Models.moving(HOME, "crag_mid" if index % 3 else "crag_small", ROCK if held else BARE_ROCK, holder)
		stone.scale = Vector3.ONE * size * (1.0 if index % 3 or not held else 1.5)
		stone.rotation = Vector3(0.0 if held else 2.4, float(index) * 1.3, 0.0 if held else 0.6)
		if held and index % 4 == 2: _loose({"kind": "flowers", "at": [0, 0], "size": 0.6}, holder, 0.03 * size, true)
		var at := Vector3(float(rock[0]), float(rock[1]) - float(rock[3]) * Adrift.ROCK_TOP / 100.0, float(rock[2])) / 100.0
		if held: _hold(holder, at)
		else: _drifter(holder, at, 0.09, 0.03 if index % 2 else -0.03)

## Where the rocks and lost things are on this stage and which hold still, as the level's own solids have them (content/space/adrift.gd lay()).
func _adrift() -> Dictionary: return _shown_stage.get("adrift", {})

## What a pip can stand on out there stays where it is, and fades like a prop when it hides one.
func _hold(node: Node3D, at: Vector3) -> void:
	node.position = at
	_screen(node, [])

## Lost things drifting by, from the dressing's "space" {"drift": [{"props": [specs], "at": [x, height, z] m, "bob", "turn",
## "slide": [x, z] m a second, "tilt": how far it rocks (radians, 0 for what lies still)}]}. One a pip can get to holds still, beside a floor.
## A broad one that drifts is drawn small and never slides back towards the floors (Adrift.broad), unless lay() left it as
## given.
func _build_drifters() -> void:
	var things: Array = Adrift.lost(dressing, _ground())
	for index in range(_adrift().get("things", []).size()):
		var lost: Dictionary = things[index]
		var root := Node3D.new()
		root.name = "DriftThing%d" % index
		terrain.add_child(root)
		for spec: Dictionary in lost.props: _loose(spec.merged({"whole": true}), root, float(spec.get("up", 0.0)), true)
		_lively.append_array(Lively.found(root))
		var slide: Array = lost.get("slide", [0.0, 0.0])
		var place: Array = _adrift().things[index]
		var at := Vector3(place[0], place[1], place[2]) / 100.0
		if place[3] == 1: _hold(root, at)
		else:
			var small: bool = place[3] == 0 and Adrift.broad(lost)
			if small: root.scale = Vector3.ONE * Adrift.SMALL
			_drifter(root, at, float(lost.get("bob", 0.12)), float(lost.get("turn", 0.06)), Vector3.ZERO if small else Vector3(slide[0], 0.0, slide[1]), float(lost.get("tilt", TILT)))

## Things piled up where no pip stands, like the furniture that holds a floor up: the dressing's "space" {"stacks": {stage or "*":
## [{props as in a dressing, "at" from the stack's foot, "up" m}, ...], "at": [x, height, z] m, "rot"}, ...]}}.
func _build_stacks() -> void:
	var stacks: Dictionary = dressing.get("space", {}).get("stacks", {})
	for stack: Dictionary in stacks.get("*", []) + stacks.get(_dressing_stage_id(), []):
		var root := Node3D.new()
		root.name = "Stack"
		terrain.add_child(root)
		root.position = Vector3(stack.at[0], stack.at[1], stack.at[2])
		root.rotation.y = deg_to_rad(float(stack.get("rot", 0.0)))
		for spec: Dictionary in stack.props:
			var holder := Node3D.new()
			root.add_child(holder)
			var lean: Array = spec.get("lean", [0, 0, 0])
			holder.position = Vector3(float(spec.at[0]) / 100.0, float(spec.get("up", 0.0)), float(spec.at[1]) / 100.0)
			holder.rotation_degrees = Vector3(lean[0], lean[1], lean[2])
			_loose(spec.merged({"at": [0, 0]}, true), holder, 0.0, true)

## The big things a level's stages stand before, from the dressing's "space": {"sights": {stage id: [{"kind", ...}]}}: each kind
## a kit script that builds from its spec and follows the stage (present, advance, flinch).
const SIGHTS := {"paper_croc": "res://presentation/kit/paper_croc.gd", "loose_page": PAPER_PAGE, "tent_row": "res://presentation/kit/tent_row.gd", "wet_paint": "res://presentation/kit/wet_paint.gd", "passing_shade": "res://presentation/kit/passing_shade.gd"}
var _sights: Array[RefCounted] = []
var _sight_names: Array[String] = []
## How a sight sounds (soundscape play_fixed_cue), given by the screen that plays the level.
var play_cue := Callable()
func _build_sights(stage_id: String) -> void:
	_sights.clear()
	_sight_names.clear()
	for spec: Dictionary in dressing.get("space", {}).get("sights", {}).get(stage_id, []): _sights.append(LazyScripts.fetch(SIGHTS[str(spec.kind)]).build(spec, terrain))
	for spec: Dictionary in dressing.get("space", {}).get("sights", {}).get(stage_id, []): _sight_names.append(str(spec.get("anchor", "")))

# --- the whole stage in view -----------------------------------------------------

var _opened := ""
var _opening := false
var _cover: RefCounted
var _whole := {}

## The middle and the height of a view that holds every floor of the stage and its sights; the dressing's "space": {"whole": {stage
## id: [floors]}} names the ones a stage is played on, where others stand by.
func _whole_view() -> Dictionary:
	if not _whole.is_empty(): return _whole
	var facing := Basis.looking_at(-camera_from(), Vector3.UP)
	var seen := Rect2()
	var any := false
	var spots: Array[Vector3] = []
	var played: Array = dressing.get("space", {}).get("whole", {}).get(displayed_stage_id, [])
	for island: Dictionary in _ground():
		if not played.is_empty() and str(island.id) not in played: continue
		var r: Array = island.rect_cm
		for x: int in [r[0], r[2]]:
			for z: int in [r[1], r[3]]: spots.append(Vector3(x, float(island.height_cm), z) / 100.0)
	for sight: RefCounted in _sights:
		if sight.has_method("corners"): spots.append_array(sight.corners())
	for spot: Vector3 in spots:
		var at := Vector2(spot.dot(facing.x), spot.dot(facing.y))
		seen = seen.expand(at) if any else Rect2(at, Vector2.ZERO)
		any = true
	if not any: return {"center": Vector3.ZERO, "size": super._scroll_done_size()}
	var view := get_viewport().get_visible_rect().size
	var middle := seen.get_center()
	var size := maxf(maxf(seen.size.y, seen.size.x * view.y / maxf(view.x, 1.0)) * WHOLE_AIR, super._scroll_size() * WHOLE_VIEW)
	var top := -INF
	for actor: Node3D in actors.values():
		if actor.visible: top = maxf(top, (actor.position + Vector3.UP * Badges.ANCHOR_Y).dot(facing.y))
	size = maxf(size, (top - seen.position.y) / (HUD_TAG + WHOLE_UNDER))
	middle.y = maxf(middle.y, top - HUD_TAG * size)
	_whole = {"center": facing.x * middle.x + facing.y * middle.y, "size": size}
	return _whole

## The follow view moves up only as far as the HUD needs: the name tags and the bubbles by the live pip stay under it.
func _follow_frame() -> Array:
	var frame := super._follow_frame()
	if _completion_view or _wide() or not actors.has(_camera_slot(_active_player)): return frame
	var up := Basis.looking_at(-camera_from(), Vector3.UP).y
	var center: Vector3 = frame[0]
	var size: float = frame[1]
	var feet: Vector3 = actors[_camera_slot(_active_player)].position
	var over := 0.0
	for actor: Node3D in actors.values():
		if actor.visible and actor.position.distance_to(feet) <= HUD_NEAR: over = maxf(over, (actor.position + Vector3.UP * Badges.ANCHOR_Y - center).dot(up) - HUD_TAG * size)
	for bubble: LabelBubble in _bubbles:
		if not is_instance_valid(bubble) or not bubble.visible: continue
		if to_local((bubble.get_parent() as Node3D).to_global(bubble.anchor)).distance_to(feet) > HUD_NEAR: continue
		over = maxf(over, -bubble.plane_rect(true).position.y - to_global(center).dot(up) - HUD_BUBBLE * size)
	# The live pip itself never leaves by the bottom.
	over = minf(over, maxf((feet - center).dot(up) + KEEP_BELOW * size, 0.0))
	return [center + up * over, size]

## A floor fades only while it stands between the camera and a pip: the camera looks in low from the front, so a pip before a
## tall floor has nothing over it, even within PIP_ROOM of its near edge (the other worlds keep the kit's wider rule).
const PIP_ROOM := 0.35
func _should_cutaway(raised: Node3D, state: Dictionary) -> bool:
	if not super._should_cutaway(raised, state): return false
	var r: Array = raised.get_meta("bounds")
	var deck := AABB(Vector3(float(r[0]) / 100.0, raised.position.y - DECK_THICK, float(r[1]) / 100.0), Vector3(float(r[2] - r[0]) / 100.0, DECK_THICK, float(r[3] - r[1]) / 100.0))
	var found := false
	_deck_hides[raised] = false
	var body := AABB(Vector3(float(r[0]) / 100.0, raised.position.y - 60.0, float(r[1]) / 100.0), Vector3(float(r[2] - r[0]) / 100.0, 60.0, float(r[3] - r[1]) / 100.0)).grow(PIP_ROOM)
	for slot: String in state.players:
		if slot != str(state.active_slot) and not _completion_view: continue
		var player: Dictionary = state.players[slot]
		var at := Vector3(float(player.x), float(player.height), float(player.z)) / 100.0
		if at.z >= float(r[3]) / 100.0: continue
		if at.y >= raised.position.y - 0.5 or not body.intersects_segment(at, at + camera_from().normalized() * 60.0): continue
		found = true
		var chest := at + Vector3.UP * float(SCREEN_AT[0])
		if deck.intersects_segment(chest, chest + camera_from().normalized() * 60.0): _deck_hides[raised] = true
	return found

## A raised floor's deck stays solid while only what is under it stands before the pip, so a floor still to be reached
## never turns to glass for the cliff below it.
func _set_cutaway(node: Node, faded: bool) -> void:
	if node not in _upper_islands:
		super._set_cutaway(node, faded)
		return
	var how := 0 if not faded else (2 if _deck_hides.get(node, false) else 1)
	if int(_cut.get(node, 0)) == how: return
	_cut[node] = how
	for root: Node3D in [node] + _built_on.get(node, []):
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var under := (node as Node3D).to_local(mesh.global_transform * mesh.get_aabb().get_center()).y < -0.1
			super._set_cutaway(mesh, how == 2 or (how == 1 and under))

## A stage's first glance shows the whole of it, its "opening" page turning over to uncover it; later turns glance at the goal.
func glance_at_goal() -> float:
	if reduced_motion or _opened == displayed_stage_id or not _uses_scrolling_camera() or not is_instance_valid(camera): return super.glance_at_goal()
	_opened = displayed_stage_id
	_opening = true
	_whole = {}
	_glance_left = OPENING + GLANCE_BACK
	_follow_center = _whole_view().center
	_follow_size = _whole_view().size
	var pages: Dictionary = dressing.get("space", {}).get("opening", {})
	if pages.has(displayed_stage_id):
		var top := 0.0
		for island: Dictionary in _ground(): top = maxf(top, float(island.height_cm) / 100.0)
		_cover = LazyScripts.fetch(PAPER_PAGE).turn(_bounds().grow(0.5), top + 0.4, Color(str(pages[displayed_stage_id])), terrain)
	for sight: RefCounted in _sights:
		if sight.has_method("rise"): sight.rise(play_cue)
	_frame_camera()
	return _glance_left

func end_glance() -> void:
	super.end_glance()
	_end_opening()

func _end_opening() -> void:
	_opening = false
	if _cover != null and _follow_size > super._scroll_size() * 1.15: return
	_free_cover()

func _free_cover() -> void:
	if _cover != null and is_instance_valid(_cover.root): _cover.root.queue_free()
	_cover = null

## On what floats beside the floors, and out past them all, the pip has the view come after it: the further from the nearest floor
## it is, the nearer to the middle.
const OUT_PULL := 1.2
## Whether the live pip last stood on what floats: so till it comes down on something else.
var _on_adrift := false
func _present_follow(state: Dictionary, immediate: bool) -> void:
	var on := str(state.players.get(_camera_slot(str(state.get("active_slot", _active_player))), {}).get("surface_id", ""))
	if not on.is_empty() and on != "on:p0" and on != "on:p1": _on_adrift = Adrift.is_adrift(on.trim_prefix("on:"))
	super._present_follow(state, immediate)

func _follow_limits() -> Array[Vector2]:
	var limits := super._follow_limits()
	var floors := _floors_rect()
	var at := _focus_point()
	var inset: Array = _follow_data().get("inset", [3.0, 1.5])
	if not _on_adrift and floors.has_point(Vector2(at.x, at.z)): return limits
	var out := 100.0
	for island: Dictionary in _ground():
		var r: Array = island.rect_cm
		out = minf(out, maxf(maxf(float(r[0]) / 100.0 - at.x, at.x - float(r[2]) / 100.0), maxf(float(r[1]) / 100.0 - at.z, at.z - float(r[3]) / 100.0)))
	for axis in range(2):
		var here := at.x if axis == 0 else at.z
		var off := maxf(float(inset[axis]) - maxf(out, 0.0) * OUT_PULL, 0.0)
		limits[0][axis] = minf(limits[0][axis], here + off)
		limits[1][axis] = maxf(limits[1][axis], here - off)
	return limits

func _wide() -> bool: return _completion_view or (_opening and _glance_left > GLANCE_BACK)

## Over a finished stage a level that follows both ways keeps the spirits' own depth, no further back than its floors.
func _done_depth() -> float:
	if str(_follow_data().get("axes", "x")) != "xz": return super._done_depth()
	var deep := 0.0
	for actor: Node3D in actors.values(): deep += actor.position.z / actors.size()
	return clampf(deep, minf(_follow_limits()[0].y, 0.0), 0.0)

func _camera_center() -> Vector3:
	return _whole_view().center if _wide() else super._camera_center()

func _scroll_size() -> float:
	return float(_whole_view().size) if _wide() else super._scroll_size()

func _scroll_done_size() -> float: return float(_whole_view().size)

func _advance_camera(delta: float) -> void:
	super._advance_camera(delta)
	# The turned page stays until the view has left it.
	if (_opening or _cover != null) and _glance_left <= 0.0: _end_opening()

func _advance_sights(delta: float) -> void:
	if _cover != null: _cover.turn_on(delta)
	if _sights.is_empty(): return
	var pips := PackedVector3Array()
	for actor: SpiritVisual in actors.values():
		if actor.visible: pips.append(actor.global_position)
	for sight: RefCounted in _sights: sight.advance(delta, time, pips, reduced_motion)

## The ribbons that join a "ribbon_reel" to what it turns, from the dressing's "space": {"ribbons": [{"control": a control of
## the stage, "points": [[x, height, z] cm, ...]}]}: one flat band along the points. A ribbon is its control's link, so no pipe
## is laid for it.
const RIBBON_WIDE := 0.15
func _ribbons() -> Array:
	var here: Array = _shown_stage.get("controls", []).map(func(control: Dictionary) -> String: return str(control.id))
	return dressing.get("space", {}).get("ribbons", []).filter(func(ribbon: Dictionary) -> bool: return str(ribbon.control) in here)

func shown_links() -> Array:
	return _ribbons().map(func(ribbon: Dictionary) -> Array: return [str(ribbon.control), ""])

func _build_ribbons() -> void:
	for ribbon: Dictionary in _ribbons():
		var paper := Paper.new()
		var points: Array = ribbon.points.map(func(point: Array) -> Vector3: return Vector3(point[0], point[1], point[2]) / 100.0)
		paper.band(points, RIBBON_WIDE, Color(str(ribbon.get("color", "d8453e"))), Color(str(ribbon.get("stitch", "f4a08e"))))
		paper.done(terrain, "Ribbon")

## What the level stands or hangs itself, on a floor or off its edge, from the dressing's "space" {"builds": [{"kind", "at" [x, z] cm,
## "surface", "y" cm over it, "size"}]}: the rocket, the glasshouse, or any kind of a space set (content/space/sets.gd). "drops" names
## a stage: its goal lights and the thing is let down on its ropes, to hang there in every later stage. "lifts" names the one that takes it up.
## An "id" lets the level's ending fly it out (services/ending_scene.gd "strikes").
func _build_own() -> void:
	_build_stacks()
	for spec: Dictionary in dressing.get("space", {}).get("builds", []):
		var up := spec.has("lifts")
		var due := _stage_index(str(spec.get("lifts", spec.get("drops", "")))) - _stage_index(displayed_stage_id) if up or spec.has("drops") else -1
		if (due < 0 and up) or (due > 0 and not up): continue
		var top := NAN
		for island: Dictionary in _ground():
			if str(island.id) == str(spec.surface): top = float(island.height_cm + int(spec.get("y", 0))) / 100.0
		# Its floor is not on this stage.
		if is_nan(top): continue
		var root := Node3D.new()
		root.name = str(spec.kind).to_pascal_case()
		terrain.add_child(root)
		root.position = Vector3(float(spec.at[0]) / 100.0, top, float(spec.at[1]) / 100.0)
		match str(spec.kind):
			"rocket":
				root.scale = Vector3.ONE * float(spec.get("size", 1.0))
				_build_rocket(root)
			"glasshouse":
				root.scale = Vector3.ONE * float(spec.get("size", 1.0))
				_build_glasshouse(root)
			_:
				var prop := _loose(spec.merged({"at": [0, 0], "y": 0, "whole": true}, true), root, 0.0, true)
				if prop != null: _lively.append_array(Lively.found(prop))
				if SpaceSet.row(str(spec.kind)).has("airy"): root.set_meta("airy", true)
		if spec.has("id"): _named[str(spec.id)] = root
		var floor_node: Variant = _surface_nodes.get(str(spec.surface))
		if floor_node in _upper_islands and not root.has_meta("airy"): _built_on.get_or_add(floor_node, []).append(root)
		if due != 0: continue
		_flown.append({"node": root, "from": top if up else top + ALOFT, "to": top + ALOFT if up else top, "left": 1.0, "waits": true})
		root.position.y = _flown[-1].from

## What an ending flies out of the way: the nodes drawing each of these items, goals, pads, lift stops and named builds.
func struck(ids: Array) -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for id: String in ids:
		var drawn: Array = new_pieces.whole(id) if new_pieces != null else []
		if _item_pieces.has(id): drawn = [_item_pieces[id].root]
		elif goal_pieces.has(id): drawn = _goal_props(goal_pieces[id])
		elif pad_pieces.has(id): drawn = [pad_pieces[id].root]
		elif _named.has(id): drawn = [_named[id]]
		for node: Variant in drawn:
			if is_instance_valid(node) and node is Node3D and not nodes.has(node): nodes.append(node)
	return nodes

## What stands behind a goal's plate: its set's model and its sign.
func _goal_props(goal: RefCounted) -> Array:
	return ["SetGoalModel", "GoalNeedSign"].map(func(named: String) -> Node: return goal.root.get_node_or_null(named)).filter(func(node: Variant) -> bool: return node != null)

func _stage_index(id: String) -> int:
	var stages: Array = chapter_definition.get("stages", [])
	for index in range(stages.size()):
		if str(stages[index].id) == id: return index
	return 0

func _build_rocket(holder: Node3D) -> void:
	var root := Node3D.new()
	holder.add_child(root)
	root.position.y = -0.06
	root.scale = Vector3.ONE * ROCKET_SCALE
	var colors: Dictionary = {}
	for slot: String in FogMarshEnding.COLORS: colors[slot] = Color(FogMarshEnding.COLORS[slot])
	colors.merge({"hull": Color("efe6d2"), "nose": Color("c4574a"), "teal": Color("c4574a"), "grime": Color("d8cdb4"), "board": Color("d8cdb4"), "patch": Color("e8c47a"), "moss": Color("d8cdb4"),
		"glass": {"color": Color("ffe0a0"), "glow": Color("f2a94e"), "energy": 1.2}}, true)
	for part: String in ["rocket_body", "rocket_fins", "rocket_ports", "rocket_window", "rocket_door"]:
		var node := Models.still(ROCKET, part, colors, root)
		node.transform = Models.transform(ROCKET, part)

func _build_glasshouse(root: Node3D) -> void:
	Primitives.mesh_node(Primitives.cylinder_mesh(0.55, 0.12, 0.53, 32), Primitives.shared_material(Color("c9b79a")), Vector3(0, 0.06, 0), root)
	Primitives.mesh_node(Primitives.cylinder_mesh(0.49, 0.03, 0.49, 32), Primitives.shared_material(Color("6f5440")), Vector3(0, 0.125, 0), root)
	_loose({"kind": "fern", "at": [-16, 4], "size": 0.9, "pot": false}, root, 0.13, true)
	_loose({"kind": "flowers", "at": [12, 10], "size": 0.55}, root, 0.13, true)
	_loose({"kind": "tree", "at": [6, -10], "size": 0.3}, root, 0.13, true)
	var dome := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.52
	mesh.height = 0.58
	mesh.is_hemisphere = true
	mesh.radial_segments = 32
	mesh.rings = 10
	dome.mesh = mesh
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.78, 0.93, 0.95, 0.34)
	look.roughness = 0.1
	dome.material_override = look
	dome.position.y = 0.12
	root.add_child(dome)
	for turn in range(4):
		var rib := MeshInstance3D.new()
		var arc := TorusMesh.new()
		arc.inner_radius = 0.515
		arc.outer_radius = 0.535
		rib.mesh = arc
		rib.material_override = Primitives.shared_material(Color("efe2c4"))
		rib.rotation = Vector3(PI * 0.5, turn * PI * 0.25, 0)
		rib.position.y = 0.12
		root.add_child(rib)

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state, immediate)
	for sight: RefCounted in _sights:
		sight.present(bool(state.get("complete", false)), immediate)
		if not immediate and state.get("events", []).any(func(event: Variant) -> bool: return str(event).begins_with("selector:")) and sight.has_method("flinch"): sight.flinch()
	if far_sky != null: far_sky.win(bool(state.get("complete", false)), immediate or reduced_motion)
	for flown: Dictionary in _flown:
		flown.waits = not GoalPiece.lit(state)
		if not immediate and not reduced_motion: continue
		flown.left = 1.0 if flown.waits else 0.0
		flown.node.position.y = lerpf(float(flown.to), float(flown.from), float(flown.left))
	for event: Variant in state.get("events", []):
		if not str(event).begins_with("landed:"): continue
		var on := str(state.players[str(event).get_slice(":", 1)].surface_id)
		for prefix: String in _solid_props:
			if on.begins_with("on:" + prefix): _springs[prefix] = 0.0

## What eyes on the far landmark follow: the level's own item, else a pip.
func _eye_catcher() -> Variant:
	for piece: RefCounted in _item_pieces.values(): return piece.root.global_position
	for actor: Node3D in actors.values(): return actor.global_position
	return null

func _process(delta: float) -> void:
	super._process(delta)
	if is_instance_valid(_sky_far) and is_instance_valid(camera): _sky_far.position = _sky_at - Vector3(camera.global_position.x - _middle - 6.0, 0, 0) * PLANET_PARALLAX

## The big things a last scene ("hides", services/ending_scene.gd) puts away by name while its own double moves: a sight
## by its "anchor", a prop by its own, "goal" for the goal's piece, a platform by its id, and "landmark", which flies off across the far sky
## instead of going at once.
func ending_hides(names: Array) -> Array[Node3D]:
	# The second prop of a kind has no "Prop_" name for the player to find it by.
	var found: Array[Node3D] = []
	if not names.is_empty(): found = _anchored(names)
	for index in range(_sights.size()):
		if _sight_names[index] not in names: continue
		var canvas: Variant = _sights[index].get("canvas")
		found.append(canvas if canvas is Node3D else _sights[index].root)
	if "goal" in names:
		for piece: RefCounted in goal_pieces.values(): found.append(piece.root)
		if _goal_piece != null and _goal_piece.root not in found: found.append(_goal_piece.root)
	if new_pieces != null:
		for entry: Dictionary in new_pieces.platforms():
			if entry.id in names: found.append_array(entry.piece.moving_parts())
	_landmark_leaves = "landmark" in names
	return found

func set_ending_quiet(quiet: bool, all := false) -> void:
	super.set_ending_quiet(quiet, all)
	# A last scene's camera looks from elsewhere: nothing stays faded under it.
	_quiet = quiet
	if quiet: _advance_screens()
	if quiet:
		if far_sky != null: far_sky.send_off()
		return
	_landmark_leaves = false
	if far_sky != null: far_sky.gone = 0.0

## A last scene's origin: one the level names itself, in the dressing's "space": {"anchors": {name: [x, height, z] m}},
## else the middle of the floor called `anchor_name`, at its height.
func ending_anchor(anchor_name: String) -> Variant:
	var spot: Array = dressing.get("space", {}).get("anchors", {}).get(anchor_name, [])
	if spot.size() == 3: return to_local(terrain.to_global(Vector3(spot[0], spot[1], spot[2])))
	for island: Dictionary in _ground():
		if str(island.id) == anchor_name: return to_local(terrain.to_global(Vector3(float(island.rect_cm[0] + island.rect_cm[2]) * 0.005, float(island.height_cm) * 0.01, float(island.rect_cm[1] + island.rect_cm[3]) * 0.005)))
	return super.ending_anchor(anchor_name)

func _advance_ambient(delta: float) -> void:
	if _landmark_leaves and far_sky != null: far_sky.gone += delta * FLY_OFF
	super._advance_ambient(delta)
	_advance_sights(delta)
	_advance_screens()
	if far_sky != null: far_sky.look_at_spot(_eye_catcher())
	var clock := 0.0 if reduced_motion else time
	for drifter: Dictionary in _drifters:
		if not is_instance_valid(drifter.node): continue
		var beat: float = clock * 0.55 + drifter.phase
		drifter.node.position = drifter.at + Vector3(0, sin(beat) * drifter.bob, 0) + drifter.slide * (fposmod(clock + 20.0, 90.0) - 20.0)
		drifter.node.rotation = Vector3(sin(beat * 0.7) * drifter.tilt, clock * drifter.turn, cos(beat * 0.6) * drifter.tilt)
	for flown: Dictionary in _flown:
		if flown.waits or flown.left <= 0.0 or not is_instance_valid(flown.node): continue
		if flown.left == 1.0: Soundscape.play_on(get_parent(), "rope_creak")
		flown.left = maxf(float(flown.left) - (0.06 + float(flown.left) * FLIES) * delta, 0.0)
		flown.node.position.y = lerpf(float(flown.to), float(flown.from), float(flown.left))
		if flown.left == 0.0 and flown.to < flown.from: Soundscape.play_on(get_parent(), "ending_stamp")
	for prefix: String in _springs.keys():
		_springs[prefix] = float(_springs[prefix]) + delta
		var age: float = _springs[prefix]
		var give := 0.0 if reduced_motion else sin(age * GIVE_RATE) * exp(-age * GIVE_FADE) * GIVE
		_solid_props[prefix].scale = Vector3(1.0 + give * 0.5, 1.0 - give, 1.0 + give * 0.5)
		if age > 1.2:
			_solid_props[prefix].scale = Vector3.ONE
			_springs.erase(prefix)
