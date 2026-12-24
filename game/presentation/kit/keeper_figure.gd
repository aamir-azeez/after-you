extends Node3D
## World kit: the stamp keeper at work, as the prop kind "stamp_keeper"
## (kit/props.gd): the mushroom holding his stamp upside down, at his low desk
## with the ink pad and the papers. His "work" clip is one pass of his hum, a
## thump in each of the hum's gaps, and runs on the same clock as the sound
## (services/soundscape.gd loop_position), so what is seen and heard stay
## together. The model is assets/characters/keeper.glb with keeper.json, which
## also serves him as a talker: its other clips (walk, turn_stamp, thump_face,
## smash_face and the moods) are played by name.

const SpiritFace = preload("res://presentation/spirit_face.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Models = preload("res://presentation/kit/models.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const MODEL := "res://assets/characters/keeper.glb"
const META := "res://assets/characters/keeper.json"
const DESK := "res://assets/models/keeper_desk.glb"
const WORK := "work"
const COLORS := {"desk": Color("a9754a"), "desk_leg": Color("855a39"), "tin": Color("8d9aa0"), "ink": InkCircle.INK,
	"paper": Color("f4ecd8"), "crate": Color("b8925f"), "crate_band": Color("8a6a44")}
## Where the desk's things stand from his feet (metres): [part, x, y, z, turn in degrees].
const SET := [["desk", 0.0, 0.0, 0.479, 0.0], ["inkpad", 0.302, 0.126, 0.445, -6.0], ["pile", -0.294, 0.126, 0.462, 0.0], ["sheet", 0.008, 0.126, 0.462, 4.0]]
## The circles he has already made: on the sheet under the stamp and on his pile
## [x, y, z, radius, variant].
const PRINTED := [[0.008, 0.133, 0.462, 0.05, 1], [-0.31, 0.204, 0.425, 0.046, 2], [-0.26, 0.204, 0.5, 0.046, 3]]

var clip := WORK
var _meta: Dictionary = {}
var _player: AnimationPlayer
var _face: RefCounted
var _eyes: Array[Node3D] = []
var _world: Node
var _at := 0.0

## The prop's own node: he stands on its origin facing +z, his desk before him
## unless "desk" is false.
static func build(root: Node3D, spec: Dictionary) -> void:
	var figure: Node3D = LazyScripts.fetch("res://presentation/kit/keeper_figure.gd").new()
	figure.name = "Keeper"
	figure.scale = Vector3.ONE * float(spec.get("size", 1.0))
	root.add_child(figure)
	figure.setup(bool(spec.get("desk", true)))

func setup(desk: bool) -> void:
	_meta = JSON.parse_string(FileAccess.get_file_as_string(META))
	var body: Node3D = (LazyScripts.fetch(MODEL) as PackedScene).instantiate()
	add_child(body)
	_player = body.find_children("*", "AnimationPlayer", true, false)[0]
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_face = SpiritFace.new(Color(str(_meta.head_color)))
	(body.find_child("Head", true, false) as MeshInstance3D).material_override = _face.material
	_eyes.assign([body.find_child("EyeL", true, false), body.find_child("EyeR", true, false)])
	ContactShadows.mark(body, true)
	if desk:
		for item: Array in SET:
			var part := Models.still(DESK, str(item[0]), COLORS, self, false)
			part.position = Vector3(item[1], item[2], item[3])
			part.rotation.y = deg_to_rad(float(item[4]))
			ContactShadows.mark(part)
		for print_spec: Array in PRINTED:
			var holder := Node3D.new()
			holder.position = Vector3(print_spec[0], print_spec[1], print_spec[2])
			add_child(holder)
			InkCircle.build(holder, {"radius": float(print_spec[3]) * 100.0, "variant": print_spec[4]})
	pose(WORK, 0.0)

## Stands him at `at` seconds into `name`, the same on any phone.
func pose(name: String, at: float) -> void:
	clip = name
	var info: Dictionary = _meta.clips[name]
	_at = fposmod(at, float(info.length)) if info.loop else clampf(at, 0.0, float(info.length))
	if _player.assigned_animation != name: _player.play(name)
	_player.seek(_at, true)
	var eyes := "normal"
	for change: Array in info.eyes:
		if float(change[0]) <= _at + 0.001: eyes = str(change[1])
	var lid := 1.0
	for blink: float in info.blinks:
		if _at >= blink and _at < blink + 0.13: lid = 0.06 if absf(_at - blink - 0.065) < 0.033 else 0.5
	_face.request({"thinking": Look.HUH}.get(eyes, StringName(eyes)), true)
	for eye: Node3D in _eyes: eye.scale.y = lid
	_face.place_eyes(_eyes, Vector2.ZERO)

func _ready() -> void:
	var node := get_parent()
	while node != null and not "reduced_motion" in node: node = node.get_parent()
	_world = node

func _process(_delta: float) -> void:
	if clip != WORK or not is_visible_in_tree(): return
	# Reduce motion: he holds still, the hum goes on.
	if _world != null and _world.reduced_motion: return
	pose(WORK, float(Time.get_ticks_msec()) / 1000.0)
