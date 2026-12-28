extends RefCounted
## What every space level shares: a file under content/space/ gives its own part, this fills in the rest.
##
## Every prop stands where pips walk and jump, so each has a solid shape and a top to stand on, here in one table by
## kind (circles [dx, dz, radius, top] cm at size 1; a fifth 1 is a crown: stood on from above, passed from below).
## A prop spec gives its own "solid" to differ, [] to be walked through.
const Solid = preload("res://core/solid_footprint.gd")
const Sets = preload("res://content/space/sets.gd")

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
	"moon_tree": [[0, 0, 10, 76], [0, 0, 40, 152, 1]],
	"moss_puff": [[0, 0, 28, 30]],
	"cheese_rock": [[0, 0, 32, 46]],
	"moon_rock": [[0, 0, 32, 38], [32, 14, 13, 17]],
	"shrooms": [[-5, -6, 20, 42], [24, 10, 14, 27], [-27, 13, 11, 19]],
	"patch_rocket": [[0, 0, 50, 140], [0, 0, 36, 186], [0, 0, 16, 226]],
	"mouse_hole": [[0, 0, 28, 17]],
	"glass_garden": [[0, 0, 52, 44], [0, 0, 38, 66], [0, 0, 30, 76], [0, 0, 18, 86]],
	"wash_line": [[-98, 0, 7, 140], [98, 0, 7, 140]],
	"whirligig": [[0, 0, 9, 105]],
	"moon_cottage": [[0, 0, 80, 92], [0, 0, 58, 116], [0, 0, 30, 136]],
	"moon_bench": [[-34, 0, 15, 30], [0, 0, 15, 30], [34, 0, 15, 30]],
	"float_rock": [[0, 0, 24, 23]],
	"cloud": [[0, 0, 26, 25], [32, 3, 18, 17], [-31, 4, 16, 16]],
	"parasol": [[0, 0, 9, 120], [0, 0, 74, 152, 1], [0, 0, 34, 172, 1]],
	"sunflower": [[0, 0, 8, 80]],
}
## Round tops, stood on where they are drawn: [its foot's radius and height, the dome's radius and how high it rises over the foot].
const DOMES := {"glasshouse": [55, 12, 52, 58]}
## Lines ("from", "to"), as a row of circles: [half the width, top].
const LINES := {"hedge": [18, 48], "stone_wall": [14, 30], "fence": [5, 37], "star_fence": [5, 40]}
## Walked through, over or under: nothing to stand on.
const SOFT := ["flowers", "tuft", "path", "rug", "fern", "light_pool", "ivy", "shells", "starfish", "rope_coil", "bank", "reeds", "beach_grass", "star_flowers", "crater", "moon_hen", "moth", "paper_plane", "leaf_bough"]
## Kinds the space world builds itself (presentation/space_world.gd), listed under "space": {"builds"}; a level set's kind may
## stand there too: what holds a floor up from below, which no prop on a floor can be.
const BUILDS := ["rocket", "glasshouse"]

const DRESSING := {
	# No bells and no lanterns in space (owner, 2026-12-24): a level names a goal of its own (content/space/sets.gd); one without gets a plain planter.
	"goal": "planter",
	"theme": "garden", "look": "orbit", "ground": {"*": "grass"}, "fireflies": 24,
	"camera": {"follow": {"size": 6.2, "axes": "xz", "lift": 1.1, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7], "from": [6.0, 12.0, 20.0], "keep_throw": true}},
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

## The solid circles of prop `spec` ([dx, dz, radius, top, crown] cm, whole numbers), [] when a pip goes through it. One
## without a top (a thin pole) is walked round and never stood on.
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
	if DOMES.has(kind): return _dome(DOMES[kind], size)
	var turn := deg_to_rad(float(spec.get("rot", 0.0)))
	var found: Array = []
	var row := Sets.row(kind)
	var own: Array = row.solids[posmod(int(spec.get("variant", 0)), row.solids.size())] if row.has("solids") else row.get("solid", [])
	for circle: Array in SOLIDS.get(kind, own):
		var off := Vector2(float(circle[0]), float(circle[1])) * size
		var foot := [roundi(off.x * cos(turn) + off.y * sin(turn)), roundi(off.y * cos(turn) - off.x * sin(turn)), roundi(float(circle[2]) * size)]
		if circle.size() < 4:
			found.append(foot)
			continue
		var top := float(circle[3]) * size * (2.0 if kind == "crate" and bool(spec.get("stack", false)) else 1.0)
		found.append(foot + [roundi(top)] + circle.slice(4))
	return found

## A 160 by 110 cottage's roof, walked like a stair from its ridge down.
static func _roof(size: float) -> Array:
	var found: Array = []
	for column in range(-3, 4):
		for row in range(-1, 2): found.append([roundi(column * 24.7 * size), roundi((row * 42.0 + 2.0) * size), roundi(23.5 * size), roundi((195.0 - absi(column) * 21.0) * size)])
	return found

## A dome as rings one inside the other, each as high as the glass is a foot's half width in from where a pip stands on it, give or
## take half a DOME_STEP.
const DOME_STEP := 8.0
const FOOT := 6.0

static func _dome(row: Array, size: float) -> Array:
	var found: Array = [[0, 0, roundi(float(row[0]) * size), roundi(float(row[1]) * size)]]
	var high := float(row[3]) * size
	var top := high
	while top > high * 0.4:
		var out := float(row[2]) * size * sqrt(1.0 - pow((top - DOME_STEP / 2.0) / high, 2.0))
		found.append([0, 0, maxi(1, roundi(out + FOOT - Solid.BODY_CM)), roundi(float(row[1]) * size + top)])
		top -= DOME_STEP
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
