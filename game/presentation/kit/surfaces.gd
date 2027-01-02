extends RefCounted
## World kit: warm ground styles for a walkable island. The visible top is
## the island's drawn shape at the parent's height: its rectangle reaching
## past the walkable edge by what the drawn pip reaches over it
## (kit/walk_reach.gd), cut round its neighbours; trims run along that shape's
## outer edges and the rock stays under the walkable rectangle. Each floor
## registers its drawn top as a ground (kit/contact_shadows.gd), so what stands
## on it is baked into it; a "worn" style (grass) wears round a base.
## Every piece but the rock is one of the kit's cached boxes (nothing resizes
## a floor), so a chapter opened again makes none of them again (while the
## kit keeps them, Primitives.KEPT_SHAPES).

const Primitives = preload("res://presentation/kit/primitives.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const MoonShell = preload("res://presentation/kit/moon_shell.gd")
const BookPile = preload("res://presentation/kit/book_pile.gd")

const STYLES := {
	# Meadow grass over a soil band and warm sandstone. A floating shell under
	# it (island_world.gd _island_shell) runs the band down into deeper soil, a
	# darker underside and roots.
	"grass": {"top": Color("7fa564"), "trim": Color("94b878"), "skirt": Color("62894f"), "band": Color("8a6b4e"), "rock": Color("b49a76"), "lines": "", "worn": true,
		"soil": Color("6f5440"), "underside": Color("533e2d"), "root": Color("4a3729")},
	# A raised plank deck on beams, with no rock below: supports come from posts.
	"deck": {"top": Color("a07a55"), "trim": Color("8a6b4e"), "skirt": Color("7a5c40"), "band": Color("6b5038"), "rock": Color("a88f6c"), "lines": "x", "line": Color("8f6d4d"), "spacing": 0.36, "rockless": true, "prints": false},
	# Plank decking.
	"timber": {"top": Color("a8835c"), "trim": Color("8a6b4e"), "skirt": Color("7a5c40"), "band": Color("6b5038"), "rock": Color("a88f6c"), "lines": "x", "line": Color("8f6d4d"), "spacing": 0.36, "prints": false},
	# Cream and terracotta tiles.
	"tile": {"top": Color("d6bb98"), "trim": Color("c08a62"), "skirt": Color("b07a55"), "band": Color("9c7a5a"), "rock": Color("b49a76"), "lines": "xz", "line": Color("f0e2c8"), "spacing": 0.64},
	# Warm sandstone flags.
	"sandstone": {"top": Color("d3bc94"), "trim": Color("e2d0ad"), "skirt": Color("b39a74"), "band": Color("9c835f"), "rock": Color("a68d69"), "lines": "xz", "line": Color("bba27c"), "spacing": 0.9},
	# Harbour stone with a mossy lip.
	"harbour": {"top": Color("a89f8e"), "trim": Color("8fa56c"), "skirt": Color("7d9460"), "band": Color("8c7b63"), "rock": Color("8f7f68"), "lines": "xz", "line": Color("9c8d74"), "spacing": 1.1},
	# Pale harbour sand with a darker wet edge.
	"sand": {"top": Color("e6d6ac"), "trim": Color("ad9870"), "skirt": Color("b39d74"), "band": Color("9c835f"), "rock": Color("a68d69"), "lines": ""},
	# A beach's damp sand, darker than what is pale on it.
	"beach": {"top": Color("cdb48a"), "trim": Color("b2966b"), "skirt": Color("a3885f"), "band": Color("8a7356"), "rock": Color("8a7356"), "lines": ""},
	# Terracotta flags with a brick coping.
	"terracotta": {"top": Color("d39c74"), "trim": Color("a5553a"), "skirt": Color("b87a58"), "band": Color("9a5f45"), "rock": Color("a68d69"), "lines": "xz", "line": Color("c08560"), "spacing": 0.6},
	# Warm honey granite cobbles with a timber edge.
	"honey_cobble": {"top": Color("a77b45"), "trim": Color("6b4f37"), "skirt": Color("8a6638"), "band": Color("7a5a35"), "rock": Color("8f7f68"), "lines": "xz", "line": Color("8e6636"), "spacing": 0.32},
	# The Falls: mossy flagstones with a green lip, and pale river stone.
	"mossy_flags": {"top": Color("939c70"), "trim": Color("7d9460"), "skirt": Color("6f8456"), "band": Color("7c7a66"), "rock": Color("7f7d6c"), "lines": "xz", "line": Color("838d63"), "spacing": 0.5},
	"river_stone": {"top": Color("c4bea8"), "trim": Color("a9a48c"), "skirt": Color("9d987f"), "band": Color("8a8670"), "rock": Color("8a8670"), "lines": "xz", "line": Color("b0aa93"), "spacing": 0.9},
	# Fog Marsh: weathered boardwalk planks, every other one a shade darker,
	# with butt joints staggered along them ("alt", "joints"), and a reedy mud bank.
	"boardwalk": {"top": Color("c2a77f"), "trim": Color("8c7656"), "skirt": Color("7a6548"), "band": Color("5f4f3b"), "rock": Color("8a7d63"), "lines": "x", "line": Color("7f694b"), "spacing": 0.3,
		"alt": Color("b0956c"), "joints": 1.4},
	"reed_bank": {"top": Color("aaa27e"), "trim": Color("8f8a64"), "skirt": Color("7f7a58"), "band": Color("6f6548"), "rock": Color("7f7660"), "lines": "", "worn": true},
	# The space levels. "shell": the floor sits on its own little moon with a soft wavy lip instead of a straight edge and a
	# rock (kit/moon_shell.gd; "dents" names what marks its sides), and "patches" and "craters" are painted on its top.
	"moon_moss": {"top": Color("8fc99a"), "trim": Color("a9dcae"), "skirt": Color("5fa283"), "band": Color("5b9a7e"), "rock": Color("b3a5c9"), "underside": Color("76669a"), "lines": "", "worn": true, "shell": true, "dents": "side_crater",
		"patches": [Color("a2d8a6"), Color("7fbd90"), Color("b3e0ae")], "craters": 2, "crater_rim": Color("b7e2b4"), "crater_dish": Color("74b189")},
	"cheese_rock": {"top": Color("f1d388"), "trim": Color("fbe7b0"), "skirt": Color("d8a455"), "band": Color("cf9c50"), "rock": Color("e6bd6a"), "underside": Color("b37d48"), "lines": "", "shell": true, "dents": "side_hole",
		"patches": [Color("f7dfa0"), Color("eac877")], "craters": 5, "crater_rim": Color("e3bb68"), "crater_dish": Color("d3a251")},
	"moon_dust": {"top": Color("e2cfe0"), "trim": Color("f2e6ee"), "skirt": Color("b79ac4"), "band": Color("a88bb8"), "rock": Color("a893c2"), "underside": Color("6f5e96"), "lines": "", "shell": true, "dents": "side_crater",
		"patches": [Color("eddfe9"), Color("d5bdd8")], "craters": 4, "crater_rim": Color("f3e8ef"), "crater_dish": Color("c4a8cc")},
	# A plank pier on round logs, no rock below.
	"moon_dock": {"top": Color("cfa274"), "trim": Color("8a6148"), "skirt": Color("7d5743"), "band": Color("6a4a3c"), "rock": Color("8d7f9c"), "lines": "x", "line": Color("936c4e"), "spacing": 0.3, "alt": Color("bd9066"), "joints": 1.4, "rockless": true, "logs": Color("8a6148")},
	# A mattress as big as a floor, and a plain table top: furniture for a floor, no rock below.
	"mattress": {"top": Color("d3bfa4"), "trim": Color("6fb1ab"), "skirt": Color("e6d2b2"), "band": Color("6fb1ab"), "rock": Color("8d7f9c"), "lines": "xz", "line": Color("ae967c"), "spacing": 0.8, "rockless": true},
	"tabletop": {"top": Color("93684f"), "trim": Color("74493a"), "skirt": Color("6b4335"), "band": Color("57362b"), "rock": Color("8d7f9c"), "lines": "x", "line": Color("7a523f"), "spacing": 0.72, "rockless": true},
	# Polished airport tiles with a painted safety line round the edge.
	"hall_tile": {"top": Color("a59cb8"), "trim": Color("d9a840"), "skirt": Color("857b9c"), "band": Color("70668a"), "rock": Color("8d86a3"), "lines": "xz", "line": Color("978dac"), "spacing": 0.9},
	# A folded bath towel, woven stripes across it, for a floor that is a pile of them: the pile is a prop.
	"towel": {"top": Color("f8efe2"), "trim": Color("f3a39a"), "skirt": Color("ee8f86"), "band": Color("e07f78"), "rock": Color("e07f78"), "lines": "x", "line": Color("efdccb"), "spacing": 0.58, "alt": Color("f6c4bb"), "rockless": true},
	# Thick greenhouse glass in a brass frame: the sky shows through it.
	"star_glass": {"top": Color(0.74, 0.92, 0.95, 0.34), "trim": Color("e0b45e"), "skirt": Color("c9964a"), "band": Color("a8783c"), "rock": Color("8d7f9c"), "lines": "xz", "line": Color("e9c67c"), "spacing": 1.2, "rockless": true, "glass": true},
	# The open page of a big book, on the pile it lies on (kit/book_pile.gd): "cover" is its cover, "ink" its printing.
	"book_page": {"top": Color("eadcbc"), "trim": Color("fffaf0"), "skirt": Color("e4d3ad"), "band": Color("d8c498"), "rock": Color("d8c498"), "lines": "", "cover": Color("c9503f"), "ink": Color("b7a478")},
	"book_page_teal": {"top": Color("e4dfc8"), "trim": Color("fffaf0"), "skirt": Color("e4d3ad"), "band": Color("d8c498"), "rock": Color("d8c498"), "lines": "", "cover": Color("2f7f86"), "ink": Color("a3ab92")},
	"book_page_gold": {"top": Color("eed9a8"), "trim": Color("fffaf0"), "skirt": Color("e4d3ad"), "band": Color("d8c498"), "rock": Color("d8c498"), "lines": "", "cover": Color("e2a63c"), "ink": Color("c09f62")},
}

static func has_style(name: String) -> bool:
	return STYLES.has(name)

## What each style's ground sounds like underfoot (SoundCues.STEP_SURFACES): wood, stone, grass or sand.
const STEP_OF := {"grass": "grass", "reed_bank": "grass", "deck": "wood", "timber": "wood", "boardwalk": "wood", "sand": "sand", "beach": "sand",
	"tile": "stone", "sandstone": "stone", "harbour": "stone", "terracotta": "stone", "honey_cobble": "stone", "mossy_flags": "stone", "river_stone": "stone",
	"moon_moss": "grass", "cheese_rock": "stone", "moon_dust": "sand", "moon_dock": "wood", "mattress": "grass", "tabletop": "wood", "hall_tile": "stone", "towel": "sand", "star_glass": "stone",
	"book_page": "wood", "book_page_teal": "wood", "book_page_gold": "wood"}

## The step surface of the ground `at` (world space) stands on, "" on none (a crossing, water).
static func step_at(grounds: Array, at: Vector3) -> String:
	var ground := ground_at(grounds, at)
	return "" if ground == null else str(ground.get_meta(ContactShadows.GROUND_STEP_META, ""))

## The registered ground (ContactShadows.GROUND_GROUP) whose top is at the height of `at` (world space) and whose drawn
## pieces hold it, `inside` metres from their sides at least; null for none.
static func ground_at(grounds: Array, at: Vector3, inside: float = 0.0) -> Node3D:
	for ground: Node3D in grounds:
		if not is_instance_valid(ground) or not ground.is_inside_tree(): continue
		if absf(at.y - ground.global_position.y) > 0.06: continue
		var local := ground.to_local(at)
		if ContactShadows.holds(ground, Vector2(local.x, local.z), -inside): return ground
	return null

## The style's soil for a floating shell (band, soil, underside and root
## colours); {} for a style with none.
static func soil(name: String) -> Dictionary:
	var style: Dictionary = STYLES.get(name, {})
	return style if style.has("soil") else {}

## Builds the island's floor in the named style under parent (whose origin is
## the island's height), as `shape`: the rectangles (cm) it is drawn as
## (WalkReach.pieces), its own rectangle when left empty. Node names match the
## plain shore: <id>Floor (the first piece's top) and <id>LowerRock. `notches`
## are landings (WalkReach.landings rects, cm) a deck's end sits in: each is cut
## out of the top down to a sill under the deck, and no trim runs across it, so
## the end plank meets the floor's top with no lip. `near` are the crossings and
## other floors (rects, cm) a style's soft lip keeps clear of (kit/moon_shell.gd).
static func build(island: Dictionary, style_name: String, parent: Node3D, with_rock: bool = true, shape: Array = [], notches: Array = [], near: Array = []) -> void:
	var style: Dictionary = STYLES[style_name]
	if shape.is_empty(): shape = [island.rect_cm]
	var whole: Array = shape[0].duplicate()
	for piece: Array in shape:
		whole = [mini(whole[0], piece[0]), mini(whole[1], piece[1]), maxi(whole[2], piece[2]), maxi(whole[3], piece[3])]
	# Seams and planks line up across the pieces from the walkable
	# rectangle's corner, where the pieces laid on the floor are placed from.
	var origin := Vector2(float(island.rect_cm[0]), float(island.rect_cm[1])) / 100.0
	# One ground over the whole drawn shape, its shade only over the pieces.
	ContactShadows.ground_cm(parent, shape, 0.0, bool(style.get("worn", false))).set_meta(ContactShadows.GROUND_STEP_META, STEP_OF.get(style_name, ""))
	for index in range(shape.size()):
		var r: Array = shape[index]
		# Each side: on the whole shape's bounds (1), met by another piece (0),
		# or cut round a neighbour (-1).
		var outer := outer_sides(r, shape)
		var sides: Array = range(4).map(func(side: int) -> int: return (1 if r[side] == whole[side] else -1) if outer[side] else 0)
		# The top runs a centimetre into the next piece's (one look, so no
		# seam), so its side there never lies on what stands by the join.
		var low := Vector2(float(r[0]) / 100.0 - (0.01 if sides[0] == 0 else 0.0), float(r[1]) / 100.0 - (0.01 if sides[1] == 0 else 0.0))
		var high := Vector2(float(r[2]) / 100.0 + (0.01 if sides[2] == 0 else 0.0), float(r[3]) / 100.0 + (0.01 if sides[3] == 0 else 0.0))
		var floor: MeshInstance3D = null
		for solid: Array in _cut_around([low.x, low.y, high.x, high.y], notches):
			var top := Primitives.mesh_node(Primitives.cached_box(Vector3(solid[2] - solid[0], 0.20, solid[3] - solid[1])), _top_look(style), Vector3((solid[0] + solid[2]) * 0.5, -0.10, (solid[1] + solid[3]) * 0.5), parent)
			if floor == null: floor = top
		for notch: Array in notches:
			var piece_box := [low.x, low.y, high.x, high.y]
			var sill := _overlap(piece_box, notch)
			if sill.is_empty(): continue
			# A centimetre short of the floor's own edge, so its end face never lies in the plane of
			# the deck board's end laid over it.
			for side in range(4):
				if absf(float(sill[side]) - float(piece_box[side])) < 0.0005: sill[side] = float(sill[side]) + (0.01 if side < 2 else -0.01)
			if sill[2] - sill[0] < 0.01 or sill[3] - sill[1] < 0.01: continue
			Primitives.mesh_node(Primitives.cached_box(Vector3(sill[2] - sill[0], 0.20, sill[3] - sill[1])), Primitives.shared_material(style.band), Vector3((sill[0] + sill[2]) * 0.5, SILL_TOP - 0.10, (sill[1] + sill[3]) * 0.5), parent)
		if index == 0 and floor != null: floor.name = str(island.id) + "Floor"
		# A soft lip just outside the shape, a little below the walking surface,
		# grown only past the piece's sides on the bounds. Where another piece
		# meets a side, the two would overlap in one plane; a cut side stays
		# clear of what stands there and of the wall a world stands a
		# centimetre in under it.
		# The skirt grows 5 cm; the band 1, short of a neighbour's cut round
		# this floor (WalkReach NOTCH_CLEAR_CM) and of the water marks round a
		# wall under it (1.5).
		_grown(r, sides, 0.05, 0.12, -0.085, style.skirt, parent)
		_grown(r, sides, 0.01, 0.12, -0.24, style.band, parent)
		var lines := str(style.lines)
		if lines.contains("x"): _seams(style, r, origin, true, parent, notches)
		if lines == "x" and style.has("alt"): _planks(style, r, origin, parent, notches)
		if lines.contains("z"): _seams(style, r, origin, false, parent, notches)
	# Trims start at the walking surface, so their outer faces never share the
	# floor's sides (coplanar faces flicker as the camera moves), and stand a
	# centimetre in from the edge, clear of a deck, tread or lock wall there. They
	# run along the shape's outer edges only, each a centimetre short of its
	# ends, so an end never lies on the face of what stands at a corner (a
	# hatch's rim, a post, a frame).
	for edge: Array in joined(WalkReach.outline(shape)) if not style.has("shell") and not style.has("cover") else []:
		for span: Array in _trim_spans(edge, notches):
			var length := (float(span[1]) - float(span[0])) / 100.0 - 0.02
			var middle := (float(span[0]) + float(span[1])) / 200.0
			var line := float(edge[1]) / 100.0 - float(edge[2]) * 0.03
			var along_x: bool = edge[3]
			if length <= 0.0: continue
			Primitives.mesh_node(Primitives.cached_box(Vector3(length, TRIM_TOP, 0.04) if along_x else Vector3(0.04, TRIM_TOP, length)), Primitives.shared_material(style.trim), Vector3(middle, TRIM_TOP * 0.5, line) if along_x else Vector3(line, TRIM_TOP * 0.5, middle), parent)
	MoonShell.paint(shape, style, parent)
	if style.has("shell"):
		MoonShell.build(shape, style, near, parent)
		return
	if style.has("cover"):
		BookPile.print_page(shape, style, parent)
		BookPile.build(shape, style, float(island.get("height_cm", 0)) / 100.0, parent)
		return
	if style.has("logs"): _logs(whole, style, parent)
	# The skirts of a rockless floor run under the whole drawn shape; the rock
	# stays under the walkable rectangle.
	if not with_rock or style.get("rockless", false):
		var span := Vector2(float(whole[2] - whole[0]), float(whole[3] - whole[1])) / 100.0
		var middle := Vector3(float(whole[0] + whole[2]) / 200.0, 0, float(whole[1] + whole[3]) / 200.0)
		# Half a centimetre off the whole centimetres the pieces and their lips end on.
		for z_side in [-1, 1]:
			Primitives.mesh_node(Primitives.cached_box(Vector3(span.x - 0.1, 0.16, 0.12)), Primitives.shared_material(style.skirt), middle + Vector3(0, -0.36, z_side * (span.y / 2.0 - 0.295)), parent)
		return
	# A floor round an opening names the rectangles its rock stands under ("rocks_cm").
	for a: Array in island.get("rocks_cm", [island.rect_cm]):
		var width := float(a[2] - a[0]) / 100.0
		var depth := float(a[3] - a[1]) / 100.0
		var center := Vector3(float(a[0] + a[2]) / 200.0, 0, float(a[1] + a[3]) / 200.0)
		var rock := lower_rock(center, width, depth, style.rock)
		if not parent.has_node(str(island.id) + "LowerRock"): rock.name = str(island.id) + "LowerRock"
		parent.add_child(rock)

## The floor's top: its own colour, or thick glass drawn before everything else see-through that lies on it.
static func _top_look(style: Dictionary) -> StandardMaterial3D:
	if not style.has("glass"): return Primitives.shared_material(style.top)
	if _glass == null:
		_glass = Primitives.fresh_material(style.top, 0.2)
		_glass.render_priority = -20
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/surfaces.gd"), "release_cached"))
	return _glass

static var _glass: StandardMaterial3D

static func release_cached() -> void:
	_glass = null

## Round logs under a pier: two along it and one across every couple of metres, their sawn ends out past the edge.
static func _logs(whole: Array, style: Dictionary, parent: Node3D) -> void:
	var low := Vector2(whole[0], whole[1]) / 100.0
	var high := Vector2(whole[2], whole[3]) / 100.0
	var middle := (low + high) * 0.5
	var bark := Primitives.shared_material(style.logs)
	var cut := Primitives.shared_material((style.top as Color).lightened(0.12))
	for z: float in [low.y + 0.28, high.y - 0.28]:
		var beam := Primitives.mesh_node(Primitives.shared_mesh("cylinder", 0.10, high.x - low.x + 0.16, 0.10), bark, Vector3(middle.x, -0.40, z), parent)
		beam.rotation.z = PI / 2.0
	var count := maxi(2, roundi((high.x - low.x) / 1.8))
	for index in range(count):
		var x := lerpf(low.x + 0.35, high.x - 0.35, float(index) / (count - 1))
		var log := Primitives.mesh_node(Primitives.shared_mesh("cylinder", 0.115, high.y - low.y + 0.22, 0.115), bark, Vector3(x, -0.56, middle.y), parent)
		log.rotation.x = PI / 2.0
		var end := Primitives.mesh_node(Primitives.shared_mesh("cylinder", 0.092, 0.02, 0.092), cut, Vector3(x, -0.56, high.y + 0.112), parent)
		end.rotation.x = PI / 2.0

## The top of a landing's sill under the deck's end (m, under the floor's top):
## a deck plank (0.035 thick, laid at -0.02) rests on it, its top flush with the floor.
const SILL_TOP := -0.045

## `rect` ([x0, z0, x1, z1], m) less each notch (cm rects), as rectangles.
static func _cut_around(rect: Array, notches: Array) -> Array:
	var found: Array = [rect]
	for notch: Array in notches:
		var next: Array = []
		for solid: Array in found:
			var over := _overlap(solid, notch)
			if over.is_empty():
				next.append(solid)
				continue
			if over[1] > solid[1]: next.append([solid[0], solid[1], solid[2], over[1]])
			if over[3] < solid[3]: next.append([solid[0], over[3], solid[2], solid[3]])
			if over[0] > solid[0]: next.append([solid[0], over[1], over[0], over[3]])
			if over[2] < solid[2]: next.append([over[2], over[1], solid[2], over[3]])
		# No sliver a few millimetres thick is kept: it would only z-fight with its neighbour.
		found = next.filter(func(part: Array) -> bool: return float(part[2]) - float(part[0]) > 0.005 and float(part[3]) - float(part[1]) > 0.005)
	return found

## Where `rect` (m) and a notch (cm) overlap (m), empty when they do not.
static func _overlap(rect: Array, notch: Array) -> Array:
	var over := [maxf(float(rect[0]), float(notch[0]) / 100.0), maxf(float(rect[1]), float(notch[1]) / 100.0), minf(float(rect[2]), float(notch[2]) / 100.0), minf(float(rect[3]), float(notch[3]) / 100.0)]
	return [] if over[2] - over[0] < 0.001 or over[3] - over[1] < 0.001 else over

## The stretches (m) of a line laid on the floor, `from`..`to` along one axis at
## `fixed` on the other (`half` wide), that no landing's notch crosses: the
## floor's layers (seams, planks) stop where the top is cut. `along_z` says the
## run is along z (fixed is x).
static func _free_runs(from: float, to: float, fixed: float, half: float, along_z: bool, notches: Array) -> Array:
	var runs: Array = [[from, to]]
	var across := 0 if along_z else 1
	for notch: Array in notches:
		if fixed + half <= float(notch[across]) / 100.0 or fixed - half >= float(notch[across + 2]) / 100.0: continue
		var cut_from := float(notch[1 - across]) / 100.0
		var cut_to := float(notch[3 - across]) / 100.0
		var next: Array = []
		for run: Array in runs:
			if cut_to <= float(run[0]) or cut_from >= float(run[1]):
				next.append(run)
				continue
			if cut_from > float(run[0]) + 0.02: next.append([run[0], cut_from])
			if cut_to < float(run[1]) - 0.02: next.append([cut_to, run[1]])
		runs = next
	return runs

## The stretches (cm along its run) of a trim edge no landing crosses: a
## notch at the edge's line breaks the trim, so the deck's end meets the top.
static func _trim_spans(edge: Array, notches: Array) -> Array:
	var spans: Array = [edge[0]]
	var across := 1 if bool(edge[3]) else 0
	for notch: Array in notches:
		if float(notch[across]) > float(edge[1]) + 1.0 or float(notch[across + 2]) < float(edge[1]) - 1.0: continue
		var from := float(notch[1 - across])
		var to := float(notch[3 - across])
		var next: Array = []
		for span: Array in spans:
			if to <= float(span[0]) or from >= float(span[1]):
				next.append(span)
				continue
			if from > float(span[0]): next.append([span[0], from])
			if to < float(span[1]): next.append([to, span[1]])
		spans = next
	return spans

## `edges` (WalkReach outline) with the stretches of one line that meet end
## to end joined into one.
static func joined(edges: Array) -> Array:
	var sorted := edges.duplicate(true)
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return [int(a[3]), float(a[1]), float(a[2]), float(a[0][0])] < [int(b[3]), float(b[1]), float(b[2]), float(b[0][0])])
	var found: Array = []
	for edge: Array in sorted:
		var last: Array = found[-1] if not found.is_empty() else []
		if not last.is_empty() and last[1] == edge[1] and last[2] == edge[2] and last[3] == edge[3] and float(last[0][1]) == float(edge[0][0]): last[0] = [last[0][0], edge[0][1]]
		else: found.append(edge)
	return found

