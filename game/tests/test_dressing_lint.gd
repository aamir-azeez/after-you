extends SceneTree
## Scenery lint. Every prop in content/dressing, on every stage it shows on:
## (the placement rules are shared code, presentation/kit/prop_rules.gd)
##  - stands off every walkable route, island, stair and drop whose walking
##    space it would share (flat decals excepted),
##  - stays clear of every pad, lever, switch, goal and start,
##  - never hides a spirit or a control from the chapter camera: a prop of
##    height h at base b hides ground at y0 behind it, swept along the view
##    direction (-3, -10)/13 per metre of height between b - y0 - spirit and
##    b + h - y0 (every chapter camera sits at offset (3, 13, 10)),
##  - the built dressing has no collision or physics bodies,
##  - nothing taller than a step stands inside a spot a pip must stand in
##    (step_on_faults()),
##  - and no two faces z-fight, nor any face with a spirit's ground shadow
##    wherever a spirit can stand, on each stage as built and again with
##    everything earlier stages leave behind remembered (see
##    _check_coplanar_worlds).
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://content/dressing/catalog.gd")
const Props = preload("res://presentation/kit/props.gd")
const PropRules = preload("res://presentation/kit/prop_rules.gd")
const Placement = preload("res://content/dressing/placement.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const StoryRun = preload("res://tests/story_run.gd")
const OpenWater = preload("res://presentation/kit/open_water.gd")
## Two same-facing faces closer than this (metres) z-fight on some depth
## buffers at the chapter camera's distance; real gaps are a few millimetres.
## A chapter whose camera has coarser depth steps needs more (min_gap()).
const COPLANAR := 0.003
## The chapter cameras are orthographic, so depth is linear: one step is the
## camera's far minus near over the depth buffer's range. Steps assume a
## 24-bit buffer, 0.24 mm at the default far of 4000 m. That is inferred, not
## read from the engine: a 16-bit buffer would make a step 61 mm and break
## every chapter, so a phone showing clean floors elsewhere has 24 bits or more.
const DEPTH_BITS := 24
## Faces at least this many depth steps apart along the view ray never trade
## places, with room for a phone's coarser depth interpolation.
const MIN_DEPTH_STEPS := 16
## Overlaps smaller than this (square metres) never show.
const MIN_OVERLAP := 0.0001
const ALIGNED := 0.9999
## Sides of a round cap traced for its outline; CylinderMesh draws 64.
const CAP_SIDES := 48
## Two cylinders' coinciding sides sharing less than this (metres) never show.
const MIN_SIDE_OVERLAP := 0.01
## In-world text has one home: the kit's speech bubble (kit/label_bubble.gd,
## LabelBubble.create) for levers, switches and places, and the kit's badge
## (kit/badges.gd, Badges.make) over spirits. No other presentation file
## builds its own Label3D, TextMesh or text plate.
## The kit pieces that make in-world text; pair_tags.gd only bakes its letters
## flat into its one tile mesh (TextMesh arrays, never a TextMesh node).
const WORLD_TEXT_KIT := ["res://presentation/kit/label_bubble.gd", "res://presentation/kit/badges.gd", "res://presentation/kit/pair_tags.gd"]
## Worlds still moving their own in-world text onto the kit: none left.
const WORLD_TEXT_PENDING := []
## Quads that carry no text, each with its reason. A label plate never belongs here.
const QUAD_USES := {
	"res://presentation/seed_visual.gd": "the seed's soft glow halo",
	"res://presentation/kit/pip_wear_kit.gd": "a pip cosmetic's soft glow sprite",
	"res://presentation/ending_player.gd": "an ending's soft fog, smoke and flame puffs",
	"res://presentation/kit/splash_burst.gd": "a splash's soft foam patches and expanding rings on the water",
	"res://presentation/island_world.gd": "the fireflies' soft glow discs",
	"res://presentation/kit/story_stream.gd": "the drops of the story's stream",
	"res://presentation/kit/props.gd": "a stamp printed in the stamp book's own picture, lying flat",
}## Chapters still being built in another session: reported, never failed.
const ADVISORY_KEYS := []
## Published bodies that stand where a pip must stand, by chapter and the body's
## node under the terrain, each with why it stays. An entry that stops failing
## fails the lint.
const STEP_ON_KNOWN := {"the-wishing-well@3": {"RopeBucket_bucket-rope": "the bucket hangs under the mouth until a pip hops in, and takes it down onto the pad", "RopeBucket_still-holding": "the same bucket"}}
var step_on_seen: Dictionary = {}
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	for key: String in Catalog.keys():
		if StoryRun.again() and _checked_stages(key).is_empty(): continue
		_check(key in ChapterIndex.every_key(), "Dressing is filed under a registered chapter key: " + key)
		var data := Catalog.for_key(key)
		for stage: Variant in data.get("props", {}).keys():
			_check(stage == "*" or stage in _stage_ids(key), "Dressing stage exists in %s: %s" % [key, stage])
		for stage_id: String in _checked_stages(key):
			_lint(key, stage_id, _stage_view(key, stage_id), data)
		if not StoryRun.again():
			_check_water_dressing(key, data)
			_check_shore_end(key, data)
			_check_written_spots(key, data)
	_check_built_worlds()
	_check_coplanar_worlds()
	# What no story adds to is checked once, in the suite's own run (tests/test_story_lint.gd runs it again).
	if not StoryRun.again():
		_check_extents()
		_check_set_on()
		_check_tall_body()
		_check_bent_body()
		_check_world_text_kit()
	print("DRESSING LINT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Set on a bench's seat a cup is fine; pushed back into the backrest it is not.
func _check_set_on() -> void:
	var room := Node3D.new()
	root.add_child(room)
	var bench := Props.build({"kind": "bench", "at": [0, 0]}, room, 0.0, false)
	var seat := 0.0
	var back := 0.0
	for mesh: MeshInstance3D in bench.find_children("*", "MeshInstance3D", true, false):
		var faces := mesh.global_transform * mesh.mesh.get_faces()
		for at in range(0, faces.size(), 3):
			var down: Variant = Geometry3D.ray_intersects_triangle(Vector3(0.0, 3.0, 0.1), Vector3.DOWN, faces[at], faces[at + 1], faces[at + 2])
			if down != null: seat = maxf(seat, down.y)
		for point in faces: back = minf(back, point.z)
	for behind: bool in [false, true]:
		var cup := Props.build({"kind": "story_bit", "model": "story_bits", "part": "cup", "at": [0, (back + 0.05) * 100.0 if behind else 10.0], "y": seat * 100.0}, room, 0.0, false)
		_check(goes_through(cup, bench, seat + PropRules.REST, Transform3D.IDENTITY) == behind, "A cup on a bench %s (seat at %.2f, back at %.2f)" % ["cuts into its back" if behind else "is clear of it", seat, back])
		cup.free()
	room.free()

## Dressing that names crossings or water: every "decks" key is a crossing of
## the chapter, and every moored boat rides a body of its water file.
func _check_water_dressing(key: String, data: Dictionary) -> void:
	var level := Registry.definition(key)
	var routes: Array = (level.get("bridges", []) + level.get("stairs", [])).map(func(route: Dictionary) -> String: return str(route.id))
	for id: String in data.get("decks", {}): _check(id in routes, "Dressing decks of %s name a crossing: %s" % [key, id])
	var path := str(ChapterIndex.data(key).get("water", ""))
	var bodies: Array = [] if path.is_empty() else load(path).DATA.bodies.map(func(body: Dictionary) -> String: return str(body.id))
	for boat: Dictionary in data.get("moored_boats", []): _check(str(boat.get("water", "")) in bodies and boat.get("at", []).size() == 2, "A moored boat of %s rides a body of the chapter's water: %s" % [key, boat])

const SHORE_SEEN := 3000.0

## A shore with the sea behind it ends in the sea too: from just past the last land of the level's far end to SHORE_SEEN on
## there is water, never the empty backdrop, which the finish card's view shows (in a room it stands furthest back).
func _check_shore_end(key: String, data: Dictionary) -> void:
	var props: Array = data.get("props", {}).get("*", []).filter(func(spec: Variant) -> bool: return spec is Dictionary)
	var seas: Array = props.filter(func(spec: Dictionary) -> bool: return spec.get("kind") == "sea")
	var lands: Array = props.filter(func(spec: Dictionary) -> bool: return spec.get("kind") == "land")
	if seas.is_empty() or lands.is_empty(): return
	_check(OpenWater.TINT.a == 1.0, "Nothing shows through the open sea: a shore's foot under it is no seam")
	# At its near end, where an opening looks along it, the first bank has a beach before it and no bare wall in the sea.
	var banks: Array = lands.filter(func(spec: Dictionary) -> bool: return float(spec.get("y", 0)) > 0.0)
	banks.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return float(one.rect[0]) < float(other.rect[0]))
	for step: int in (5 if not banks.is_empty() else 0):
		var before := Vector2(float(banks[0].rect[0]) - 10.0, lerpf(float(banks[0].rect[1]), float(banks[0].rect[3]), step / 4.0))
		_check(not seas.any(func(sea: Dictionary) -> bool: return Rect2(float(sea.at[0]) - float(sea.width) / 2.0, float(sea.at[1]) - float(sea.depth) / 2.0, float(sea.width), float(sea.depth)).has_point(before))
			or lands.any(func(land: Dictionary) -> bool: return float(land.get("y", 0)) <= 0.0 and Rect2(land.rect[0], land.rect[1], land.rect[2] - land.rect[0], land.rect[3] - land.rect[1]).has_point(before)), "%s has a beach before its first bank at %s" % [key, before])
	var end: float = lands.map(func(spec: Dictionary) -> float: return float(spec.rect[2])).max()
	for land: Dictionary in lands.filter(func(spec: Dictionary) -> bool: return float(spec.rect[2]) == end):
		for step in 10:
			var past := Vector2(end + (20.0 if step < 5 else SHORE_SEEN), lerpf(float(land.rect[1]), float(land.rect[3]), step % 5 / 4.0))
			_check(seas.any(func(sea: Dictionary) -> bool:
				return absf(past.x - float(sea.at[0])) <= float(sea.width) / 2.0 and absf(past.y - float(sea.at[1])) <= float(sea.depth) / 2.0), "The sea goes on past the end of %s's shore at %s" % [key, past])

## Props stand where they are written. A spot that will not do is looked for anew on every stage when the level is first
## opened (Placement.settle()), with the game frozen: 450 of them took 13 seconds on a desktop. No more than these, all stages together.
const MOST_MOVED := 45

func _check_written_spots(key: String, data: Dictionary) -> void:
	var written := Catalog.resolve(Catalog.raw(key))
	var moved: Array = []
	for stage_id: String in _stage_ids(key):
		var there: Dictionary = {}
		for spec: Dictionary in Catalog.stage_props(data, stage_id): there[[spec.get("kind"), spec.get("at"), spec.get("from"), spec.get("size", 1.0)]] = true
		for spec: Dictionary in Props.expand(Catalog.stage_props(written, stage_id)):
			if not there.has([spec.get("kind"), spec.get("at"), spec.get("from"), spec.get("size", 1.0)]): moved.append("%s %s" % [spec.get("kind"), spec.get("at", spec.get("from"))])
	_check(moved.size() <= MOST_MOVED, "%s's props stand where they are written: %d are moved or left out on opening, the first %s" % [key, moved.size(), moved.slice(0, 5)])

func _stage_ids(key: String) -> Array:
	return Placement.stage_ids(key)

func _checked_stages(key: String) -> Array:
	return _stage_ids(key).filter(func(stage_id: String) -> bool: return StoryRun.checks_stage(key, stage_id))

## A tall box over a whole pad has no face standing on the pad, yet stands there.
func _check_tall_body() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.4, 2.4, 1.4)
	var pad := {"at": Vector2.ZERO, "y": 0.0, "radius": 0.45}
	_check(_face_stands_in(box, Transform3D(Basis(), Vector3(0, 1.2, 0)), pad), "A tall body covering a whole pad stands in it")
	_check(not _face_stands_in(box, Transform3D(Basis(), Vector3(0, 3.6, 0)), pad), "One wholly over a pip's head does not")
	_check(not _face_stands_in(box, Transform3D(Basis(), Vector3(3.0, 1.2, 0)), pad), "One beside it does not")

