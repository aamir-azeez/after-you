extends RefCounted
## World kit: where the seed rests, is planted and lands, one look each for
## every world that has them (First Steps, Relay Isles and the island world).
## Each builds under the node the world names and places.
##   stand(): a spot a pip stands inside to take or place a carried thing
##       (the Lighthouse's lens rest): a low step-on base the spot's size and
##       a slim stem whose small cup holds the thing where it rests. Nothing
##       wider than the stem and cup rises where the pip stands, so standing
##       in the spot looks natural (prop_rules.gd stands_in()).
##   relay(): the relay socket the seed is passed through, a timber stump with
##       a woven nest and three teal leaves fanned under it. The seed rests in
##       the nest 35 cm up (the v2 engine's socket height), on today's low
##       stone base with its teal ring, so the spot still reads as the place
##       to stand. Relay Isles @3 makes it solid (core/solid_footprint.gd); as
##       an item spot its base and leaves stay inside the spot's radius.
##   garden(): the garden planter the seed is planted in, a low stone drum
##       with dark soil and a ring the colour the world gives. Its drum and
##       soil are cylinders right under the root.
##   landing(): the ring of eight cream ticks round a teal ring that marks
##       where a thrown seed lands, the ring the landing spot's radius.
##   pedestal(): First Steps' carved stone pedestal (models/pedestal.py), a foot
##       and waist the spot's size, a lipped cream cap and a gold ring, the seed
##       resting on the cap.
##   item_spot(): a rules 20 item spot (core/physical/carried_items.gd) in the
##       "item_spot" style its piece resolves to (content/dressing/piece_styles.gd):
##       "pedestal", "planter" (garden()), "nest" (relay()), "winch" (winch()),
##       "cradle" (cradle()), "desk" (desk(): a ring round a solid desk), "pad" (a spot on a
##       pad, drawn by the pad: only the dotted outline, a board's top up) or "none". A solid
##       spot (core/solid_footprint.gd) sizes a pedestal's drum to its solid
##       circle; a planter takes the spot's radius. rest_height() is how high an
##       item resting there sits.
##   winch(): a rope winch on two posts whose front post has the square
##       socket a winch handle fits (tools/blender/models/winch.py); a handle
##       resting at the spot (carried_item.gd "winch_handle") sits in it.
##   cradle(): a lens cradle (light pieces, core/physical/light_pieces.gd: a
##       spot where a resting lens lights a lamp): a low slate drum with a
##       ring the colour the world gives and three brass notches round where
##       the lens stands on its edge, CRADLE_TOP up (light_world.gd's).
##   desk(): a ring on the floor round a solid spot (the stamp desk, drawn by
##       the dressing) exactly where the game counts a put down: between the
##       solid circle and its reach, so a pip standing on the ring sets the
##       item down. An item rests on the desk's top, DESK_TOP up.
##   outline(): the dotted shape of the item a spot wants, lying where it goes
##       (an item_spot's last step, for any style); the world hides it while
##       the item rests there and pulses it while the item is missing (pulse()).
## drawn_radius() and landing_radius() are how far from its centre each look
## reaches on the floor, so the level checker keeps the pieces on one floor
## apart as drawn (kit/prop_rules.gd control_bodies).
const Primitives = preload("res://presentation/kit/primitives.gd")
const Solid = preload("res://core/solid_footprint.gd")
const Models = preload("res://presentation/kit/models.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")

