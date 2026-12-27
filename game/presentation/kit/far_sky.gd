extends Node3D
## The far things of a space sky: a ringed giant, whole moons, little houses and rockets drifting by, and the level's own
## landmark seen far off, all behind the world and in front of the sky shader. What stands there is data: the sky's own "far"
## list (content/dressing/skies.gd, which says every field), then the dressing's "far":
##   "far": {"landmark": {...}, "items": [{...}], "leave_out": ["far_kite"]}
## The landmark is any kit prop or Blender model, drawn from the game's own angle and hazed. "stages" {stage id: {fields}}
## changes it stage by stage, so it can grow as the pips come nearer:
##   {"kind": "windmill", "at": [0.45, 0.1], "size": 0.35, "haze": 0.4, "stages": {"last-hill": {"size": 0.7, "haze": 0.2}}}
## A thing built from a model may have "moves", parts of the same model that move on it: [{"parts", "how": "watch", "reach"
## (m)}], eyes that follow what the world says to look at (look_at_spot), or {"parts", "how": "sway", "at" [x, y, z] m its
## hinge, "axis", "angle" degrees, "rate"}. With "loose" true a swaying part is modelled about its own hinge and set there:
## its parts are [a part, or {"part", "at" (m from the hinge), "rot" (degrees)}].
## "won" {fields} is what it turns into as the stage is finished (win()), with a happy hop; its "at" and "size" are glided to,
## the rest changes at once ("ducks": then drops out of sight, for an ending that has it close by); "stages" can each have their own.
## It always starts a stage exactly at "at" and never slides off the screen (HOLD), but on the stage that reaches the real one
## "real": {"at": [x, y, z] m, "from": m, "to": m} sinks it out of sight as the real one comes that near to the middle of the screen.
##
## Everything is placed in screen heights round the camera, so a far thing keeps its size on screen at every zoom. Each is one
## mesh baked once (colours on its vertices, kept until SessionRelease) and one draw call. The pose is a function of the
## backdrop's clock (space_backdrop.gd), so it is still under Reduce motion and the same at any frame rate.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const SpaceBackdrop = preload("res://presentation/kit/space_backdrop.gd")
const Skies = preload("res://content/dressing/skies.gd")
const SCRIPT_PATH := "res://presentation/kit/far_sky.gd"
const TOY := "res://presentation/kit/far_toy.gdshader"
const PLANET := "res://presentation/kit/far_planet.gdshader"
const RING := "res://presentation/kit/far_ring.gdshader"
const MODELS := "res://presentation/kit/models.gd"
const PROPS := "res://presentation/kit/props.gd"
const SPACE_SET := "res://presentation/kit/space_set.gd"
const FAR_MODEL := "res://assets/models/space_far.glb"
## How far behind the camera's middle the farthest thing stands, and how much nearer each next one is (m).
const DEPTH := 400.0
const STEP := 14.0
## A drifter comes round again after this many screen heights: wider than any phone's screen and the thing itself.
const ROUND := 3.6
## The landmark never slides further than this from where its stage starts it (screen heights).
const HOLD := 0.16

## Baked meshes by what they show, and the ball every giant is.
static var _baked: Dictionary = {}

## One far thing: {node, spec, unit (its scale for a height of one screen), share, clocked (a material that takes the clock)}
var _things: Array[Dictionary] = []
var _shown: Array = []
var _shown_stage := ""
var _won := false
## The backdrop's clock when the stage was finished.
var _clock := 0.0
## What a "watch" part looks at (global), null for nothing: then it looks about.
var _spot: Variant = null
var _look := Vector2.ZERO
## The camera's pan as the stage began.
var _from: Variant = null
## How long the landmark has been flying off to the left (screen heights at first, then faster): a last scene brings it near.
var gone := 0.0