## A bent thing (one mesh round two sides of a square) stands where its arms are, not in the corner they go round.
func _check_bent_body() -> void:
	var solid := SurfaceTool.new()
	for arm: Array in [[Vector3(4, 1, 1), Vector3(0, 0.5, -1.5)], [Vector3(1, 1, 4), Vector3(1.5, 0.5, 0)]]:
		var box := BoxMesh.new()
		box.size = arm[0]
		solid.append_from(box, 0, Transform3D(Basis(), arm[1]))
	var bent := MeshInstance3D.new()
	bent.mesh = solid.commit()
	root.add_child(bent)
	var piece := _box_of(bent, Transform3D.IDENTITY)
	var stands := func(x: float, z: float, low: float) -> bool: return _stands_in({"outline": _corners(Rect2(x - 0.2, z - 0.2, 0.4, 0.4)), "low": low, "high": low + 1.0}, piece, Transform3D.IDENTITY)
	_check(stands.call(-1.0, -1.5, 0.0) and stands.call(1.5, 1.0, 0.5), "A prop in either arm of a bent thing stands in it")
	_check(not stands.call(-0.5, 0.5, 0.0), "One in the corner it goes round does not")
	_check(not stands.call(-1.0, -1.5, 1.0), "One on top of it does not")
	bent.free()

func _stage_view(key: String, stage_id: String) -> Dictionary:
	return Placement.stage_view(key, stage_id)

## A chapter's dressed world under `parent`, its level built and showing no
## stage yet (show_dressed_stage()). Free it when done.
static func dressed_world(parent: Node, key: String) -> Node3D:
	var world: Node3D = Registry.world_script(key).new()
	parent.add_child(world)
	world.set_process(false)
	world.load_level(Registry.definition(key))
	return world

## Shows one stage of a dressed world as the game does.
static func show_dressed_stage(world: Node3D, key: String, stage_id: String) -> void:
	for stage: Dictionary in Registry.definition(key).stages:
		if stage.id == stage_id: world.show_stage(stage)

## The shared rules (kit/prop_rules.gd), one check per walking space, place
## and camera target, so a failure names what the prop is in.
func _lint(key: String, stage_id: String, view: Dictionary, data: Dictionary) -> void:
	var heights := PropRules.heights(view)
	var spaces := PropRules.walkable(view)
	var controls := PropRules.places(view, heights)
	for spec: Dictionary in Props.expand(Catalog.stage_props(data, stage_id)):
		var label := "%s %s %s at %s" % [key, stage_id, spec.get("kind", "?"), spec.get("at", spec.get("from", spec.get("rect", "")))]
		if not _check(_known(spec), "Dressing prop kind exists: " + label): continue
		var surface := str(spec.get("surface", ""))
		_check(surface.is_empty() or heights.has(surface), "Dressing surface exists on this stage: %s (%s)" % [label, surface])
		var foot := PropRules.footing(spec, heights)
		if not bool(foot.flat):
			for space: Dictionary in spaces:
				if bool(foot.wall) and PropRules.on_back_wall(foot.rect, float(foot.base), space): continue
				_check(not PropRules.on_walkable(foot, space), "Prop stands on a walkable %s: %s" % [space.name, label])
		for item: Dictionary in controls:
			_check(not PropRules.covers(foot, item), "Prop covers %s: %s" % [item.name, label])
		if PropRules.low(foot): continue
		for target: Dictionary in spaces + controls:
			if PropRules.hides_target(foot, target):
				_check(false, "Prop hides %s from the camera: %s" % [target.name, label])
				break