## Which sides of `piece` (west, north, east, south) no other piece of
## `shape` meets.
static func outer_sides(piece: Array, shape: Array) -> Array:
	var outer := [true, true, true, true]
	for other: Array in shape:
		if other == piece: continue
		for side in range(4):
			var along := 1 - side % 2
			if other[(side + 2) % 4] == piece[side] and other[along] < piece[along + 2] and other[along + 2] > piece[along]: outer[side] = false
	return outer

## A box `tall` high centred `y` under `piece` (cm), grown `grow` (m) past
## each side `sides` marks 1, a centimetre short of each it marks 0 and two
## short of each it marks -1, so no face of it lies on the piece's own sides,
## on the next piece's lip or on a wall under a cut.
static func _grown(piece: Array, sides: Array, grow: float, tall: float, y: float, color: Color, parent: Node3D) -> void:
	var by: Array = sides.map(func(side: int) -> float: return grow if side == 1 else -0.01 if side == 0 else -0.02)
	var low := Vector2(float(piece[0]) / 100.0 - by[0], float(piece[1]) / 100.0 - by[1])
	var high := Vector2(float(piece[2]) / 100.0 + by[2], float(piece[3]) / 100.0 + by[3])
	# A sliver of a piece has no lip under it.
	if high.x - low.x < 0.01 or high.y - low.y < 0.01: return
	Primitives.mesh_node(Primitives.cached_box(Vector3(high.x - low.x, tall, high.y - low.y)), Primitives.shared_material(color), Vector3((low.x + high.x) * 0.5, y, (low.y + high.y) * 0.5), parent)

