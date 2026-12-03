extends RefCounted
## Home's island remodel: rock, roots, grass and a few lived-in props from the
## home_remodel model (tools/blender/models/home_remodel.py) around the edges
## and under the sides of the Home islands and the keepsake isles. `option`
## names the look ("" lays nothing, the plain islands); an option is only data
## in OPTIONS. Everything stands on the shell's slanted side or on its rim lip
## (outside the walkable floor), so the floors, bridges and upgrades are as they
## were; nothing stands where `blocked` says a spirit, keepsake or bridge needs
## the ground. Seeded by the island's name, built once into Home's terrain
## before Home folds it (home_keepsake_layer.gd).
const Models = preload("res://presentation/kit/models.gd")
const NAME := "HomeRemodel"
const MODEL := "res://assets/models/home_remodel.glb"
## The look Home wears: a key of OPTIONS, or "" for none.
static var option := ""
## Hanging pieces grip the shell this far out along its half size (as the roots do,
## island_world.gd ROOT_RING) and this deep (m); the origin sits a little in the soil.
const SIDE := 0.86
const SIDE_TOP := -0.95
## Rim pieces stand this far outside the walkable edge, on the shell's lip (m).
const LIP := 0.1
## What a look lays. "under": [part, share of the metres of rim, size lo, size hi] hung from the side;
## "lip": the same, laid on the rim; "props": [part, count per island, size] on the rim lip.
const OPTIONS := {
	"rocky": {
		"under": [["crag_big", 0.22, 0.9, 1.3], ["crag_mid", 0.3, 0.9, 1.3], ["crag_small", 0.35, 0.9, 1.4], ["crag_pair", 0.12, 0.9, 1.2],
			["root_curl", 0.3, 0.9, 1.4], ["root_fork", 0.2, 0.9, 1.3]],
		"lip": [["lip_fringe", 0.35, 0.9, 1.2]],
		"props": [],
	},
	"meadow": {
		"under": [["crag_small", 0.2, 0.8, 1.1], ["root_curl", 0.2, 0.9, 1.2], ["vine_drape", 0.3, 0.9, 1.4]],
		"lip": [["lip_fringe", 0.7, 0.9, 1.3], ["lip_mound", 0.5, 0.9, 1.3], ["flower_clump", 0.3, 1.0, 1.5]],
		"props": [],
	},
	"lived_in": {
		"under": [["crag_mid", 0.16, 0.9, 1.2], ["crag_small", 0.2, 0.9, 1.3], ["root_fork", 0.2, 0.9, 1.2], ["vine_drape", 0.12, 0.9, 1.2]],
		"lip": [["lip_fringe", 0.3, 0.9, 1.2], ["flower_clump", 0.2, 1.0, 1.4]],
		"props": [["lantern_post", 1, 1.0], ["mushrooms", 2, 1.1], ["stump_sprout", 1, 1.0], ["log_seat", 1, 1.0]],
	},
}

## Lays the look over every island of `islands` ({id: Rect2 in island metres}) under `parent`, once.
## `blocked` is (point: Vector2, margin: float) -> bool: true where ground is not free.
static func build(world: Node3D, parent: Node3D, islands: Dictionary, blocked: Callable) -> void:
	if option == "" or not OPTIONS.has(option) or not is_instance_valid(parent) or parent.get_node_or_null(NAME) != null: return
	var holder := Node3D.new()
	holder.name = NAME
	parent.add_child(holder)
	var soil: Dictionary = world.island_soil
	var colors := {
		"rock": soil.get("soil", Color("8d7458")), "rock_dark": soil.get("underside", Color("6c5a47")), "moss": soil.get("band", Color("7f9a62")),
		"root": soil.get("root", Color("5b4a3a")), "grass": Color("6f9a64"), "grass_light": Color("8db37a"), "leaf": Color("7fae6f"),
		"petal": Color("f3e6c8"), "heart": Color("e9b84f"), "wood": Color("b08a62"), "wood_dark": Color("7a5c40"), "metal": Color("6b6f73"),
		"lamp": Color("ffd98a"), "cap": Color("d9684f"), "stem": Color("efe4cc")}
	var look: Dictionary = OPTIONS[option]
	for id: String in islands:
		var rect: Rect2 = islands[id]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("home-remodel/" + id)
		var land := Node3D.new()
		land.name = id
		holder.add_child(land)
		var rim := 2.0 * (rect.size.x + rect.size.y)
		for entry: Array in look.under: _along(land, rng, rect, rim, entry, colors, true, blocked)
		for entry: Array in look.lip: _along(land, rng, rect, rim, entry, colors, false, blocked)
		for entry: Array in look.props: _props(land, rng, rect, rim, entry, colors, blocked)

## `entry` ([part, share, size lo, size hi]) placed about every 1 / share metres along the rim.
static func _along(land: Node3D, rng: RandomNumberGenerator, rect: Rect2, rim: float, entry: Array, colors: Dictionary, under: bool, blocked: Callable) -> void:
	var count := roundi(rim * float(entry[1]) * 0.5)
	for index in range(count):
		var spot := _rim_point(rect, (float(index) + rng.randf_range(0.1, 0.9)) / float(count) * rim)
		var size := rng.randf_range(float(entry[2]), float(entry[3]))
		var yaw := rng.randf() * TAU
		if under:
			var from: Vector2 = rect.get_center() + (spot.at - rect.get_center()) * SIDE
			_put(land, str(entry[0]), Vector3(from.x, SIDE_TOP + rng.randf_range(-0.05, 0.03), from.y), yaw, size, colors)
		else:
			if blocked.call(spot.at - spot.out * 0.15, 0.45): continue
			_put(land, str(entry[0]), Vector3(spot.at.x + spot.out.x * LIP, 0.0, spot.at.y + spot.out.y * LIP), atan2(spot.out.x, spot.out.y) + rng.randf_range(-0.2, 0.2), size, colors)

## A few props on the rim lip, away from what blocks and from each other.
static func _props(land: Node3D, rng: RandomNumberGenerator, rect: Rect2, rim: float, entry: Array, colors: Dictionary, blocked: Callable) -> void:
	var placed := 0
	var tries := 0
	while placed < int(entry[1]) and tries < 60:
		tries += 1
		var spot := _rim_point(rect, rng.randf() * rim)
		if blocked.call(spot.at - spot.out * 0.2, 0.7): continue
		_put(land, str(entry[0]), Vector3(spot.at.x + spot.out.x * LIP, 0.0, spot.at.y + spot.out.y * LIP), atan2(spot.out.x, spot.out.y), float(entry[2]), colors)
		placed += 1

## The point `along` metres round the rect's rim, and the way out from it.
static func _rim_point(rect: Rect2, along: float) -> Dictionary:
	var w := rect.size.x
	var h := rect.size.y
	var t := fposmod(along, 2.0 * (w + h))
	var p := rect.position
	if t < w: return {"at": p + Vector2(t, 0), "out": Vector2(0, -1)}
	t -= w
	if t < h: return {"at": p + Vector2(w, t), "out": Vector2(1, 0)}
	t -= h
	if t < w: return {"at": p + Vector2(w - t, h), "out": Vector2(0, 1)}
	t -= w
	return {"at": p + Vector2(0, h - t), "out": Vector2(-1, 0)}

static func _put(land: Node3D, part: String, at: Vector3, yaw: float, size: float, colors: Dictionary) -> void:
	var node := Models.still(MODEL, part, colors, land, false)
	node.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), at)
