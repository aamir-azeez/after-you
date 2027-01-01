extends SceneTree
## Home's keepsakes on the islands (presentation/home_keepsake_layer.gd): one
## per chapter card, each on its own island or isle, off the spirits' start
## spots and clear of the trees and each other, the Home islands' ones in the
## opening view clear of the header and the card, the isles' ones a pan from
## the card away; the isles and their plank bridges; still parts folded and
## moving parts kept within budget; a burst of changes rebuilt once; taps,
## repeat taps, Reduce motion, leaving Home mid tap and Explore walk ups;
## triggers, rides and stays in Explore, the Rolling Rail's low dip walked
## round, and everything settling back to rest; the card's lines, marks and
## count; the Home bridge in Explore.
const BackLayers = preload("res://presentation/back_layers.gd")
const World = preload("res://presentation/island_world.gd")
const Stage = preload("res://presentation/home_stage.gd")
const Layer = preload("res://presentation/home_keepsake_layer.gd")
const Registry = preload("res://services/chapter_registry.gd")
const States = preload("res://services/home_keepsake_states.gd")
const Card = preload("res://presentation/keepsakes/keepsake_card.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Main = preload("res://main.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const HardMode = preload("res://services/hard_mode.gd")
const Isles = preload("res://presentation/keepsakes/home_isles.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const Reach = preload("res://tests/keepsake_reach.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const SPIRIT_HEIGHT := 1.15
## The Home islands' trees along their back edges (x, at z -2.87 to -2.37).
const TREE_XS := [2.95, 4.45, -4.65, -3.15]
## The water a keepsake pours or rocks (services/sound_cues.gd), heard beside its beats.
const WATER_CUES := ["drip", "slosh"]
## Every beat earned: a keepsake that strikes several kit bells in a beat
## (kit/pieces/bell.gd) sounds each at its strike, the n-th bell one pitch
## step on, and the Bell Arch's seed plops back into each bowl: its cues as [cue, variant], in time order.
const BELLS_HEARD := {
	"first-steps": [["bell_rung", 0], ["bell_rung", 1], ["bowl_plop", 0], ["bowl_plop", 1], ["lift_ready", 0], ["small_chime", 0], ["small_chime", 1], ["island_bloomed", 0]],
}
## Every beat earned: each water keepsake's water as [cue, variant], in time order.
const WATER_HEARD := {
	"turn-of-the-tide": [["slosh", 0]],
	"the-wishing-well": [["drip", 0], ["drip", 1], ["drip", 2], ["drip", 3], ["drip", 4]],
	"the-falls": [["slosh", 0]],
}
## The keepsakes test_keepsake_props.gd lets take longer (its LONG_TAPS).
const LONG_TAPS := ["rolling-home", "relay-isles", "the-falls", "turn-of-the-tide"]
var checks := 0
var failures := 0
var box_heights := {}

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	await _check_states_and_updates()
	await _check_layout_clearance()
	await _check_isles()
	await _check_fold()
	await _check_triggers()
	await _check_tap()
	await _check_play()
	await _check_explore()
	await _check_bump()
	await _check_base_walk()
	await _check_lighthouse_walk()
	_check_ride_route()
	await _check_explore_rides()
	await _check_rail_dip()
	await _check_explore_roam()
	await _check_rail_face()
	await _check_explore_bridge()
	await _check_explore_arrows()
	for size: Vector2i in [Vector2i(1560, 720), Vector2i(1280, 720), Vector2i(1600, 720)]:
		for state: String in ["none", "few", "pair", "all"]:
			await _box_state(size, state)
		var heights: Array = box_heights.values()
		_check(heights.size() == 4 and heights.all(func(height: float) -> bool: return absf(height - heights[0]) <= 0.5), "The keepsake box keeps one height in every state at %s: %s" % [size, box_heights])
		box_heights.clear()
	print("HOME KEEPSAKE LAYER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A world, a Home stage over it and the stage's layer.
func _home(size: Vector2i, items: Array[Dictionary], hard: Dictionary = {}, together_hard: bool = true, free_only: bool = false) -> Dictionary:
	Stage._retained_view.clear()
	var viewport := SubViewport.new()
	viewport.size = size
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	world.set_process(false)
	var stage := Stage.new()
	var theme_source := Main.new()
	theme_source._build_theme()
	stage.theme = theme_source.ui_theme
	theme_source.free()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world, func() -> bool: return true, items, free_only)
	stage.set_hard(hard, together_hard)
	viewport.add_child(stage)
	stage.set_process(false)
	for frame in range(6):
		await process_frame
		stage._process(0)
	return {"viewport": viewport, "world": world, "stage": stage, "layer": stage._keepsake_layer}

func _close(home: Dictionary) -> void:
	if is_instance_valid(home.stage): home.stage.free()
	home.viewport.free()
	await process_frame

## The ledger marks for every stage of a chapter.
func _cleared(level: String, solo: bool, friend: bool, into: Array[Dictionary] = []) -> Array[Dictionary]:
	for item: Dictionary in Catalog.all():
		if item.family != level: continue
		var earned := item.duplicate(true)
		earned.solo = solo
		earned.friend = friend
		into.append(earned)
	return into

## The level that opens the game, when there is one: it leads the list.
func _opens() -> Array:
	return States.entries().map(func(entry: Dictionary) -> String: return entry.id).filter(func(level: String) -> bool: return level == Registry.opening_key().get_slice("@", 0))

func _everything() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for item: Dictionary in Catalog.all():
		var earned := item.duplicate(true)
		earned.solo = true
		earned.friend = true
		all.append(earned)
	return all

func _all_hard() -> Dictionary:
	var hard := {}
	for key: String in HardMode.eligible_keys(): hard[key] = {"solo": true, "together": true}
	return hard

## Waits for the layer's pending rebuild and fold.
func _settle(layer: Node3D) -> void:
	var until := Time.get_ticks_msec() + 8000
	while layer.settling() and Time.get_ticks_msec() < until: await process_frame

func _check_states_and_updates() -> void:
	var items: Array[Dictionary] = _cleared("first-steps", true, false)
	_cleared("relay-isles", true, true, items)
	# The tutorial leads the list, so it is cleared for the next outline to stand further along.
	for level: String in _opens(): _cleared(level, true, false, items)
	var home := await _home(Vector2i(960, 540), items, {"first-steps@2": {"solo": true, "together": false}})
	var world: Node3D = home.world
	var stage: Control = home.stage
	var layer: Node3D = home.layer
	await _settle(layer)
	_check(is_instance_valid(layer) and layer.get_parent() == world.terrain and layer.name == "HomeKeepsakes", "Keepsakes stand on the Home island itself")
	_check(layer.shown_ids() == _opens() + ["first-steps", "relay-isles", "high-and-low"], "The keepsakes and the next outline show: %s" % [layer.shown_ids()])
	var lift: Node3D = layer.prop_node("first-steps")
	var next: Node3D = layer.prop_node("high-and-low")
	_check(lift != null and lift.find_child("Footing", true, false) != null and layer.parts_of("first-steps").has("bowl") and layer.parts_of("first-steps").has("seed"), "The Bell Arch stands on its Hard plinths with its springboard bowl and seed")
	_check(next != null and next.get_node_or_null("Outline") != null and layer.parts_of("high-and-low").is_empty(), "The next keepsake is an outline with nothing to move")
	var veil := next.get_node("Outline") as MeshInstance3D
	_check(veil.mesh.get_surface_count() == 1 and veil.material_override.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and veil.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "An outline is one merged mesh with the see-through veil")
	# An unearned keepsake never darkens the ground: its veil is pale enough to
	# only lighten Home's grass, and the bake Home draws with (the world's own
	# contact shadow layer, kit/contact_shadows.gd) stands nothing of it.
	var tint := (veil.material_override as StandardMaterial3D).albedo_color
	_check((veil.material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and tint.r >= Isles.GRASS.r and tint.g >= Isles.GRASS.g and tint.b >= Isles.GRASS.b, "An outline's veil only lightens the grass under it: %s" % tint)
	for frame in range(4): await process_frame
	var baked: Array = world.contact_shadows._still
	var from_outline := baked.filter(func(entry: Array) -> bool: return is_instance_valid(entry[0]) and (entry[0] == next or next.is_ancestor_of(entry[0]) or (entry[0] as Node).is_ancestor_of(next)))
	_check(not baked.is_empty() and from_outline.is_empty(), "The bake Home draws grounds the earned keepsakes and nothing of an outline")
	_check(stage._keepsake_count.text == "Keepsakes %d / %d · Upgrades 2 / %d · Hard 1 / 12" % [2 + _opens().size(), States.entries().size(), States.states(States.entries(), [], {}, true).upgrades[1]], "The count line: %s" % stage._keepsake_count.text)
	# Unchanged marks rebuild nothing, even as fresh copies, and a burst rebuilds once.
	var builds: int = layer.builds
	for repeat in range(4): stage.set_keepsakes(items.duplicate(true))
	await _settle(layer)
	_check(layer.builds == builds and layer.prop_node("first-steps") == lift, "Unchanged marks rebuild nothing")
	var more := items.duplicate(true)
	_cleared("high-and-low", true, false, more)
	stage.set_keepsakes(more)
	var most := more.duplicate(true)
	_cleared("the-wishing-well", false, true, most)
	stage.set_keepsakes(most)
	_check(layer.builds == builds and layer.prop_node("first-steps") == lift, "The props wait while a burst of awards arrives")
	await _settle(layer)
	_check(layer.builds == builds + 1, "A burst of changes rebuilds the set once: %d" % (layer.builds - builds))
	_check(layer.prop_node("the-wishing-well") != null and layer.parts_of("the-wishing-well").has("bucket"), "The new keepsake stands once the set swaps in")
	_check(not is_instance_valid(lift), "The old set goes with the swap")
	_check(layer.find_children("Props", "Node3D", false, false).size() == 1, "Only one set of props stays")
	_check(stage._keepsake_title.text == PlayerCopy.KEEPSAKE_WISHING_WELL_NAME, "New progress is selected and named on the card")
	_check(stage._keepsake_status.text == PlayerCopy.KEEPSAKE_WANTS_HARD_TOGETHER % PlayerCopy.KEEPSAKE_WISHING_WELL_HARD, "Cleared with a friend, the card names the Hard piece next: " + stage._keepsake_status.text)
	# Browsing reaches every shown keepsake and wraps.
	var seen := {}
	var start: int = layer.selected_index
	for index in range(layer.shown_ids().size()):
		seen[layer.selected_item().id] = true
		layer.select_offset(1)
	_check(seen.size() == layer.shown_ids().size() and layer.selected_index == start, "Browsing reaches every shown keepsake and wraps")
	var highlight: Node3D = layer.get_node("SelectedSlot")
	layer.select_id("relay-isles")
	_check(is_equal_approx(highlight.position.x, layer.slot_transform("relay-isles").origin.x), "The selected keepsake is marked on the island")
	var glass: Dictionary = States.entries().filter(func(entry: Dictionary) -> bool: return entry.id == "conservatory")[0]
	_check(Card.line(glass, {"look": "started", "stages": [[true, false], [false, true]]}, true) == PlayerCopy.KEEPSAKE_MIXED and Card.line(glass, {"look": "started", "stages": [[true, false], [false, false]]}, true) == PlayerCopy.KEEPSAKE_STARTED % [1, 2, "Conservatory"], "Every stage done in mixed modes says how to earn it")
	var definition_before := JSON.stringify(world.current_level)
	_check(JSON.stringify(world.current_level) == definition_before and not world.garden.visible, "Home clears the gameplay garden while it owns the island")
	var garden: Node3D = world.garden
	stage.free()
	await process_frame
	_check(garden.visible and world.home_presentation_owner == 0, "Leaving Home restores gameplay props")
	home.viewport.free()
	await process_frame

func _screen_rect(camera: Camera3D, corners: Array) -> Rect2:
	var rect := Rect2(camera.unproject_position(corners[0]), Vector2.ZERO)
	for corner: Vector3 in corners: rect = rect.expand(camera.unproject_position(corner))
	return rect

## A keepsake's screen area: its ground, up to its tallest part.
func _screen_area(layer: Node3D, camera: Camera3D, id: String) -> Rect2:
	var corners := []
	for corner: Vector2 in layer.ground(id):
		for height: float in [0.0, 1.75]: corners.append(layer.to_global(Vector3(corner.x, height, corner.y)))
	return _screen_rect(camera, corners)

func _polygons_meet(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return not Geometry2D.intersect_polygons(a, b).is_empty()

func _check_layout_clearance() -> void:
	for size: Vector2i in [Vector2i(1560, 720), Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(1600, 738)]:
		var home := await _home(size, _everything(), _all_hard())
		var stage: Control = home.stage
		var layer: Node3D = home.layer
		var world: Node3D = home.world
		var camera: Camera3D = world.camera
		var context := " at %s" % size
		_check(layer.shown_ids().size() == States.entries().size(), "Everything earned shows every keepsake" + context)
		var trees: Array[PackedVector2Array] = []
		for tree_x: float in TREE_XS:
			trees.append(PackedVector2Array([Vector2(tree_x - 0.25, -2.87), Vector2(tree_x + 0.25, -2.87), Vector2(tree_x + 0.25, -2.37), Vector2(tree_x - 0.25, -2.37)]))
		var header := Rect2(size.x - 310, 0, 310, 92)
		var box: Rect2 = stage._keepsake_box.get_global_rect()
		var floor: Rect2 = stage._floor
		var spots: Array[Vector2] = [floor.get_center() + Vector2(-0.68, 0.42), floor.get_center() + Vector2(0.68, -0.42)]
		var solids := {}
		for id: String in layer.shown_ids():
			var entry: Dictionary = States.entries()[States.entries().map(func(item: Dictionary) -> String: return item.id).find(id)]
			var island_id := str(entry.keepsake.island)
			var island: Rect2 = layer.island_floor(island_id)
			var own: Array = layer.solid_grounds(id)
			_check(island.has_area() and own.all(func(ground: PackedVector2Array) -> bool: return Array(ground).all(func(corner: Vector2) -> bool: return island.grow(0.2).has_point(corner))), "%s stands on the %s island" % [id, island_id])
			var apart := true
			for ground: PackedVector2Array in own:
				for tree: PackedVector2Array in trees: _check(not _polygons_meet(ground, tree), "%s stays clear of the Home trees" % id)
				for other: String in solids:
					for theirs: PackedVector2Array in solids[other]: apart = apart and not _polygons_meet(ground, theirs)
			_check(apart, "%s stands apart from the others at full size" % id)
			solids[id] = own
			for spot: Vector2 in spots: _check(layer.distance(id, Vector3(spot.x, 0, spot.y)) >= Stage.SPIRIT_CLEARANCE, "%s stays off the spirits' start spot %s" % [id, spot])
			if island_id in ["left", "right"]:
				# The keepsakes on the Home islands show in the opening view.
				var at := camera.unproject_position(layer.to_global(layer.point_of(id)))
				_check(stage._stage_rect().has_point(at) and not header.has_point(at) and not box.has_point(at), "%s shows in the opening view, clear of the header and the card%s (%s)" % [id, context, at])
		# Picking a keepsake on an isle from the card pans the view to show it.
		world.reduced_motion = true
		for id: String in layer.shown_ids():
			layer.select_id(id)
			stage.frame_selected()
			stage._process(0.0)
			var at := camera.unproject_position(layer.to_global(layer.selected_point()))
			_check(stage._stage_rect().has_point(at), "Picking %s on the card brings it into the stage%s (%s in %s)" % [id, context, at, stage._stage_rect()])
		world.reduced_motion = false
		await _close(home)

## The isles a build stands keepsakes on, their plank bridges and their ground.
func _check_isles() -> void:
	var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var layer: Node3D = home.layer
	var world: Node3D = home.world
	var isles: Node3D = world.terrain.get_node_or_null(Isles.NODE_NAME)
	_check(isles != null and not layer.is_ancestor_of(isles) and isles.get_script() == null, "The keepsake isles are plain Home terrain, folded with Home")
	var built: Array = layer.island_ids().filter(func(id: String) -> bool: return Isles.is_isle(id))
	_check(built.has("tide") and built.has("journey_left") and built.has("journey_right"), "Home stands the tide and journey isles: %s" % [built])
	var heard: Array[String] = []
	var home_cue: Callable = layer.cue
	layer.cue = func(cue: String, _variant: int) -> void: heard.append(cue)
	for id: String in built:
		_check(isles.get_node_or_null("Isle_" + id) != null and layer.island_floor(id).has_area(), "Home stands the %s isle" % id)
		var ends: Array = Isles.ISLES[id].bridge
		var middle: Vector2 = (ends[0] as Vector2).lerp(ends[1], 0.5)
		var across := ((ends[1] as Vector2) - (ends[0] as Vector2)).normalized().orthogonal()
		var piece: RefCounted = world.crossing_pieces[id]
		_check(not piece.is_open() and not layer.walkable(Vector3(middle.x, 0, middle.y)), "The %s bridge hangs slack and carries nobody" % id)
		piece.set_open(true, true)
		_check(layer.walkable(Vector3(middle.x, 0, middle.y)), "The %s bridge carries the pip once it is taut" % id)
		piece.set_open(false, true)
		_check(not layer.walkable(Vector3(middle.x + across.x * 0.9, 0, middle.y + across.y * 0.9)), "Off the side of the %s bridge is water" % id)
		layer.shut_bridges(true)
		layer.update_bridges(Vector3(middle.x, 0, middle.y))
		_check(not piece.is_open(), "Walking onto the %s bridge pulls nothing: only its approach plate does" % id)
		var plate: RefCounted = world.bridge_cranks[id].plate
		var board: Vector3 = plate.root.global_position
		layer.update_bridges(board)
		_check(piece.is_open() and plate.held() and not world.crossing_pieces["home"].is_open(), "Walking onto the %s bridge's approach plate pulls only that bridge taut" % id)
		_check(heard == ["pad_pressed"], "Stepping onto the %s plate plays the pad press: %s" % [id, heard])
		var turned: Node3D = world.bridge_cranks[id].winch.moving_parts()[0]
		layer.wind_cranks(0.0)
		_check(turned.rotation.x < 0.01, "The %s winch has not turned before the ropes wind in" % id)
		_check(layer.bridge_motion() == 1, "The %s reel sounds while the ropes wind in" % id)
		piece.advance(1.0)
		layer.wind_cranks(0.0)
		_check(piece.moving() and layer.bridge_motion() == 0, "The %s reel stops with the pull, not the little bounce after it" % id)
		_check(absf(turned.rotation.x - 1.5 * TAU) < 0.01, "The %s winch has turned fully once the bridge is taut" % id)
		layer.update_bridges(Vector3(middle.x, 0, middle.y))
		_check(piece.is_open() and not plate.held(), "The %s bridge stays taut once the pip steps off its plate" % id)
		_check(heard == ["pad_pressed", "pad_released"], "Stepping off the %s plate plays the pad release: %s" % [id, heard])
		layer.shut_bridges(true)
		_check(not piece.is_open() and turned.rotation.x < 0.01, "Shutting the bridges lets the %s bridge go slack and its winch back" % id)
		layer.update_bridges(board)
		_check(piece.is_open() and not piece.moving(), "A pip already on the %s plate when Explore starts finds the bridge taut, with no crank to play" % id)
		_check(heard.size() == 2, "A pip already on the %s plate when Explore starts plays no pad press: %s" % [id, heard])
		heard.clear()
		layer.shut_bridges(true)
		var center: Vector2 = Isles.ISLES[id].center
		_check(layer.walkable(Vector3(center.x, 0, center.y)) or layer.blocks(Vector3(center.x, 0, center.y), Layer.WALK_CLEARANCE), "The %s isle is ground" % id)
	layer.cue = home_cue
	_check_real_reach(layer)
	# The lighthouse jetty is ground past the isle's edge.
	var jetty: Vector3 = layer.trigger_point("sleeping-lighthouse")
	_check(not layer.island_floor("journey_left").has_point(Vector2(jetty.x, jetty.z)) and layer.walkable(jetty), "The jetty's end is past the isle's edge and still ground")
	# The stick walks the pip from a Home island over each rope bridge onto its isle.
	var stage: Control = home.stage
	var spirit: Node3D = world.actors.a
	stage._explore_button.pressed.emit()
	for id: String in built:
		var ends: Array = Isles.ISLES[id].bridge
		var along := ((ends[1] as Vector2) - (ends[0] as Vector2)).normalized()
		var walk: Array = [id, Vector3(ends[0].x - along.x * 0.4, 0, ends[0].y - along.y * 0.4), Vector3(along.x, 0, along.y)]
		var start: Vector3 = walk[1]
		# The pip walks onto the bridge's approach plate and the ropes wind in before it walks on.
		spirit.position = (world.bridge_cranks[id].plate as RefCounted).root.global_position
		_frames(stage, world, 90)
		spirit.position = start
		_frames(stage, world, 1)
		var solid: bool = layer.walkable(spirit.position)
		var arrived := -1
		var broke := Vector3.INF
		stage._stick.value = _push_toward(walk[2])
		for frame in range(150):
			_frames(stage, world, 1)
			if solid and not layer.walkable(spirit.position): broke = spirit.position
			solid = solid and layer.walkable(spirit.position)
			if layer.island_floor(walk[0]).has_point(Vector2(spirit.position.x, spirit.position.z)) and spirit.position.distance_to(start) > 1.5:
				arrived = frame
				break
		stage._stick.value = Vector2.ZERO
		_check(solid and arrived >= 0, "The stick walks the pip over the bridge onto the %s isle on solid ground (arrived at frame %d, at %s, off the ground at %s)" % [walk[0], arrived, spirit.position, broke])
	stage._explore_back.pressed.emit()
	await _close(home)
	# A build that sells nothing has the tide isle and no journey isles.
	var free := await _home(Vector2i(1560, 720), _everything(), _all_hard(), true, true)
	var free_isles: Node3D = free.world.terrain.get_node_or_null(Isles.NODE_NAME)
	_check(free_isles != null and free_isles.get_node_or_null("Isle_tide") != null and free_isles.get_node_or_null("Isle_journey_left") == null and free_isles.get_node_or_null("Isle_journey_right") == null, "A build that sells nothing has the tide isle and no journey isles")
	_check(not free.layer.island_floor("journey_left").has_area(), "and walks no journey isle")
	await _close(free)

## Built from the real meshes (Blender models included) at rest and through
## every tap with every upgrade (tests/keepsake_reach.gd), no keepsake's
## pieces meet another keepsake's or the Home trees': the solids the checks
## above compare are typed by hand, and a piece reaching past them (a spout,
## a swinging arm) would clip unseen. Two pieces meet where their outlines on
## the ground and the heights they span both do.
func _check_real_reach(layer: Node3D) -> void:
	var started := Time.get_ticks_msec()
	var pieces := {}
	for id: String in layer.shown_ids():
		var builder: RefCounted = layer._builders[id]
		var placed: Transform3D = layer.slot_transform(id)
		var shapes: Array = []
		for shape: Dictionary in Reach.every_shape(Reach.sweep(layer, builder, builder.full_state())):
			if shape.hull.size() < 3: continue
			var outline := Reach.ground(placed, shape)
			shapes.append({"outline": outline, "rect": _polygon_rect(outline), "low": shape.low, "high": shape.high})
		pieces[id] = shapes
	var trees: Array = []
	for tree_x: float in TREE_XS:
		var outline := PackedVector2Array([Vector2(tree_x - 0.25, -2.87), Vector2(tree_x + 0.25, -2.87), Vector2(tree_x + 0.25, -2.37), Vector2(tree_x - 0.25, -2.37)])
		trees.append({"outline": outline, "rect": _polygon_rect(outline), "low": 0.0, "high": 2.0})
	var ids: Array = pieces.keys()
	for index in range(ids.size()):
		for other in range(index + 1, ids.size()):
			if str(layer._entry(ids[index]).keepsake.island) != str(layer._entry(ids[other]).keepsake.island): continue
			var gap := _gap_between(pieces[ids[index]], pieces[ids[other]])
			print("ISLAND ROOM %s / %s: %.2f m" % [ids[index], ids[other], gap])
			_check(gap >= ISLAND_ROOM, "%s and %s leave room to walk between them (%.2f m, want %.2f)" % [ids[index], ids[other], gap, ISLAND_ROOM])
	print("HOME KEEPSAKE LAYER: real reach of %d keepsakes checked in %d ms" % [ids.size(), Time.get_ticks_msec() - started])

## The walking room two keepsakes on one island must leave between their pieces (m).
const ISLAND_ROOM := 0.9

## The nearest two sets of pieces below head height stand (0.1 m steps, to 2 m).
func _gap_between(mine: Array, theirs: Array) -> float:
	var low_mine := mine.filter(func(piece: Dictionary) -> bool: return float(piece.low) < 1.2)
	var low_theirs := theirs.filter(func(piece: Dictionary) -> bool: return float(piece.low) < 1.2)
	var gap := 2.0
	for a: Dictionary in low_mine:
		for b: Dictionary in low_theirs:
			var apart := (a.rect as Rect2).grow(gap).intersects(b.rect)
			if not apart: continue
			while gap > 0.0 and _closer_than(a, b, gap): gap -= 0.1
	return maxf(gap, 0.0)

func _closer_than(a: Dictionary, b: Dictionary, gap: float) -> bool:
	for grown: PackedVector2Array in Geometry2D.offset_polygon(a.outline, gap, Geometry2D.JOIN_MITER):
		if not Geometry2D.intersect_polygons(grown, b.outline).is_empty(): return true
	return false

## Pieces that only graze (their overlap less than this deep, a path's edge
## under a plinth's) touch; deeper, they clip.
const GRAZE := 0.03

## Where two sets of pieces first meet ("" for nowhere).
func _first_meeting(mine: Array, theirs: Array) -> String:
	var bounds := _rect_of(theirs)
	var near := mine.filter(func(piece: Dictionary) -> bool: return (piece.rect as Rect2).intersects(bounds))
	if near.is_empty(): return ""
	var close := _rect_of(near)
	for b: Dictionary in theirs.filter(func(piece: Dictionary) -> bool: return (piece.rect as Rect2).intersects(close)):
		for a: Dictionary in near:
			if a.low >= b.high or b.low >= a.high or not (a.rect as Rect2).intersects(b.rect): continue
			for overlap: PackedVector2Array in Geometry2D.intersect_polygons(a.outline, b.outline):
				var depth := _depth(overlap)
				if depth > GRAZE: return "%s (%.2f to %.2f m up) meets %s (%.2f to %.2f m up), %.3f m deep" % [a.rect, a.low, a.high, b.rect, b.low, b.high, depth]
	return ""

## How deep an overlap is: twice its area over its perimeter, which is a
## sliver's width and half a square's side, whichever way it lies.
func _depth(overlap: PackedVector2Array) -> float:
	var area := 0.0
	var perimeter := 0.0
	for index in range(overlap.size()):
		var a := overlap[index]
		var b := overlap[(index + 1) % overlap.size()]
		area += a.cross(b) * 0.5
		perimeter += a.distance_to(b)
	return 2.0 * absf(area) / maxf(perimeter, 0.0001)

func _rect_of(pieces: Array) -> Rect2:
	var rect: Rect2 = pieces[0].rect
	for piece: Dictionary in pieces: rect = rect.merge(piece.rect)
	return rect

func _polygon_rect(polygon: PackedVector2Array) -> Rect2:
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for corner: Vector2 in polygon: rect = rect.expand(corner)
	return rect

## In Explore a step sets a keepsake off: walking into its trigger plays it
## once (again only after walking out), walking through the arch rings it, a
## ride carries the pip and lands it on open ground, the house is walked in
## and out of; a still pip, a wandering pip and an unearned
## keepsake set nothing off; and every keepsake settles back to rest with
## nothing left running.
func _check_triggers() -> void:
	var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var stage: Control = home.stage
	var world: Node3D = home.world
	var layer: Node3D = home.layer
	await _settle(layer)
	await process_frame
	var spirit: Node3D = world.actors.a
	var steps: int = layer.steps
	_frames(stage, world, 60)
	_check(layer.steps == steps and not layer.playing(), "Wandering spirits set nothing off")
	_check(not layer.is_processing(), "The keepsakes run nothing per frame at rest")
	stage._explore_button.pressed.emit()
	_frames(stage, world, 2)
	steps = layer.steps
	_frames(stage, world, 30)
	_check(layer.steps == steps, "A pip standing still in Explore asks the keepsakes nothing")
	var far := Vector3(-4.3, 0, 0.6)
	var joys := {"hearts": 0, "haptics": 0}
	layer.pop_heart = func(_pip: Node3D) -> void: joys.hearts += 1
	stage.play_haptic = func() -> void: joys.haptics += 1
	var paved := 0
	for id: String in layer.shown_ids():
		var trigger: Dictionary = layer._frames[id].trigger
		if trigger.is_empty(): continue
		layer.end_explore()
		var inside: Vector3
		if trigger.has("line"):
			var placed: Transform3D = layer.slot_transform(id)
			spirit.position = placed * Vector3(0, 0, -0.7)
			inside = placed * Vector3(0, 0, 0.7)
			layer.walked(spirit.position, inside, spirit)
			_check(str(layer._play.get("id", "")) == id, "Walking through %s sets it off, and the next step into another trigger leaves it playing (%s)" % [id, layer._play.get("id", "-")])
			layer.stop_play()
			layer.walked(inside, inside + Vector3(0.05, 0, 0), spirit)
			_check(not layer.playing(), "A step that crosses nothing sets %s off no more" % id)
			continue
		inside = layer.trigger_point(id)
		# Walk in from straight in front, so no other keepsake's line is crossed.
		far = inside + Vector3(0, 0, 4.0)
		spirit.position = inside
		layer.walked(far, inside, spirit)
		_check(str(layer._play.get("id", "")) == id, "Walking into %s's trigger sets it off" % id)
		var tween: Variant = layer._play.get("tween")
		layer.walked(inside, inside + Vector3(0.02, 0, 0), spirit)
		_check(layer._play.get("tween") == tween, "Another step inside %s's trigger neither stacks nor restarts it" % id)
		if layer.riding():
			# A ride: the stick waits, the pip is carried and lands on open ground.
			stage._stick.value = Vector2(1, 0)
			var ride := tween as Tween
			ride.pause()
			var steps_left := 6 * 60
			var moved := false
			var start := spirit.position
			var landings := [0]
			var count := func() -> void: landings[0] += 1
			spirit.stepped.connect(count)
			var sat := 0.0
			var hopped := false
			var smiled := false
			while layer.riding() and steps_left > 0:
				steps_left -= 1
				if ride.is_valid(): ride.custom_step(1.0 / 60.0)
				stage._process(1.0 / 60.0)
				moved = moved or spirit.position.distance_to(start) > 0.3
				sat = maxf(sat, float(spirit._ride_sit))
				hopped = hopped or float(spirit._hop_age) < float(spirit._hop_duration)
				smiled = smiled or spirit.expression_target() == &"happy"
			spirit.stepped.disconnect(count)
			stage._stick.value = Vector2.ZERO
			_check(moved and not layer.riding(), "%s carries the pip on its ride" % id)
			if id == "high-and-low":
				_check(hopped and landings[0] >= 6 and sat > 0.9, "The Giant Steps pip hops each step with a footstep and sits to slide: %d footsteps, sat %.2f" % [landings[0], sat])
				_check(smiled and joys.hearts == 1 and joys.haptics == 1, "and slides happy, with one heart and one light tap as it lands: %s, %s" % [smiled, joys])
				for frame in range(40): stage._process(1.0 / 60.0)
				_check(spirit.expression_target() != &"happy", "and its face is back to normal just after it lands, past its bounce")
			_check(float(spirit._ride_sit) == 0.0 and spirit._ride_lean == Vector3.ZERO and float(spirit._hop_age) >= float(spirit._hop_duration), "%s lands the pip out of its ride pose" % id)
			_check(layer.playing(), "%s gives the pip back the moment it lands, while its upgrades still play" % id)
			# The Conservatory's ride ends on its paved slab, 8 cm up.
			var stands := 0.08 if id == "conservatory" else 0.0
			_check(is_equal_approx(spirit.position.y, stands) and layer.walkable(spirit.position), "%s lands the pip on what is under it: %s" % [id, spirit.position])
			if id == "conservatory":
				paved += 1
				var placed: Transform3D = layer.slot_transform(id)
				for spot: Vector3 in [Vector3(0.34, 0, 0.8), Vector3(0.8, 0, 0.5)]:
					layer.walked(spirit.position, placed * spot, spirit)
					_check(is_equal_approx(layer.ground_height(placed * spot), 0.08), "A pip walking across the Conservatory's slab stands on it at %s: %.2f" % [spot, layer.ground_height(placed * spot)])
				layer.walked(spirit.position, placed * Vector3(0.34, 0, 1.2), spirit)
				_check(layer.ground_height(placed * Vector3(0.34, 0, 1.2)) == 0.0, "and on the grass in front of it")
		layer.stop_play()
		var after := spirit.position
		layer.walked(after, after + Vector3(0.01, 0, 0), spirit)
		if after.distance_to(inside) < 0.05: _check(not layer.playing(), "Standing on in %s's trigger sets it off no more" % id)
		layer.walked(after, far, spirit)
		spirit.position = inside
		layer.walked(far, inside, spirit)
		_check(str(layer._play.get("id", "")) == id, "Walking out and back into %s's trigger sets it off again" % id)
		layer.stop_play()
		await process_frame
	_check(paved == 1, "The Conservatory's ride ran")
	# The house: walked into, the roof and front wall fade and the inside is there.
	far = Vector3(-4.3, 0, 0.6)
	layer.end_explore()
	var house: Dictionary = layer.parts_of("a-house-for-two")
	var cut: Node3D = house.cutaway
	var faded := func() -> bool: return cut.find_children("*", "MeshInstance3D", true, false).all(func(mesh: Node) -> bool: return mesh.get_meta("cutaway", false))
	var room: Vector3 = layer.slot_transform("a-house-for-two") * Vector3(0.3, 0, -0.3)
	layer.walked(far, room, spirit)
	var prop: Node3D = layer.prop_node("a-house-for-two")
	_check(layer.staying() == "a-house-for-two" and faded.call() and prop.get_node_or_null("Visit") != null, "Walking into the house fades its roof and front wall and makes its inside")
	_check(layer.ground_height(room) > 0.5, "On Hard the pip stands on the house's raised floor: %.2f" % layer.ground_height(room))
	# New marks while the pip is inside: the rebuilt house is walked on into, quietly.
	var heard: Array = []
	stage.play_cue = func(cue: String, _variant: int) -> void: heard.append(cue)
	var fewer := _all_hard()
	fewer.erase("first-steps@2")
	stage.set_hard(fewer, true)
	await _settle(layer)
	var rebuilt: Dictionary = layer.parts_of("a-house-for-two")
	var rebuilt_cut: Node3D = rebuilt.cutaway
	_check(rebuilt_cut != cut and layer.staying() == "a-house-for-two" and rebuilt_cut.find_children("*", "MeshInstance3D", true, false).all(func(mesh: Node) -> bool: return mesh.get_meta("cutaway", false)), "A rebuild while the pip is inside keeps it inside the new house")
	_check(heard.is_empty(), "and plays no sound again: %s" % [heard])
	stage.set_hard(_all_hard(), true)
	await _settle(layer)
	house = layer.parts_of("a-house-for-two")
	cut = house.cutaway
	prop = layer.prop_node("a-house-for-two")
	layer.walked(room, far, spirit)
	await process_frame
	_check(layer.staying().is_empty() and not cut.find_children("*", "MeshInstance3D", true, false).any(func(mesh: Node) -> bool: return mesh.get_meta("cutaway", false)) and prop.get_node_or_null("Visit") == null, "Walking out puts the house back and its inside goes")
	layer.walked(far, room, spirit)
	stage._explore_back.pressed.emit()
	await process_frame
	_check(layer.staying().is_empty() and prop.get_node_or_null("Visit") == null and not cut.find_children("*", "MeshInstance3D", true, false).any(func(mesh: Node) -> bool: return mesh.get_meta("cutaway", false)), "Leaving Explore inside the house puts it back")
	stage._explore_button.pressed.emit()
	# Settled: nothing left made, moving or running.
	var until := Time.get_ticks_msec() + 3000
	while layer.playing() and Time.get_ticks_msec() < until: await process_frame
	await process_frame
	_check(not layer.playing() and not layer.is_processing() and layer.find_children("Tap", "", true, false).is_empty() and layer.find_children("Visit", "", true, false).is_empty(), "Every keepsake settles back to rest with nothing left running")
	await _close(home)
	# Leaving Home mid ride: the ride ends at once and the pip is put back.
	var riders := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	await _settle(riders.layer)
	riders.stage._explore_button.pressed.emit()
	var step: Vector3 = riders.layer.trigger_point("high-and-low")
	riders.world.actors.a.position = step
	riders.layer.walked(step + Vector3(0, 0, 4.0), step, riders.world.actors.a)
	_check(riders.layer.riding(), "The Giant Steps ride starts")
	# Stepped to a fixed time, partway down the slide (Hard: the ladder comes first).
	(riders.layer._play.tween as Tween).custom_step(1.95)
	var rider: Node3D = riders.world.actors.a
	_check(riders.layer.riding() and rider.expression_target() == &"happy" and float(rider._ride_sit) > 0.5, "Partway down the slide the pip sits, happy (riding %s, face %s, sit %.2f)" % [riders.layer.riding(), rider.expression_target(), float(rider._ride_sit)])
	riders.stage.free()
	var put_back: Vector3 = riders.world.actors.a.position
	await process_frame
	await process_frame
	_check(_tweens() == 0 and riders.world.actors.a.position == put_back and put_back.y == 0.0 and put_back != step, "Leaving Home mid ride stops it, and nothing moves the pip after Home has put it back: %s" % riders.world.actors.a.position)
	_check(rider.expression_target() != &"happy" and float(rider._ride_sit) == 0.0, "and its face and seat are back to normal")
	riders.viewport.free()
	await process_frame
	# An unearned keepsake sets nothing off.
	var empty := await _home(Vector2i(1560, 720), [])
	await _settle(empty.layer)
	empty.stage._explore_button.pressed.emit()
	var relay: Variant = empty.layer.trigger_point("relay-isles")
	empty.layer.walked(far, relay, empty.world.actors.a)
	_check(not empty.layer.playing(), "A keepsake not earned sets nothing off")
	await _close(empty)

## Still parts fold into a few shared batches; moving parts keep their own
## nodes; the budget holds with every upgrade on every keepsake.
func _check_fold() -> void:
	var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var layer: Node3D = home.layer
	var stage: Control = home.stage
	await _settle(layer)
	while stage.folding(): stage._process(0.0)
	var props: Node3D = layer.find_children("Props", "Node3D", false, false)[0]
	var isles: Node3D = home.world.terrain.get_node(Isles.NODE_NAME)
	var batches := props.find_children("StaticBatch*", "MeshInstance3D", true, false)
	_check(batches.size() > 5, "Still parts fold into shared batches: %d" % batches.size())
	var draws := 0
	var triangles := 0
	for node: Node in props.find_children("*", "MeshInstance3D", true, false) + isles.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.mesh == null: continue
		draws += mesh.mesh.get_surface_count()
		triangles += mesh.mesh.get_faces().size() / 3
	print("HOME KEEPSAKE LAYER: every upgrade on every keepsake, with the isles, folds to %d meshes and %d triangles" % [draws, triangles])
	_check(draws <= 180 and triangles <= 47500, "All eleven with every upgrade and the isles stay in the README budget (180 draws, 47,500 triangles): %d draws, %d triangles" % [draws, triangles])
	for id: String in layer.shown_ids():
		for part: Variant in layer.parts_of(id).values():
			if not part is Node3D: continue
			_check(is_instance_valid(part) and (part as Node).is_inside_tree() and props.is_ancestor_of(part), "%s keeps its moving part %s" % [id, (part as Node).name])
			for batch: Node in batches: _check(not (batch as Node).is_ancestor_of(part), "A moving part is never inside a batch")
	await _close(home)

func _stage_touch(stage: Control, index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	stage._input(event)
	var local := event.duplicate()
	local.position = point - stage.global_position
	stage._gui_input(local)

func _stage_tap(stage: Control, point: Vector2) -> void:
	_stage_touch(stage, 0, point, true)
	_stage_touch(stage, 0, point, false)

func _point(layer: Node3D, camera: Camera3D, id: String) -> Vector2:
	return camera.unproject_position(layer.to_global(layer.slot_transform(id) * Vector3(0, 0.45, 0)))

func _check_tap() -> void:
	var items: Array[Dictionary] = _cleared("first-steps", true, false)
	for level: String in _opens(): _cleared(level, true, false, items)
	var home := await _home(Vector2i(1280, 720), items)
	var stage: Control = home.stage
	var layer: Node3D = home.layer
	var camera: Camera3D = home.world.camera
	await _settle(layer)
	var point := _point(layer, camera, "first-steps")
	_check(layer.pick(camera, point) == "first-steps", "A keepsake's own point picks it")
	layer.select_id("relay-isles")
	_stage_tap(stage, point)
	_check(layer.selected_item().id == "first-steps" and stage._keepsake_title.text == PlayerCopy.KEEPSAKE_BELL_ARCH_NAME and stage._greeting_left == 0.0, "Tapping a keepsake names it on the card without greeting the spirits")
	_check(stage.keepsake_playing(), "Tapping an earned keepsake plays it")
	layer.stop_play()
	var outline := _point(layer, camera, "relay-isles")
	_stage_tap(stage, outline)
	_check(layer.selected_item().id == "relay-isles" and not stage.keepsake_playing(), "Tapping an outline names it and plays nothing")
	_check(stage._keepsake_status.text == PlayerCopy.KEEPSAKE_NEXT % "The Relay Isles", "The next outline says which chapter earns it: " + stage._keepsake_status.text)
	_stage_touch(stage, 0, point, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = point + Vector2(60, 0)
	stage._input(drag)
	_stage_touch(stage, 0, point + Vector2(60, 0), false)
	_check(layer.selected_item().id == "relay-isles" and not stage.keepsake_playing(), "Dragging from a keepsake stays a camera gesture")
	var spirit: Vector2 = camera.unproject_position(home.world.actors.a.to_global(Vector3(0, 0.55, 0)))
	_check(layer.pick(camera, spirit).is_empty(), "No keepsake sits under a spirit, so spirit taps still greet")
	_check(layer.pick(camera, stage._stage_rect().position + Vector2(8, 8)).is_empty(), "Empty sky picks nothing")
	await _close(home)

## The rest pose of every moving part, to compare after a tap.
func _pose(layer: Node3D, id: String) -> Array:
	var pose: Array = []
	for part: Variant in layer.parts_of(id).values():
		if part is Node3D:
			pose.append([(part as Node3D).transform, (part as Node3D).visible])
			for child: Node in (part as Node).get_children():
				if child is MeshInstance3D: pose.append((child as MeshInstance3D).material_override)
			if part is MeshInstance3D: pose.append((part as MeshInstance3D).material_override)
	return pose

## A floor's baked shade, both its textures.
func _shade_bytes(overlay: Dictionary) -> Array:
	return [(overlay.image as Image).get_data() if overlay.image != null else null, (overlay.moving as Image).get_data() if overlay.moving != null else null]

## Whether a playing part's live shadow lies on its floor under it, or as far
## along the sun as it is raised.
func _shadow_follows(shadows: Node3D, drawn: Dictionary) -> bool:
	var part: Node3D = drawn.part
	var box: AABB = shadows.global_transform.affine_inverse() * part.global_transform * (part.get_meta(ContactShadows.MOVER_META).box as AABB)
	var at: Vector3 = (drawn.transform as Transform3D).origin
	var raised := maxf(box.get_center().y - (at.y - ContactShadows.SHADE_TOP), 0.0)
	return Vector2(at.x - box.get_center().x, at.z - box.get_center().z).length() <= raised * ContactShadows.SUN_REACH + 0.01

func _tweens() -> int:
	return get_processed_tweens().size()

func _check_play() -> void:
	var home := await _home(Vector2i(1280, 720), _everything(), _all_hard())
	var stage: Control = home.stage
	var world: Node3D = home.world
	var layer: Node3D = home.layer
	await _settle(layer)
	var cues: Array = []
	var heard: Array = []
	var water: Array = []
	stage.play_cue = func(cue: String, variant: int) -> void:
		if cue in WATER_CUES: water.append([cue, variant])
		else:
			cues.append(cue)
			heard.append([cue, variant])
	var shadows: Node3D = world.contact_shadows
	var measured := 0
	for id: String in layer.shown_ids():
		var rest := _pose(layer, id)
		var tap_start := Time.get_ticks_msec()
		cues.clear()
		heard.clear()
		water.clear()
		_check(stage.play_keepsake(id) and stage.keepsake_playing(), "%s plays" % id)
		_check(not stage.play_keepsake(id), "A second tap while %s plays is ignored" % id)
		var moved := false
		var asked := false
		var parts: Array = layer.prop_node(id).get_meta(ContactShadows.MOVERS_META, {}).get("movers", [])
		var live_most := 0
		var strays := 0
		while stage.keepsake_playing() and Time.get_ticks_msec() - tap_start < 6800:
			await process_frame
			moved = moved or _pose(layer, id) != rest
			# Its moving parts' live shadows, where they stand this frame.
			shadows.refresh()
			live_most = maxi(live_most, shadows.part_shadows().size())
			for drawn: Dictionary in shadows.part_shadows(): strays += int(not parts.has(drawn.part) or not _shadow_follows(shadows, drawn))
			if not asked and Time.get_ticks_msec() - tap_start > 1000:
				asked = true
				_check(not stage.play_keepsake(id), "A tap halfway through %s neither stacks nor restarts it" % id)
		_check(moved, "%s moves its parts while it plays" % id)
		measured += parts.size()
		_check(live_most == parts.size() and strays == 0, "%s draws a live shadow under each of its moving parts while it plays, following it: %d of %d, %d astray" % [id, live_most, parts.size(), strays])
		# A long tap may take up to 5.65 s (test_keepsake_props.gd LONG_TAPS), the
		# Rolling Rail 6.6 s (RAIL_TOTAL there); the rest 4.5 s.
		var limit := 6800 if id == "rolling-home" else 5850 if id in LONG_TAPS else 4700
		_check(not stage.keepsake_playing() and Time.get_ticks_msec() - tap_start <= limit, "%s finishes within its time: %d ms" % [id, Time.get_ticks_msec() - tap_start])
		await process_frame
		# The lighthouse holds its end (test_keepsake_held.gd); let go here.
		if layer.holding(id): layer._release(id)
		_check(_pose(layer, id) == rest, "%s ends in exactly its rest pose" % id)
		shadows.refresh()
		_check(shadows.part_shadows().is_empty(), "%s at rest draws no live shadow" % id)
		var keepsake: Dictionary = States.entries()[States.entries().map(func(entry: Dictionary) -> String: return entry.id).find(id)].keepsake
		if BELLS_HEARD.has(id): _check(heard == BELLS_HEARD[id], "%s strikes each bell it has in turn, each at its own pitch: %s" % [id, heard])
		else: _check(cues.size() == keepsake.sounds.size() and cues == keepsake.sounds.values(), "%s plays one fixed cue per beat: %s" % [id, cues])
		_check(water == WATER_HEARD.get(id, []), "%s plays its water at its moments, each drop of a run at its own pitch: %s" % [id, water])
		_check(layer.prop_node(id).get_node_or_null("Tap") == null, "%s frees what it made for the tap" % id)
	_check(measured >= 10, "The keepsakes' moving parts are measured for shadows: %d" % measured)
	# Every floor baked again only round what played is what a whole bake makes.
	var patched := {}
	for overlay: Dictionary in shadows.overlays(): patched[overlay.ground] = _shade_bytes(overlay)
	shadows._baked.clear()
	ContactShadows.touch()
	for frame in range(120):
		await process_frame
		if shadows.settled(): break
	var rebaked: Array = shadows.overlays()
	_check(rebaked.size() == patched.size() and rebaked.all(func(overlay: Dictionary) -> bool: return patched.get(overlay.ground) == _shade_bytes(overlay)), "Home's floors, baked again round each keepsake that played, are what a whole bake makes")
	# Reduce motion: parts jump to the lit pose, hold, and go back; nothing slides.
	world.reduced_motion = true
	var well_rest := _pose(layer, "the-wishing-well")
	stage.play_keepsake("the-wishing-well")
	var lit := _pose(layer, "the-wishing-well")
	await create_timer(0.3).timeout
	_check(_pose(layer, "the-wishing-well") == lit, "With Reduce motion nothing slides: the lit pose holds")
	await create_timer(0.9).timeout
	_check(not stage.keepsake_playing() and _pose(layer, "the-wishing-well") == well_rest, "and after a moment everything is back at rest")
	for id: String in WATER_HEARD:
		# A chapter not released yet has no keepsake on Home.
		if not layer.shown_ids().has(id): continue
		cues.clear()
		water.clear()
		stage.play_keepsake(id)
		await create_timer(0.1).timeout
		layer.stop_play()
		var base: String = States.entries()[States.entries().map(func(entry: Dictionary) -> String: return entry.id).find(id)].keepsake.sounds.base
		_check(cues == [base] and water.is_empty(), "With Reduce motion %s plays its base cue alone, no water: %s %s" % [id, cues, water])
	world.reduced_motion = false
	# A tap on another keepsake ends the first in its rest pose and plays the new one.
	var well_pose := _pose(layer, "the-wishing-well")
	stage.play_keepsake("the-wishing-well")
	await create_timer(1.0).timeout
	_check(stage.play_keepsake("first-steps"), "A tap on another keepsake while one plays plays the new one (%s)" % [layer._play.get("id", "-")])
	_check(_pose(layer, "the-wishing-well") == well_pose, "and puts the first at rest")
	layer.stop_play()
	# A keepsake earned while Home is open plays once its set is drawn, never as an outline.
	var partial: Array[Dictionary] = _cleared("first-steps", true, false)
	stage.set_hard({}, true)
	stage.set_keepsakes(partial)
	await _settle(layer)
	var earned: Array[Dictionary] = partial.duplicate(true)
	_cleared("relay-isles", true, false, earned)
	stage.set_keepsakes(earned)
	layer.select_id("relay-isles")
	_check(not layer.playable("relay-isles"), "A keepsake still drawn as an outline is not playable")
	_check(not stage.play_keepsake("relay-isles"), "A keepsake still drawn as an outline does not play: %s" % [layer.selected_item()])
	_check(not layer.selected_item().playable and layer.selected_item().id == "relay-isles", "and offers no action: %s" % [layer.selected_item()])
	await _settle(layer)
	_check(layer.playable("relay-isles") and stage.play_keepsake("relay-isles"), "and plays once its rebuilt set is drawn")
	layer.stop_play()
	stage.set_hard(_all_hard(), true)
	stage.set_keepsakes(_everything())
	await _settle(layer)
	# A state change during a tap waits for it to end.
	var builds: int = layer.builds
	stage.play_keepsake("the-wishing-well")
	stage.set_hard({}, true)
	await create_timer(1.0).timeout
	_check(layer.builds == builds and stage.keepsake_playing(), "A rebuild waits while a keepsake plays")
	await _settle(layer)
	_check(layer.builds == builds + 1 and not stage.keepsake_playing(), "and comes once the tap has ended")
	# Leaving Home mid tap leaves no Tween behind.
	stage.set_hard(_all_hard(), true)
	await _settle(layer)
	stage.play_keepsake("sleeping-lighthouse")
	await create_timer(0.3).timeout
	_check(_tweens() > 0, "A tap runs a Tween")
	stage.free()
	await process_frame
	await process_frame
	_check(_tweens() == 0, "Leaving Home mid tap leaves no Tween")
	home.viewport.free()
	await process_frame

## The box holds the browser, a status line and the count, at one height.
func _box_state(size: Vector2i, state: String) -> void:
	var items: Array[Dictionary] = []
	var hard := {}
	match state:
		"few": _cleared("first-steps", true, false, items)
		"pair":
			_cleared("first-steps", true, true, items)
			hard = {"first-steps@2": {"solo": true, "together": false}}
		"all":
			items = _everything()
			hard = _all_hard()
	var home := await _home(size, items, hard)
	var stage: Control = home.stage
	var layer: Node3D = home.layer
	var context := " (%s, %s)" % [state, size]
	var box: Control = stage._keepsake_box
	var screen := Rect2(Vector2.ZERO, Vector2(size))
	var box_rect := box.get_global_rect()
	var hint_rect: Rect2 = stage._hint.get_global_rect()
	_check(box.is_visible_in_tree() and screen.encloses(box_rect) and screen.encloses(hint_rect), "Box and hint stay on screen" + context)
	_check(not box_rect.intersects(hint_rect), "The box never meets the bottom-right hint" + context)
	_check(box_rect.position.x >= stage._stage_rect().position.x - 0.5 and absf(box_rect.get_center().x - stage._stage_rect().get_center().x) <= 1.0, "The box is centred in the island stage" + context)
	box_heights[state] = box_rect.size.y
	var count: Label = stage._keepsake_count
	var status: Label = stage._keepsake_status
	_check(count.is_visible_in_tree() and count.get_global_rect().size.x <= box_rect.size.x, "The count fits the box" + context)
	var font := count.get_theme_font("font")
	_check(font.get_string_size(layer.widest_count(), HORIZONTAL_ALIGNMENT_LEFT, -1, count.get_theme_font_size("font_size")).x <= stage._keepsake_count.custom_minimum_size.x + 0.5, "The widest count line fits on one line" + context)
	_check(status.is_visible_in_tree() and status.text in layer.every_line() and status.get_global_rect().end.y <= count.get_global_rect().position.y + 0.5, "A status line sits above the count: %s%s" % [status.text, context])
	match state:
		"none":
			_check(count.text == PlayerCopy.KEEPSAKE_COUNT % [0, States.entries().size()] and status.text == PlayerCopy.KEEPSAKE_NEXT % States.entries()[0].title, "With nothing earned the card points at the first chapter" + context)
		"pair":
			stage.select_keepsake("first-steps")
			_check(status.text == PlayerCopy.KEEPSAKE_WANTS_TOP % PlayerCopy.KEEPSAKE_BELL_ARCH_TOP, "Cleared together and on Hard, the card asks for Hard with a friend: %s%s" % [status.text, context])
		"all":
			_check(status.text == PlayerCopy.KEEPSAKE_DONE % PlayerCopy.KEEPSAKE_BELL_ARCH_ACTION.to_lower() or status.text.begins_with(PlayerCopy.KEEPSAKE_DONE.get_slice("%", 0)), "Everything earned invites a tap" + context)
	var item: Dictionary = layer.selected_item()
	var marks: Control = stage._keepsake_variant_icons
	var together := marks.get_node("KeepsakeTogether") as TextureRect
	var hard_mark: Control = marks.get_node("KeepsakeHard")
	_check(stage._keepsake_title.text == str(item.name) and together.self_modulate == (Card.TOGETHER_LIT if item.together else Card.DIM) and hard_mark.look == (HardMode.DONE if item.hard else HardMode.OPEN), "The card names the keepsake with lit or faint upgrade marks" + context)
	var title_rect: Rect2 = stage._keepsake_title.get_global_rect()
	for mark: Node in marks.get_children():
		if (mark as Control).visible: _check((mark as Control).get_global_rect().position.x >= title_rect.end.x - 0.5, "Upgrade marks follow the title without overlapping it" + context)
	for child: Control in [stage._keepsake_controls.get_child(0), stage._keepsake_controls.get_child(2)]:
		_check(box_rect.encloses(child.get_global_rect()), "Browser buttons stay inside the box" + context)
		_check(not child.get_global_rect().intersects(title_rect), "The title stays clear of the paging buttons" + context)
	_check(not stage._allowed(box_rect.get_center()), "The box never starts a camera gesture" + context)
	await _close(home)

## Explore walks the gold spirit with the joystick, the camera follows, a
## keepsake walked up to is named and its action offered, and Back restores Home.
func _check_explore() -> void:
	for size: Vector2i in [Vector2i(1560, 720), Vector2i(1280, 720)]:
		var home := await _home(size, _everything(), _all_hard())
		var stage: Control = home.stage
		var world: Node3D = home.world
		var layer: Node3D = home.layer
		await _settle(layer)
		var context := " at %s" % size
		var menu := Control.new()
		home.viewport.add_child(menu)
		var button: Button = stage._explore_button
		var spirit: Node3D = world.actors.a
		var start := spirit.position
		button.pressed.emit()
		var stick: Control = stage._stick
		_check(stage.is_exploring() and not menu.visible and stick.is_visible_in_tree(), "Explore hides the menu and shows the joystick" + context)
		stick.value = Vector2(1, 0)
		for frame in range(45): stage._process(1.0 / 30.0)
		_check(spirit.position.distance_to(start) > 0.5 and layer.walkable(spirit.position), "The joystick walks the spirit on solid ground" + context)
		stick.value = Vector2(-1, 1)
		var always_solid := true
		var never_inside := true
		for frame in range(240):
			stage._process(1.0 / 30.0)
			always_solid = always_solid and layer.walkable(spirit.position)
			never_inside = never_inside and not layer.blocks(spirit.position, 0.01)
		_check(always_solid and never_inside, "The spirit never walks off the islands or into a keepsake" + context)
		stick.value = Vector2.ZERO
		var well: Transform3D = layer.slot_transform("the-wishing-well")
		spirit.position = well * Vector3(0.0, 0, 1.05)
		stage._process(1.0 / 30.0)
		var action: Button = stage._explore_action
		_check(layer.selected_item().id == "the-wishing-well" and stage._keepsake_title.text == PlayerCopy.KEEPSAKE_WISHING_WELL_NAME, "Walking up to a keepsake names it" + context)
		_check(action.is_visible_in_tree() and action.text == PlayerCopy.KEEPSAKE_WISHING_WELL_ACTION and Rect2(Vector2.ZERO, Vector2(size)).encloses(action.get_global_rect()) and not action.get_global_rect().intersects(stick.get_global_rect()), "The action button offers its action, on screen, clear of the joystick" + context)
		_check(not stage._allowed(action.get_global_rect().get_center()), "The action button never starts a camera gesture" + context)
		action.pressed.emit()
		_check(stage.keepsake_playing(), "Pressing the action plays the keepsake" + context)
		action.pressed.emit()
		_check(stage.keepsake_playing(), "A second press while it plays changes nothing" + context)
		layer.stop_play()
		spirit.position = Vector3(-3.3, 0, 1.6)
		stage._process(1.0 / 30.0)
		_check(not action.visible, "Walking away hides the action" + context)
		stage._explore_back.pressed.emit()
		_check(not stage.is_exploring() and menu.visible and spirit.position == start and not action.visible, "Back returns to the normal Home" + context)
		await _close(home)

## In Explore, walking into the other pip is the levels' bonk: a stop where they touch,
## once until they part, with its stars and sound; steering off gets round, and where there
## is no room to go round (the bridge) the walked pip squeezes past.
func _check_bump() -> void:
	for reduced: bool in [false, true]:
		var home := await _home(Vector2i(1560, 720), [])
		var stage: Control = home.stage
		var world: Node3D = home.world
		var context := " (Reduce motion)" if reduced else ""
		world.reduced_motion = reduced
		var heard: Array = []
		var taps := [0]
		stage.play_cue = func(cue: String, _variant: int) -> void: heard.append(cue)
		stage.play_haptic = func() -> void: taps[0] += 1
		stage._explore_button.pressed.emit()
		var walker: Node3D = world.actors.a
		var other: Node3D = world.actors.b
		var at: Vector3 = stage._floor.get_center().x * Vector3.RIGHT + stage._floor.get_center().y * Vector3.BACK
		other.position = at
		# It stays put: the walk under test is the player's.
		stage._goals.b = at
		stage._rests.b = 1000.0
		walker.position = at - Vector3(1.2, 0, 0)
		stage._explore_last = walker.position
		var touch: float = stage.PipContact.BODY_CM * 0.01
		var into := _push_toward(Vector3.RIGHT)
		stage._stick.value = into
		var waited := 0
		while heard.is_empty() and waited < 60:
			_frames(stage, world, 1)
			waited += 1
		_check(walker.expression_target() == &"surprised" and other.expression_target() == &"surprised" and world.pip_life.bonk._bursts.size() == 1, "Both start, with the little stars" + context)
		_frames(stage, world, 60)
		var apart := walker.position.distance_to(other.position)
		_check(apart >= touch - 0.011 and apart < touch + 0.09, "The walked pip stops where the two touch: %.2f%s" % [apart, context])
		_check(heard == ["pips_bonk"] and taps[0] == 1, "One sound and one tap while the stick stays held: %s, %d%s" % [heard, taps[0], context])
		_check(other.position == at and world.pip_life.bonk._bursts.is_empty(), "Nobody is pushed, and the stars are gone" + context)
		stage._stick.value = -into
		_frames(stage, world, 20)
		stage._stick.value = into
		_frames(stage, world, 40)
		_check(heard.size() == 2, "Parting and walking in again bonks again: %d%s" % [heard.size(), context])
		stage._stick.value = _push_toward(Vector3(0.4, 0, 1).normalized())
		_frames(stage, world, 12)
		stage._stick.value = into
		_frames(stage, world, 45)
		_check(walker.position.x > other.position.x + touch, "Steering round gets past: %s%s" % [walker.position - other.position, context])
		await _close(home)
	var narrow := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var stage: Control = narrow.stage
	var world: Node3D = narrow.world
	await _settle(narrow.layer)
	var bridge: Dictionary = world.current_level.get("bridge", {})
	var gap: Array = world.current_level.get("gap", [-150, 150])
	var z := float(bridge.get("z", 0)) / 100.0
	var walker: Node3D = world.actors.a
	var other: Node3D = world.actors.b
	stage._explore_button.pressed.emit()
	walker.position = (world.bridge_cranks["home"].plate as RefCounted).root.global_position
	_frames(stage, world, 90)
	other.position = Vector3(float(gap[0] + gap[1]) / 200.0, 0, z)
	stage._goals.b = other.position
	stage._rests.b = 1000.0
	walker.position = Vector3(float(gap[0]) / 100.0 - 0.3, 0, z)
	stage._explore_last = walker.position
	stage._stick.value = _push_toward(Vector3.RIGHT)
	_frames(stage, world, 120)
	_check(walker.position.x > other.position.x + 0.5, "On the bridge, with no room round, the walked pip squeezes past: %s" % walker.position)
	await _close(narrow)

## A pip walking straight at a keepsake's middle, from every side, stops
## outside its model's base: the wall outlines of its real still meshes
## (Reach.bases, door steps left out), so a solid
## smaller than the model (the lighthouse's) cannot let the pip stand in a wall.
func _check_base_walk() -> void:
	var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var layer: Node3D = home.layer
	await _settle(layer)
	for id: String in layer.shown_ids():
		var builder: RefCounted = layer._builders[id]
		var placed: Transform3D = layer.slot_transform(id)
		var bases: Array[PackedVector2Array] = []
		var bounds := Rect2()
		for hull: PackedVector2Array in Reach.bases(layer, builder, layer.current_props()[id].state):
			var outline := PackedVector2Array()
			for corner: Vector2 in hull:
				var at := placed * Vector3(corner.x, 0, corner.y)
				outline.append(Vector2(at.x, at.z))
			bases.append(outline)
			bounds = _polygon_rect(outline) if bases.size() == 1 else bounds.merge(_polygon_rect(outline))
		if bases.is_empty(): continue
		var middle := bounds.get_center()
		var inside := ""
		for angle in range(8):
			var way := Vector2.from_angle(angle * TAU / 8.0)
			var at := Vector3(middle.x, 0, middle.y) + Vector3(way.x, 0, way.y) * (bounds.size.length() * 0.5 + 1.0)
			for step in range(600):
				var next := at + Vector3(-way.x, 0, -way.y) * 0.02
				if layer.blocks_step(at, next, Layer.WALK_CLEARANCE): break
				at = next
			for outline: PackedVector2Array in bases:
				if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), outline): inside = "%s stopped at %s inside its base %s" % [id, at, _polygon_rect(outline)]
		_check(inside.is_empty(), "A pip walking at %s's middle stops outside its model's base: %s" % [id, inside])
	await _close(home)

## A pip walking at the lighthouse from every side (24 spokes at its middle, and
## its door, steps and porch corners from the front and along the porch) stops
## outside the keep as drawn (the triangles of its stone and door meshes lower
## than 0.7 m: foot, porch, steps), at rest and on Hard's plinth; and the jetty's
## end, where the lamp wakes, is still reached.
func _check_lighthouse_walk() -> void:
	var id := "sleeping-lighthouse"
	var walks: Array = []
	for angle in range(24): walks.append([Vector2.ZERO, Vector2.from_angle(angle * TAU / 24.0)])
	for aim: Vector2 in [Vector2(0, 0.88), Vector2(0.42, 1.0), Vector2(-0.42, 1.0), Vector2(0.65, 0.9), Vector2(-0.65, 0.9), Vector2(0.6, 0.6), Vector2(-0.6, 0.6)]:
		walks.append([aim, Vector2(0, -1)])
	for aim: Vector2 in [Vector2(0.69, 0.5), Vector2(-0.69, 0.5), Vector2(0.45, 1.0), Vector2(-0.45, 1.0)]:
		walks.append([aim, Vector2(-signf(aim.x), 0)])
	for variant: Array in [["rest", {}], ["hard", _all_hard()]]:
		var home := await _home(Vector2i(1560, 720), _everything(), variant[1])
		var layer: Node3D = home.layer
		await _settle(layer)
		var builder: RefCounted = layer._builders[id]
		var placed: Transform3D = layer.slot_transform(id)
		var drawn: Array[PackedVector2Array] = Reach.low_triangles(layer, builder, layer.current_props()[id].state, ["keep", "door"], 0.7)
		_check(not drawn.is_empty(), "The lighthouse keep's drawn base is measured (%s)" % variant[0])
		var inside := ""
		for walk: Array in walks:
			var aim: Vector2 = walk[0]
			var way: Vector2 = walk[1]
			var start := aim - way * 2.0
			var at := placed * Vector3(start.x, 0, start.y)
			var step := (placed * Vector3(way.x, 0, way.y) - placed * Vector3.ZERO).normalized() * 0.02
			for tick in range(600):
				if layer.blocks_step(at, at + step, Layer.WALK_CLEARANCE): break
				at += step
			var local := placed.affine_inverse() * at
			for tri: PackedVector2Array in drawn:
				if Geometry2D.point_is_inside_triangle(Vector2(local.x, local.z), tri[0], tri[1], tri[2]): inside = "from %s along %s stopped at %s, inside the drawn keep" % [aim, way, Vector2(local.x, local.z)]
		_check(inside.is_empty(), "A pip walking at the lighthouse (%s) stops outside the keep as drawn: %s" % [variant[0], inside])
		var jetty: Vector3 = layer.trigger_point(id)
		_check(layer.walkable(jetty) and not layer.blocks(jetty, Layer.WALK_CLEARANCE), "The lighthouse jetty's end stays reachable (%s)" % variant[0])
		await _close(home)

## The rides that carry the pip, and how each is checked: its Explore action,
## how high the ride takes the pip, and its far side in its own frame, where the
## action must still be offered (behind the steps, behind the stand, past the pool).
const RIDES := {
	"high-and-low": {"action": PlayerCopy.KEEPSAKE_GIANT_STEPS_ACTION, "high": 1.1, "far": Rect2(-9, -9, 18, 8.5)},
	"rolling-home": {"action": PlayerCopy.KEEPSAKE_ROLLING_RAIL_ACTION, "high": 1.5, "far": Rect2(-9, -9, 18, 8.7)},
	"turn-of-the-tide": {"action": PlayerCopy.KEEPSAKE_SLIPWAY_ACTION, "high": 0.4, "far": Rect2(1.0, -9, 8, 10)},
	"the-falls": {"action": PlayerCopy.THE_FALLS_KEEPSAKE_ACTION, "high": 1.3, "far": Rect2(-9, 0.7, 7.3, 9)},
	"fog-marsh": {"action": PlayerCopy.FOG_MARSH_KEEPSAKE_ACTION, "high": 0.15, "far": Rect2(1.3, -9, 8, 18)},
}

## Every spot, in a ride's own frame, where its Explore action shows but the
## pip does not stand at its start (builder ride_start()).
func _ride_spots(layer: Node3D, id: String) -> Array[Vector3]:
	var placed: Transform3D = layer.slot_transform(id)
	var builder: RefCounted = layer._builders[id]
	var state: Dictionary = layer.current_props()[id].state
	var reach: Rect2 = (builder.footprint() as Rect2).grow(Stage.EXPLORE_NOTICE)
	var spots: Array[Vector3] = []
	for x in range(floori(reach.position.x / 0.2), ceili(reach.end.x / 0.2) + 1):
		for z in range(floori(reach.position.y / 0.2), ceili(reach.end.y / 0.2) + 1):
			var local := Vector3(x * 0.2, 0, z * 0.2)
			var at := placed * local
			if not layer.walkable(at) or layer.nearest(at, Stage.EXPLORE_NOTICE) != id or builder.ride_start(state, local) == null: continue
			spots.append(local)
	return spots

## Spots in a ride's own frame under its low dip, clear of the solids beneath
## it, where the action shows: where a pip stands when the rail appears over it.
func _under_dip(layer: Node3D, id: String) -> Array[Vector3]:
	var placed: Transform3D = layer.slot_transform(id)
	var builder: RefCounted = layer._builders[id]
	var spots: Array[Vector3] = []
	for rect: Rect2 in builder.ride_overhead(layer.current_props()[id].state):
		var inner := rect.grow(-0.1)
		for x in range(5):
			for z in range(4):
				var local := Vector3(inner.position.x + inner.size.x * x / 4.0, 0, inner.position.y + inner.size.y * z / 3.0)
				var at := placed * local
				if layer._ground(at) and not layer.blocks(at, Layer.WALK_CLEARANCE, id) and layer.nearest(at, Stage.EXPLORE_NOTICE) == id: spots.append(local)
	return spots

## The way round (ride_approach.gd): a pip standing in a room's square corner,
## as far from the solid as it may walk, still finds a way whose first leg
## keeps that far, and one nearer finds none; ground under a low overhead part
## is kept off, and from under it the pip leaves by the nearest side first; a
## way that would only exist through it is none.
func _check_ride_route() -> void:
	var Approach: GDScript = load("res://presentation/keepsakes/ride_approach.gd")
	var anywhere := func(_at: Vector2) -> bool: return true
	var block: Array[Rect2] = [Rect2(0, 0, 1, 1)]
	var corner := Vector3(-0.09, 0, -0.09)
	var hops: Array[Vector3] = Approach.route(corner, Vector3(0.5, 0, 2.0), block, 0.12, anywhere)
	var kept := hops.size() > 1
	for index in range(1, hops.size()):
		for sample in range(11):
			var at: Vector3 = hops[index - 1].lerp(hops[index], sample / 10.0)
			kept = kept and Layer._rect_distance(block[0], Vector2(at.x, at.z)) >= 0.11 - 0.0001
	_check(kept, "From a solid's corner the way round keeps the pip's room: %d hops" % hops.size())
	_check(Approach.route(Vector3(-0.07, 0, -0.07), Vector3(0.5, 0, 2.0), block, 0.12, anywhere).is_empty(), "and from nearer than its room there is none")
	var overhead: Array[Rect2] = [Rect2(-1, 0.5, 2, 1)]
	var none: Array[Rect2] = []
	var round_it: Array[Vector3] = Approach.route(Vector3(0, 0, 0), Vector3(0, 0, 2.5), none, 0.12, anywhere, overhead)
	_check(round_it.size() > 2 and round_it.all(func(at: Vector3) -> bool: return not overhead[0].grow(-0.02).has_point(Vector2(at.x, at.z))), "The way round goes past a low overhead part's ends: %d hops" % round_it.size())
	var out: Array[Vector3] = Approach.route(Vector3(0.2, 0, 1.3), Vector3(-2.0, 0, 0), none, 0.12, anywhere, overhead)
	var under := out.map(func(at: Vector3) -> bool: return overhead[0].grow(-0.02).has_point(Vector2(at.x, at.z)))
	_check(out.size() > 2 and under[0] and not under.slice(1).has(true) and out[1].z > 1.5, "and from under it the pip hops out by the nearest side, then round: %s" % [out])
	_check(Approach.route(Vector3(0, 0, 0), Vector3(0, 0, 2.5), none, 0.12, func(at: Vector2) -> bool: return absf(at.x) < 0.8, overhead).is_empty(), "With no ground round it there is no way, so the ride plays as a tap")

## A ride's action pressed in Explore from anywhere but its start (beside or
## behind the Giant Steps, the Rolling Rail's stand or the Turn of the Tide's
## pool), in every look (plain, Together, Hard, and all three with the gold
## top): the pip hops round on open ground, never into a solid or the pool, to
## where the ride starts (off the ground under the rail's low dip), rides and
## lands on open ground. Back while it hops
## round ends the ride at once; Reduce motion lands it with no hops. A pip
## already at the start rides at once. The Giant Steps send no ball in
## Explore, and a tap outside Explore still sends it.
func _check_explore_rides() -> void:
	var Parts: GDScript = load("res://presentation/keepsakes/keepsake_parts.gd")
	var is_ball := func(part: Node) -> bool: return part is MeshInstance3D and (part as MeshInstance3D).mesh == Parts.low_sphere(0.12)
	for id: String in RIDES:
		# A chapter not released yet has no keepsake on Home.
		if not States.entries().any(func(entry: Dictionary) -> bool: return entry.id == id): continue
		var ride: Dictionary = RIDES[id]
		var key := ""
		for eligible: String in HardMode.eligible_keys():
			if eligible.begins_with(id): key = eligible
		var looks := {
			"plain": [_cleared(id, true, false), {}],
			"together": [_cleared(id, true, true), {}],
			"hard": [_cleared(id, true, false), {key: {"solo": true, "together": false}}],
			"all": [_everything(), _all_hard()],
		}
		for look: String in looks:
			var home := await _home(Vector2i(1560, 720), looks[look][0], looks[look][1])
			var stage: Control = home.stage
			var layer: Node3D = home.layer
			var spirit: Node3D = home.world.actors.a
			await _settle(layer)
			stage._explore_button.pressed.emit()
			var placed: Transform3D = layer.slot_transform(id)
			var builder: RefCounted = layer._builders[id]
			var state: Dictionary = layer.current_props()[id].state
			var action: Button = stage._explore_action
			var spots := _ride_spots(layer, id)
			var far := spots.filter(func(local: Vector3) -> bool: return (ride.far as Rect2).has_point(Vector2(local.x, local.z)))
			_check(not far.is_empty(), "%s's action is offered on its far side (%s): %d spots, %d far" % [id, look, spots.size(), far.size()])
			# From every spot that offers it there is a way round, so none plays as a tap.
			var Approach: GDScript = load("res://presentation/keepsakes/ride_approach.gd")
			var ground := func(at: Vector2) -> bool: return layer.approach_ground(id, placed * Vector3(at.x, 0, at.y))
			var stuck := spots.filter(func(at: Vector3) -> bool: return Approach.route(at, builder.ride_start(state, at), layer.current_props()[id].solids, Layer.WALK_CLEARANCE, ground, builder.ride_overhead(state)).is_empty())
			_check(stuck.is_empty(), "From every spot offering %s there is a way round (%s): none from %s" % [id, look, stuck])
			# From its start it rides at once.
			var start: Vector3 = builder.ride_start(state, Vector3(0, 0, -9))
			_check(builder.ride_start(state, start) == null and layer.walkable(placed * start), "%s's start is on open ground (%s)" % [id, look])
			spirit.position = placed * start
			stage._explore_last = spirit.position
			stage._explore_recheck = true
			stage._process(1.0 / 30.0)
			action.pressed.emit()
			_check(layer.riding() and (layer._play.anim.rider_from as Vector3).distance_to(start) < 0.001, "and from there it rides at once (%s %s)" % [id, look])
			layer.stop_play()
			var overhead: Array[Rect2] = builder.ride_overhead(state)
			var tried: Array[Vector3] = []
			for index in range(0, spots.size(), maxi(1, spots.size() / 8)): tried.append(spots[index])
			if not far.is_empty(): tried.append_array([far[0], far[far.size() - 1]])
			# And from under a low overhead part (the rail's dip), which the pip
			# never walks under but stands under when the rail appears over it.
			var under_dip := _under_dip(layer, id)
			_check(spots.all(func(at: Vector3) -> bool: return not overhead.any(func(rect: Rect2) -> bool: return rect.grow(-0.02).has_point(Vector2(at.x, at.z)))), "No spot offering %s is under its low dip (%s)" % [id, look])
			if not under_dip.is_empty(): tried.append(under_dip[under_dip.size() / 2])
			_check(overhead.is_empty() or not under_dip.is_empty(), "%s is offered from under its low dip too (%s)" % [id, look])
			for local: Vector3 in tried:
				var label := "%s %s from %s" % [id, look, local]
				var at := placed * local
				var goal: Vector3 = placed * (builder.ride_start(state, local) as Vector3)
				spirit.position = at
				stage._explore_last = at
				stage._explore_recheck = true
				stage._process(1.0 / 30.0)
				_check(action.is_visible_in_tree() and action.text == ride.action, "The action offers the ride (%s)" % label)
				action.pressed.emit()
				_check(layer.riding(), "and it carries the pip (%s)" % label)
				if not layer.riding():
					layer.stop_play()
					continue
				_check((layer._play.anim.spawned as Array).filter(is_ball).is_empty(), "and sends no ball (%s)" % label)
				var tween: Tween = layer._play.tween
				var clear := true
				# Off the ground under a low overhead part, once out from under it.
				var under := func(at: Vector3) -> bool: return overhead.any(func(rect: Rect2) -> bool: return rect.grow(-0.02).has_point(Vector2(at.x, at.z)))
				var out_from_under: bool = not under.call(local)
				var arrived := false
				var risen := 0.0
				var frames := 0
				while layer.riding() and frames < 600:
					frames += 1
					tween.custom_step(1.0 / 30.0)
					if not layer.riding(): break
					var flat := Vector3(spirit.position.x, 0, spirit.position.z)
					# Until it reaches the start it hops round on open ground, out of every solid.
					var here: Vector3 = placed.affine_inverse() * flat
					if not arrived:
						var below: bool = under.call(here)
						var in_dip := overhead.any(func(rect: Rect2) -> bool: return rect.has_point(Vector2(here.x, here.z)))
						clear = clear and layer._ground(flat) and not layer.blocks(flat, Layer.WALK_CLEARANCE - 0.015, id if in_dip else "") and not (below and out_from_under)
						out_from_under = out_from_under or not below
					arrived = arrived or flat.distance_to(goal) < 0.05
					if arrived: risen = maxf(risen, spirit.position.y)
				_check(clear and arrived, "The pip hops round on open ground to the start, never through it (%s)" % label)
				_check(risen > float(ride.high), "then rides (%s): %.2f high" % [label, risen])
				_check(not layer.riding() and spirit.position.y == 0.0 and layer.walkable(spirit.position), "and lands on open ground (%s): %s" % [label, spirit.position])
				layer.stop_play()
			if look == "all" and not far.is_empty():
				# Back pressed while the pip hops round: the ride ends at once.
				var back_from: Vector3 = placed * (far[0] as Vector3)
				spirit.position = back_from
				stage._explore_last = back_from
				stage._process(1.0 / 30.0)
				action.pressed.emit()
				(layer._play.tween as Tween).custom_step(0.2)
				stage._explore_back.pressed.emit()
				_check(not layer.playing() and not layer.riding() and spirit.position.y == 0.0, "Back while the pip hops round %s ends the ride at once" % id)
				stage._explore_button.pressed.emit()
				# Reduce motion: no hops, and the pip lands where the ride ends.
				home.world.reduced_motion = true
				spirit.position = back_from
				stage._explore_last = back_from
				stage._process(1.0 / 30.0)
				action.pressed.emit()
				var calm: RefCounted = layer._play.anim
				_check(layer.riding() and calm.spawned.filter(is_ball).is_empty() and spirit.position == back_from, "With Reduce motion %s still carries the pip, with no ball and no hops" % id)
				var landing: Variant = calm.landing
				(layer._play.tween as Tween).custom_step(Layer.REDUCED_HOLD + 0.1)
				_check(not layer.riding() and landing is Vector3 and spirit.position == landing and layer.walkable(spirit.position) and spirit.position.distance_to(back_from) > 0.3, "and lands it where the ride ends (%s): %s" % [id, spirit.position])
				layer.stop_play()
				home.world.reduced_motion = false
			stage._explore_back.pressed.emit()
			if id == "high-and-low":
				# Outside Explore a tap still sends the ball, and the pip stays put.
				var still: Vector3 = spirit.position
				_check(stage.play_keepsake(id) and not layer.riding(), "A tap on the Giant Steps plays without carrying the pip (%s)" % look)
				_check((layer._play.anim.spawned as Array).any(is_ball) and spirit.position == still, "and sends the ball (%s)" % look)
				layer.stop_play()
			await _close(home)

## Leaving Explore by Back or the system Back, the spirits roam Home again,
## even when the other spirit has wandered to where the explorer is put back.
## While the explorer is away on the isles, the other spirit roams its own
## island out of view, clear of the keepsakes and their triggers and stays.
func _check_explore_roam() -> void:
	var away := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	await _settle(away.layer)
	var other: Node3D = away.world.actors.b
	away.stage._explore_button.pressed.emit()
	var far: Vector3 = away.layer.slot_transform("high-and-low") * Vector3(0.4, 0, 2.2)
	away.world.actors.a.position = far
	away.stage._explore_last = far
	away.stage._explore_recheck = true
	var roamed := 0.0
	var kept_clear := true
	var was_clear := false
	for frame in range(600):
		var before := other.position
		_frames(away.stage, away.world, 1)
		roamed += other.position.distance_to(before)
		kept_clear = kept_clear and away.stage._floor.has_point(Vector2(other.position.x, other.position.z)) and not away.layer.blocks(other.position, Stage.SPIRIT_CLEARANCE - 0.01) and not (away.layer.near_trigger(other.position, Stage.TRIGGER_ROOM - 0.01) and not away.layer.near_trigger(before, Stage.TRIGGER_ROOM - 0.01))
		# Once clear of every trigger's room it never stands on a trigger or in a stay.
		was_clear = was_clear or not away.layer.near_trigger(other.position, Stage.TRIGGER_ROOM)
		if was_clear: kept_clear = kept_clear and not away.layer.near_trigger(other.position, 0.0)
	var seen: Vector2 = away.world.camera.unproject_position(away.world.to_global(other.position))
	_check(not Rect2(Vector2.ZERO, Vector2(1560, 720)).has_point(seen), "The explorer's walk takes the other spirit out of view: %s" % seen)
	_check(roamed > 1.0, "Out of view, the other spirit keeps roaming its island: %.2f m" % roamed)
	_check(kept_clear, "on its own island, clear of the keepsakes and of their triggers and stays")
	# Back: it heads for somewhere in Home's view again, not where Explore sent it.
	away.stage._explore_back.pressed.emit()
	var back_in_view := false
	for frame in range(600):
		_frames(away.stage, away.world, 1)
		if away.stage._in_view(other.position) and away.stage._in_view(away.stage._goals.b):
			back_in_view = true
			break
	_check(back_in_view, "After Back the other spirit roams in Home's view again")
	await _close(away)
	for way: String in ["back", "system back"]:
		var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
		var stage: Control = home.stage
		var world: Node3D = home.world
		await _settle(home.layer)
		var a: Node3D = world.actors.a
		var b: Node3D = world.actors.b
		stage._explore_button.pressed.emit()
		stage._stick.value = Vector2(1, 0)
		_frames(stage, world, 60)
		stage._stick.value = Vector2.ZERO
		# The other spirit stands where the explorer started.
		b.position = stage._explore_return.position + Vector3(0.3, 0, 0)
		stage._goals.b = b.position
		if way == "back": stage._explore_back.pressed.emit()
		else: BackLayers.close_top(stage.get_parent())
		_check(not stage.is_exploring(), "%s leaves Explore" % way)
		var a_from := a.position
		var b_from := b.position
		var travelled := {"a": 0.0, "b": 0.0}
		for frame in range(600):
			var before := {"a": a.position, "b": b.position}
			_frames(stage, world, 1)
			travelled.a += a.position.distance_to(before.a)
			travelled.b += b.position.distance_to(before.b)
		_check(travelled.a > 1.0 and travelled.b > 1.0 and a.position != a_from and b.position != b_from, "After %s both spirits roam Home again: %.2f m and %.2f m" % [way, travelled.a, travelled.b])
		_check(a.position.distance_to(b.position) >= Stage.SEPARATION - 0.001, "and they walk apart and keep apart (%s): %.2f m" % [way, a.position.distance_to(b.position)])
		await _close(home)

## The pip rides the Rolling Rail happy, as it slides the Giant Steps: the face
## goes on as it boards the cart and stays through the ride and the cup, then
## goes just after it lands, and at once when the ride is cut short.
func _check_rail_face() -> void:
	var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var stage: Control = home.stage
	var layer: Node3D = home.layer
	var pip: Node3D = home.world.actors.a
	await _settle(layer)
	stage._explore_button.pressed.emit()
	for cut: bool in [false, true]:
		layer.end_explore()
		var inside: Vector3 = layer.trigger_point("rolling-home")
		pip.position = inside
		layer.walked(inside + Vector3(0, 0, 4.0), inside, pip)
		_check(layer.riding(), "Walking up to the Rolling Rail starts its ride")
		var tween: Tween = layer._play.tween
		var happy_from := -1.0
		var steady := true
		var time := 0.0
		while layer.riding() and time < 6.0:
			tween.custom_step(1.0 / 30.0)
			time += 1.0 / 30.0
			var happy: bool = pip.expression_target() == &"joy"
			if happy and happy_from < 0.0: happy_from = time
			if happy_from >= 0.0 and layer.riding(): steady = steady and happy
			if cut and happy_from >= 0.0 and time > happy_from + 0.5: break
		_check(happy_from > 0.3 and happy_from < 1.2 and steady, "The pip is happy from boarding the cart through the ride (on at %.2f s)" % happy_from)
		if cut:
			layer.stop_play()
			_check(pip.expression_target() != &"joy", "A ride cut short takes the happy face off at once")
		else:
			for frame in range(40): stage._process(1.0 / 60.0)
			_check(not layer.riding() and pip.expression_target() != &"joy", "and its face is back to normal just after it lands")
			layer.stop_play()
	await _close(home)

## The Rolling Rail's low dip, in every look (plain, Together, Hard, all and
## the outline of a chapter started): the joystick walks the pip round it, never
## under it, from in front or behind; pushed at a slant into it the pip slides
## along; a pip standing under it when it appears walks out by some way, and
## never into the posts or the Hard plinth beneath it on the way; a wandering
## spirit never heads under it.
func _check_rail_dip() -> void:
	const ID := "rolling-home"
	var key := ""
	for eligible: String in HardMode.eligible_keys():
		if eligible.begins_with(ID): key = eligible
	var started: Array[Dictionary] = []
	for item: Dictionary in _cleared(ID, true, false):
		if started.is_empty(): started.append(item)
	var looks := {
		"plain": [_cleared(ID, true, false), {}, "keepsake"],
		"together": [_cleared(ID, true, true), {}, "keepsake"],
		"hard": [_cleared(ID, true, false), {key: {"solo": true, "together": false}}, "keepsake"],
		"all": [_everything(), _all_hard(), "keepsake"],
		"outline": [started, {}, "started"],
	}
	for look: String in looks:
		var home := await _home(Vector2i(1560, 720), looks[look][0], looks[look][1])
		var stage: Control = home.stage
		var layer: Node3D = home.layer
		var pip: Node3D = home.world.actors.a
		await _settle(layer)
		stage._explore_button.pressed.emit()
		var prop: Dictionary = layer.current_props().get(ID, {})
		_check(prop.get("look", "") == looks[look][2] and not (prop.get("overhead", []) as Array).is_empty(), "The Rolling Rail stands drawn as %s and keeps the pip from under its dip (%s)" % [looks[look][2], look])
		if prop.is_empty():
			await _close(home)
			continue
		var placed: Transform3D = layer.slot_transform(ID)
		var back: Transform3D = placed.affine_inverse()
		var dips: Array[Rect2] = layer._builders[ID].ride_overhead(prop.state)
		var under := func(at: Vector3) -> bool:
			var local := back * Vector3(at.x, 0, at.z)
			return dips.any(func(rect: Rect2) -> bool: return rect.grow(-0.04).has_point(Vector2(local.x, local.z)))
		# Straight at it with the joystick, from in front and from behind.
		var walked := 0
		for side: float in [1.0, -1.0]:
			var from := placed * Vector3(0.75, 0, 1.3 * side)
			if not layer.walkable(from): continue
			walked += 1
			pip.position = from
			stage._explore_last = from
			stage._stick.value = _push_toward(placed.basis * Vector3(0, 0, -side)).normalized()
			var kept := true
			for frame in range(60):
				stage._process(1.0 / 30.0)
				kept = kept and not under.call(pip.position)
			stage._stick.value = Vector2.ZERO
			var reached: float = (back * pip.position).z * side
			_check(kept and reached < 0.75, "The joystick walks the pip up to the dip from %s and never under it (%s): stopped %.2f m out" % ["in front" if side > 0.0 else "behind", look, reached])
		_check(walked > 0, "The pip walks up to the dip from at least one side (%s)" % look)
		# At a slant it slides along the dip's side.
		var slant_from := placed * Vector3(0.75, 0, 0.85)
		var slid := slant_from
		var slid_clear := true
		for move in range(40):
			slid = layer.step(slid, placed.basis * (Vector3(0.6, 0, -0.8) * 0.05))
			slid_clear = slid_clear and not under.call(slid)
		_check(slid_clear and (back * slid).x > 1.0, "Pushed at a slant into the dip the pip slides along it (%s): %s" % [look, back * slid])
		# Standing under the dip when it appears, even right by a post, it walks
		# out, and no step takes it nearer a post than it may walk and was.
		var by_posts: Array[Vector3] = []
		for solid: Rect2 in prop.solids:
			if not dips[0].intersects(solid): continue
			var half := solid.size * 0.5 + Vector2(0.04, 0.04)
			for side: Vector2 in [Vector2(half.x, 0), Vector2(-half.x, 0), Vector2(0, half.y), Vector2(0, -half.y)]:
				var local := Vector3(solid.get_center().x + side.x, 0, solid.get_center().y + side.y)
				if dips[0].grow(-0.04).has_point(Vector2(local.x, local.z)) and layer._solid_distance(ID, placed * local) > 0.0: by_posts.append(local)
		var spots := _under_dip(layer, ID)
		_check(spots.size() >= 8 and by_posts.size() >= 6, "There are spots under the dip, and right by its posts (%s): %d, %d" % [look, spots.size(), by_posts.size()])
		spots.append_array(by_posts)
		var stuck: Array[Vector3] = []
		var into: Array[String] = []
		for local: Vector3 in spots:
			var out := false
			for way: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				var at := placed * local
				var was: float = layer._solid_distance(ID, at)
				for move in range(30):
					at = layer.step(at, placed.basis * (way * 0.05))
					var now: float = layer._solid_distance(ID, at)
					if now < minf(was, Layer.WALK_CLEARANCE) - 0.001: into.append("%s by %s" % [local, way])
					was = now
				out = out or (not under.call(at) and layer.walkable(at))
			if not out: stuck.append(local)
		_check(stuck.is_empty(), "A pip under the dip when it appears walks out (%s): stuck at %s" % [look, stuck])
		_check(into.is_empty(), "and never into a post or plinth under it on the way (%s): %s" % [look, into])
		# A wandering spirit never heads under it either.
		var front := placed * Vector3(0.45, 0, 1.3)
		var goals := 0
		for x in range(9):
			for z in range(5):
				if not layer.blocks_step(front, placed * Vector3(-0.9 + x * 0.225, 0, -0.55 + z * 0.275), Stage.SPIRIT_CLEARANCE): goals += 1
		_check(goals == 0, "A wandering spirit never heads for the ground under the dip (%s): %d goals" % [look, goals])
		await _close(home)

## Spirits wandering at Home never walk into a keepsake.
func _frames(stage: Control, world: Node3D, count: int, step: float = 1.0 / 30.0) -> void:
	for frame in range(count):
		stage._process(step)
		world._process(step)

func _push_toward(direction: Vector3) -> Vector2:
	var across := Vector3(0.832, 0, -0.555)
	var away := Vector3(-0.555, 0, -0.832)
	return Vector2(direction.dot(across), -direction.dot(away))

## The Home bridge hangs slack and carries nobody; exploring pulls it taut as the
## spirit comes near, and it carries the spirit only once it is taut.
func _check_explore_bridge() -> void:
	var home := await _home(Vector2i(1560, 720), _everything(), _all_hard())
	var stage: Control = home.stage
	var world: Node3D = home.world
	var layer: Node3D = home.layer
	var level: Dictionary = world.current_level
	var gap: Array = level.get("gap", [-150, 150])
	var left := float(gap[0]) / 100.0
	var right := float(gap[1]) / 100.0
	var bridge_z := float(level.get("bridge", {}).get("z", 0)) / 100.0
	var middle := Vector3((left + right) * 0.5, 0, bridge_z)
	var piece: RefCounted = world.crossing_pieces["home"]
	_frames(stage, world, 30)
	_check(not piece.is_open() and piece.sag() > 0.5, "Home shows its bridge hanging slack")
	_check(not layer.walkable(middle) and layer.walkable(Vector3(left - 0.6, 0, bridge_z)) and layer.walkable(Vector3(right + 0.6, 0, bridge_z)), "A slack bridge carries nobody, while both shores stay ground")
	# Wandering spirits keep clear of every keepsake.
	var clear := true
	for frame in range(600):
		_frames(stage, world, 1, 0.1)
		for role: String in world.actors: clear = clear and not layer.blocks(world.actors[role].position, 0.01)
	_check(clear, "Wandering spirits never walk into a keepsake")
	# A spirit a keepsake appeared beside can always walk away.
	var inside: Vector3 = layer.slot_transform("the-wishing-well") * Vector3(0, 0, 0.95)
	_check(layer.blocks(inside, Stage.SPIRIT_CLEARANCE) and not layer.blocks_step(inside, inside + (inside - layer.slot_transform("the-wishing-well").origin).normalized() * 0.05, Stage.SPIRIT_CLEARANCE), "A spirit beside a keepsake may always step away from it")
	_check(layer.blocks_step(inside, layer.slot_transform("the-wishing-well").origin.lerp(inside, 0.95), Stage.SPIRIT_CLEARANCE), "but never nearer")
	var spirit: Node3D = world.actors.a
	stage._explore_button.pressed.emit()
	spirit.position = Vector3(left - 3.2, 0, bridge_z)
	_frames(stage, world, 20)
	_check(not piece.is_open(), "Exploring leaves the bridge slack while the spirit is far from it")
	# The spirit steps on the approach plate, the ropes wind in, and it walks back to where it started.
	spirit.position = (world.bridge_cranks["home"].plate as RefCounted).root.global_position
	_frames(stage, world, 90)
	_check(piece.is_open(), "Stepping on the approach plate pulls the bridge taut")
	spirit.position = Vector3(left - 3.2, 0, bridge_z)
	_frames(stage, world, 2)
	stage._stick.value = _push_toward(Vector3.RIGHT)
	var matches := true
	var raised_at := 0 if piece.is_open() else -1
	var crossed_at := -1
	for frame in range(200):
		_frames(stage, world, 1)
		if raised_at < 0 and piece.is_open(): raised_at = frame
		matches = matches and layer.walkable(middle) == (piece.is_open() and piece.sag() <= Layer.DECK_TOLERANCE)
		if spirit.position.x > right + 0.3:
			crossed_at = frame
			break
	stage._stick.value = Vector2.ZERO
	_check(matches, "Every frame the bridge carries the spirit exactly when it is taut")
	_check(raised_at >= 0 and crossed_at > raised_at and layer.walkable(spirit.position), "The bridge pulls taut and carries the spirit to the other island")
	stage._explore_back.pressed.emit()
	_frames(stage, world, 30)
	_check(not piece.is_open() and piece.sag() > 0.5, "Leaving Explore lets the bridge go slack")
	await _close(home)

## The paging arrows show on the normal Home only, through every way in and out of Explore.
func _check_explore_arrows() -> void:
	var all := _everything()
	var home := await _home(Vector2i(1560, 720), all, _all_hard())
	var stage: Control = home.stage
	var world: Node3D = home.world
	var menu := Control.new()
	home.viewport.add_child(menu)
	var previous: Button = stage._keepsake_controls.get_node("KeepsakePrevious")
	var next: Button = stage._keepsake_controls.get_node("KeepsakeNext")
	var arrows := func() -> bool: return previous.is_visible_in_tree() and next.is_visible_in_tree()
	var hidden := func() -> bool: return not previous.is_visible_in_tree() and not next.is_visible_in_tree()
	_check(arrows.call(), "The normal Home shows the keepsake arrows")
	stage._explore_button.pressed.emit()
	_check(stage.is_exploring() and hidden.call() and stage._keepsake_title.is_visible_in_tree(), "Explore hides the arrows and keeps the keepsake name")
	var some: Array[Dictionary] = [all[0]]
	stage.set_keepsakes(some)
	_frames(stage, world, 2)
	_check(hidden.call(), "New progress while exploring keeps the arrows hidden")
	stage._stick.value = Vector2(1, 0)
	stage._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	stage._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_frames(stage, world, 2)
	_check(stage.is_exploring() and hidden.call() and stage._stick.value == Vector2.ZERO, "A pause and resume keeps Explore and lets go of the joystick")
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	home.viewport.add_child(host)
	var popup: Control = InGameModal.open(host, "TestPopup", "Pop-up")
	_frames(stage, world, 2)
	_check(stage.is_exploring() and hidden.call() and popup.is_visible_in_tree(), "A pop-up over Explore keeps the arrows hidden")
	popup.free()
	host.free()
	BackLayers.close_top(root)
	_check(not stage.is_exploring() and arrows.call() and menu.visible, "The system Back leaves Explore and brings the arrows back")
	var listed: int = stage._keepsake_layer.shown_ids().size()
	_check(listed >= 2 and arrows.call(), "Two or more listed keepsakes show the paging arrows")
	stage._keepsake_layer._shown.resize(1)
	stage._keepsake_layer.selected_index = 0
	stage._update_keepsake_labels()
	_check(hidden.call(), "A single listed keepsake shows no paging arrows")
	stage._explore_button.pressed.emit()
	world.crossing_pieces["home"].set_open(true, true)
	home.viewport.remove_child(stage)
	_check(menu.visible and not world.crossing_pieces["home"].is_open() and is_equal_approx(float(Stage._retained_view.get("zoom_target", 0.0)), Stage.DEFAULT_SIZE), "Home closing mid-Explore restores the menu, the bridge and the zoom")
	stage.free()
	home.viewport.free()
	await process_frame