const PLANTER_MODEL := "res://assets/models/goal_planter.glb"
const BASE := Color("6b847c")
const SOIL := Color("244b46")
const BARK := Color("6a5240")
const NEST := Color("c9a76f")
const NEST_DARK := Color("a8875a")
const LEAF := Color("6fae9c")
## A stand's base height (clear of a seed landing's ticks' tops, 0.0425), its
## stem's radius and its cup's top radius, depth and rim (metres): the cup
## and its rim stay under the lint's SMALL_STAND across, like a stem a pip
## walks through.
const STEP := 0.05
const STEM := 0.022
const CUP := 0.072
const CUP_DEPTH := 0.05
const CUP_RIM := 0.012
## The planter drum's height: its soil and ring sit just over it, all under
## the lint's STEP_ON, so a pip planting stands in soil, not in a drum.
const PLANTER := 0.09
## The landing ring's radius, how far past it its ticks stand and their
## length (metres).
const LANDING := 0.66
const LANDING_TICKS := 0.17
const TICK := Vector3(0.06, 0.025, 0.13)
## A relay nest's stone base (metres): its teal ring and leaves scale with it.
const NEST_BASE := 0.42
## A ring's tube reaches this far past its radius (Primitives.ring_mesh).
const RING_TUBE := 0.025
## A pedestal's model, the radius its foot is drawn at, its cap's radius, the top a seed
## rests on (First Steps' seed_height_cm 205 on its 160 cm loft, metres) and colours.
const PEDESTAL := "res://assets/models/pedestal.glb"
const PEDESTAL_DRAWN := 0.30
const CAP_RADIUS := 0.37
const PEDESTAL_TOP := 0.45
const PEDESTAL_COLORS := {"foot": Color("93a68f"), "stone": Color("bbccb5"), "cap": Parts.CREAM, "rim": Parts.GOLD}
## Where a seed rests in the nest: 35 cm up, the v2 engine's socket height.
const NEST_REST := 0.35
## The top of a lens cradle's drum (m): a lens resting there stands on it.
const CRADLE_TOP := 0.12
## The cradle's slate drum radius (m).
const CRADLE_DRUM := 0.31
## Where the lens's middle sits over the drum, and the notches round it (m).
const CRADLE_LENS := 0.21
const CRADLE_SLATE := Color("728994")
const CRADLE_BRASS := Color("d5b876")
## The winch model and the height of its socket's middle, where a resting
## handle's stub sits (its origin 2 cm under the stub's middle).
const WINCH := "res://assets/models/winch.glb"
const WINCH_AXLE := 0.40
## The winch drum's part name in the model, which a world turns about its z axis.
const WINCH_DRUM := "winch_drum"
## How far the winch model reaches from its spot on the floor: its far back
## corner, 17 cm to a side and 33 cm back.
const WINCH_REACH := 0.38
const WINCH_COLORS := {"stone": Color("9a8d76"), "wood": Parts.TIMBER, "wood_dark": Color("5f4a38"), "rope": Parts.ROPE_PALE, "metal": Parts.IRON}
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Sets = preload("res://content/space/sets.gd")
## How high an item resting at a spot of each "item_spot" style sits (metres).
const REST := {"pedestal": PEDESTAL_TOP, "planter": PLANTER + 0.02, "nest": NEST_REST, "winch": WINCH_AXLE, "cradle": CRADLE_TOP, "desk": DESK_TOP,
	"keep_cradle": 0.30, "pad": 0.06, "stump": 0.36, "bench": 0.27}
## The Lighthouse keep's lens cradle (models/lighthouse_stands.py): its stand and cradle ring part, and how far it
## reaches from the spot (m). The ring is the node the world lights while a lens rests there ("CradleRing").
const HOLDER_MODEL := "res://assets/models/lighthouse_stands.glb"
const HOLDERS := {"keep_cradle": ["cradle_stand", "cradle_ring", 0.32]}
## The eye on a holder's footing a lamp's cable threads through (its part in HOLDER_MODEL, which opens along +x).
const HOLDER_EYES := {"keep_cradle": "cradle_eye"}
const HOLDER_COLORS := {"wood": Parts.TIMBER, "stone": Color("b3b9b0"), "stone_dark": Color("8f968f"), "brass": Parts.BRASS}
## A stamp desk's top (kit/props.gd _stamp_desk) and the ring's tube a pip
## stands on (m).
const DESK_TOP := 0.69
const STUMP_BARK := Color("7a5f45")
const STUMP_WOOD := Color("d9b98a")
const BENCH_MODEL := "res://assets/models/bench.glb"
## The dotted outline: dash length, gap, thickness and height over its floor (m).
## Many short dashes, as long as their gaps, in one ribbon round the footprint.
const DASH_LENGTH := 0.0125
const DASH_GAP := 0.0125
const DASH_WIDTH := 0.032
const DASH_TOP := 0.006
## The dashes march round the outline this many metres a second (still under Reduce motion).
const OUTLINE_MARCH := 0.04
const DASH_TEXELS := 64
const OUTLINE_GROW := 0.03
## ghost_outline(): the sides of its loop, enough that the dashes read as a circle.
const ROUND_SIDES := 32
## Its colours: deep ink on the light tops (a pedestal's cream cap, a desk's
## boards), cream on the dark ones (a planter's soil, a cradle's slate).
const OUTLINE_INK := Color("1f2a47")
const OUTLINE_CREAM := Color("f4ecd8")
const OUTLINE_LIGHT_STYLES := ["planter", "cradle", "keep_cradle"]
## It draws after the other see-through things (render priority) with the
## depth test on and no depth write: a pip or a prop in front hides it, nothing
## behind it ever does.
const OUTLINE_PRIORITY := 10
## While the item is missing the dashes pulse gently between these opacities,
## this many radians a second (steady under Reduce motion).
const OUTLINE_PULSE := Vector2(0.62, 1.0)
const OUTLINE_PULSE_RATE := 3.2
const OUTLINE_MATERIAL_META := "outline_material"
const OUTLINE_DASH_COUNT_META := "outline_dash_count"
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")