func _known(spec: Dictionary) -> bool:
	var holder := Node3D.new()
	var prop := Props.build(spec, holder, 0.0, true)
	var known := prop != null
	holder.free()
	return known

## Every kind a dressing stands somewhere (one spot, not a line, a stream, a bank or
## a light, and not put there by hand, "as_put", which no placer judges) built at size 1: its meshes lie inside its kit extent
## (Props.extent), no deeper than its base, to within PropRules.CUT, so the placer and the settling
## judge a model as big as it is, however it is remodelled.
func _check_extents() -> void:
	var kinds: Dictionary = {}
	for key: String in Catalog.keys():
		var data := Catalog.for_key(key)
		for stage_id: String in _stage_ids(key):
			for spec: Dictionary in Props.expand(Catalog.stage_props(data, stage_id)):
				if spec.has("at") and not bool(spec.get("as_put", false)) and str(spec.kind) not in ["bank", "waterfall", "rug", "path", "stream"] + Props.GLOWS + Props.HUNG: kinds[str(spec.kind)] = true
	var holder := Node3D.new()
	root.add_child(holder)
	for kind: String in kinds:
		var spec := {"kind": kind, "at": [0, 0]}
		var prop := Props.build(spec, holder, 0.0, false)
		var extent := Props.extent(spec)
		var reach: Rect2 = (extent.rect as Rect2).grow(PropRules.CUT)
		for mesh: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
			var placed := Transform3D.IDENTITY
			var node: Node = mesh
			while node != holder:
				placed = (node as Node3D).transform * placed
				node = node.get_parent()
			var box: AABB = placed * mesh.mesh.get_aabb()
			var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			_check(reach.encloses(flat), "A %s's meshes lie inside its kit extent (kit/props.gd extent): %s reaches %s" % [kind, mesh.name, flat])
			_check(box.position.y >= float(extent.base) - PropRules.CUT, "A %s's meshes reach no deeper than its kit extent's base (kit/props.gd BELOW): %s reaches %.2f m" % [kind, mesh.name, box.position.y])
		prop.free()
	holder.free()

## Builds each dressed world and proves the scenery has no physics.
func _check_built_worlds() -> void:
	for key: String in Catalog.keys():
		var stages := _checked_stages(key)
		if stages.is_empty(): continue
		var world := dressed_world(root, key)
		var views := Placement.chapter_views(key, _stage_ids(key))
		for stage_id: String in stages:
			show_dressed_stage(world, key, stage_id)
			var dressed: Array = world.terrain.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.has_meta("dressing_kind") and not node.has_meta("rider"))
			var expected := Props.expand(Catalog.stage_props(Catalog.for_key(key), stage_id)).size()
			_check(dressed.size() == expected, "Every dressing prop is built: %s %s (%d of %d)" % [key, stage_id, dressed.size(), expected])
			for line: String in dressing_faults(world, views[stage_id]):
				_check(false, "Dressing floats or cuts in %s %s: %s" % [key, stage_id, line])
			var bodies: Array = world.terrain.find_children("*", "CollisionObject3D", true, false) + world.terrain.find_children("*", "CollisionShape3D", true, false)
			_check(bodies.is_empty(), "Dressing adds no collision: %s %s" % [key, stage_id])
			# Fading every floor and restoring it must never reach a shared material.
			if world.has_method("_set_cutaway"):
				var before := _shared_looks()
				world._set_cutaway(world.terrain, true)
				world._set_cutaway(world.terrain, false)
				_check(_shared_looks() == before, "Cutaway leaves shared scenery materials unchanged: %s %s" % [key, stage_id])
		world.free()

## Builds every chapter world, dressed or not, stage by stage, and flags
## z-fighting: two opaque faces of different looks, from different meshes,
## that face the same way, lie within min_gap() of each other and overlap
## (round caps by their true outlines, coinciding cylinder sides too), and any
## opaque face lying on a spirit's ground shadow where a spirit can stand
## (shadow_pairs()). Each stage is swept as built and again with every
## mechanism earlier stages can leave behind drawn as a memory
## (history_checkpoint()), as a later turn shows it. Fix the geometry (an
## offset, a thinner or thicker piece, or one face removed), never the draw
## order.
func _check_coplanar_worlds() -> void:
	for key: String in Registry.keys():
		var stages := _checked_stages(key)
		if stages.is_empty(): continue
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		world.set_process(false)
		world.load_level(Registry.definition(key))
		var reported: Dictionary = {}
		for stage_id: String in stages:
			for stage: Dictionary in Registry.definition(key).stages:
				if stage.id == stage_id: world.show_stage(stage)
			var gap := min_gap(world)
			var found := coplanar_pairs(world, null, gap)
			found.append_array(shadow_pairs(world, _stage_view(key, stage_id), gap))
			for fault: Dictionary in step_on_faults(world, _stage_view(key, stage_id)):
				if STEP_ON_KNOWN.get(key, {}).has(fault.body):
					step_on_seen[key + " " + fault.body] = true
					continue
				if reported.has(fault.line): continue
				reported[fault.line] = true
				_check(false, "A body stands where a pip must stand in %s %s: %s" % [key, stage_id, fault.line])
			world.present_history(history_checkpoint(world, key, stage_id))
			_check(_shown_stage(world) == stage_id, "The remembered sweep stays on its stage: %s %s (shows %s)" % [key, stage_id, _shown_stage(world)])
			var remembered := coplanar_pairs(world, null, gap)
			remembered.append_array(shadow_pairs(world, _stage_view(key, stage_id), gap))
			for finding: String in remembered:
				var line := "with earlier stages remembered, " + finding
				if finding not in found and line not in found: found.append(line)
			if world.get("waters") != null: found.append_array(water_pairs(world, gap))
			for finding: String in found:
				# Scenery shared by several stages is reported once.
				if reported.has(finding): continue
				reported[finding] = true
				var message := "Coplanar faces z-fight in %s %s: %s" % [key, stage_id, finding]
				if key in ADVISORY_KEYS: print("ADVISORY " + message)
				else: _check(false, message)
			_check(world.terrain.find_children("*", "MeshInstance3D", true, false).size() > 20, "The coplanar sweep sees the built scenery: %s %s" % [key, stage_id])
		world.free()
	if StoryRun.again(): return
	for key: String in STEP_ON_KNOWN:
		for body: String in STEP_ON_KNOWN[key]:
			_check(step_on_seen.has(key + " " + body), "A known body where a pip must stand no longer stands there, drop it from STEP_ON_KNOWN: %s %s" % [key, body])

static func _shown_stage(world: Node3D) -> String:
	if "displayed_stage_id" in world: return str(world.displayed_stage_id)
	return str(world.current_level.get("stage_id", ""))

## The fullest checkpoint a later turn of `stage_id` can bring: every route
## kept, so each memory a world can draw is drawn.
static func history_checkpoint(world: Node3D, key: String, stage_id: String) -> Dictionary:
	var chapter := Registry.definition(key)
	var shown := 0
	for index in range(chapter.get("stages", []).size()):
		if str(chapter.stages[index].id) == stage_id: shown = index
	var kept: Array = []
	for route: Dictionary in chapter.get("bridges", []) + chapter.get("stairs", []): kept.append(str(route.id))
	return {"level_id": chapter.get("id", ""), "stage_index": shown, "mechanisms": {"latched_bridges": kept}}

