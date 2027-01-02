extends SceneTree
## The ability back items (services/ability_catalog.gd, services/outfit.gd BACK,
## presentation/pip_wear/ability_back.gd, models from the Blender kit):
## - an outfit keeps a valid "<ability>:<level>" back and drops any other, and
##   the snapshot key tells a pip with a back item from one without;
## - every model (each ability, three levels) exists, stays within its
##   triangle budget and paints only slots the palette has; each level of the
##   first four holds every part of the level before it;
## - a pip wears one on its back, behind the torso and below the head's middle,
##   through the shared dress path (SpiritVisual.wear) and comes off exactly;
## - the sleeper's eye mask and earplugs hang on the pack awake, go to its face and ears while it dozes and back on waking;
## - the swap sparkle and the lifesaver pop last their time, free themselves, and
##   draw a still, short version under Reduce motion.
const Spirit = preload("res://presentation/spirit_visual.gd")
const Outfit = preload("res://services/outfit.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const AbilitiesPage = preload("res://presentation/wardrobe_abilities.gd")
const Art = preload("res://presentation/pip_wear/ability_back.gd")
const Models = preload("res://presentation/kit/models.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const LevelUp = preload("res://presentation/kit/ability_levelup.gd")
const Fx = preload("res://presentation/kit/ability_fx.gd")
const Idle = preload("res://presentation/spirit_idle.gd")
const Look = preload("res://presentation/spirit_look.gd")
const SlotLooks = preload("res://presentation/slot_looks.gd")
const AbilityState = preload("res://services/ability_state.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const AbilityStateTest = preload("res://tests/test_ability_state.gd")

## A hat's added triangles (tests/test_pip_outfit.gd HAT_TRIANGLES).
const MAX_TRIANGLES := 300
## The pieces each ability's level 3 holds, and the level that brings each.
const PIECES := {
	"sleep": {"item": 1, "mask": 2, "face": 2, "plugs": 3, "ears": 3},
	"swap": {"item": 1},
	"throw": {"item": 1},
	"lifesaver": {"item": 1},
}
## The pieces of the second set, whose every level is an item of its own.
const OWN_PIECES := {
	"squirter:1": ["pack", "straps"], "squirter:2": ["pack", "straps", "tool"], "squirter:3": ["straps", "tool"],
	"fishingrod:1": ["float", "line", "straps", "tool"], "fishingrod:2": ["float", "line", "pack", "straps", "tool"], "fishingrod:3": ["float", "line", "pack", "straps", "tool"],
	"yoyo:1": ["straps", "tool"], "yoyo:2": ["straps", "tool"], "yoyo:3": ["straps", "tool"],
}
## Triangles of a level 1 and 2 file, and of a level 3 file (the budget in each model's META).
const MAX_TRIANGLES_L3 := 400
const MAX_TRIANGLES_L2 := 300
const MAX_TRIANGLES_OWN := 2500
## Behind the torso's back (back frame z; a round piece may press a centimetre into it), and no
## higher than this (back frame y: the torso's top, a little over).
const MOST_FORWARD := 0.03
const MOST_UP := 0.41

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
	await _card_yaw()
	_worn()
	_swap_worn()
	_sleeping()
	_levelup()
	await _effects()
	Models.release_cached()
	for child: Node in root.get_children():
		if child is Spirit: child.free()
	print("ABILITY BACK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## An item card's pip that wears only an ability pack rests turned to its back; a card of any other item, a card with
## other items, and a player's pip wearing only a pack (not a card) keep the front view.
func _card_yaw() -> void:
	var size := Vector2i(96, 118)
	var worn := {"hat": "daisy", "back": "sleep:1"}
	for pair: Array in [[{"back": "sleep:1"}, true], [{"back": "throw:3"}, true], [Outfit.of("daisy"), false], [worn, false], [{}, false], [{"back": "sleep:1"}, false, false]]:
		var pip := PipAvatar.new(true, Look.PEACH, Vector2(size), true)
		pip.item_card = pair.size() < 3
		pip.outfit = pair[0]
		root.add_child(pip)
		var yaw: float = PipAvatar.BACK_YAW if pair[1] else PipAvatar.REST_YAW
		_check(pip._wanted == Snapshots.key(Look.PEACH, pair[0], pip.still_size(), yaw, pip.face, pip.fixed_fov), "a still pip wearing %s rests at %s" % [str(pair[0]), "the back view" if pair[1] else "the front view"])
		pip.free()
	_check(Outfit.back_only({"back": "sleep:2"}) and not Outfit.back_only({"back": "nap:1"}) and not Outfit.back_only(worn), "back_only is a valid pack with nothing else")
	_check(absf(PipAvatar.BACK_YAW) > PI / 2.0, "the back view faces away from the camera")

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
	for id: String in AbilityCatalog.ids(): _check(ResourceLoader.exists(AbilitiesPage.art_path(id)), "%s has its picture on the shop's card" % id)
	for id: String in AbilityCatalog.ids():
		var own := id in AbilityCatalog.BACK_ITEMS
		_check(own or PIECES.has(id), "the test knows the pieces of %s" % id)
		var before: Array[String] = []
		for level in range(1, AbilityCatalog.MAX_LEVEL + 1):
			var path := AbilityCatalog.model_path(id, level)
			_check(ResourceLoader.exists(path), "%s exists" % path)
			var palette: Dictionary = (Art.COLORS.get(id, {}) as Dictionary).get(level, {})
			_check(not palette.is_empty(), "%s level %d has a palette" % [id, level])
			var parts := Models.parts(path)
			var expected: Array[String] = []
			for part: String in PIECES.get(id, {}):
				if int(PIECES[id][part]) <= level: expected.append(part)
			if own: expected.assign(OWN_PIECES[Outfit.back_of(id, level)])
			expected.sort()
			_check(parts == expected, "%s holds %s (has %s)" % [path, expected, parts])
			for part: String in ([] if own else before): _check(part in parts, "%s keeps %s from the level before" % [path, part])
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
					# The straps go round the pip, so a box says nothing of these.
					if own or Art.HEAD_PARTS.has(part): continue
					_check(box.end.z <= MOST_FORWARD + 0.001, "%s %s stays behind the back (z %.3f)" % [path, part, box.end.z])
					_check(box.end.y <= MOST_UP + 0.001, "%s %s stays under the head (y %.3f)" % [path, part, box.end.y])
				holder.free()
			var budget: int = {1: MAX_TRIANGLES, 2: MAX_TRIANGLES_L2, 3: MAX_TRIANGLES_L3}[level] if not own else MAX_TRIANGLES_OWN
			_check(triangles > 0 and triangles <= budget, "%s is %d triangles, within %d" % [path, triangles, budget])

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

## Wear A, then B, again and again (no waits): the state and the pip's nodes agree that only B is worn, however
## the swaps go, through the shared path every pip view reads (AbilityEquip.equipped, then SpiritVisual.wear).
func _swap_worn() -> void:
	var path := "user://test-ability-wear-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	var state: RefCounted = AbilityState.new(path)
	state.note_view("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", AbilityStateTest.part({"sleep": 2.0, "swap": 3.0, "throw": 1.0}))
	AbilityState.use_shared(state)
	var spirit := _spirit()
	var order := ["sleep", "swap", "swap", "throw", "sleep", "throw", "swap", "sleep", "swap"]
	for id: String in order:
		state.wear("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", id)
		var worn := AbilityEquip.equipped()
		var back := Outfit.back_of(str(worn.get("id", "")), int(worn.get("level", 0)))
		spirit.wear({"back": back})
		var packs: Array = spirit.upper_body.get_children().filter(func(node: Node) -> bool: return node.name == Art.NODE_NAME)
		_check(worn.get("id") == id and spirit.outfit().get("back") == back and packs.size() == 1, "wearing %s leaves only %s on the pip: %d packs" % [id, back, packs.size()])
		_check(state.worn("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa") == id and state.equipped().get("id") == id, "and %s is the one the state keeps" % id)
	# Wear A, start a level: the button's ability (the kept one, AbilityEquip.in_level) and the pips' pack are A.
	var key := "regression|solo"
	state.wear("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "sleep")
	var kept: Dictionary = AbilityEquip.in_level(key)
	_check(kept.get("id") == "sleep" and SlotLooks.solo(kept).p0.get("back") == "sleep:2" and SlotLooks.solo(kept).p1.get("back") == "sleep:2", "A level started wearing sleep: its button and both pips' packs are sleep")
	# Wear B in the wardrobe mid-level, then play the last turn again (even the level's only, nothing saved) or resume
	# after a restart: every ask is the one place, and answers A for the button, the rules and the pack.
	state.wear("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "swap")
	var resumed := AbilityState.new(state.path)
	resumed.wear("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "swap")
	for asker: RefCounted in [state, resumed]:
		AbilityState.use_shared(asker)
		kept = AbilityEquip.in_level(key)
		_check(kept.get("id") == "sleep" and SlotLooks.solo(kept).p0.get("back") == "sleep:2", "wearing swap mid-level leaves the level's button and pack on sleep (retry, next turn, resume)")
	AbilityState.use_shared(state)
	_check(AbilityEquip.equipped().get("id") == "swap" and SlotLooks.solo().p0.get("back") == "swap:3" and state.worn("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa") == "swap", "while the shop, Home and the live state read swap")
	# Restart the level (released): it picks up swap, for the button and the pack.
	AbilityEquip.release_level(key)
	kept = AbilityEquip.in_level(key)
	_check(kept.get("id") == "swap" and SlotLooks.solo(kept).p0.get("back") == "swap:3", "restarted, the level's button and pack are swap")
	state.wear("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "throw")
	_check(AbilityEquip.in_level("regression|other").get("id") == "throw", "the next level takes the ability worn then")
	# A read for another player makes that scope the active one: the game reads the scope the shop reads.
	state.note_view("https://wear.example.test", "bbbbbbbbbbbbbbbbbbbbbb", AbilityStateTest.part({"swap": 1.0}))
	_check(state.equipped().is_empty() and state.worn("https://wear.example.test", "bbbbbbbbbbbbbbbbbbbbbb").is_empty(), "the active scope follows the last read")
	state.wear("https://wear.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "")
	spirit.wear({"back": Outfit.back_of(str(AbilityEquip.equipped().get("id", "")), 1)})
	_check(AbilityEquip.equipped().is_empty() and spirit.upper_body.get_node_or_null(Art.NODE_NAME) == null, "taking it off leaves no pack")
	spirit.free()
	AbilityState.use_shared(null)
	DirAccess.remove_absolute(path)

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
	for _i in range(3): spirit.advance_motion(Vector3.ZERO, 0.1, false)
	var packed := {"mask": true, "plugs": true, "face": false, "ears": false}
	for part: String in packed: _check((holder.get_node(part) as Node3D).visible == packed[part], "awake, %s is %s" % [part, "on the pack" if packed[part] else "away"])
	var face := holder.get_node("face") as Node3D
	spirit.set_pose(Idle.DOZE, {}, true)
	for _i in range(30): spirit.advance_motion(Vector3.ZERO, 0.1, false)
	for part: String in packed: _check((holder.get_node(part) as Node3D).visible == not packed[part], "asleep, %s is %s" % [part, "away" if packed[part] else "on the head"])
	var at := (holder.global_transform * face.transform * Art.POP_ABOUT["face"])
	_check(at.is_equal_approx(spirit.upper_body.to_global(Art.POP_ABOUT["face"])), "the face piece sits on the face in the upper body's own space at rest: %s" % [at])
	spirit.set_pose(Idle.REST, {}, true)
	for _i in range(30): spirit.advance_motion(Vector3.ZERO, 0.1, false)
	for part: String in packed: _check((holder.get_node(part) as Node3D).visible == packed[part], "awake again, %s is back %s" % [part, "on the pack" if packed[part] else "away"])
	spirit.wear({})
	_check(spirit.upper_body.get_node_or_null(Art.NODE_NAME) == null, "the head pieces come off with the pack")
	spirit.free()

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