## A stand under `root` (the spot's node, on its floor): a base `radius`
## across in `base_color`, a ring in `ring_color` round it (none when
## transparent), and a stem in `stem_color` up to a cup in `cup_color` whose
## rim is `top` metres up, where the carried thing rests.
static func stand(root: Node3D, radius: float, top: float, base_color: Color, stem_color: Color, cup_color: Color, ring_color: Color = Color.TRANSPARENT) -> void:
	ContactShadows.mark(root)
	_cyl(root, radius, STEP, base_color, Vector3(0, STEP * 0.5, 0))
	if ring_color.a > 0.0: Parts.ring(radius + 0.01, ring_color, Vector3(0, STEP + 0.01, 0), root)
	var stem := top - CUP_DEPTH - STEP
	_cyl(root, STEM, stem, stem_color, Vector3(0, STEP + stem * 0.5, 0))
	_cyl(root, STEM + 0.01, CUP_DEPTH, cup_color, Vector3(0, top - CUP_DEPTH * 0.5, 0), CUP)
	_ring(root, CUP, CUP_RIM, cup_color.lightened(0.15), Vector3(0, top, 0))

## A relay socket's look under `root` (the socket node the world names), its
## stone base `base` across (the leaves under the nest fan as far in step).
static func relay(root: Node3D, base: float = NEST_BASE) -> void:
	ContactShadows.mark(root)
	var fan := base / NEST_BASE
	_cyl(root, base, 0.10, BASE, Vector3(0, 0.05, 0))
	Parts.ring(base + 0.01, Parts.TEAL, Vector3(0, 0.11, 0), root)
	# A short timber stump.
	_cyl(root, 0.17, 0.24, BARK, Vector3(0, 0.22, 0), 0.15)
	_ring(root, 0.155, 0.018, BARK.lightened(0.2), Vector3(0, 0.34, 0))
	# A woven nest: three rings stacked wider to the rim.
	_cyl(root, 0.11, 0.06, NEST_DARK, Vector3(0, 0.37, 0), 0.15)
	_ring(root, 0.14, 0.035, NEST, Vector3(0, 0.38, 0))
	_ring(root, 0.17, 0.035, NEST_DARK, Vector3(0, 0.425, 0))
	_ring(root, 0.19, 0.03, NEST, Vector3(0, 0.465, 0))
	# Three teal leaves fanning out under the nest, from inside the stump's top
	# so only their outer half shows, below the nest's floor (never in its bowl).
	for index in range(3):
		var angle := TAU * index / 3.0 + PI / 2.0
		var out := maxf(0.26 * fan, 0.17)
		var leaf := Primitives.mesh_node(Primitives.shared_mesh("sphere", 0.16), Primitives.shared_material(LEAF), Vector3(cos(angle) * out, 0.33, sin(angle) * out), root)
		leaf.scale = Vector3(0.42 * fan, 0.14, fan)
		leaf.rotation = Vector3(0, -angle + PI / 2.0, 0)
		leaf.rotate_object_local(Vector3.RIGHT, -0.35)

