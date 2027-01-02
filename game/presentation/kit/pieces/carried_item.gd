extends "res://presentation/kit/pieces/piece.gd"
## World kit: a carried item or a float (rules 20, core/physical/carried_items.gd)
## in one of its styles (content/dressing/prop_styles.gd "carried_item";
## content/dressing/piece_styles.gd picks which, a pin by the item's id first).
##
##   "parcel": a brown paper parcel tied with cream twine (the default).
##   "pipsport": a navy booklet with a gold crest on its cover.
##   "pipsport_wet": it after a long swim, swollen and faded, with a small hole by its edge and a snail on its cover (kit/story_bits.gd).
##   "raft": a few lashed planks, for a float nobody carries.
##   "seed": the seed every world draws (presentation/seed_visual.gd), First
##       Steps' golden one.
##   "winch_handle": an iron crank with a red painted grip
##       (tools/blender/models/winch_handle.py). It lies on its side on the
##       ground and in a pip's hands; fitted (resting at a solid spot: a winch,
##       socket.gd winch()) it stands with its stub in the socket (fit()).
##   "lens": a portable lens: a sea-glass disc in a brass ring
##       with three notches (light_world.gd's lens), standing on its edge.
##   "basket": a wicker lunch basket under a checked cloth (Pip School).
##
## The world shows each snapshot's item state (journey_world _present_items):
## over a spirit's head (carry: held the one way a seed or a lens is, its
## middle on the spirit's carry point, spirit_visual.gd hold_overhead, turned
## the way the pip faces), resting at its place (rest), or bobbing on the
## water (rest with `floating`). advance() each frame while moving(): a carried
## item follows its carrier, a float bobs unless motion is reduced, and a
## pick-up or a set-down eases between the ground and the head for HANDOFF
## seconds (an immediate call or Reduce motion snaps; a catch snaps, as the
## seed's does). Thrown, it flies with the world's throw look (throw_look,
## kit/throw_look.gd): off the head, along its arc, tumbling and blurred, as
## First Steps' seed always has. A float sits by the float rule (kit/floats.gd,
## its style's kind, else a raft's): its keel under the water's surface by its
## draft, its deck clear of it all through its bob. The root is the only part
## that changes, so it is the one moving part.
const Primitives = preload("res://presentation/kit/primitives.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const Way = preload("res://services/ending_way.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Sets = preload("res://content/space/sets.gd")
const Models = preload("res://presentation/kit/models.gd")
const SchoolSet = preload("res://presentation/kit/school_set.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const STYLES := ["parcel", "pipsport", "pipsport_wet", "raft", "seed", "winch_handle", "lens", "basket"]
const HANDLE := "res://assets/models/winch_handle.glb"
## The handle lying on its side: turned onto its grip's flat, its 5 cm iron
## half over the floor, the middle of its length over its spot.
## How far over a handle's origin its stub's middle, its turning axis, lies (m).
const STUB_AXIS := 0.02
const HANDLE_LIE := Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(0.12, 0.026, 0))
## The lens: its glass and ring radii (m) and colours, light_world.gd's.
const LENS_RADIUS := 0.18
const LENS_GLASS := Color("99dfd9")
const LENS_RING := Color("d5b876")
## What each style covers lying on a floor (m): a rectangle's width (x) and
## depth (z), or a disc's radius. A spot wanting that item outlines it
## (socket.gd outline); a style missing here has no outline. The lens stands on its edge facing the camera:
## its footprint is its ring's width and a thin depth.
## The lunch basket is drawn this many times its model's size, so its handle and cloth read from the play camera.
const BASKET_SIZE := 1.5
const OVERHEAD := {"basket": 0.3}
const FOOTPRINTS := {"pipsport": Vector2(0.16, 0.22), "pipsport_wet": Vector2(0.2, 0.25), "parcel": Vector2(0.232, 0.192), "raft": Vector2(0.8, 0.72), "lens": Vector2(0.41, 0.05), "basket": Vector2(0.48, 0.48)}
## How an item's icon is turned on a goal's sign (goal_needs.gd), whose face the
## camera looks straight down on: `tilt` stands the item up toward the viewer
## (degrees; 0 lies it flat, 90 shows its front square on; the sign already faces the camera, so a flat item wants little and a standing one a lot), `yaw` turns it about
## its own up first. A style missing here gets ICON_VIEW_DEFAULT, a three-quarter
## view; a flat piece that reads edge-on (a lens, a disc, a plate) names its own.
const ICON_VIEW_DEFAULT := {"tilt": 20.0, "yaw": -20.0}
const ICON_VIEW := {"lens": {"tilt": 68.0, "yaw": -20.0}}
## What a float of a style with no footprint of its own covers on the water (m).
const DEFAULT_HULL := Vector2(0.3, 0.3)
## How long a pick-up or a set-down takes between the ground and the head (s). It goes out round the pip on the way, this far from
## its middle and this high over its feet at most (m), never through it; from as high as a head it goes straight.
const HANDOFF := 0.3
const ROUND_BY := 1.0
const ROUND_UP := 0.85
const LOW := 0.8
## Nearer than this (m) it lies under the pip, on no side of it.
const ASIDE := 0.1
## How far a pip reaches round itself that low (m).
const FEET := 0.24
const NAVY := Color("2f3e66")
const PAPER := Color("b98d5f")
## The seed's half height and colour (island_world.gd's seed).
const SEED_RADIUS := 0.13
const SEED_GOLD := Color("ffda83")
const SeedVisual = preload("res://presentation/seed_visual.gd")
const StoryBits = preload("res://presentation/kit/story_bits.gd")

## Its middle, half its widest side and its height at its own size, from its built parts:
## the head carry holds it by these.
var middle := Vector3.ZERO
var radius := 0.0
var height := 0.0
## The spirit carrying it, or null while it rests.
var holder: SpiritVisual = null
var _rest_at := Vector3.ZERO
## How it is turned where it rests (radians): its spot's say (socket.gd rest_turn).
var lies := 0.0
## Where it was when it last asked the shadows to gather again (rest()).
var _rested_seen := Transform3D(Basis.IDENTITY, Vector3.INF)
var _floating := false
## Where the water it floats on stands (NAN: it floats on none), and its hull's ring of waterline foam
## (kit/waterline_foam.gd afloat), made when it first floats and kept on the surface as it bobs.
var _water := NAN
var _waterline: RefCounted
var _flying := false
var _clock := 0.0
## Where it is drawn now, a handoff aside, and where a handoff set off from.
var _place := Vector3.ZERO
var _from := Vector3.ZERO
var _handoff_age := HANDOFF
## Whoever picked it up or set it down last.
var _hands: SpiritVisual = null
## Whether it has been drawn yet: the first showing never eases from the build spot.
var _shown := false
## A handle's pose (fit()): lying, or standing in its socket. Null for other styles.
var _pose: Node3D = null
## A handle's turning part about its stub's middle (turn()), under the pose.
var _spin: Node3D = null
## Its flight's look (kit/throw_look.gd), given by the world on a stage with
## throws (island_world.gd throw_look); null where nothing is thrown.
var throw_look: RefCounted = null

## How it stands in a rack of its own (stand()), null out of one; its size in the hands, and its size when it last changed hands.
var _rack: Variant = null
var _carried_size := 1.0
var _from_size := 1.0

## The turn of `item_style`'s icon on a sign (ICON_VIEW).
static func icon_basis(item_style: String) -> Basis:
	var view: Dictionary = ICON_VIEW.get(item_style, ICON_VIEW_DEFAULT)
	return Basis(Vector3.RIGHT, -deg_to_rad(float(view.tilt))) * Basis(Vector3.UP, deg_to_rad(float(view.yaw)))

## `item_style`'s ground (m), a space set's from its row; `without` when it has none.
static func footprint(item_style: String, without := Vector2.ZERO) -> Vector2:
	var foot: Array = Sets.row(item_style).get("item", {}).get("foot", [])
	return FOOTPRINTS.get(item_style, without) if foot.is_empty() else Vector2(foot[0], foot[1])

## An item in `item_style` under `parent`, at `at` until the first present.
static func build(item_style: String, at: Vector3, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/carried_item.gd").new()
	piece._make(item_style if item_style in STYLES or Sets.fits("carried_item", item_style) else "parcel", at, parent, options)
	return piece

func _make(item_style: String, at: Vector3, parent: Node3D, options: Dictionary) -> void:
	style = item_style
	_root("CarriedItem_" + str(options.get("id", "")), at, parent)
	# It is picked up and set down: a live shadow, never baked.
	ContactShadows.mark(root, true)
	anchor = root
	_rest_at = at
	_place = at
	match item_style:
		_ when Sets.fits("carried_item", item_style): SpaceSet.build(root, {"kind": item_style, "whole": true}, float(Sets.row(item_style).item.get("size", 1.0)), true)
		"pipsport":
			Parts.box(Vector3(0.16, 0.035, 0.22), NAVY, Vector3(0, 0.02, 0), root)
			Parts.box(Vector3(0.012, 0.047, 0.232), NAVY.lightened(0.25), Vector3(-0.078, 0.02, 0), root)
			Parts.disc(0.035, 0.008, Parts.GOLD, Vector3(0.01, 0.045, -0.02), root)
		"pipsport_wet": _bit("book_wet")
		"seed":
			SeedVisual.create(SEED_RADIUS, SEED_GOLD, Vector3(0, SEED_RADIUS, 0), root)
		"winch_handle":
			_pose = Node3D.new()
			_pose.name = "HandlePose"
			_pose.transform = HANDLE_LIE
			root.add_child(_pose)
			# It turns about its stub's middle, 2 cm over the model's origin (winch_handle.py).
			_spin = Node3D.new()
			_spin.name = "HandleSpin"
			_spin.position = Vector3(0, STUB_AXIS, 0)
			_pose.add_child(_spin)
			Models.moving(HANDLE, "winch_handle", {"metal": Parts.IRON, "grip": Parts.GRIP}, _spin).position = Vector3(0, -STUB_AXIS, 0)
		"lens":
			# On its edge, its lowest point on the ground, facing the camera.
			var lens := Node3D.new()
			lens.position = Vector3(0, LENS_RADIUS + 0.03, 0)
			root.add_child(lens)
			Parts.disc(LENS_RADIUS, 0.035, LENS_GLASS, Vector3.ZERO, lens).rotation.x = PI / 2.0
			Parts.disc(LENS_RADIUS + 0.025, 0.02, LENS_RING, Vector3(0, 0, -0.01), lens).rotation.x = PI / 2.0
			for index in range(3):
				var angle := float(index) * TAU / 3.0
				Parts.box(Vector3(0.05, 0.07, 0.05), Parts.LIGHT, Vector3(sin(angle) * (LENS_RADIUS + 0.03), cos(angle) * (LENS_RADIUS + 0.03), 0), lens)
		"basket":
			var big := Node3D.new()   # the basket and its lid, one size
			big.scale = Vector3.ONE * BASKET_SIZE
			root.add_child(big)
			SchoolSet.basket(big)
		"raft":
			# The log raft model at the float's 0.8 by 0.72 m, resting on its spot.
			var raft := Models.moving("res://assets/models/raft.glb", "raft", {"log_a": Parts.TIMBER, "log_b": Parts.TIMBER_LIGHT, "lashing": Parts.ROPE_TAN, "bearer": Parts.TIMBER_DARK}, root)
			raft.transform = Transform3D(Basis.from_scale(Vector3(0.8, 1.0, 0.9)), Vector3(0, 0.169, 0))
		_:
			Parts.box(Vector3(0.22, 0.14, 0.18), PAPER, Vector3(0, 0.07, 0), root)
			Parts.box(Vector3(0.232, 0.152, 0.025), Parts.CREAM, Vector3(0, 0.07, 0), root)
			Parts.box(Vector3(0.025, 0.164, 0.192), Parts.CREAM, Vector3(0, 0.07, 0), root)
	_measure()
	# The rider weighs nothing and is not measured. "bare": left out, for a scene that brings its own.
	if item_style == "pipsport_wet" and not options.get("bare", false):
		var rider: Node3D = LazyScripts.fetch("res://presentation/kit/snail.gd").new()
		root.add_child(rider)
		rider.build(StoryBits.COLORS)
		rider.position = Vector3(StoryBits.SNAIL_AT[0], StoryBits.SNAIL_AT[1], StoryBits.SNAIL_AT[2])
		rider.rotation_degrees = Vector3(StoryBits.SNAIL_ROT[0], StoryBits.SNAIL_ROT[1], StoryBits.SNAIL_ROT[2])
		rider.scale = Vector3.ONE * StoryBits.SNAIL_SIZE
		root.set_meta("alive", rider)

func _bit(part: String) -> Node3D:
	return Models.moving(StoryBits.MODEL, part, StoryBits.COLORS, root, false)

## Its middle, half its widest side and its height, from the boxes of its built meshes.
func _measure() -> void:
	var box := Primitives.bounds(root)
	middle = box.get_center()
	radius = box.size[box.get_longest_axis_index()] / 2.0
	height = box.size.y

## The widest half width it is held at over a head (m): a space set's item may ask for more ("overhead").
func overhead() -> float:
	return float(Sets.row(style).get("item", {}).get("overhead", OVERHEAD.get(style, SpiritVisual.CARRY_RADIUS_MOST)))

## How wide its throw blurs: its body's size, a seed's halo being light, not body.
func throw_radius() -> float:
	return SEED_RADIUS if style == "seed" else radius

## Over `actor`'s head (a spirit), from now on until it rests: it follows the
## spirit's carry point each advance(). Picked up from where it rested, it
## rises there over HANDOFF unless `immediate`.
func carry(actor: SpiritVisual, immediate: bool = true) -> void:
	if actor != holder:
		_hands = actor
		_hand_off(immediate or _flying)
		_carried_size = actor.hold_overhead(radius, height, overhead())
		if _rack == null: _from_size = _carried_size
		_rack = null
	# Caught: its flight, tumble and blur stop at once.
	if throw_look != null and throw_look.flying:
		throw_look.present(false, _place, true, Parts.CREAM, immediate)
		throw_look.turn(Quaternion.IDENTITY)
	holder = actor
	_floating = false
	_water = NAN
	_flying = false
	if root.get_parent() != actor.get_parent(): root.reparent(actor.get_parent(), false)
	# The pip's own shadow shows it now.
	ContactShadows.set_off(root, true)
	_carried_size = actor.hold_overhead(radius, height, overhead())
	_follow()
	_draw()

## A pick-up or a set-down starts from where it is drawn now, or snaps.
func _hand_off(snap: bool) -> void:
	_from = root.position
	_from_size = root.scale.x
	_handoff_age = HANDOFF if snap or reduced_motion or not _shown else 0.0

## On its carrier's carry point, its middle there, turned the way it faces.
func _follow() -> void:
	if not is_instance_valid(holder):
		holder = null
		return
	var yaw := Basis(Vector3.UP, holder.facing.rotation.y)
	var size := _size(_carried_size)
	root.basis = yaw.scaled(Vector3.ONE * size)
	_place = holder.carry_point() - yaw * (middle * size)

## Its drawn size on the way to `to`: a rack may show it bigger than the hands do.
func _size(to: float) -> float:
	return to if _handoff_age >= HANDOFF else lerpf(_from_size, to, smoothstep(0.0, 1.0, _handoff_age / HANDOFF))

func _draw() -> void:
	_shown = true
	root.position = _place if _handoff_age >= HANDOFF else _on_the_way(smoothstep(0.0, 1.0, _handoff_age / HANDOFF))
	_draw_foam()

## Between the ground and a head: round the pip, on the side it lies or in front of its face.
func _on_the_way(share: float) -> Vector3:
	if not is_instance_valid(_hands): return _from.lerp(_place, share)
	var feet := _hands.position
	var ground := _from if _from.y < _place.y else _place
	if ground.y > feet.y + LOW: return _from.lerp(_place, share)
	var out := Vector3(ground.x - feet.x, 0, ground.z - feet.z)
	if out.length() < ASIDE: out = Basis(Vector3.UP, _hands.facing.rotation.y) * Vector3.BACK
	var by := feet + out.normalized() * ROUND_BY + Vector3(0, ROUND_UP, 0)
	return _from.lerp(by, share).lerp(by.lerp(_place, share), share)

## Afloat on water standing at `level` (the parent's space) without rest()'s bob: a float placed by its world (a
## current's raft glides to its end and bobs by its own clock, kit/pieces/current.gd), `clock` that clock. Its hull's
## foam stays on the surface.
func afloat(level: float, clock: float) -> void:
	_water = level
	_clock = clock

## Fades the hull's foam with the item (1 whole, 0 gone), as a fade into the fog fades the rest.
func fade_foam(strength: float) -> void:
	if _waterline != null: _waterline.set_fade(strength)

## The hull's ring of foam: shown while afloat, lying on the water however the hull heaves, gone once picked up.
func _draw_foam() -> void:
	if is_nan(_water):
		if _waterline != null: _waterline.show_cut(0, 0.0)
		return
	if _waterline == null: _waterline = WaterlineFoam.afloat(root, footprint(style, DEFAULT_HULL), 0.3, Vector2.ZERO, float(Floats.kind(style).draft))
	_waterline.set_clock(NAN if reduced_motion else _clock)
	_waterline.ride(_water - root.position.y)

## Resting at `at` under `parent` (the terrain), or, when `floating`, on the
## water whose surface `at` is, bobbing; `flying` while a throw's arc has it,
## drawn by its throw look, which eases it off the head itself. Set down from
## a head, it eases there over HANDOFF unless `immediate`.
func rest(at: Vector3, parent: Node3D, floating: bool, flying: bool = false, immediate: bool = true) -> void:
	var thrown: bool = throw_look != null and (flying or throw_look.flying)
	var thrown_from: Variant = null
	if holder != null:
		# Where its middle was drawn on the head, in `parent`'s space.
		if thrown and flying: thrown_from = parent.to_local(root.global_transform * middle) if root.is_inside_tree() and parent.is_inside_tree() else root.transform * middle
		_hand_off(immediate or thrown_from is Vector3)
	holder = null
	_rack = null
	if root.get_parent() != parent: root.reparent(parent, false)
	_rest_at = at
	_floating = floating
	_water = at.y if floating else NAN
	_flying = flying
	# Landed, it stands upright again.
	if thrown and not flying: throw_look.turn(Quaternion.IDENTITY)
	root.rotation = Vector3(0, lies, 0)
	root.scale = Vector3.ONE
	var posed := false
	if thrown:
		throw_look.present(flying, at + middle, root.visible, Parts.CREAM, immediate, thrown_from)
		posed = throw_look.pose(reduced_motion)
	if posed: _shown = true
	else: place(Vector3(at.x, Floats.keel(style, at.y), at.z) if floating else at)
	# Set down it has its shadow again, where it now rests; afloat, its
	# waterline foam shows it, and in a throw's flight it has none.
	ContactShadows.set_off(root, floating or flying)
	# Every shadow layer gathers again when it moved on purpose, so only a
	# change of place asks (a world presented each tick leaves a still item be).
	var seen := root.global_transform if root.is_inside_tree() else Transform3D(Basis.IDENTITY, Vector3.INF)
	if not seen.is_equal_approx(_rested_seen):
		_rested_seen = seen
		ContactShadows.touch()

## Where it rests now (a deck it rests on moves it), a handoff aside.
func place(at: Vector3) -> void:
	_place = at
	_draw()

## At rest in a rack that stands it in its own way: `pose` is where, how turned and how big.
func stand(pose: Transform3D) -> void:
	_rack = pose
	root.basis = pose.basis.orthonormalized().scaled(Vector3.ONE * _size(pose.basis.get_scale().x))
	place(pose.origin)

## How far whoever walks by keeps off it while it lies on a floor, beyond a pip's own reach (m, kit/goes_round.gd): only the pip's
## feet are as low as it is.
func reach() -> float:
	var covers := footprint(style, Vector2(radius, radius) * 2.0)
	return FEET + minf(covers.x, covers.y) * 0.5 - Way.PIP

func moving() -> bool:
	return holder != null or _floating or _handoff_age < HANDOFF

## A frame on the world's clock: it follows its carrier, a float bobs unless
## motion is reduced, and a handoff eases on.
func advance(delta: float) -> void:
	_handoff_age = minf(_handoff_age + delta, HANDOFF)
	if holder != null: _follow()
	elif _rack != null: stand(_rack)
	elif _floating and not reduced_motion:
		_clock += delta
		_place = Vector3(_rest_at.x, Floats.keel(style, _rest_at.y, _clock, 0.0, false), _rest_at.z)
	_draw()

func moving_parts() -> Array[Node3D]:
	# A handle's pose turns under its root, which the fold already keeps whole.
	return [root]

## Whether the item rests fitted in a socket (a solid spot): a handle then
## stands with its stub in it, else lies on its side. Other styles keep one pose.
func fit(fitted: bool) -> void:
	if _pose != null: _pose.transform = Transform3D.IDENTITY if fitted else HANDLE_LIE
	if not fitted: turn(0.0)

## Turns a fitted handle `angle` radians about its stub (the winch it works turns its drum the same).
func turn(angle: float) -> void:
	if _spin != null: _spin.rotation.z = angle
