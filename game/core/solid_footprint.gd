extends RefCounted
## A solid prop pips walk around instead of into, for the levels that opt in.
## An entity with a spot (a socket, a pedestal, a nest) opts in by giving
## "solid": {"radius_cm": r, "reach_cm": d}. A pip's centre is then kept out
## of the circle r plus its own body radius, and it takes or places there from
## anywhere within d of that edge, the spot's radius_cm no longer counting.
## An entity without the field is the plain spot it always was: a pip stands
## inside radius_cm. Integer cm only, so recordings replay exactly.
##
## An engine opts in by calling blocked() from its walkable_at() with the
## level's entities, and within_reach() wherever it now asks whether a pip is
## near an entity. First Steps' pedestal was its first user. The dressing
## lint stops judging a solid entity's spot as one a pip stands inside
## (presentation/kit/prop_rules.gd).
##
## Hand controls (owner, 2026-11-20, every level and version): each stage's
## levers and controls (switches, selectors, mirrors: what a pip works by
## hand) are solid by with_hands(), the one rule the chapter catalogs apply,
## so a pip stands beside one, never inside it, and its pull shows. HAND is
## their one size: the kept-out circle (radius_cm plus the pip's body, 32 cm)
## clears every lever and selector style, which all stand inside 28 cm
## (presentation/kit/pieces/lever.gd REACH), and a pip works it from that
## circle out to reach_cm further (52 cm from its centre). A control whose own
## floor has no room for that (fits(): a catwalk the pip stands on) keeps its
## plain spot. Pads, ball pads and goals stay spots a pip stands on.

## A pip's body radius (core/physical/runtime.gd PLAYER_RADIUS).
const BODY_CM := 12
const HAND := {"radius_cm": 20, "reach_cm": 20}
## The narrowest way past a footprint fits() leaves open (two steps, cm).
const GAP_CM := 16
## The stage lists whose entries a pip works by hand.
const HAND_LISTS := ["levers", "controls"]

## The entity's solid footprint, or {} when it has none.
static func of(entity: Dictionary) -> Dictionary:
	var solid: Variant = entity.get("solid", {})
	return solid if solid is Dictionary and solid.has("radius_cm") else {}

## True when a pip of `body_cm` radius centred at `at` would stand in any of
## `entities`' solid footprints.
static func blocked(entities: Array, at: Vector2i, body_cm: int) -> bool:
	for entity: Dictionary in entities:
		var solid := of(entity)
		if solid.is_empty(): continue
		var keep := int(solid.radius_cm) + body_cm
		if _centre(entity).distance_squared_to(at) < keep * keep: return true
	return false

## True when a step from `from` to `to` ends in one of `entities`' footprints
## without leaving it: a pip already inside one (a checkpoint or a ride left
## it there) may always step further out, never further in.
static func blocks_step(entities: Array, from: Vector2i, to: Vector2i, body_cm: int) -> bool:
	for entity: Dictionary in entities:
		var solid := of(entity)
		if solid.is_empty(): continue
		var keep := int(solid.radius_cm) + body_cm
		var centre := _centre(entity)
		var after := centre.distance_squared_to(to)
		if after < keep * keep and after <= centre.distance_squared_to(from): return true
	return false

## True when a pip of `body_cm` radius centred at `at` may take or place at
## `entity`: within reach_cm of a solid footprint's edge, else inside the
## spot's radius_cm.
static func within_reach(entity: Dictionary, at: Vector2i, body_cm: int) -> bool:
	var solid := of(entity)
	var reach := int(entity.radius_cm) if solid.is_empty() else int(solid.radius_cm) + body_cm + int(solid.get("reach_cm", 0))
	return _centre(entity).distance_squared_to(at) <= reach * reach

static func _centre(entity: Dictionary) -> Vector2i:
	return Vector2i(int(entity.position_cm[0]), int(entity.position_cm[1]))

## Those of `entities` that have a solid footprint.
static func solids(entities: Array) -> Array:
	return tops(entities).filter(func(entity: Dictionary) -> bool: return not of(entity).get("canopy", false))

## Those of `entities` a thrown item runs into: the solid ones and what hangs in the air.
static func struck(entities: Array) -> Array:
	return tops(entities).filter(func(entity: Dictionary) -> bool: return not of(entity).get("canopy", false) or of(entity).has("under_cm"))

## Those of `entities` a pip can stand on in low gravity: the solid ones and the canopies.
static func tops(entities: Array) -> Array:
	return entities.filter(func(entity: Variant) -> bool: return entity is Dictionary and not of(entity).is_empty())

## `level` with every hand control that fits on its floor made solid (HAND).
## Changes and returns `level`. A hand control's "solid" is this rule's
## alone: it is worked out again each time, so a catalog built on another's
## definition gets the answer for its own floors. A swing span's tiller (the
## control a stage's platform names as its "tiller", core/physical/pieces_rules.gd)
## stands on the span's post, so it is always solid: the post is in the way
## wherever it stands, and the level leaves room to walk round it.
static func with_hands(level: Dictionary) -> Dictionary:
	var floors := _floors(level)
	for stage: Variant in level.get("stages", []):
		if not stage is Dictionary: continue
		var posts: Dictionary = {}
		for platform: Variant in stage.get("platforms", []):
			if platform is Dictionary and platform.has("tiller"): posts[str(platform.tiller)] = true
		for list: String in HAND_LISTS:
			for control: Variant in stage.get(list, []):
				if control is Dictionary and control.get("position_cm") is Array: _hand(control, floors.get(str(control.get("surface_id", "")), {}), posts.has(str(control.get("id", ""))))
	return level