## Water that rises and falls is drawn without writing depth, so an opaque
## face lying on one of its faces shows through it unevenly. A world with such
## water lists each body's display heights. Every crossing is kept first and
## the scenery swept again, as kept marks only exist once kept; then every
## height of every body is swept, pairing each water face with the opaque faces.
static func water_pairs(world: Node3D, gap: float = COPLANAR) -> Array[String]:
	var latched: Array = []
	for route: Dictionary in world.chapter_definition.get("bridges", []): latched.append(str(route.id))
	world.present_history({"mechanisms": {"latched_bridges": latched}})
	var found := coplanar_pairs(world, null, gap)
	var levels: Dictionary = world.waters.water_levels()
	for body: String in levels:
		var water: Node3D = world.waters.bodies.get(body)
		if not is_instance_valid(water): continue
		var resting := float(water.get_meta("shown"))
		for value: String in levels[body]:
			world.waters.set_level(body, float(levels[body][value]), true)
			for finding: String in coplanar_pairs(world, water, gap):
				var line := "%s water at %s: %s" % [body, value, finding]
				if line not in found: found.append(line)
		world.waters.set_level(body, resting, true)
	return found

## Every z-fighting pair among a world's static scenery (spirits excluded).
## With a `water` body, only pairs of one of its faces and one opaque face.
static func coplanar_pairs(world: Node3D, water: Node3D = null, gap: float = COPLANAR) -> Array[String]:
	var skip: Array = world.actors.values() if "actors" in world else []
	var faces: Array = [[], [], []]
	for node: Node in world.terrain.find_children("*", "MeshInstance3D", true, false):
		if _under_any(node, skip): continue
		_faces(node as MeshInstance3D, world, faces)
	if water != null:
		for node: Node in water.get_children():
			if node is MeshInstance3D: _water_faces(node as MeshInstance3D, world, faces)
	var found: Array[String] = []
	for axis in range(3):
		var list: Array = faces[axis]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
		for i in range(list.size()):
			var a: Dictionary = list[i]
			for j in range(i + 1, list.size()):
				var b: Dictionary = list[j]
				if b.at - a.at > gap: break
				if a.sign != b.sign or a.node == b.node or a.look == b.look: continue
				if water != null and a.has("water") == b.has("water"): continue
				var overlap := _overlap(a, b)
				if overlap < MIN_OVERLAP: continue
				# Named in a fixed order, so a pair reads the same on every stage.
				var first := a if _path(a.node, world) <= _path(b.node, world) else b
				var second := b if first == a else a
				found.append("%s and %s (%s%s at %.4f and %.4f, overlap %.0f cm2)" % [_path(first.node, world), _path(second.node, world), "+" if a.sign > 0 else "-", "xyz"[axis], first.at, second.at, overlap * 10000.0])
	if water == null: found.append_array(_side_pairs(world, skip, gap))
	return found

## Two cylinders on one axis whose round sides coincide: centres and radii
## within `gap`, along a shared stretch of the axis, in different looks.
static func _side_pairs(world: Node3D, skip: Array, gap: float) -> Array[String]:
	var sides: Array = []
	for node: Node in world.terrain.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not mesh.mesh is CylinderMesh or _under_any(mesh, skip): continue
		var look := _look(mesh)
		if look.is_empty(): continue
		var cylinder := mesh.mesh as CylinderMesh
		if absf(cylinder.top_radius - cylinder.bottom_radius) > 0.0001: continue
		var shape := world.global_transform.affine_inverse() * mesh.global_transform
		var up := shape.basis.y.normalized()
		var across := shape.basis.x.length()
		if absf(shape.basis.z.length() - across) > 0.0001: continue
		for axis in range(3):
			if absf(up[axis]) < ALIGNED: continue
			var half := cylinder.height * 0.5 * shape.basis.y.length()
			var centre := Vector2(shape.origin[(axis + 1) % 3], shape.origin[(axis + 2) % 3])
			sides.append({"axis": axis, "centre": centre, "radius": cylinder.top_radius * across, "low": shape.origin[axis] - half, "high": shape.origin[axis] + half, "node": mesh, "look": look})
	sides.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.axis < b.axis or (a.axis == b.axis and a.centre.x < b.centre.x))
	var found: Array[String] = []
	for i in range(sides.size()):
		var a: Dictionary = sides[i]
		for j in range(i + 1, sides.size()):
			var b: Dictionary = sides[j]
			if a.axis != b.axis or b.centre.x - a.centre.x > gap: break
			if a.look == b.look or a.node == b.node: continue
			if (a.centre as Vector2).distance_to(b.centre) > gap or absf(float(a.radius) - float(b.radius)) > gap: continue
			var shared := minf(a.high, b.high) - maxf(a.low, b.low)
			if shared < MIN_SIDE_OVERLAP: continue
			var first := a if _path(a.node, world) <= _path(b.node, world) else b
			var second := b if first == a else a
			found.append("%s and %s (round sides on %s, radius %.4f and %.4f, %.0f cm shared)" % [_path(first.node, world), _path(second.node, world), "xyz"[a.axis], first.radius, second.radius, shared * 100.0])
	return found

## The smallest safe gap (metres) between two horizontal faces in this world:
## COPLANAR, or MIN_DEPTH_STEPS of its camera's depth steps measured along the
## view ray, whichever is larger. Horizontal faces dy apart lie dy / |view.y|
## apart along the ray (1.28 dy for the usual (3, 13, 10) camera offset).
static func min_gap(world: Node3D) -> float:
	var camera: Camera3D = world.get("camera")
	if camera == null: return COPLANAR
	var step := (camera.far - camera.near) / float(1 << DEPTH_BITS)
	var down := absf(camera.global_transform.basis.z.normalized().y)
	return maxf(COPLANAR, MIN_DEPTH_STEPS * step * down)

## A spirit's ground shadow (SpiritVisual.SHADOW_TOP above its feet) is a
## translucent disc: it writes no depth, so an opaque face within `gap` of it
## shows through in stripes. Swept over every place a spirit stands: each
## island and route of the stage, plus the places a world draws a spirit
## standing that the chapter does not list (spirit_supports(), such as the
## Wishing Well's bucket), with the disc's reach past their edges. Stairs are
## left out: a spirit only passes through each height on them.
static func shadow_pairs(world: Node3D, view: Dictionary, gap: float) -> Array[String]:
	var skip: Array = world.actors.values() if "actors" in world else []
	var faces: Array = [[], [], []]
	for node: Node in world.terrain.find_children("*", "MeshInstance3D", true, false):
		if _under_any(node, skip): continue
		_faces(node as MeshInstance3D, world, faces)
	var supports: Array = []
	for list: String in ["islands", "bridges"]:
		for space: Dictionary in view.get(list, []):
			var r: Array = space.rect_cm
			supports.append({"rect": Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0), "y": float(space.get("height_cm", 0)) / 100.0, "name": "%s %s" % ["island" if list == "islands" else "route", space.get("id", "")]})
	if world.has_method("spirit_supports"): supports.append_array(world.spirit_supports())
	var found: Array[String] = []
	for support: Dictionary in supports:
		var area: Rect2 = support.rect
		# Faces on the y axis keep their rectangle as (z, x).
		var reach := Rect2(Vector2(area.position.y, area.position.x), Vector2(area.size.y, area.size.x)).grow(SpiritVisual.SHADOW_RADIUS)
		var shadow: float = float(support.y) + SpiritVisual.SHADOW_TOP
		var disc := {"rect": reach, "outline": _corners(reach)}
		for face: Dictionary in faces[1]:
			if absf(float(face.at) - shadow) > gap: continue
			var overlap := _overlap(face, disc)
			if overlap < MIN_OVERLAP: continue
			found.append("spirit shadow at %.4f on %s and %s (%.1f mm apart, needs %.1f, overlap %.0f cm2)" % [shadow, support.name, _path(face.node, world), absf(float(face.at) - shadow) * 1000.0, gap * 1000.0, overlap * 10000.0])
	return found