## The landmark leaves the sky as the level's ending begins ("lands": true): it grows and slides off the top of the screen, so the
## ending can bring it down for real. When it set off (its clock), or -1.
const LEAVE := 3.0
var _left := -1.0
## How long the landmark takes to its "won" place, and when it set off (the clock), or -1.
const WIN := 2.6
var _won_at := -1.0

func send_off() -> void:
	for thing: Dictionary in _things:
		if thing.spec.get("landmark", false) and thing.spec.get("lands", false): _left = _clock

## Stands up what `vista` and the dressing's `far` name for `stage`; again only when that changes.
func dress(vista: String, far: Dictionary, stage: String, detailed: bool) -> void:
	var wanted := [vista, far, stage, detailed, _won]
	if wanted == _shown: return
	_shown = wanted
	if _shown_stage != stage:
		_shown_stage = stage
		_from = null
		_left = -1.0
		_won = false
		_won_at = -1.0
	for thing: Dictionary in _things: thing.node.queue_free()
	_things.clear()
	var sky := Skies.sky(vista)
	var out: Array = far.get("leave_out", [])
	var specs: Array = (sky.get("far", []) as Array).filter(func(spec: Dictionary) -> bool: return str(spec.get("part", "planet")) not in out)
	var landmark: Dictionary = far.get("landmark", {})
	if not landmark.is_empty():
		landmark = landmark.merged((landmark.get("stages", {}) as Dictionary).get(stage, {}), true)
		if _won:
			var now: Dictionary = (landmark.get("won", {}) as Dictionary).duplicate()
			# Where it moves to and how big are glided to (advance).
			now.erase("at")
			now.erase("size")
			landmark = landmark.merged(now, true)
		if not bool(landmark.get("hidden", false)): specs.append(landmark.merged({"landmark": true, "share": 0.05, "haze": 0.35}))
	specs = specs + far.get("items", [])
	for spec: Dictionary in specs:
		if not detailed and bool(spec.get("detail", false)): continue
		_stand(spec, sky, STEP * _things.size())

## The stage is finished (or, started again, not yet): the landmark takes its "won" look, `immediate` already there.
func win(won: bool, immediate: bool = false) -> void:
	if won == _won: return
	_won = won
	_won_at = maxf(_clock - (WIN if immediate else 0.0), 0.0) if won else -1.0
	if _shown.size() == 5: dress(_shown[0], _shown[1], _shown[2], _shown[3])

func look_at_spot(spot: Variant) -> void: _spot = spot

func _stand(spec: Dictionary, sky: Dictionary, nearer: float) -> void:
	var holder := Node3D.new()
	holder.name = "FarLandmark" if spec.get("landmark", false) else "Far%d" % _things.size()
	add_child(holder)
	var thing := {"node": holder, "spec": spec, "nearer": nearer, "unit": 1.0, "clocked": [], "moves": []}
	if spec.has("planet"): _giant(thing, sky)
	else:
		var mesh := _mesh(spec)
		if mesh == null:
			holder.queue_free()
			return
		var box := mesh.get_aabb()
		var body := MeshInstance3D.new()
		body.mesh = mesh
		body.material_override = _toy(sky, float(spec.get("haze", 0.3)))
		body.position = -box.get_center()
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(body)
		thing.unit = 1.0 / maxf(box.size.y, 0.001)
		for move: Dictionary in spec.get("moves", []):
			var loose := bool(move.get("loose", false))
			var part := MeshInstance3D.new()
			part.mesh = _mesh({"model": spec.model, "parts": move.parts, "colors": spec.get("colors", {}), "loose": loose})
			part.material_override = body.material_override
			part.position = body.position + (Vector3(move.at[0], move.at[1], move.at[2]) if loose else Vector3.ZERO)
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(part)
			thing.moves.append({"node": part, "how": move, "rest": part.position})
	_things.append(thing)

