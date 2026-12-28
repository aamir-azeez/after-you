extends RefCounted
## World kit: pair tags, the small lettered tiles that tie a control (a pad, a
## lever, a selector, a receiver) to everything it moves. The pairs come from the
## stage's own wiring (pairs_of): its gates' pad_id, lever_id, second_lever_id,
## ball_pad_id and `when` references, and what is no crossing: a hoist, a basket or a
## raft on a current's leg, the sluice that stops one, a hatch a lever unbolts, a crane
## a board brakes. Each wired control gets the next letter A to J and a muted colour,
## shown at the control itself and at everything it moves, in every level, in full
## colour all the time: one letter an end, the same at both. A thing several controls
## move shows their letters side by side. While the live pip is at an input its letter
## is in the play screen's action pop-up too (prompt(), drawn by kit/pair_chip.gd).
##
## Where a letter sits:
## - on the model, where it has a post for one (post(): a hoist's, a wheel ride's, a crane's, a
##   sluice's; a light receiver's own lamp post, _plaque): a plate facing the camera, off to the
##   side where a mirror stands before the post;
## - else on a tile flat on the floor: beside the control, and at the crossing's entrance
##   or, without room there, its far end, before the barrier that shuts it; a LONG one, or one letter's that climbs a
##   STOREY, at both (a receiver's plate at an entrance does for the tile there). A control's own letter is always within
##   SHARED of it, and a control that stands at what it alone moves has one tile for the two of them.
## Every row lies on its own floor clear of the controls, the ownership marks, the decks
## and other rows. A receiver is a result, not an input: its plate lights only while one of
## its gates stands open, and its inputs are what a pip works to light it (_light_inputs:
## the mirrors and selectors on its paths, the pads and levers that light their lamps),
## which carry its letter in the pop-up and on a tile beside them, and show its pair near.
## A world overrides with skip() (only a control that stands on the very thing it moves)
## and tag() (a tile on a sign it builds itself); it supplies the floor
## point of a control (_pair_control_anchor), of a gate's crossing's ends,
## the entrance first (_pair_gate_anchors), a receiver's lamp post
## (_pair_receiver_post: {top, radius}) and anything else of its own a tile keeps clear of
## (_pair_keep_clear: discs {centre, radius} or {rect}, with an optional y).
##
## States, from the snapshot alone and per tile: at rest (the whole colour, an ink letter),
## near (a lighter face) while either spirit stands within NEAR_CM of one of the
## pair's inputs on its floor, and lit (a bright glowing fill, its ink letter,
## and a pool of warm light around the tile): a lever's or pad's tiles while
## it is on or held; a selector's or receiver's tile at a gate only while that
## gate stands open at a value it asks of the selector, so a selector lights
## the one gate end its value opens; a receiver's plate while any of its
## gates is open. The world
## hands the stage over with prepare() and the tiles are laid out when first
## shown or read, after every world has built its own scenery.
## Past ten pairs the letters start again with a band down the tile's edge
## (the left for K to T, both edges for the next ten), the colours repeating.
##
## Look: a rounded letter (the game's Fredoka) on the pair's colour, set in a
## small token whose frame follows the level's "tag" prop slot (a dressing's
## "tag", content/dressing/prop_styles.gd): a painted tile with a raised cream
## border, a little wooden plaque or a stone tile. Only the frame changes; the
## letter and the colour are the same in every style.
##
## Presentation only: built from the hashed stage and fed the snapshot;
## nothing here feeds the simulation, a recording or a checkpoint, so a replay
## shows what play showed. Cost: one mesh and one material per stage (a sign
## tile adds one small mesh, a post's plate a small mesh and four
## shared-material parts); present() works out the states, a few distance
## checks, and sets the material only when they change. What lights a
## receiver is traced once per stage, every way its mirrors and selectors can turn. The letter meshes, the
## pop-up's font and the shader are made once a session and let go through
## SessionRelease. The pop-up chip redraws only when its letter or state changes.
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
## Finding a clear spot on the floor, shared with the ownership marks.
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
## The game's own light rule, to find the mirrors that light a receiver.
const BeamField = preload("res://core/beam_field.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
## The camera's angle, which a plaque faces.
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const SHADER := preload("res://presentation/kit/pair_tags.gdshader")
## A tile is TAG across; tiles keep GAP from each other and from what they avoid.
const TAG := 0.42
## A busy stage's tiles are all SMALL_TAG across instead: one where BUSY letters or more are wanted within
## BUSY_REACH (m) of one of them on its floor (crowding). One size for the whole stage, from its layout.
const SMALL_TAG := 0.34
const BUSY := 5
const BUSY_REACH := 1.0
const GAP := 0.05
## The places of one pair closer than this (same floor) join one row, and a control's own
## place joins what it alone moves from SHARED away: it stands at it, so one letter does for both, as long as that letter
## lies within SHARED of the control. Where several controls work a thing each keeps its own tile beside the row.
## Crossings the same controls move, their entrances under NEIGHBOURS apart, share one row.
const CLUSTER := 0.48
const SHARED := 0.9
const NEIGHBOURS := 1.4
## A crossing longer than this shows its letters at both ends: from one the other is out of sight.
const LONG := 8.0
## So does one letter's crossing whose ends lie this much (m) over each other: each has its own floor and its own
## barrier. A row of several is said once, at the foot: a shorter climb's ends are both in view.
const STOREY := 0.6
## A row of more tiles than this folds into two lines.
const LINE_MAX := 3
## Every layer (rim, face, bands, letter) lies this far over the floor: over
## everything a floor draws on its walking surface (its seams, planks and
## trims, Surfaces.RELIEF_TOP) by more than the depth buffer tells apart, and
## under a spirit's ground shadow (24 mm). The layers write no depth and draw
## in order, so they share the height.
const LIFT := FloorSpots.LIFT
## The token: its coloured face is FACE of the tile across, a rounded square
## set a little up in its frame, whose darker edge shows EDGE below it so the
## frame looks raised. The letter is LETTER_SHARE of the face tall.
const FACE := 0.82
const FACE_ROUND := 0.16
const FACE_UP := 0.007
const RIM := 0.012
const EDGE := 0.011
const LETTER_SHARE := 0.72
const LETTER_HEIGHT := TAG * FACE * LETTER_SHARE
## The game's rounded UI letter, made flat once per letter.
const FONT := preload("res://assets/fonts/fredoka.ttf")
## Frames by the tag slot's style (prop_styles.gd SLOTS.tag): its colour and
## outline (a rounded square of `round` of the tile, or the chipped stone);
## the plaque adds two plank lines, two nail heads and a light rim round the face, which
## a face near the wood's or a floor's colour needs.
const FRAMES := {
	&"painted_tile": {"colour": Color("f6efd8"), "round": 0.24},
	&"wooden_plaque": {"colour": Color("b0845c"), "round": 0.075, "planks": true, "rim": Color("f6efd8")},
	&"stone_tile": {"colour": Color("c4beb2"), "chipped": true},
}
const DEFAULT_FRAME := &"painted_tile"
## A chipped stone outline, as shares of the tile from its centre, clockwise from above.
const CHIPPED := [Vector2(-0.442, -0.467), Vector2(0.392, -0.475), Vector2(0.475, -0.392), Vector2(0.467, 0.408), Vector2(0.375, 0.475), Vector2(-0.408, 0.467), Vector2(-0.475, 0.375), Vector2(-0.467, -0.408)]
const BAND := 0.018
const LETTERS := "ABCDEFGHIJ"
## Ten muted colours, each at least 20 (CIE76) from the others and from the
## owners' gold and teal (tests/test_pair_tags.gd measures it).
const PALETTE := [Color("c8806a"), Color("8fa87a"), Color("6f8fb0"), Color("c9a443"), Color("9c7aa3"), Color("4f8a8c"), Color("d99fac"), Color("7a7438"), Color("8a6a52"), Color("c2b6e6")]
const INK := Color("2f3534")
## The three states' look: every number the shader (pair_tags.gdshader) uses,
## checked apart by tests/test_pair_tags.gd. At rest: the pair's own colour. Near: its
## face NEAR_LIGHTEN toward PALE. Lit: the fill LIT_LIGHTEN toward WARM and
## glowing at LIT_GLOW, the letter still ink, and a pool of GLOW light HALO
## times the tile across under it, GLOW_ALPHA strong at its centre. The pool
## stops half way to any other tile on its floor (glow_reach), so a glow never
## lies under a neighbour and an unlit tile beside a lit one stays unlit.
const NEAR_LIGHTEN := 0.3
const PALE := Color("fff8e0")
const LIT_LIGHTEN := 0.45
const LIT_GLOW := 0.5
const WARM := Color("ffdc94")
const GLOW := Color("ffe696")
const HALO := 2.4
const GLOW_ALPHA := 0.9
## Tiles this near in height share a floor for the pool's reach.
const GLOW_FLOOR := 0.3
## A post's plate: metal, on a short arm, clamped to the post
## PLAQUE_UP over its foot (on a shorter post PLAQUE_BELOW_TOP under its
## top, never under PLAQUE_LOW), turned to face the camera, PLAQUE_MARGIN wider than its
## tiles all round with a darker rim and clamp.
const PLAQUE_UP := 1.1
const PLAQUE_BELOW_TOP := 0.45
const PLAQUE_LOW := 0.3
const PLAQUE_MARGIN := 0.025
## A mirror hides a plate less than this (m) behind it, this far to either side of its middle.
const MIRROR_BEFORE := 1.6
const MIRROR_HALF := 0.2
const PLAQUE_METAL := Color("697a88")
## The shader's uniforms, by name (pair_tags.gdshader).
const LOOK := {&"near_lighten": NEAR_LIGHTEN, &"pale": PALE, &"lit_lighten": LIT_LIGHTEN, &"lit_glow": LIT_GLOW, &"warm": WARM, &"glow": GLOW, &"glow_alpha": GLOW_ALPHA}
## The shader keeps a state for this many tiles (a pair's tile in a row, or on
## a sign); past MAX_PAIRS (three bands) a stage warns, and tiles from the last
## slot on share its state.
const MAX_STATES := 64
const MAX_PAIRS := 30
## Receivers are traced every way the stage's mirrors and light selectors can
## turn, at most this many traces; a control that would pass it is not traced.
const LIGHT_WAYS := 1024
## A spirit this close (cm, across the floor) and this near in height (under a
## terrace's step) shows its pair.
const NEAR_CM := 120
const NEAR_HEIGHT_CM := 40
## Where a row may go from its place, nearest first: its place, then steps of
## STEP in eight directions, out to RINGS steps.
const STEP := 0.12
const RINGS := 12
## The steps looked at first: most rows have room this near.
const CLOSE_RINGS := 5
## A control with no room on its own floor shows its tile on a floor this near, and a moved
## thing over water on the nearest shore within ASHORE.
const BESIDE := 1.0
## A pad wider than this (m, its radius) takes up its floor: its letter lies within SHARED of its edge, not its middle.
const WIDE := 0.4
const ASHORE := 4.0
## A platform is drawn up to this far (m) past its stop.
const PLATFORM_OVER := 0.11
## Which end of a pair a hand-placed tile marks.
const CONTROL := &"control"
const GATE := &"gate"
const SIGN := &"sign"
## Gate keys that name a control, besides a `when` tree.
const GATE_KEYS := ["pad_id", "lever_id", "second_lever_id", "ball_pad_id"]
## The stage lists an input may come from (the receivers from its optics).
const GROUPS := ["pressure_pads", "ball_pads", "levers", "controls", "receivers"]
## Inputs whose letter the action pop-up carries as well:
## levers and selectors (worked with the action button) and pressure pads (a
## pip stands on them).
const PROMPTED := ["levers", "controls", "pressure_pads"]
const PLAQUED := "receivers"
## The pop-up's chip, in the play screen's canvas pixels (1280 by 720 at the
## least): CHIP across, the letter LETTER_SHARE of its face tall, so on a
## 2400 by 1080 phone it is about 72 px with a letter about 30 px tall.
const CHIP := 48.0
## A lit chip: its face CHIP_LIT_LIGHTEN toward WARM and CHIP_LIT_BRIGHT
## brighter, keeping the pair's hue, inside a ring of amber light CHIP_GLOW
## (deeper than the floor's glow, to show on the cream button).
const CHIP_LIT_LIGHTEN := 0.3
const CHIP_LIT_BRIGHT := 1.18
const CHIP_GLOW := Color("f2b13c")

## Letter geometry ([positions, triangle indices] lying flat, LETTER_HEIGHT tall, centred), by letter.
static var _letters: Dictionary = {}
## The pop-up's letter font (FONT at the tiles' weight), made once.
static var _chip_font: FontVariation

var _world: Node3D
var _skips: Array = []
var _signs: Array = []
## The posts the world's pieces offer (post()): [{ids, at, parent, post}].
var _posts: Array = []
## Where the stage's mirrors stand, across the floor (_arm).
var _mirrors: Array = []
var _pairs: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
## How far across this stage's tiles are (size_for).
var _tag := TAG
## The rows before a place was found for each (_layout), which the places baked are good for.
var _asked: Array = []
## What the tiles were last worked out from (present): the gates and controls, where the spirits stood, and which tiles glow.
var _seen_gates: Array = []
var _seen_spots: Array = []
var _lit: Array = []
## Every tile drawn, by its state slot: {pair (index), gates (route ids)}.
var _tiles: Array[Dictionary] = []
var _material: ShaderMaterial
var _node: MeshInstance3D
## Every node the kit drew this stage (the tiles, signs' tiles and plaques),
## taken down by clear().
var _made: Array[Node] = []
var _states := PackedVector2Array()
var _next := PackedVector2Array()
## The stage waiting to be laid out (prepare()), until it is first shown or read.
var _view: Dictionary = {}
## This level's frame (FRAMES), from its dressing's tag style.
var _frame: StringName = DEFAULT_FRAME

func _init(world: Node3D = null) -> void:
	_world = world

## A new stage: its overrides, pairs and tiles start over, their nodes taken
## down (a world that keeps its terrain between stages keeps no stale tile).
func clear() -> void:
	for node: Node in _made:
		if not is_instance_valid(node): continue
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.queue_free()
	_made.clear()
	_skips.clear()
	_signs.clear()
	_posts.clear()
	_pairs.clear()
	_rows.clear()
	_asked = []
	_tag = TAG
	_tiles.clear()
	_material = null
	_node = null
	_states = PackedVector2Array()
	_view = {}

## The nodes the kit drew this stage.
func made() -> Array[Node]:
	return _made.duplicate()

## Leaves out control `control_id` (everything it moves when `gate_id` is ""), or every
## control of what `gate_id` names when `control_id` is "": only for a control that stands on the
## very thing it moves (PAIR_TAG_OVERRIDES, tests/test_shared_paths.gd).
func skip(control_id: String, gate_id: String = "") -> void:
	_skips.append([control_id, gate_id])

## A tile the world places itself, on a sign it builds (side SIGN): `at` in
## `parent`'s space, lying in the parent's x and z.
func tag(control_id: String, side: StringName, at: Vector3, parent: Node3D) -> void:
	if side == SIGN: _signs.append({"control": control_id, "at": at, "parent": parent})

## A post of something that moves (`ids`: the crossings it stands for, or a move's id, _moves),
## where the letters of whatever moves it hang on one plate facing the camera: `at` its foot and `post`
## {top, radius, up (how high the plate hangs, else PLAQUE_UP), arm (which way it hangs, else _arm)} in `parent`'s
## space. It takes the place of the tiles those would have. A control's id is its own letter, for one with no room
## on a floor beside it (a bucket down a well).
func post(ids: Array, at: Vector3, parent: Node3D, post_size: Dictionary) -> void:
	_posts.append({"ids": ids, "at": at, "parent": parent, "post": post_size})

## Whether a post carries the letters of what `id` names, or the control `id`'s own.
func posted(id: String) -> bool:
	return _posts.any(func(entry: Dictionary) -> bool: return id in entry.ids and is_instance_valid(entry.parent))

## The stage's pairs, from `view`'s wiring: {control, entity, kind (lever,
## pad or other), group (the GROUPS list it comes from), prompted (its letter
## shows in the action pop-up too), gates (route dictionaries), moves (what it moves that is
## no crossing, _moves),
## values (route or move id -> the values a gate needs of a selector, [] for any),
## inputs (what a pip works for it: [{id, entity, group}], the control itself,
## or what lights a receiver), index}, in the order the gates meet them.
static func pairs_of(view: Dictionary, skips: Array = []) -> Array[Dictionary]:
	var groups: Dictionary = {}
	var entities := _entities(view, groups)
	var routes: Dictionary = {}
	for route: Dictionary in view.get("bridges", []) + view.get("stairs", []): routes[str(route.id)] = route
	var found: Array[Dictionary] = []
	var by_control: Dictionary = {}
	var pair_of := func(control: String) -> Dictionary:
		if not by_control.has(control):
			by_control[control] = {"control": control, "entity": entities[control], "kind": _kind(view, control), "group": groups[control], "prompted": groups[control] in PROMPTED, "gates": [], "moves": [], "values": {}, "index": found.size()}
			found.append(by_control[control])
		return by_control[control]
	for gate: Dictionary in view.get("gates", []):
		var route_id := str(gate.get("route_id", ""))
		if not routes.has(route_id): continue
		for control: String in references(gate):
			if not entities.has(control) or skipped(skips, control, route_id): continue
			var pair: Dictionary = pair_of.call(control)
			if routes[route_id] not in pair.gates: pair.gates.append(routes[route_id])
			pair.values[route_id] = _values(gate.get("when", {}), control)
	for move: Dictionary in _moves(view):
		for control: String in move.by:
			if not entities.has(control) or skipped(skips, control, move.id): continue
			var pair: Dictionary = pair_of.call(control)
			if not pair.values.has(move.id): pair.moves.append(move)
			pair.values[move.id] = pair.values.get(move.id, []) + move.by[control]
	var lights := _light_inputs(view)
	for pair: Dictionary in found:
		# A receiver nothing a pip works lights (a fixed beam) is read at itself.
		var ids: Array = lights.get(pair.control, [pair.control]) if pair.group == "receivers" else [pair.control]
		pair["inputs"] = ids.filter(func(id: String) -> bool: return entities.has(id)).map(func(id: String) -> Dictionary: return {"id": id, "entity": entities[id], "group": groups[id]})
	return found

## What the stage's controls move that is no crossing: [{id, at (its place, terrain space), by (control id ->
## the values it asks of a selector, [] for any)}]:
## - "stop:<spot>", the sluice gate across a current's leg from an item spot;
## - "current:<spot>", what a leg carries off that spot (a hoist's sack, a basket, the stream's raft). A
##   control that works the leg's sluice too shows on the sluice alone;
## - "drop:<id>", a hatch a lever unbolts or a gate opens;
## - "swing:<id>", a crane a board brakes.
static func _moves(view: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var spots: Dictionary = {}
	for spot: Dictionary in view.get("item_spots", []): spots[str(spot.id)] = _place_of(spot.position_cm, float(spot.get("height_cm", 0)) / 100.0)
	var add := func(id: String, at: Vector3, by: Dictionary) -> void:
		for move: Dictionary in found:
			if move.id != id: continue
			for control: String in by: move.by[control] = move.by.get(control, []) + by[control]
			return
		if not by.is_empty(): found.append({"id": id, "at": at, "by": by})
	var stops: Dictionary = {}
	for leg: Dictionary in view.get("current_legs", []):
		for control: String in predicate_references(leg.get("stop", {})):
			add.call("stop:" + str(leg.from), spots.get(str(leg.from), Vector3.INF), {control: []})
			stops[control + ">" + str(leg.from)] = true
	for leg: Dictionary in view.get("current_legs", []):
		var by: Dictionary = {}
		if leg.has("control_id"): by[str(leg.control_id)] = [str(leg.value)] if leg.has("value") else []
		for control: String in predicate_references(leg.get("when", {})):
			if not by.has(control) and not stops.has(control + ">" + str(leg.from)): by[control] = _values(leg.when, control)
		add.call("current:" + str(leg.from), spots.get(str(leg.from), Vector3.INF), by)
	for drop: Dictionary in view.get("drops", []):
		var by: Dictionary = {}
		if not str(drop.get("requires_lever", "")).is_empty(): by[str(drop.requires_lever)] = []
		for gate: Dictionary in view.get("gates", []):
			if str(gate.get("route_id", "")) != str(drop.id): continue
			for control: String in references(gate): by[control] = _values(gate.get("when", {}), control)
		if by.is_empty(): continue
		var height := 0.0
		for island: Dictionary in view.get("islands", []):
			if str(island.id) == str(drop.get("surface_id", "")): height = float(island.get("height_cm", 0)) / 100.0
		for bridge: Dictionary in view.get("bridges", []):
			if str(bridge.id) == str(drop.get("surface_id", "")): height = float(bridge.get("height_cm", 0)) / 100.0
		var r: Array = drop.rect_cm
		add.call("drop:" + str(drop.id), _place_of([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5], height), by)
	for swing: Dictionary in view.get("swings", []):
		var under := -INF
		for floor: Dictionary in FloorSpots.floors_of(view):
			if (floor.rect as Rect2).grow(BESIDE).has_point(Vector2(swing.pivot_cm[0], swing.pivot_cm[1]) / 100.0): under = maxf(under, float(floor.y))
		var by: Dictionary = {}
		for control: String in predicate_references(swing.get("brake", {})): by[control] = []
		add.call("swing:" + str(swing.id), _place_of(swing.pivot_cm, under), by)
	return found

static func _place_of(cm: Array, height: float) -> Vector3:
	return Vector3(float(cm[0]) / 100.0, height, float(cm[1]) / 100.0)

## Per receiver, what a pip works to light it (LightPieces' rules, traced by
## BeamField, the game's own rule), in the stage's order: the turnable
## mirrors (controls of kind mirror) and the selectors whose optics set a
## lamp or mirror on any path that lights it, every way they can turn, then
## the pads and levers that light those lamps (their lit_when): receiver id
## -> [control ids].
static func _light_inputs(view: Dictionary) -> Dictionary:
	var field: Variant = view.get("optical_field", view.get("optics", {}))
	if not field is Dictionary or (field as Dictionary).get("emitters", []).is_empty(): return {}
	# Each control that changes the light: its id, the optical ids it sets and
	# the BeamField overrides of each of its values.
	var turners: Array[Dictionary] = []
	var ways := 1
	for control: Dictionary in view.get("controls", []):
		var choices: Array = []
		if str(control.get("kind", "")) == "mirror":
			choices = ["slash", "backslash"].map(func(way: String) -> Dictionary: return {str(control.id): {"orientation": way}})
		elif control.get("optics") is Dictionary and not (control.optics as Dictionary).is_empty():
			choices = control.get("values", []).map(func(value: Variant) -> Dictionary: return control.optics.get(str(value), {}))
		if choices.is_empty() or ways * choices.size() > LIGHT_WAYS: continue
		ways *= choices.size()
		var sets: Array = []
		for choice: Dictionary in choices:
			for id: String in choice:
				if id not in sets: sets.append(id)
		turners.append({"id": str(control.id), "sets": sets, "choices": choices})
	var lit_when: Dictionary = view.get("lit_when", {})
	var found: Dictionary = {}
	for way in range(ways):
		var overrides: Dictionary = {}
		var rest := way
		for turner: Dictionary in turners:
			var choice: Dictionary = turner.choices[rest % turner.choices.size()]
			@warning_ignore("integer_division")
			rest /= turner.choices.size()
			for id: String in choice: overrides[id] = (overrides.get(id, {}) as Dictionary).merged(choice[id], true)
		var light := BeamField.evaluate(field, overrides)
		if not bool(light.get("valid", false)): continue
		for receiver: String in light.signals:
			if not light.signals[receiver]: continue
			if not found.has(receiver): found[receiver] = []
			for segment: Dictionary in light.segments:
				if segment.emitter_id not in light.sources[receiver]: continue
				for turner: Dictionary in turners:
					if (segment.emitter_id in turner.sets or (segment.hit_kind == "mirror" and segment.hit_id in turner.sets)) and turner.id not in found[receiver]: found[receiver].append(turner.id)
			for emitter: String in light.sources[receiver]:
				for id: String in predicate_references(lit_when.get(emitter, {})):
					if id not in found[receiver]: found[receiver].append(id)
	var order: Array = turners.map(func(turner: Dictionary) -> String: return turner.id)
	for receiver: String in found.keys():
		var switches: Array = found[receiver].filter(func(id: String) -> bool: return id not in order)
		found[receiver] = order.filter(func(id: String) -> bool: return id in found[receiver]) + switches
		if found[receiver].is_empty(): found.erase(receiver)
	return found

## The controls a gate names: its GATE_KEYS and every reference in its `when` tree.
static func references(gate: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for key: String in GATE_KEYS:
		var id := str(gate.get(key, ""))
		if not id.is_empty() and id not in found: found.append(id)
	for id: String in predicate_references(gate.get("when", {})):
		if id not in found: found.append(id)
	return found

## The controls a `when` predicate reads, nested all and any included.
static func predicate_references(predicate: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for key: String in ["control_id", "signal_id", "pad_id", "lever_id"]:
		if predicate.has(key) and str(predicate[key]) not in found: found.append(str(predicate[key]))
	for key: String in ["all", "any"]:
		for child: Dictionary in predicate.get(key, []):
			for id: String in predicate_references(child):
				if id not in found: found.append(id)
	# Rules 20: a control a gate wants off (a lit fog lantern floods its path) still works it.
	if predicate.get("not") is Dictionary:
		for id: String in predicate_references(predicate["not"]):
			if id not in found: found.append(id)
	return found

## The values a `when` predicate asks of control `id` ([] when it asks none).
static func _values(predicate: Dictionary, id: String) -> Array:
	var found: Array = []
	if str(predicate.get("control_id", "")) == id and predicate.has("value"): found.append(str(predicate.value))
	for key: String in ["all", "any"]:
		for child: Dictionary in predicate.get(key, []):
			for value: String in _values(child, id):
				if value not in found: found.append(value)
	return found

## Pair `index`'s letter, band (0 for A to J, 1 for the next ten...) and colour.
static func letter_of(index: int) -> String:
	return LETTERS[index % LETTERS.length()]

static func band_of(index: int) -> int:
	return index / LETTERS.length()

static func colour_of(index: int) -> Color:
	return PALETTE[index % PALETTE.size()]

## Takes the stage to lay out once everything else on it is built: when it
## is first shown (present) or read (placed, states).
func prepare(view: Dictionary) -> void:
	_view = view

## Lays the stage out now instead of at its first present (island_world lay_marks).
func lay() -> void:
	_ensure_built()

func _ensure_built() -> void:
	if _view.is_empty(): return
	var view := _view
	_view = {}
	build(view)

## Works out the stage's pairs, lays out their tiles and draws them under the
## world's terrain, now.
func build(view: Dictionary) -> void:
	_pairs = pairs_of(view, _skips)
	_mirrors = view.get("controls", []).filter(func(control: Dictionary) -> bool: return str(control.get("kind", "")) == "mirror").map(func(control: Dictionary) -> Vector2: return _flat(_world.call(&"_pair_control_anchor", control)))
	_seen_gates = []
	if _pairs.size() > MAX_PAIRS: push_warning("PairTags: %d pairs on one stage; past %d their tiles share a state and their bands crowd the letter" % [_pairs.size(), MAX_PAIRS])
	_rows = _layout(view)
	# One state slot per tile, so each lights for its own gates.
	_tiles.clear()
	var centres: Array = []
	for row: Dictionary in _rows:
		row["slots"] = {}
		for slot in range(row.pairs.size()):
			var index: int = row.pairs[slot]
			row.slots[index] = _tiles.size()
			_tiles.append({"pair": index, "gates": row.gates[index]})
			centres.append(_slot_at(row, slot))
	# Each tile's pool of light, kept off every other tile.
	var reaches := glow_reach(centres, _tag)
	var next := 0
	for row: Dictionary in _rows:
		row["reach"] = {}
		for index: int in row.pairs:
			row.reach[index] = reaches[next]
			next += 1
	var dressing: Variant = _world.get("dressing") if _world != null else null
	_frame = StringName(str(dressing.get("tag", DEFAULT_FRAME))) if dressing is Dictionary else DEFAULT_FRAME
	if not FRAMES.has(_frame): _frame = DEFAULT_FRAME
	_states.resize(MAX_STATES)
	_states.fill(Vector2.ZERO)
	var plates := _plates()
	if _tiles.size() + _signs.size() + plates.reduce(func(sum: int, plate: Dictionary) -> int: return sum + plate.pairs.size(), 0) > MAX_STATES: push_warning("PairTags: more tiles than the shader's %d states; the last ones share one" % MAX_STATES)
	_material = _look()
	if not _rows.is_empty():
		_node = MeshInstance3D.new()
		_node.name = "PairTags"
		_node.mesh = _bake(_rows)
		_node.material_override = _material
		_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Measured row by row, like a folded batch: one mesh spanning floors at
		# several heights is still only flat tiles to code that looks for scenery.
		_node.set_meta(StaticBatch.PARTS_META, _rows.map(func(row: Dictionary) -> Array: return [Transform3D(Basis.IDENTITY, row.at), AABB(Vector3(-(row.rect as Rect2).size.x * 0.5, 0, -(row.rect as Rect2).size.y * 0.5), Vector3((row.rect as Rect2).size.x, LIFT, (row.rect as Rect2).size.y))]))
		_world.get("terrain").add_child(_node)
		_made.append(_node)
	for sign: Dictionary in _signs:
		var pair := _pair(str(sign.control))
		if pair.is_empty() or not is_instance_valid(sign.parent): continue
		var node := MeshInstance3D.new()
		node.name = "PairTagSign"
		# A sign's tile glows on its own face: no pool of light in the air.
		node.mesh = _bake([{"at": sign.at, "pairs": [pair.index], "slots": {pair.index: _tiles.size()}, "columns": 1, "tag": _tag}], false)
		_tiles.append({"pair": pair.index, "gates": _ids_of(pair)})
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(sign.parent as Node3D).add_child(node)
		_made.append(node)
	for plate: Dictionary in plates: _plaque(plate)

## Every plate on a post: {name, parent, at, post, pairs (indices left to right), gates (index -> what of the pair's
## it stands for), arm (_arm)}: each receiver's on its lamp post, and each post a piece offers whose thing a control
## moves.
func _plates() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for pair: Dictionary in _pairs:
		if pair.group == PLAQUED: found.append({"name": str(pair.control), "parent": _world.get("terrain"), "at": pair.anchor, "post": _world.call(&"_pair_receiver_post", pair.entity), "pairs": [pair.index], "gates": {pair.index: _ids_of(pair)}})
	for entry: Dictionary in _posts:
		if not is_instance_valid(entry.parent): continue
		var plate := {"name": str(entry.ids[0]).validate_node_name(), "parent": entry.parent, "at": entry.at, "post": entry.post, "pairs": [], "gates": {}}
		for pair: Dictionary in _pairs:
			var moved := _ids_of(pair).filter(func(id: String) -> bool: return id in entry.ids)
			if moved.is_empty() and pair.control not in entry.ids: continue
			plate.pairs.append(pair.index)
			plate.gates[pair.index] = moved
		if not plate.pairs.is_empty(): found.append(plate)
	for plate: Dictionary in found:
		plate["tag"] = _tag
		plate["arm"] = _arm(plate)
	return found

## Which way `plate`'s board hangs off its post, and how far (m across the floor): toward the camera, or off to the side
## that a mirror standing before the post leaves clear.
func _arm(plate: Dictionary) -> Vector2:
	if plate.post.has("arm"): return plate.post.arm
	var toward := _flat(_camera_from()).normalized()
	var across := Vector2(toward.y, -toward.x)
	var wide := _side(plate).x * 0.5
	var aside := across * (float(plate.post.radius) + wide + 0.02)
	var best := toward * _out(plate)
	var least := INF
	for arm: Vector2 in [best, aside, -aside] if plate.parent == _world.get("terrain") else []:
		var hid := 0.0
		for mirror: Vector2 in _mirrors:
			var off := mirror - _flat(plate.at) - arm
			if off.dot(toward) > 0.0 and off.dot(toward) < MIRROR_BEFORE: hid += maxf(0.0, wide + MIRROR_HALF - absf(off.dot(across)))
		if hid < least - 0.001:
			least = hid
			best = arm
	return best

## The ids of everything `pair` moves: its crossings, then its moves.
static func _ids_of(pair: Dictionary) -> Array:
	return (pair.gates as Array).map(func(route: Dictionary) -> String: return str(route.id)) + (pair.moves as Array).map(func(move: Dictionary) -> String: return str(move.id))

## The tiles' material: the kit's LOOK, reading the stage's states.
func _look() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	# Under the spirits' ground shadows, which are see-through too.
	material.render_priority = -1
	for uniform: StringName in LOOK:
		material.set_shader_parameter(uniform, LOOK[uniform])
	material.set_shader_parameter(&"states", _states)
	return material

## A plate on its post (_plates), PLAQUE_UP over the post's foot, facing the camera:
## an arm out from a clamp round the post, a plate with a darker rim leaning
## back until it faces the camera, its top edge clear of the post, and on it
## the pairs' tiles side by side.
func _plaque(plate: Dictionary) -> void:
	var under: Node3D = plate.parent
	var facing := _camera_from().normalized()
	var lean := _lean()
	var side := _side(plate)
	var radius := float(plate.post.radius)
	# Where the board hangs, in the mount's space: its z runs toward the camera, its x across.
	var turn := atan2(facing.x, facing.z)
	var hang := (plate.arm as Vector2).rotated(turn)
	var out := hang.length()
	var mount := Node3D.new()
	mount.name = "PairTagPlaque_" + str(plate.name)
	mount.position = _hung(plate)
	mount.rotation.y = turn - (0.0 if under == _world.get("terrain") else under.rotation.y)
	under.add_child(mount)
	_made.append(mount)
	Primitives.mesh_node(Primitives.cached_box(Vector3(0.035, 0.035, out)), Primitives.shared_material(PLAQUE_METAL.darkened(0.15)), Vector3(hang.x, 0, hang.y) * 0.5, mount).rotation.y = atan2(hang.x, hang.y)
	Primitives.mesh_node(Primitives.cached_shape(Primitives.cylinder_mesh(radius + 0.025, 0.06)), Primitives.shared_material(PLAQUE_METAL.darkened(0.25)), Vector3(0, 0.07, 0), mount)
	var board := Node3D.new()
	board.position = Vector3(hang.x, 0, hang.y)
	board.rotation.x = lean
	mount.add_child(board)
	Primitives.mesh_node(Primitives.cached_box(Vector3(side.x, 0.022, side.y)), Primitives.shared_material(PLAQUE_METAL), Vector3(0, -0.012, 0), board)
	Primitives.mesh_node(Primitives.cached_box(Vector3(side.x + 0.035, 0.03, side.y + 0.035)), Primitives.shared_material(PLAQUE_METAL.darkened(0.3)), Vector3(0, -0.03, 0), board)
	var row := {"at": Vector3.ZERO, "pairs": plate.pairs, "slots": {}, "columns": _columns(plate.pairs.size()), "tag": _tag}
	for index: int in plate.pairs:
		row.slots[index] = _tiles.size()
		_tiles.append({"pair": index, "gates": plate.gates[index]})
	var tile := MeshInstance3D.new()
	tile.name = "PairTagPlaqueTile"
	# The tiles glow on their own faces: no pool of light in the air.
	tile.mesh = _bake([row], false)
	tile.material_override = _material
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.add_child(tile)
	ContactShadows.raised(mount)

## How far a plate leans back to face the camera, its board's size, how far out from the post it hangs, and where on it.
func _lean() -> float:
	var from := _camera_from()
	return atan2(Vector2(from.x, from.z).length(), from.y)

static func _side(plate: Dictionary) -> Vector2:
	return _size(plate.pairs.size(), _columns(plate.pairs.size()), float(plate.get("tag", TAG))) + Vector2(PLAQUE_MARGIN, PLAQUE_MARGIN) * 2.0

func _out(plate: Dictionary) -> float:
	return float(plate.post.radius) + _side(plate).y * 0.5 * cos(_lean()) + 0.02

static func _hung(plate: Dictionary) -> Vector3:
	return plate.at + Vector3(0, clampf(float(plate.post.top) - float(plate.at.y) - PLAQUE_BELOW_TOP, PLAQUE_LOW, float(plate.post.get("up", PLAQUE_UP))), 0)

## Each plate's board as a thing over the floor it hides (FloorSpots.hidden).
func _boards() -> Array:
	var terrain: Variant = _world.get("terrain")
	if not terrain is Node3D: return []
	return _plates().map(func(plate: Dictionary) -> Dictionary:
		var at: Vector3 = (terrain as Node3D).global_transform.affine_inverse() * ((plate.parent as Node3D).global_transform * _hung(plate))
		# Its board leans back: as deep across the floor as it leans, with the frame and a gap round it.
		var side := _side(plate) + Vector2.ONE * (0.035 + GAP * 2.0)
		var middle: Vector2 = _flat(at) + plate.arm
		var up := side.y * 0.5 * sin(_lean())
		var deep := side.y * cos(_lean())
		return {"rect": Rect2(middle - Vector2(side.x, deep) * 0.5, Vector2(side.x, deep)), "low": at.y - up, "high": at.y + up})

## Every tile the stage shows: {control, letter, band, index, sides (CONTROL
## and or GATE), gates (route ids), at (terrain space, the floor under its
## centre), size (how far across it is), row (its row's rect across the floor), squeezed (no clear place),
## glow (the floor its pool of light may cover while lit, glow_reach)}.
func placed() -> Array[Dictionary]:
	_ensure_built()
	var found: Array[Dictionary] = []
	for row: Dictionary in _rows:
		for slot in range(row.pairs.size()):
			var index: int = row.pairs[slot]
			var pair: Dictionary = _pairs[index]
			found.append({"control": pair.control, "letter": letter_of(index), "band": band_of(index), "index": index, "sides": row.sides[index], "gates": row.gates[index], "at": _slot_at(row, slot), "row": row.rect, "squeezed": row.squeezed, "clash": row.clash, "size": float(row.get("tag", TAG)), "glow": _glow_rect(_slot_at(row, slot), row.reach[index])})
	return found

## The overrides the world declared this stage: [control, gate] per skip().
func skips() -> Array:
	return _skips.duplicate(true)

## The pairs' states now: control -> {clear, lit}, clear or lit when any of
## its tiles is; and per tile, tile_states().
func states() -> Dictionary:
	_ensure_built()
	var found: Dictionary = {}
	for pair: Dictionary in _pairs: found[pair.control] = {"clear": false, "lit": false}
	for state: Dictionary in tile_states():
		var shown: Dictionary = found[state.control]
		shown.clear = shown.clear or state.clear
		shown.lit = shown.lit or state.lit
	return found

## How far each tile's pool of light reaches from `centres` (tile centres,
## terrain space), each way: Vector4(-x, +x, -z, +z). HALO's whole pool where
## the floor is open; toward another tile on its floor (GLOW_FLOOR) only half
## way to it, so no glow lies under a neighbour and two lit neighbours keep a
## dark seam between their pools.
static func glow_reach(centres: Array, tag: float = TAG) -> Array[Vector4]:
	var full := tag * HALO * 0.5
	var found: Array[Vector4] = []
	for index in range(centres.size()):
		var at: Vector3 = centres[index]
		var reach := Vector4(full, full, full, full)
		for other in range(centres.size()):
			var d: Vector3 = centres[other] - at
			if other == index or absf(d.y) > GLOW_FLOOR: continue
			if not _glow_rect(at, reach).intersects(Rect2(d.x + at.x - tag * 0.5, d.z + at.z - tag * 0.5, tag, tag)): continue
			# Trimmed on the side the other tile lies most toward.
			if absf(d.x) >= absf(d.z):
				var half := maxf(absf(d.x) * 0.5, tag * 0.5)
				if d.x > 0.0: reach.y = minf(reach.y, half)
				else: reach.x = minf(reach.x, half)
			else:
				var half := maxf(absf(d.z) * 0.5, tag * 0.5)
				if d.z > 0.0: reach.w = minf(reach.w, half)
				else: reach.z = minf(reach.z, half)
		found.append(reach)
	return found

## The floor (x, z) a pool reaching `reach` (glow_reach) round `at` covers.
static func _glow_rect(at: Vector3, reach: Vector4) -> Rect2:
	return Rect2(at.x - reach.x, at.z - reach.z, reach.x + reach.y, reach.z + reach.w)

## Every tile's state now, in slot order: {control, gates, clear, lit}.
func tile_states() -> Array[Dictionary]:
	_ensure_built()
	var found: Array[Dictionary] = []
	for slot in range(_tiles.size()):
		var state := _states[mini(slot, MAX_STATES - 1)] if not _states.is_empty() else Vector2.ZERO
		found.append({"control": _pairs[_tiles[slot].pair].control, "gates": _tiles[slot].gates, "clear": state.x > 0.5, "lit": state.y > 0.5})
	return found

## Sets the tiles' states from snapshot `state`: clear while a spirit is near
## one of a pair's inputs, glowing as _tile_lit says. The same snapshot always
## gives the same states, in play and in a replay.
func present(state: Dictionary) -> void:
	_ensure_built()
	if _pairs.is_empty() or _material == null: return
	# Most ticks nothing a tile glows for changed, and often nobody walked: each half is worked out again only when it did.
	var gates := [state.get("bridges"), state.get("controls"), state.get("levers"), state.get("hold_pads")]
	var players: Dictionary = state.get("players", {})
	var spots: Array = players.values().map(func(player: Variant) -> Array: return [player.get("x"), player.get("z"), player.get("height")] if player is Dictionary else [])
	var same_gates: bool = _seen_gates == gates
	if same_gates and _seen_spots == spots: return
	if not same_gates:
		_seen_gates = gates.duplicate(true)
		_lit = _tiles.map(func(tile: Dictionary) -> bool: return _tile_lit(_pairs[tile.pair], tile.gates, state))
	_seen_spots = spots
	if _next.size() != MAX_STATES: _next.resize(MAX_STATES)
	_next.fill(Vector2.ZERO)
	var near: Array[bool] = []
	for pair: Dictionary in _pairs: near.append(_spirit_near(pair, players))
	for index in range(_tiles.size()):
		var tile: Dictionary = _tiles[index]
		var slot := mini(index, MAX_STATES - 1)
		var lit: bool = _lit[index]
		_next[slot] = Vector2(maxf(_next[slot].x, 1.0 if near[tile.pair] or lit else 0.0), maxf(_next[slot].y, 1.0 if lit else 0.0))
	if _next == _states: return
	var shown := _states
	_states = _next
	_next = shown
	_material.set_shader_parameter(&"states", _states)

## Whether either spirit stands near one of the pair's inputs.
func _spirit_near(pair: Dictionary, players: Dictionary) -> bool:
	for input: Dictionary in pair.inputs:
		for slot: String in players:
			if _across(input, players[slot]) <= NEAR_CM: return true
	return false

## Whether a tile of `pair` at `gates` (route ids; none beside the control)
## glows: a lever's or pad's tiles while it is on; a selector's tile or a
## receiver's (at a gate, or its plaque, at every gate it works) only while
## one of its gates stands open at a value it asks.
func _tile_lit(pair: Dictionary, gates: Array, state: Dictionary) -> bool:
	if pair.kind != &"other": return _active(pair, state)
	var open: Dictionary = state.get("bridges", {})
	var value := str(state.get("controls", {}).get(str(pair.control), ""))
	for id: String in gates:
		var asked: Array = pair.values.get(id, [])
		var route := id.trim_prefix("drop:")
		# What is no crossing goes while its control stands at a value it asks.
		if route.contains(":") and value in asked: return true
		if bool(open.get(route, false)) and (asked.is_empty() or value in asked): return true
	return false

## How far (cm, across the floor) `player` stands from `input`'s floor point
## (anchor): INF when it is not on that floor (NEAR_HEIGHT_CM) or there is none.
static func _across(input: Dictionary, player: Variant) -> float:
	var at: Vector3 = input.get("anchor", Vector3.INF)
	if not at.is_finite() or not player is Dictionary or not player.has("x") or not player.has("z"): return INF
	if absf(float(player.get("height", at.y * 100.0)) - at.y * 100.0) > NEAR_HEIGHT_CM: return INF
	return Vector2(float(player.x) - at.x * 100.0, float(player.z) - at.z * 100.0).length()

## The action pop-up's chip for the live pip in snapshot `state`: the input
## its action names (a lever, a selector, a mirror), else, with no button up,
## the nearest pressure pad of its own within NEAR_CM. badge() of that input, or {} (nothing near, or an
## input with no pair). From the snapshot alone, like the tiles, so it never
## lags the world's present().
func prompt(state: Dictionary) -> Dictionary:
	_ensure_built()
	var action: Variant = state.get("context_action", {})
	# A button that is up names its own input or none: a pad's letter never
	# rides on a bell, a ball or an unwired lever.
	if action is Dictionary and not str(action.get("label", "")).is_empty():
		var target := str(action.get("target_id", ""))
		for pair: Dictionary in _pairs:
			for input: Dictionary in pair.inputs:
				if input.id == target and input.group in PROMPTED: return _badge(pair, state, input)
		return {}
	var slot := str(state.get("active_slot", ""))
	var player: Variant = state.get("players", {}).get(slot)
	var best: Array = []
	var nearest := float(NEAR_CM)
	for pair: Dictionary in _pairs:
		for input: Dictionary in pair.inputs:
			if input.group != "pressure_pads" or str(input.entity.get("owner_slot", slot)) != slot: continue
			var across := _across(input, player)
			# A pad several receivers' lamps hang on names the first pair it works.
			if across < nearest or (across == nearest and best.is_empty()):
				nearest = across
				best = [pair, input]
	return {} if best.is_empty() else _badge(best[0], state, best[1])

## Control `id`'s chip in snapshot `state`: {control, letter, band, colour,
## frame, lit}; {} for a control with no pair. The same letter, band and
## colour its tiles show; lit by the same rule that lights them.
## A lever's or pad's chip lights while it is on or held; a mirror's (an
## input of a receiver's pair) while the light reaches the receiver now (the
## snapshot's optics signals); a selector's never, as it has no off: its
## bubble shows the value and its gate tiles what that value opens.
func badge(id: String, state: Dictionary) -> Dictionary:
	_ensure_built()
	var pair := _pair(id)
	return {} if pair.is_empty() else _badge(pair, state, pair.inputs[0] if not pair.inputs.is_empty() else {})

func _badge(pair: Dictionary, state: Dictionary, input: Dictionary) -> Dictionary:
	var index: int = pair.index
	var lit := false
	if pair.group == "receivers": lit = bool(state.get("optics", {}).get("signals", {}).get(str(pair.control), false))
	elif pair.kind != &"other": lit = _active(pair, state)
	return {"control": str(pair.control), "input": str(input.get("id", pair.control)), "letter": letter_of(index), "band": band_of(index), "colour": colour_of(index), "frame": _frame, "lit": lit}

## Whether a lever is on or a pad held now (a selector or receiver is read
## through its gates, _tile_lit).
func _active(pair: Dictionary, state: Dictionary) -> bool:
	var id := str(pair.control)
	match pair.kind:
		&"lever": return bool(state.get("levers", {}).get(id, false))
		&"pad": return bool(state.get("hold_pads", {}).get(id, false))
	return false

func _pair(control: String) -> Dictionary:
	for pair: Dictionary in _pairs:
		if pair.control == control: return pair
	return {}

static func skipped(skips: Array, control: String, gate: String) -> bool:
	for entry: Array in skips:
		if (entry[0] == control or str(entry[0]).is_empty()) and (str(entry[1]).is_empty() or entry[1] == gate): return true
	return false

## How a control is worked: a lever, a pad (held), or anything else (a
## selector, a receiver) read through its gates.
static func _kind(view: Dictionary, id: String) -> StringName:
	for lever: Dictionary in view.get("levers", []):
		if str(lever.get("id", "")) == id: return &"lever" if str(lever.get("kind", "")) != "selector" else &"other"
	for pad: Dictionary in view.get("pressure_pads", []) + view.get("ball_pads", []):
		if str(pad.get("id", "")) == id: return &"pad"
	return &"other"

## The control `id` of `view`, as {entity, group, kind} ({} for none).
static func input_of(view: Dictionary, id: String) -> Dictionary:
	var groups: Dictionary = {}
	var entities := _entities(view, groups)
	if not entities.has(id): return {}
	return {"entity": entities[id], "group": groups[id], "kind": _kind(view, id)}

## Every input of `view` by id; `groups` gets each one's GROUPS list (the
## later list wins an id two lists share, as the entity does).
static func _entities(view: Dictionary, groups: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for group: String in GROUPS:
		var listed: Array = view.get("optics", {}).get("receivers", view.get("optical_field", {}).get("receivers", [])) if group == "receivers" else view.get(group, [])
		for entity: Dictionary in listed:
			if not entity.has("id") or not entity.has("position_cm"): continue
			found[str(entity.id)] = entity
			groups[str(entity.id)] = group
	return found

# --- Layout -----------------------------------------------------------------------

## Rows: {at (floor point of the row's centre), pairs (indices left to right),
## sides and gates per index, rect, squeezed, clash}.
func _layout(view: Dictionary) -> Array[Dictionary]:
	# Each place a tile belongs: beside its control, and at each gate it works.
	var places: Array[Dictionary] = []
	var floors := FloorSpots.floors_of(view)
	for island: Dictionary in view.get("islands", []):
		# A floor drawn past its walkable edge has its trims out there.
		for f: Dictionary in floors:
			if f.id == str(island.id) and FloorSpots.rect_of(_world.call(&"drawn_rect", island)).encloses((f.rect as Rect2).grow(FloorSpots.FLOOR_INSET)): f["inset"] = 0.0
	for pair: Dictionary in _pairs:
		var anchor: Vector3 = _world.call(&"_pair_control_anchor", pair.entity)
		pair["anchor"] = anchor
		# The near state reads every input's floor point, tile or not.
		for input: Dictionary in pair.inputs:
			input["anchor"] = anchor if input.id == pair.control else _world.call(&"_pair_control_anchor", input.entity)
			# A receiver's own letter is on its lamp post (_plates); what lights it has a tile.
			if input.group == PLAQUED or posted(input.id): continue
			var known := places.filter(func(place: Dictionary) -> bool: return (place.at as Vector3).is_equal_approx(input.anchor))
			if not known.is_empty():
				_join(known[0], pair.index, CONTROL, "")
				continue
			# Beside the control on its floor, else on the nearest floor beside it
			# (a bucket hanging in a shaft shows its tile on the rim above).
			places.append({"kind": CONTROL, "at": input.anchor, "ends": [input.anchor] + _beside(input.anchor, floors, BESIDE), "by": {"at": _flat(input.anchor), "reach": reach_to(input), "owner": str(input.id)}, "pairs": [pair.index], "sides": {pair.index: [CONTROL]}, "gates": {pair.index: []}, "surfaces": []})
	var lifts := _lifts(view)
	for pair: Dictionary in _pairs:
		for route: Dictionary in pair.gates:
			if posted(str(route.id)): continue
			var ends: Array = _world.call(&"_pair_gate_anchors", route)
			if ends.is_empty(): continue
			var alone := _pairs.all(func(other: Dictionary) -> bool: return other == pair or route not in other.gates)
			# A receiver whose lamp post stands at an entrance has its letter there, on the plate.
			var plated := func(end: Vector3) -> bool: return alone and pair.group == PLAQUED and absf(end.y - pair.anchor.y) < 0.06 and _flat(end).distance_to(_flat(pair.anchor)) < NEIGHBOURS
			if not plated.call(ends[0]): _gate_place(places, pair, route, ends, str(lifts.get(str(route.id), "")), floors)
			if two_ended(ends, alone) and not plated.call(ends[-1]): _gate_place(places, pair, route, [ends[-1]], "", floors)
		for move: Dictionary in pair.moves:
			if posted(move.id) or not (move.at as Vector3).is_finite(): continue
			var known := places.filter(func(place: Dictionary) -> bool: return place.kind == GATE and (place.at as Vector3).is_equal_approx(move.at))
			if not known.is_empty(): _join(known[0], pair.index, GATE, move.id)
			else: places.append({"kind": GATE, "at": move.at, "ends": [move.at] + _beside(move.at, floors, ASHORE), "pairs": [pair.index], "sides": {pair.index: [GATE]}, "gates": {pair.index: [move.id]}, "surfaces": []})
	# A pair whose control's place and gate's place would touch shows once,
	# in one row; other rows step apart as they are placed.
	var merged: Array[Dictionary] = []
	for place: Dictionary in places:
		var into: Dictionary = {}
		for row: Dictionary in merged:
			# Several controls' row is no one control's own letter.
			if row.kind != place.kind and (row.has("halves") or not _same(row.pairs, place.pairs)): continue
			var reach := SHARED if row.kind != place.kind else (NEIGHBOURS if row.kind == GATE and _same(row.pairs, place.pairs) else CLUSTER)
			if absf((row.at as Vector3).y - (place.at as Vector3).y) < 0.06 and _flat(row.at).distance_to(_flat(place.at)) < reach and (row.pairs as Array).any(func(index: int) -> bool: return index in place.pairs): into = row
		if into.is_empty():
			merged.append(place)
			continue
		# A control at what it moves has its letter there, by the thing itself; its halves are for where no one tile does
		# for both (_place_rows).
		if into.has("halves"): _take(into.halves[1], place)
		elif into.kind != place.kind: into.merge({"kind": GATE, "at": place.at, "ends": place.ends, "halves": [into.duplicate(true), place.duplicate(true)]}, true)
		_take(into, place)
	for row: Dictionary in merged: row.pairs.sort()
	_tag = size_for(merged)
	if _tag != TAG:
		for row: Dictionary in merged:
			for held: Dictionary in [row] + row.get("halves", []): held["tag"] = _tag
	_asked = merged.duplicate(true)
	# Finding each a clear place reads every mesh drawn round it (35 to 180 ms on a big stage), so the places come
	# baked with the stage's links, as long as they were found for these very rows.
	var placed: Array[Dictionary] = []
	var links: Variant = _world.get("control_links")
	if links != null: placed.assign(links.baked_tags(_asked))
	if not placed.is_empty(): return placed
	# Only what lies within reach of a place can meet a row found from it (FloorSpots.find).
	var near: Array = []
	for place: Dictionary in places:
		var reach := _reach_of(place.pairs.size())
		for end: Vector3 in place.ends: near.append(Rect2(_flat(end) - Vector2(reach, reach), Vector2(reach, reach) * 2.0))
	var things := _avoid(view, FloorSpots.merged(near))
	var avoid := FloorSpots.by_square(things.filter(func(thing: Dictionary) -> bool: return not thing.has("over")))
	var behind := FloorSpots.by_square(FloorSpots.hidden(things + _boards(), floors, _camera_from()))
	# The controls' own letters go first, each has to lie by its control; then the longest rows: they need the most room,
	# and a lone tile still fits in what they leave. Where that finds no clear place for one, the longest first whatever
	# they are, then the rows in the order their controls come.
	var best: Array[Dictionary] = []
	var tight := 1 << 30
	for rank: Callable in [func(index: int) -> Array: return [not merged[index].has("by"), -merged[index].pairs.size(), index], func(index: int) -> Array: return [-merged[index].pairs.size(), index], func(index: int) -> Array: return [index]]:
		var order := range(merged.size())
		order.sort_custom(func(a: int, b: int) -> bool: return rank.call(a) < rank.call(b))
		var done := _place_rows(order.map(func(index: int) -> Dictionary: return merged[index].duplicate(true)), floors, avoid, behind, tight)
		var squeezed := done.filter(func(row: Dictionary) -> bool: return row.squeezed).size()
		if done.is_empty() or squeezed >= tight: continue
		best = done
		tight = squeezed
		if tight == 0: break
	return _folded(best)

## The most letters wanted within BUSY_REACH of one place on its floor, its own among them; `rows` are the stage's
## places before any tile is laid, so nothing that moves in play changes it.
static func crowding(rows: Array) -> int:
	var most := 0
	for row: Dictionary in rows:
		var near := 0
		for other: Dictionary in rows:
			if absf((row.at as Vector3).y - (other.at as Vector3).y) < 0.06 and _flat(row.at).distance_to(_flat(other.at)) <= BUSY_REACH: near += (other.pairs as Array).size()
		most = maxi(most, near)
	return most

## How far across the tiles of a stage with these places are.
static func size_for(rows: Array) -> float:
	return SMALL_TAG if crowding(rows) >= BUSY else TAG

## `rows` with one tile where a control's and its moved thing's came to lie side by side (SHARED) once placed.
func _folded(rows: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = rows.duplicate()
	for row: Dictionary in rows:
		if row.kind != GATE: continue
		for own: Dictionary in kept:
			if own.kind != CONTROL or not _same(own.pairs, row.pairs) or (own.at as Vector3).distance_to(row.at) >= SHARED: continue
			for index: int in row.pairs:
				for gate: String in row.gates[index]: _join(own, index, GATE, gate)
			kept.erase(row)
			break
	return kept

## Adds `route`'s place at `ends` (nearest first) for `pair`, or joins it to the place already there.
func _gate_place(places: Array[Dictionary], pair: Dictionary, route: Dictionary, ends: Array, lift: String, floors: Array) -> void:
	# A crossing in the middle of a row of crossings (a row of stepping
	# stones), with no floor at either end, shows its tile with the row's
	# crossing that joins the same two floors for the same control.
	var homeless := not ends.any(func(end: Vector3) -> bool: return floors.any(func(f: Dictionary) -> bool: return not f.crossing and absf(float(f.y) - end.y) < 0.06 and (f.rect as Rect2).grow(0.05).has_point(_flat(end))))
	var between := [str(route.get("from_surface", "")), str(route.get("to_surface", ""))]
	# A lift is one thing at every stop it makes.
	var joined := false
	for place: Dictionary in places:
		if place.kind == GATE and ((place.at as Vector3).is_equal_approx(ends[0]) or (not lift.is_empty() and place.get("lift", "") == lift)):
			_join(place, pair.index, GATE, str(route.id))
			joined = true
	for place: Dictionary in places:
		if joined or not homeless: break
		if place.kind == GATE and pair.index in place.pairs and place.surfaces == between:
			_join(place, pair.index, GATE, str(route.id))
			joined = true
	# A gate's tiles lie on the floors its crossing joins, by its entrance
	# or, where that has no room, by its far end.
	if not joined: places.append({"kind": GATE, "at": ends[0], "ends": ends, "pairs": [pair.index], "sides": {pair.index: [GATE]}, "gates": {pair.index: [str(route.id)]}, "surfaces": between, "lift": lift})

## Whether a crossing with these `ends` shows its letters at both: `alone`, only one control moves it.
static func two_ended(ends: Array, alone: bool = true) -> bool:
	return _flat(ends[0]).distance_to(_flat(ends[-1])) > LONG or (alone and absf((ends[0] as Vector3).y - (ends[-1] as Vector3).y) > STOREY)

## Which lift each stop belongs to: route id -> platform id, for the platforms whose stops lie one over the other.
static func _lifts(view: Dictionary) -> Dictionary:
	var rects: Dictionary = {}
	for bridge: Dictionary in view.get("bridges", []): rects[str(bridge.id)] = bridge.rect_cm
	var found: Dictionary = {}
	for platform: Dictionary in view.get("platforms", []):
		var stops: Array = Array(platform.get("stops", [])).map(func(id: Variant) -> String: return str(id))
		if stops.any(func(id: String) -> bool: return rects.get(id) != rects.get(stops[0])): continue
		for id: String in stops: found[id] = str(platform.id)
	return found

static func _same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and a.all(func(index: int) -> bool: return index in b)

## The rows asked for and as placed, for the stage's bake (kit/control_links.gd bake_text).
func laid() -> Dictionary:
	_ensure_built()
	return {"asked": _asked, "rows": _rows}

## Places `rows` in order, each clear of those before it; none once `tight` of them found no clear place.
func _place_rows(rows: Array, floors: Array, avoid: Dictionary, behind: Dictionary, tight: int = 1 << 30) -> Array[Dictionary]:
	var done: Array[Dictionary] = []
	for row: Dictionary in rows:
		_place(row, floors, avoid, behind, done)
		var halves: Array[Dictionary] = []
		halves.assign(row.get("halves", []))
		row.erase("halves")
		# One tile that lies clear and by its control does for both; else each has its own.
		if halves.is_empty() or not row.squeezed: halves = [row]
		else:
			var before := done.duplicate()
			for half: Dictionary in halves:
				_place(half, floors, avoid, behind, before)
				before.append(half)
		tight -= halves.filter(func(half: Dictionary) -> bool: return half.squeezed).size()
		if tight <= 0: return []
		done.append_array(halves)
	return done

## How far (m) from `input`'s middle its own letter may lie.
static func reach_to(input: Dictionary) -> float:
	var radius := float(input.entity.get("radius_cm", 0)) / 100.0 if input.group in ["pressure_pads", "ball_pads"] else 0.0
	return SHARED + (radius if radius > WIDE else 0.0)

## Joins `place`'s letters and floors to the row `into`.
func _take(into: Dictionary, place: Dictionary) -> void:
	for index: int in place.pairs:
		for side: StringName in place.sides[index]: _join(into, index, side, "")
		for gate: String in place.gates[index]: _join(into, index, GATE, gate)
	into.surfaces.append_array(place.surfaces)

func _join(place: Dictionary, index: int, side: StringName, gate: String) -> void:
	if index not in place.pairs:
		place.pairs.append(index)
		place.sides[index] = []
		place.gates[index] = []
	if side not in place.sides[index]: place.sides[index].append(side)
	if not gate.is_empty() and gate not in place.gates[index]: place.gates[index].append(gate)

## Puts `row` at the nearest spot to its place that lies on its floor and keeps
## GAP from everything in `avoid` and from the rows already placed, in sight past what `behind` hides
## (kit/floor_spots.gd).
func _place(row: Dictionary, floors: Array, avoid: Dictionary, behind: Dictionary, done: Array[Dictionary]) -> void:
	var taken: Array = done.map(func(other: Dictionary) -> Dictionary: return {"rect": other.rect, "y": (other.at as Vector3).y, "what": "tags of " + ", ".join((other.pairs as Array).map(func(i: int) -> String: return str(_pairs[i].control)))})
	var spec := {"ends": row.get("ends", [row.at]), "surfaces": row.surfaces, "on_crossing": row.kind == CONTROL, "gap": GAP, "step": STEP, "rings": RINGS}
	if row.has("by"): spec.merge({"by": row.by, "fine": true})
	# Most rows have room right by their first end, with only what lies there to look at.
	var count: int = row.pairs.size()
	row["columns"] = _columns(count)
	var spot := _seek(spec, floors, avoid, behind, taken, _size(count, row.columns, _tag), CLOSE_RINGS, 1)
	# Else any end, near or far, in one line or where that has no room in sight a narrower stack, and then in directions
	# between those. Nothing worse than what the searches before found is worth a look.
	if not (spot.clash as Array).is_empty() or float(spot.cost) >= STEP * float(CLOSE_RINGS + 1):
		var shapes := range(_columns(count), 0, -1)
		for turn: int in range(shapes.size() * 2):
			spec.merge({"best": spot, "fine": row.has("by") or turn >= shapes.size()}, true)
			var columns: int = shapes[turn % shapes.size()]
			var found := _seek(spec, floors, avoid, behind, taken, _size(count, columns, _tag), RINGS, spec.ends.size())
			if float(found.cost) < float(spot.cost):
				spot = found
				row["columns"] = columns
			if (spot.clash as Array).is_empty() and float(spot.hidden) == 0.0: break
	row.at = spot.at
	row.rect = spot.rect
	row.clash = spot.clash
	row.squeezed = not (spot.clash as Array).is_empty()

## FloorSpots.find() of `spec` for a row of `size` within `rings` of its first `ends` ends, among what lies there.
static func _seek(spec: Dictionary, floors: Array, avoid: Dictionary, behind: Dictionary, taken: Array, size: Vector2, rings: int, ends: int) -> Dictionary:
	var asked := spec.duplicate()
	asked.merge({"size": size, "rings": rings, "ends": (spec.ends as Array).slice(0, ends)}, true)
	var reach := maxf(size.x, size.y) * 0.5 + STEP * float(rings) + GAP
	var squares: Array = (asked.ends as Array).map(func(end: Vector3) -> Rect2: return Rect2(_flat(end) - Vector2.ONE * reach, Vector2.ONE * reach * 2.0))
	asked["hidden"] = FloorSpots.nearby(behind, squares)
	var things := FloorSpots.nearby(avoid, squares)
	# A control's own letter may lie right up to it.
	if spec.has("by"): things = things.map(func(thing: Dictionary) -> Dictionary: return thing if thing.get("owner", "") != spec.by.owner else thing.merged({"radius": float(thing.radius) - GAP}, true))
	return FloorSpots.find(asked, floors, things, taken)

## What a tile keeps clear of: stairs, obstacles, drops, every control's
## disc, the goal, the handoff, every ownership mark, every floor or deck
## over its own (FloorSpots.tops), so it lies on top of what a pip stands on,
## and every solid mesh the world drew on its floor (FloorSpots.drawn), so
## nothing lies over the tile.
func _avoid(view: Dictionary, near: Array) -> Array:
	var found := FloorSpots.scenery(view, _world, OwnerMark.reach_of("p1")) + FloorSpots.tops(view) + FloorSpots.drawn(_world, FloorSpots.floors_of(view), near)
	var marks: Variant = _world.get("owner_marks")
	if marks != null: found.append_array(marks.discs())
	var barriers: Variant = _world.get("route_barriers")
	if barriers != null: found.append_array(barriers.hides(_camera_from()))
	# A raft or a lift reaches a little past its stop's walkable edge, over the shore's lip.
	var stops: Array = []
	for platform: Dictionary in view.get("platforms", []): stops.append_array(platform.get("stops", []))
	for bridge: Dictionary in view.get("bridges", []):
		if bridge.id in stops: found.append({"rect": FloorSpots.rect_of(bridge.rect_cm).grow(PLATFORM_OVER), "y": float(bridge.get("height_cm", 0)) / 100.0, "what": "platform " + str(bridge.id)})
	return found

## Where the camera stands from what it looks at.
func _camera_from() -> Vector3:
	return _world.call(&"camera_from") if _world.has_method(&"camera_from") else ViewFit.CAMERA_FROM

## The floors within `reach` (m) of `at`, the nearest first: its nearest point on each, at that floor's height.
static func _beside(at: Vector3, floors: Array, reach: float) -> Array:
	var found: Array = []
	for f: Dictionary in floors:
		if f.crossing: continue
		var rect: Rect2 = f.rect
		var nearest := Vector2(clampf(at.x, rect.position.x, rect.end.x), clampf(at.z, rect.position.y, rect.end.y))
		var away := nearest.distance_to(_flat(at))
		if away <= reach and (away > 0.0 or absf(float(f.y) - at.y) >= 0.06): found.append(Vector3(nearest.x, float(f.y), nearest.y))
	found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	return found

## The lines and columns `count` tiles lie in: one line, or two past LINE_MAX.
static func _columns(count: int) -> int:
	return count if count <= LINE_MAX else ceili(count / 2.0)

static func _size(count: int, columns: int, tag: float = TAG) -> Vector2:
	return Vector2(columns, ceili(count / float(columns))) * (tag + GAP) - Vector2(GAP, GAP)

## How far (m) from its place a row of `count` tiles is looked for (FloorSpots.find), and a little.
static func _reach_of(count: int) -> float:
	return _size(count, _columns(count)).x + STEP * float(RINGS) + 1.0

static func _slot_at(row: Dictionary, slot: int) -> Vector3:
	var columns: int = row.columns
	var tag := float(row.get("tag", TAG))
	var from := (Vector2(tag, tag) - _size(row.pairs.size(), columns, tag)) * 0.5
	@warning_ignore("integer_division")
	return row.at + Vector3(from.x + float(slot % columns) * (tag + GAP), 0, from.y + float(slot / columns) * (tag + GAP))

static func _flat(at: Vector3) -> Vector2:
	return FloorSpots.flat(at)

# --- Drawing ------------------------------------------------------------------------

## One mesh for `rows`: first every tile's glow (its pool, row.reach, under
## every tile; without `glows`, none), then per tile its rim, face, bands and
## letter, each vertex carrying its tile's state slot (UV2.x, row.slots) and
## layer (UV2.y), drawn in that order.
func _bake(rows: Array, glows: bool = true) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for row: Dictionary in rows if glows else []:
		var count: int = row.pairs.size()
		for slot in range(count):
			var index: int = row.pairs[slot]
			_glow(tool, _slot_at(row, slot) + Vector3(0, LIFT, 0), row.reach[index], int(row.slots[index]))
	for row: Dictionary in rows:
		var count: int = row.pairs.size()
		for slot in range(count):
			var index: int = row.pairs[slot]
			var state: int = row.slots[index]
			var at := _slot_at(row, slot)
			var floor_at := at + Vector3(0, LIFT, 0)
			var tag := float(row.get("tag", TAG))
			var scale := tag / TAG
			_token(tool, floor_at, _frame, index, state, tag)
			# Past J: upright bands down the face's edges, left then right, clear of the letter.
			var face := tag * FACE
			for band in range(band_of(index)):
				var x := (face * 0.5 - BAND * scale * 1.5) * (-1.0 if band % 2 == 0 else 1.0)
				_quad(tool, floor_at + Vector3(x, 0, -FACE_UP), Vector2(BAND * scale, face * 0.7), INK, state, 2.0)
			var letter: Array = _letter(letter_of(index))
			var positions: PackedVector3Array = letter[0]
			tool.set_color(INK)
			tool.set_uv2(Vector2(float(mini(state, MAX_STATES - 1)), 2.0))
			for vertex: int in letter[1]: tool.add_vertex(at + Vector3(0, LIFT, 0) + positions[vertex] * Vector3(scale, 1.0, scale))
	return tool.commit()

## A tile's frame (its raised edge, outline and details) and its coloured face
## (pair `index`'s colour), on state slot `slot`.
static func _token(tool: SurfaceTool, at: Vector3, frame: StringName, index: int, slot: int, tag: float) -> void:
	var look: Dictionary = FRAMES[frame]
	var colour: Color = look.colour
	var outline := _chipped(tag) if look.has("chipped") else _rounded(Vector2(tag, tag), tag * float(look["round"]))
	_fan(tool, at + Vector3(0, 0, EDGE), outline, colour.darkened(0.3), slot, 0.0)
	_fan(tool, at, outline, colour, slot, 0.0)
	if look.has("planks"):
		for z: float in [-0.14, 0.16]:
			_quad(tool, at + Vector3(0, 0, z * tag), Vector2(tag * 0.92, 0.006), colour.darkened(0.18), slot, 0.0)
		for x: float in [-0.41, 0.41]:
			_fan(tool, at + Vector3(x * tag, 0, -FACE_UP), _rounded(Vector2(0.018, 0.018), 0.009), colour.darkened(0.45), slot, 0.0)
	var face := tag * FACE
	if look.has("rim"): _fan(tool, at + Vector3(0, 0, -FACE_UP), _rounded(Vector2.ONE * (face + RIM * 2.0), face * FACE_ROUND + RIM), look.rim, slot, 0.0)
	_fan(tool, at + Vector3(0, 0, -FACE_UP), _rounded(Vector2(face, face), face * FACE_ROUND), colour_of(index), slot, 1.0)

## A rounded rectangle `size` across with corners of `radius`, clockwise from above.
static func _rounded(size: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var half := size * 0.5 - Vector2(radius, radius)
	for corner: Array in [[Vector2(-half.x, -half.y), PI], [Vector2(half.x, -half.y), PI * 1.5], [Vector2(half.x, half.y), 0.0], [Vector2(-half.x, half.y), PI * 0.5]]:
		for step in range(6):
			var angle: float = corner[1] + PI * 0.5 * float(step) / 5.0
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * radius)
	return points

static func _chipped(tag: float = TAG) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Vector2 in CHIPPED: points.append(point * tag)
	return points

## A convex `outline` (x, z around `centre`) as one fan, its state slot and layer on every vertex.
static func _fan(tool: SurfaceTool, centre: Vector3, outline: PackedVector2Array, colour: Color, slot: int, layer: float) -> void:
	tool.set_color(colour)
	tool.set_uv2(Vector2(float(mini(slot, MAX_STATES - 1)), layer))
	tool.set_uv(Vector2(0.5, 0.5))
	for i in range(outline.size()):
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		tool.add_vertex(centre)
		tool.add_vertex(centre + Vector3(a.x, 0, a.y))
		tool.add_vertex(centre + Vector3(b.x, 0, b.y))

## A tile's pool of light round `at`: four quarters, each reaching its own
## way (glow_reach), its UV running 0 at the centre to 1 at that quarter's
## edges, so the shader's falloff ends exactly there.
static func _glow(tool: SurfaceTool, at: Vector3, reach: Vector4, slot: int) -> void:
	tool.set_color(GLOW)
	tool.set_uv2(Vector2(float(mini(slot, MAX_STATES - 1)), 3.0))
	for x: float in [-reach.x, reach.y]:
		for z: float in [-reach.z, reach.w]:
			var corners := [at, at + Vector3(x, 0, 0), at + Vector3(x, 0, z), at + Vector3(0, 0, z)]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for vertex: int in [0, 1, 2, 0, 2, 3]:
				tool.set_uv(uvs[vertex])
				tool.add_vertex(corners[vertex])

static func _quad(tool: SurfaceTool, centre: Vector3, size: Vector2, colour: Color, slot: int, layer: float) -> void:
	tool.set_color(colour)
	tool.set_uv2(Vector2(float(mini(slot, MAX_STATES - 1)), layer))
	var half := size * 0.5
	var corners := [centre + Vector3(-half.x, 0, -half.y), centre + Vector3(half.x, 0, -half.y), centre + Vector3(half.x, 0, half.y), centre + Vector3(-half.x, 0, half.y)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for vertex: int in [0, 1, 2, 0, 2, 3]:
		tool.set_uv(uvs[vertex])
		tool.add_vertex(corners[vertex])

## A letter lying flat, LETTER_HEIGHT tall and centred on the face (a little
## up, with it): [positions, triangle indices], the game's rounded Fredoka
## letter made flat once (TextMesh) and laid on the floor, its top away from
## the camera.
static func _letter(letter: String) -> Array:
	if _letters.has(letter): return _letters[letter]
	SessionRelease.on_exit(release_cached)
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
	var text := TextMesh.new()
	text.font = font
	text.font_size = 64
	text.depth = 0.0
	text.text = letter
	var arrays := text.get_mesh_arrays()
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for vertex: Vector3 in source:
		low = low.min(Vector2(vertex.x, vertex.y))
		high = high.max(Vector2(vertex.x, vertex.y))
	var scale := LETTER_HEIGHT / maxf(high.y - low.y, 0.0001)
	var middle := (low + high) * 0.5
	var positions := PackedVector3Array()
	for vertex: Vector3 in source: positions.append(Vector3((vertex.x - middle.x) * scale, 0, -(vertex.y - middle.y) * scale - FACE_UP))
	var triangles := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty(): triangles = arrays[Mesh.ARRAY_INDEX]
	else:
		for i in range(positions.size()): triangles.append(i)
	# Third: its height in font pixels at size 64 (TextMesh's 0.01 m a pixel).
	_letters[letter] = [positions, triangles, (high.y - low.y) / text.pixel_size]
	return _letters[letter]

## Lets go of the letter meshes and the pop-up's font (SessionRelease at exit; tests).
static func release_cached() -> void:
	_letters.clear()
	_chip_font = null

# --- The pop-up chip --------------------------------------------------------------

## A chip's face colour: the tile's own, or lit, the lit fill a little
## brighter (a screen has no light to glow in).
static func chip_face(colour: Color, lit: bool) -> Color:
	if not lit: return colour
	return (colour.lerp(WARM, CHIP_LIT_LIGHTEN) * CHIP_LIT_BRIGHT).clamp()

## Draws `chip` (badge()) on `canvas` filling the square `rect`, as its floor
## tile looks scaled up: the frame by its style (its darker edge below it and
## a fine outline, so a cream frame still reads on a cream button), the face
## in the pair's colour and the letter and bands in ink; lit, the frame warms,
## the face brightens and a soft pool of warm light lies behind it.
static func draw_chip(canvas: CanvasItem, rect: Rect2, chip: Dictionary) -> void:
	if chip.is_empty(): return
	var unit := rect.size.x / TAG
	var centre := rect.get_center()
	var lit := bool(chip.get("lit", false))
	var frame := StringName(str(chip.get("frame", DEFAULT_FRAME)))
	var look: Dictionary = FRAMES.get(frame, FRAMES[DEFAULT_FRAME])
	var colour: Color = look.colour
	if lit: colour = colour.lerp(WARM, LIT_LIGHTEN)
	var outline := _chipped() if look.has("chipped") else _rounded(Vector2(TAG, TAG), TAG * float(look["round"]))
	if lit:
		# Rings of light round the frame, fading outward.
		for ring in range(3):
			var grow := 1.3 - 0.1 * float(ring)
			var halo := PackedVector2Array()
			for point: Vector2 in outline: halo.append(point * grow)
			_chip_fill(canvas, halo, centre, unit, Color(CHIP_GLOW, 0.3 + 0.2 * float(ring)))
	var edge := maxf(EDGE * unit, 2.0)
	_chip_fill(canvas, outline, centre + Vector2(0, edge), unit, colour.darkened(0.3))
	_chip_fill(canvas, outline, centre, unit, colour, colour.darkened(0.45))
	if look.has("planks"):
		for z: float in [-0.14, 0.16]:
			canvas.draw_rect(Rect2(centre + Vector2(-0.46 * TAG, z * TAG - 0.003) * unit, Vector2(0.92 * TAG, 0.006) * unit), colour.darkened(0.18))
		for x: float in [-0.41, 0.41]:
			canvas.draw_circle(centre + Vector2(x * TAG, -FACE_UP) * unit, 0.009 * unit, colour.darkened(0.45))
	var face := TAG * FACE
	var face_centre := centre + Vector2(0, -FACE_UP) * unit
	if look.has("rim"): _chip_fill(canvas, _rounded(Vector2.ONE * (face + RIM * 2.0), face * FACE_ROUND + RIM), face_centre, unit, look.rim)
	_chip_fill(canvas, _rounded(Vector2(face, face), face * FACE_ROUND), face_centre, unit, chip_face(chip.colour, lit), Color(chip.colour).darkened(0.25))
	for band in range(int(chip.get("band", 0))):
		var x := (face * 0.5 - BAND * 1.5) * (-1.0 if band % 2 == 0 else 1.0)
		canvas.draw_rect(Rect2(face_centre + Vector2(x - BAND * 0.5, -face * 0.35) * unit, Vector2(BAND, face * 0.7) * unit), INK)
	# The letter LETTER_SHARE of the face tall, its caps centred on the face.
	var font := _chip_font_get()
	var size := int(roundf(LETTER_HEIGHT * unit / _cap_share()))
	var letter := str(chip.letter)
	var wide := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := face_centre.y + LETTER_HEIGHT * unit * 0.5
	canvas.draw_string(font, Vector2(face_centre.x - wide * 0.5, baseline), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)

static func _chip_fill(canvas: CanvasItem, outline: PackedVector2Array, centre: Vector2, unit: float, colour: Color, line: Color = Color(0, 0, 0, 0)) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in outline: points.append(centre + point * unit)
	canvas.draw_colored_polygon(points, colour)
	# A fine smooth edge: the polygon itself is drawn without antialiasing.
	points.append(points[0])
	canvas.draw_polyline(points, line if line.a > 0.0 else colour, 1.2, true)

static func _chip_font_get() -> FontVariation:
	if _chip_font == null:
		SessionRelease.on_exit(release_cached)
		_chip_font = FontVariation.new()
		_chip_font.base_font = FONT
		_chip_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
	return _chip_font

## A capital's height as a share of the font size: the flat letter E's
## (_letter: its height in font pixels at size 64) over 64.
static func _cap_share() -> float:
	if not _letters.has("E"): _letter("E")
	return float(_letters["E"][2]) / 64.0

## How many letters are cached (tests).
static func cached_letters() -> int:
	return _letters.size()
