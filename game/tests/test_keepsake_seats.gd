extends SceneTree
## Seats at Home (keepsakes/keepsake_builder.gd seats(), home_keepsake_layer.gd
## seats() and seat_near(), home_stage.gd _sit/_stand/_arrive): the Little
## House has two chairs inside and a porch rocker (a second with Together).
## - The explorer that stops on a seat's spot sits (the sit pose, facing the way
##   the seat looks) and stands the moment it walks.
## - An inside chair counts only while the pip is in the house.
## - A wandering pip (the friend's) that reaches a seat goal sits, stays sat, and
##   stands to pick its next goal; a seat taken is not offered to another.
## - Every outside seat is clear of the keepsake's solids, so a wandering pip can walk to it.
const World = preload("res://presentation/island_world.gd")
const Stage = preload("res://presentation/home_stage.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const HardMode = preload("res://services/hard_mode.gd")
const House = preload("res://presentation/keepsakes/little_house.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const Main = preload("res://main.gd")
const HOUSE_ID := "a-house-for-two"

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _run() -> void:
	var builder := House.new()
	_check(builder.seats({}).size() == 3, "Base: two chairs inside and one rocker")
	_check(builder.seats({"together": true}).size() == 4, "Together adds the second rocker")
	var outside := 0
	for seat: Dictionary in builder.seats({"together": true}):
		if not bool(seat.get("inside", false)): outside += 1
	_check(outside == 2, "The rockers are outside")
	var hard := {}
	for key: String in HardMode.eligible_keys(): hard[key] = {"solo": true, "together": true}
	var home := await _home(hard)
	var stage: Control = home.stage
	var layer: Node3D = home.layer
	var world: Node3D = home.world
	var spirit: Node3D = world.actors.a
	var friend: Node3D = world.actors.b
	var seats: Array = layer.seats()
	_check(seats.size() == 2, "Away from the house only the rockers count: %d" % seats.size())
	for seat: Dictionary in seats:
		_check(not layer.blocks(seat.stand, 0.4), "A wandering pip may stand at %s (clear of the solids)" % seat.key)
	stage._explore_button.pressed.emit()
	# The explorer stops on the first rocker's spot and sits, facing the way it looks.
	var rocker: Dictionary = seats[0]
	spirit.position = rocker.stand + Vector3(0.06, 0, 0.0)
	stage._explore_last = spirit.position
	stage._stick.value = Vector2.ZERO
	for frame in range(4): stage._process(1.0 / 30.0)
	_check(stage._sitting.get("a") == rocker.key, "A pip that stops on a rocker's spot sits on it")
	_check(spirit.pose() == SpiritIdle.SIT, "in the sit pose")
	_check(is_equal_approx(spirit.facing_target, float(rocker.face)), "facing the way the rocker looks")
	_check(layer.seat_near(friend.position, stage._sitting.values()).get("key", "") != rocker.key, "A taken seat is not offered again")
	# Walking stands it up.
	stage._stick.value = Vector2(0, -1)
	for frame in range(3): stage._process(1.0 / 30.0)
	stage._stick.value = Vector2.ZERO
	_check(not stage._sitting.has("a") and spirit.pose() != SpiritIdle.SIT, "A pip that walks on stands up")
	# A chair inside counts only while the pip is in the house.
	var placed: Transform3D = layer.slot_transform(HOUSE_ID)
	spirit.position = placed * (Vector3(House.TABLE.x - House.CHAIR_GAP, 0, House.TABLE.z) * House.SIZE)
	_check(layer.seat_near(spirit.position).is_empty() or layer.staying() != HOUSE_ID, "Outside the stay an inside chair is not offered")
	layer.walked(spirit.position + Vector3(0, 0, 2.0), spirit.position, spirit)
	_check(layer.staying() == HOUSE_ID, "Walking in makes the stay")
	var chair: Dictionary = layer.seat_near(spirit.position)
	_check(chair.get("inside", false), "In the house the chair at the table is a seat")
	layer.leave_stay()
	_check(layer.seats().size() == 2, "and goes when the pip leaves")
	# The friend: reaching a seat goal sits it down, and the next goal stands it.
	stage.set_exploring(false)
	stage._seat_goal.b = seats[1]
	friend.position = seats[1].stand
	stage._goals.b = seats[1].stand
	stage._arrive("b")
	_check(stage._sitting.get("b") == seats[1].key and friend.pose() == SpiritIdle.SIT, "The friend's pip sits when it reaches a seat goal")
	_check(float(stage._rests.b) >= stage.SIT_MIN, "and stays sat a while")
	stage._arrive("b")
	_check(not stage._sitting.has("b") and friend.pose() != SpiritIdle.SIT, "then stands to pick its next goal")
	await _close(home)
	print("KEEPSAKE SEATS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _home(hard: Dictionary) -> Dictionary:
	Stage._retained_view.clear()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	world.set_process(false)
	var stage := Stage.new()
	var theme_source := Main.new()
	theme_source._build_theme()
	stage.theme = theme_source.ui_theme
	theme_source.free()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var items: Array[Dictionary] = []
	for item: Dictionary in Catalog.all():
		var earned := item.duplicate(true)
		earned.solo = true
		earned.friend = true
		items.append(earned)
	stage.configure(world, func() -> bool: return true, items, false)
	stage.set_hard(hard, true)
	viewport.add_child(stage)
	stage.set_process(false)
	for frame in range(6):
		await process_frame
		stage._process(0)
	var layer: Node3D = stage._keepsake_layer
	var until := Time.get_ticks_msec() + 8000
	while layer.settling() and Time.get_ticks_msec() < until: await process_frame
	return {"viewport": viewport, "world": world, "stage": stage, "layer": layer}

func _close(home: Dictionary) -> void:
	home.stage.free()
	home.viewport.free()
	await process_frame