## Dressing that floats or cuts into the stage, measured from the built world,
## one line each. Every dressing prop either rests on ground or stands in
## water reaching its bed with a waterline:
##  - Ground is the top of every shown opaque mesh that is not dressing (a
##    floor, its lip, a deck, a quay, a foreshore) and of every bank. Each
##    point under a prop's foot (its lowest meshes, where it meets the ground)
##    lies on one, the prop's base at most REST over its top and at most PropRules.SUNK
##    under it. A bank itself touches a floor or a bank that does.
##  - Over a body of water a point passes only for a kind that may stand in
##    open water (Props.stands_in_water()) when the prop reaches the water's
##    bed (its lowest mesh at most PropRules.BED_GRACE over it; a boat floats) and
##    is marked in_water (water_world._waterline: it sends no rings), so at every
##    level, low tide too.
##  - No mesh of a prop cuts into a walking space (the floor's slab or the
##    room a spirit walks in), a control's place, any other shown mesh of the
##    world (a floor, a deck, a wall, a piece) but the ground under it, or
##    another prop, by more than PropRules.CUT across, along and in height.
static func dressing_faults(world: Node3D, view: Dictionary) -> Array[String]:
	var to_local: Transform3D = world.terrain.global_transform.affine_inverse()
	var props: Array = world.terrain.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.has_meta("dressing_kind") and node.has_meta("dressing_spec") and not node.has_meta("rider"))
	var owner_of := {}
	for node: Node3D in props:
		for mesh: Node in node.find_children("*", "MeshInstance3D", true, false): owner_of[mesh] = node
	var waters: Variant = world.get("waters")
	# Every shown opaque mesh as a box: ground tops, walls, and each prop's own.
	var grounds: Array = []
	var walls: Array = []
	var parts := {}
	var skip: Array = world.actors.values() if "actors" in world else []
	# Ropes over a stage: their one box holds all the air they cross.
	skip.append_array(world.terrain.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.has_meta("airy")))
	for node: Node in world.terrain.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree() or _look(mesh) == "" or _under_any(mesh, skip): continue
		var shape := _box_of(mesh, to_local)
		var prop: Node3D = owner_of.get(mesh)
		if prop == null:
			grounds.append(shape)
			walls.append(shape)
			continue
		if str(prop.get_meta("dressing_kind")) == "bank": grounds.append(shape.merged({"bank": prop}))
		if str(prop.get_meta("dressing_kind")) in PropRules.LAID: grounds.append(shape)
		if not parts.has(prop): parts[prop] = []
		parts[prop].append(shape)
	var found: Array[String] = []
	found.append_array(_loose_banks(props, grounds, view))
	var spaces := PropRules.walkable(view)
	var places := PropRules.places(view, PropRules.heights(view))
	var floors := PropRules.grounds(view)
	var levels := PropRules.heights(view)
	for prop: Node3D in props:
		var spec: Dictionary = prop.get_meta("dressing_spec")
		var kind := str(spec.get("kind", ""))
		var shapes: Array = parts.get(prop, [])
		if kind == "bank" or shapes.is_empty() or kind in Props.HUNG + Props.GLOWS + Props.FIXTURES + Props.FLIES or bool(spec.get("wall", false)): continue
		var label := "%s at %s" % [kind, spec.get("at", [spec.get("from", ""), spec.get("to", "")])]
		# Where it is set (its surface and "y"): a sunk prop's lowest mesh is far under it.
		var base := float(levels.get(str(spec.get("surface", "")), 0.0)) + float(spec.get("y", 0)) / 100.0
		var low := INF
		for shape: Dictionary in shapes: low = minf(low, float(shape.low))
		var wading := prop.has_meta("in_water")
		# What floats on a "sea" prop needs nothing else under it.
		if Props.floats(spec) and props.any(func(other: Node3D) -> bool: return other.name.begins_with("Prop_sea") and low <= other.position.y and other.position.y - low < Props.extent(spec).height): continue
		# Where it meets the ground: the meshes whose foot is its lowest.
		var off: Array = []
		var wet := false
		for shape: Dictionary in shapes:
			if float(shape.low) > low + FOOT_BAND: continue
			for point: Vector2 in shape.foot:
				# Over open water only what stands above its highest level is ground.
				var body: String = "" if waters == null or _on_floor(point, floors) else str(waters.body_under(point * 100.0))
				var dry := -INF if body.is_empty() else _highest(waters, body)
				if grounds.any(func(ground: Dictionary) -> bool: return ground.get("bank") != prop and float(ground.high) >= dry and low <= float(ground.high) + PropRules.REST and low >= float(ground.high) - PropRules.SUNK and _bounds(ground.outline).grow(PropRules.EDGE_GRACE).has_point(point) and (_bounds(ground.outline).has_point(point) or Geometry2D.is_point_in_polygon(point, ground.outline))):
					continue
				# Set on something by hand ("as_put"): whatever prop is there holds it.
				if bool(spec.get("as_put", false)) and parts.keys().any(func(other: Node3D) -> bool: return other != prop and parts[other].any(func(under: Dictionary) -> bool: return low > float(under.low) and low <= float(under.high) + PropRules.REST and _bounds(under.outline).grow(0.02).has_point(point))): continue
				if not body.is_empty():
					wet = true
					if wading and Props.stands_in_water(kind) and (kind in Props.FLOATS or low <= float(waters.bed_at(point * 100.0)) + PropRules.BED_GRACE): continue
				off.append(point)
		if not off.is_empty():
			found.append("%s floats: %s (%d foot points off, first at %.2f, %.2f; foot at %.2f m)" % [label, "stands in water short of its bed or with no waterline" if wet else "rests on nothing", off.size(), off[0].x, off[0].y, low])
		# Set by hand on a prop's own slope or slats: its foot is at what is drawn there, and boxes say nothing of the rest.
		var under := _put_on(prop, low, shapes, parts, to_local) if bool(spec.get("as_put", false)) else {}
		if absf(float(under.get("gap", 0.0))) > PropRules.REST: found.append("%s is %.2f m %s what it is set on" % [label, absf(under.gap), "over" if under.gap > 0.0 else "sunk in"])
		if bool(Props.extent(spec).flat): continue
		# What it cuts into.
		var cuts: Dictionary = {}
		var footing := PropRules.footing(spec, levels)
		for whole: Dictionary in shapes:
			var shape := whole.merged({"outline": whole.round}, true)
			for space: Dictionary in spaces:
				# A desk wholly inside a solid item spot's kept-out circle stands where no pip walks.
				if PropRules.in_kept(_bounds(shape.outline), space): continue
				# A nook prop stands on its own floor in a dead corner, clear of every other walking space.
				if bool(footing.nook) and PropRules.nook_fits(footing, space): continue
				# A space level's scenery stands where pips jump, and is stood on.
				if PropRules.carries(footing, space): continue
				var room := {"outline": _corners((space.rect as Rect2).grow(-PropRules.EDGE_GRACE)), "low": float(space.y) - SLAB, "high": float(space.y) + float(space.rise) + PropRules.SPIRIT}
				if _cuts(shape, room): cuts["walking space " + str(space.name)] = true
			for place: Dictionary in places:
				if PropRules.in_kept(_bounds(shape.outline), place): continue
				var room := {"outline": _corners(place.rect), "low": float(place.y), "high": float(place.y) + PropRules.SPIRIT}
				if _cuts(shape, room): cuts[str(place.name)] = true
			for wall: Dictionary in walls:
				# The ground it stands on or sunk in is not in its way, nor is what
				# hangs in the air (bunting, fireflies): a wall rises from about its ground.
				if float(wall.high) <= low + PropRules.SUNK + 0.001 or float(wall.low) > base + WALL_FOOT: continue
				if _cuts(shape, wall): cuts["%s (%s, %.2f to %.2f m)" % [wall.name, _bounds(wall.outline), wall.low, wall.high]] = true
			# Every other floor the world shows (the whole chapter's), as its slab.
			for island: Dictionary in view.get("chapter_islands", []):
				if str(island.id) == str(spec.get("surface", "")): continue
				var top := float(island.get("height_cm", 0)) / 100.0
				if _cuts(shape, {"outline": _corners(PropRules.rect(island.rect_cm)), "low": top - SLAB, "high": top}): cuts["floor " + str(island.id)] = true
			for other: Node3D in parts:
				if other == prop or str(other.get_meta("dressing_kind")) == "bank" or bool(Props.extent(other.get_meta("dressing_spec")).flat): continue
				# What it is set on holds it from under: only what comes up through it is in its way.
				if other in under.get("props", []):
					if goes_through(prop, other, low + PropRules.REST, to_local): cuts["%s, which it is set on" % other.get_meta("dressing_spec").get("kind", "?")] = true
					continue
				for piece: Dictionary in parts[other]:
					if _cuts(shape, piece.merged({"outline": piece.round}, true)) and _stands_in(shape, piece, to_local):
						var theirs: Dictionary = other.get_meta("dressing_spec")
						cuts["%s at %s" % [theirs.get("kind", "?"), theirs.get("at", theirs.get("from", ""))]] = true
		for what: String in cuts: found.append("%s cuts into %s" % [label, what])
	return found