## One hand control on `floor` ({} for none): solid where it fits, or always
## when it is a span's post.
static func _hand(control: Dictionary, floor: Dictionary, post: bool = false) -> void:
	control.erase("solid")
	if post or (not floor.is_empty() and fits(control, floor.rect_cm, HAND, BODY_CM)): control["solid"] = HAND.duplicate()

## Solid scenery (a dressing prop a pip walks round): `props` are dressing specs
## ({kind, surface, at}) whose "solid" lists circles [dx, dz, radius_cm] about
## `at`, integer cm. Each circle is an entity of the stage's "scenery" list,
## solid like a hand control and never worked or reached.
static func scenery(props: Array) -> Array:
	var found: Array = []
	for spec: Variant in props:
		if not spec is Dictionary or not spec.get("solid") is Array: continue
		var at: Array = spec.at
		var index := 0
		for circle: Array in spec.solid:
			found.append({"id": "scenery-%s-%d-%d-%d" % [spec.kind, int(at[0]), int(at[1]), index], "surface_id": str(spec.surface), "height_cm": 0,
				"position_cm": [int(at[0]) + int(circle[0]), int(at[1]) + int(circle[1])], "radius_cm": int(circle[2]), "solid": {"radius_cm": int(circle[2]), "reach_cm": 0}.merged({"top_cm": int(circle[3])} if circle.size() > 3 else {}).merged({"canopy": true} if circle.size() > 4 and bool(circle[4]) else {}).merged({"under_cm": int(circle[5])} if circle.size() > 5 else {})})
			index += 1
	return found

## How tall (cm above its floor) a solid scenery circle stands, for what flies over it
## (a thrown item, core/journey/simulation.gd). By the prop kind named in its id
## ("scenery-<kind>-..."); an unknown kind is tall. Worked out here, never stored
## in the definition, so no level's fingerprint moves. A solid that gives its own
## "top_cm" (a dressing circle's fourth number) stands exactly that tall: low
## gravity levels say it for every prop, since pips stand on them. A fifth number,
## 1, makes the circle a "canopy" (a tree's crown, a lamp's head, an awning): a
## pip stands on it from above, and walks or rises through it from below. A sixth number, "under_cm", is for what hangs
## in the air with no floor under it: its side is one from there up to its top, and leaves alone feet that are lower.
const TOPS := {"fern": 40, "pot": 50, "lobster_pot": 45, "net_rack": 70, "barrel": 110, "boat": 60, "crate": 200}
const TALL_CM := 200
static func top_cm(entity: Dictionary) -> int:
	var solid := of(entity)
	if solid.has("top_cm"): return int(solid.top_cm)
	var parts := str(entity.get("id", "")).split("-")
	return int(TOPS.get(parts[1], TALL_CM)) if parts.size() > 1 and parts[0] == "scenery" else 0

## Floor id -> floor, of `level`'s islands, bridges and stairs.
static func _floors(level: Dictionary) -> Dictionary:
	var floors: Dictionary = {}
	for list: String in ["islands", "bridges", "stairs"]:
		for floor: Variant in level.get(list, []):
			if floor is Dictionary: floors[str(floor.get("id", ""))] = floor
	return floors

## Whether a footprint `solid` at `entity` leaves its floor (`rect`: [x0, z0,
## x1, z1] cm) whole for a pip of `body_cm`: where the pip's centre may stand
## (the floor less its body all round), the kept-out circle comes within
## GAP_CM of neither two opposite sides nor both sides of a corner it leaves
## out, and some spot within reach is left. Floors beside it only add room,
## so this is the cautious answer; tests/test_hand_reach.gd walks every stage
## with the engine to be sure.
static func fits(entity: Dictionary, rect: Array, solid: Dictionary, body_cm: int) -> bool:
	var at := _centre(entity)
	var x0 := mini(int(rect[0]), int(rect[2])) + body_cm
	var z0 := mini(int(rect[1]), int(rect[3])) + body_cm
	var x1 := maxi(int(rect[0]), int(rect[2])) - body_cm
	var z1 := maxi(int(rect[1]), int(rect[3])) - body_cm
	var keep := int(solid.radius_cm) + body_cm
	# A side counts as reached when less than GAP_CM is left between: a gap
	# that narrow is no way through for a player's thumb.
	var near := keep + GAP_CM
	var west := at.x - near < x0
	var east := at.x + near > x1
	var north := at.y - near < z0
	var south := at.y + near > z1
	if (west and east) or (north and south): return false
	for corner: Array in [[x0, z0, west, north], [x1, z0, east, north], [x0, z1, west, south], [x1, z1, east, south]]:
		if corner[2] and corner[3] and at.distance_squared_to(Vector2i(corner[0], corner[1])) > near * near: return false
	# Integers only, so every phone builds the same definition (its hash).
	var stand := keep + int(solid.get("reach_cm", 0)) / 2
	var slant := stand * 707 / 1000
	for offset: Vector2i in [Vector2i(stand, 0), Vector2i(-stand, 0), Vector2i(0, stand), Vector2i(0, -stand), Vector2i(slant, slant), Vector2i(-slant, slant), Vector2i(slant, -slant), Vector2i(-slant, -slant)]:
		var spot := at + offset
		if spot.x >= x0 and spot.x <= x1 and spot.y >= z0 and spot.y <= z1: return true
	return false
