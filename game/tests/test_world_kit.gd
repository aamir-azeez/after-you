extends SceneTree
## World kit components (presentation/kit): material cache, cutaway, badges and
## looks. Scenery shares cached materials; nothing that changes a material may
## reach another mesh through that cache.
const Primitives = preload("res://presentation/kit/primitives.gd")
const Cutaway = preload("res://presentation/kit/cutaway.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Look = preload("res://presentation/kit/look.gd")
const Skies = preload("res://content/dressing/skies.gd")
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const WallFade = preload("res://presentation/kit/wall_fade.gd")
const LightWorld = preload("res://presentation/light_world.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	_check_materials()
	_check_cutaway()
	_check_badges()
	await _check_badge_separation()
	_check_label_bubbles()
	_check_no_instance_uniforms()
	_check_looks()
	_check_view_fit()
	_check_wall_fade()
	print("WORLD KIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A wall in front of a spot fades while a spirit stands in it, eased over
## frames or snapped, and comes back solid and opaque with its own shadow once
## the spot is empty; a shared look is copied first, never changed in place; a
## wall serving two spots shows the fainter.
func _check_wall_fade() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var look := Primitives.shared_material(Color("b8a283"))
	var wall := Primitives.mesh_node(Primitives.box_mesh(Vector3.ONE), look, Vector3.ZERO, holder)
	var side := Primitives.mesh_node(Primitives.box_mesh(Vector3.ONE), look, Vector3.ZERO, holder)
	side.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := WallFade.new()
	fade.add([0, 0, 50, 50], [wall, side])
	fade.add([60, 0, 110, 50], [side])
	_check(wall.material_override != look and not Primitives.is_shared(wall.material_override) and Primitives.changed_shared_looks().is_empty(), "A faded wall takes its own copy of a shared look")
	var inside := PackedVector2Array([Vector2(25, 25)])
	var away := PackedVector2Array([Vector2(500, 500)])
	fade.occupy(inside)
	_check(fade.moving() and fade.faded_spots() == 1 and wall.material_override.albedo_color.a == 1.0, "A spirit in a spot starts its walls fading, eased")
	for frame in range(30): fade.advance(1.0 / 60.0)
	var material: StandardMaterial3D = wall.material_override
	_check(not fade.moving() and is_equal_approx(material.albedo_color.a, WallFade.FADED_ALPHA) and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and wall.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Half a second later the wall in front has faded")
	_check(is_equal_approx(side.material_override.albedo_color.a, WallFade.FADED_ALPHA), "A wall shared with an empty spot shows the fainter one")
	fade.occupy(away, true)
	_check(not fade.moving() and material.albedo_color.a == 1.0 and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and wall.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and side.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Snapped back, the walls are solid and opaque with their own shadows")
	fade.occupy(PackedVector2Array([Vector2(80, 25)]), true)
	_check(material.albedo_color.a == 1.0 and is_equal_approx(side.material_override.albedo_color.a, WallFade.FADED_ALPHA), "Only the walls of the occupied spot fade")
	holder.free()

func _check_materials() -> void:
	var first := Primitives.shared_material(Color("8a6b4e"))
	_check(first == Primitives.shared_material(Color("8a6b4e")), "One cached material per scenery colour")
	_check(first != Primitives.shared_material(Color("8a6b4e"), 0.5), "Roughness is part of the cached look")
	_check(Primitives.is_shared(first) and not Primitives.is_shared(Primitives.fresh_material(Color.RED)), "Only cached materials carry the shared flag")
	_check(Primitives.fresh_material(Color.RED) != Primitives.fresh_material(Color.RED), "Fresh materials are never shared")
	var glow := Primitives.shared_material(Color("ffd894"), 0.9, Color("f2a94e"), 0.7)
	_check(glow.emission_enabled and glow != Primitives.shared_material(Color("ffd894")), "Glowing scenery has its own cached material")
	_check(Primitives.shared_mesh("box", 0.2, 0.3, 0.4) == Primitives.shared_mesh("box", 0.2, 0.3, 0.4), "Static scenery shares meshes")
	var holder := Node3D.new()
	root.add_child(holder)
	var one := Primitives.mesh_node(Primitives.box_mesh(Vector3.ONE), first, Vector3.ZERO, holder)
	var two := Primitives.mesh_node(Primitives.box_mesh(Vector3.ONE), first, Vector3.ZERO, holder)
	var own := Primitives.own_material(one)
	_check(own != first and not Primitives.is_shared(own) and one.material_override == own and two.material_override == first, "Taking a mesh's own material copies a shared one")
	_check(Primitives.own_material(one) == own, "A private material is kept")
	_check(Primitives.changed_shared_looks().is_empty(), "No cached look has changed in place: %s" % [Primitives.changed_shared_looks()])
	var tint := first.albedo_color
	first.albedo_color = Color.RED
	_check(Primitives.changed_shared_looks().size() == 1, "A cached look changed in place is named")
	first.albedo_color = tint
	_check(Primitives.changed_shared_looks().is_empty(), "Put back, it is no longer named")
	var shape := Primitives.cached_shape(Primitives.box_mesh(Vector3(0.123, 0.2, 0.3))) as BoxMesh
	_check(Primitives.cached_shape(Primitives.box_mesh(Vector3(0.123, 0.2, 0.3))) == shape and Primitives.cached_shape(Primitives.box_mesh(Vector3(0.124, 0.2, 0.3))) != shape, "One cached mesh per shape")
	shape.size.x = 0.5
	_check(Primitives.changed_shared_looks().size() == 1, "A shared shape resized in place is named")
	shape.size.x = 0.123
	_check(Primitives.changed_shared_looks().is_empty(), "Put back, it is no longer named either")
	_check_kept_shapes()
	_check(Primitives.shared_material(Color(1, 1, 1, 0.999)) != Primitives.shared_material(Color.WHITE), "A look that is barely see-through is not the opaque look")
	# Every world's shape helpers share one cached material per look; one
	# changed later takes its own copy first.
	var world: Node3D = LightWorld.new()
	holder.add_child(world)
	var a: MeshInstance3D = world.box(Vector3.ONE, Color("8a6b4e"), Vector3.ZERO, holder)
	var b: MeshInstance3D = world.sphere(0.3, Color("8a6b4e"), Vector3.ZERO, holder)
	_check(a.material_override == first and b.material_override == first, "A world's shapes of one colour share its cached look")
	_check(world.material(Color("8a6b4e")) != first, "A world's material() is a new one of the caller's own")
	world._glow(a, Color.WHITE, 1.0)
	_check(a.material_override != first and a.material_override.emission_enabled and not first.emission_enabled and b.material_override == first, "Glowing one mesh glows its own copy, never the look")
	_check(a.material_override == Primitives.shared_material(first.albedo_color, first.roughness, Color.WHITE, 1.0), "A lit look is the kit's glowing look of its colour, shared by every mesh that glows alike")
	world._glow(b, Color.WHITE, 1.0)
	_check(b.material_override == a.material_override, "Two meshes of one look lit alike share one material")
	world._glow(a, Color.WHITE, 0.0)
	_check(not a.material_override.emission_enabled and not Primitives.is_shared(a.material_override) and b.material_override.emission_enabled, "Put out, a mesh takes its own copy; the glowing look stays lit for the rest")
	_check(world.environment.background_mode == Environment.BG_SKY and world.environment.sky.sky_material is ShaderMaterial, "The world's space backdrop is its sky, with a material of the world's own that the look tints")
	_check(Primitives.changed_shared_looks().is_empty(), "Building and glowing changed no cached look: %s" % [Primitives.changed_shared_looks()])
	_check(Primitives.rect_minus_hole([0, 0, 100, 100], []) == [[0, 0, 100, 100]], "No hole keeps the floor whole")
	_check(Primitives.rect_minus_hole([0, 0, 100, 100], [40, 40, 60, 60]).size() == 4, "A hole leaves four floor pieces")
	_check(Primitives.rect_minus_hole([0, 0, 100, 100], [0, 40, 60, 100]).size() == 2, "A hole at an edge leaves only the pieces that exist")
	holder.free()

## A box asked for by size is the shape cached_shape keeps for that box; a
## shape outlives the world that drew it (a chapter opened again finds it
## made), the oldest go once more than KEPT_SHAPES are kept, and one still
## drawn is found and kept again.
func _check_kept_shapes() -> void:
	var size := Vector3(0.317, 0.071, 0.229)
	var box := Primitives.cached_box(size)
	_check(box is BoxMesh and (box as BoxMesh).size == size and Primitives.cached_box(size) == box and Primitives.cached_shape(Primitives.box_mesh(size)) == box, "A box asked for by size is the one cached box of that shape")
	var made := Primitives.cached_shape(Primitives.cylinder_mesh(0.0371, 0.29))
	var made_id := made.get_instance_id()
	made = null
	_check(is_instance_valid(instance_from_id(made_id)) and Primitives.cached_shape(Primitives.cylinder_mesh(0.0371, 0.29)).get_instance_id() == made_id, "A shape no world draws any more is still kept")
	var drawn := Primitives.cached_box(Vector3(0.413, 0.5, 0.5))
	for index in range(Primitives.KEPT_SHAPES): Primitives.cached_box(Vector3(0.001 * float(index + 1), 0.613, 0.5))
	_check(Primitives._kept_shapes.size() <= Primitives.KEPT_SHAPES, "No more than KEPT_SHAPES shapes are kept (%d)" % Primitives._kept_shapes.size())
	_check(not Primitives._kept_shapes.has([&"box", Vector3(0.317, 0.071, 0.229), 0, 0, 0]), "Past the bound the oldest go first")
	_check(Primitives.cached_box(Vector3(0.413, 0.5, 0.5)) == drawn and Primitives._kept_shapes.has([&"box", Vector3(0.413, 0.5, 0.5), 0, 0, 0]), "A shape still drawn is found and kept again")
	_check(Primitives.changed_shared_looks().is_empty(), "Keeping shapes changed none of them: %s" % [Primitives.changed_shared_looks()])

func _check_cutaway() -> void:
	var shared := Primitives.shared_material(Color("6f8b66"))
	var upstairs := Node3D.new()
	upstairs.position.y = 1.5
	upstairs.set_meta("bounds", [0, 0, 400, 300])
	var downstairs := Node3D.new()
	root.add_child(upstairs)
	root.add_child(downstairs)
	var faded := Primitives.mesh_node(Primitives.box_mesh(Vector3.ONE), shared, Vector3.ZERO, upstairs)
	var kept := Primitives.mesh_node(Primitives.box_mesh(Vector3.ONE), shared, Vector3.ZERO, downstairs)
	Cutaway.set_faded(upstairs, true)
	_check(faded.material_override != shared and is_equal_approx(faded.material_override.albedo_color.a, Cutaway.FADED_ALPHA), "Cutaway fades a floor's own copy of a shared material")
	_check(kept.material_override == shared and is_equal_approx(shared.albedo_color.a, 1.0) and shared.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Cutaway never fades the same prop elsewhere")
	Cutaway.set_faded(upstairs, false)
	_check(is_equal_approx(faded.material_override.albedo_color.a, 1.0) and faded.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Cutaway restores the floor")
	_check(Cutaway.below_raised(upstairs, {"x": 100, "height": 0}) and not Cutaway.below_raised(upstairs, {"x": 100, "height": 150}) and not Cutaway.below_raised(upstairs, {"x": 900, "height": 0}), "Below-floor rule matches the physical worlds")
	_check(Cutaway.anyone_below(upstairs, {"players": {"p0": {"x": 900, "height": 0}, "p1": {"x": 50, "height": 0}}}), "Celebration rule fades for either spirit")
	upstairs.free()
	downstairs.free()

func _check_badges() -> void:
	var spirit := Node3D.new()
	root.add_child(spirit)
	var badge := Badges.make(spirit)
	_check(badge.get_parent() == spirit and badge.no_depth_test and badge.billboard == BaseMaterial3D.BILLBOARD_ENABLED and badge.font != null and badge.get_meta("replay_role_badge", false), "One badge style builds a readable label")
	# Fixed size: letters are font_size * pixel_size / 2 of the view height.
	var share := float(badge.font_size) * badge.pixel_size / 2.0 * 720.0
	_check(badge.fixed_size and share > 20.0 and share < 28.0, "Badge letters land near 24 px on a 720 px view in every chapter: %.1f" % share)
	spirit.free()

## Badges that would cover each other on screen rise apart (kit/badge_label.gd):
## "You" and "Memory" over two pips standing close stay readable, and settle
## back once the pips part.
func _check_badge_separation() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.0
	root.add_child(camera)
	camera.position = Vector3(0, 1.5, 10)
	camera.make_current()
	var near_a := Node3D.new()
	var near_b := Node3D.new()
	root.add_child(near_a)
	root.add_child(near_b)
	near_b.position.x = 0.25
	var you := Badges.make(near_a)
	you.text = "You"
	var memory := Badges.make(near_b)
	memory.text = "Memory"
	for _frame in range(90): await process_frame
	var line: float = you.get_script().LINE
	_check(is_zero_approx(you.offset.y) and memory.offset.y > line * 0.95, "Close pips' badges stack: the later badge rises one line (%.1f)" % memory.offset.y)
	near_b.position.x = 5.0
	for _frame in range(180): await process_frame
	_check(absf(memory.offset.y) < 1.0, "The badge settles back once the pips part (%.1f)" % memory.offset.y)
	you.visible = false
	near_b.position.x = 0.25
	for _frame in range(90): await process_frame
	_check(absf(memory.offset.y) < 1.0, "A hidden badge leaves no gap for the other")
	you.visible = true
	await process_frame
	await process_frame
	_check(memory.offset.y > line * 0.95, "Two tags that meet stack within a frame, never drawn on top of each other (%.1f)" % memory.offset.y)
	# The pip behind is higher on screen: its tag is the upper one, clear of the
	# other's line, and it keeps that place while the two pass front to back.
	near_b.position.x = 5.0
	for _frame in range(180): await process_frame
	var tags: Array[Label3D] = [you, memory]
	var drawn := func(badge: Label3D) -> float: return camera.unproject_position(badge.global_position).y - badge.offset.y * badge.pixel_size / 2.0 * root.get_visible_rect().size.y
	var line_px: float = line * you.pixel_size / 2.0 * root.get_visible_rect().size.y
	var step := line_px / camera.unproject_position(near_a.global_position).distance_to(camera.unproject_position(near_a.global_position + Vector3.UP))
	near_a.position.y = step * 0.9
	near_b.position.x = 0.25
	var gaps: Array = []
	for height: float in [0.9, 0.5, 0.0, -0.5, -0.9]:
		near_a.position.y = step * height
		for _frame in range(3): await process_frame
		gaps.append((float(drawn.call(tags[1])) - float(drawn.call(tags[0]))) / line_px)
	_check(gaps.all(func(gap: float) -> bool: return gap > 0.95), "The higher tag stays one line or more above while the pips pass: %s" % str(gaps))
	# Sideways, the rise grows with how near they are, with no jump.
	near_a.position.y = 0.0
	near_b.position.x = 5.0
	for _frame in range(180): await process_frame
	var last := 0.0
	var largest := 0.0
	for index in range(60):
		near_b.position.x = 2.0 - index * 0.03
		await process_frame
		largest = maxf(largest, absf(memory.offset.y - last))
		last = memory.offset.y
	_check(last > line * 0.95 and largest < line * 0.5, "A tag rises a little at a time as the pips near (largest step %.1f, ends %.1f)" % [largest, last])
	camera.free()
	near_a.free()
	near_b.free()

func _check_looks() -> void:
	var world: Node3D = LightWorld.new()
	root.add_child(world)
	world.set_process(false)
	var env: Environment = (world.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
	for name: String in Look.PRESETS:
		var look := Look.preset(name)
		for field: String in ["sky", "ambient", "ambient_energy", "sun", "sun_energy", "bounce", "bounce_energy", "stars"]:
			_check(look.has(field), "Look %s defines %s" % [name, field])
		# Applied twice, as a chapter load does after _ready: the gains never compound.
		Look.apply(world, name)
		Look.apply(world, name)
		# A space sky (content/dressing/skies.gd) is drawn in its own colours, not the look's.
		var vista := str(look.get("vista", ""))
		var drawn: Color = env.sky.sky_material.get_shader_parameter(&"sky_color" if vista.is_empty() else &"middle_color")
		var wanted: Color = look.sky if vista.is_empty() else Color(str(Skies.sky(vista).sky.middle))
		var stars: Color = look.stars if vista.is_empty() else Color(str(Skies.sky(vista).sky.stars))
		_check(drawn == wanted and env.sky.sky_material.get_shader_parameter(&"star_color") == stars, "Look %s colours the space backdrop" % name)
		_check(not world.sun.shadow_enabled and is_equal_approx(world.sun.light_energy, look.sun_energy * Look.SUN_GAIN) and is_equal_approx(env.ambient_light_energy, look.ambient_energy * Look.AMBIENT_GAIN),
			"Look %s lights the sun and ambient with the shared gains and no shadow pass" % name)
		var bounce: DirectionalLight3D = world.find_children("*", "DirectionalLight3D", false, false).filter(func(light: DirectionalLight3D) -> bool: return light != world.sun)[0]
		_check(bounce.visible and is_equal_approx(bounce.light_energy, look.bounce_energy), "Look %s fills the shaded sides with the bounce light" % name)
		# Without the fill (Low), the ambient carries a share of the bounce's energy.
		Look.apply(world, name, false)
		Look.apply(world, name, false)
		_check(not bounce.visible and is_equal_approx(env.ambient_light_energy, look.ambient_energy * Look.AMBIENT_GAIN + look.bounce_energy * Look.FILL_TO_AMBIENT) and is_equal_approx(world.sun.light_energy, look.sun_energy * Look.SUN_GAIN),
			"Look %s without the fill hides the bounce and raises only the ambient, once" % name)
		Look.apply(world, name)
		_check(bounce.visible and is_equal_approx(env.ambient_light_energy, look.ambient_energy * Look.AMBIENT_GAIN), "Look %s brings the fill back exactly" % name)
	world.free()

## One rule for every world camera (kit/view_fit.gd): grow only when narrower than 16:9.
func _check_view_fit() -> void:
	_check(ViewFit.fit(14.4, 16.0 / 9.0) == 14.4 and ViewFit.fit(14.4, 2340.0 / 1080.0) == 14.4, "16:9 and a phone keep the authored size exactly")
	_check(is_equal_approx(ViewFit.fit(12.0, 4.0 / 3.0), 16.0) and is_equal_approx(ViewFit.fit(12.0, 1.6), 12.0 * 16.0 / 9.0 / 1.6), "4:3 and 16:10 grow until the 16:9 width shows")
	_check(is_equal_approx(ViewFit.fit(10.0, 0.5), 10.0 * 16.0 / 9.0 / 0.5), "A portrait split screen still keeps the width (no aspect floor)")
	for bad: float in [0.0, -1.0, NAN]:
		_check(ViewFit.fit(9.2, bad) == 9.2, "An empty view keeps the authored size (%s)" % bad)
	var loose := Node.new()
	_check(ViewFit.viewport(9.2, loose) == 9.2, "A world outside the tree keeps the authored size")
	loose.free()

## One speech bubble for every lever, switch and place: raw values shown
## upper-cased, the chosen value filled, shared body pieces, own pills.
## Shaders and scripts that may still use per-instance values, and why. Empty:
## GL Compatibility on phones reads instance uniforms from one shared texture by
## a per-draw offset and can read garbage after objects are rebuilt, so every
## per-object value is a plain parameter of the object's own (or the shared) material.
const INSTANCE_UNIFORM_ALLOWED := {}

func _check_no_instance_uniforms() -> void:
	var declared := RegEx.create_from_string("(?m)^\\s*instance\\s+uniform\\b")
	var found: Array[String] = []
	_scan_instance_uniforms("res://", declared, found)
	for path: String in found:
		_check(INSTANCE_UNIFORM_ALLOWED.has(path), "%s uses an instance uniform or set_instance_shader_parameter: make it a plain material parameter (see contact_shadow.gdshader)" % path)
	for path: String in INSTANCE_UNIFORM_ALLOWED:
		_check(path in found, "INSTANCE_UNIFORM_ALLOWED names %s, which no longer uses one: delete it" % path)
	_check(declared.search("instance uniform float a;") != null and declared.search("// not an instance uniform\nuniform float a;") == null, "The instance uniform scan finds a declaration, not a comment")

func _scan_instance_uniforms(directory: String, declared: RegEx, found: Array[String]) -> void:
	var dir := DirAccess.open(directory)
	if dir == null: return
	for sub: String in dir.get_directories():
		if sub != "tests" and not sub.begins_with("."): _scan_instance_uniforms(directory.path_join(sub), declared, found)
	for file: String in dir.get_files():
		var path := directory.path_join(file)
		var shader := file.ends_with(".gdshader") or file.ends_with(".gdshaderinc")
		if not shader and not file.ends_with(".gd"): continue
		var source := FileAccess.get_file_as_string(path)
		if (shader and declared.search(source) != null) or (not shader and "set_instance_shader_parameter(" in source): found.append(path)

func _check_label_bubbles() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var bubble: Node3D = LabelBubble.create(holder, Vector3(1, 0.8, 0), ["low", "half", "high"], "half")
	var other: Node3D = LabelBubble.create(holder, Vector3(4, 0.8, 0), ["porch"])
	_check(bubble.get_parent() == holder and bubble.labels.size() == 3 and bubble.labels[0].text == "LOW" and other.labels[0].text == "PORCH", "A bubble shows its raw values upper-cased")
	_check(bubble.body.mesh == other.body.mesh and bubble.worn_look() == other.worn_look() and bubble.labels[0].font == other.labels[0].font, "Bubbles share their body mesh, body material and font")
	# Tails ride on each body's own material, never instance uniforms (GL
	# Compatibility on phones read garbage there and threw tails all over).
	var body_code := (bubble.body.material_override as ShaderMaterial).shader.code
	_check(not "instance uniform" in body_code and body_code.contains("tail_stretch < 2.0 ? max(tail_stretch, -tail) : 0.0") and body_code.contains("tail_sink > -8.0 && tail_sink < 8.0"), "A bubble's tail reads plain uniforms, held to finite ranges")
	_check(bubble.body.material_override != other.body.material_override and (bubble.body.material_override as ShaderMaterial).shader == bubble.worn_look().shader, "Each bubble body wears its own copy of the shared look")
	var pills: Array = []
	for label: Label3D in bubble.labels: pills.append(label.get_meta("backing"))
	_check(pills[0].mesh != pills[1].mesh and pills[0].material_override != pills[1].material_override and (pills[0].material_override as StandardMaterial3D).albedo_texture == (pills[1].material_override as StandardMaterial3D).albedo_texture, "Each pill keeps its own quad and material over one shared texture")
	var chosen := (pills[1].material_override as StandardMaterial3D).albedo_color
	_check(chosen.a > 0.9 and chosen.get_luminance() < 0.5 and bubble.labels[1].modulate.get_luminance() > 0.8, "The chosen value is a filled dark pill with cream letters")
	_check((pills[0].material_override as StandardMaterial3D).albedo_color.a == 0.0 and bubble.labels[0].modulate.a < 0.6 and bubble.labels[0].modulate.get_luminance() < 0.4, "Other values are dark, dimmed letters on the bubble")
	bubble.set_selected("high")
	_check((pills[2].material_override as StandardMaterial3D).albedo_color.a > 0.9 and (pills[1].material_override as StandardMaterial3D).albedo_color.a == 0.0, "Selecting a raw value moves the fill")
	_check(bubble.body.position.y > bubble.anchor.y and bubble.body.position.distance_to(bubble.anchor) < 1.2, "The bubble floats just above what it names")
	_check(bubble.labels[0].render_priority > (pills[0].material_override as StandardMaterial3D).render_priority and not bubble.labels[0].no_depth_test and not (pills[0].material_override as StandardMaterial3D).no_depth_test, "Letters draw over their own pill, and walls still hide a bubble")
	var before := bubble.position
	var tip: Vector2 = bubble.plane_tail()
	bubble.set_bob(false)
	bubble.set_lift(0.5)
	_check(is_equal_approx(bubble.position.y, before.y + 0.5) and bubble.plane_tail().distance_to(tip) < 0.001 and tip.distance_to(LabelBubble.plane_point(holder.to_global(bubble.anchor))) < 0.001, "A lifted bubble's body rises while its tail stretches, tip still on its anchor")
	bubble.set_lift(100.0)
	_check(bubble.lift < 100.0 and bubble.plane_tail().distance_to(tip) < 0.001, "A lift past the longest tail is cut short and the tip stays put")
	var other_tip: Vector2 = other.plane_tail()
	bubble.set_lift(0.0)
	_check(bubble.worn_look() == other.worn_look() and bubble.body.material_override != other.body.material_override and other.plane_tail().is_equal_approx(other_tip), "A lift stretches only that bubble's tail; the shared material is unchanged")
	_check_sentence_bubble(holder, other)
	holder.free()

## Sentence mode: the text keeps its own case, a long one takes two lines, a
## new sentence refits the body and the tail stays on its anchor.
func _check_sentence_bubble(holder: Node3D, word: Node3D) -> void:
	var short: Node3D = LabelBubble.new()
	short.build_sentence(holder, Vector3(-3, 0.8, 0), "Not quite yet…")
	_check(short.labels[0].text == "Not quite yet…" and short.values == ["Not quite yet…"], "A sentence keeps its own case on one line")
	_check(short.worn_look() == word.worn_look() and (short.labels[0].get_meta("backing").material_override as StandardMaterial3D).albedo_color.a == 0.0, "A sentence is a plain bubble: no pill is filled")
	var tip: Vector2 = short.plane_tail()
	var height: float = short.body.scale.y
	var long := "This crossing won't budge till someone's holding the far step…"
	short.set_sentence(long)
	_check(short.labels[0].text.count("\n") == 1 and short.labels[0].text.replace("\n", " ") == long, "A long sentence breaks onto two lines")
	_check(short.body.scale.y > height + 0.2 and short.plane_tail().distance_to(tip) < 0.001, "The body grows for the second line and the tail stays on its anchor")
	var lines: PackedStringArray = short.labels[0].text.split("\n")
	_check(absi(lines[0].length() - lines[1].length()) < long.length() / 4, "The break leaves two lines of about the same length (%s)" % str(lines))
