extends SceneTree
## PipAvatar (presentation/kit/pip_avatar.gd) and the shared still renderer
## (presentation/kit/pip_snapshots.gd):
## - live mode is the real 3D pip and draws at the idle card rate, an animated
##   outfit included;
## - still mode has no view of its own, takes no input and never processes;
##   ten matching still pips cost one render; different pips draw one a frame;
##   a list of still pips makes no view per row; the cache keeps the newest 64;
##   a pip nobody waits for any more is skipped; the renderer frees itself
##   when idle;
## - a Wardrobe card's still pip (animate_moving) wearing an item that moves
##   on its own is drawn live at the idle rate, taking no input; it waits
##   while hidden (the Wardrobe closed or another tab), scrolled out of its
##   list or off screen, and stays a picture under Reduce motion; every other
##   card stays a picture;
## - `own` follows services/own_look.gd; a tall item pulls the view back;
## - the three screens' pips keep their names.
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const Stage = preload("res://presentation/kit/pip_stage.gd")
const SettingsSpirit = preload("res://presentation/settings_spirit.gd")
const Chip = preload("res://presentation/display_name_chip.gd")
const Outfit = preload("res://services/outfit.gd")
const OwnLook = preload("res://services/own_look.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const WardrobePage = preload("res://presentation/wardrobe_page.gd")
const ResultLine = preload("res://presentation/pollen_result_line.gd")
const IslandWorld = preload("res://presentation/island_world.gd")
const Look = preload("res://presentation/spirit_look.gd")
const DT := 1.0 / 60.0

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

func _run() -> void:
	# The items are not released yet; these suites wear them all.
	Outfit.show_unreleased = true
	await _live()
	await _moving_cards()
	await _smooth()
	_head_view()
	await _still_shares_one_render()
	await _still_one_a_frame()
	await _skips_and_idles()
	_lru()
	_fixed_view()
	await _sites()
	await _item_previews()
	print("PIP AVATAR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _frames(count: int) -> void:
	for frame in range(count): await process_frame

func _add(pip: Control) -> Control:
	root.add_child(pip)
	pip.size = pip.custom_minimum_size
	return pip

func _draws(pip: Control, frames: int) -> int:
	var before: int = pip.drawn
	for frame in range(frames): pip._process(DT)
	return pip.drawn - before

func _live() -> void:
	var pip := _add(PipAvatar.new(false, PipAvatar.PEACH, PipAvatar.MIN_SIZE, false, true))
	await process_frame
	pip.set_process(false)
	_check(pip.get_class() == "TextureRect" and pip.find_child("SpiritView", true, false) is SubViewport and pip._spirit != null, "Live, it is the real 3D pip in its own view")
	_check(pip.mouse_filter == Control.MOUSE_FILTER_STOP and pip.turn != null, "and takes a drag")
	_check(pip._spirit.outfit().is_empty() and pip._spirit._wearing == null, "The player's own pip wears the default look, which adds nothing")
	var hz := int(IslandWorld.IDLE_CARD_HZ)
	var idle := _draws(pip, 60)
	_check(idle >= hz - 2 and idle <= hz + 1, "Still, it draws at the idle rate: %d in 1 s" % idle)
	var camera: Camera3D = pip._camera
	var near := camera.position.distance_to(Stage.LOOK_AT)
	pip.wear(Outfit.of("lighthouse_lamp", true))
	_check(pip._spirit.outfit() == {"hat": "lighthouse_lamp"}, "wear() dresses the live pip")
	_check(camera.position.distance_to(Stage.LOOK_AT) > near * 1.1, "A tall item pulls the view back a little")
	idle = _draws(pip, 60)
	_check(idle >= hz - 2 and idle <= hz + 1, "With a moving lamp it still draws at the idle rate: %d in 1 s" % idle)
	pip.wear({})
	_check(is_equal_approx(camera.position.distance_to(Stage.LOOK_AT), near), "Taken off, the view comes back")
	Outfit.show_unreleased = false
	pip.wear({"hat": "no_such_hat"})
	_check(pip._spirit._wearing == null and is_equal_approx(camera.position.distance_to(Stage.LOOK_AT), near), "An item the pip can't wear never moves the view")
	_check(Snapshots.key(Look.PEACH, {"hat": "no_such_hat"}, Vector2i(10, 10), 0.0) == Snapshots.key(Look.PEACH, {}, Vector2i(10, 10), 0.0), "nor makes a second still picture")
	Outfit.show_unreleased = true
	pip.wear({})
	pip.queue_free()
	await process_frame

## A big preview (smooth) draws every frame while on screen; a small one keeps the idle rate; a hidden one draws nothing; Reduce motion settles it.
func _smooth() -> void:
	var big := _add(PipAvatar.new(false, PipAvatar.PEACH, Vector2(150, 200)))
	big.smooth = true
	var small := _add(PipAvatar.new(false, PipAvatar.PEACH, PipAvatar.MIN_SIZE))
	await process_frame
	big.set_process(false)
	small.set_process(false)
	_check(_draws(big, 60) >= 59, "A big preview draws every frame while it shows")
	var hz := int(IslandWorld.IDLE_CARD_HZ)
	var idle := _draws(small, 60)
	_check(idle >= hz - 2 and idle <= hz + 1, "a small one keeps the idle rate: %d in 1 s" % idle)
	big.hide()
	_check(_draws(big, 60) == 0, "a hidden big preview draws nothing")
	big.show()
	big.position = Vector2(100000, 100000)
	_check(_draws(big, 60) == 0, "nor does one off screen")
	big.position = Vector2.ZERO
	big.set_reduced(true)
	big._settled = true
	_check(_draws(big, 60) == 0, "Reduce motion settles it")
	big.queue_free()
	small.queue_free()
	await process_frame

## The head view looks at the head, close, the same for every outfit, and is its own still picture.
func _head_view() -> void:
	var whole := Camera3D.new()
	var head := Camera3D.new()
	root.add_child(whole)
	root.add_child(head)
	Stage.frame(whole, {}, false, 19.0)
	Stage.frame(head, {}, false, Stage.HEAD_FOV)
	var worn := Camera3D.new()
	root.add_child(worn)
	Stage.frame(worn, Outfit.of("daisy", true), false, Stage.HEAD_FOV)
	_check(head.global_transform.is_equal_approx(worn.global_transform), "The head view frames every outfit the same")
	_check(head.global_position.y > whole.global_position.y and is_equal_approx(head.fov, Stage.HEAD_FOV), "and looks higher, at the head")
	_check(Snapshots.key(Look.PEACH, {}, Vector2i(10, 10), 0.0, Stage.REST_FACE, Stage.HEAD_FOV) != Snapshots.key(Look.PEACH, {}, Vector2i(10, 10), 0.0), "and is its own still picture")
	var entry := {"id": "daisy", "name": "Daisy", "slot": "hat", "tier": "common", "worn": false, "owned": true, "sold": false, "price": 0}
	var narrow: Control = WardrobePage.card_for(entry, false, true, true, false, false, Callable(), "", 1.0, 0.0, true)
	var wide: Control = WardrobePage.card_for(entry, false, true, true, false, false, Callable())
	_check(narrow.custom_minimum_size.x < wide.custom_minimum_size.x, "A Hat card is narrower than a Body card")
	var narrow_pip: Control = narrow.find_child("PipAvatar", true, false)
	var wide_pip: Control = wide.find_child("PipAvatar", true, false)
	_check(narrow_pip != null and is_equal_approx(narrow_pip.fixed_fov, Stage.HEAD_FOV) and wide_pip != null and wide_pip.fixed_fov == 0.0, "and frames the head, where the other card keeps the whole pip")
	for node: Node in [whole, head, worn, narrow, wide]: node.free()

func _moving_cards() -> void:
	var views := _live_views()
	var plain := PipAvatar.new(false, Look.PEACH, PipAvatar.MIN_SIZE, true)
	plain.outfit = Outfit.of("daisy", true)
	plain.animate_moving = true
	_add(plain)
	var calm := PipAvatar.new(true, Look.PEACH, PipAvatar.MIN_SIZE, true)
	calm.outfit = Outfit.of("orchard_skin", true)
	calm.animate_moving = true
	_add(calm)
	var elsewhere := PipAvatar.new(false, Look.PEACH, PipAvatar.MIN_SIZE, true)
	elsewhere.outfit = Outfit.of("orchard_skin", true)
	_add(elsewhere)
	await process_frame
	_check(not plain.live() and not calm.live() and not elsewhere.live() and _live_views() == views, "A card whose item stays still, a card under Reduce motion and a still pip off the Wardrobe stay pictures, with no view of their own")
	var card := PipAvatar.new(false, Look.PEACH, PipAvatar.MIN_SIZE, true)
	card.outfit = Outfit.of("orchard_skin", true)
	card.animate_moving = true
	_add(card)
	await process_frame
	card.set_process(false)
	_check(card.live() and card.find_child("SpiritView", true, false) is SubViewport and _live_views() == views + 1, "A Wardrobe card wearing the Orchard skin is drawn live, one view for it alone")
	_check(card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "and takes no input, so a tap still picks the card")
	var hz := int(IslandWorld.IDLE_CARD_HZ)
	var idle := _draws(card, 60)
	_check(idle >= hz - 2 and idle <= hz + 1, "It draws at the idle rate: %d in 1 s" % idle)
	_check(_draws(plain, 60) == 0 and _draws(calm, 60) == 0, "and the still cards never do")
	var holder := Control.new()
	root.add_child(holder)
	card.reparent(holder)
	holder.visible = false
	_check(_draws(card, 60) == 0, "Hidden (the Wardrobe closed or on another tab), it waits")
	holder.visible = true
	card.position = Vector2(-4000, 0)
	_check(_draws(card, 60) == 0, "Off screen, it waits")
	var list := ScrollContainer.new()
	list.size = Vector2(200, 120)
	list.clip_contents = true
	holder.add_child(list)
	var row := Control.new()
	row.custom_minimum_size = Vector2(200, 1000)
	list.add_child(row)
	card.reparent(row)
	card.position = Vector2(0, 600)
	_check(_draws(card, 60) == 0, "Scrolled out of its list, it waits")
	card.position = Vector2(0, 0)
	idle = _draws(card, 60)
	_check(idle >= hz - 2, "and back in view it moves again: %d in 1 s" % idle)
	card.set_reduced(true)
	_draws(card, 6)
	_check(_draws(card, 60) == 0, "Under Reduce motion it settles and draws no more")
	holder.queue_free()
	for each: Control in [plain, calm, elsewhere]: each.queue_free()
	await process_frame
	_check(_live_views() == views, "Closed, its view goes with it")
	# The still cards' pictures finish before the still tests start afresh.
	await _frames(12)

func _live_views() -> int:
	return root.find_children("SpiritView", "SubViewport", true, false).size()

func _still(size: Vector2 = Vector2(42, 56), color: Color = Look.PEACH, outfit: Dictionary = {}) -> Control:
	var pip: Control = PipAvatar.new(false, color, size, true, false)
	pip.outfit = outfit
	return _add(pip)

func _views() -> int:
	return root.find_children("*", "SubViewport", true, false).size()

func _still_shares_one_render() -> void:
	Snapshots.release_cached()
	var before := Snapshots.renders
	var pips: Array[Control] = []
	for index in range(10): pips.append(_still())
	await _frames(1)
	for pip: Control in pips:
		_check(pip.find_child("SpiritView", true, false) == null and pip.mouse_filter == Control.MOUSE_FILTER_IGNORE and not pip.is_processing(), "A still pip has no view of its own, takes no input and does not run")
	await _frames(10)
	_check(Snapshots.renders - before == 1, "Ten matching still pips cost one render: %d" % (Snapshots.renders - before))
	var same := true
	for pip: Control in pips: same = same and pip.texture != null and pip.texture == pips[0].texture
	_check(same, "and all show the same texture")
	_check(pips[0].texture.get_size() == Vector2(84, 112), "drawn at twice the pip's size: %s" % pips[0].texture.get_size())
	_check(_views() <= 1, "Ten still pips share the one renderer's view: %d views" % _views())
	var later := _still()
	_check(later.texture == pips[0].texture and Snapshots.renders - before == 1, "A pip asked for again is answered from the cache at once")
	for pip: Control in pips: pip.queue_free()
	later.queue_free()
	await process_frame

func _still_one_a_frame() -> void:
	var before := Snapshots.renders
	var a := _still(Vector2(50, 60))
	var b := _still(Vector2(50, 60), Look.MINT)
	var c := _still(Vector2(50, 60), Look.PEACH, Outfit.of("daisy", true))
	var started: Array[int] = []
	for frame in range(24):
		await process_frame
		started.append(Snapshots.renders - before)
	var steps_ok := true
	for index in range(1, started.size()): steps_ok = steps_ok and started[index] - started[index - 1] <= 1
	_check(steps_ok and started.back() == 3, "Three different pips draw one a frame, three renders in all: %s" % [started])
	_check(a.texture != b.texture and b.texture != c.texture and c.texture != null, "Each different pip gets its own texture")
	for pip: Control in [a, b, c]: pip.queue_free()
	await process_frame

## Home's small pips look the same way for every outfit: a worn item never pulls the camera back, except one so tall its top would be cut off.
func _fixed_view() -> void:
	var Stage = load("res://presentation/kit/pip_stage.gd")
	var plain := Camera3D.new()
	var dressed := Camera3D.new()
	root.add_child(plain)
	root.add_child(dressed)
	Stage.frame(plain, {}, false, 19.0)
	Stage.frame(dressed, Outfit.of("lantern", true), false, 19.0)
	_check(plain.global_transform.is_equal_approx(dressed.global_transform) and is_equal_approx(dressed.fov, 19.0), "A fixed view frames a leaf raiser and a bare head the same")
	Stage.frame(dressed, Outfit.of("lantern", true))
	_check(not plain.global_transform.is_equal_approx(dressed.global_transform) and is_equal_approx(dressed.fov, Stage.FOV), "while the shared studio still pulls back for a raised leaf")
	_check(Snapshots.key(Look.PEACH, {}, Vector2i(10, 10), 0.0, Stage.REST_FACE, 19.0) != Snapshots.key(Look.PEACH, {}, Vector2i(10, 10), 0.0), "and a fixed view is its own still picture")
	var tall := Outfit.of("lighthouse_lamp", true)
	var pip: Node3D = Stage.pip(Look.PEACH, tall)
	root.add_child(pip)
	var high := 0.0
	for mesh: MeshInstance3D in pip.find_children("*", "MeshInstance3D", true, false):
		if mesh.visible and mesh.mesh != null: high = maxf(high, (mesh.global_transform * mesh.get_aabb()).end.y)
	for fov: float in [Stage.FOV * Stage.ZOOM_OUT, load("res://presentation/home_menu.gd").WARDROBE_PIP_FOV * Stage.ZOOM_OUT, Stage.HEAD_FOV, 0.0]:
		Stage.frame(dressed, tall, false, fov)
		var at := dressed.global_transform.affine_inverse() * Vector3(0, high, 0)
		var up := -at.y / at.z / tan(deg_to_rad(dressed.fov) * 0.5)
		_check(up < 0.97, "The tallest hat's top stays in the picture (view %.1f, %.2f of the way up)" % [fov, up])
	pip.queue_free()
	plain.free()
	dressed.free()

func _skips_and_idles() -> void:
	var before := Snapshots.renders
	var gone := _still(Vector2(30, 40))
	gone.free()
	await _frames(6)
	_check(Snapshots.renders == before and Snapshots.pending() == 0, "A pip freed before its render is skipped")
	var renderer: Node = Snapshots.renderer()
	_check(renderer != null, "The renderer is running")
	for frame in range(int(Snapshots.IDLE_SECONDS * 60.0) + 30):
		if not is_instance_valid(renderer) or renderer.is_queued_for_deletion(): break
		renderer._process(DT)
	await process_frame
	_check(not is_instance_valid(renderer) and Snapshots.renderer() == null, "With nothing to draw it frees itself and its view")
	_check(_views() == 0, "and leaves no view behind")
	var again := _still(Vector2(30, 40))
	await _frames(8)
	_check(again.texture != null and Snapshots.renders == before + 1, "A later pip starts a new renderer")
	again.queue_free()
	await process_frame

func _lru() -> void:
	Snapshots.release_cached()
	var drawn: Array[String] = []
	Snapshots.draw_with = func(spec: Dictionary) -> Texture2D:
		drawn.append(spec.key)
		return ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))
	var renderer: Node = null
	var keep := func(_key: String, _texture: Texture2D) -> void: pass
	for index in range(70):
		Snapshots.request(Look.PEACH, {}, Vector2i(10 + index, 10), 0.0, keep)
	renderer = load(Snapshots.SCRIPT_PATH).new()
	for frame in range(80): renderer._process(DT)
	_check(drawn.size() == 70, "Each different pip is drawn once: %d" % drawn.size())
	_check(Snapshots.cached_count() == Snapshots.CACHE_SIZE, "The cache keeps the newest %d: %d" % [Snapshots.CACHE_SIZE, Snapshots.cached_count()])
	_check(Snapshots.request(Look.PEACH, {}, Vector2i(10, 10), 0.0, keep) == null, "The oldest is let go")
	_check(Snapshots.request(Look.PEACH, {}, Vector2i(79, 10), 0.0, keep) != null, "The newest is kept")
	renderer.free()
	Snapshots.draw_with = Callable()
	Snapshots.release_cached()

