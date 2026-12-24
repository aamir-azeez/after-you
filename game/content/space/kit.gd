extends RefCounted
## What every space level shares: a file under content/space/ gives its own part, this fills in the rest.
##
## Every prop stands where pips walk and jump, so each has a solid shape and a top to stand on, here in one table by
## kind (circles [dx, dz, radius, top] cm at size 1; a fifth 1 is a crown: stood on from above, passed from below).
## A prop spec gives its own "solid" to differ, [] to be walked through.
const Solid = preload("res://core/solid_footprint.gd")

const SOLIDS := {
	"tree": [[0, 0, 9, 76], [0, 0, 38, 158, 1]],
	"pine": [[0, 0, 9, 60], [0, 0, 30, 95, 1], [0, 0, 13, 158, 1]],
	"bush": [[0, 0, 27, 40]],
	"rock": [[0, 0, 26, 18]],
	"lamp_post": [[0, 0, 9, 146]],
	"lantern": [[0, 0, 13, 82]],
	"bench": [[-28, 0, 14, 27], [0, 0, 14, 27], [28, 0, 14, 27]],
	"pot": [[0, 0, 11, 20]],
	"crate": [[0, 0, 17, 32]],
	"barrel": [[0, 0, 14, 29]],
	"basket": [[0, 0, 14, 19]],
	"post_box": [[0, 0, 17, 112]],
	"signpost": [[0, 0, 7, 98]],
	"bollard": [[0, 0, 9, 14]],
	"rocket": [[0, 0, 44, 160], [0, 0, 29, 200], [0, 0, 15, 240], [-54, 32, 12, 40], [54, 32, 12, 40]],
	# The space scenery (presentation/kit/space_set.gd).
	"moon_lamp": [[0, 0, 9, 150]],
	"star_lamp": [[0, 0, 9, 78]],
	"moon_tree": [[0, 0, 10, 76], [0, 0, 40, 152, 1]],
	"moss_puff": [[0, 0, 28, 30]],
	"cheese_rock": [[0, 0, 32, 46]],
	"moon_rock": [[0, 0, 32, 38], [32, 14, 13, 17]],
	"shrooms": [[-5, -6, 20, 42], [24, 10, 14, 27], [-27, 13, 11, 19]],
	"patch_rocket": [[0, 0, 50, 140], [0, 0, 36, 186], [0, 0, 16, 226]],
	"mouse_hole": [[0, 0, 28, 17]],
	"glass_garden": [[0, 0, 52, 44], [0, 0, 38, 68], [0, 0, 18, 86]],
	"wash_line": [[-98, 0, 7, 140], [98, 0, 7, 140]],
	"telescope": [[0, 0, 18, 72]],
	"quilt_basket": [[0, 0, 31, 42]],
	"balloon": [[0, 0, 14, 16]],
	"whirligig": [[0, 0, 9, 105]],
	"moon_cottage": [[0, 0, 80, 92], [0, 0, 58, 116], [0, 0, 30, 136]],
	"moon_bench": [[-34, 0, 15, 30], [0, 0, 15, 30], [34, 0, 15, 30]],
	"teapot": [[0, 0, 21, 32]],
	"float_rock": [[0, 0, 29, 24]],
	"cloud": [[0, 0, 26, 25], [32, 3, 18, 17], [-31, 4, 16, 16]],
	"parasol": [[0, 0, 9, 120], [0, 0, 74, 152, 1], [0, 0, 34, 172, 1]],
	"sunflower": [[0, 0, 8, 80]],
	"cogs": [[0, 0, 16, 70]],
	"sofa": [[-48, 12, 30, 42], [0, 12, 30, 42], [48, 12, 30, 42], [-75, 0, 12, 54], [75, 0, 12, 54], [-50, -34, 14, 84], [0, -34, 14, 84], [50, -34, 14, 84]],
	"piano": [[-32, -6, 24, 90], [0, -6, 24, 90], [32, -6, 24, 90]],
	"drawers": [[-18, 0, 29, 77], [18, 0, 29, 77]],
	"wardrobe": [[-22, 0, 25, 147], [22, 0, 25, 147]],
	"side_table": [[0, 0, 28, 69]],
	"shed": [[-26, 0, 42, 130], [26, 0, 42, 130], [0, 0, 24, 160]],
	"dented_door": [[-30, 0, 8, 140], [0, 0, 8, 140], [30, 0, 8, 140]],
	"bent_spoon": [[0, 0, 8, 90], [44, 0, 14, 60]],
	"strong_beetle": [[0, -16, 58, 160], [0, 10, 36, 185]],
	"beetle_lifting": [[0, -16, 58, 160], [0, 10, 36, 250]],
	"star_jar": [[0, 0, 15, 45]],
	"glasshouse": [[0, 0, 52, 34], [0, 0, 40, 54], [0, 0, 24, 66], [0, 0, 10, 70]],
}
## Lines ("from", "to"), as a row of circles: [half the width, top].
const LINES := {"hedge": [18, 48], "stone_wall": [14, 30], "fence": [5, 37], "star_fence": [5, 40]}
## Walked through, over or under: nothing to stand on.
const SOFT := ["cushions", "flat_hammer", "flowers", "tuft", "path", "rug", "fern", "light_pool", "ivy", "shells", "starfish", "rope_coil", "bank", "reeds", "beach_grass", "star_flowers", "crater", "moon_hen", "moth", "lantern_string", "paper_plane", "leaf_bough"]
## Kinds the space world builds itself (presentation/space_world.gd), listed under "space": {"builds"}.
const BUILDS := ["rocket", "glasshouse"]

