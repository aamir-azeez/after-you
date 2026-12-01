extends RefCounted
## World kit: a pipe oddity, a focal curiosity for the hint pipes (kit/hose_run.gd), prop kind
## "pipe_oddity" (slot "landmark", styles "valve", "gauge" and "junction" in
## content/dressing/prop_styles.gd). A bit of the old works standing in the water near the
## boardwalks, modelled in Blender (tools/blender/models/marsh_pipe_gear.py), with one thing
## that moves on its own:
##   valve     a hand wheel that turns by itself
##   gauge     a needle that twitches, now and then kicking into the red
##   junction  an iron-banded box that rattles in bursts and hisses steam from its stack
## Decoration only: no collision, nothing a simulation, recording or fingerprint reads. The
## moving part is a node "Move" with meta "motion"; the owning world poses every one on its
## own clock (fog_marsh_world.gd, so Reduce motion holds them still).
## Spec fields: "at" [x, z] cm, "y" cm, "rot", "size", "type" (the style fills it in),
## "stage" (the one stage that shows it), "glow" 0 to 1.2 (the steam's strength).

const Models = preload("res://presentation/kit/models.gd")
const HoseRun = preload("res://presentation/kit/hose_run.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")

const MODEL := "res://assets/models/marsh_pipe_gear.glb"
const COLORS := {"wood": Color("5a4a3a"), "wood_dark": Color("33291f"), "iron": Color("25292b"), "copper": Color("c4703e"), "face": Color("e9e1c8"), "moss": Color("4c6638"), "pipe": Color("34402e"), "seam": Color("7fcf5a")}
## Each type: the still part (or ""), the part that moves, how it moves, the half
## footprint (m, x then z) and the height (m) at size 1, and where a stack lets its steam off.
const TYPES := {
	"valve": {"still": "pipe_valve", "mover": "pipe_valve_rim", "motion": "turn", "half": Vector2(0.7, 0.3), "height": 1.25, "feet": [Vector3(-0.42, 0.0, 0.13), Vector3(0.42, 0.0, 0.13)]},
	"gauge": {"still": "pipe_gauge", "mover": "pipe_gauge_needle", "motion": "twitch", "half": Vector2(0.55, 0.3), "height": 1.3, "feet": [Vector3(0.0, 0.0, 0.13)]},
	"junction": {"still": "", "mover": "pipe_junction", "motion": "rattle", "half": Vector2(1.3, 0.3), "height": 1.55, "mouth": Vector3(0.18, 1.5, 0.0),
		"feet": [Vector3(-0.3, -0.17, 0.13), Vector3(-0.3, 0.17, 0.13), Vector3(0.3, -0.17, 0.13), Vector3(0.3, 0.17, 0.13), Vector3(-1.1, 0.0, 0.21), Vector3(1.1, 0.0, 0.21)]},
}
## How solid the oddities draw: they draw in the see-through pass after the fog sheet, so
## the fog does not wash them out (as the pipes do, kit/hose_run.gdshader).
const SOLID := 0.95
## The wheel's steady turn (radians a second) and its push: every PUSH_EVERY seconds something
## shoves it on PUSH radians in a quick jerk. The needle's rest angle and its slow swing; a rattle's cycle (s).
const TURN := 0.35
const PUSH_EVERY := 1.4
const PUSH := 0.4
const NEEDLE_REST := 0.2
const NEEDLE_SWING := 0.55
## The meta that tells the water kit a mesh is no footprint (water_look.gd NO_FOOT, same name; not preloaded here, as the water kit loads the props).
const NO_FOOT := &"water_no_foot"
const RATTLE_EVERY := 3.2
## How much bigger than a pipe vent's its stack's steam billows.
const STACK_PUFF := 1.1

## Half the footprint (m) and the height (m) for the dressing's checks.
static func half(spec: Dictionary) -> Vector2:
	return (_type(spec).half as Vector2) * float(spec.get("size", 1.0))

static func height(spec: Dictionary) -> float:
	return float(_type(spec).height) * float(spec.get("size", 1.0))

static func _type(spec: Dictionary) -> Dictionary:
	return TYPES[spec.get("type", "valve")]