func _sites() -> void:
	var settings := _add(SettingsSpirit.new(false))
	await process_frame
	_check(settings.name == "SettingsSpirit" and settings.own and not settings.still and settings.find_child("SpiritView", true, false) != null, "Settings shows the player's own live pip")
	settings.queue_free()
	var chip: Control = Chip.new(false)
	root.add_child(chip)
	await _frames(8)
	_check(chip.preview.name == "DisplayNameChipPip" and chip.preview.own and chip.preview.still and chip.preview.texture != null, "The Friends chip shows the player's own still pip")
	chip.queue_free()
	await process_frame

## An item preview carries only that item: the player wears an ability, yet a
## Wardrobe card and the dropped-item pip show the plain pip with the item alone
## (services/outfit.gd of), while the full-outfit pip still wears the pack.
func _item_previews() -> void:
	AbilityEquip.use_source(func() -> Variant: return {"id": "throw", "level": 1})
	_check(OwnLook.outfit().has(Outfit.BACK), "The player's full outfit wears the worn ability pack")
	var item := "daisy"
	var card := WardrobePage.card_for({"id": item, "name": "Daisy", "tier": "common", "slot": "leaf", "owned": true, "worn": true, "sold": false, "price": 0}, false, false, true, false, false, Callable())
	root.add_child(card)
	var found := card.find_children("PipAvatar", "", true, false)
	_check(found.size() == 1 and found[0].outfit == Outfit.of(item) and not found[0].outfit.has(Outfit.BACK), "A Wardrobe item card's pip wears that item alone, no ability pack")
	card.queue_free()
	var dropped: Control = ResultLine.dropped_pip(item)
	root.add_child(dropped)
	_check(dropped.outfit == Outfit.of(item, true) and not dropped.outfit.has(Outfit.BACK), "The dropped-item pip wears that item alone, no ability pack")
	dropped.queue_free()
	AbilityEquip.use_source(Callable())
	await process_frame