## The props under the foot of `prop` (its lowest point at `low`) and how far over what they draw there it is, from its middling
## foot point: {"props", "gap" (m, below 0: sunk in)}; {} where there is no prop under it.
static func _put_on(prop: Node3D, low: float, shapes: Array, parts: Dictionary, to_local: Transform3D) -> Dictionary:
	var points: Array = []
	for shape: Dictionary in shapes:
		if float(shape.low) <= low + FOOT_BAND: points.append_array(Array(shape.foot))
	var under: Array = []
	var tops: Array = []
	for other: Node3D in parts:
		if other == prop or not parts[other].any(func(piece: Dictionary) -> bool: return low > float(piece.low) and low <= float(piece.high) + PropRules.REST and points.any(func(point: Vector2) -> bool: return _bounds(piece.outline).has_point(point))): continue
		under.append(other)
	for point: Vector2 in points:
		var top := -INF
		for other: Node3D in under:
			for mesh: MeshInstance3D in other.find_children("*", "MeshInstance3D", true, false):
				var faces := (to_local * mesh.global_transform) * mesh.mesh.get_faces()
				for at in range(0, faces.size(), 3):
					var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(point.x, low + PropRules.SUNK, point.y), Vector3.DOWN, faces[at], faces[at + 1], faces[at + 2])
					if hit != null: top = maxf(top, hit.y)
		if top > -INF: tops.append(top)
	if tops.is_empty(): return {}
	tops.sort()
	return {"props": under, "gap": low - float(tops[tops.size() / 2])}

## Whether what is drawn of two props cuts through each other anywhere higher than `above`.
static func goes_through(prop: Node3D, other: Node3D, above: float, to_local: Transform3D) -> bool:
	for pair: Array in [[prop, other], [other, prop]]:
		for solid: MeshInstance3D in pair[1].find_children("*", "MeshInstance3D", true, false):
			var into := (to_local * solid.global_transform).affine_inverse()
			var skin: TriangleMesh = solid.mesh.generate_triangle_mesh()
			for mesh: MeshInstance3D in pair[0].find_children("*", "MeshInstance3D", true, false):
				var faces := (into * to_local * mesh.global_transform) * mesh.mesh.get_faces()
				for at in faces.size():
					var hit := skin.intersect_segment(faces[at], faces[at - 2 if at % 3 == 2 else at + 1])
					if not hit.is_empty() and (into.affine_inverse() * (hit.position as Vector3)).y > above: return true
	return false

## A prop's foot: its meshes whose bottom is this near its lowest point.
const FOOT_BAND := 0.03
## A wall rises from no higher than this over where a prop is set (metres).
const WALL_FOOT := 0.3
## A walking space's slab under its floor, which nothing cuts.
const SLAB := 0.25

## A mesh as {outline (its box's corners on the ground, terrain space), low,
## high, name}.
static func _box_of(mesh: MeshInstance3D, to_local: Transform3D) -> Dictionary:
	var placed: Transform3D = to_local * mesh.global_transform
	var aabb := mesh.mesh.get_aabb()
	var box: AABB = placed * aabb
	var corners := PackedVector2Array()
	for index in range(8):
		var corner: Vector3 = placed * aabb.get_endpoint(index)
		corners.append(Vector2(corner.x, corner.z))
	var outline := Geometry2D.convex_hull(corners)
	if outline.size() > 1 and outline[0] == outline[outline.size() - 1]: outline.remove_at(outline.size() - 1)
	# Where it meets the ground: points over its bottom face, inside the ellipse
	# its box holds (a round foot is no wider than itself), a grace in.
	var foot := PackedVector2Array()
	var middle := aabb.get_center()
	var reach := Vector2(maxf(aabb.size.x * 0.5 - PropRules.EDGE_GRACE * 2.0, 0.0), maxf(aabb.size.z * 0.5 - PropRules.EDGE_GRACE * 2.0, 0.0))
	for i in range(5):
		for j in range(5):
			var u := float(i) / 2.0 - 1.0
			var v := float(j) / 2.0 - 1.0
			if u * u + v * v > 1.0001: continue
			var point: Vector3 = placed * Vector3(middle.x + u * reach.x, aabb.position.y, middle.z + v * reach.y)
			foot.append(Vector2(point.x, point.z))
	# Its body seen from above as the ellipse its box holds, eight-sided: a
	# prop's mesh is mostly round, and a turned box's corners are empty air.
	var round := PackedVector2Array()
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		var point: Vector3 = placed * Vector3(middle.x + cos(angle) * aabb.size.x * 0.5, middle.y, middle.z + sin(angle) * aabb.size.z * 0.5)
		round.append(Vector2(point.x, point.z))
	return {"outline": outline, "round": round, "foot": foot, "low": box.position.y, "high": box.end.y, "mesh": mesh, "name": str(mesh.get_parent().name) + "/" + str(mesh.name)}

## What `piece` draws over and beside `shape`'s own place reaches into its height. A long bent thing's box (a stream's) holds the
## bank inside its bend too, where nothing of it is.
static func _stands_in(shape: Dictionary, piece: Dictionary, to_local: Transform3D) -> bool:
	var mesh: MeshInstance3D = piece.mesh
	var place := _bounds(shape.outline)
	var low := INF
	var high := -INF
	var faces := (to_local * mesh.global_transform) * mesh.mesh.get_faces()
	for at in range(0, faces.size(), 3):
		var drawn := Rect2(faces[at].x, faces[at].z, 0.0, 0.0).expand(Vector2(faces[at + 1].x, faces[at + 1].z)).expand(Vector2(faces[at + 2].x, faces[at + 2].z))
		if not drawn.intersects(place, true): continue
		low = minf(low, minf(faces[at].y, minf(faces[at + 1].y, faces[at + 2].y)))
		high = maxf(high, maxf(faces[at].y, maxf(faces[at + 1].y, faces[at + 2].y)))
	return minf(float(shape.high), high) - maxf(float(shape.low), low) > PropRules.CUT

## A point on a floor or a crossing of the stage (its lip too): never open water.
static func _on_floor(point: Vector2, floors: Array) -> bool:
	return floors.any(func(ground: Dictionary) -> bool: return (ground.rect as Rect2).has_point(point))

## The highest a body of water ever stands (metres).
static func _highest(waters: Variant, body: String) -> float:
	var top := -INF
	for level: Variant in (waters.levels_of(body) as Dictionary).values(): top = maxf(top, float(level))
	return top

