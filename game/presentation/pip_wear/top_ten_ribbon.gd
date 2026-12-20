extends RefCounted
## The Top 10 rosette on its own (the leaderboard's Top 10 celebration shows it
## between the pair): a rosette with a gold middle and two tails, centred and
## facing +z. The worn hat is the Blender-kit model (content/cosmetics/model_looks.gd).
const Kit = preload("res://presentation/kit/pip_wear_kit.gd")

const BLUE := Color("4f7fc4")
const BLUE_LIGHT := Color("6b95d3")
const GOLD := Color("e9b949")
## Its worn size against the first art.
const SIZE := 1.35
const FOLDS := 10

static func rosette() -> Mesh:
	return Kit.cached_mesh("top_ten_rosette", func() -> Mesh: return _rosette())

static func _rosette() -> ArrayMesh:
	var parts := Kit.Parts.new()
	parts.push(Transform3D(Basis().scaled(Vector3.ONE * SIZE), Vector3.ZERO))
	for index in range(FOLDS):
		var a := TAU * float(index) / float(FOLDS)
		parts.blob(BLUE if index % 2 == 0 else BLUE_LIGHT, Vector3(cos(a), sin(a), 0) * 0.042, Vector3(0.026, 0.017, 0.012), Vector3(0, 0, a), 6, 2)
	parts.blob(GOLD, Vector3(0, 0, 0.01), Vector3(0.027, 0.027, 0.014), Vector3.ZERO, 8, 4)
	for side: float in [-1.0, 1.0]:
		parts.blob(BLUE, Vector3(0.04 + 0.022 * side, -0.062, -0.004), Vector3(0.015, 0.038, 0.007), Vector3(0, 0, 0.5 + 0.2 * side), 5, 2)
	parts.pop()
	return parts.commit()
