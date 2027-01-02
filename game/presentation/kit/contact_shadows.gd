extends Node3D
const Typed = preload("res://services/typed_values.gd")
## World kit: grounding, so things look set on the floor rather than pasted
## on it. Phones draw no shadow pass and no screen-space occlusion; this costs
## about one texture read where it shows.
##
## Two looks, one warm dark (they multiply the floor, so it keeps its colour):
## - What stands still is baked into its floor once a world is built: each
##   floor top has a ground (ground(), registered by the shared floor builders:
##   kit/surfaces.gd, island_world's shell and the worlds' own shores), and the
##   layer rasterizes the feet standing on it into one small texture
##   (ground_shade.gdshader): a soft footprint-shaped darkening where a model
##   meets the floor (the darkest of overlapping feet, never their sum), a
##   wider worn patch round each base on grass (browner, with flattened grass
##   and grit on Balanced and High), and the sun's soft shadow of the taller
##   scenery. One overlay per floor that has any, drawn only over the tiles
##   that hold some.
## - What moves (an item set down, a thing standing on no floor top) gets a
##   soft round quad instead (contact_shadow.gdshader), all of them in one
##   MultiMesh; a pip draws its own quad in the same look. A foot past the
##   edge of the floor its thing stands on (a jetty over the water) gets none.
##
## Who gets one, with no per-level code:
## - every piece: kit/pieces/piece.gd `_root()` marks its root (a kit that is
##   ground itself, a crossing or a float, passes `shadow = false`);
## - every dressing prop: kit/props.gd `build()` asks prop() (PROP_NONE lists
##   the kinds that get none, and a prop set below its floor stands in water,
##   as does one the water world finds out in the water, which sets it off);
## - Home's earned keepsakes, garden planters and relay nests mark their own
##   roots (an unearned keepsake's outline gets none); a carried item marks
##   its root `live`.
## A marked root is a plain Node3D container. Its feet are the bottoms of the
## meshes that reach down to its lowest point (a tree stands on its trunk, not
## its crown; a model by the outline of its lowest vertices), each foot its
## own shape, turned with its part (a slight lean keeps its base's outline; a
## rounded underside, too few vertices to outline, rests on a round spot).
## Dressing that grows (PROP_SOFT) gets a soft round shade under each base
## and wears no grass; dressing lower than TINY_HEIGHT gets one faint round
## one, smaller than its base, and casts no sun shadow (never a box from a
## clump's bounds). Parts the static fold keeps whole because
## they move (a lever's handle, a pad's plate, a bell) never count:
## kit/static_batch.gd start() measures every marked root under what it folds
## before any leaf is folded away (FEET_META); a root measured later (a world
## that never folds) is measured on the layer's next gather, past the same
## parts (its world's _static_keep()), so feet never depend on which came first.
## A part that changes as its thing plays (changes(): a keepsake's arm, door
## or bucket) is measured then too, on its own (MOVER_META). At rest it is
## baked where it stands; while its thing plays (set_playing()) it leaves the
## bake and draws a live soft shadow in the same MultiMesh, shaped from its
## footprint, following it each frame and fading as it shows or hides; where
## it ends is baked again. Moving parts bake into their floor's second
## texture (ground_shade.gdshader keeps the darker of the two), only round
## what changed (patch()), so a play bakes its own few parts and never the
## scenery round them; nothing runs a frame for them once their thing is still.
##
## A bake is the same on every machine and in any order: its inputs are
## snapped to a fixed grid (SNAP) and it uses no trigonometry (a foot's turn is
## its across axis), overlapping feet keep the darkest, floors bake in a fixed
## order, BAKE_STAMPS a frame (work, never time), and each floor's overlay is
## made with the floor (ground()), so baking adds and removes no nodes.
##
## The layer (one per world, island_world._ready) gathers the marked roots
## and grounds under its world whenever one comes or goes, shows or hides, or
## calls touch(), and bakes again only the floors whose feet changed, a few
## floors a frame, each only where its stamps changed when that is a small
## part of it (PATCH_SHARE). Between gathers it looks at a few roots a
## frame: a still root that moved on its floor is baked where it settles; one
## that keeps moving becomes live. A live item lifted off its rest fades its
## shadow out; a carried or floating item sets_off() its own (the pip's
## shadow and the water's rings show those). Low keeps every shadow, a little
## lighter, without the grass detail or the sun's shadows, so a playing part's
## live shadow is a blob under it alone (services/graphics_policy.gd).
const SHADER = preload("res://presentation/kit/contact_shadow.gdshader")
const SHADE_SHADER = preload("res://presentation/kit/ground_shade.gdshader")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Cutaway = preload("res://presentation/kit/cutaway.gd")
## Every shadow's draw order: before every other see-through thing, a fog cover's
## (kit/fog_cover.gd ORDER) included, since a shadow lies on the ground under them all.
const ORDER := -2
const NODE_NAME := "ContactShadows"
const GROUP := &"contact_shadow"
## Nodes holding posts (post()), and {foot: (radius, height)} on each.
const POST_GROUP := &"contact_post"
const POST_META := &"contact_posts"
## Ropes (rope()) and, on each, its runs ([points in its space]).
const ROPE_GROUP := &"contact_rope"
const ROPE_META := &"contact_ropes"
## A rope's shadow: thin and very soft (half width, how far it fades past it,
## m), cut into pieces at most ROPE_PIECE long so each lies on the floor under
## it, ROPE_STRENGTH as dark as a contact shadow and none ROPE_FADE m up.
const ROPE_HALF := 0.012
const ROPE_SOFT := 0.09
const ROPE_PIECE := 0.3
const ROPE_STRENGTH := 0.4
const ROPE_FADE := 3.0
## Structure that stands or hangs off the floor (raised(): a lift's tower,
## wheels, drum and cage) casts only the sun's shadow, each part on the floor
## under it, baked with the floors' moving textures (the darkest of overlaps,
## never their sum) and baked again when it moves.
const RAISED_GROUP := &"contact_raised"
## On a raised() node: its parts, [{box (the mesh's), xform (in the node's
## space), ring (-1, or the mesh axis it is round about), strength}].
const RAISED_META := &"contact_raised_parts"
## A raised node is cast again once it moved this far (m) or turned or grew
## this much (a basis column, in its own units), never for a tremor.
const RAISED_MOVE := 0.025
const RAISED_TURN := 0.05
## A long raised part casts in pieces at most this long (m), so each lies on
## the floor under it and a slanted one stays a thin band.
const RAISED_PIECE := 0.35
## A part thinner than this both ways (a rope) casts this dark.
const THIN := 0.08
const THIN_STRENGTH := 0.65
## An open upright wheel or ring (open_ring()) casts a soft band round its
## rim, never the disc its box would: its rim's middle is at HOOP_RIM of its
## half width (paddles stand out past it), the band HOOP_HALF either side.
const HOOP_RIM := 0.9
const HOOP_HALF := 0.07
## A ring narrower than this (m), like a lantern's hanging ring, keeps its one
## small shape: the band would be wider than the ring itself.
const HOOP_MIN := 0.2
## A round mesh: no vertex further from its middle than this share of its half width.
const HOOP_ROUND := 1.15
## A wheel may be this deep for its width (deep buckets, an axle out the back);
## fill()'s FILL_FLAT alone would call it solid.
const HOOP_FLAT := 0.45
## Eight points round a circle (no trigonometry in a bake's inputs).
const RING: Array[Vector2] = [Vector2(1, 0), Vector2(0.7071, 0.7071), Vector2(0, 1), Vector2(-0.7071, 0.7071), Vector2(-1, 0), Vector2(-0.7071, -0.7071), Vector2(0, -1), Vector2(0.7071, -0.7071)]
## A pip's own sun shadow: it falls as if from this high on it (m), this round
## and soft (m), this dark (none on Low).
const PIP_CAST_RISE := 0.75
const PIP_CAST_RADIUS := 0.16
const PIP_CAST_SOFT := 0.18
const PIP_CAST_STRENGTH := 0.24
## A live root at least this tall (a character) casts the sun's shadow too:
## this share of its body round, up to CHARACTER_RADIUS m, this dark against
## its contact shadow.
const CHARACTER_TALL := 0.45
const CHARACTER_SHARE := 0.6
const CHARACTER_RADIUS := 0.35
const CHARACTER_STRENGTH := 0.4
## Floor tops a still thing can be baked into (ground()).
const GROUND_GROUP := &"contact_ground"
## On a ground: its bounds in its own space (x, z), the rectangles of them
## its floor is drawn as (shade lies only over these) and whether it is grass
## that wears round a base.
const GROUND_RECT_META := &"contact_ground_rect"
const GROUND_PIECES_META := &"contact_ground_pieces"
const GROUND_WORN_META := &"contact_ground_worn"
## What the ground sounds like underfoot (kit/surfaces.gd step_at): wood, stone, grass, sand, or none set.
const GROUND_STEP_META := &"contact_ground_step"
## On a marked root: its feet, [[centre Vector2, half Vector2, y, round,
## across Vector2 (unit), strength 0..1, wears grass]] in its own space; []
## for none.
const FEET_META := &"contact_shadow_feet"
## On a marked root: what casts the sun's shadow, [[centre Vector2, half
## Vector2, low, high, fill (fill())]] in its own space.
const CASTERS_META := &"contact_shadow_casters"
## On a marked root: no shadow for now (a carried or floating item).
const OFF_META := &"contact_shadow_off"
## On a marked root: it moves, so it gets a quad instead of being baked.
const LIVE_META := &"contact_shadow_live"
## On a live root whose clips move its feet (a character): per foot of FEET_META, [the part it is on, where that touches the
## floor in the part's own space], so each shadow stays under its own foot.
const WALKS_META := &"contact_shadow_walks"
## On a live root that is thrown through the air (flies()): the height its shadow is drawn at, the floor under it as it goes.
const FLIES_META := &"contact_shadow_flies"
## On a marked root: it rolls (rolls()), so its shadow keeps to its middle and never turns with it.
const ROLLS_META := &"contact_shadow_rolls"
## On a marked root: its lowest point is where it stands (a model that rests on its own base a
## little over its origin, as a rocket does on its pad), however high that is over the root's origin.
const STANDS_META := &"contact_shadow_stands"
## On a part under a marked root that moves, shows or hides as it plays (a
## keepsake's spinning arm, a lamp that lights): it is no foot of its root
## (changes()), but a mover of its own.
const CHANGES_META := &"contact_shadow_changes"
## On a marked root: its changing parts and the level they stand on in its
## space, {"movers": [Node3D], "ground": y}, measured with its feet.
const MOVERS_META := &"contact_shadow_movers"
## On a changing part: its solid meshes in its own space, measured with its
## root's feet (before any fold), {"parts": [[box, mesh, transform]], "box":
## all of them}.
const MOVER_META := &"contact_shadow_mover"
## On a marked root: its thing plays now (set_playing()).
const PLAYING_META := &"contact_shadow_playing"
## On a marked root at rest: its changing parts' [feet, casters] in its space
## where they stand now, measured once until it plays again.
const SETTLED_META := &"contact_shadow_settled"
## A playing part's live shadow eases in or out over this long (seconds) as
## the part shows or hides.
const PART_FADE := 0.2
## A raised playing part's live shadow, cast along the sun, is as dark beside
## a resting one as a floor's sun shadow beside its contact shade
## (ground_shade.gdshader cast_strength over contact_strength).
const PART_CAST := 0.30 / 0.62
## A floor's two baked textures: what stands still, and its resting
## changing parts (ground_shade.gdshader's shade and moving).
const KINDS: Array[String] = ["still", "moving"]
## A floor whose changed stamps cover at most this share of it bakes again
## only there (patch()); more, and it bakes whole.
const PATCH_SHARE := 0.5
## On a dressing root (prop()): "soft" for a kind in PROP_SOFT or a prop that says so, else "firm".
const LOOK_META := &"contact_shadow_look"
## On a still root: how often it moved on its floor and settled.
const MOVES_META := &"contact_shadow_moves"
## The look, shared with the pip's shadow and the baked floors.
const TINT := Color(0.50, 0.47, 0.40)
## Metres over the walking height where every shadow lies: a pip's shadow
## (SpiritVisual.SHADOW_TOP), the live quads and the floors' overlays; the
## dressing lint keeps every face clear of it where a pip stands.
const SHADE_TOP := 0.02425
## A mesh whose bottom is this close to the lowest point counts as a foot.
const BAND := 0.04
## A root whose lowest point is higher than this over its origin hangs (a
## bell, a sign): no shadow.
const GROUND_REACH := 0.08
## A part leaning less than this (the sine of its lean) still stands on its
## own base's outline; one leaning more falls back to its box.
const LEAN := 0.2
## A model whose lowest vertices are too few to outline (a rounded underside,
## a leafy ball) rests on the outline of its vertices this share of its
## height up, round.
const ROUNDED_BAND := 0.25
## Dressing lower than this (metres over its ground) is tiny: one faint round
## shade, TINY_SHARE of its base across and TINY_STRENGTH as dark, no worn
## grass and no sun shadow.
const TINY_HEIGHT := 0.2
const TINY_SHARE := 0.6
const TINY_STRENGTH := 0.5
## How far a shadow fades out past its footprint: a share of its smaller
## half size, at least the first and at most the second (metres).
const FADE_SHARE := 0.55
const FADE_RANGE := Vector2(0.05, 0.14)
## How far grass wears round a base: a share of its smaller half size plus
## the first, at most the second (metres).
const WORN_SHARE := 0.6
const WORN_RANGE := Vector2(0.10, 0.26)
## Only parts at least this tall cast the sun's shadow, the CASTS_MOST
## biggest of a root; the shadow reaches at most SUN_REACH metres along the
## floor per metre of height and softens with height.
const CAST_HEIGHT := 0.22
const CASTS_MOST := 6
const SUN_REACH := 0.8
const CAST_SOFT := Vector2(0.06, 0.16)
## A caster whose silhouette fills this share of its box or more is solid (a
## ball fills about 0.79 of it); a more open one casts a sun shadow as dark as
## its fill over this, at least FILL_LEAST, and a mesh of more than FILL_FACES
## triangles counts as solid.
const FILL_SOLID := 0.6
const FILL_LEAST := 0.2
## Only a flat part (its thinner horizontal side under this share of its
## longer) is judged open, seen face on; a thick one is solid.
const FILL_FLAT := 0.3
const FILL_FACES := 4000
## A baked floor's texel and the tiles its overlay is drawn in (metres).
const TEXEL := 0.05
## How far a cast's box stands out from its middle, as a share of what casts it (its two sides at a slant, and the
## overlap of its pieces), and past that its soft edge, a texel and the snap.
const CAST_REACH := 2.5
const CAST_EDGE := 0.4
const TILE := 0.5
## Stamps (feet and sun shadows) baked a frame, once a frame has baked a
## floor: about 2 ms on a desktop, so the busiest chapter bakes in about 25
## frames.
const BAKE_STAMPS := 16
## Raised nodes cast a frame after a gather, before their floors' moving textures bake: work, never time, as above.
const RAISED_CASTS := 4
## A bake's inputs snap to 1/SNAP metres (a power of two, so exact), so the
## last bit of a transform never changes a texel between platforms.
const SNAP := 4096.0
## On a ground: its overlay, made with it (overlay_of()).
const OVERLAY_META := &"contact_ground_overlay"
## The render layers an overlay draws on once it holds shade (none before).
const SHADE_LAYERS := 1
## A root lifted this far over where it rested has no shadow left.
const LIFT_FADE := 0.35
## A character goes up a ramp when it gains no more than this per metre along; higher than this over where it was, it leapt.
const CLIMB := 0.9
const CLIMB_STEP := 0.12
## Roots looked at per frame for moves, frames a moved one stays watched,
## and moves a still root may make before it is drawn live.
const POLL_PER_FRAME := 12
const HOT_FRAMES := 30
const STILL_MOVES := 2
## Dressing kinds (kit/props.gd) that get no shadow, with why.
const PROP_NONE := {
	"rug": "lies flat on the floor",
	"sea": "is the water itself",
	"land": "is the ground itself",
	"stream": "is water in a bed of its own",
	"stamp_print": "is ink on a surface",
	"path": "lies flat on the floor",
	"chalk": "drawn on the floor",
	"butterfly": "flies",
	"far_hill": "is ground itself",
	"sail": "rides the water",
	"ink_circle": "is ink on a surface",
	"ink_steps": "is ink on the floor",
	"bank": "is ground itself",
	"pier": "is ground itself",
	"tuft": "a few millimetres tall",
	"shells": "a few millimetres tall",
	"ivy": "hangs on a wall",
	"shelf": "hangs on a wall",
	"frame": "hangs on a wall",
	"basket": "hangs on a wall",
	"light_pool": "a pool of light, no body",
	"waterfall": "water",
	"boat": "rides the water",
	"raft": "rides the water",
	"reeds": "stand in the water",
	"reed_bed": "stands in the water",
	"sunken_boat": "lies in the water",
	"stilt_hut": "stands in the water on stilts",
	"mill_wheel": "turns in the water",
	"hose_run": "lies low across the water on stakes",
	"pipe_oddity": "stands in the water on stakes",
	"ending_set": "stepping rocks and a dock standing in the water",
}
## Dressing kinds that grow rather than stand, with why: every foot a soft
## round shade under its base, wearing no grass.
const PROP_SOFT := {
	"bush": "leafy balls sit on the grass",
	"flowers": "a clump of leaves and stems",
	"hedge": "leafy balls in a row",
}