## The seam lines of an "x" (along_x: lines across x, every "spacing" along
## it) or "z" style over the piece `r` (cm), counted from `origin` (m), each
## short of the piece's edges.
static func _seams(style: Dictionary, r: Array, origin: Vector2, along_x: bool, parent: Node3D, notches: Array = []) -> void:
	var spacing := float(style.spacing)
	var low := Vector2(float(r[0]), float(r[1])) / 100.0
	var high := Vector2(float(r[2]), float(r[3])) / 100.0
	var axis := 0 if along_x else 1
	var at := origin[axis] + spacing * ceilf((low[axis] + 0.05 - origin[axis]) / spacing)
	if is_equal_approx(at, low[axis]): at += spacing
	while at < high[axis] - 0.05:
		# The line runs the piece's width, broken where a landing's notch is cut across it.
		for run: Array in _free_runs(low[1 - axis] + 0.03, high[1 - axis] - 0.03, at, 0.006, along_x, notches):
			var size := Vector3(0.012, 0.006, run[1] - run[0]) if along_x else Vector3(run[1] - run[0], 0.006, 0.012)
			var center := Vector3(at, 0.003, (run[0] + run[1]) * 0.5) if along_x else Vector3((run[0] + run[1]) * 0.5, 0.003, at)
			Primitives.mesh_node(Primitives.cached_box(size), Primitives.shared_material(style.line), center, parent)
		at += spacing

