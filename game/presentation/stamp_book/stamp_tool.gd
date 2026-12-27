extends SubViewport
## The stamp that strikes the page: the post office's own rubber stamp (models/marsh_stamp.glb) with an inked face,
## drawn once into a texture, leaning a little towards the viewer.
const Models = preload("res://presentation/kit/models.gd")
const PipStage = preload("res://presentation/kit/pip_stage.gd")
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
	var stamp := Node3D.new()
	Models.still(MODEL, PART, {"wood": Color("b98f5a"), "handle": Color("8a684a"), "rubber": StampArt.INK}, stamp)
	# The studio's own light (kit/pip_stage.gd), seen without perspective.
	var camera := PipStage.build(self, stamp, {})
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SPAN
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -PITCH), Vector3(0.0, LOOK, 0.0) + Vector3(0.0, sin(PITCH), cos(PITCH)))