## A banded ball, 1 across, and its ring.
func _giant(thing: Dictionary, sky: Dictionary) -> void:
	var look: Dictionary = thing.spec.planet
	var keep := 1.0 - float(thing.spec.get("haze", 0.1))
	var ball := MeshInstance3D.new()
	ball.mesh = _kept("ball", func() -> Mesh:
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 72
		sphere.rings = 36
		return sphere)
	var skin := ShaderMaterial.new()
	skin.shader = LazyScripts.fetch(PLANET)
	for field: String in ["light", "dark", "spot"]: skin.set_shader_parameter(field, Color(str(look.get(field, look.light))))
	skin.set_shader_parameter("bands", float(look.get("bands", 5.0)))
	skin.set_shader_parameter("keep", keep)
	skin.set_shader_parameter("haze", Color(str(sky.get("haze", "555588"))))
	skin.set_shader_parameter("key", Color(str(sky.get("key", "fff0d6"))))
	ball.material_override = skin
	thing.node.add_child(ball)
	thing.clocked.append(skin)
	if not look.has("ring"): return
	var ring := MeshInstance3D.new()
	ring.mesh = _kept("ring", func() -> Mesh:
		var plane := PlaneMesh.new()
		plane.size = Vector2(2.3, 2.3)
		return plane)
	var dust := ShaderMaterial.new()
	dust.shader = LazyScripts.fetch(RING)
	for field: String in ["light", "dark"]: dust.set_shader_parameter(field, Color(str(look.ring[field])))
	dust.set_shader_parameter("keep", keep)
	ring.material_override = dust
	thing.node.add_child(ring)
	thing.clocked.append(dust)

func _toy(sky: Dictionary, haze: float) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = LazyScripts.fetch(TOY)
	look.set_shader_parameter("haze", Color(str(sky.get("haze", "555588"))))
	look.set_shader_parameter("key", Color(str(sky.get("key", "fff0d6"))))
	look.set_shader_parameter("shade", Color(str(sky.get("shade", "8080b0"))))
	look.set_shader_parameter("keep", 1.0 - haze)
	return look

## Poses every far thing for `camera` at `clock` (s).
func advance(clock: float, camera: Camera3D) -> void:
	var passed := clampf(clock - _clock, 0.0, 0.1)
	_clock = clock
	if _things.is_empty() or not is_instance_valid(camera) or not camera.is_inside_tree(): return
	var pan := SpaceBackdrop.pan_shift(camera)
	if _from == null: _from = pan
	var tall := camera.size
	var basis := camera.global_basis.orthonormalized()
	var middle := camera.global_position + basis.x * camera.h_offset + basis.y * camera.v_offset
	for thing: Dictionary in _things:
		var spec: Dictionary = thing.spec
		var node: Node3D = thing.node
		var phase := float(int(thing.nearer) * 7 % 11)
		var slid: Vector2 = (pan - _from) * float(spec.get("share", 0.05))
		if spec.get("landmark", false): slid = Vector2(HOLD * tanh(slid.x / HOLD), HOLD * tanh(slid.y / HOLD))
		var at := Vector2(float(spec.at[0]), float(spec.at[1])) - slid
		if spec.get("landmark", false) and gone > 0.0: at += Vector2(-1.0, 0.22) * gone * gone
		at.y += float(spec.get("bob", 0.0)) * sin(clock * 0.5 + phase)
		if spec.has("real"):
			var off := Vector3(spec.real.at[0], spec.real.at[1], spec.real.at[2]) - middle
			at.y -= 1.2 * smoothstep(-float(spec.real.from), -float(spec.real.to), -Vector2(off.dot(basis.x), off.dot(basis.y)).length())
		if spec.has("drift"): at.x = fposmod(at.x + clock * float(spec.drift) + ROUND * 0.5, ROUND) - ROUND * 0.5
		if spec.get("landmark", false):
			var since := clock - _won_at
			if spec.get("ducks", false): at.y -= 1.4 * smoothstep(0.9, 1.7, since)
			if _won_at >= 0.0 and since < 3.0: at.y += 0.035 * absf(sin(since * 7.0)) * exp(-1.3 * since)
		var size := float(spec.get("size", 0.2)) * tall
		if _won_at >= 0.0 and spec.has("won"):
			var there := smoothstep(0.0, 1.0, (clock - _won_at) / WIN)
			if spec.won.has("at"): at = at.lerp(Vector2(float(spec.won.at[0]), float(spec.won.at[1])), there)
			if spec.won.has("size"): size = lerpf(size, float(spec.won.size) * tall, there)
		if _left >= 0.0 and spec.get("landmark", false):
			var left := clampf((clock - _left) / LEAVE, 0.0, 1.0)
			size *= 1.0 + 1.6 * left
			at.y += 1.4 * left * left
		var lean: Array = spec.get("tilt", [0.0, 0.0, 0.0])
		var turn := Basis.from_euler(Vector3(deg_to_rad(lean[0]), deg_to_rad(lean[1]), deg_to_rad(float(lean[2]) + float(spec.get("rock", 0.0)) * sin(clock * 0.37 + phase))))
		if spec.has("spin"): turn = turn * Basis(Vector3.UP, deg_to_rad(float(spec.spin)) * clock)
		# The landmark is seen from the game's own angle, as the real one is; the rest face the screen.
		var stand := Basis.IDENTITY if spec.get("landmark", false) and not spec.has("tilt") else basis
		node.global_transform = Transform3D((stand * turn).scaled_local(Vector3.ONE * size * float(thing.unit)), middle + basis.x * at.x * tall + basis.y * at.y * tall - basis.z * (DEPTH - float(thing.nearer)))
		_move(thing, camera, node.global_position, clock, passed)
		for material: ShaderMaterial in thing.clocked: material.set_shader_parameter("clock", clock)