static var _touches := 0
## Bumped when a thing starts or stops playing (set_playing()): each layer
## redoes only its playing things' changing parts, never a whole gather.
static var _plays := 0
static var _material: ShaderMaterial
## The pips' shared looks that also cast the sun's shadow, and how it falls now.
static var _sunlit: Array[ShaderMaterial] = []
static var _pip_sun := Vector3.ZERO
static var _singles: Dictionary = {}
static var _quads: Dictionary = {}
## A model mesh's bottom outline, by instance id: [Rect2 (x, z), round].
static var _bottoms: Dictionary = {}
## Whether a mesh is an open ring (open_ring()), by instance id.
static var _open_rings: Dictionary = {}

## Marks root for a contact shadow (its world's layer measures it). A `live`
## root moves (a carried item): it gets a quad, never a bake.
## One that `walks` moves its feet by itself: they are followed one by one, and where each is over is its floor.
static func mark(root: Node3D, live: bool = false, stands: bool = false, walks: bool = false) -> void:
	if root is GeometryInstance3D:
		push_error("A contact shadow root is a plain container: %s" % root.name)
		return
	if live: root.set_meta(LIVE_META, true)
	if stands: root.set_meta(STANDS_META, true)
	if walks: root.set_meta(WALKS_META, [])
	root.add_to_group(GROUP)

## Says a live marked root is thrown now and then: as it goes its shadow is on the floor under it and fades with its height, and it
## rests on whatever it lands on, however high that is.
static func flies(root: Node3D) -> void:
	root.set_meta(FLIES_META, INF)

## Marks a ball whose origin is its middle, `radius` m: a live round shadow
## under it, however it has turned.
static func rolls(root: Node3D, radius: float) -> void:
	root.set_meta(ROLLS_META, true)
	root.set_meta(FEET_META, [[Vector2.ZERO, Vector2.ONE * radius * 0.6, -radius, 1.0, Vector2.RIGHT, 1.0, false]])
	root.set_meta(CASTERS_META, [])
	mark(root, true)

## Grounds a plain post that is no marked root of its own (a lamp's cylinder,
## a link's socket): a round foot of `radius` m at `at` (`parent`'s space, on
## its floor) and the sun's shadow of `height` m, baked into the floor under it.
## No node is added and the post may fold away; over no floor (a pile in the
## water) it has none. Kept on `parent`, gone with it or by unpost().
static func post(parent: Node3D, at: Vector3, radius: float, height: float) -> void:
	var posts: Dictionary = parent.get_meta(POST_META, {})
	posts[at] = Vector2(radius, height)
	parent.set_meta(POST_META, posts)
	parent.add_to_group(POST_GROUP)
	touch()

static func unpost(parent: Node3D, at: Vector3) -> void:
	if (parent.get_meta(POST_META, {}) as Dictionary).erase(at): touch()

## Casts the sun's shadow of `node`'s solid meshes, however high they are
## (RAISED_GROUP); they are read now, so a fold may take them after. A node
## that moves takes its shadow with it. `spins`: each is a wheel turning on
## its own z, so its shadow never changes as it turns: a solid one's is its
## disc's, an open one's (open_ring()) the band round its rim.
static func raised(node: Node3D, spins: bool = false) -> void:
	var parts: Array = []
	if node is MeshInstance3D: _raise(node as MeshInstance3D, Transform3D.IDENTITY, spins, parts)
	_raise_under(node, Transform3D.IDENTITY, spins, parts)
	node.set_meta(RAISED_META, parts)
	node.add_to_group(RAISED_GROUP)
	touch()

## As raised(), for a thing whose mesh casts the wrong shape (a car's wheels,
## sides and back all in one box): one flat `plate` in `node`'s space casts,
## whole, so the shadow keeps the thing's outline and turns and tips with it.
static func raised_plate(node: Node3D, plate: AABB) -> void:
	node.set_meta(RAISED_META, [{"box": plate, "xform": Transform3D.IDENTITY, "ring": -1, "strength": 1.0, "whole": true}])
	node.add_to_group(RAISED_GROUP)
	touch()

static func _raise_under(node: Node, to_node: Transform3D, spins: bool, parts: Array) -> void:
	for child: Node in node.get_children():
		if not child is Node3D or child.is_in_group(GROUP) or child.is_in_group(RAISED_GROUP) or not (child as Node3D).visible: continue
		var xform := to_node * (child as Node3D).transform
		if child is MeshInstance3D: _raise(child as MeshInstance3D, xform, spins, parts)
		_raise_under(child, xform, spins, parts)

static func _raise(mesh: MeshInstance3D, xform: Transform3D, spins: bool, parts: Array) -> void:
	if not _solid(mesh): return
	var box := mesh.mesh.get_aabb()
	var ring := 2 if spins else (1 if mesh.mesh is CylinderMesh or mesh.mesh is SphereMesh else -1)
	var size := Vector3(box.size.x * xform.basis.x.length(), box.size.y * xform.basis.y.length(), box.size.z * xform.basis.z.length())
	var thin := size[size.min_axis_index()] < THIN and size.x + size.y + size.z - size[size.max_axis_index()] < THIN * 2.0
	var part := {"box": box, "xform": xform, "ring": ring, "strength": THIN_STRENGTH if thin else 1.0}
	if open_ring(mesh.mesh): part.hoop = _hoop_of(box, xform)
	parts.append(part)

## Where each floor stands now, for one round of casts: [ground, its height, into its own space, its rect, how much longer
## a metre can be in that space].
static func _stood(grounds: Array[Node3D]) -> Array:
	var floors: Array = []
	for ground: Node3D in grounds:
		var into := ground.global_transform.affine_inverse()
		floors.append([ground, ground.global_position.y, into, ground.get_meta(GROUND_RECT_META), Vector2(into.basis.x.length(), into.basis.z.length()).length()])
	return floors

## Those of `floors` the shadow of something round `centre`, no part of it further than `reach`, can fall on: a cast
## that misses a floor's rect altogether shades nothing there, so it is never worked out.
static func _reached(floors: Array, centre: Vector3, reach: float, sun: Vector3) -> Array:
	# A cast's box, along the sun and its rounded ends, stands out this far at most.
	var spread := reach * (1.0 + Vector2(sun.x, sun.z).length()) * CAST_REACH
	var near: Array = []
	for floor_now: Array in floors:
		var rect: Rect2 = floor_now[3]
		if rect.grow(spread * float(floor_now[4]) + CAST_EDGE).has_point(_fallen(centre, floor_now[1], floor_now[2], sun)): near.append(floor_now)
	return near

## The sun's shadows of one raised part (RAISED_META, at `at` in the world) on
## the `floors` (_stood), added to `casts` (ground: [cast]); `sun` the floor offset per
## metre of height.
static func _raised_casts(part: Dictionary, at: Transform3D, floors: Array, sun: Vector3, casts: Dictionary) -> void:
	if part.has("hoop"):
		_hoop_on_floors(part.hoop, at, floors, sun, float(part.strength), casts)
		return
	var box: AABB = part.box
	var xform: Transform3D = at * (part.xform as Transform3D)
	var ring: int = part.ring
	var spans := Vector3(box.size.x * xform.basis.x.length(), box.size.y * xform.basis.y.length(), box.size.z * xform.basis.z.length())
	floors = _reached(floors, xform * box.get_center(), (spans.x + spans.y + spans.z) * 0.5, sun)
	if floors.is_empty(): return
	var long := ring if ring >= 0 else spans.max_axis_index()
	var along_world := xform.basis[long].normalized()
	var count := 1 if part.has("whole") else maxi(1, ceili(spans[long] * Vector2(along_world.x, along_world.z).length() / RAISED_PIECE))
	for piece in range(count):
		var sub := box
		sub.size[long] = box.size[long] / count
		sub.position[long] = box.position[long] + sub.size[long] * piece
		var ends: Array[Vector3] = [sub.get_center(), sub.get_center()]
		ends[0][long] = sub.position[long]
		ends[1][long] = sub.end[long]
		ends = [xform * ends[0], xform * ends[1]]
		var points := PackedVector3Array()
		if ring >= 0:
			var radius := maxf(spans[(ring + 1) % 3], spans[(ring + 2) % 3]) * 0.5
			var side := along_world.cross(Vector3.UP)
			side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
			var other := along_world.cross(side)
			for end: Vector3 in ends:
				for spot: Vector2 in RING: points.append(end + (side * spot.x + other * spot.y) * radius)
		else:
			for corner in range(8): points.append(xform * sub.get_endpoint(corner))
		var top := -INF
		for point: Vector3 in points: top = maxf(top, point.y)
		# On the highest floor under it; over none, on every floor below (each
		# keeps only what falls on its own top).
		var middle := (ends[0] + ends[1]) * 0.5
		var wide := 0.0
		for point: Vector3 in points: wide = maxf(wide, middle.distance_squared_to(point))
		var under := _reached(floors, middle, sqrt(wide), sun)
		var highest := -INF
		for floor_now: Array in under:
			var height: float = floor_now[1]
			if height >= middle.y or height <= highest: continue
			if holds(floor_now[0], _fallen(middle, height, floor_now[2], sun)): highest = height
		for floor_now: Array in under:
			var ground: Node3D = floor_now[0]
			var height: float = floor_now[1]
			if top <= height + 0.03 or (highest > -INF and absf(height - highest) > 0.01): continue
			var to_ground: Transform3D = floor_now[2]
			var along := _fallen(ends[1], height, to_ground, sun) - _fallen(ends[0], height, to_ground, sun)
			if along.length() < 0.01: along = Vector2(sun.x, sun.z)
			along = along.normalized()
			var across := Vector2(-along.y, along.x)
			var low := Vector2(INF, INF)
			var high := Vector2(-INF, -INF)
			for point: Vector3 in points:
				var spot := _fallen(point, height, to_ground, sun)
				var seen := Vector2(spot.dot(along), spot.dot(across))
				low = low.min(seen)
				high = high.max(seen)
			var mid := (low + high) * 0.5
			var half := (high - low) * 0.5
			# Pieces of one part overlap a little, so their rounded ends never notch it.
			if count > 1: half.x += half.y
			var soft := lerpf(CAST_SOFT.x, CAST_SOFT.y, clampf(middle.y - height, 0.0, 2.0) * 0.5)
			if not casts.has(ground): casts[ground] = []
			(casts[ground] as Array).append([along * mid.x + across * mid.y, along, half.max(Vector2.ONE * 0.02), soft, part.strength])

## Where `point` (the world) falls along the sun on a floor at `height`, in the floor's own x and z.
static func _fallen(point: Vector3, height: float, to_ground: Transform3D, sun: Vector3) -> Vector2:
	var slid := point + sun * maxf(point.y - height, 0.0)
	var local := to_ground * Vector3(slid.x, height, slid.z)
	return Vector2(local.x, local.z)

## Whether a mesh is a wheel or ring you can see through, flat along its own z:
## round (a square frame is not) and open seen face on (fill()).
static func open_ring(mesh: Mesh) -> bool:
	var id := mesh.get_instance_id()
	if _open_rings.has(id): return _open_rings[id]
	var box := mesh.get_aabb()
	var half := box.size.x * 0.5
	var found := box.size.x >= HOOP_MIN and box.size.z <= box.size.x * HOOP_FLAT and absf(box.size.y - box.size.x) <= box.size.x * 0.1 and fill(mesh, Transform3D.IDENTITY, box, HOOP_FLAT) < 1.0
	if found:
		var middle := Vector2(box.get_center().x, box.get_center().y)
		for point: Vector3 in mesh.get_faces():
			if Vector2(point.x, point.y).distance_to(middle) > half * HOOP_ROUND:
				found = false
				break
	_open_rings[id] = found
	return found