## Two boxes share more than PropRules.CUT across, along and in height.
static func _cuts(one: Dictionary, two: Dictionary) -> bool:
	if minf(float(one.high), float(two.high)) - maxf(float(one.low), float(two.low)) <= PropRules.CUT: return false
	if not _bounds(one.outline).intersects(_bounds(two.outline)): return false
	if (one.outline as PackedVector2Array).size() < 3 or (two.outline as PackedVector2Array).size() < 3: return false
	for shared: PackedVector2Array in Geometry2D.intersect_polygons(one.outline, two.outline):
		var area := _bounds(shared)
		if area.size.x > PropRules.CUT and area.size.y > PropRules.CUT: return true
	return false

## Banks that touch no floor (stage floor or ground that is not dressing)
## nor a bank that does.
static func _loose_banks(props: Array, grounds: Array, view: Dictionary) -> Array[String]:
	var floors: Array = PropRules.grounds(view).map(func(ground: Dictionary) -> Dictionary: return {"outline": _corners(ground.rect), "low": float(ground.top) - PropRules.SUNK, "high": ground.top})
	floors.append_array(grounds.filter(func(ground: Dictionary) -> bool: return not ground.has("bank")))
	var loose: Array = props.filter(func(node: Node3D) -> bool: return str(node.get_meta("dressing_kind")) == "bank")
	var held: Array = []
	var grew := true
	while grew:
		grew = false
		for bank: Node3D in loose.duplicate():
			var mine: Array = grounds.filter(func(ground: Dictionary) -> bool: return ground.get("bank") == bank)
			if mine.is_empty(): continue
			var touches := func(ground: Dictionary) -> bool:
				return mine.any(func(part: Dictionary) -> bool: return float(ground.high) >= float(part.low) and float(ground.low) <= float(part.high) and _bounds(ground.outline).grow(PropRules.EDGE_GRACE).intersects(_bounds(part.outline)))
			var held_parts: Array = grounds.filter(func(ground: Dictionary) -> bool: return held.has(ground.get("bank")))
			if floors.any(touches) or held_parts.any(touches):
				held.append(bank)
				loose.erase(bank)
				grew = true
	var found: Array[String] = []
	for bank: Node3D in loose: found.append("bank over %s floats: touches no floor" % [(bank.get_meta("dressing_spec") as Dictionary).get("rect", "")])
	return found

## Every built mesh standing where a pip must stand on this stage (the
## shared rule, kit/prop_rules.gd stands_in()), one line each. The pips, the
## carried things (the seed, Long Way Home lens, a ball at its own spot) and
## the garden's four leaves (a plant that opens as it readies, walked through
## like grass) are not bodies in the way, nor are a goal bell's two pull ropes
## (bell.gd add_pulls(): each thin, drawn as one mesh, there to be taken hold
## of). Each finding is {body (the node
## under the terrain it belongs to), line}.
static func step_on_faults(world: Node3D, view: Dictionary) -> Array[Dictionary]:
	var skip: Array = world.actors.values() if "actors" in world else []
	for carried: String in ["seed", "garden_activation"]:
		if carried in world and is_instance_valid(world.get(carried)): skip.append(world.get(carried))
	if "_prop_nodes" in world: skip.append_array(world._prop_nodes.values())
	skip.append_array(world.terrain.find_children("BellPulls", "MeshInstance3D", true, false))
	var spots := PropRules.stand_spots(view)
	for spot: Dictionary in spots:
		if spot.kind == "props": skip.append_array(world.terrain.find_children(str(spot.id), "Node3D", true, false))
	var found: Array[Dictionary] = []
	var to_local: Transform3D = world.terrain.global_transform.affine_inverse()
	for node: Node in world.terrain.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree() or _under_any(mesh, skip) or _look(mesh) == "": continue
		var placed: Transform3D = to_local * mesh.global_transform
		var box: AABB = placed * mesh.mesh.get_aabb()
		var corners := PackedVector2Array()
		for index in range(8):
			var corner: Vector3 = placed * mesh.mesh.get_aabb().get_endpoint(index)
			corners.append(Vector2(corner.x, corner.z))
		var outline := Geometry2D.convex_hull(corners)
		for spot: Dictionary in spots:
			if PropRules.stands_in(outline, box.position.y, box.end.y, spot) and _face_stands_in(mesh.mesh, placed, spot):
				var body: Node = mesh
				while body.get_parent() != world.terrain: body = body.get_parent()
				found.append({"body": str(body.name), "line": "%s %s: %s rises %.2f m over its floor" % [spot.kind, spot.id, _path(mesh, world), box.end.y - float(spot.y)]})
	return found

## Whether any one face of `mesh` (at `placed`) stands in `spot`: a rope that bends round it only boxes it in.
static func _face_stands_in(mesh: Mesh, placed: Transform3D, spot: Dictionary) -> bool:
	var faces := placed * mesh.get_faces()
	for index in range(0, faces.size(), 3):
		var face := AABB(faces[index], Vector3.ZERO).expand(faces[index + 1]).expand(faces[index + 2])
		# A small face of a big body still counts: it is taken as wide as the smallest body that does.
		var small := maxf(PropRules.SMALL_STAND * 1.01 - maxf(face.size.x, face.size.z), 0.0) / 2.0
		var low := Vector2(face.position.x, face.position.z) - Vector2.ONE * small
		var high := Vector2(face.end.x, face.end.z) + Vector2.ONE * small
		if PropRules.stands_in(PackedVector2Array([low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]), face.position.y, face.end.y, spot): return true
	return _holds(faces, Vector3(spot.at.x, float(spot.y) + (PropRules.STEP_ON + PropRules.STEP_HEAD) / 2.0, spot.at.y))

## Whether `point` is inside the closed shape of `faces` (a tall body over a whole spot has no face in it): a
## ray from it crosses an odd number of them. It leans a little, so it never runs along an edge.
static func _holds(faces: PackedVector3Array, point: Vector3) -> bool:
	var crossed := 0
	for index in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(point, Vector3(1.0, 0.0137, 0.0071), faces[index], faces[index + 1], faces[index + 2]) != null: crossed += 1
	return crossed % 2 == 1

## A node's own name, or "~" for an engine-numbered anonymous one.
static func _label(node: Node) -> String:
	return "~" if str(node.name).begins_with("@") else str(node.name)

static func _under_any(node: Node, roots: Array) -> bool:
	for candidate: Node in roots:
		if candidate == node or candidate.is_ancestor_of(node): return true
	return false

## A readable name for an anonymous mesh: its parent, shape, size and colour.
static func _path(node: MeshInstance3D, world: Node3D) -> String:
	var parent := node.get_parent()
	var size: Vector3 = (node.mesh as BoxMesh).size if node.mesh is BoxMesh else Vector3((node.mesh as CylinderMesh).bottom_radius, (node.mesh as CylinderMesh).height, (node.mesh as CylinderMesh).top_radius) if node.mesh is CylinderMesh else node.mesh.get_aabb().size
	var at := (world.global_transform.affine_inverse() * node.global_transform).origin
	return "%s/%s %s %.3fx%.3fx%.3f #%s at (%.2f, %.3f, %.2f)" % [_label(parent) if parent != world.terrain else "", _label(node), "box" if node.mesh is BoxMesh else "cylinder" if node.mesh is CylinderMesh else "mesh", size.x, size.y, size.z, (node.material_override as StandardMaterial3D).albedo_color.to_html(false) if node.material_override is StandardMaterial3D else "painted", at.x, at.y, at.z]

## A mesh's opaque look ("" for a see-through one, which writes no depth).
static func _look(node: MeshInstance3D) -> String:
	var mat := node.material_override as StandardMaterial3D
	if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a < 1.0: return ""
	return "%s|%s|%s|%s" % [mat.albedo_color.to_html(), mat.emission_enabled, mat.emission.to_html() if mat.emission_enabled else "", mat.vertex_color_use_as_albedo]