const DRESSING := {
	# Space is the one place with no bells (owner, 2026-12-24): a goal is a lantern to light unless the level says otherwise.
	"goal": "harbour_lantern",
	"theme": "garden", "look": "orbit", "ground": {"*": "grass"}, "fireflies": 24,
	"camera": {"follow": {"size": 6.2, "axes": "xz", "lift": 1.1, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7], "from": [6.0, 12.0, 20.0]}},
	"space": {},
}

## A level file's scenery, `data`, with everything it leaves out: `static var DATA := Kit.dressing({...})`.
static func dressing(data: Dictionary) -> Dictionary:
	var result := DRESSING.duplicate(true)
	result.merge(data, true)
	var props: Dictionary = {}
	for stage: String in data.get("props", {}):
		props[stage] = []
		# "holds": the placer keeps scenery off floors pips walk on; here it stands on them.
		for spec: Dictionary in data.props[stage]: props[stage].append(spec.merged({"holds": ["*"]}))
	result["props"] = props
	return result

## The solid circles of prop `spec` ([dx, dz, radius, top, crown] cm, whole numbers), [] when a pip goes through it.
static func solid(spec: Dictionary) -> Array:
	if spec.get("solid") is Array: return spec.solid
	var size := float(spec.get("size", 1.0))
	var kind := str(spec.kind)
	if LINES.has(kind):
		var circles: Array = []
		var along := Vector2(float(spec.to[0]) - float(spec.from[0]), float(spec.to[1]) - float(spec.from[1]))
		var radius := roundi(float(LINES[kind][0]) * (size if kind == "hedge" else 1.0))
		var count := maxi(1, ceili(along.length() / maxf(12.0, radius * 1.2)))
		for index in range(count + 1):
			var at := along * float(index) / float(count)
			circles.append([roundi(at.x), roundi(at.y), radius, roundi(float(LINES[kind][1]) * (size if kind != "stone_wall" else 1.0))])
		return circles
	if kind == "cottage": return _roof(size)
	var turn := deg_to_rad(float(spec.get("rot", 0.0)))
	var found: Array = []
	for circle: Array in SOLIDS.get(kind, []):
		var off := Vector2(float(circle[0]), float(circle[1])) * size
		var top := float(circle[3]) * size * (2.0 if kind == "crate" and bool(spec.get("stack", false)) else 1.0)
		found.append([roundi(off.x * cos(turn) + off.y * sin(turn)), roundi(off.y * cos(turn) - off.x * sin(turn)), roundi(float(circle[2]) * size), roundi(top)] + circle.slice(4))
	return found

## A 160 by 110 cottage's roof, walked like a stair from its ridge down.
static func _roof(size: float) -> Array:
	var found: Array = []
	for column in range(-3, 4):
		for row in range(-1, 2): found.append([roundi(column * 24.7 * size), roundi((row * 42.0 + 2.0) * size), roundi(23.5 * size), roundi((195.0 - absi(column) * 21.0) * size)])
	return found

## A stage's props and builds that stand on a floor, each with its "solid": what the simulation stands pips on.
static func standing(data: Dictionary, stage_id: String) -> Array:
	var found: Array = []
	for spec: Dictionary in data.get("props", {}).get("*", []) + data.get("props", {}).get(stage_id, []) + data.get("space", {}).get("builds", []):
		var circles := solid(spec)
		if circles.is_empty(): continue
		found.append({"kind": str(spec.kind), "surface": str(spec.surface), "at": spec.get("at", spec.get("from")), "solid": circles})
	return found

## The post a "rock" lift's rope hangs from (presentation/kit/pieces/lift.gd _rock), on the higher floor by the rock's
## corner: `rect` the rock's, `side` -1 when its pad lies to the west, `toward` -1 when the higher floor lies north.
static func rock_post(rect: Array, surface: String, side: int, toward: int) -> Dictionary:
	var x := (int(rect[0]) if side < 0 else int(rect[2])) - side * 9 + side * 30
	var z := (int(rect[1]) if toward < 0 else int(rect[3])) + toward * 16
	return {"kind": "rock_post", "surface": surface, "at": [x, z], "solid": [[0, 0, 6, 121]]}