## An open ring's rim circle, [centre, axle (unit), radius], in `xform`'s outer space.
static func _hoop_of(box: AABB, xform: Transform3D) -> Array:
	return [xform * box.get_center(), xform.basis.z.normalized(), box.size.x * 0.5 * xform.basis.x.length() * HOOP_RIM]

## Sixteen points round a rim's circle. They start from the level, not from the
## wheel's own turn, so a turning wheel's shadow holds still.
static func _hoop_points(centre: Vector3, axle: Vector3, radius: float) -> PackedVector3Array:
	var side := axle.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var other := axle.cross(side).normalized()
	var points := PackedVector3Array()
	for index in range(RING.size()):
		for spot: Vector2 in [RING[index], (RING[index] + RING[(index + 1) % RING.size()]).normalized()]:
			points.append(centre + (side * spot.x + other * spot.y) * radius)
	return points

## The piece of a rim from `a` to `b` that stands over the floor at `floor_y`,
## slid down the sun onto it: [from, to, its height over the floor], or [] when
## it is all below (what is under a floor's top shades nothing on it).
static func _over_floor(a: Vector3, b: Vector3, floor_y: float, sun: Vector3) -> Array:
	if maxf(a.y, b.y) <= floor_y + 0.03: return []
	if a.y < floor_y: a = a.lerp(b, (floor_y - a.y) / (b.y - a.y))
	if b.y < floor_y: b = b.lerp(a, (floor_y - b.y) / (a.y - b.y))
	return [a + sun * (a.y - floor_y), b + sun * (b.y - floor_y), (a.y + b.y) * 0.5 - floor_y]

## One soft piece of a rim's band between two spots on a floor.
static func _band(from: Vector2, to: Vector2, height: float, strength: float) -> Array:
	var along := (to - from).normalized() if to.distance_to(from) > 0.001 else Vector2.RIGHT
	var soft := lerpf(CAST_SOFT.x, CAST_SOFT.y, clampf(height, 0.0, 2.0) * 0.5)
	return [(from + to) * 0.5, along, Vector2(from.distance_to(to) * 0.5 + HOOP_HALF, HOOP_HALF), soft, strength]

## A raised rim's band: each piece on the highest floor its shadow reaches,
## none where it falls past every floor (the water, a gap). Over a floor under
## its middle, none lower: a piece past that floor's edge would show alone.
static func _hoop_on_floors(hoop: Array, at: Transform3D, floors: Array, sun: Vector3, strength: float, casts: Dictionary) -> void:
	var points := _hoop_points(at * (hoop[0] as Vector3), (at.basis * (hoop[1] as Vector3)).normalized(), float(hoop[2]) * at.basis.x.length())
	var middle_at: Vector3 = at * (hoop[0] as Vector3)
	floors = _reached(floors, middle_at, float(hoop[2]) * at.basis.x.length(), sun)
	var under := -INF
	for floor_now: Array in floors:
		var height: float = floor_now[1]
		if height >= middle_at.y or height <= under: continue
		if holds(floor_now[0], _fallen(middle_at, height, floor_now[2], sun)): under = height
	for index in range(points.size()):
		var best: Array = []
		var span: Array = []
		for floor_now: Array in floors:
			var height: float = floor_now[1]
			if height < under - 0.01 or not best.is_empty() and height <= float(best[1]): continue
			var over := _over_floor(points[index], points[(index + 1) % points.size()], height, sun)
			if over.is_empty(): continue
			var middle: Vector3 = ((over[0] as Vector3) + (over[1] as Vector3)) * 0.5
			var local: Vector3 = (floor_now[2] as Transform3D) * Vector3(middle.x, height, middle.z)
			if not holds(floor_now[0], Vector2(local.x, local.z)): continue
			best = floor_now
			span = over
		if best.is_empty(): continue
		var to_ground: Transform3D = best[2]
		var from: Vector3 = to_ground * (span[0] as Vector3)
		var to: Vector3 = to_ground * (span[1] as Vector3)
		if not casts.has(best[0]): casts[best[0]] = []
		(casts[best[0]] as Array).append(_band(Vector2(from.x, from.z), Vector2(to.x, to.z), span[2], strength))

## Gives a rope (a long thin link that casts nothing) its soft shadow on the
## floor below, along `points` (`node`'s space); it follows the node as it
## moves. None over the water, and none on Low (no sun shadows there).
static func rope(node: Node3D, points: PackedVector3Array) -> void:
	var runs: Array = node.get_meta(ROPE_META, [])
	runs.append(points)
	node.set_meta(ROPE_META, runs)
	node.add_to_group(ROPE_GROUP)
	touch()

## `seen` as the shadow takes it: a ball's without its turn.
static func _upright(root: Node3D, seen: Transform3D) -> Transform3D:
	return Transform3D(Basis(), seen.origin) if root.has_meta(ROLLS_META) else seen

## Marks `part` as one that moves, shows or hides as its thing plays: no foot
## of its root, but baked on its own where it rests and drawn live while its
## thing plays (set_playing()).
static func changes(part: Node) -> void:
	part.set_meta(CHANGES_META, true)

## Whether root's thing is playing: while it plays its changing parts draw
## live shadows that follow them; once it stops they are baked where they
## stand, the floor again only round them.
static func set_playing(root: Node3D, on: bool) -> void:
	if not is_instance_valid(root) or root.has_meta(PLAYING_META) == on: return
	if on: root.set_meta(PLAYING_META, true)
	else: root.remove_meta(PLAYING_META)
	root.remove_meta(SETTLED_META)
	if not (root.get_meta(MOVERS_META, {}).get("movers", []) as Array).is_empty(): _plays += 1

## A changing part (changes()) came or went while its thing is at rest: its shade is baked, or gone, with it.
static func came_or_went(part: Node) -> void:
	var root := part
	while root != null and not root.is_in_group(GROUP): root = root.get_parent()
	if root == null or (root.get_meta(MOVERS_META, {}).get("movers", []) as Array).is_empty(): return
	root.remove_meta(SETTLED_META)
	_plays += 1

## Marks a dressing prop of `spec`, unless its kind gets none or it stands
## below its floor (in water or mud).
static func prop(root: Node3D, spec: Dictionary) -> void:
	var kind := str(spec.get("kind", ""))
	if PROP_NONE.has(kind) or bool(spec.get("wall", false)) or float(spec.get("y", 0)) < 0.0: return
	root.set_meta(LOOK_META, "soft" if PROP_SOFT.has(kind) or bool(spec.get("soft", false)) else "firm")
	mark(root)

## Registers a floor top under `parent`: `rect` (x, z in parent space) at
## height `top`, its whole drawn top (past the walkable edge where it is drawn
## wider, kit/walk_reach.gd); `worn` for grass, which wears round a base. A
## floor drawn as several rectangles that meet edge to edge (cut round its
## neighbours) names them as `pieces`, inside `rect`: one ground, so a foot by
## a seam is baked whole, with shade drawn only over them. A shared floor
## builder calls it once per floor it lays; the layer bakes what stands on it.
static func ground(parent: Node3D, rect: Rect2, top: float, worn: bool, pieces: Array[Rect2] = []) -> Node3D:
	var node := Node3D.new()
	node.name = "Ground"
	node.position = Vector3(0, top, 0)
	node.set_meta(GROUND_RECT_META, rect)
	var drawn: Array[Rect2] = pieces.duplicate()
	if drawn.is_empty(): drawn.append(rect)
	node.set_meta(GROUND_PIECES_META, drawn)
	node.set_meta(GROUND_WORN_META, worn)
	node.add_to_group(GROUND_GROUP)
	parent.add_child(node)
	# Its overlay comes with it, whole from the start: the floor's quad in the
	# floor's look, drawn on no layer until the layer bakes shade into it.
	var overlay := MeshInstance3D.new()
	overlay.name = "Shade"
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overlay.set_meta(Cutaway.HIDE, true)
	var look := ShaderMaterial.new()
	look.shader = SHADE_SHADER
	look.render_priority = ORDER
	look.set_shader_parameter("dark_tint", Vector3(TINT.r, TINT.g, TINT.b))
	overlay.material_override = look
	node.set_meta(OVERLAY_META, overlay)
	_empty_overlay(node)
	node.add_child(overlay)
	return node

## ground() for a floor drawn as `pieces_cm` ([x0, z0, x1, z1] cm in parent
## space, meeting edge to edge: WalkReach.pieces), over their bounds.
static func ground_cm(parent: Node3D, pieces_cm: Array, top: float, worn: bool) -> Node3D:
	var pieces: Array[Rect2] = []
	var bounds := Rect2()
	for piece: Array in pieces_cm:
		var rect := Rect2(Vector2(float(piece[0]), float(piece[1])) / 100.0, Vector2(float(piece[2] - piece[0]), float(piece[3] - piece[1])) / 100.0)
		bounds = rect if pieces.is_empty() else bounds.merge(rect)
		pieces.append(rect)
	return ground(parent, bounds, top, worn, pieces)

## Whether a ground's drawn top holds `at` (its own x, z), `grow` metres past
## its pieces' sides (below 0: that far inside them).
static func holds(ground: Node3D, at: Vector2, grow: float = 0.0) -> bool:
	for piece: Rect2 in ground.get_meta(GROUND_PIECES_META):
		var held := piece.grow(grow)
		if held.has_area() and held.has_point(at): return true
	return false

## A ground's overlay (null for a node that is not one).
static func overlay_of(ground: Node3D) -> MeshInstance3D:
	var overlay: Variant = ground.get_meta(OVERLAY_META, null)
	return overlay if is_instance_valid(overlay) else null

## A ground's overlay holding no shade: the floor's quads (its pieces), on
## no render layer, so it is a whole mesh that costs no draw.
static func _empty_overlay(ground: Node3D) -> void:
	var overlay: MeshInstance3D = ground.get_meta(OVERLAY_META)
	var pieces: Array[Rect2] = []
	pieces.assign(ground.get_meta(GROUND_PIECES_META))
	overlay.mesh = overlay_mesh(ground.get_meta(GROUND_RECT_META), pieces)
	overlay.layers = 0

## Whether root has its shadow switched off (or its kind none).
static func set_off(root: Node3D, off: bool) -> void:
	if not is_instance_valid(root) or bool(root.get_meta(OFF_META, false)) == off: return
	if off: root.set_meta(OFF_META, true)
	else: root.remove_meta(OFF_META)
	touch()

## Asks every layer to gather again (something marked moved on purpose).
static func touch() -> void:
	_touches += 1

## Measures every marked root under `root` that has not been measured yet,
## leaving out what `kept` (instance ids of nodes the fold keeps whole) holds.
static func measure_under(root: Node, kept: Dictionary = {}) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree(): return
	for found: Node in root.get_tree().get_nodes_in_group(GROUP):
		if (found == root or root.is_ancestor_of(found)) and not found.has_meta(FEET_META): feet(found as Node3D, kept)

## root's feet (see FEET_META), measured once with its casters.
static func feet(root: Node3D, kept: Dictionary = {}) -> Array:
	if root.has_meta(FEET_META): return root.get_meta(FEET_META)
	var parts: Array = []
	var movers: Array[Node3D] = []
	_parts(root, Transform3D.IDENTITY, kept, parts, movers)
	var measured := [[], []]
	# A post sunk into the floor meets it at the root's own level.
	var ground_y := 0.0
	if not parts.is_empty():
		var lowest := INF
		for part: Array in parts: lowest = minf(lowest, (part[0] as AABB).position.y)
		var stands := root.has_meta(STANDS_META)
		ground_y = lowest if stands else maxf(lowest, 0.0)
		if stands or lowest <= GROUND_REACH: measured = _measure(parts, ground_y, str(root.get_meta(LOOK_META, "")))
		else: movers.clear()
	if root.has_meta(WALKS_META) and not (measured[0] as Array).is_empty():
		var soles := _soles(parts, ground_y)
		measured[0] = soles[0]
		root.set_meta(WALKS_META, soles[1])
	root.set_meta(CASTERS_META, measured[1])
	root.set_meta(FEET_META, measured[0])
	# Each changing part on its own, in its own space, nested ones too.
	var found: Array[Node3D] = []
	var index := 0
	while index < movers.size():
		var mover := movers[index]
		index += 1
		var own: Array = []
		if mover is MeshInstance3D and _solid(mover as MeshInstance3D): own.append([(mover as MeshInstance3D).mesh.get_aabb(), (mover as MeshInstance3D).mesh, Transform3D.IDENTITY])
		_parts(mover, Transform3D.IDENTITY, kept, own, movers)
		if own.is_empty(): continue
		var box: AABB = own[0][0]
		for part: Array in own: box = box.merge(part[0])
		mover.set_meta(MOVER_META, {"parts": own, "box": box})
		found.append(mover)
	root.set_meta(MOVERS_META, {"movers": found, "ground": ground_y})
	return measured[0]

## What of a character's `parts` touches `ground_y`, part by part: [its feet, what each is on (WALKS_META)]. A leg that leans
## stands on its tip, not on all of its box.
static func _soles(parts: Array, ground_y: float) -> Array:
	var feet_list: Array = []
	var on: Array = []
	for part: Array in parts:
		if (part[0] as AABB).position.y > ground_y + BAND or (part[0] as AABB).end.y < ground_y: continue
		var sole := Rect2()
		for point: Vector3 in (part[1] as Mesh).get_faces():
			var at := (part[2] as Transform3D) * point
			if at.y > ground_y + BAND: continue
			var under := Rect2(at.x, at.z, 0.0, 0.0)
			sole = under if sole == Rect2() else sole.merge(under)
		if minf(sole.size.x, sole.size.y) < 0.005: continue
		var middle := sole.get_center()
		feet_list.append([middle, sole.size * 0.5, ground_y, 1.0, Vector2.RIGHT, 1.0, false])
		on.append([part[3], (part[2] as Transform3D).affine_inverse() * Vector3(middle.x, ground_y, middle.y)])
	return [feet_list, on]

