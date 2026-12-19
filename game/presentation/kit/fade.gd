extends RefCounted
## World kit: the one way to fade a 3D part in and out (fog banks, a falling
## spirit, a closing crossing, a raft, an item lost in the fog, an ending's
## items, a keepsake's mist). GeometryInstance3D.transparency draws nothing in
## the Compatibility renderer, so nothing here (or anywhere in game/;
## test_shared_paths guards it) touches it: a fade goes through the part's own
## look.
##
## A Fade holds the parts under its roots. set_alpha(strength) (1 whole, 0
## gone) gives every part a copy of its look for this fade, never the shared
## cached one, and fades the copy's alpha on top of the alpha the look already
## had. At full strength the part's own looks go back on, so a part at rest
## draws exactly as before; restore() puts everything back for good.
##   - A look of the BaseMaterial3D kind is copied (copy_look).
##   - A part with a veil uniform (meta VEIL_META: a falling wear effect, a
##     worn trail) is faded through that parameter of its own material.
##   - A spirit's face draws with its see-through shader variant
##     (spirit_face_ghost.gdshader) while it fades, the way the race ghost does;
##     a body cosmetic's own torso shader shows as the plain body meanwhile.
##   - A spirit's ground shadow and ring go once it is half gone.
##   - Any other shader look has no alpha to fade and is left whole.
## Presentation only.
const Kit = preload("res://presentation/kit/pip_wear_kit.gd")
const FallEffect = preload("res://presentation/kit/fall_effect.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const GHOST_FACE = preload("res://presentation/spirit_face_ghost.gdshader")

## The strength under which a spirit's ground shadow and ring are hidden.
const SHADOW_GONE := 0.5

## A part and what it drew with before: slot (-1 the override, else a surface),
## the look it had (null: none of its own), the fade copy (null: left whole)
## and the alpha the look began with.
class Slot:
	var index := -1
	var was: Material
	var copy: Material
	var base := 1.0

class Part:
	var node: GeometryInstance3D
	var slots: Array[Slot] = []
	## The material parameter that fades this part, if it has one.
	var veil: StringName = &""
	## The spirit's face this part's look is, with the shader it drew with.
	var face: Variant
	var shader: Shader
	var ghosted := false
	## A spirit's ground shadow or ring: gone, not faded.
	var shadow := false
	var shown := true

var _parts: Array[Part] = []
var _roots: Array = []
var _built := false
## The strength set last (1 whole).
var strength := 1.0

## A fade of `roots` (a Node, or an Array of them): each one and every
## GeometryInstance3D under it.
func _init(roots: Variant) -> void:
	_roots = roots if roots is Array else [roots]

## A copy of `source` to fade, never the shared look itself: a BaseMaterial3D
## drawn through its alpha (a solid look turns to plain alpha blending), null
## for a look that has no alpha to fade (a shader). `source` is left alone.
static func copy_look(source: Material) -> BaseMaterial3D:
	if not source is BaseMaterial3D: return null
	var look: BaseMaterial3D = source.duplicate()
	if look.has_meta(Primitives.SHARED_META): look.remove_meta(Primitives.SHARED_META)
	if look.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED or look.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or look.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return look

## Fades every part to `alpha` (1 whole, 0 gone) of what it drew at. A part
## faded all the way keeps drawing (the caller hides it when it wants it gone).
func set_alpha(alpha: float) -> void:
	alpha = clampf(alpha, 0.0, 1.0)
	if _built and is_equal_approx(alpha, strength): return
	if not _built:
		if alpha >= 1.0: return
		_build()
	strength = alpha
	for part: Part in _parts:
		if is_instance_valid(part.node): _apply(part)

## Whether every part this fade holds is still alive (a stage rebuilt its
## world otherwise).
func intact() -> bool:
	return not _built or _parts.all(func(part: Part) -> bool: return is_instance_valid(part.node))

## Puts every part's own look back and lets the copies go.
func restore() -> void:
	if not _built: return
	strength = 1.0
	for part: Part in _parts:
		if is_instance_valid(part.node): _apply(part)
	_parts.clear()
	_built = false

func _build() -> void:
	_built = true
	for root: Variant in _roots:
		if not is_instance_valid(root): continue
		var face: Variant = (root as Node).get("face_art")
		var shadows: Array = [(root as Node).get("ground_shadow"), (root as Node).get("ground_ring")]
		var found: Array = (root as Node).find_children("*", "GeometryInstance3D", true, false)
		if root is GeometryInstance3D: found.append(root)
		for node: GeometryInstance3D in found: _add(node, face, shadows)

func _add(node: GeometryInstance3D, face: Variant, shadows: Array) -> void:
	var part := Part.new()
	part.node = node
	part.shown = node.visible
	if node in shadows:
		part.shadow = true
		_parts.append(part)
		return
	if node.has_meta(FallEffect.VEIL_META):
		part.veil = node.get_meta(FallEffect.VEIL_META)
		_parts.append(part)
		return
	var sources: Array = []
	if node.material_override != null:
		sources.append([-1, node.material_override])
	elif node is MeshInstance3D:
		for index in range((node as MeshInstance3D).get_surface_override_material_count()):
			var look: Material = (node as MeshInstance3D).get_active_material(index)
			if look != null: sources.append([index, look])
	for source: Array in sources:
		var slot := Slot.new()
		slot.index = int(source[0])
		var look: Material = source[1]
		slot.was = node.material_override if slot.index < 0 else (node as MeshInstance3D).get_surface_override_material(slot.index)
		if face != null and look == face.material:
			part.face = face
			part.shader = (look as ShaderMaterial).shader
			continue
		if look is BaseMaterial3D:
			slot.copy = copy_look(look)
			slot.base = (look as BaseMaterial3D).albedo_color.a
		elif look is ShaderMaterial and face != null:
			# A body cosmetic's torso shader: the plain body while it fades.
			slot.copy = copy_look(Primitives.shared_material(face.body, 0.9))
		else: continue
		part.slots.append(slot)
	if part.face != null or not part.slots.is_empty(): _parts.append(part)

func _apply(part: Part) -> void:
	var node := part.node
	var whole := strength >= 1.0
	if part.shadow:
		node.visible = part.shown and (whole or strength >= SHADOW_GONE)
		return
	if part.veil != &"":
		Kit.set_own(node, part.veil, 1.0 if whole else strength)
		return
	if part.face != null:
		if whole and part.ghosted:
			part.face.set_shader(part.shader)
			part.ghosted = false
		elif not whole:
			if not part.ghosted:
				part.face.set_shader(GHOST_FACE, {"veil": strength})
				part.ghosted = true
			else: (part.face.material as ShaderMaterial).set_shader_parameter("veil", strength)
	for slot: Slot in part.slots:
		var look: Material = slot.was
		if not whole:
			look = slot.copy
			(look as BaseMaterial3D).albedo_color.a = slot.base * strength
		if slot.index < 0: node.material_override = look
		else: (node as MeshInstance3D).set_surface_override_material(slot.index, look)