## A garden planter under `root`, `radius` across, its ring in `ring_color`.
## Returns the ring, which the world lights as the goal.
static func garden(root: Node3D, radius: float, ring_color: Color) -> MeshInstance3D:
	ContactShadows.mark(root)
	planter(root, radius, radius - 0.12)
	var ring := Parts.ring(radius + 0.01, ring_color, Vector3(0, PLANTER + 0.03, 0), root)
	ring.name = "GoalRing"
	return ring

## A planter's drum `radius` across and `height` tall, a coping of stones, and
## its ridged soil `soil_radius` across under `root`
## (assets/models/goal_planter.glb), with no ring (a goal's planter rings
## itself, kit/pieces/goal.gd). Returns the soil.
static func planter(root: Node3D, radius: float, soil_radius: float, height: float = PLANTER, stone: Color = BASE, earth: Color = SOIL) -> MeshInstance3D:
	var drum := Models.still(PLANTER_MODEL, "rim", {"stone": stone, "stone_light": stone.lightened(0.25)}, root)
	drum.name = "Planter"
	drum.scale = Vector3(radius, height / PLANTER, radius)
	var soil := _planter_mesh("soil", {"soil": earth}, root)
	soil.name = "Soil"
	soil.position = Vector3(0, height + 0.015, 0)
	soil.scale = Vector3(soil_radius, 1.0, soil_radius)
	return soil

## One of the seedling's leaves, lying along +z about its own origin.
static func sprout_leaf(parent: Node3D, color: Color) -> MeshInstance3D:
	var leaf := _planter_mesh("leaf", {"leaf": color}, parent)
	leaf.name = "Leaf"
	return leaf

## A one-slot part of the planter's model as a single mesh node under `parent`.
static func _planter_mesh(part: String, colors: Dictionary, parent: Node3D) -> MeshInstance3D:
	var holder := Models.still(PLANTER_MODEL, part, colors, parent, false)
	var mesh := holder.get_child(0) as MeshInstance3D
	holder.remove_child(mesh)
	parent.remove_child(holder)
	holder.free()
	parent.add_child(mesh)
	return mesh

## A stone pedestal under `root`, its drum `radius` across.
static func pedestal(root: Node3D, radius: float) -> void:
	ContactShadows.mark(root)
	var wide := radius / PEDESTAL_DRAWN
	Models.still(PEDESTAL, "pedestal_drum", PEDESTAL_COLORS, root).scale = Vector3(wide, 1.0, wide)
	Models.still(PEDESTAL, "pedestal_cap", PEDESTAL_COLORS, root)

## Item spot `spot` (a definition's item spot) in `style` under `root`, the
## node at the spot's place: nothing for "none" or a style it does not know.
static func item_spot(style: String, root: Node3D, spot: Dictionary, item_style: String = "") -> Node3D:
	var solid: Variant = spot.get("solid", {})
	var radius := float(solid.radius_cm if solid is Dictionary and solid.has("radius_cm") else spot.get("radius_cm", 30)) / 100.0
	match style:
		"pedestal": pedestal(root, radius)
		"planter": garden(root, float(spot.get("radius_cm", 48)) / 100.0, Parts.GOLD)
		# Base, ring and leaves inside the spot's own radius.
		"nest": relay(root, nest_base(spot))
		"winch": winch(root)
		"cradle": cradle(root, float(spot.get("radius_cm", 30)) / 100.0, Parts.CREAM)
		"desk": desk(root, spot)
		"keep_cradle": holder(root, style)
		"stump": stump(root, radius)
		"bench": bench(root)
		_ when Sets.fits("item_spot", style):
			ContactShadows.mark(root)
			SpaceSet.build(root, {"kind": style}, 1.0, true)
	return outline(root, item_style, rest_height(style), style) if CarriedItemKit.footprint(item_style) != Vector2.ZERO and style != "none" else null