## The feet and casters of `parts` ([box, mesh, transform, node] in a root's space)
## standing on `ground_y`, for a root of `look`: [feet, casters].
static func _measure(parts: Array, ground_y: float, look: String) -> Array:
	var result: Array = []
	var casters: Array = []
	var top := ground_y
	for part: Array in parts: top = maxf(top, (part[0] as AABB).end.y)
	var tiny := not look.is_empty() and top - ground_y < TINY_HEIGHT
	var soft := look == "soft"
	for part: Array in parts:
		var box: AABB = part[0]
		if box.end.y - ground_y >= CAST_HEIGHT and not tiny:
			var caster := [Vector2(box.get_center().x, box.get_center().z), Vector2(box.size.x, box.size.z) * 0.5, maxf(box.position.y, ground_y), box.end.y, fill(part[1], part[2], box)]
			if open_ring(part[1]): caster.append(_hoop_of((part[1] as Mesh).get_aabb(), part[2]))
			casters.append(caster)
		if box.position.y > ground_y + BAND or box.end.y < ground_y: continue
		var foot := _foot(part[1], part[2])
		if (foot[1] as Vector2).x < 0.0025 or (foot[1] as Vector2).y < 0.0025: continue
		result.append([foot[0], foot[1], ground_y, 1.0 if soft else foot[2], foot[3], 1.0, not soft])
	if tiny and not result.is_empty(): result = [_tiny_foot(result, ground_y)]
	# The biggest shadow first (a tall post before a low wide plinth, so an
	# arch's shadow keeps its legs); equal ones by where they stand, so the
	# same few win whatever order the parts were found in.
	var ranked := casters.map(func(caster: Array) -> Array: return [[-_q(_cast_size(caster)), _q((caster[0] as Vector2).x), _q((caster[0] as Vector2).y), _q(float(caster[3]))], caster])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return _before(a[0], b[0]))
	return [result, ranked.slice(0, CASTS_MOST).map(func(each: Array) -> Array: return each[1])]

## root's changing parts where they stand now, at rest: [feet, casters] in its
## space, measured once until it plays again (set_playing()). A hidden part
## has none, and none wears the grass.
static func _settled(root: Node3D) -> Array:
	if root.has_meta(SETTLED_META): return root.get_meta(SETTLED_META)
	var movers: Dictionary = root.get_meta(MOVERS_META, {})
	var parts: Array = []
	var from_root := root.global_transform.affine_inverse()
	for mover: Variant in movers.get("movers", []):
		if not is_instance_valid(mover) or not (mover as Node3D).is_visible_in_tree(): continue
		var to_root := from_root * (mover as Node3D).global_transform
		for part: Array in (mover as Node3D).get_meta(MOVER_META).parts:
			var xform := to_root * (part[2] as Transform3D)
			parts.append([xform * (part[1] as Mesh).get_aabb(), part[1], xform])
	var settled := [[], []] if parts.is_empty() else _measure(parts, float(movers.get("ground", 0.0)), str(root.get_meta(LOOK_META, "")))
	# A part that comes and goes wears no grass.
	for foot: Array in settled[0]: foot[6] = false
	root.set_meta(SETTLED_META, settled)
	return settled

## How much of its box a caster's silhouette fills, as the sun's shadow of it
## is dark (0.2..1): a solid part, a post or a crate or a ball, fills it (1),
## an open one (a net, a lattice) lets the sun through and casts a lighter
## shade, never a solid block. Only a flat part is judged: its silhouette seen
## face on along its thinner horizontal side: the area its triangles cover facing one way, over the
## box's face, snapped to 1/16 so every machine agrees.
static func fill(mesh: Mesh, xform: Transform3D, box: AABB, flat: float = FILL_FLAT) -> float:
	if mesh is PrimitiveMesh: return 1.0
	var along_x := box.size.x <= box.size.z
	if minf(box.size.x, box.size.z) > maxf(box.size.x, box.size.z) * flat: return 1.0
	var face := (box.size.z if along_x else box.size.x) * box.size.y
	if face < 0.0001: return 1.0
	var points := mesh.get_faces()
	var found := 1.0
	if points.size() <= FILL_FACES * 3:
		var front := 0.0
		var back := 0.0
		for index in range(0, points.size(), 3):
			var a := xform * points[index]
			var b := xform * points[index + 1]
			var c := xform * points[index + 2]
			var area := ((b.z - a.z) * (c.y - a.y) - (c.z - a.z) * (b.y - a.y)) * 0.5 if along_x else ((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) * 0.5
			if area > 0.0: front += area
			else: back -= area
		var share := minf(maxf(front, back) / face, 1.0)
		found = 1.0 if share >= FILL_SOLID else maxf(share / FILL_SOLID, FILL_LEAST)
		found = floorf(found * 16.0 + 0.5) / 16.0
	return found

## How big a caster's sun shadow is: its longer side by its height.
static func _cast_size(caster: Array) -> float:
	return maxf((caster[1] as Vector2).x, (caster[1] as Vector2).y) * (float(caster[3]) - float(caster[2]))

## Tiny dressing's one faint round foot: under the middle of its feet,
## TINY_SHARE of their outline across, wearing no grass.
static func _tiny_foot(feet_list: Array, ground_y: float) -> Array:
	var outline := Rect2()
	for index in range(feet_list.size()):
		var foot: Array = feet_list[index]
		var across: Vector2 = foot[4]
		var half: Vector2 = foot[1]
		var spread := Vector2(absf(across.x) * half.x + absf(across.y) * half.y, absf(across.y) * half.x + absf(across.x) * half.y)
		var rect := Rect2((foot[0] as Vector2) - spread, spread * 2.0)
		outline = rect if index == 0 else outline.merge(rect)
	return [outline.get_center(), outline.size * 0.5 * TINY_SHARE, ground_y, 1.0, Vector2.RIGHT, TINY_STRENGTH, false]

## The solid meshes under node, past any kept, changing or hidden part or
## another marked root, each as [box in root's space, mesh, transform in root's
## space]; the changing parts met on the way (shown or not) go in `movers`.
static func _parts(node: Node, to_root: Transform3D, kept: Dictionary, parts: Array, movers: Array[Node3D] = []) -> void:
	for child: Node in node.get_children():
		if not child is Node3D or kept.has(child.get_instance_id()) or child.is_in_group(GROUP) or child.is_in_group(GROUND_GROUP): continue
		if child.has_meta(CHANGES_META):
			movers.append(child as Node3D)
			continue
		if not (child as Node3D).visible: continue
		var xform := to_root * (child as Node3D).transform
		if child is MeshInstance3D and _solid(child as MeshInstance3D):
			var mesh := (child as MeshInstance3D).mesh
			parts.append([xform * mesh.get_aabb(), mesh, xform, child])
		_parts(child, xform, kept, parts, movers)

## A mesh's foot in root space: [centre, half, round, across (unit)]. Its
## bottom's outline (bottom()) turned with it; a tilted part keeps its box's.
static func _foot(mesh: Mesh, xform: Transform3D) -> Array:
	var bottom := bottom(mesh)
	var rect: Rect2 = bottom[0]
	var across := Vector3(xform.basis.x.x, 0, xform.basis.x.z)
	var deep := Vector3(xform.basis.z.x, 0, xform.basis.z.z)
	var upright := absf(xform.basis.x.y) < LEAN * xform.basis.x.length() and absf(xform.basis.z.y) < LEAN * xform.basis.z.length()
	if not upright:
		var box := xform * mesh.get_aabb()
		return [Vector2(box.get_center().x, box.get_center().z), Vector2(box.size.x, box.size.z) * 0.5, minf(float(bottom[1]), 0.5), Vector2.RIGHT]
	var centre := xform * Vector3(rect.get_center().x, mesh.get_aabb().position.y, rect.get_center().y)
	return [Vector2(centre.x, centre.z), rect.size * 0.5 * Vector2(across.length(), deep.length()), bottom[1], _unit(Vector2(across.x, across.z))]

## v made unit, or the x axis for none.
static func _unit(v: Vector2) -> Vector2:
	return v / v.length() if v.length() > 0.000001 else Vector2.RIGHT

## A length in whole 1/SNAP metres.
static func _q(value: float) -> int:
	return roundi(value * SNAP)

static func _snapped(value: float) -> float:
	return roundi(value * SNAP) / SNAP

static func _snapped2(value: Vector2) -> Vector2:
	return Vector2(_snapped(value.x), _snapped(value.y))

## Whether key a (whole numbers) sorts before key b.
static func _before(a: Array, b: Array) -> bool:
	for index in range(a.size()):
		if a[index] != b[index]: return a[index] < b[index]
	return false

## The instance ids of what root's world keeps whole because it moves (its
## _static_keep(), as its fold leaves out), for measuring feet without a fold.
static func _kept_by(world: Node) -> Dictionary:
	var ids: Dictionary = {}
	if world == null or not world.has_method("_static_keep"): return ids
	for node: Variant in world.call("_static_keep"):
		if is_instance_valid(node) and node is Node: ids[(node as Node).get_instance_id()] = true
	return ids

## A mesh's bottom outline in its own space: [Rect2 (x, z), round 0..1].
## Primitives by their shape; a model by its vertices near its lowest point
## (round when they keep off the corners of their box), read once.
static func bottom(mesh: Mesh) -> Array:
	var box := mesh.get_aabb()
	var whole := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	if mesh is CylinderMesh:
		var radius := maxf((mesh as CylinderMesh).bottom_radius, 0.01)
		return [Rect2(-radius, -radius, radius * 2.0, radius * 2.0), 1.0]
	if mesh is SphereMesh or mesh is CapsuleMesh: return [whole.grow_individual(-whole.size.x * 0.2, -whole.size.y * 0.2, -whole.size.x * 0.2, -whole.size.y * 0.2), 1.0]
	if mesh is TorusMesh: return [whole, 1.0]
	if mesh is PrimitiveMesh: return [whole, 0.3]
	var id := mesh.get_instance_id()
	if _bottoms.has(id): return _bottoms[id]
	if _bottoms.is_empty(): SessionRelease.on_exit(_release)
	var low := _low_points(mesh, box.position.y + maxf(box.size.y * 0.05, 0.01))
	var found := [whole, 0.3]
	if low.size() < 3:
		# A rounded underside: it rests on a round spot, the outline a little
		# way up it (ROUNDED_BAND), never its whole box.
		low = _low_points(mesh, box.position.y + box.size.y * ROUNDED_BAND)
		if low.size() >= 3:
			var spot := Rect2(low[0], Vector2.ZERO)
			for point: Vector2 in low: spot = spot.expand(point)
			found = [spot, 1.0]
	else:
		var rect := Rect2(low[0], Vector2.ZERO)
		for point: Vector2 in low: rect = rect.expand(point)
		var half := rect.size * 0.5
		# A square's lowest vertices reach its corners; a round base's keep
		# about 0.71 of the way off them.
		var cornered := 0.0
		if half.x > 0.001 and half.y > 0.001:
			for point: Vector2 in low:
				var off := (point - rect.get_center()).abs() / half
				cornered = maxf(cornered, minf(off.x, off.y))
		found = [rect, clampf((1.0 - cornered) / 0.29, 0.0, 1.0)]
	_bottoms[id] = found
	return found

## A mesh's vertices no higher than `band`, flat (x, z).
static func _low_points(mesh: Mesh, band: float) -> Array[Vector2]:
	var low: Array[Vector2] = []
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if point.y <= band: low.append(Vector2(point.x, point.z))
	return low

## A mesh that stands on the ground, drawn solid: every look it draws with
## opaque, not a glow, a pool of light, a see-through veil (an unearned
## keepsake's outline) or a part drawn with no shadow of its own. A mesh fading
## through kit/fade.gd draws with an alpha look, so it is not solid. A mesh the
## cutaway fades for now (kit/cutaway.gd) is still there: it counts.
static func _solid(mesh: MeshInstance3D) -> bool:
	if mesh.mesh == null: return false
	if mesh.get_meta("cutaway", false): return true
	if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: return false
	if mesh.material_override != null: return _opaque(mesh.material_override)
	for surface in range(mesh.mesh.get_surface_count()):
		var look := mesh.get_surface_override_material(surface)
		if look == null: look = mesh.mesh.surface_get_material(surface)
		if look != null and not _opaque(look): return false
	return true

## A look drawn solid: an opaque base material that does not glow.
static func _opaque(look: Material) -> bool:
	if not look is BaseMaterial3D: return false
	var base := look as BaseMaterial3D
	return base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not (base.emission_enabled and base.emission_energy_multiplier > 1.5)

## The one live shadow material, shared by every world.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.render_priority = ORDER
		_material.set_shader_parameter("tint", Vector3(TINT.r, TINT.g, TINT.b))
		SessionRelease.on_exit(_release)
	return _material

## `look` (a single_material) casts a pip's sun shadow too from now on: its
## quad reaches PIP_CAST_QUAD metres past the contact shadow's.
static func sunlit(look: ShaderMaterial) -> ShaderMaterial:
	if not _sunlit.has(look):
		_sunlit.append(look)
		_light(look)
	return look

static func _light(look: ShaderMaterial) -> void:
	var fall := Vector2(_pip_sun.x, _pip_sun.z) * PIP_CAST_RISE
	look.set_shader_parameter("sun_cast", Vector4(fall.x, fall.y, PIP_CAST_RADIUS, PIP_CAST_SOFT))
	look.set_shader_parameter("sun_strength", PIP_CAST_STRENGTH if fall != Vector2.ZERO else 0.0)

## How far along the floor a height's sun shadow slides, per metre.
static func pip_slide() -> Vector3:
	return _pip_sun

## Turns every pip's sun shadow along `offset` (the floor offset per metre of
## height; zero for none).
static func _light_pips(offset: Vector3) -> void:
	if offset == _pip_sun: return
	_pip_sun = offset
	for look: ShaderMaterial in _sunlit: _light(look)

## A single shadow's look in metres (a pip's): half sizes, fade, roundness;
## one material per shape, shared.
static func single_material(half: Vector2, fade: float, round: float) -> ShaderMaterial:
	var key := Vector4(half.x, half.y, fade, round)
	if not _singles.has(key):
		var look := ShaderMaterial.new()
		look.shader = SHADER
		look.render_priority = ORDER
		look.set_shader_parameter("tint", Vector3(TINT.r, TINT.g, TINT.b))
		look.set_shader_parameter("from_instance", false)
		look.set_shader_parameter("shape", key)
		_singles[key] = look
		SessionRelease.on_exit(_release)
	return _singles[key]

## A flat quad `radius` metres from its middle to each side, shared.
static func pip_quad(radius: float) -> PlaneMesh:
	if not _quads.has(radius):
		var quad := PlaneMesh.new()
		quad.size = Vector2.ONE * radius * 2.0
		_quads[radius] = quad
		SessionRelease.on_exit(_release)
	return _quads[radius]

static func _unit_quad() -> PlaneMesh:
	return pip_quad(1.0)

static func _release() -> void:
	_material = null
	_singles.clear()
	_sunlit.clear()
	_quads.clear()
	_bottoms.clear()

## How far a footprint of `half` fades out past its edge.
static func fade_for(half: Vector2) -> float:
	return clampf(minf(half.x, half.y) * FADE_SHARE, FADE_RANGE.x, FADE_RANGE.y)

## How far grass wears round a footprint of `half`.
static func worn_for(half: Vector2) -> float:
	return minf(WORN_RANGE.x + minf(half.x, half.y) * WORN_SHARE, WORN_RANGE.y)

# --- Baking a floor -------------------------------------------------------------

## Bakes `feet` ([[centre, half, round, across (unit), strength, wears grass]]
## in the ground's space; the last two default to 1 and true)
## and `casts` ([[centre, along (unit), half, soft]]) into an RGB image over
## `rect` (see ground_shade.gdshader). Returns {image, tiles: [Rect2]} or {}
## when nothing shows. Every input is snapped first (SNAP), and the stamps
## keep the darkest, so the image is the same on any platform, in any order.
## `pieces`: the rectangles of rect the floor is drawn as (all of it when
## empty); its tiles are drawn only over them.
static func bake(rect: Rect2, feet_list: Array, casts: Array, worn: bool, pieces: Array = []) -> Dictionary:
	var size := _texels(rect)
	var data := PackedByteArray()
	data.resize(size.x * size.y * 3)
	var records := _records(feet_list, casts, worn)
	var boxes: Array[Rect2i] = []
	for record: Array in records: boxes.append(_stamp(data, size, rect, record))
	return _baked_image(rect, pieces, size, data, records, boxes)

## bake() again from `before` (a bake() or patch() of the same floor with what
## stood on it then): only the texels round the stamps that came or went are
## cleared and stamped again, by every stamp that reaches them, so every
## texel and tile is what bake() would make, for a few stamps' work. With
## nothing baked before, or more than PATCH_SHARE of the floor changed, it
## bakes whole. The result also gives "stamped": the stamps it drew.
static func patch(rect: Rect2, before: Dictionary, feet_list: Array, casts: Array, worn: bool, pieces: Array = []) -> Dictionary:
	var size := _texels(rect)
	var records := _records(feet_list, casts, worn)
	if not before.has("image") or (before.image as Image).get_size() != size: return _whole(rect, feet_list, casts, worn, pieces, records.size())
	# The stamps that came or went, by value (snapped, so exact).
	var left: Dictionary = {}
	for record: Array in before.records: left[record] = int(left.get(record, 0)) + 1
	var changed: Array = []
	for record: Array in records:
		if int(left.get(record, 0)) > 0: left[record] = int(left[record]) - 1
		else: changed.append(record)
	for record: Array in left:
		for count in range(int(left[record])): changed.append(record)
	if changed.is_empty(): return before.merged({"records": records, "stamped": 0}, true)
	var region := Rect2i(0, 0, -1, -1)
	for record: Array in changed:
		var box := _stamp_box(size, rect, record)
		if box.size.x >= 0: region = box if region.size.x < 0 else region.merge(box)
	if region.size.x >= 0 and (region.size.x + 1) * (region.size.y + 1) > size.x * size.y * PATCH_SHARE: return _whole(rect, feet_list, casts, worn, pieces, records.size())
	var cleared := (before.image as Image).duplicate() as Image
	if region.size.x >= 0: cleared.fill_rect(Rect2i(region.position, region.size + Vector2i.ONE), Color.BLACK)
	var data := cleared.get_data()
	var boxes: Array[Rect2i] = []
	var stamped := 0
	for record: Array in records: boxes.append(_stamp_box(size, rect, record))
	if region.size.x >= 0:
		for index in range(records.size()):
			if _meets(boxes[index], region):
				_stamp(data, size, rect, records[index], region)
				stamped += 1
	var baked := _baked_image(rect, pieces, size, data, records, boxes)
	return baked if baked.is_empty() else baked.merged({"stamped": stamped})

## bake(), saying it drew `stamps`; {} when nothing shows.
static func _whole(rect: Rect2, feet_list: Array, casts: Array, worn: bool, pieces: Array, stamps: int) -> Dictionary:
	var baked := bake(rect, feet_list, casts, worn, pieces)
	return baked if baked.is_empty() else baked.merged({"stamped": stamps})

## A floor's size in texels.
static func _texels(rect: Rect2) -> Vector2i:
	return Vector2i(maxi(1, ceili(rect.size.x / TEXEL)), maxi(1, ceili(rect.size.y / TEXEL)))

## The stamps `feet_list` and `casts` make on a floor, every input snapped
## (SNAP): [centre, across (unit), half, corner, fade, reach, worn, strength]
## for _stamp().
static func _records(feet_list: Array, casts: Array, worn: bool) -> Array:
	var records: Array = []
	for foot: Array in feet_list:
		var half := _snapped2(foot[1])
		var fade := fade_for(half)
		var wears := worn and (bool(foot[5]) if foot.size() > 5 else true)
		records.append([_snapped2(foot[0]), _snapped2(foot[3]), half, _snapped(float(foot[2])) * minf(half.x, half.y), fade, worn_for(half) if wears else fade, 0 if wears else -1, _strength(foot, 4)])
	for cast: Array in casts:
		var cast_half := _snapped2(cast[2])
		var soft := _snapped(float(cast[3]))
		records.append([_snapped2(cast[0]), _snapped2(cast[1]), cast_half, minf(cast_half.x, cast_half.y), soft, soft, -2, _strength(cast, 4)])
	return records

## A baked floor's image and the tiles its stamps' boxes touch: {image, tiles,
## records}, or {} when nothing shows.
static func _baked_image(rect: Rect2, pieces: Array, size: Vector2i, data: PackedByteArray, records: Array, boxes: Array[Rect2i]) -> Dictionary:
	var per_tile := maxi(1, roundi(TILE / TEXEL))
	var tiles_across := ceili(float(size.x) / per_tile)
	var marked: Dictionary = {}
	for box: Rect2i in boxes: _mark_tiles(box, per_tile, tiles_across, marked)
	if marked.is_empty(): return {}
	var tiles: Array[Rect2] = []
	for key: int in marked:
		var tile := Rect2(rect.position + Vector2(key % tiles_across, key / tiles_across) * per_tile * TEXEL, Vector2.ONE * per_tile * TEXEL)
		for piece: Rect2 in (pieces if not pieces.is_empty() else [rect]):
			var part := tile.intersection(piece.intersection(rect))
			if part.has_area(): tiles.append(part)
	if tiles.is_empty(): return {}
	tiles.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y or (a.position.y == b.position.y and a.position.x < b.position.x))
	return {"image": Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, data), "tiles": tiles, "records": records}

