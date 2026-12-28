extends SceneTree
## Pair tags sit where a pip can see them: in every level's registered version
## (the latest open one), every tile of every stage lies on its walking floor,
## never on a rug or a path (the dressing's floor covers), and nothing the
## world drew hides it: no solid mesh spans the tile's height over its
## footprint (a raised cap, a plank, a grass tuft, a winch base) and no
## walkable top (a deck, a plank bridge) lies over it. One sweep over what the
## shared placement path (kit/pair_tags.gd with kit/floor_spots.gd) decides,
## with no per-level case. A failure names the level, the stage, the tile and
## what hides it.
const Registry = preload("res://services/chapter_registry.gd")
const Layout = preload("res://services/level_layout.gd")
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
const Tags = preload("res://tests/test_pair_tags.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var tiles := 0
	var stages := 0
	for key: String in Registry.keys():
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		world.set_process(false)
		var level := Registry.definition(key)
		world.load_level(level)
		for stage: Dictionary in level.stages:
			world.show_stage(stage)
			var view := Layout.for_key(key, str(stage.id), level)
			tiles += _stage(world, key, view)
			stages += 1
		world.free()
	_check(stages > 10 and tiles > 30, "The sweep sees the levels' pair tags: %d tiles on %d stages" % [tiles, stages])
	print("PAIR TAG HEIGHTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _stage(world: Node3D, key: String, view: Dictionary) -> int:
	var where := "%s %s" % [key, world.displayed_stage_id]
	var placed: Array[Dictionary] = world.pair_tags.placed()
	var covers: Array = world.floor_covers()
	var near: Array = placed.map(func(tile: Dictionary) -> Rect2: return Tags._square(tile.at, Tags.PairTags.TAG).grow(0.1))
	var solids: Array = FloorSpots.drawn(world, FloorSpots.floors_of(view), near)
	for tile: Dictionary in placed:
		var at: Vector3 = tile.at
		var square: Rect2 = Tags._square(at, Tags.PairTags.TAG)
		var name := "%s's tile (%s) at %s" % [tile.control, tile.letter, at]
		var on := covers.filter(func(cover: Dictionary) -> bool: return absf(float(cover.y) - at.y) <= 0.3 and (cover.rect as Rect2).intersects(square)).map(func(cover: Dictionary) -> String: return str(cover.what))
		_check(on.is_empty(), "%s: %s lies on %s" % [where, name, ", ".join(on)])
		var hidden := solids.filter(func(solid: Dictionary) -> bool: return _spans(solid, at) and (solid.rect as Rect2).intersects(square)).map(func(solid: Dictionary) -> String: return "%s %s" % [solid.what, solid.rect])
		_check(hidden.is_empty(), "%s: %s is hidden by %s" % [where, name, ", ".join(hidden)])
		var decks := Tags._walked_over(view, at, Tags.PairTags.TAG)
		_check(decks.is_empty(), "%s: %s is under %s" % [where, name, ", ".join(decks)])
	return placed.size()

## Whether the solid reaches the height of a tile on the floor at `at`.
static func _spans(solid: Dictionary, at: Vector3) -> bool:
	return FloorSpots.spans(float(solid.low), float(solid.high), at.y)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)