## The flat faces of a box, and the round caps of a cylinder, that face +x,
## +y or +z in world space (only those face the chapter camera at (3, 13, 10)),
## however the piece is turned about that axis: {at, sign, rect (the outline's
## bounds on the other two axes), outline (its corners there; a cap's is traced
## only when needed, _outline()), node, look}. Faces on the y axis keep their
## rectangle as (z, x).
static func _faces(node: MeshInstance3D, world: Node3D, faces: Array) -> void:
	var look := _look(node)
	if look.is_empty(): return
	var shape := world.global_transform.affine_inverse() * node.global_transform
	var outlines: Array = []
	if node.mesh is BoxMesh:
		var half := (node.mesh as BoxMesh).size * 0.5
		for column in range(3):
			var direction := shape.basis[column].normalized()
			for axis in range(3):
				if absf(direction[axis]) < ALIGNED: continue
				var out := signf(direction[axis])
				var a := (column + 1) % 3
				var b := (column + 2) % 3
				var corners: Array[Vector3] = []
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var local := Vector3.ZERO
					local[column] = half[column] * out
					local[a] = half[a] * corner.x
					local[b] = half[b] * corner.y
					corners.append(shape * local)
				outlines.append([axis, corners])
	elif node.mesh is CylinderMesh:
		var cylinder := node.mesh as CylinderMesh
		var up := shape.basis.y.normalized()
		for axis in range(3):
			if absf(up[axis]) < ALIGNED: continue
			var out := signf(up[axis])
			var radius := cylinder.top_radius if out > 0.0 else cylinder.bottom_radius
			if radius <= 0.0: break
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var centre := shape * Vector3(0, cylinder.height * 0.5 * out, 0)
			var across := shape.basis.x * radius
			var along := shape.basis.z * radius
			var reach := Vector2(Vector2(across[u], along[u]).length(), Vector2(across[v], along[v]).length())
			faces[axis].append({"at": centre[axis], "sign": 1, "rect": Rect2(Vector2(centre[u], centre[v]) - reach, reach * 2.0), "cap": [Vector2(centre[u], centre[v]), Vector2(across[u], across[v]), Vector2(along[u], along[v])], "node": node, "look": look})
	for item: Array in outlines:
		var axis: int = item[0]
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var outline := PackedVector2Array()
		for corner: Vector3 in item[1]: outline.append(Vector2(corner[u], corner[v]))
		faces[axis].append({"at": (item[1][0] as Vector3)[axis], "sign": 1, "rect": _bounds(outline), "outline": outline, "node": node, "look": look})

static func _bounds(outline: PackedVector2Array) -> Rect2:
	var rect := Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline: rect = rect.expand(point)
	return rect

static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])

## A face's outline; a round cap's is traced (CAP_SIDES corners) and kept.
static func _outline(face: Dictionary) -> PackedVector2Array:
	if not face.has("outline"):
		var outline := PackedVector2Array()
		for index in range(CAP_SIDES):
			var angle := TAU * float(index) / float(CAP_SIDES)
			outline.append(face.cap[0] + face.cap[1] * cos(angle) + face.cap[2] * sin(angle))
		face["outline"] = outline
	return face.outline

## The area two faces on one plane share, by their outlines (both convex).
static func _overlap(a: Dictionary, b: Dictionary) -> float:
	if (a.rect as Rect2).intersection(b.rect).get_area() < MIN_OVERLAP: return 0.0
	var shared := _ccw(_outline(a))
	var clip := _ccw(_outline(b))
	for i in range(clip.size()):
		if shared.is_empty(): return 0.0
		var from := clip[i]
		var to := clip[(i + 1) % clip.size()]
		var kept := PackedVector2Array()
		for j in range(shared.size()):
			var p := shared[j]
			var q := shared[(j + 1) % shared.size()]
			var p_in := (to - from).cross(p - from) >= 0.0
			var q_in := (to - from).cross(q - from) >= 0.0
			if p_in: kept.append(p)
			if p_in != q_in:
				var hit: Variant = Geometry2D.line_intersects_line(p, q - p, from, to - from)
				if hit != null: kept.append(hit)
		shared = kept
	return absf(_area(shared))

static func _area(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(points.size()): total += points[i].cross(points[(i + 1) % points.size()])
	return total * 0.5

static func _ccw(points: PackedVector2Array) -> PackedVector2Array:
	if _area(points) >= 0.0: return points
	var turned := points.duplicate()
	turned.reverse()
	return turned

## The camera-facing faces of a water mesh, whatever it is built from: one per
## triangle that faces +x, +y or +z, as that triangle's bounding rectangle.
static func _water_faces(node: MeshInstance3D, world: Node3D, faces: Array) -> void:
	var mat := node.material_override as StandardMaterial3D
	var look := "water|" + (mat.albedo_color.to_html() if mat != null else "")
	var shape := world.global_transform.affine_inverse() * node.global_transform
	var turn := shape.basis.inverse().transposed()
	for surface in range(node.mesh.get_surface_count()):
		var arrays := node.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var order := PackedInt32Array(range(points.size()))
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty(): order = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, order.size() - 2, 3):
			var normal := (turn * normals[order[i]]).normalized()
			for axis in range(3):
				if normal[axis] < ALIGNED: continue
				var u := (axis + 1) % 3
				var v := (axis + 2) % 3
				var corner := shape * points[order[i]]
				var low := Vector2(corner[u], corner[v])
				var high := low
				for k in range(1, 3):
					var point := shape * points[order[i + k]]
					low = Vector2(minf(low.x, point[u]), minf(low.y, point[v]))
					high = Vector2(maxf(high.x, point[u]), maxf(high.y, point[v]))
				var outline := PackedVector2Array()
				for k in range(3):
					var point := shape * points[order[i + k]]
					outline.append(Vector2(point[u], point[v]))
				faces[axis].append({"at": corner[axis], "sign": 1, "rect": Rect2(low, high - low), "outline": outline, "node": node, "look": look, "water": true})

func _shared_looks() -> Array:
	var looks: Array = []
	for mat: StandardMaterial3D in Primitives.shared_materials():
		looks.append([mat.albedo_color, mat.transparency, mat.emission_enabled, mat.emission, mat.emission_energy_multiplier])
	return looks

## Every presentation script builds in-world text only through the kit.
func _check_world_text_kit() -> void:
	var files := _scripts("res://presentation")
	_check(files.size() > 20, "The world text sweep sees the presentation scripts")
	for path: String in files:
		if path in WORLD_TEXT_KIT or path in WORLD_TEXT_PENDING: continue
		var source := FileAccess.get_file_as_string(path)
		for maker: String in ["Label3D.new()", "TextMesh.new()"]:
			_check(not source.contains(maker), "%s builds its own in-world text (%s). Use the kit: LabelBubble.create(parent, anchor, values, selected) from res://presentation/kit/label_bubble.gd for a control or place, or Badges.make(spirit) from res://presentation/kit/badges.gd for a spirit." % [path, maker])
		if source.contains("QuadMesh.new()"):
			_check(QUAD_USES.has(path), "%s builds a QuadMesh. A label plate comes with LabelBubble.create (res://presentation/kit/label_bubble.gd); a quad that carries no text goes in QUAD_USES in tests/test_dressing_lint.gd with its reason." % path)
	for path: String in WORLD_TEXT_PENDING:
		_check(FileAccess.file_exists(path), "A pending world text file still exists (drop it from WORLD_TEXT_PENDING): " + path)

func _scripts(folder: String) -> Array[String]:
	var result: Array[String] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"): result.append(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder):
		result.append_array(_scripts(folder.path_join(child)))
	return result
