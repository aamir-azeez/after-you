extends SceneTree
## The hop row's look (kit/hop_row.gd over core/physical/hop_path.gd): each stone
## fills the crossing's width and stands exactly where the core says a pip may
## rest, each is its own model and tone, the same on every device; the stone deck
## lays them as models (kit/pieces/deck.gd), and a hop row's drawn stones are the
## core's stones wherever the deck stands (no pip rests off a drawn stone top).
const HopRow = preload("res://presentation/kit/hop_row.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const Models = preload("res://presentation/kit/models.gd")
const Falls = preload("res://core/journey/the_falls_catalog.gd")
const Marsh = preload("res://core/journey/fog_marsh_catalog.gd")
const Tide = preload("res://core/journey/turn_of_the_tide_v3_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_plan()
	_deck()
	_same_as_core()
	_looks()
	_gaps_match()
	print("HOP ROW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A 7 m crossing along x from x = 100 cm, 134 cm wide, its deck's middle at 4.5 m.
const RECT := [100, 0, 800, 134]

func _plan() -> void:
	var row := HopRow.plan(RECT, true, 4.5, 1.34)
	_check(row.size() >= 5, "A long span gets enough stones for small hops: %d" % row.size())
	var variants := {}
	var tones := {}
	for index in range(row.size()):
		variants[row[index].variant] = true
		tones[row[index].tone] = true
		_check(is_equal_approx(float(row[index].depth), 1.34), "Each stone fills the crossing's width")
		if index > 0: _check(row[index].variant != row[index - 1].variant, "Neighbouring stones are different models")
	_check(variants.size() >= 3 and tones.size() >= 2, "The stones differ in model and tone")
	_check(str(row) == str(HopRow.plan(RECT, true, 4.5, 1.34)), "The same crossing draws the same stones")
	_check(str(row) != str(HopRow.plan([101, 0, 801, 134], true, 4.51, 1.34)), "Another crossing draws others")
	for stone: Dictionary in HopRow.plan([0, 0, 120, 100], true, 0.6, 1.0, "stone", true): _check(is_equal_approx(float(stone.depth), float(stone.width)), "A column is as deep as it is wide")

func _deck() -> void:
	for across_x: bool in [true, false]:
		var deck := Node3D.new()
		deck.position = Vector3(4.5, 0, 0.67) if across_x else Vector3(0.67, 0, 4.5)
		root.add_child(deck)
		var rect: Array = RECT if across_x else [0, 100, 134, 800]
		Deck.lay("stones", deck, 7.0 if across_x else 1.34, 1.34 if across_x else 7.0, across_x, -3.5, 3.5, 0.9, 0.0, rect)
		var stones := 0
		for child: Node in deck.get_children():
			if "HopStone" in str(child.name):
				stones += 1
				var n := child as Node3D
				_check(absf(n.position.x if across_x else n.position.z) < 3.5, "A stone stands on the span")
				_check(n.find_children("*", "MeshInstance3D", true, false).size() >= 2, "A stone is a model of slots")
		var planned := HopRow.plan(rect, across_x, 4.5, 1.34).size()
		_check(stones >= 5 and stones == planned, "The stone deck lays each stone of the row: %d laid, %d planned, children %s" % [stones, planned, deck.get_children().map(func(n: Node) -> String: return str(n.name))])
		deck.queue_free()

## Every level's stones: what its world would draw is what the core keeps pips to, wherever the world puts its
## deck (a deck's middle is not always the crossing's; Tide's and the falls' decks were laid over a shorter span
## than the crossing until 2026-12-04, so every drawn gap sat over a stone the pip walked on).
func _same_as_core() -> void:
	for level: Dictionary in [Falls.definition(), Marsh.definition(), Tide.definition()]:
		var rows := HopPath.rows_for(level, "hop-row-" + str(level.id))
		_check(not rows.is_empty(), "%s has hop rows" % level.id)
		for row: Dictionary in rows:
			var rect: Array = row.rect
			var axis := int(row.axis)
			var span := float(int(rect[3 - axis]) - int(rect[1 - axis])) * 0.01
			for shift: float in [0.0, -0.22, 0.37]:
				var origin := (float(rect[axis]) + float(rect[axis + 2])) * 0.005 + shift
				var drawn := HopRow.plan(rect, axis == 0, origin, span, str(row.kind))
				_check(drawn.size() == row.stones.size(), "%s: the world draws the core's stones" % row.id)
				for index in range(mini(drawn.size(), row.stones.size())):
					var low := roundi((origin + float(drawn[index].along) - float(drawn[index].width) * 0.5) * 100.0)
					var high := roundi((origin + float(drawn[index].along) + float(drawn[index].width) * 0.5) * 100.0)
					_check(absi(low - int(row.stones[index][0])) <= 1 and absi(high - int(row.stones[index][1])) <= 1, "%s: a drawn stone top is exactly a stone a pip rests on (deck %+.2f m off the middle)" % [row.id, shift])

## The hop row's looks (stones, logs), one shared piece for every level: each look's model has its four
## variants inside the metre square the game stretches, a flat top at y = 0 and a colour for every slot,
## no log over 300 triangles; a deck lays the look its row's kind names (Tide: logs), slimmer rows for logs.
const LOG_TRIANGLES := 300

## The hops between two stones of a row: a log row's are no wider than the narrowest of the stone rows in the
## other levels (the shared limit, HopPath MIN_GAP_PCT and MAX_GAP_PCT of a kind's width, is untouched).
func _gaps_match() -> void:
	var narrowest := 100000
	var widest_log := 0
	for level: Dictionary in [Falls.definition(), Marsh.definition(), Tide.definition()]:
		for row: Dictionary in HopPath.rows_for(level, "hop-gaps-" + str(level.id)):
			for index in range(1, row.stones.size()):
				var gap := int(row.stones[index][0]) - int(row.stones[index - 1][1])
				if row.kind == "stone": narrowest = mini(narrowest, gap)
				else: widest_log = maxi(widest_log, gap)
	_check(widest_log > 0 and widest_log <= narrowest, "Between two logs at most %d cm, as the narrowest between stones (%d cm)" % [widest_log, narrowest])

func _looks() -> void:
	_check(HopRow.LOOKS.has("stone") and HopRow.LOOKS.has("log") and HopPath.base_of("log") < HopPath.base_of("stone"), "A log row is slimmer than a stone row")
	for name: String in HopRow.LOOKS:
		var look: Dictionary = HopRow.LOOKS[name]
		_check(look.variants.size() == HopPath.VARIANTS, "%s: one model variant for each of the core's variants" % name)
		for variant: String in look.variants:
			var slots := Models.slots(look.model, variant)
			var leaves := 0
			var triangles := 0
			var low := Vector3(INF, INF, INF)
			var high := Vector3(-INF, -INF, -INF)
			var holder := Node3D.new()
			root.add_child(holder)
			var node := Models.still(look.model, variant, HopRow.colors({"tone": 1}, name), holder)
			for leaf: Node in node.find_children("*", "MeshInstance3D", true, false):
				var mesh := (leaf as MeshInstance3D).mesh as ArrayMesh
				leaves += 1
				triangles += (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				low = low.min(mesh.get_aabb().position)
				high = high.max(mesh.get_aabb().end)
			_check(leaves == slots.size() and slots.all(func(slot: String) -> bool: return look.colors.has(slot)), "%s %s: every slot has a colour" % [name, variant])
			_check(low.x >= -0.54 and high.x <= 0.54 and low.z >= -0.54 and high.z <= 0.54, "%s %s stays inside the unit square it is stretched from: %s %s" % [name, variant, low, high])
			_check(high.y > -0.001 and high.y < 0.035, "%s %s: the top is flat at the walk (%.3f)" % [name, variant, high.y])
			_check(low.y > -look.foot_depth - 0.01 and low.y < -look.foot_depth * 0.6, "%s %s: its foot reaches the look's foot depth (%.3f)" % [name, variant, low.y])
			if name == "log": _check(triangles <= LOG_TRIANGLES, "%s %s costs %d triangles, over %d" % [name, variant, triangles, LOG_TRIANGLES])
			holder.queue_free()
	var tones := {}
	for stone: Dictionary in HopRow.plan(RECT, true, 4.5, 1.34, "log"): tones[str(HopRow.colors(stone, "log").bark)] = true
	_check(tones.size() >= 2, "Logs take tones too")
	for hop: String in ["stone", "log"]:
		var deck := Node3D.new()
		deck.position = Vector3(4.5, 0, 0.67)
		root.add_child(deck)
		Deck.lay("stones", deck, 7.0, 1.34, true, -3.5, 3.5, 1.2, 0.0, RECT, hop)
		var drawn := HopRow.plan(RECT, true, 4.5, 1.34, hop).size()
		var parts := {}
		for child: Node in deck.get_children():
			if "HopStone" in str(child.name): parts[child.get_child(0).name] = true
		_check(deck.get_children().filter(func(n: Node) -> bool: return "HopStone" in str(n.name)).size() == drawn, "A %s deck lays every one of its row" % hop)
		_check(parts.size() >= 3 and parts.keys().all(func(part: String) -> bool: return part in HopRow.LOOKS[hop].variants), "A %s deck lays only %s variants, at least three of them: %s" % [hop, hop, parts.keys()])
		deck.queue_free()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
