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
	"paper": Color("f4ecd8"), "crate": Color("b8925f"), "crate_band": Color("8a6a44"),
	"cover": Color("2f3e66"), "page": Color("f7efdc"), "photo": Color("f0b48a"), "line": Color("a9a3b8")}
## Where the desk's things stand from his feet, in his model's own units ("scale" in keeper.json makes both metres):
## [part, x, y, z, turn in degrees].
const SET := [["desk", 0.0, 0.0, 1.14, 0.0], ["inkpad", 0.72, 0.3, 1.06, -6.0], ["pile", -0.7, 0.3, 1.1, 0.0], ["sheet", 0.02, 0.3, 1.1, 4.0]]
## The circles he has already made: on the sheet under the stamp and on his pile
## [x, y, z, radius, variant].
const PRINTED := [[0.02, 0.32, 1.1, 0.13, 1], [-0.738, 0.489, 1.012, 0.11, 2], [-0.62, 0.489, 1.19, 0.11, 3]]
## The eyes shut in the middle of a blink, and half way (SHUT is drawn whole, so only the half is a squash).
const BLINK := 0.13
const BLINK_SHUT := 0.033
const HALF_LID := 0.5

var clip := WORK
var _meta: Dictionary = {}
var _player: AnimationPlayer
var _face: RefCounted
## The model's own names for looks (keeper.json "faces"), each the pips' face it is drawn with.
var _faces: Dictionary = {}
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
	_faces = _meta.faces
	_face = SpiritFace.new(Color(str(_meta.head_color)))
	(body.find_child("Head", true, false) as MeshInstance3D).material_override = _face.material
	_eyes.assign([body.find_child("EyeL", true, false), body.find_child("EyeR", true, false)])
	ContactShadows.mark(body, true)
	var unit := float(_meta.scale)
	if desk:
		for item: Array in SET:
			var part := Models.still(DESK, str(item[0]), COLORS, self, false)
			part.position = Vector3(item[1], item[2], item[3]) * unit
			part.rotation.y = deg_to_rad(float(item[4]))
			ContactShadows.mark(part)
		for print_spec: Array in PRINTED:
			var holder := Node3D.new()
			holder.position = Vector3(print_spec[0], print_spec[1], print_spec[2]) * unit
			add_child(holder)
			InkCircle.build(holder, {"radius": float(print_spec[3]) * unit * 100.0, "variant": print_spec[4]})
	pose(WORK, 0.0)

## Stands him at `at` seconds into `name`, the same on any phone.
func pose(name: String, at: float) -> void:
	clip = name
	var info: Dictionary = _meta.clips[name]
	_at = fposmod(at, float(info.length)) if info.loop else clampf(at, 0.0, float(info.length))
	if _player.assigned_animation != name: _player.play(name)
	_player.seek(_at, true)
	var eyes := &"normal"
	for change: Array in info.eyes:
		if float(change[0]) <= _at + 0.001: eyes = StringName(str(change[1]))
	var look := StringName(_faces.get(eyes, eyes))
	var lid := 1.0
	for blink: float in info.blinks:
		if _at < blink or _at >= blink + BLINK or look in Look.STROKED: continue
		if absf(_at - blink - BLINK * 0.5) < BLINK_SHUT: look = Look.SHUT
		else: lid = HALF_LID
	_face.request(look, true)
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
