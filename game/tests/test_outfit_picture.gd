extends SceneTree
## Saved pip pictures by outfit hash (presentation/kit/outfit_picture.gd) and the
## Home avatar's level ring (presentation/home_avatar.gd):
## - a friend row's outfit field is checked ({h: 8 hex, ids}); anything else is refused;
## - a picture is drawn once per hash, then answers from memory;
## - a saved file answers with no render (after memory is let go);
## - the saved files are pruned to the newest KEEP;
## - the Home avatar shows no ring until it has a level, and a tap emits `pressed`.
const OutfitPicture = preload("res://presentation/kit/outfit_picture.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const HomeAvatar = preload("res://presentation/home_avatar.gd")
const TEST_DIR := "user://avatars-test"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _clear() -> void:
	for file: String in DirAccess.get_files_at(TEST_DIR): DirAccess.remove_absolute("%s/%s" % [TEST_DIR, file])

func _run() -> void:
	OutfitPicture.dir = TEST_DIR
	_clear()
	_field()
	_drawn_once()
	_drawn_already()
	_saved_file()
	_prune()
	await _home_avatar()
	_clear()
	DirAccess.remove_absolute(TEST_DIR)
	OutfitPicture.release_cached()
	OutfitPicture.dir = OutfitPicture.DIR
	print("OUTFIT PICTURE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _field() -> void:
	_check(OutfitPicture.valid({"h": "0a1b2c3d", "ids": {}}), "A hash and a look is a valid field")
	for bad: Variant in [null, "0a1b2c3d", {"h": "0a1b2c3d"}, {"h": "0A1B2C3D", "ids": {}}, {"h": "0a1b2c3", "ids": {}}, {"h": "0a1b2c3g", "ids": {}}, {"h": "0a1b2c3d", "ids": [], }, {"h": "0a1b2c3d", "ids": {}, "x": 1}]:
		_check(not OutfitPicture.valid(bad), "A broken field is refused: %s" % str(bad))
	_check(OutfitPicture.request({"h": "nothex"}, Callable()) == null, "A broken field never draws")

func _drawn_once() -> void:
	Snapshots.release_cached()
	OutfitPicture.release_cached()
	var draws: Array[String] = []
	Snapshots.draw_with = func(spec: Dictionary) -> Texture2D:
		draws.append(spec.key)
		return ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var field := {"h": "aaaaaaaa", "ids": {}}
	var got: Array = []
	_check(OutfitPicture.request(field, func(hash: String, texture: Texture2D) -> void: got.append(hash)) == null, "The first ask waits for the draw")
	var renderer: Node = load(Snapshots.SCRIPT_PATH).new()
	for frame in range(6): renderer._process(1.0 / 60.0)
	renderer.free()
	_check(draws.size() == 1 and got == ["aaaaaaaa"], "It is drawn once and called back with the hash")
	_check(OutfitPicture.request(field, Callable()) != null and draws.size() == 1, "The next ask answers from memory")
	Snapshots.draw_with = Callable()
	Snapshots.release_cached()

## A pip drawn already this session (no hash of it kept yet) answers at once instead of never.
func _drawn_already() -> void:
	Snapshots.release_cached()
	OutfitPicture.release_cached()
	Snapshots.draw_with = func(_spec: Dictionary) -> Texture2D: return ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	OutfitPicture.request({"h": "dddddddd", "ids": {}}, Callable())
	var renderer: Node = load(Snapshots.SCRIPT_PATH).new()
	for frame in range(6): renderer._process(1.0 / 60.0)
	OutfitPicture.release_cached()
	var avatar := TextureRect.new()
	_check(OutfitPicture.request({"h": "eeeeeeee", "ids": {}}, OutfitPicture.show_on(avatar)) != null, "A look drawn already comes back with the ask")
	# An avatar freed before its pip is drawn costs nothing.
	Snapshots.release_cached()
	OutfitPicture.release_cached()
	var done := OutfitPicture.show_on(avatar)
	OutfitPicture.request({"h": "ffffffff", "ids": {}}, done)
	avatar.free()
	for frame in range(6): renderer._process(1.0 / 60.0)
	_check(OutfitPicture.kept_count() == 1, "The picture is still kept for the next page")
	renderer.free()
	Snapshots.draw_with = Callable()
	Snapshots.release_cached()

func _saved_file() -> void:
	OutfitPicture.release_cached()
	var before := Snapshots.renders
	_check(OutfitPicture.save("bbbbbbbb", Image.create(4, 4, false, Image.FORMAT_RGBA8)), "A picture saves")
	var found := OutfitPicture.request({"h": "bbbbbbbb", "ids": {}}, Callable())
	_check(found != null and Snapshots.renders == before and OutfitPicture.kept_count() == 1, "A saved picture answers with no render")
	OutfitPicture.release_cached()

func _prune() -> void:
	_clear()
	for index in range(OutfitPicture.KEEP + 3): OutfitPicture.save("%08x" % index, Image.create(2, 2, false, Image.FORMAT_RGBA8))
	OutfitPicture.prune()
	_check(DirAccess.get_files_at(TEST_DIR).size() == OutfitPicture.KEEP, "Pruning keeps the newest %d files" % OutfitPicture.KEEP)
	_clear()
	Image.create(2, 2, false, Image.FORMAT_RGBA8).save_png("%s/bbbbbbbb.png" % TEST_DIR)
	_check(OutfitPicture.save("cccccccc", Image.create(2, 2, false, Image.FORMAT_RGBA8)), "A picture saves beside an old one")
	OutfitPicture.prune()
	_check(DirAccess.get_files_at(TEST_DIR) == PackedStringArray([OutfitPicture.path("cccccccc").get_file()]), "A picture drawn with older art is dropped, never shown")

func _home_avatar() -> void:
	var avatar := HomeAvatar.new()
	root.add_child(avatar)
	await process_frame
	_check(not avatar.ring_visible(), "No ring until there is a level")
	var taps := [0]
	avatar.pressed.connect(func() -> void: taps[0] += 1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	avatar._gui_input(click)
	_check(taps[0] == 1, "A tap emits pressed")
	avatar.set_level(14, 0.5)
	_check(avatar.ring_visible() and avatar.level == 14, "A level shows the ring")
	avatar.set_level(0)
	_check(not avatar.ring_visible(), "Level 0 hides it again")
	_check(avatar.badge_text() == "", "No badge number without a level")
	avatar.set_level(14, 0.6)
	_check(avatar.badge_text() == "14", "The badge number is the level")
	avatar.set_level(1, 0.0)
	_check(avatar.ring_visible() and avatar.badge_text() == "1", "Level 1 with no progress still shows the ring track and badge")
	avatar.set_diameter(55.0)
	_check(is_equal_approx(avatar.diameter(), 55.0) and avatar.size.x == 55.0, "The avatar resizes to the step Home gives it")
	_check(is_equal_approx(avatar.get_node("HomeAvatarClip").size.x, 55.0 * HomeAvatar.PICTURE), "and its picture keeps the board's share of it")
	avatar.set_level(0)
	avatar.queue_free()