## Whether two texel boxes (their end texels inside them) share a texel.
static func _meets(a: Rect2i, b: Rect2i) -> bool:
	return a.size.x >= 0 and b.size.x >= 0 and a.position.x <= b.end.x and b.position.x <= a.end.x and a.position.y <= b.end.y and b.position.y <= a.end.y

## The texels a stamp (_records()) reaches on a floor of `size` over `rect`,
## its last texel at its end (a negative size when it lies off the floor).
static func _stamp_box(size: Vector2i, rect: Rect2, record: Array) -> Rect2i:
	var centre: Vector2 = record[0]
	var across: Vector2 = record[1]
	var half: Vector2 = record[2]
	var deep := Vector2(-across.y, across.x)
	var outer := half + Vector2.ONE * maxf(float(record[4]), float(record[5]))
	var spread := Vector2(absf(across.x) * outer.x + absf(deep.x) * outer.y, absf(across.y) * outer.x + absf(deep.y) * outer.y)
	var from := Vector2i(floori((centre.x - spread.x - rect.position.x) / TEXEL), floori((centre.y - spread.y - rect.position.y) / TEXEL))
	var to := Vector2i(ceili((centre.x + spread.x - rect.position.x) / TEXEL), ceili((centre.y + spread.y - rect.position.y) / TEXEL))
	if to.x < 0 or to.y < 0 or from.x >= size.x or from.y >= size.y: return Rect2i(0, 0, -1, -1)
	from = from.clamp(Vector2i.ZERO, size - Vector2i.ONE)
	to = to.clamp(Vector2i.ZERO, size - Vector2i.ONE)
	return Rect2i(from, to - from)

## Stamps one soft rounded box (a _records() stamp: centre, its across axis
## (unit), half size, corner radius, how far its own channel fades out past it
## and how far the worn channel does, worn, strength) into data, keeping the
## darker of what is there and what it adds, only inside `clip` when it has
## one. `worn`: 0 also writes the worn channel, -1 only the contact channel,
## -2 the sun's (b) channel alone. `strength` scales how dark its own channel
## gets. Returns the texel box it reaches (_stamp_box()).
static func _stamp(data: PackedByteArray, size: Vector2i, rect: Rect2, record: Array, clip: Rect2i = Rect2i(0, 0, -1, -1)) -> Rect2i:
	var box := _stamp_box(size, rect, record)
	if box.size.x < 0 or (clip.size.x >= 0 and not _meets(box, clip)): return box
	var centre: Vector2 = record[0]
	var across: Vector2 = record[1]
	var half: Vector2 = record[2]
	var corner: float = record[3]
	var fade: float = record[4]
	var reach: float = record[5]
	var worn: int = record[6]
	var strength: float = record[7]
	var width := size.x
	var deep := Vector2(-across.y, across.x)
	var from := box.position
	var to := box.end
	if clip.size.x >= 0:
		from = from.max(clip.position)
		to = to.min(clip.end)
	corner = minf(corner, minf(half.x, half.y))
	var inner := (half - Vector2.ONE * corner).max(Vector2.ZERO)
	var channel := 2 if worn == -2 else 0
	for j in range(from.y, to.y + 1):
		var z := rect.position.y + (j + 0.5) * TEXEL - centre.y
		var row := j * width
		for i in range(from.x, to.x + 1):
			var x := rect.position.x + (i + 0.5) * TEXEL - centre.x
			var u := absf(x * across.x + z * across.y) - inner.x
			var v := absf(x * deep.x + z * deep.y) - inner.y
			var outside := Vector2(maxf(u, 0.0), maxf(v, 0.0)).length() + minf(maxf(u, v), 0.0) - corner
			if outside >= reach and outside >= fade: continue
			var at := (row + i) * 3
			var shade := clampf(1.0 - outside / fade, 0.0, 1.0)
			if shade > 0.0:
				var level := int(shade * shade * (3.0 - 2.0 * shade) * 255.0 * strength)
				if level > data[at + channel]: data[at + channel] = level
			if worn == 0:
				var wear := clampf(1.0 - outside / reach, 0.0, 1.0)
				var level := int(wear * wear * (3.0 - 2.0 * wear) * 255.0)
				if level > data[at + 1]: data[at + 1] = level
	return box

static func _mark_tiles(box: Rect2i, per_tile: int, across: int, marked: Dictionary) -> void:
	if box.size.x < 0: return
	for tz in range(box.position.y / per_tile, box.end.y / per_tile + 1):
		for tx in range(box.position.x / per_tile, box.end.x / per_tile + 1):
			if tx < across: marked[tz * across + tx] = true

## The flat overlay over a baked floor's `tiles` (in the ground's space,
## SHADE_TOP over it), its UVs over `rect`.
static func overlay_mesh(rect: Rect2, tiles: Array[Rect2]) -> ArrayMesh:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	for tile: Rect2 in tiles:
		var corners := [tile.position, Vector2(tile.end.x, tile.position.y), tile.end, Vector2(tile.position.x, tile.end.y)]
		for index: int in [0, 1, 2, 0, 2, 3]:
			var at: Vector2 = corners[index]
			points.append(Vector3(at.x, SHADE_TOP, at.y))
			uvs.append((at - rect.position) / (Vector2(ceili(rect.size.x / TEXEL), ceili(rect.size.y / TEXEL)) * TEXEL))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# --- The layer -----------------------------------------------------------------

## Microseconds the last bake of this world took, all floors (for the probe).
var bake_usec := 0
var _draw: MultiMeshInstance3D
## Per rope node [node, its transform as last drawn], and the ropes' shadow
## pieces drawn (last in the live MultiMesh): [transform, custom data, strength].
var _ropes: Array = []
## Per raised() node [node, its transform as last cast, its casts per floor, its parts],
## and all their casts per floor (none on Low).
var _raised: Array = []
## What every raised node's casts were worked out for: [the floors (_stood), the sun, whether the quality casts], [] once
## they differ from node to node.
var _cast_for: Array = []
## Those of _raised still to be cast after a gather (_cast_some).
var _to_cast: Array = []
var _raised_on: Dictionary = {}
var _rope_placed: Array = []
var _quality := GraphicsPolicy.DEFAULT_QUALITY
var _members := -1
var _grounds_seen := -1
var _touched := -1
var _dirty := true
## Per live shadow (its instance index): [root, foot, root transform seen in
## the layer's space, the ground it rests on, what was drawn: {transform,
## strength, half}, what a character's foot is on (WALKS_META), [] for the rest].
var _shown: Array = []
## Those of a character (its feet and its own shadow), followed every frame.
var _walkers: Array[int] = []
## Per still root baked: [root, its ground, its transform in the ground's
## space last seen].
var _still: Array = []
## Per playing part drawn live (after the live shadows in the MultiMesh):
## {part, box (its MOVER_META box), ground (its floor's height in the layer's
## space), sun (the floor offset per metre of height, x and z in the layer's
## space; zero without the sun's shadows), seen, strength (its fade), drawn:
## {transform, strength, half}}.
var _movers: Array[Dictionary] = []
## Per still root with changing parts, in the gather's order (_mover_entry()).
var _mover_roots: Array[Dictionary] = []
## The visible floors in their fixed order, and the sun's floor offset, as
## the last gather found them.
var _grounds: Array[Node3D] = []
var _sun := Vector3.ZERO
var _played := -1
## Per ground node: {key (what the floor is), tiles (drawn now), "still" and
## "moving" (its two textures, KINDS): {signature, bake (what bake() or
## patch() gave, to patch next time)}}.
var _baked: Dictionary = {}
## Grounds waiting to bake, in a fixed order: [ground, feet, casts, signature].
var _to_bake: Array = []
var _poll := 0
## Live shadow index -> frames left watching it every frame.
var _hot: Dictionary = {}
## Still index -> frames left watching it.
var _hot_still: Dictionary = {}

func _init() -> void:
	name = NODE_NAME

func _ready() -> void:
	_draw = MultiMeshInstance3D.new()
	_draw.name = "Shadows"
	_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_draw.material_override = material()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.use_colors = true
	many.mesh = _unit_quad()
	_draw.multimesh = many
	add_child(_draw)
	set_quality(_quality)