## A cut tree stump with its rings, `radius` across, on two roots.
static func stump(root: Node3D, radius: float) -> void:
	ContactShadows.mark(root)
	Parts.cylinder(radius * 0.92, float(REST.stump) - 0.03, STUMP_BARK, Vector3(0, float(REST.stump) * 0.5 - 0.015, 0), root)
	Parts.cylinder(radius * 0.86, 0.03, STUMP_WOOD, Vector3(0, float(REST.stump) - 0.015, 0), root)
	for share: float in [0.62, 0.34]: Parts.ring(radius * share, STUMP_BARK, Vector3(0, float(REST.stump) - 0.012, 0), root)
	for turn: float in [0.5, 2.4, 4.4]:
		Parts.box(Vector3(0.16, 0.13, 0.12), STUMP_BARK, Vector3(cos(turn) * radius * 0.86, 0.05, sin(turn) * radius * 0.86), root).rotation = Vector3(0, -turn, 0.35)

## A garden bench (kit/props.gd's), its seat where the item goes.
static func bench(root: Node3D) -> void:
	ContactShadows.mark(root)
	Models.still(BENCH_MODEL, "bench", {"seat": Parts.TIMBER_LIGHT, "frame": Parts.TIMBER}, root).position = Vector3(0, 0, 0)

## The reach of a solid spot (m): its circle, a pip's body and its reach.
static func reach(spot: Dictionary) -> float:
	var solid: Dictionary = Solid.of(spot)
	return float(int(solid.radius_cm) + Solid.BODY_CM + int(solid.get("reach_cm", 0))) / 100.0 if not solid.is_empty() else float(spot.get("radius_cm", 30)) / 100.0

## The ring round a solid desk spot: on the middle of the band a pip's centre
## may stand in to put down (past the solid circle and its body, inside the reach).
static func desk(root: Node3D, spot: Dictionary) -> void:
	ContactShadows.mark(root)
	var solid: Dictionary = Solid.of(spot)
	var inner := float(int(solid.radius_cm) + Solid.BODY_CM) / 100.0 if not solid.is_empty() else 0.0
	Parts.ring((inner + reach(spot)) * 0.5, Parts.CREAM, Vector3(0, 0.012, 0), root)

## The dotted outline of `item_style` lying `lift` metres up under `root`, in
## the colour its spot's `style` shows best on. Returns its node, which the
## world hides while the item rests there and pulses (pulse()) while it is missing.
static func outline(root: Node3D, item_style: String, lift: float, style: String = "") -> Node3D:
	return rect_outline(root, CarriedItemKit.footprint(item_style) + Vector2.ONE * OUTLINE_GROW, lift, style in OUTLINE_LIGHT_STYLES)

## The same dotted outline round a flat rectangle of `size` (m, x by z) centred
## under `root`, `lift` metres up: the one look for "something belongs here".
## `light` draws it cream, for dark or watery ground; else ink. A ramp the water
## spoils shows its deck this way (presentation/tide_world.gd).
static func rect_outline(root: Node3D, size: Vector2, lift: float, light: bool = false) -> Node3D:
	var corners := PackedVector2Array([Vector2(-size.x, -size.y) * 0.5, Vector2(size.x, -size.y) * 0.5, Vector2(size.x, size.y) * 0.5, Vector2(-size.x, size.y) * 0.5])
	return _dotted(root, corners, Vector3(0, lift + 0.008, 0), light)

## The same dotted outline as a ghost of a ball a holder waits for: the round
## silhouette of a ball `radius` metres across its middle, standing upright with
## its centre at `centre` under `root` and always facing the camera.
static func ghost_outline(root: Node3D, radius: float, centre: Vector3) -> Node3D:
	var loop := PackedVector2Array()
	var grown := radius + OUTLINE_GROW * 0.5
	for index in range(ROUND_SIDES): loop.append(Vector2.from_angle(TAU * float(index) / float(ROUND_SIDES)) * grown)
	return _dotted(root, loop, centre, false, true)