func _move(thing: Dictionary, camera: Camera3D, stands: Vector3, clock: float, passed: float) -> void:
	for move: Dictionary in thing.moves:
		var how: Dictionary = move.how
		var node: Node3D = move.node
		if str(how.how) == "sway":
			var hinge := Vector3.ZERO if bool(how.get("loose", false)) else Vector3(how.at[0], how.at[1], how.at[2])
			var turn := Basis(Vector3.RIGHT if str(how.get("axis", "z")) == "x" else Vector3.BACK, deg_to_rad(float(how.get("angle", 4.0))) * sin(clock * float(how.get("rate", 1.1)) + float(how.get("phase", 0.0))))
			node.transform = Transform3D(turn, (move.rest as Vector3) + hinge - turn * hinge)
			continue
		var to := Vector2(sin(clock * 0.31), 0.5 * sin(clock * 0.23) - 0.3)
		if _spot is Vector3:
			var away: Vector3 = camera.global_basis.inverse() * ((_spot as Vector3) - stands)
			to = (Vector2(away.x, away.y) / maxf(camera.size * 0.35, 0.1)).limit_length(1.0)
		_look = _look.lerp(to, 1.0 - exp(-6.0 * passed)) if passed > 0.0 else to
		node.position = (move.rest as Vector3) + Vector3(_look.x, _look.y, 0.0) * float(how.get("reach", 0.05))

## The share of the screen (its height by `aspect` times it) the landmark's own box covers now, for a level's checks.
func landmark_share(camera: Camera3D, aspect: float) -> float:
	for thing: Dictionary in _things:
		if not thing.spec.get("landmark", false): continue
		var body: MeshInstance3D = thing.node.get_child(0)
		var box := body.get_aabb()
		var found := Rect2()
		for corner in range(8):
			var spot := camera.global_basis.inverse() * (body.global_transform * box.get_endpoint(corner) - camera.global_position)
			var seen := Vector2(spot.x - camera.h_offset, spot.y - camera.v_offset) / camera.size
			found = Rect2(seen, Vector2.ZERO) if corner == 0 else found.expand(seen)
		return found.intersection(Rect2(-aspect * 0.5, -0.5, aspect, 1.0)).get_area() / aspect
	return 0.0