## Every shadow on every quality; Low a little lighter, without grass detail
## or the sun's shadows (baked again when that changes).
func set_quality(quality: String) -> void:
	var casts := GraphicsPolicy.cast_shadows(_quality)
	_quality = GraphicsPolicy.normalize(quality)
	if casts != GraphicsPolicy.cast_shadows(_quality):
		for ground: Variant in _baked:
			for kind: String in KINDS:
				if (_baked[ground] as Dictionary).has(kind): _baked[ground][kind].signature = 0
		_dirty = true
	if _draw == null: return
	# On the shared material (quality is one setting for every world), never
	# per instance (contact_shadow.gdshader says why).
	(_draw.material_override as ShaderMaterial).set_shader_parameter("shadow_strength", GraphicsPolicy.contact_shadow_strength(_quality))
	for ground: Variant in _baked:
		if is_instance_valid(ground): _shade_quality(ground as Node3D)

## A floor's overlay in this quality's look, whether or not it holds shade.
func _shade_quality(ground: Node3D) -> void:
	var overlay := overlay_of(ground)
	if overlay == null: return
	var look := overlay.material_override as ShaderMaterial
	var detail := GraphicsPolicy.ground_detail(_quality)
	var strength := 0.62 * GraphicsPolicy.contact_shadow_strength(_quality) / GraphicsPolicy.contact_shadow_strength("balanced")
	if look.get_shader_parameter("detail") != detail: look.set_shader_parameter("detail", detail)
	if look.get_shader_parameter("contact_strength") != strength: look.set_shader_parameter("contact_strength", strength)

## How many live shadows the layer draws now.
func shown() -> int:
	return _shown.size()

## Live shadow `index` as drawn: {root, transform (in the layer's space),
## strength (1 resting, fading as it is lifted), half (its footprint's half
## size), on (a character: what its foot is on, WALKS_META)}.
func shadow(index: int) -> Dictionary:
	return (_shown[index][4] as Dictionary).merged({"root": _shown[index][0], "on": _shown[index][5]})

## The live shadows drawn under root, by index.
func shadows_of(root: Node3D) -> Array[int]:
	var found: Array[int] = []
	for index in range(_shown.size()):
		if _shown[index][0] == root: found.append(index)
	return found

## The playing parts' live shadows as drawn: [{part, transform (in the
## layer's space), strength, half}].
func part_shadows() -> Array:
	var found: Array = []
	for mover: Dictionary in _movers: found.append((mover.drawn as Dictionary).merged({"part": mover.part}))
	return found

## The roots baked into a floor, each with its ground: [[root, ground]].
func baked_roots() -> Array:
	var found: Array = []
	for still: Array in _still: found.append([still[0], still[1]])
	return found

## The floors drawn with an overlay now, each {ground, overlay, image (what
## stands still, or null), moving (changing parts at rest, or null)}.
func overlays() -> Array:
	var found: Array = []
	for ground: Variant in _baked:
		if not is_instance_valid(ground): continue
		var images := {}
		for kind: String in KINDS: images[kind] = _baked[ground].get(kind, {}).get("bake", {}).get("image")
		if images.still != null or images.moving != null: found.append({"ground": ground, "overlay": overlay_of(ground as Node3D), "image": images.still, "moving": images.moving})
	return found

## Whether every floor waiting to bake has baked.
func settled() -> bool:
	return not _dirty and _to_cast.is_empty() and _to_bake.is_empty()

func _process(delta: float) -> void:
	refresh(delta)

## Gathers again when something marked came, went, showed, hid or was
## touched, then bakes what changed; otherwise follows whatever moved, and
## every playing part `step` seconds on.
func refresh(step: float = 0.0) -> void:
	if _draw == null or not is_inside_tree(): return
	var members := get_tree().get_node_count_in_group(GROUP) + get_tree().get_node_count_in_group(ROPE_GROUP) + get_tree().get_node_count_in_group(RAISED_GROUP)
	var grounds := get_tree().get_node_count_in_group(GROUND_GROUP)
	# Something started or stopped playing: what stands raised is cast where it
	# is now, however little it moved since the last cast.
	var played := _plays != _played
	if _dirty or members != _members or grounds != _grounds_seen or _touches != _touched:
		_gather(members, grounds)
	else:
		if _plays != _played: _replay()
		_follow()
	if not _movers.is_empty(): _follow_parts(step)
	_follow_ropes()
	_follow_raised(played)
	if not _to_cast.is_empty(): _cast_some()
	if not _to_bake.is_empty(): _bake_some()

func _on_member_shown() -> void:
	_dirty = true

func _gather(members: int, grounds_count: int) -> void:
	_dirty = false
	_members = members
	_grounds_seen = grounds_count
	_touched = _touches
	_played = _plays
	_hot.clear()
	_hot_still.clear()
	_poll = 0
	var world := get_parent()
	var grounds: Array[Node3D] = []
	for found: Node in get_tree().get_nodes_in_group(GROUND_GROUP):
		if world.is_ancestor_of(found):
			var ground := found as Node3D
			if not ground.visibility_changed.is_connected(_on_member_shown): ground.visibility_changed.connect(_on_member_shown)
			if ground.is_visible_in_tree(): grounds.append(ground)
	# In a fixed order (where each floor lies), never the order they were made.
	var ground_keys: Dictionary = {}
	for ground: Node3D in grounds:
		var rect: Rect2 = ground.get_meta(GROUND_RECT_META)
		var at := ground.global_position
		ground_keys[ground] = [_q(at.y), _q(at.x + rect.position.x), _q(at.z + rect.position.y), _q(rect.size.x), _q(rect.size.y)]
	grounds.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _before(ground_keys[a], ground_keys[b]))
	# Feet not measured yet are measured past what the world keeps whole, as
	# its fold measures them (static_batch.gd start()).
	var kept: Variant = null
	var on_ground: Dictionary = {}
	# Per floor: what stands still on it (feet, casts, what each is).
	for ground: Node3D in grounds: on_ground[ground] = [[], [], []]
	var live: Array = []
	var still: Array = []
	var sun := _sun_offset()
	_grounds = grounds
	_sun = sun
	_light_pips(sun if GraphicsPolicy.cast_shadows(_quality) else Vector3.ZERO)
	_mover_roots.clear()
	for found: Node in get_tree().get_nodes_in_group(GROUP):
		if not world.is_ancestor_of(found): continue
		var root := found as Node3D
		if not root.visibility_changed.is_connected(_on_member_shown): root.visibility_changed.connect(_on_member_shown)
		if not root.is_visible_in_tree() or root.has_meta(OFF_META): continue
		if not root.has_meta(FEET_META) and kept == null: kept = _kept_by(world)
		var its_feet := feet(root, kept if kept != null else {})
		if root.has_meta(LIVE_META):
			var first := live.size()
			var on: Array = root.get_meta(WALKS_META, [])
			for foot: Array in its_feet: live.append([root, foot, (foot[1] as Vector2).x * (foot[1] as Vector2).y, on[live.size() - first] if not on.is_empty() else []])
			var cast := _character_cast(root) if GraphicsPolicy.cast_shadows(_quality) and sun != Vector3.ZERO else []
			if not cast.is_empty(): live.append([root, cast, (cast[1] as Vector2).x * (cast[1] as Vector2).y, []])
			continue
		var stood: Node3D = null
		var off: Array = []
		for foot: Array in its_feet:
			var ground := _ground_for(root, foot, grounds)
			if ground == null:
				off.append([root, foot, (foot[1] as Vector2).x * (foot[1] as Vector2).y, []])
				continue
			var to_ground := ground.global_transform.affine_inverse() * root.global_transform
			(on_ground[ground][0] as Array).append(_ground_foot(foot, to_ground))
			(on_ground[ground][2] as Array).append([root.get_instance_id(), to_ground, foot])
			if stood == null: stood = ground
		# All of it moves (no feet of its own): it stands on the floor it is over.
		if its_feet.is_empty() and not (root.get_meta(MOVERS_META, {}).get("movers", []) as Array).is_empty(): stood = _floor_at(root.global_position, grounds)
		# Standing on no floor top at all (a ledge no builder registers), it
		# gets quads; feet past the edge of the floor it stands on (a jetty
		# over the water) get nothing.
		if stood == null:
			live.append_array(off)
			continue
		var to_stood := stood.global_transform.affine_inverse() * root.global_transform
		if not (root.get_meta(MOVERS_META, {}).get("movers", []) as Array).is_empty(): _mover_roots.append(_mover_entry(root, stood))
		for caster: Array in root.get_meta(CASTERS_META, []):
			(on_ground[stood][1] as Array).append_array(_casts(caster, to_stood, (stood.global_transform.basis.inverse() * sun)))
		still.append([root, stood, to_stood])
	_still = still
	_gather_posts(world, grounds, on_ground, sun)
	# Bake only the floors whose feet changed; a floor that went or hid is
	# emptied (its overlay stays with it, holding nothing).
	for ground: Variant in _baked.keys():
		if not on_ground.has(ground):
			if is_instance_valid(ground): _clear(ground as Node3D)
			_baked.erase(ground)
	_to_bake.clear()
	# What stood raised and has not moved keeps its casts, while the floors, the sun and the quality are the same.
	var cast_for := [_stood(_grounds), _sun, GraphicsPolicy.cast_shadows(_quality)]
	var cast: Dictionary = {}
	if cast_for == _cast_for:
		for entry: Array in _raised:
			if is_instance_valid(entry[0]): cast[entry[0]] = entry
	_cast_for = cast_for
	_raised.clear()
	_to_cast.clear()
	for found: Node in get_tree().get_nodes_in_group(RAISED_GROUP):
		if not world.is_ancestor_of(found): continue
		var node := found as Node3D
		if not node.visibility_changed.is_connected(_on_member_shown): node.visibility_changed.connect(_on_member_shown)
		if not node.is_visible_in_tree(): continue
		var was: Array = cast.get(node, [])
		if not was.is_empty() and was[1] == node.global_transform and is_same(was[3], node.get_meta(RAISED_META)): _raised.append(was)
		else:
			_raised.append([node, node.global_transform, {}, null])
			_to_cast.append(_raised[-1])
	if _to_cast.is_empty(): _lay_raised()
	for ground: Node3D in grounds:
		_shade_quality(ground)
		var entry: Array = on_ground[ground]
		_queue(ground, "still", entry[0], entry[1], entry[2])
		if _to_cast.is_empty(): _queue_moving(ground)
	_place_live(live)
	_ropes.clear()
	for found: Node in get_tree().get_nodes_in_group(ROPE_GROUP):
		if not world.is_ancestor_of(found): continue
		var node := found as Node3D
		if not node.visibility_changed.is_connected(_on_member_shown): node.visibility_changed.connect(_on_member_shown)
		if node.is_visible_in_tree(): _ropes.append([node, node.global_transform])
	_place_ropes()

## Casts one raised node where it stood last (none on Low).
func _cast_raised(entry: Array, floors: Array) -> void:
	var casts := {}
	entry[3] = (entry[0] as Node3D).get_meta(RAISED_META)
	if GraphicsPolicy.cast_shadows(_quality) and _sun != Vector3.ZERO:
		for part: Dictionary in entry[3]: _raised_casts(part, entry[1], floors, _sun, casts)
	entry[2] = casts

## Casts the next few raised nodes a gather found new or moved; once all have, their floors' moving textures bake.
func _cast_some() -> void:
	var floors: Array = _cast_for[0] if not _cast_for.is_empty() else _stood(_grounds)
	for entry: Array in _to_cast.slice(0, RAISED_CASTS):
		if is_instance_valid(entry[0]): _cast_raised(entry, floors)
	_to_cast = _to_cast.slice(RAISED_CASTS)
	if not _to_cast.is_empty(): return
	_lay_raised()
	for ground: Node3D in _grounds: _queue_moving(ground)

## Every raised node's casts, per floor, in their order.
func _lay_raised() -> void:
	_raised_on = {}
	for entry: Array in _raised:
		for ground: Node3D in entry[2]:
			if not _raised_on.has(ground): _raised_on[ground] = []
			(_raised_on[ground] as Array).append_array(entry[2][ground])

## Once a raised node moved (a cage riding, a crank turning), its floors bake
## again round what changed.
func _follow_raised(exact: bool = false) -> void:
	var moved := false
	var floors: Array = []
	for entry: Array in _raised:
		if not is_instance_valid(entry[0]) or not (entry[0] as Node3D).is_inside_tree():
			_dirty = true
			return
		var now := (entry[0] as Node3D).global_transform
		var was: Transform3D = entry[1]
		if now == was or not exact and now.origin.distance_to(was.origin) < RAISED_MOVE and now.basis.x.distance_to(was.basis.x) < RAISED_TURN and now.basis.y.distance_to(was.basis.y) < RAISED_TURN and now.basis.z.distance_to(was.basis.z) < RAISED_TURN: continue
		entry[1] = now
		if floors.is_empty():
			floors = _stood(_grounds)
			if _cast_for.is_empty() or floors != _cast_for[0]: _cast_for = []
		_cast_raised(entry, floors)
		moved = true
	if not moved: return
	_lay_raised()
	for ground: Node3D in _grounds: _queue_moving(ground)

## Draws the ropes again once one moved (refresh()).
func _follow_ropes() -> void:
	var moved := false
	for entry: Array in _ropes:
		if not is_instance_valid(entry[0]) or not (entry[0] as Node3D).is_inside_tree():
			_dirty = true
			return
		var now := (entry[0] as Node3D).global_transform
		if now == entry[1]: continue
		entry[1] = now
		moved = true
	if moved: _place_ropes()

## Lays every rope's shadow: each piece of each run on the highest floor under
## its middle, slid along the sun as far as it hangs over it.
func _place_ropes() -> void:
	var placed: Array = []
	if GraphicsPolicy.cast_shadows(_quality):
		var to_layer := global_transform.affine_inverse()
		for entry: Array in _ropes:
			var at: Transform3D = entry[1]
			for run: PackedVector3Array in (entry[0] as Node3D).get_meta(ROPE_META, []):
				for index in range(run.size() - 1):
					var from := at * run[index]
					var to := at * run[index + 1]
					var pieces := maxi(1, ceili(Vector2(to.x - from.x, to.z - from.z).length() / ROPE_PIECE))
					for piece in range(pieces):
						var shade := _rope_piece(from.lerp(to, float(piece) / pieces), from.lerp(to, float(piece + 1) / pieces), to_layer)
						if not shade.is_empty(): placed.append(shade)
	var grown := placed.size() != _rope_placed.size()
	_rope_placed = placed
	# A new count empties the MultiMesh, so everything in it is drawn again.
	if grown: _place_parts()
	else: _write_ropes()

## Writes the ropes' pieces after the live shadows and the playing parts'.
func _write_ropes() -> void:
	var many := _draw.multimesh
	var first := _shown.size() + _movers.size()
	for index in range(_rope_placed.size()):
		many.set_instance_transform(first + index, _rope_placed[index][0])
		many.set_instance_custom_data(first + index, _rope_placed[index][1])
		many.set_instance_color(first + index, Color(1, 1, 1, _rope_placed[index][2]))