## The dashes in one ribbon round the closed `loop` (m), as outline() draws them:
## lying flat (x and z), or `upright` (x and y) turned to the camera.
static func _dotted(root: Node3D, loop: PackedVector2Array, place: Vector3, cream: bool, upright: bool = false) -> Node3D:
	var node := Node3D.new()
	node.name = "Outline"
	node.position = place
	root.add_child(node)
	var material := Primitives.fresh_material(OUTLINE_CREAM if cream else OUTLINE_INK, 1.0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.render_priority = OUTLINE_PRIORITY
	node.set_meta(OUTLINE_MATERIAL_META, material)
	var period := DASH_LENGTH + DASH_GAP
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var travelled := 0.0
	for side in range(loop.size()):
		var from: Vector2 = loop[side]
		var to: Vector2 = loop[(side + 1) % loop.size()]
		var along := (to - from).normalized()
		var across := Vector2(-along.y, along.x) * DASH_WIDTH * 0.5
		var length := from.distance_to(to)
		var first := points.size()
		for end in range(2):
			var at: Vector2 = from if end == 0 else to
			var u := (travelled + (0.0 if end == 0 else length)) / period
			for sign in [-1.0, 1.0]:
				var corner: Vector2 = at + across * sign
				points.append(Vector3(corner.x, corner.y, 0.0) if upright else Vector3(corner.x, DASH_TOP, corner.y))
				normals.append(Vector3.BACK if upright else Vector3.UP)
				uvs.append(Vector2(u, 0.5 + 0.5 * sign))
		indices.append_array(PackedInt32Array([first, first + 2, first + 1, first + 1, first + 2, first + 3]))
		travelled += length
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var image := Image.create(DASH_TEXELS, 1, false, Image.FORMAT_RGBA8)
	var on := roundi(float(DASH_TEXELS) * DASH_LENGTH / period)
	for texel in range(DASH_TEXELS):
		image.set_pixel(texel, 0, Color.WHITE if texel < on else Color(1, 1, 1, 0))
	image.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_repeat = true
	if upright: material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var ribbon := Primitives.mesh_node(mesh, material, Vector3.ZERO, node)
	ribbon.name = "Dashes"
	node.set_meta(OUTLINE_DASH_COUNT_META, int(travelled / period))
	return node

## Pulses `outline` (outline()'s node) at `time` seconds and marches its dashes
## round it by sliding the shared material's UV offset: steady and still when `reduced`.
static func pulse(outline_node: Node3D, time: float, reduced: bool) -> void:
	var material: Variant = outline_node.get_meta(OUTLINE_MATERIAL_META, null)
	if not material is StandardMaterial3D: return
	var wave := 1.0 if reduced else 0.5 + 0.5 * sin(time * OUTLINE_PULSE_RATE)
	var look := material as StandardMaterial3D
	look.albedo_color.a = lerpf(OUTLINE_PULSE.x, OUTLINE_PULSE.y, wave)
	look.uv1_offset.x = 0.0 if reduced else fposmod(-time * OUTLINE_MARCH / (DASH_LENGTH + DASH_GAP), 1.0)

## A winch under `root`, its socket facing the camera over the spot.
static func winch(root: Node3D) -> void:
	ContactShadows.mark(root)
	Models.still(WINCH, "winch_frame", WINCH_COLORS, root)
	# The drum is its own part: its world turns it with the handle fitted (WINCH_DRUM).
	Models.moving(WINCH, WINCH_DRUM, WINCH_COLORS, root)

## A nest item spot's stone base: its ring's outer edge on the spot's radius.
static func nest_base(spot: Dictionary) -> float:
	return float(spot.get("radius_cm", 30)) / 100.0 - 0.01 - RING_TUBE

## How far from its centre item spot `spot` in `style` is drawn on its floor
## (metres): 0 for none.
static func drawn_radius(style: String, spot: Dictionary) -> float:
	var solid: Variant = spot.get("solid", {})
	var radius := float(spot.get("radius_cm", 30)) / 100.0
	match style:
		"pedestal": return maxf(float(solid.radius_cm if solid is Dictionary and solid.has("radius_cm") else spot.get("radius_cm", 30)) / 100.0, CAP_RADIUS)
		"planter": return float(spot.get("radius_cm", 48)) / 100.0 + 0.01 + RING_TUBE
		"nest": return radius
		"stump": return radius
		"bench": return 0.42
		"winch": return WINCH_REACH
		"cradle": return maxf(CRADLE_DRUM, radius + 0.025)
		"keep_cradle": return float(HOLDERS[style][2])
		_ when Sets.fits("item_spot", style): return float(Sets.row(style).stand.reach)
		"desk": return (float(int(Solid.of(spot).get("radius_cm", 0)) + Solid.BODY_CM) / 100.0 + reach(spot)) * 0.5 + RING_TUBE
	return 0.0

## How far from its centre a landing mark `radius` across is drawn (metres).
static func landing_radius(radius: float = LANDING) -> float:
	return radius + LANDING_TICKS + TICK.z * 0.5

## How high an item resting at a spot of `style` sits over its floor (metres).
static func rest_height(style: String) -> float:
	return float(REST[style]) if REST.has(style) else float(Sets.row(style).get("stand", {}).get("rest", 0.0))

## The landing mark under `root` (the node the world moves to each landing),
## its ring `radius` across (a thrown item's landing spot's own radius).
static func landing(root: Node3D, radius: float = LANDING) -> void:
	Parts.ring(radius, Parts.TEAL, Vector3(0, 0.035, 0), root)
	for index in range(8):
		var angle := float(index) * TAU / 8.0
		var tick := Primitives.mesh_node(Primitives.cached_box(TICK), Primitives.shared_material(Parts.CREAM), Vector3(cos(angle) * (radius + LANDING_TICKS), 0.03, sin(angle) * (radius + LANDING_TICKS)), root)
		tick.rotation.y = -angle

## A lens cradle under `root`, `radius` across, its ring in `ring_color`.
## Returns the ring, which the world lights while the lens rests there.
static func cradle(root: Node3D, radius: float, ring_color: Color) -> MeshInstance3D:
	ContactShadows.mark(root)
	_cyl(root, CRADLE_DRUM, CRADLE_TOP, CRADLE_SLATE, Vector3(0, CRADLE_TOP * 0.5, 0))
	var ring := Parts.ring(radius, ring_color, Vector3(0, CRADLE_TOP + 0.01, 0), root)
	ring.name = "CradleRing"
	# Wider than the lens's own notches, so a resting lens never shares a face with them.
	for index in range(3):
		var angle := float(index) * TAU / 3.0
		Parts.box(Vector3(0.075, 0.12, 0.065), CRADLE_BRASS, Vector3(sin(angle) * 0.25, CRADLE_TOP + CRADLE_LENS + cos(angle) * 0.25, -0.05), root)
	return ring

## A lens holder of `style` under `root`: the modelled stand, and its ring (a
## brass collar the lens stands in) named CradleRing like the cradle's.
static func holder(root: Node3D, style: String) -> MeshInstance3D:
	ContactShadows.mark(root)
	var parts: Array = HOLDERS[style]
	Models.still(HOLDER_MODEL, parts[0], HOLDER_COLORS, root)
	var ring_part := Models.still(HOLDER_MODEL, parts[1], HOLDER_COLORS, root)
	var ring := ring_part.get_child(0) as MeshInstance3D
	ring.name = "CradleRing"
	ring.reparent(root, false)
	ring_part.queue_free()
	return ring

static func _cyl(root: Node3D, radius: float, height: float, color: Color, at: Vector3, top: float = -1.0) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_shape(Primitives.cylinder_mesh(radius, height, top, 14 if top >= 0.0 else 24)), Primitives.shared_material(color), at, root)

static func _ring(root: Node3D, radius: float, tube: float, color: Color, at: Vector3) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius - tube
	shape.outer_radius = radius + tube
	shape.rings = 18
	shape.ring_segments = 6
	return Primitives.mesh_node(Primitives.cached_shape(shape), Primitives.shared_material(color), at, root)

## The eye of a holder of `style` under `root` (its spot's node), turned toward `cable_to` (the spot's local direction the
## lamp's cable leaves in), so the cable meets the footing at a real attach point. Nothing for a style with no eye.
static func eye(root: Node3D, style: String, cable_to: Vector3) -> void:
	if not HOLDER_EYES.has(style): return
	var part := Models.still(HOLDER_MODEL, HOLDER_EYES[style], HOLDER_COLORS, root)
	part.rotation.y = atan2(-cable_to.z, cable_to.x)
