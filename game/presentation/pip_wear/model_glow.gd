extends RefCounted
## What glows or twinkles on the hats and leaves made with the Blender kit (model_wear.gd calls
## add_effect for an item whose look names this script): the Lantern's halo, the Lighthouse lamp's
## halo, beam and breathing glass, and the Gold leaf's sparkles. Same values as the code-built
## items (lantern.gd, lighthouse_lamp.gd, gold_leaf.gd).
const Kit = preload("res://presentation/kit/pip_wear_kit.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Meshes = preload("res://presentation/spirit_meshes.gd")

const LANTERN_AT := Vector3(0.37, 0.2, 0.205)
const LAMP_AT := Vector3(0.205, 0.228, 0.0)
const LAMP_TURN := Vector3(0.12, 0.0, -0.5)
const LAMP_GLASS := Vector3(0.0, 0.246, 0.0)
const LIGHT := Color("ffd98a")
const GLASS_ENERGY := 1.7
const BREATH := 4.0
const GLOW_STRENGTH := 0.8
const BEAM_STRENGTH := 0.22

static func add_effect(look: RefCounted) -> void:
	var id := str(look.outfit.get(look.slot(), ""))
	match id:
		"lantern": _lantern(look)
		"lighthouse_lamp": _lamp(look)
		"gold_leaf": _gold(look)

static func _lantern(look: RefCounted) -> void:
	var glow := Kit.halo(0.2, Color("ffb85c"), 0.55)
	glow.position = LANTERN_AT
	look.attach(look.head(), glow)

static func _lamp(look: RefCounted) -> void:
	var head: Node3D = look.head()
	var glass := Kit.glow_material(LIGHT, LIGHT, GLASS_ENERGY)
	var lens := head.find_child("lh_light", true, false) as MeshInstance3D
	if lens != null: lens.material_override = glass
	var place := Kit.Parts.place(LAMP_AT, LAMP_TURN)
	var at := place * LAMP_GLASS
	var halo := Kit.halo(0.22, LIGHT, GLOW_STRENGTH)
	halo.position = at + at.normalized() * 0.035
	look.attach(head, halo)
	var beam := Kit.beam("lighthouse_lamp", Vector3(0.324, 0.443, 0.0), Vector3(1.0, 0.08, -0.15), 0.6, 0.22, BEAM_STRENGTH)
	look.attach(head, beam)
	var halo_material: StandardMaterial3D = halo.material_override
	var beam_material: StandardMaterial3D = beam.material_override
	look.animate(func(_worn: RefCounted, seconds: float) -> void:
		var breath := 0.5 - 0.5 * cos(seconds * TAU / BREATH)
		glass.emission_energy_multiplier = GLASS_ENERGY * (0.7 + 0.3 * breath)
		halo_material.albedo_color.a = GLOW_STRENGTH * (0.6 + 0.4 * breath)
		beam_material.albedo_color.a = BEAM_STRENGTH * (0.5 + 0.5 * breath))

static func _gold(look: RefCounted) -> void:
	var gold: Script = load("res://presentation/pip_wear/gold_leaf.gd")
	look.set_material(look.leaf(), gold.call("material"))
	gold.call("sparkle", look)