## One rope piece's shadow, [transform, custom data, strength]; [] over no floor.
func _rope_piece(near: Vector3, far: Vector3, to_layer: Transform3D) -> Array:
	var middle := (near + far) * 0.5
	var floor_y := -INF
	var spot := Vector3.ZERO
	for ground: Node3D in _grounds:
		var height := ground.global_position.y
		if height > middle.y or height <= floor_y: continue
		var slid := middle + _sun * (middle.y - height)
		var local := ground.global_transform.affine_inverse() * Vector3(slid.x, height, slid.z)
		if not holds(ground, Vector2(local.x, local.z)): continue
		floor_y = height
		spot = Vector3(slid.x, height, slid.z)
	if floor_y == -INF: return []
	var strength := ROPE_STRENGTH * clampf(1.0 - (middle.y - floor_y) / ROPE_FADE, 0.0, 1.0)
	var from := near + _sun * (near.y - floor_y)
	var to := far + _sun * (far.y - floor_y)
	var line := Vector2(to.x - from.x, to.z - from.z)
	if strength <= 0.0 or line.length() < 0.02: return []
	# Ends fade into the next piece's, so a run reads as one even line.
	var half := Vector2(maxf(line.length() * 0.5 - ROPE_SOFT * 0.5, 0.001), ROPE_HALF)
	var across := line.normalized()
	var outer := half + Vector2.ONE * ROPE_SOFT
	var placed := Transform3D(Basis(Vector3(across.x, 0, across.y), Vector3.UP, Vector3(-across.y, 0, across.x)) * Basis.from_scale(Vector3(outer.x, 1.0, outer.y)), to_layer * (spot + Vector3(0, SHADE_TOP, 0)))
	return [placed, Color(half.x, half.y, ROPE_SOFT, 0.5), strength]

## Adds every shown post (post()) to the floor under it.
func _gather_posts(world: Node, grounds: Array[Node3D], on_ground: Dictionary, sun: Vector3) -> void:
	for found: Node in get_tree().get_nodes_in_group(POST_GROUP):
		if not world.is_ancestor_of(found): continue
		var parent := found as Node3D
		if not parent.visibility_changed.is_connected(_on_member_shown): parent.visibility_changed.connect(_on_member_shown)
		if not parent.is_visible_in_tree(): continue
		var posts: Dictionary = parent.get_meta(POST_META)
		for at_local: Vector3 in posts:
			var at := parent.global_transform * at_local
			var ground := _floor_at(at, grounds)
			if ground == null: continue
			var local := ground.global_transform.affine_inverse() * at
			var size: Vector2 = posts[at_local]
			var half := Vector2.ONE * size.x
			var centre := Vector2(local.x, local.z)
			(on_ground[ground][0] as Array).append([centre, half, 1.0, Vector2.RIGHT, 1.0, true])
			(on_ground[ground][2] as Array).append([local, size])
			var cast := _cast([centre, half, 0.0, size.y, 1.0], Transform3D.IDENTITY, ground.global_transform.basis.inverse() * sun)
			if not cast.is_empty(): (on_ground[ground][1] as Array).append(cast)

## A character's sun shadow as a live foot (its eighth entry the height it
## falls from); [] for anything lower than CHARACTER_TALL.
static func _character_cast(root: Node3D) -> Array:
	var casters: Array = root.get_meta(CASTERS_META, [])
	var tall := 0.0
	var low := INF
	for caster: Array in casters:
		tall = maxf(tall, float(caster[3]) - float(caster[2]))
		low = minf(low, float(caster[2]))
	if tall < CHARACTER_TALL: return []
	var body: Array = casters[0]
	var radius := minf(maxf((body[1] as Vector2).x, (body[1] as Vector2).y) * CHARACTER_SHARE, CHARACTER_RADIUS)
	return [body[0], Vector2.ONE * radius, low, 1.0, Vector2.RIGHT, CHARACTER_STRENGTH, false, tall * PIP_CAST_RISE]

## Queues one of a floor's textures (KINDS) to bake when what it holds
## (`made_of`: what each stamp is) changed since it was last baked; a moving
## texture that never held anything and holds nothing now has nothing to bake.
func _queue(ground: Node3D, kind: String, feet_list: Array, casts: Array, made_of: Array) -> void:
	var signature := hash([made_of, casts, ground.get_meta(GROUND_RECT_META), ground.get_meta(GROUND_PIECES_META), ground.get_meta(GROUND_WORN_META)])
	var last: Dictionary = _baked.get(ground, {}).get(kind, {})
	if last.has("signature") and int(last.signature) == signature: return
	if kind == "moving" and feet_list.is_empty() and casts.is_empty() and (last.get("bake", {}) as Dictionary).is_empty(): return
	_to_bake = _to_bake.filter(func(job: Array) -> bool: return job[0] != ground or job[4] != kind)
	_to_bake.append([ground, feet_list, casts, signature, kind])

## Queues a floor's moving texture from the resting changing parts standing on it.
func _queue_moving(ground: Node3D) -> void:
	var feet_list: Array = []
	var casts: Array = []
	var made_of: Array = []
	casts.append_array(_raised_on.get(ground, []))
	for entry: Dictionary in _mover_roots:
		for foot: Array in entry.feet:
			if foot[0] != ground: continue
			feet_list.append(foot[1])
			made_of.append(foot[2])
		if entry.stood == ground:
			casts.append_array(entry.casts)
			made_of.append_array(entry.casts)
	_queue(ground, "moving", feet_list, casts, made_of)

## A still root's changing parts: {root, stood (its floor), playing, feet:
## [[ground, foot in its space, what it is]], casts (on stood)}, none while it
## plays (they are drawn live then).
func _mover_entry(root: Node3D, stood: Node3D) -> Dictionary:
	var entry := {"root": root, "stood": stood, "playing": root.has_meta(PLAYING_META), "feet": [], "casts": []}
	if entry.playing: return entry
	var settled := _settled(root)
	for foot: Array in settled[0]:
		var ground := _ground_for(root, foot, _grounds)
		if ground == null: continue
		var to_ground := ground.global_transform.affine_inverse() * root.global_transform
		(entry.feet as Array).append([ground, _ground_foot(foot, to_ground), [root.get_instance_id(), to_ground, foot]])
	var to_stood := stood.global_transform.affine_inverse() * root.global_transform
	for caster: Array in settled[1]:
		(entry.casts as Array).append_array(_casts(caster, to_stood, (stood.global_transform.basis.inverse() * _sun)))
	return entry

## A thing started or stopped playing (set_playing()): only the changing
## parts of those that did are measured again, their floors' moving textures
## baked round them and the live shadows drawn again.
func _replay() -> void:
	_played = _plays
	var floors := {}
	var changed := false
	for index in range(_mover_roots.size()):
		var entry: Dictionary = _mover_roots[index]
		var root: Variant = entry.root
		if not is_instance_valid(root) or not (root as Node3D).is_inside_tree() or not is_instance_valid(entry.stood):
			_dirty = true
			return
		var playing := (root as Node3D).has_meta(PLAYING_META)
		if playing == entry.playing and (playing or (root as Node3D).has_meta(SETTLED_META)): continue
		var now := _mover_entry(root as Node3D, entry.stood)
		for foot: Array in (entry.feet as Array) + (now.feet as Array): floors[foot[0]] = true
		floors[entry.stood] = true
		_mover_roots[index] = now
		changed = true
	if not changed: return
	for ground: Node3D in _grounds:
		if floors.has(ground): _queue_moving(ground)
	_place_parts()

## The floor top a foot of root stands on: the one whose rect holds its
## centre at its height, the nearest under it; null for none.
func _ground_for(root: Node3D, foot: Array, grounds: Array[Node3D]) -> Node3D:
	return _floor_at(root.global_transform * Vector3((foot[0] as Vector2).x, float(foot[2]), (foot[0] as Vector2).y), grounds)

## The floor top holding the point `at` (global) at its height (_ground_for).
func _floor_at(at: Vector3, grounds: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_gap := INF
	for ground: Node3D in grounds:
		var local := ground.global_transform.affine_inverse() * at
		if local.y < -0.06 or local.y > 0.12 or not holds(ground, Vector2(local.x, local.z), 0.02): continue
		if absf(local.y) < best_gap:
			best_gap = absf(local.y)
			best = ground
	return best

## A foot of a root in its ground's space: [centre, half, round, across,
## strength, wears grass].
static func _ground_foot(foot: Array, to_ground: Transform3D) -> Array:
	var turn: Vector2 = foot[4]
	var centre := to_ground * Vector3((foot[0] as Vector2).x, float(foot[2]), (foot[0] as Vector2).y)
	var across := to_ground.basis * Vector3(turn.x, 0, turn.y)
	var deep := to_ground.basis * Vector3(-turn.y, 0, turn.x)
	var flat_across := Vector2(across.x, across.z)
	var half := (foot[1] as Vector2) * Vector2(flat_across.length(), Vector2(deep.x, deep.z).length())
	return [Vector2(centre.x, centre.z), half, foot[3], _unit(flat_across), _strength(foot, 5), bool(foot[6]) if foot.size() > 6 else true]

## A foot's strength (0..1) at `index` of its array, 1 when it gives none.
static func _strength(foot: Array, index: int) -> float:
	return clampf(float(foot[index]), 0.0, 1.0) if foot.size() > index else 1.0

## A caster's casts on its ground: one soft shape (_cast()), or for an open
## ring the band round its rim.
static func _casts(caster: Array, to_ground: Transform3D, sun: Vector3) -> Array:
	var one := _cast(caster, to_ground, sun)
	if one.is_empty(): return []
	if caster.size() <= 5: return [one]
	var hoop: Array = caster[5]
	var points := _hoop_points(to_ground * (hoop[0] as Vector3), (to_ground.basis * (hoop[1] as Vector3)).normalized(), float(hoop[2]) * to_ground.basis.x.length())
	var floor_y := (to_ground * Vector3((caster[0] as Vector2).x, 0, (caster[0] as Vector2).y)).y
	var found: Array = []
	for index in range(points.size()):
		var over := _over_floor(points[index], points[(index + 1) % points.size()], floor_y, sun)
		if not over.is_empty(): found.append(_band(Vector2(over[0].x, over[0].z), Vector2(over[1].x, over[1].z), over[2], _strength(caster, 4)))
	return found

## A caster's soft shadow on its ground, cast along `sun` (the floor offset
## per metre of height, in the ground's space): [centre, along, half, soft].
static func _cast(caster: Array, to_ground: Transform3D, sun: Vector3) -> Array:
	var offset := Vector2(sun.x, sun.z)
	if offset.length() < 0.02: return []
	var low := to_ground * Vector3((caster[0] as Vector2).x, float(caster[2]), (caster[0] as Vector2).y)
	var high := to_ground * Vector3((caster[0] as Vector2).x, float(caster[3]), (caster[0] as Vector2).y)
	var ground_y := (to_ground * Vector3((caster[0] as Vector2).x, 0, (caster[0] as Vector2).y)).y
	var near := Vector2(low.x, low.z) + offset * (low.y - ground_y)
	var far := Vector2(high.x, high.z) + offset * (high.y - ground_y)
	var along := (far - near).normalized() if far.distance_to(near) > 0.001 else offset.normalized()
	# The caster's own box as it lies on the floor, measured along the sun and
	# across it: a long thin beam casts a long thin band, never a blob as wide
	# as the beam is long. A squarish part (most, round) keeps its round
	# shadow its longer side across, whichever way it is turned.
	var half: Vector2 = caster[1]
	var side_x := Vector2(to_ground.basis.x.x, to_ground.basis.x.z) * half.x
	var side_z := Vector2(to_ground.basis.z.x, to_ground.basis.z.z) * half.y
	var longest := maxf(side_x.length(), side_z.length())
	var across := Vector2(-along.y, along.x)
	var deep := minf(absf(side_x.dot(along)) + absf(side_z.dot(along)), longest) * 0.8
	var wide := minf(absf(side_x.dot(across)) + absf(side_z.dot(across)), longest) * 0.8
	var soft := lerpf(CAST_SOFT.x, CAST_SOFT.y, clampf(high.y - ground_y, 0.0, 2.0) * 0.5)
	return [(near + far) * 0.5, along, Vector2(near.distance_to(far) * 0.5 + deep * 0.5, wide), soft, _strength(caster, 4)]

## How far along the floor a point's shadow falls per metre of height, in
## world space (0 with no sun).
func _sun_offset() -> Vector3:
	var sun: Variant = get_parent().get("sun")
	if not sun is DirectionalLight3D or not is_instance_valid(sun): return Vector3.ZERO
	var ray := -(sun as DirectionalLight3D).global_transform.basis.z.normalized()
	if ray.y > -0.1: return Vector3.ZERO
	var offset := Vector3(ray.x, 0, ray.z) / -ray.y
	return offset.limit_length(SUN_REACH)

## Bakes waiting floors in their order: whole floors, until BAKE_STAMPS
## stamps have baked this frame (at least one floor). Work, never time, so
## every machine bakes the same floors in the same frames.
func _bake_some() -> void:
	var started := Time.get_ticks_usec()
	var stamps := 0
	while not _to_bake.is_empty() and stamps < BAKE_STAMPS:
		var job: Array = _to_bake.pop_front()
		if not is_instance_valid(job[0]): continue
		stamps += maxi(1, _bake_ground(job[0] as Node3D, job[1], job[2], int(job[3]), str(job[4])))
	bake_usec += Time.get_ticks_usec() - started

## Bakes one of a floor's textures (KINDS), only where its stamps changed
## when it was baked before as it is now (patch()). Returns the stamps it
## took: a whole floor counts its feet and casts.
func _bake_ground(ground: Node3D, feet_list: Array, casts: Array, signature: int, kind: String) -> int:
	var rect: Rect2 = ground.get_meta(GROUND_RECT_META)
	var key := [rect, ground.get_meta(GROUND_PIECES_META), ground.get_meta(GROUND_WORN_META)]
	var entry: Dictionary = _baked.get(ground, {})
	if entry.get("key") != key: entry = {"key": key}
	var before: Dictionary = entry.get(kind, {}).get("bake", {})
	var baked := patch(rect, before, feet_list, casts if GraphicsPolicy.cast_shadows(_quality) else [], bool(key[2]), key[1])
	var stamps: int = baked.get("stamped", feet_list.size() + casts.size()) if not before.is_empty() else feet_list.size() + casts.size()
	entry[kind] = {"signature": signature, "bake": baked}
	_baked[ground] = entry
	var overlay := overlay_of(ground)
	if overlay == null: return stamps
	var still: Dictionary = entry.get("still", {}).get("bake", {})
	var moving: Dictionary = entry.get("moving", {}).get("bake", {})
	if still.is_empty() and moving.is_empty():
		_clear(ground)
		entry.erase("tiles")
		return stamps
	var look := overlay.material_override as ShaderMaterial
	var param := "shade" if kind == "still" else "moving"
	var shade: Variant = look.get_shader_parameter(param)
	if baked.is_empty(): look.set_shader_parameter(param, null)
	elif shade is ImageTexture and (shade as ImageTexture).get_size() == Vector2((baked.image as Image).get_size()):
		if baked.image != before.get("image"): (shade as ImageTexture).update(baked.image)
	else: look.set_shader_parameter(param, ImageTexture.create_from_image(baked.image))
	if (Typed.equal(look.get_shader_parameter("has_moving"), true)) == moving.is_empty(): look.set_shader_parameter("has_moving", not moving.is_empty())
	# Drawn over the tiles either texture shades, each once.
	var tiles: Array[Rect2] = []
	var seen := {}
	for tile: Rect2 in (still.get("tiles", []) as Array) + (moving.get("tiles", []) as Array):
		if seen.has(tile): continue
		seen[tile] = true
		tiles.append(tile)
	tiles.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y or (a.position.y == b.position.y and a.position.x < b.position.x))
	if entry.get("tiles") != tiles or overlay.layers == 0:
		overlay.mesh = overlay_mesh(rect, tiles)
		entry.tiles = tiles
	overlay.layers = SHADE_LAYERS
	return stamps

