extends SceneTree

const Catalog = preload("res://services/chapter_thumbnail_catalog.gd")
const Registry = preload("res://services/chapter_registry.gd")

func _initialize() -> void:
	var expected: Array[String] = [Registry.FIRST_STEPS, "sleeping-lighthouse", Registry.RELAY]
	for key: String in Registry.keys():
		if key not in expected:
			expected.append(key)
	var found := Catalog.keys()
	assert(found == expected, "Thumbnail catalog covers Lighthouse and all registry chapters")
	assert(Catalog.entry("unknown-chapter").is_empty(), "Unknown chapters have no thumbnail entry")
	for key: String in expected:
		var item := Catalog.entry(key)
		assert(not item.is_empty(), "Entry exists: " + key)
		assert(ResourceLoader.exists(item.texture), "Image is bundled: " + key)
		var image: Texture2D = Catalog.texture(key)
		assert(image != null, "Image loads: " + key)
		if image == null:
			continue
		var size := image.get_size()
		assert(size.x >= 640 and size.y >= 360 and is_equal_approx(size.x / size.y, 16.0 / 9.0), "Image is at least 640x360 and 16:9: " + key)
	# A replay's stage bar has a picture of its own for every stage of a released level's newest version.
	var newest := {}
	for key: String in Registry.keys():
		var level := key.get_slice("@", 0)
		if Registry.descriptor(key).get("released", true) and int(key.get_slice("@", 1)) >= int(str(newest.get(level, "@0")).get_slice("@", 1)): newest[level] = key
	for key: String in newest.values():
		for stage: Dictionary in Registry.definition(key).stages:
			var path := Catalog.stage_path(key, str(stage.id))
			assert(path != Catalog.small_path(key) and ResourceLoader.exists(path), "Stage picture exists: %s %s" % [key, stage.id])
			var large := Catalog.large_stage_path(key, str(stage.id))
			assert(large != Catalog.path(key) and ResourceLoader.exists(large), "Large stage picture exists: %s %s" % [key, stage.id])
			# A run of one stage draws its picture across the whole card.
			if stage.id == Registry.definition(key).stages[0].id:
				assert((load(large) as Texture2D).get_width() >= 960, "A first stage's large picture stays sharp alone: " + key)
	print("CHAPTER THUMBNAIL CATALOG: %d chapters" % expected.size())
	quit(0)
