extends SceneTree
## The Blender-kit hats and leaves (content/cosmetics/model_looks.gd): every entry names a real hat or
## leaf item and a real part of its model, paints exactly that part's slots, and the item's descriptor
## names the model art script (presentation/pip_wear/model_wear.gd).
const ModelLooks = preload("res://content/cosmetics/model_looks.gd")
const Models = preload("res://presentation/kit/models.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Index = preload("res://content/cosmetics/index.gd")
const ModelWear = preload("res://presentation/pip_wear/model_wear.gd")

const ART := "res://presentation/pip_wear/model_wear.gd"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)

func _run() -> void:
	for id: String in ModelLooks.LOOKS:
		var look: Dictionary = ModelLooks.LOOKS[id]
		var slot := Catalog.slot(id)
		_check(slot == "hat" or slot == "leaf", "%s is a hat or a leaf: %s" % [id, slot])
		var path := str(look.model)
		var part := str(look.part)
		_check(Models.parts(path).has(part), "%s: %s has the part %s" % [id, path, part])
		var slots := Models.slots(path, part)
		var colors: Dictionary = look.colors
		for name: String in slots: _check(colors.has(name), "%s paints its slot %s" % [id, name])
		for name: String in colors: _check(slots.has(name), "%s has no colour for a slot the part lacks: %s" % [id, name])
		_check(part.begins_with(slot + "_"), "%s's part is named for its slot: %s" % [id, part])
		_check(Catalog.art(id) == ART, "%s is drawn by the model art" % id)
		if look.has("tint"): _check(ModelWear.tint(id, Color.BLACK) == Color(str(colors.get(look.tint, ""))), "%s's flat drawing takes its worn colour" % id)
		if look.has("turn"):
			# Shown alone: the centre slot sits at the origin, its flat side toward +z.
			var alone: MeshInstance3D = ModelWear.emblem(id)
			var only: Dictionary = {}
			for name: String in slots: only[name] = Color.WHITE if name == look.centre else null
			var middle: AABB = alone.transform * Models.painted(path, part, only).get_aabb()
			_check(middle.get_center().length() < 0.01 and middle.size.z < middle.size.x and middle.size.z < middle.size.y, "%s alone is centred and faces front: %s" % [id, str(middle)])
			for name: String in slots: only[name] = Color.WHITE if name == look.tail else null
			var tail: Vector3 = (alone.transform * Models.painted(path, part, only).get_aabb()).get_center()
			_check(tail.y < -0.02 and absf(tail.x) < 0.02, "%s's tail hangs straight down: %s" % [id, str(tail)])
			alone.free()
	var used: Array = ModelLooks.LOOKS.values().map(func(look: Dictionary) -> String: return str(look.part))
	for path: String in [ModelLooks.HATS, ModelLooks.LEAVES]:
		for part: String in Models.parts(path): _check(used.has(part), "%s: the part %s is used by a look" % [path, part])
	for id: String in Index.ids():
		if Catalog.art(id) == ART: _check(ModelLooks.LOOKS.has(id), "%s names the model art but has no look" % id)
	Models.release_cached()
	print("MODEL LOOKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