## Empties a floor's overlay: it draws nothing until it bakes again.
func _clear(ground: Node3D) -> void:
	var overlay := overlay_of(ground)
	if overlay == null or overlay.layers == 0: return
	_empty_overlay(ground)
	var look := overlay.material_override as ShaderMaterial
	look.set_shader_parameter("shade", null)
	if Typed.equal(look.get_shader_parameter("has_moving"), true):
		look.set_shader_parameter("moving", null)
		look.set_shader_parameter("has_moving", false)

## Draws the live shadows: the biggest first, equal ones by where they stand
## (never by the order they were found); then the playing parts'.
func _place_live(entries: Array) -> void:
	var to_layer := global_transform.affine_inverse()
	for entry: Array in entries:
		var foot: Array = entry[1]
		var at := _upright(entry[0], to_layer * (entry[0] as Node3D).global_transform) * Vector3((foot[0] as Vector2).x, float(foot[2]), (foot[0] as Vector2).y)
		entry.append([-_q(float(entry[2])), _q(at.x), _q(at.z), _q(at.y)])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return _before(a[4], b[4]))
	_shown = []
	_walkers = []
	for index in range(entries.size()):
		var entry: Array = entries[index]
		var root: Node3D = entry[0]
		var seen := _upright(root, to_layer * root.global_transform)
		var foot: Array = entry[1]
		# Where it rests now: its feet's ground in the layer's space.
		_shown.append([root, foot, seen, (seen * Vector3((foot[0] as Vector2).x, float(foot[2]), (foot[0] as Vector2).y)).y, {}, entry[3]])
		if root.has_meta(WALKS_META): _walkers.append(index)
		if root.has_meta(FLIES_META):
			_shown[index][3] = minf(float(_shown[index][3]), float(root.get_meta(FLIES_META)))
			_hot[index] = HOT_FRAMES
	_place_parts()

## Sizes the MultiMesh for the live shadows and the playing things' changing
## parts after them, and draws them all.
func _place_parts() -> void:
	var to_layer := global_transform.affine_inverse()
	var playing: Array = []
	for entry: Dictionary in _mover_roots:
		if not entry.playing: continue
		for mover: Variant in (entry.root as Node3D).get_meta(MOVERS_META).movers:
			if is_instance_valid(mover): playing.append([mover, entry.stood])
	var many := _draw.multimesh
	many.instance_count = 0
	many.instance_count = _shown.size() + playing.size() + _rope_placed.size()
	for index in range(_shown.size()): _place(index, _shown[index][2])
	# A playing part's shadow falls along the sun as it rises (none on Low).
	var sun := to_layer.basis * _sun if GraphicsPolicy.cast_shadows(_quality) else Vector3.ZERO
	var was := {}
	for mover: Dictionary in _movers: was[mover.part] = mover.strength
	_movers.clear()
	for entry: Array in playing:
		var part: Node3D = entry[0]
		_movers.append({"part": part, "box": part.get_meta(MOVER_META).box, "ground": (to_layer * (entry[1] as Node3D).global_transform).origin.y, "sun": Vector2(sun.x, sun.z),
			"seen": to_layer * part.global_transform, "strength": was.get(part, 1.0 if part.is_visible_in_tree() else 0.0), "drawn": {}})
		_place_part(_movers.size() - 1)
	_write_ropes()

## Follows every playing part (refresh()): where it stands, and its shadow
## easing in or out over PART_FADE as it shows or hides; one that stands still
## and shown as it was costs one look.
func _follow_parts(step: float) -> void:
	var to_layer := global_transform.affine_inverse()
	for index in range(_movers.size()):
		var mover: Dictionary = _movers[index]
		var part: Variant = mover.part
		# Gone with its set: gather again next frame.
		if not is_instance_valid(part) or not (part as Node3D).is_inside_tree():
			_dirty = true
			continue
		var seen := to_layer * (part as Node3D).global_transform
		var strength := move_toward(float(mover.strength), 1.0 if (part as Node3D).is_visible_in_tree() else 0.0, step / PART_FADE)
		if seen == mover.seen and strength == mover.strength: continue
		mover.seen = seen
		mover.strength = strength
		_place_part(index)

## Draws playing part `index`'s live shadow where it stands now: its
## footprint turned with it on its root's floor, as dark as it is near it
## (none once it sinks below it).
## Raised, it slides along the sun as far as it is high and softens, as dark
## as the floor's sun shadows (PART_CAST) while it is tall enough to cast one
## (CAST_HEIGHT).
func _place_part(index: int) -> void:
	var mover: Dictionary = _movers[index]
	var seen: Transform3D = mover.seen
	var box: AABB = mover.box
	var middle := box.get_center()
	var flat := _ground_foot([Vector2(middle.x, middle.z), Vector2(box.size.x, box.size.z) * 0.5, middle.y, 1.0, Vector2.RIGHT], seen)
	var half: Vector2 = flat[1]
	var reach := seen * box
	var ground: float = mover.ground
	var raised := maxf(reach.get_center().y - ground, 0.0)
	# Sunk below its floor (a bucket down a well), it has none.
	var contact := clampf(1.0 - maxf(reach.position.y - ground, 0.0) / LIFT_FADE, 0.0, 1.0) if reach.end.y >= ground else 0.0
	var cast := PART_CAST if mover.sun != Vector2.ZERO and reach.end.y - ground >= CAST_HEIGHT else 0.0
	var centre: Vector2 = (flat[0] as Vector2) + (mover.sun as Vector2) * raised * (1.0 - contact)
	var fade := lerpf(fade_for(half), lerpf(CAST_SOFT.x, CAST_SOFT.y, clampf(raised, 0.0, 2.0) * 0.5), 1.0 - contact)
	var strength := maxf(contact, cast) * float(mover.strength)
	var outer := half + Vector2.ONE * fade
	var across: Vector2 = flat[3]
	var placed := Transform3D(Basis(Vector3(across.x, 0, across.y), Vector3.UP, Vector3(-across.y, 0, across.x)) * Basis.from_scale(Vector3(outer.x, 1.0, outer.y)), Vector3(centre.x, ground + SHADE_TOP, centre.y))
	mover.drawn = {"transform": placed, "strength": strength, "half": half}
	var at := _shown.size() + index
	var many := _draw.multimesh
	many.set_instance_transform(at, placed)
	many.set_instance_custom_data(at, Color(half.x, half.y, fade, 1.0))
	many.set_instance_color(at, Color(1, 1, 1, strength))

## Draws live shadow `index` where its root stands now (`seen`, in the
## layer's space): flat, turned with its foot, at its feet. Lifted off its
## rest it stays on the ground it left and fades; set down lower, it rests
## there.
func _place(index: int, seen: Transform3D) -> void:
	var shown_one: Array = _shown[index]
	var was: Transform3D = shown_one[2]
	shown_one[2] = seen
	var foot: Array = shown_one[1]
	var walks := (shown_one[0] as Node3D).has_meta(WALKS_META)
	var ground_foot := _ground_foot(foot, seen)
	var half: Vector2 = ground_foot[1]
	var fade := fade_for(half)
	var centre := seen * Vector3((foot[0] as Vector2).x, float(foot[2]), (foot[0] as Vector2).y)
	if walks: shown_one[3] = _walks_on(centre, float(shown_one[3]), was.origin, seen.origin)
	elif (shown_one[0] as Node3D).has_meta(FLIES_META):
		if is_inf(float(shown_one[3])): shown_one[3] = centre.y
		elif not was.is_equal_approx(seen): shown_one[3] = _floor_under(centre)
		(shown_one[0] as Node3D).set_meta(FLIES_META, shown_one[3])
	elif centre.y < float(shown_one[3]): shown_one[3] = centre.y
	if not (shown_one[5] as Array).is_empty():
		centre = global_transform.affine_inverse() * ((shown_one[5][0] as Node3D).global_transform * (shown_one[5][1] as Vector3))
		centre.y = maxf(centre.y, float(shown_one[3]))
	var ground: float = shown_one[3]
	var outer := half + Vector2.ONE * fade
	var across: Vector2 = ground_foot[3]
	var turned := Basis(Vector3(across.x, 0, across.y), Vector3.UP, Vector3(-across.y, 0, across.x))
	# A character's sun shadow: drawn out along the sun, whichever way it faces.
	if foot.size() > 7:
		var fall := global_transform.basis.inverse() * _sun * float(foot[7])
		var along := _unit(Vector2(fall.x, fall.z))
		half = Vector2(half.x + Vector2(fall.x, fall.z).length() * 0.5, half.x)
		outer = half + Vector2.ONE * fade
		turned = Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(-along.y, 0, along.x))
		centre += Vector3(fall.x, 0, fall.z) * 0.5
	var placed := Transform3D(turned * Basis.from_scale(Vector3(outer.x, 1.0, outer.y)), Vector3(centre.x, ground + SHADE_TOP, centre.z))
	var strength := clampf(1.0 - (centre.y - ground) / LIFT_FADE, 0.0, 1.0)
	shown_one[4] = {"transform": placed, "strength": strength, "half": half}
	var many := _draw.multimesh
	many.set_instance_transform(index, placed)
	# A live shadow is always round: a soft blob, never a box.
	many.set_instance_custom_data(index, Color(half.x, half.y, fade, 1.0))
	many.set_instance_color(index, Color(1, 1, 1, strength * float(ground_foot[4])))

## The height a character is over now: the floor at its feet. On none that is known (a ramp, a stair) it is its own, but not as
## it leaps: `rested` is what it was over, and it went from `was` to `now`.
func _walks_on(feet_at: Vector3, rested: float, was: Vector3, now: Vector3) -> float:
	var floor_top := _floor_at(global_transform * feet_at, _grounds)
	if floor_top != null: return (global_transform.affine_inverse() * floor_top.global_transform.origin).y
	var climbs := now.y - was.y <= Vector2(now.x - was.x, now.z - was.z).length() * CLIMB and feet_at.y - rested < CLIMB_STEP
	return feet_at.y if climbs else minf(rested, feet_at.y)

## The height of the nearest floor under `at` (both in the layer's space): its own over none.
func _floor_under(at: Vector3) -> float:
	var best := -INF
	var to_layer := global_transform.affine_inverse()
	for ground: Node3D in _grounds:
		var local := (to_layer * ground.global_transform).affine_inverse() * at
		if local.y >= -0.06 and holds(ground, Vector2(local.x, local.z), 0.02): best = maxf(best, at.y - local.y)
	return best if best > -INF else at.y

## Looks at a few roots for a move, and every frame at those that just moved:
## a live one is followed; a still one is baked again where it settles, and
## drawn live once it has moved STILL_MOVES times.
func _follow() -> void:
	var to_layer := global_transform.affine_inverse()
	for index in _walkers:
		var root: Variant = _shown[index][0]
		if not is_instance_valid(root) or not (root as Node3D).is_inside_tree():
			_dirty = true
			return
		_place(index, to_layer * (root as Node3D).global_transform)
	for index: int in _hot.keys():
		if _moved(index, to_layer): _hot[index] = HOT_FRAMES
		else:
			_hot[index] -= 1
			if _hot[index] > 0: continue
			_hot.erase(index)
			# Settled higher up (a deck that rose): it rests there now.
			_shown[index][3] = INF
			_place(index, _shown[index][2])
	for index: int in _hot_still.keys():
		if _still_moved(index): _hot_still[index] = HOT_FRAMES
		else:
			_hot_still[index] -= 1
			if _hot_still[index] > 0: continue
			_hot_still.erase(index)
			var root: Node3D = _still[index][0]
			root.set_meta(MOVES_META, int(root.get_meta(MOVES_META, 0)) + 1)
			if int(root.get_meta(MOVES_META)) >= STILL_MOVES: root.set_meta(LIVE_META, true)
			_dirty = true
	var total := _shown.size() + _still.size()
	for step in range(mini(POLL_PER_FRAME, total)):
		_poll = (_poll + 1) % total
		if _poll < _shown.size():
			if not _hot.has(_poll) and _poll not in _walkers and _moved(_poll, to_layer): _hot[_poll] = HOT_FRAMES
		else:
			var index := _poll - _shown.size()
			if not _hot_still.has(index) and _still_moved(index): _hot_still[index] = HOT_FRAMES

func _moved(index: int, to_layer: Transform3D) -> bool:
	var root: Variant = _shown[index][0]
	# Gone, or taken out of the world (a stage rebuilt with as many marked
	# roots): gather again next frame.
	if not is_instance_valid(root) or not (root as Node3D).is_inside_tree():
		_dirty = true
		return false
	var now := _upright(root as Node3D, to_layer * (root as Node3D).global_transform)
	if now.is_equal_approx(_shown[index][2]): return false
	_place(index, now)
	return true

## Whether still root `index` moved on its floor since it was last seen.
func _still_moved(index: int) -> bool:
	var still: Array = _still[index]
	if not is_instance_valid(still[0]) or not (still[0] as Node3D).is_inside_tree() or not is_instance_valid(still[1]):
		_dirty = true
		return false
	var now := (still[1] as Node3D).global_transform.affine_inverse() * (still[0] as Node3D).global_transform
	if now.is_equal_approx(still[2]): return false
	still[2] = now
	return true
