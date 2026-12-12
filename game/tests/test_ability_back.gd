extends SceneTree
## The ability back items (services/ability_catalog.gd, services/outfit.gd BACK,
## presentation/pip_wear/ability_back.gd, models from the Blender kit):
## - an outfit keeps a valid "<ability>:<level>" back and drops any other, and
##   the snapshot key tells a pip with a back item from one without;
## - all twelve models (four abilities, three levels) exist, stay within a
##   hat's triangle budget, paint only slots the palette has, and each level
##   holds every part of the level before it;
## - a pip wears one on its back, behind the torso and below the head's middle,
##   through the shared dress path (SpiritVisual.wear) and comes off exactly;
## - the sleeper's mask, earplugs and pillow go to its face, ears and head when
##   it dozes and hang again when it wakes;
## - the swap sparkle and the lifesaver pop last their time, free themselves, and
##   draw a still, short version under Reduce motion.
const Spirit = preload("res://presentation/spirit_visual.gd")
const Outfit = preload("res://services/outfit.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Art = preload("res://presentation/pip_wear/ability_back.gd")
const Models = preload("res://presentation/kit/models.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const LevelUp = preload("res://presentation/kit/ability_levelup.gd")
const Fx = preload("res://presentation/kit/ability_fx.gd")
const Idle = preload("res://presentation/spirit_idle.gd")
const Look = preload("res://presentation/spirit_look.gd")

## A hat's added triangles (tests/test_pip_outfit.gd HAT_TRIANGLES).
const MAX_TRIANGLES := 300
## The pieces each ability's level 3 holds, and the level that brings each.
const PIECES := {
	"sleep": {"pillow": 1, "mask_strap": 2, "eye_mask": 2, "mask_band": 2, "plug_cord": 3, "earplug_left": 3, "earplug_right": 3},
	"swap": {"badge": 1, "buddies": 2, "bow": 3},
	"throw": {"pouch": 1, "slingshot": 2, "bandolier": 3},
	"lifesaver": {"ring": 1, "duck": 2, "flag": 3},
}
## Behind the torso's back (back frame z; a round piece may press a centimetre into it), and no
## higher than this (back frame y: the torso's top, a little over).
const MOST_FORWARD := 0.012
const MOST_UP := 0.24

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)

func _run() -> void:
	_outfit_rules()
	_models()
	_worn()
	_sleeping()
	_levelup()
	await _effects()
	Models.release_cached()
	for child: Node in root.get_children():
		if child is Spirit: child.free()
	print("ABILITY BACK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _outfit_rules() -> void:
	_check(Outfit.back_of("sleep", 2) == "sleep:2", "back_of names ability and level")
	_check(Outfit.back_of("sleep", 4).is_empty() and Outfit.back_of("sleep", 0).is_empty() and Outfit.back_of("nap", 1).is_empty(), "back_of refuses an unknown level or ability")
	_check(Outfit.from({"back": "throw:3"}).get("back") == "throw:3", "a valid back survives from()")
	for bad: Variant in ["sleep", "sleep:4", "sleep:x", "nap:1", "sleep:01", "sleep:1:1", "", 3]:
		_check(not Outfit.from({"back": bad}).has("back"), "an invalid back is dropped: %s" % [bad])
	_check(Outfit.back_ability("lifesaver:2") == "lifesaver" and Outfit.back_level("lifesaver:2") == 2, "a back reads as ability and level")
	var plain := Outfit.digest({})
	_check(plain == Outfit.digest(Outfit.from({"back": "bad"})), "an outfit without a back keeps its key")
	_check(Outfit.digest({"back": "sleep:1"}) != plain and Outfit.digest({"back": "sleep:1"}) != Outfit.digest({"back": "sleep:2"}), "the key tells backs apart")
	var size := Vector2i(72, 100)
	_check(Snapshots.key(Look.PEACH, {"back": "swap:1"}, size, 0.0) != Snapshots.key(Look.PEACH, {}, size, 0.0), "a still pip with a back item has its own picture")
	_check(not Outfit.is_empty({"back": "swap:1"}), "a back item counts as wearing something")

func _models() -> void:
	for id: String in AbilityCatalog.ids():
		_check(PIECES.has(id), "the test knows the pieces of %s" % id)
		var palette: Dictionary = Art.COLORS.get(id, {})
		_check(not palette.is_empty(), "%s has a palette" % id)
		var before: Array[String] = []
		for level in range(1, AbilityCatalog.MAX_LEVEL + 1):
			var path := AbilityCatalog.model_path(id, level)
			_check(ResourceLoader.exists(path), "%s exists" % path)
			var parts := Models.parts(path)
			var expected: Array[String] = []
			for part: String in PIECES.get(id, {}):
				if int(PIECES[id][part]) <= level: expected.append(part)
			expected.sort()
			_check(parts == expected, "%s holds %s (has %s)" % [path, expected, parts])
			for part: String in before: _check(part in parts, "%s keeps %s from the level before" % [path, part])
			before = parts
			var triangles := 0
			for part: String in parts:
				for slot: String in Models.slots(path, part):
					_check(palette.has(slot), "%s %s: the palette has slot %s" % [path, part, slot])
				var holder := Node3D.new()
				var node := Models.still(path, part, palette, holder)
				for leaf: Node in node.get_children():
					var mesh := (leaf as MeshInstance3D).mesh
					for surface in range(mesh.get_surface_count()):
						var arrays := mesh.surface_get_arrays(surface)
						triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
					var box := (leaf as MeshInstance3D).transform * mesh.get_aabb()
					box = node.transform * box
					_check(box.end.z <= MOST_FORWARD + 0.001, "%s %s stays behind the back (z %.3f)" % [path, part, box.end.z])
					_check(box.end.y <= MOST_UP + 0.001, "%s %s stays under the head (y %.3f)" % [path, part, box.end.y])
				holder.free()
			_check(triangles > 0 and triangles <= MAX_TRIANGLES, "%s is %d triangles, within a hat's %d" % [path, triangles, MAX_TRIANGLES])

func _spirit() -> Node3D:
	var spirit: Node3D = Spirit.new(Look.PEACH)
	root.add_child(spirit)
	spirit.advance_motion(Vector3.ZERO, 0.001, false)
	return spirit

func _worn() -> void:
	var spirit := _spirit()
	var bare: int = spirit.upper_body.get_child_count()
	_check(spirit.upper_body.get_node_or_null(Art.NODE_NAME) == null, "a bare pip has no back item")
	for id: String in AbilityCatalog.ids():
		for level in range(1, AbilityCatalog.MAX_LEVEL + 1):
			spirit.wear({"back": Outfit.back_of(id, level)})
			var held := spirit.upper_body.get_node_or_null(Art.NODE_NAME) as Node3D
			_check(held != null and held.get_child_count() >= 1, "%s level %d is on the back" % [id, level])
			if held != null: _check(held.position.is_equal_approx(Art.ANCHOR) and is_equal_approx(held.scale.x, Art.SCALE), "%s level %d sits high on the back" % [id, level])
	spirit.wear({"hat": "daisy", "back": "swap:2"})
	_check(spirit.upper_body.get_node_or_null(Art.NODE_NAME) != null, "a hat and a back item go together")
	spirit.wear({})
	_check(spirit.upper_body.get_child_count() == bare and spirit.upper_body.get_node_or_null(Art.NODE_NAME) == null, "taking it off leaves nothing")
	spirit.free()

func _levelup() -> void:
	var spirit := _spirit()
	_check(LevelUp.start(spirit, "sleep", 1, 2, false) == null, "a pip with no pack has no level-up moment")
	spirit.wear({"back": "sleep:2"})
	var real := spirit.upper_body.get_node(Art.NODE_NAME) as Node3D
	var kids: int = spirit.upper_body.get_child_count()
	var moment: RefCounted = LevelUp.start(spirit, "sleep", 1, 2, false)
	_check(moment != null and not real.visible and spirit.upper_body.get_child_count() > kids, "the old level's pack stands in while the new one waits")
	moment.advance(LevelUp.PEAK - 0.01)
	_check(not real.visible, "the old pack stays until the peak")
	moment.advance(0.02)
	_check(real.visible and real.scale.x > Art.SCALE, "the new pack shows at the peak, popped big")
	moment.advance(0.3)
	moment.finish()
	var again: RefCounted = LevelUp.start(spirit, "sleep", 1, 2, false)
	again.advance(LevelUp.PEAK + 0.1)
	again.finish()
	_check(real.visible and real.scale.is_equal_approx(Vector3.ONE * Art.SCALE), "skipping ends with the new pack at rest")
	moment = LevelUp.start(spirit, "sleep", 1, 2, false)
	moment.advance(LevelUp.DURATION)
	_check(moment.is_done() and real.scale.is_equal_approx(Vector3.ONE * Art.SCALE), "it ends on its own at its time with the pack at rest")
	var badge := spirit.get_node_or_null("AbilityLevelBadge")
	_check(badge == null or badge.is_queued_for_deletion(), "its badge is let go")
	var calm: RefCounted = LevelUp.start(spirit, "sleep", 1, 2, true)
	_check(calm != null and real.visible and calm.advance(0.1) and is_equal_approx(real.scale.x, Art.SCALE), "Reduce motion swaps at once with no pop")
	calm.finish()
	spirit.free()

func _sleeping() -> void:
	var spirit := _spirit()
	spirit.wear({"back": "sleep:3"})
	var holder := spirit.upper_body.get_node(Art.NODE_NAME) as Node3D
	var mask := holder.get_node("eye_mask") as Node3D
	var plug := holder.get_node("earplug_left") as Node3D
	var pillow := holder.get_node("pillow") as Node3D
	var mask_rest := mask.position
	var pillow_rest := pillow.position
	var plug_rest := plug.position
	spirit.set_pose(Idle.DOZE, {}, true)
	for _i in range(30): spirit.advance_motion(Vector3.ZERO, 0.1, false)
	_check(mask.position.distance_to(Art.to_holder(Art.FACE)) < 0.02 and mask.scale.x > 1.5, "a dozing pip wears the mask over its eyes: %s" % [mask.position])
	_check(plug.position.distance_to(Art.to_holder(Vector3(-Art.EAR, Art.EAR_AT.y, Art.EAR_AT.z))) < 0.02, "a dozing pip has the plug in its ear: %s" % [plug.position])
	_check(pillow.position.distance_to(Art.to_holder(Art.PILLOW_AT)) < 0.02, "a dozing pip rests on its pillow: %s" % [pillow.position])
	spirit.set_pose(Idle.REST, {}, true)
	for _i in range(30): spirit.advance_motion(Vector3.ZERO, 0.1, false)
	_check(mask.position.distance_to(mask_rest) < 0.001 and pillow.position.distance_to(pillow_rest) < 0.001 and plug.position.distance_to(plug_rest) < 0.001, "awake, the pieces hang again")
	spirit.free()
	var other := _spirit()
	other.wear({"back": "swap:3"})
	_check(other.upper_body.get_node(Art.NODE_NAME).get_node("badge").position.is_equal_approx(Models.transform(AbilityCatalog.model_path("swap", 3), "badge").origin), "another ability's pieces stay where they hang")
	other.free()

func _effects() -> void:
	for kind: StringName in [Fx.SWAP, Fx.POP]:
		for reduced: bool in [false, true]:
			var parent := Node3D.new()
			root.add_child(parent)
			var burst: RefCounted = Fx.start(kind, parent, Vector3(0, 0.3, 0), 0.7, reduced)
			var made := parent.get_child_count() == 1
			var time := 0.0
			var lasted := false
			while burst.advance(1.0 / 60.0) and time < 5.0:
				lasted = true
				time += 1.0 / 60.0
			_check(made and lasted, "%s (reduced %s) draws while it lasts" % [kind, reduced])
			_check(absf(time - float(Fx.LIFE[kind])) < 0.05, "%s (reduced %s) lasts its %.2f s, took %.2f" % [kind, reduced, Fx.LIFE[kind], time])
			parent.queue_free()
			await process_frame
