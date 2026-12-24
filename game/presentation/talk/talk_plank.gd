extends Control
## A wooden plank of any size (talk_plank.gdshader) with its soft shadow and, if asked, two pegs.
const SHADER = preload("res://presentation/talk/talk_plank.gdshader")
const PAD := 24.0
## wood, grain, lit edge
const DARK := [Color("5b3b2b"), Color("3c2419"), Color("8a6248")]
const LIGHT := [Color("d9ab72"), Color("a97646"), Color("f6d6a4")]

var pegs := false
var lift := 7.0:
	set(value):
		lift = value
		_place()
var _face := ColorRect.new()
var _shade := ColorRect.new()

static func paint(colour: Color) -> Array:
	return [colour, colour.darkened(0.2), colour.lightened(0.28)]

func _init(colours: Array = DARK, radius: float = 20.0, seed_value: float = 1.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for rect: ColorRect in [_shade, _face]:
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material_ := ShaderMaterial.new()
		material_.shader = SHADER
		material_.set_shader_parameter("radius", radius)
		material_.set_shader_parameter("seed", seed_value)
		material_.set_shader_parameter("pad", PAD)
		material_.set_shader_parameter("shadow", rect == _shade)
		rect.material = material_
		rect.show_behind_parent = true
		add_child(rect)
	recolour(colours)
	resized.connect(_place)

# A size given before the plank is in the tree sends no resized signal.
func _ready() -> void:
	_place()

func recolour(colours: Array) -> void:
	for i in 3: (_face.material as ShaderMaterial).set_shader_parameter(["wood", "grain", "shine"][i], colours[i])

func _place() -> void:
	for rect: ColorRect in [_shade, _face]:
		rect.position = Vector2(-PAD, -PAD + (lift if rect == _shade else 0.0))
		rect.size = size + Vector2(PAD, PAD) * 2.0
		(rect.material as ShaderMaterial).set_shader_parameter("size_px", size)
	queue_redraw()

func _draw() -> void:
	if not pegs: return
	for x: float in [17.0, size.x - 17.0]:
		var at := Vector2(x, size.y * 0.5)
		draw_circle(at + Vector2(0, 1.5), 5.5, Color(0, 0, 0, 0.28), true, -1.0, true)
		draw_circle(at, 5.0, Color("c99a68"), true, -1.0, true)
		draw_circle(at + Vector2(-1.3, -1.4), 1.8, Color("f3d3a4"), true, -1.0, true)