## Builds the oddity under `root` (its foot at the prop's origin, on the water line).
static func build(root: Node3D, spec: Dictionary) -> void:
	var type := _type(spec)
	var s := float(spec.get("size", 1.0))
	if str(type.still) != "": Models.still(MODEL, str(type.still), COLORS, root).scale = Vector3.ONE * s
	var move := Node3D.new()
	move.name = "Move"
	move.position = Models.transform(MODEL, str(type.mover)).origin * s
	move.set_meta("motion", str(type.motion))
	move.set_meta("rest", move.position)
	move.set_meta("share", float(absi(hash("%s" % [spec.get("at", [0, 0])])) % 1000) / 1000.0)
	root.add_child(move)
	Models.moving(MODEL, str(type.mover), COLORS, move, false).scale = Vector3.ONE * s
	_over_fog(root)
	# The water meets each foot (post, leg or pipe) as it meets a post; the model's own meshes
	# carry no footprint (a box round the whole model would show as a pale square in the water).
	var marks: Array = []
	for foot: Vector3 in type.feet: marks.append(foot * s)
	HoseRun.foot_discs(root, marks)
	if type.has("mouth"): HoseRun.steam_at(root, (type.mouth as Vector3) * s, float(spec.get("glow", 1.0)), absi(hash("%s" % [spec.get("at", [0, 0])])), STACK_PUFF)

## The moving parts under `root` (every "Move" node of the oddities the world holds).
static func movers(root: Node) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in root.find_children("Move", "Node3D", true, false):
		if node.has_meta("motion"): found.append(node as Node3D)
	return found

## Poses one moving part for the world's clock (a function of the clock alone).
static func pose(node: Node3D, clock: float) -> void:
	match str(node.get_meta("motion")):
		"turn":
			var beat := clock / PUSH_EVERY
			var since := fposmod(beat, 1.0)
			var snap := clampf(since / 0.14, 0.0, 1.0)
			# Out of the shove fast, a little past, then back to rest: the jerk.
			var shove := 1.0 - pow(1.0 - snap, 3.0) + 0.12 * sin(snap * PI) * (1.0 - snap)
			node.rotation.z = -(clock * TURN + (floorf(beat) + shove) * PUSH)
		"twitch":
			var tick := clock * 2.3
			var count := floori(tick)
			var since := tick - float(count)
			var kick := _hash(float(count))
			var burst := 1.0 if kick > 0.55 else 0.0
			var jitter := burst * exp(-since * 5.0) * sin(clock * 55.0) * 0.16
			node.rotation.z = NEEDLE_REST + NEEDLE_SWING * sin(clock * 0.9) - 2.0 * burst * kick * exp(-since * 2.5) + jitter
		"rattle":
			var phase := fposmod(clock / RATTLE_EVERY + float(node.get_meta("share")), 1.0)
			var burst := smoothstep(0.0, 0.06, phase) * (1.0 - smoothstep(0.3, 0.42, phase))
			node.position = (node.get_meta("rest") as Vector3) + Vector3(sin(clock * 61.0), 0.0, sin(clock * 47.0 + 1.0)) * 0.03 * burst
			node.rotation.z = sin(clock * 73.0) * 0.05 * burst

## The see-through, over-the-fog copy of a model's material, one per source material.
static var _over: Dictionary = {}

static func _over_fog(root: Node3D) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var source := (node as MeshInstance3D).material_override as StandardMaterial3D
		if source == null: continue
		node.set_meta(NO_FOOT, true)
		var look: StandardMaterial3D = _over.get(source)
		if look == null:
			look = source.duplicate() as StandardMaterial3D
			if look.has_meta(Primitives.SHARED_META): look.remove_meta(Primitives.SHARED_META)
			look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			look.albedo_color.a = SOLID
			look.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
			look.render_priority = 1
			if _over.is_empty(): SessionRelease.on_exit(Callable(load("res://presentation/kit/pipe_oddity.gd"), "release"))
			_over[source] = look
		(node as MeshInstance3D).material_override = look

## Lets go of the copies (SessionRelease, at shutdown).
static func release() -> void:
	_over.clear()

static func _hash(value: float) -> float:
	return fposmod(sin(value * 12.9898) * 43758.5453, 1.0)