# --- one mesh a thing ------------------------------------------------------------

static func _kept(key: Variant, make: Callable) -> Mesh:
	if not _baked.has(key):
		_baked[key] = make.call()
		SessionRelease.on_exit(Callable(LazyScripts.fetch(SCRIPT_PATH), "release_cached"))
	return _baked[key]

static func release_cached() -> void:
	_baked.clear()

static func _mesh(spec: Dictionary) -> Mesh:
	var shown := {}
	for field: Variant in spec:
		if str(field) not in ["at", "size", "share", "haze", "tilt", "spin", "bob", "rock", "drift", "detail", "stages", "landmark", "hidden", "moves", "won", "ducks", "lands"]: shown[field] = spec[field]
	return _kept(shown.duplicate(true), func() -> Mesh: return _bake(_built(shown)))

## The thing as the kit builds it, off the tree.
static func _built(spec: Dictionary) -> Node3D:
	var root := Node3D.new()
	var Models: Variant = LazyScripts.fetch(MODELS)
	if spec.has("kind"):
		LazyScripts.fetch(PROPS).build(spec.merged({"at": [0, 0]}), root, 0.0, true)
		return root
	var path := str(spec.get("model", FAR_MODEL))
	var colors: Dictionary = LazyScripts.fetch(SPACE_SET).COLORS.duplicate()
	for slot: String in spec.get("colors", {}):
		var tint: Variant = spec.colors[slot]
		colors[slot] = {"color": Color(str(tint.color)), "glow": Color(str(tint.color)), "energy": 1.0} if tint is Dictionary else tint if tint is Color else Color(str(tint))
	for entry: Variant in spec.get("parts", [spec.part] if spec.has("part") else Models.parts(path)):
		var part: Dictionary = entry if entry is Dictionary else {"part": entry}
		var node: Node3D = Models.still(path, str(part.part), colors, root, not spec.has("loose"))
		if part.has("at"): node.position += Vector3(part.at[0], part.at[1], part.at[2])
		if part.has("rot"): node.rotation_degrees = Vector3(part.rot[0], part.rot[1], part.rot[2])
	return root

## Every mesh under `root` as one, each vertex in its material's colour, alpha 0 where it glows. Frees `root`.
static func _bake(root: Node3D) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var walk: Array = [[root, Transform3D.IDENTITY]]
	while not walk.is_empty():
		var step: Array = walk.pop_back()
		var node: Node = step[0]
		var xform: Transform3D = step[1]
		for child: Node in node.get_children():
			walk.append([child, xform * (child as Node3D).transform if child is Node3D and (child as Node3D).visible else xform])
		if not node is MeshInstance3D or (node as MeshInstance3D).mesh == null: continue
		var body := node as MeshInstance3D
		for surface in range(body.mesh.get_surface_count()):
			var look := body.material_override if body.material_override != null else body.mesh.surface_get_material(surface)
			if not look is BaseMaterial3D or (look as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: continue
			var paint := look as BaseMaterial3D
			var arrays := body.mesh.surface_get_arrays(surface)
			var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var tints: Variant = arrays[Mesh.ARRAY_COLOR] if paint.vertex_color_use_as_albedo else null
			var order: Variant = arrays[Mesh.ARRAY_INDEX]
			var turn := xform.basis.inverse().transposed()
			for i: int in (order if order != null and not (order as PackedInt32Array).is_empty() else range(spots.size())):
				var tint: Color = paint.albedo_color * (tints[i] if tints != null and i < tints.size() else Color.WHITE)
				tint.a = 0.0 if paint.emission_enabled and paint.emission_energy_multiplier > 0.2 else 1.0
				tool.set_color(tint)
				tool.set_normal((turn * normals[i]).normalized())
				tool.add_vertex(xform * spots[i])
				any = true
	root.free()
	if not any: return null
	tool.index()
	return tool.commit()
