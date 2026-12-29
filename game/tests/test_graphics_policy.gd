extends SceneTree

const Policy = preload("res://services/graphics_policy.gd")
const Storage = preload("res://services/local_save.gd")
const Island = preload("res://presentation/island_world.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Look = preload("res://presentation/kit/look.gd")
const Backdrop = preload("res://presentation/kit/space_backdrop.gd")
const WISHING_WELL := "the-wishing-well@2"
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	_policy()
	_knobs()
	_layouts()
	_settings()
	_frame_rate_migration()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var original_ticks := Engine.physics_ticks_per_second
	var original_fps := Engine.max_fps
	for name: String in ["island"] + Registry.keys():
		var script: Script = Island if name == "island" else Registry.world_script(name)
		var world: Node3D = script.new()
		viewport.add_child(world)
		world.set_process(false)
		var env: Environment = world.environment
		_check(env.background_mode == Environment.BG_SKY and env.sky.sky_material.shader == Backdrop.SHADER, name + ": the space backdrop is the world's sky, behind everything")
		var definition: Dictionary = {} if name == "island" else Registry.definition(name)
		var before := Canonical.digest(definition)
		if not definition.is_empty(): world.load_level(definition)
		# A chapter's look (content/dressing) is authored lighting too.
		var energy: float = world.sun.light_energy
		var lanterns: Array = world.find_children("*", "OmniLight3D", true, false).filter(func(light: OmniLight3D) -> bool: return light.has_meta("lantern"))
		_check(lanterns.is_empty() != name.begins_with(WISHING_WELL.get_slice("@", 0) + "@"), name + ": only the Wishing Well (every version) has lantern light pools")
		var color: Color = world.sun.light_color
		for quality: String in ["low", "high", "balanced", "low", "balanced"]:
			Policy.apply(world, {"graphics_quality": quality})
			_check(is_equal_approx(viewport.scaling_3d_scale, 1.0), name + ": every quality draws a 720-line view at full scale")
			_check(viewport.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and viewport.size == Vector2i(1280, 720), "UI viewport size stays unchanged")
			_check(viewport.msaa_3d == (Viewport.MSAA_DISABLED if quality == "low" else Viewport.MSAA_2X), name + ": every quality but Low smooths edges 2x")
			_check(not world.sun.shadow_enabled, name + ": no quality runs the sun's shadow pass")
			_check(Backdrop.detailed(env) == (quality != "low"), name + ": only Low thins the space backdrop, and toggles bring it back")
			var flies: Array = world.get("_fireflies") if world.get("_fireflies") != null else []
			_check(flies.all(func(fly: GeometryInstance3D) -> bool: return fly.visible == (quality != "low")), name + ": fireflies show on every quality but Low")
			_check(world.sun.light_energy == energy and world.sun.light_color == color, name + ": quality does not darken authored lighting")
			_check(_fill_matches(world, quality), name + ": only Low trades the bounce light for a little more ambient")
			_check(lanterns.all(func(light: OmniLight3D) -> bool: return light.visible == (quality != "low")), name + ": lantern light pools show on every quality but Low")
		_check(Canonical.digest(definition) == before, name + ": graphics leave chapter data unchanged")
		_backdrop_motion(world, name)
		if not definition.is_empty():
			world.show_stage(definition.stages[-1])
			Policy.apply(world, {"graphics_quality": "high"})
			_check(Backdrop.detailed(env), name + ": another stage keeps the backdrop's quality")
		viewport.remove_child(world)
		world.free()
	_quality_before_load(viewport)
	_check(Engine.physics_ticks_per_second == original_ticks and Engine.max_fps == original_fps, "Graphics never change simulation or frame-rate limits")
	viewport.queue_free()
	await process_frame
	print("GRAPHICS POLICY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The bounce light shows, and the ambient carries none of its fill, on every
## quality but Low.
func _fill_matches(world: Node3D, quality: String) -> bool:
	var look := Look.preset(world.get("_look"))
	var fill: DirectionalLight3D = world.find_children("*", "DirectionalLight3D", false, false).filter(func(light: DirectionalLight3D) -> bool: return light != world.sun)[0]
	var env: Environment = (world.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
	var extra: float = look.bounce_energy * Look.FILL_TO_AMBIENT if quality == "low" else 0.0
	return fill.visible == (quality != "low") and is_equal_approx(env.ambient_light_energy, look.ambient_energy * Look.AMBIENT_GAIN + extra)

## The game's order: the quality is applied before the chapter loads, and the
## chapter's own look keeps Low's lighting and lantern cuts.
func _quality_before_load(viewport: SubViewport) -> void:
	for key: String in [WISHING_WELL, "turn-of-the-tide@3"]:
		var world: Node3D = Registry.world_script(key).new()
		viewport.add_child(world)
		world.set_process(false)
		Policy.apply(world, {"graphics_quality": "low"})
		world.load_level(Registry.definition(key))
		_check(_fill_matches(world, "low"), key + ": a chapter loaded on Low keeps its look without the bounce light")
		var lanterns: Array = world.find_children("*", "OmniLight3D", true, false).filter(func(light: OmniLight3D) -> bool: return light.has_meta("lantern"))
		_check(lanterns.is_empty() != (key == WISHING_WELL) and lanterns.all(func(light: OmniLight3D) -> bool: return not light.visible), key + ": lanterns built on Low cast no light")
		Policy.apply(world, {"graphics_quality": "balanced"})
		_check(_fill_matches(world, "balanced") and lanterns.all(func(light: OmniLight3D) -> bool: return light.visible), key + ": Balanced brings back the bounce light and the lantern pools")
		viewport.remove_child(world)
		world.free()

## The backdrop runs on the world's time: Reduce motion holds it and hides the
## shooting star, and a world with no camera or view is safe.
func _backdrop_motion(world: Node3D, name: String) -> void:
	var material: ShaderMaterial = world.environment.sky.sky_material
	world.reduced_motion = true
	world.advance_backdrop(0.5)
	var held: Variant = material.get_shader_parameter(Backdrop.CLOCK)
	world.advance_backdrop(0.5)
	_check(material.get_shader_parameter(Backdrop.CLOCK) == held and material.get_shader_parameter(Backdrop.SHOOTING) == 0.0, name + ": Reduce motion holds the backdrop and hides the shooting star")
	world.reduced_motion = false
	world.advance_backdrop(0.25)
	_check(is_equal_approx(float(material.get_shader_parameter(Backdrop.CLOCK)), float(held) + 0.25) and material.get_shader_parameter(Backdrop.SHOOTING) == 1.0, name + ": the backdrop moves by the world's time")
	var key: String = world.backdrop_layout_key()
	_check(key.get_slice("@", 0) == (Backdrop.HOME if name == "island" else name.get_slice("@", 0)), name + ": the backdrop is laid out for this place, not " + key)
	_check(is_equal_approx(float(material.get_shader_parameter(Backdrop.LAYOUT)), Backdrop.layout_seed(key)), name + ": the place's layout reaches the sky")
	# The far layers sit in the world: a pan shifts them, zoom alone does not.
	var camera: Camera3D = world.camera
	var shift: Vector2 = material.get_shader_parameter(Backdrop.PARALLAX)
	camera.size *= 2.0
	world.advance_backdrop(0.0)
	_check(material.get_shader_parameter(Backdrop.PARALLAX) == shift, name + ": zoom alone moves no layer of the backdrop")
	camera.size *= 0.5
	camera.global_position += camera.global_basis.x * 2.0
	world.advance_backdrop(0.0)
	var panned: Vector2 = material.get_shader_parameter(Backdrop.PARALLAX) - shift
	_check(is_equal_approx(panned.x, 2.0 / Backdrop.PAN_SPAN) and is_zero_approx(panned.y), name + ": a pan shifts the backdrop with the camera")
	camera.global_position -= camera.global_basis.x * 2.0
	world.advance_backdrop(0.0)
	Backdrop.advance(world.environment, 1.0, null, null, false)

func _policy() -> void:
	# The 3D picture is at most 1080 lines tall on Low and Balanced alike, so Low
	# never draws smaller and stretches; High and smaller screens keep their own scale.
	for row: Array in [["low", 0, 1.0], ["low", 720, 1.0], ["low", 1080, 1.0], ["low", 1440, 0.75], ["balanced", 0, 1.0], ["balanced", 1080, 1.0], ["balanced", 1440, 0.75], ["high", 1440, 1.0], ["high", 2160, 1.0]]:
		_check(is_equal_approx(Policy.render_scale(row[0], row[1]), row[2]), "%s on a %d-line screen draws 3D at %.3f" % row)
	var window_sized := SubViewport.new()
	window_sized.size = Vector2i(3120, 1440)
	Policy.apply_viewport(window_sized, "balanced")
	_check(is_equal_approx(window_sized.scaling_3d_scale, 0.75), "A 1440-line view draws Balanced 3D at 1080 lines")
	for short_side: int in [480, 720, 1080, 1440, 2160]:
		_check(Policy.render_scale("low", short_side) == Policy.render_scale("balanced", short_side), "Low draws 3D at Balanced's scale on a %d-line screen" % short_side)
	# Low only leaves effects out; Balanced and High keep every one.
	for quality: String in Policy.QUALITIES:
		var keeps := quality != "low"
		_check(Policy.motion_trails(quality) == keeps and Policy.fireflies(quality) == keeps and Policy.detail_dressing(quality) == keeps and Policy.fill_light(quality) == keeps and Policy.lamp_pools(quality) == keeps and Policy.fog_detail(quality) == keeps, quality + ": effect cuts belong to Low alone")
		_check(Policy.backdrop_detail(quality) == keeps, quality + ": backdrop detail")
	window_sized.free()

## The Look cards sit on the three saved qualities, and Custom's knobs each
## move only their own effects.
func _knobs() -> void:
	var want := {"battery": ["low", "30"], "balanced": ["balanced", "60"], "pretty": ["high", "60"]}
	_check(Policy.PRESETS.size() == 3, "Three Look cards sit on saved qualities")
	for id: String in want:
		var preset := Policy.preset(id)
		_check(preset.quality == want[id][0] and preset.fps == want[id][1] and Policy.preset_of(preset.quality) == id, "%s is %s at %s fps" % [id, want[id][0], want[id][1]])
	_check(Policy.preset_of("custom") == "custom" and Policy.preset_of("junk") == "balanced", "Custom reads as its own card, junk as Balanced")
	_check(Policy.normalize("custom") == "custom" and Policy.normalize("Custom") == "balanced", "Custom is a saved quality")
	_check(Policy.preset("unlimited").is_empty(), "No frame rate is a Look card")
	# A card's knobs give what its quality always did.
	for quality: String in Policy.QUALITIES:
		var knobs: Dictionary = Policy.KNOBS[quality]
		_check(Policy.knobs(quality) == knobs, quality + ": knobs")
		_check(Policy.antialiasing(quality) == (Viewport.MSAA_DISABLED if quality == "low" else Viewport.MSAA_2X) and (quality != "low") == knobs.edges, quality + ": Battery alone leaves edges unsmoothed")
		_check(Policy.render_scale(quality, 1440) == (1.0 if quality == "high" else 0.75), quality + ": only Pretty draws at the screen's size")
		_check(Policy.contact_shadow_strength(quality) == (0.42 if quality == "low" else 0.55) and Policy.water_rings(quality) == (4 if quality == "low" else 8), quality + ": shadow strength and rings")
		_check(Policy.short_trails(quality) == (quality == "low"), quality + ": short trails belong to Battery")
	# Every knob turns on its own effects and nothing else.
	var effects := {
		"full_size": func(q: String) -> Variant: return Policy.render_scale(q, 2160),
		"edges": func(q: String) -> Variant: return Policy.antialiasing(q),
		"shadows": func(q: String) -> Variant: return [Policy.cast_shadows(q), Policy.ground_detail(q), Policy.contact_shadow_strength(q)],
		"bounce": func(q: String) -> Variant: return Policy.fill_light(q),
		"lamps": func(q: String) -> Variant: return Policy.lamp_pools(q),
		"water": func(q: String) -> Variant: return Policy.water_detail(q),
		"rings": func(q: String) -> Variant: return Policy.water_rings(q),
		"fog": func(q: String) -> Variant: return Policy.fog_detail(q),
		"trails": func(q: String) -> Variant: return Policy.motion_trails(q),
		"footprints": func(q: String) -> Variant: return Policy.short_trails(q),
		"fireflies": func(q: String) -> Variant: return Policy.fireflies(q),
		"animals": func(q: String) -> Variant: return Policy.animals(q),
		"tufts": func(q: String) -> Variant: return Policy.detail_dressing(q),
		"far_sky": func(q: String) -> Variant: return Policy.backdrop_detail(q),
	}
	_check(Policy.KNOB_IDS.size() == 14 and effects.size() == 14, "Custom has fourteen knobs")
	for flipped: String in Policy.KNOB_IDS:
		for base: String in ["low", "high"]:
			var knobs: Dictionary = Policy.KNOBS[base].duplicate()
			knobs[flipped] = not knobs[flipped]
			Policy.sync({"graphics_quality": "custom", "graphics_custom": knobs})
			for id: String in Policy.KNOB_IDS:
				var same: bool = effects[id].call("custom") == effects[id].call(base)
				_check(same == (id != flipped), "%s from %s: turning %s moves only its own effects (%s)" % [id, base, flipped, str(same)])
	_check(Policy.signature("custom") != "balanced" and Policy.signature("low") == "low", "A name for caches")
	var one := Policy.signature("custom")
	Policy.sync({"graphics_quality": "custom", "graphics_custom": Policy.KNOBS.low})
	_check(Policy.signature("custom") != one, "Custom's name changes with its knobs")
	Policy.sync({"graphics_quality": "custom", "graphics_custom": {"full_size": true, "edges": true}})
	_check(Policy.antialiasing("custom") == Viewport.MSAA_2X, "A saved Custom look with smoothing on draws it at 2x")
	# Saved knobs are read safely: a wrong type is Balanced's value.
	for junk: Variant in [null, 3, "x", [], {"edges": 1, "shadows": "no", "water": null, "unknown": true}]:
		_check(Policy.custom_knobs({"graphics_custom": junk}) == Policy.KNOBS.balanced, "Saved knobs %s read as Balanced's" % str(junk))
	_check(Policy.custom_knobs({"graphics_custom": {"edges": true, "trails": false}}) == {"full_size": false, "edges": true, "shadows": true, "bounce": true, "lamps": true, "water": true, "rings": true, "fog": true, "trails": false, "footprints": false, "fireflies": true, "animals": true, "tufts": true, "far_sky": true}, "Knobs that are saved apply, the rest are Balanced's")
	# A Custom saved before the split keeps drawing as it did: each new knob starts on its old one.
	var old := Policy.custom_knobs({"graphics_custom": {"shadows": false, "water": false, "trails": false, "lights": false, "edges": true}})
	_check(not old.bounce and not old.lamps and not old.rings and not old.fog and not old.footprints and not old.fireflies and not old.animals and not old.tufts and not old.far_sky and old.edges, "A Custom saved with the older six knobs reads the same")
	_check(Policy.sync({"graphics_quality": "high"}) == "high" and Policy.sync({}) == "balanced" and Policy.knobs("custom") == Policy.KNOBS.balanced, "sync gives the quality and resets Custom to Balanced's knobs")
	# Chapter envelopes stay default-only: Custom's keys are device settings of the main save.
	_check(not Storage.default_settings_envelope_valid({"graphics_custom": {}}) and not Storage.defaults().settings.has("graphics_custom"), "Custom's knobs are no default")
	Policy.sync({})

## Every chapter and Home has its own far islands, the same on every visit and
## through a gameplay update (@N+1).
func _layouts() -> void:
	var seen := {Backdrop.layout_seed(Backdrop.HOME): Backdrop.HOME}
	for key: String in Registry.keys():
		var id := key.get_slice("@", 0)
		var layout := Backdrop.layout_seed(key)
		_check(layout >= 0.0 and layout < 1.0 and layout == Backdrop.layout_seed(id), key + ": one layout for every version of a chapter")
		if seen.has(layout) and seen[layout] != id: _check(false, "%s shares its backdrop layout with %s" % [id, seen[layout]])
		seen[layout] = id
	var env := Backdrop.environment()
	Backdrop.set_layout(env, "turn-of-the-tide@3")
	var once: Variant = env.sky.sky_material.get_shader_parameter(Backdrop.LAYOUT)
	Backdrop.set_layout(Backdrop.environment(), "high-and-low@2")
	Backdrop.set_layout(env, "turn-of-the-tide@3")
	_check(env.sky.sky_material.get_shader_parameter(Backdrop.LAYOUT) == once, "a place's layout is the same each time it is built")
	_check(Backdrop.environment().sky.sky_material.get_shader_parameter(Backdrop.LAYOUT) == Backdrop.layout_seed(Backdrop.HOME), "a new world starts with Home's layout")

func _settings() -> void:
	_check(Storage.defaults().settings.graphics_quality == "balanced", "Existing visual quality remains the default")
	for invalid: Variant in [null, true, 1, [], {}, "ultra", "LOW"]:
		_check(Policy.normalize(invalid) == "balanced", "Invalid quality safely uses Balanced")
	var path := "user://graphics-policy-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	var old := Storage.defaults()
	old.settings.erase("graphics_quality")
	old.completed = {"first-light": true}
	old.settings.photo_prompts = false
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var saved := Storage.new(path)
	saved.load_data()
	_check(saved.data.settings.graphics_quality == "balanced" and saved.data.completed == old.completed and not saved.data.settings.photo_prompts, "Old save keeps progress and preferences while adding Balanced")
	for quality: String in Policy.QUALITIES:
		var settings: Dictionary = saved.data.settings.duplicate(true)
		settings.graphics_quality = quality
		_check(saved.update_values({"settings": settings}), "Graphics selection saves")
		var loaded := Storage.new(path)
		loaded.load_data()
		_check(loaded.data.settings.graphics_quality == quality and loaded.data.completed == old.completed, "Graphics selection survives reload without changing progress")
	var invalid_settings: Dictionary = saved.data.settings.duplicate(true)
	invalid_settings.graphics_quality = 99
	_check(saved.update_values({"settings": invalid_settings}) and saved.data.settings.graphics_quality == "balanced", "Write normalization cannot retain an invalid quality")
	_check(Storage.default_settings_envelope_valid({"graphics_quality": "balanced"}) and not Storage.default_settings_envelope_valid({"graphics_quality": "low"}), "Inert chapter envelopes still accept only default preferences")
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

## The frame rate replaced the Unlimited switch. An older save's switch carries
## over, wrong types fall back to 60, every write keeps the switch for older
## builds, and a switch an older build changed later wins on the next load.
func _frame_rate_migration() -> void:
	_check(Storage.defaults().settings.frame_rate == "60" and Storage.defaults().settings.unlimited_frame_rate == false, "A new save plays at 60")
	_check(Policy.play_fps("30") == 30 and Policy.play_fps("60") == 60 and Policy.play_fps("unlimited") == 0, "Each choice has its play rate")
	for invalid: Variant in [null, 30, 60.0, true, [], {}, "", "120", "Unlimited"]:
		_check(Policy.frame_rate({"frame_rate": invalid}) == "60", "A saved frame rate of %s reads as 60" % str(invalid))
	var path := "user://graphics-frame-rate-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	# [saved frame_rate (absent when null), saved unlimited_frame_rate (absent when null), loaded frame_rate]
	var cases: Array = [
		[null, null, "60"],
		[null, false, "60"],
		[null, true, "unlimited"],
		[null, "x", "60"],
		[null, 1, "60"],
		["30", false, "30"],
		["30", null, "30"],
		["30", true, "unlimited"],
		["unlimited", true, "unlimited"],
		["unlimited", false, "60"],
		["unlimited", "yes", "unlimited"],
		["60", true, "unlimited"],
		[30, null, "60"],
		[30, true, "unlimited"],
		["fast", false, "60"],
		[{}, [], "60"],
	]
	for row: Array in cases:
		var save := Storage.defaults()
		save.completed = {"first-light": true}
		save.settings.erase("frame_rate")
		save.settings.erase("unlimited_frame_rate")
		if row[0] != null: save.settings.frame_rate = row[0]
		if row[1] != null: save.settings.unlimited_frame_rate = row[1]
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(save))
		file.close()
		var loaded := Storage.new(path)
		loaded.load_data()
		var label := "frame_rate %s, unlimited %s" % [str(row[0]), str(row[1])]
		_check(loaded.data.settings.frame_rate == row[2] and loaded.data.settings.unlimited_frame_rate == (row[2] == "unlimited"), "%s loads as %s" % [label, row[2]])
		_check(loaded.data.completed == save.completed, "%s keeps progress" % label)
	var saved := Storage.new(path)
	saved.load_data()
	for rate: String in Policy.FRAME_RATES:
		var settings: Dictionary = saved.data.settings.duplicate(true)
		settings.frame_rate = rate
		# A stale switch in memory never overrides the new choice on write.
		settings.unlimited_frame_rate = rate != "unlimited"
		_check(saved.update_values({"settings": settings}), "Frame rate %s saves" % rate)
		var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(disk is Dictionary and disk.settings.frame_rate == rate and disk.settings.unlimited_frame_rate == (rate == "unlimited"), "Frame rate %s is written with the older builds' switch to match" % rate)
		var reloaded := Storage.new(path)
		reloaded.load_data()
		_check(reloaded.data.settings.frame_rate == rate, "Frame rate %s survives a reload" % rate)
	var invalid: Dictionary = saved.data.settings.duplicate(true)
	invalid.frame_rate = 120
	_check(saved.update_values({"settings": invalid}) and saved.data.settings.frame_rate == "60" and not saved.data.settings.unlimited_frame_rate, "Write normalization cannot keep an invalid frame rate")
	_check(Storage.default_settings_envelope_valid({"frame_rate": "60"}) and not Storage.default_settings_envelope_valid({"frame_rate": "30"}), "Chapter envelopes may hold only the default frame rate")
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