## The trims' top over the floor (m), and the lowest a step laid over a
## floor's edge stands: clear of the trims by more than the depth buffer
## tells apart (test_dressing_lint min_gap).
const TRIM_TOP := 0.014
const DECAL_TOP := TRIM_TOP + 0.006

## Planks between the seams of an "x" style: every other one a shade darker
## (its top PLANK_TOP over the floor, clear of the seams' and the trims'
## tops), and a butt joint across each light plank every "joints" metres,
## staggered plank to plank, level with the seams. Each stops short of the
## seams and trims, so no face meets theirs. A joint over a dark plank would
## rise to the height of the pieces laid on the floor (an ownership mark).
const PLANK_TOP := 0.010
const JOINT_TOP := 0.006
## The highest a floor's own layers (seams, planks, joints, trims) rise over
## its walking surface: anything laid flat on a floor (kit/pair_tags.gd) lies
## over this, or the planks and trims cover it.
const RELIEF_TOP := TRIM_TOP

static func _planks(style: Dictionary, r: Array, origin: Vector2, parent: Node3D, notches: Array = []) -> void:
	var spacing := float(style.spacing)
	var joints := float(style.get("joints", 0.0))
	var low := Vector2(float(r[0]), float(r[1])) / 100.0
	var high := Vector2(float(r[2]), float(r[3])) / 100.0
	var depth := high.y - low.y
	var middle_z := (low.y + high.y) * 0.5
	# Counted from the whole floor's corner, so the light and dark planks carry
	# on from piece to piece.
	var index := int(ceilf((low.x + 0.05 - origin.x) / spacing))
	var x := origin.x + spacing * float(index)
	if is_equal_approx(x, low.x):
		x += spacing
		index += 1
	index -= 1
	while x + spacing < high.x - 0.05:
		var middle := x + spacing * 0.5
		var dark := posmod(index, 2) == 1
		if dark:
			for run: Array in _free_runs(low.y + 0.05, high.y - 0.05, middle, (spacing - 0.03) * 0.5, true, notches):
				Primitives.mesh_node(Primitives.cached_box(Vector3(spacing - 0.03, PLANK_TOP, run[1] - run[0])), Primitives.shared_material(style.alt), Vector3(middle, PLANK_TOP * 0.5, (run[0] + run[1]) * 0.5), parent)
		if joints > 0.0 and not dark:
			var top := JOINT_TOP
			var z := low.y + joints * (0.35 + 0.5 * float(posmod(index, 3)) / 2.0)
			while z < high.y - 0.15:
				if _free_runs(z - 0.006, z + 0.006, middle, (spacing - 0.04) * 0.5, true, notches).size() == 1:
					Primitives.mesh_node(Primitives.cached_box(Vector3(spacing - 0.04, top, 0.012)), Primitives.shared_material(style.line), Vector3(middle, top * 0.5, z), parent)
				z += joints
		x += spacing
		index += 1

## The tapered floating rock under an island, shaded per face.
static func lower_rock(center: Vector3, width: float, depth: float, color: Color) -> MeshInstance3D:
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for corner: Vector2 in corners:
		top.append(center + Vector3(corner.x * width * 0.49, -0.30, corner.y * depth * 0.49))
		bottom.append(center + Vector3(corner.x * width * 0.22, -1.45, corner.y * depth * 0.24))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for index in range(4):
		var next := (index + 1) % 4
		_triangle(surface, top[index], bottom[index], bottom[next], color.darkened(0.12 + 0.035 * index))
		_triangle(surface, top[index], bottom[next], top[next], color.darkened(0.12 + 0.035 * index))
		_triangle(surface, bottom[index], center + Vector3(0, -1.62, 0), bottom[next], color.darkened(0.3))
	surface.generate_normals()
	var mat := Primitives.fresh_material(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = mat
	return node

static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
