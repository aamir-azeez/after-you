extends RefCounted
## World kit: a crossing's deck in one of the new pieces' styles
## (content/dressing/prop_styles.gd "deck"; content/dressing/piece_styles.gd
## picks which, by the crossing's id). "plank" is the world's own deck
## (light_world._lay_deck); these are laid into the same deck node, which
## the world shows while the crossing is open and hides while it is shut, so
## the open deck is the visible cause either way:
##
##   "rope": a rope bridge (rules 20's crank_bridge block). Thin slats that sag
##       a little in the middle on two foot ropes, a rope handrail each side on
##       posts at both ends. Let out (shut), it hangs slack between the posts
##       (rope_ends()), as every held crossing's deck does
##       (kit/pieces/taut_bridge.gd), and is pulled taut as it opens.
##   "plank_walk": a rope walk with pale planks (a cliff-top walk): pale boards that sag a little in
##       the middle, hand and foot ropes each side and the same end posts as "rope" (rope_ends()),
##       hanging slack while shut and pulled taut as it opens like every held deck.
##   "ladder": a plank crossing that needs both hands (a leap). The shared
##       ladder piece (kit/pieces/ladder.gd) laid flat across the gap, its top
##       at the walk, so it reads like every other both-hands crossing. It is
##       picked for a "hands" plank bridge by a chapter pin (piece_styles
##       {crossing id: "ladder"}), so a level writes one line.
##   "falls_path": the path behind a waterfall (falls_path). Wet flagstones
##       with a mossy lip, laid while the water gate holds the falls back;
##       while the falls run, their water pours over it off a rock lip
##       (kit/pieces/falls_curtain.gd), so the closed path shows why.
##   a space set's "fold" (content/space/sets.gd): a table folded up on a higher floor's side, let down as the crossing
##       opens. The whole of it is kit/pieces/fold_table.gd, so nothing is laid here.
##   "stones": sinking stones (sinking_stones). Flat stones, each its own
##       shape (kit/hop_row.gd), laid across the gap a small hop apart with water between them. Under
##       water (shut) they are gone.
## Every part stays inside the crossing's rectangle and at or under its walk,
## except the handrails, which stand on its long edges.
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const HopRow = preload("res://presentation/kit/hop_row.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Models = preload("res://presentation/kit/models.gd")
const LightPosts = preload("res://presentation/kit/pieces/light_posts.gd")
const Way = preload("res://services/ending_way.gd")
const Ladder = preload("res://presentation/kit/pieces/ladder.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const RopeRig = preload("res://presentation/kit/pieces/rope_rig.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const STYLES := ["rope", "plank_walk", "stones", "falls_path", "ladder"]
## The styles that hang between two end posts (rope_ends()).
const ROPED := ["rope", "plank_walk"]
## The "plank_walk" boards: pale, about a quarter metre along the walk, as wide as the crossing (a pip stands on them to the edge).
const WALK_BOARD := Color("bdc9c1")
const BOARD_LENGTH := 0.25
const ROPE := Parts.ROPE_TAN
const SLAT := Color("a98a64")
const RAIL_HEIGHT := 0.5
## The rope bridge's Blender parts (claude tools blender models/rope_bridge_deck.py): planks, rope, strands, posts.
const MODEL := "res://assets/models/rope_bridge_deck.glb"
## Their slot colours, the "rope" deck look: a theme restyles the bridge through these.
const ROPE_LOOK := {"wood": SLAT, "wood_dark": Color("5f4a38"), "rope": ROPE, "rope_dark": Color("8a7350")}
## The gap between two planks (m), about how far apart (m) an upright ties the hand rope to the foot rope,
## and the foot rope's height (m) over the walk.
const PLANK_GAP := 0.03
const STRAND_SPACE := 0.7
const FOOT_Y := -0.022
## How far (m) the end posts stand back from the open span, on the bank, so a pipe round the bank's edge or up its wall
## never runs into one; the ropes reach them there.
const POST_OUT := 0.1
## Where a rope runs, as a share of the planks' width out from the middle: the foot rope runs along the planks' ends and the posts stand there.
const ROPE_SHARE := 0.52
## The slats span this share of the crossing's width.
const SLAT_SHARE := 0.86
const FLAG := Color("8a8f8a")
const MOSS := Color("6f8f5a")
## How far a stone reaches down from its top (m) when its world gives no
## other (a water world builds each to its bed, water_world.gd stone_drop).
const STONE_DROP := 0.53

## Lays `style` into `deck` (a crossing `width` by `depth` m, along x when
## `across_x`), over its open span `low`..`high` (deck-local m along it); a
## "stones" stone reaches `drop` down from its top, `rect_cm` the crossing's rect as the simulation has it
## (its stones stand where core/physical/hop_path.gd puts them, `deck` at the crossing's place), drawn
## in the `hop` look, the row's kind in the level's data (stones or logs, kit/hop_row.gd LOOKS).
## A roped deck's end posts stand `post_out` m (x past `low`, y past `high`) outside the open span; negative sets them in, on the deck.
## `feet`: rope_ends().
static func lay(style: String, deck: Node3D, width: float, depth: float, across_x: bool, low: float, high: float, drop: float = STONE_DROP, bank: float = 0.0, rect_cm: Array = [], hop := HopRow.DEFAULT_LOOK, post_out := Vector2(POST_OUT, POST_OUT), feet: Dictionary = {}) -> void:
	var length := high - low
	# The crossing's own number (its planks and stones are each a little different, the same every time).
	var seed := HopPath.seed_of(rect_cm) if not rect_cm.is_empty() else 0
	var middle := (low + high) * 0.5
	var span := depth if across_x else width
	match style:
		"rope":
			# The slats lie over the open gap only: a bank's drawn top (`bank` m past the ends, a
			# floor's top the slats would cross within a millimetre of) is left bare; the ropes and
			# posts still reach the ends. Planks, ropes and strands are Blender parts
			# (models/rope_bridge_deck.py): each plank a little different and tied at both ends to the
			# foot rope, the hand rope above joined to the foot rope by a strand every few planks.
			var run := maxf(length - 2.0 * bank, 0.12)
			var count := maxi(6, roundi(run / 0.12))
			var pitch := run / float(count)
			var reach := rail_side(span)
			for index in range(count):
				var along := middle + (-0.5 + (float(index) + 0.5) / float(count)) * run
				var luck := _luck(seed, index)
				var thick := 1.0 + 0.2 * luck.y
				var colors := ROPE_LOOK.duplicate()
				colors["wood"] = SLAT.darkened(0.04 * float(index % 2) + 0.05 * luck.z)
				var plank := Models.moving(MODEL, "bridge_plank_" + "abc"[int(luck.z * 2.99)], colors, deck, false)
				var scale := Vector3((pitch - PLANK_GAP) * (1.0 - 0.1 * luck.x) / 0.1, thick, span * SLAT_SHARE)
				var turn := Basis(Vector3.UP, (luck.x - 0.5) * 0.02 + (0.0 if across_x else PI * 0.5))
				plank.transform = Transform3D(turn * Basis.from_scale(scale), _on(across_x, along, -0.014 - 0.006 * luck.y - 0.0175 * thick, 0.0))
			_lay_ropes(deck, across_x, low, high, run, middle, reach, post_out, feet)
		"plank_walk":
			# Pale boards over the open gap (a bank's top is left bare, as "rope" does), one lit strip along each edge;
			# the taut bridge drops each onto the sag and bends the strips (kit/pieces/taut_bridge.gd).
			var run := maxf(length - 2.0 * bank, 0.12)
			var count := maxi(2, roundi(run / BOARD_LENGTH))
			var pitch := run / float(count)
			var wide := span - 0.02
			for index in range(count):
				var along := middle + (-0.5 + (float(index) + 0.5) / float(count)) * run
				Parts.box(Vector3(pitch - 0.012, 0.10, wide) if across_x else Vector3(wide, 0.10, pitch - 0.012), WALK_BOARD.darkened(0.05 * float(index % 2)), _on(across_x, along, -0.05, 0.0), deck)
			for side: int in [-1, 1]:
				Parts.box(Vector3(run, 0.025, 0.035) if across_x else Vector3(0.035, 0.025, run), Parts.LIGHT, _on(across_x, middle, 0.015, float(side) * (wide * 0.5 - 0.0175)), deck)
			_lay_ropes(deck, across_x, low, high, run, middle, rail_side(span), post_out, feet)
		"ladder":
			# The ladder lies in the deck's own frame (its centre at the deck's middle, along x
			# when `across_x`), its rails just under the walk, as long as the open gap and as wide as the crossing.
			var rect := Rect2(Vector2(low, -span * 0.5), Vector2(length, span)) if across_x else Rect2(Vector2(-span * 0.5, low), Vector2(span, length))
			Ladder.build(rect, -Ladder.LAID_DROP, -Ladder.LAID_DROP, across_x, true, deck, 0.0, true)
		"falls_path":
			var count := maxi(2, roundi(length / 0.4))
			for index in range(count):
				var along := low + (float(index) + 0.5) * length / float(count)
				# A centimetre short of each side: the path is drawn as wide as
				# the pip reaches (kit/walk_reach.gd).
				var size := Vector3(length / float(count) - 0.03, 0.08, span - 0.02) if across_x else Vector3(span - 0.02, 0.08, length / float(count) - 0.03)
				Parts.box(size, FLAG.darkened(0.08 * float(index % 2)), _on(across_x, along, -0.04, 0.0), deck)
			Parts.box(_along(across_x, length, 0.05, 0.04), MOSS, _on(across_x, middle, -0.015, span * 0.5 - 0.025), deck)
		"stones":
			# A row of hop landings (kit/hop_row.gd): the core's own places, each stone filling the
			# crossing's width, each its own Blender variant and tone, in the row's own look (stones or logs).
			var foam := WaterlineFoam.stones(deck)
			var look := HopRow.look_of(hop)
			var row := HopRow.plan(rect_cm, across_x, deck.position.x if across_x else deck.position.z, span, hop)
			for index in range(row.size()):
				var stone: Dictionary = row[index]
				var along := float(stone.along)
				var holder := Node3D.new()
				holder.name = "HopStone%d" % index
				holder.position = _on(across_x, along, 0.0, 0.0)
				# The model is a metre square, its x along the row.
				holder.rotation.y = 0.0 if across_x else PI * 0.5
				holder.scale = Vector3(float(stone.width), 1.0, float(stone.depth))
				deck.add_child(holder)
				var colors := HopRow.colors(stone, hop)
				if look.get("moving", false): Models.moving(look.model, HopRow.part(stone, hop), colors, holder)
				else: Models.still(look.model, HopRow.part(stone, hop), colors, holder)
				# Under the model's own foot, down to the water's bed.
				if drop > look.foot_depth + 0.02:
					if look.has("foot_radius"):
						# A round column of the model's own radius, in the stone's own stretch (the model's foot ends with that
						# radius), so the log runs straight from its top to the bed with no step at the water.
						var round_foot: float = look.foot_radius
						# Turned a quarter so its corners stand where the model's own do (its x reaches full, its z a hair short).
						var column := Parts.disc(round_foot, drop - look.foot_depth, colors[look.foot], Vector3(0.0, -(look.foot_depth + drop) * 0.5, 0.0), holder, round_foot, 14)
						column.rotation.y = PI * 0.5
					else:
						var foot := minf(float(stone.width), float(stone.depth)) * 0.4
						Parts.disc(foot, drop - look.foot_depth, colors[look.foot], _on(across_x, along, -(look.foot_depth + drop) * 0.5, 0.0), deck, foot * 0.9, 8)
				WaterlineFoam.stone(foam, _on(across_x, along, 0.0, 0.0), float(stone.width), float(stone.depth), across_x, WaterlineFoam.STONE_SHARE, WaterlineFoam.STONE_ROUND, holder)

## The hand and foot ropes of a roped deck (one mesh, rope_rig.gd, which the deck bends and unrolls with its planks,
## taut_bridge.gd) and an upright now and then, over `run` m of planks centred on `middle`, `reach` m out from the middle.
static func _lay_ropes(deck: Node3D, across_x: bool, low: float, high: float, run: float, middle: float, reach: float, post_out := Vector2(POST_OUT, POST_OUT), feet: Dictionary = {}) -> void:
	var strands := PackedFloat32Array()
	var uprights := maxi(roundi(run / STRAND_SPACE), 1)
	for index in range(uprights): strands.append(middle + (-0.5 + (float(index) + 0.5) / float(uprights)) * run)
	var rig := {"across_x": across_x, "low": low - post_out.x, "high": high + post_out.y, "reach": reach, "rail": RAIL_HEIGHT, "foot": FOOT_Y, "strands": strands,
			"colors": {"hand": ROPE_LOOK.rope.darkened(0.2), "foot": ROPE_LOOK.rope.lightened(0.06), "strand": ROPE_LOOK.rope.darkened(0.26)}}
	if not feet.is_empty():
		rig["ties"] = {}
		for side: int in feet: rig.ties[side] = (feet[side] as Transform3D) * Vector3(0, RAIL_HEIGHT, 0)
	var lines := MeshInstance3D.new()
	lines.name = "RopeRig"
	lines.mesh = RopeRig.build(rig, RopeRig.laid(across_x), ArrayMesh.new())
	lines.material_override = Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	lines.set_meta("rope_rig", rig)
	lines.set_meta("rope_rest", lines.mesh)
	deck.add_child(lines)

## A roped crossing's ("rope" or "plank_walk") end posts, standing open or shut, under `parent` at
## the deck's own `place`, in the deck's terms (lay()); its deck hangs slack
## between them while it is shut (kit/pieces/taut_bridge.gd). A pip goes round each, never so far that one in the
## middle is moved: where the two stand closer than a pip is wide, whoever is between them keeps its line.
## `feet` {side (-1 or 1): Transform3D, in the deck's terms}: where the high end's posts stand instead, for an end with no room
## for them on the planks' own line; lay() with the same `feet` ties the hand ropes there.
static func rope_ends(parent: Node3D, place: Vector3, width: float, depth: float, across_x: bool, low: float, high: float, post_out := Vector2(POST_OUT, POST_OUT), feet: Dictionary = {}) -> Node3D:
	var span := depth if across_x else width
	var ends := Node3D.new()
	ends.name = "RopeEnds"
	ends.position = place
	parent.add_child(ends)
	for side: int in [-1, 1]:
		for end: float in [low - post_out.x, high + post_out.y]:
			var post := Models.still(MODEL, "bridge_post", ROPE_LOOK, ends, false)
			var own := func(at: int) -> Transform3D:
				return feet[at] if feet.has(at) and end > low else Transform3D(Basis.IDENTITY, _on(across_x, end, 0.0, float(at) * rail_side(span)))
			post.transform = own.call(side)
			var room := rail_side(span) - Way.PIP - 0.01
			LightPosts.stands(post, clampf(room, 0.0, LightPosts.REACH), post.transform.affine_inverse() * (own.call(-side) as Transform3D).origin if room < 0.0 else Vector3.ZERO)
	ContactShadows.raised(ends)
	return ends

## How far (m) to each side of the middle the hand, middle and foot ropes and the end posts stand, in a
## crossing `span` m across: just outside the plank ends, where each plank is lashed.
static func rail_side(span: float) -> float:
	return span * SLAT_SHARE * ROPE_SHARE

## Three steady numbers from 0 to 1 for plank `index` of the crossing numbered `seed`: its width, its
## thickness and height, its look.
static func _luck(seed: int, index: int) -> Vector3:
	var mixed := (seed * 73856093) ^ (index * 19349663)
	return Vector3(float(posmod(mixed * 2654435761, 1000)) / 1000.0, float(posmod((mixed + 17) * 40503, 1000)) / 1000.0, float(posmod((mixed + 91) * 69069, 1000)) / 1000.0)

static func _on(across_x: bool, along: float, y: float, side: float) -> Vector3:
	return Vector3(along, y, side) if across_x else Vector3(side, y, along)

static func _along(across_x: bool, length: float, thick: float, tall: float = -1.0) -> Vector3:
	var height := thick if tall < 0.0 else tall
	return Vector3(length, height, thick) if across_x else Vector3(thick, height, length)
