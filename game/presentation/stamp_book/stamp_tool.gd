extends SubViewport
## The stamp that strikes the page: the post office's own rubber stamp (models/marsh_stamp.glb) with an inked face,
## drawn once into a texture, leaning a little towards the viewer.
const Models = preload("res://presentation/kit/models.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")

const MODEL := "res://assets/models/marsh_stamp.glb"
const PART := "marsh_stamp"
const PIXELS := 320
## Metres of the model across the texture, the camera's dip and the height it looks at.
const SPAN := 0.32
const PITCH := deg_to_rad(36.0)
const LOOK := 0.1
## Where the middle of the rubber face is in the texture, 0 to 1 each way.
static func foot() -> Vector2:
	return Vector2(0.5, 0.5 + LOOK * cos(PITCH) / SPAN)

func _init() -> void:
	name = "StampTool"
	size = Vector2i(PIXELS, PIXELS)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_ONCE

func _ready() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SPAN
	var back := Vector3(0.0, sin(PITCH), cos(PITCH))
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -PITCH), Vector3(0.0, LOOK, 0.0) + back)
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	sun.light_energy = 0.9
	add_child(sun)
	var around := Environment.new()
	around.background_mode = Environment.BG_CLEAR_COLOR
	around.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	around.ambient_light_color = Color("fff4e6")
	around.ambient_light_energy = 0.55
	var sky := WorldEnvironment.new()
	sky.environment = around
	add_child(sky)
	var stamp := Node3D.new()
	add_child(stamp)
	Models.still(MODEL, PART, {"wood": Color("b98f5a"), "handle": Color("8a684a"), "rubber": StampArt.INK}, stamp)
