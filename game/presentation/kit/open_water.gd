extends MeshInstance3D
## World kit: water with no basin of its own, under and past a level's floors (a dressing's "sea" prop). It is the levels'
## own water (kit/water_surface.gdshader) as one sheet, deep, with no seabed: paler where it meets the "shores" it is given
## and ringed at its "rings". Its clock stands still with Reduce motion, as the kit's water does.
const WaterLook = preload("res://presentation/kit/water_look.gd")
const Looks = preload("res://content/water/looks.gd")
## The colour a body of water has when nothing gives it one (water_look.gd), with nothing under it showing through, and how
## deep it reads.
const TINT := Color(0.25, 0.42, 0.47, 1.0)
const DEEP := 1.4
## How strong its rings are: faint, or they read as a signal from far off.
const RING := 0.45
## The edge map's cell (m), and how far it reaches past the shores.
const CELL := 0.08
const MARGIN := 0.6

var _clock := 0.0

## `size` metres; `shores` [[x0, z0, x1, z1], ...] and `rings` [[x, z], ...] in cm of the terrain's plan, `middle` where the
## sheet lies on it (m).
func build(size: Vector2, middle: Vector2, shores: Array, rings: Array) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	mesh = plane
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = WaterLook.SHADER
	look.render_priority = -2
	var tint := TINT.lerp(Looks.PASTEL_TINT, Looks.PASTEL)
	tint.a = TINT.a
	look.set_shader_parameter("base_color", tint)
	look.set_shader_parameter("ripples", WaterLook.ripple_texture())
	look.set_shader_parameter("floor_on", 0.0)
	look.set_shader_parameter("depth_m", DEEP)
	look.set_shader_parameter("offset_xz", middle)
	_lay_shores(look, shores)
	var spots := PackedVector4Array()
	for index in mini(rings.size(), 8): spots.append(Vector4(rings[index][0] / 100.0, rings[index][1] / 100.0, index * 0.37, RING))
	look.set_shader_parameter("ring_count", spots.size())
	spots.resize(8)
	look.set_shader_parameter("rings", spots)
	material_override = look

func _lay_shores(look: ShaderMaterial, shores: Array) -> void:
	if shores.is_empty():
		look.set_shader_parameter("edges", WaterLook.open_texture())
		return
	var rects: Array = shores.map(func(row: Array) -> Rect2: return Rect2(row[0] / 100.0, row[1] / 100.0, (row[2] - row[0]) / 100.0, (row[3] - row[1]) / 100.0))
	var whole: Rect2 = rects.reduce(func(sum: Rect2, each: Rect2) -> Rect2: return sum.merge(each)).grow(MARGIN)
	var cells := Vector2i((whole.size / CELL).ceil())
	var image := Image.create(cells.x, cells.y, false, Image.FORMAT_L8)
	image.fill(Color.BLACK)
	for rect: Rect2 in rects:
		image.fill_rect(Rect2i(Vector2i(((rect.position - whole.position) / CELL).round()), Vector2i((rect.size / CELL).round())), Color.WHITE)
	image.generate_mipmaps()
	look.set_shader_parameter("edges", ImageTexture.create_from_image(image))
	look.set_shader_parameter("edge_rect", Vector4(whole.position.x, whole.position.y, cells.x * CELL, cells.y * CELL))

func _process(delta: float) -> void:
	if WaterLook.stands_still(self): return
	_clock += delta
	(material_override as ShaderMaterial).set_shader_parameter("clock", _clock)
