extends SceneTree
## The hop row's look (kit/hop_row.gd over core/physical/hop_path.gd): each stone
## fills the crossing's width and stands exactly where the core says a pip may
## rest, each is its own model and tone, the same on every device; the stone deck
## lays them as models with the hop marks (kit/pieces/deck.gd), and a hop row's
## drawn stones are the core's stones (no pip rests off a drawn stone top).
const HopRow = preload("res://presentation/kit/hop_row.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const Falls = preload("res://core/journey/the_falls_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_plan()
	_deck()
	_same_as_core()
	print("HOP ROW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _plan() -> void:
	var row := HopRow.plan(7.0, 1.34, 5555)
	_check(row.size() >= 5, "A long span gets enough stones for small hops: %d" % row.size())
	var variants := {}
	var tones := {}
	for index in range(row.size()):
		variants[row[index].variant] = true
		tones[row[index].tone] = true
		_check(is_equal_approx(float(row[index].depth), 1.34), "Each stone fills the crossing's width")
		if index > 0: _check(row[index].variant != row[index - 1].variant, "Neighbouring stones are different models")
	_check(variants.size() >= 3 and tones.size() >= 2, "The stones differ in model and tone")
	_check(str(row) == str(HopRow.plan(7.0, 1.34, 5555)), "The same crossing draws the same stones")
	_check(str(row) != str(HopRow.plan(7.0, 1.34, 5556)), "Another crossing draws others")
	for stone: Dictionary in HopRow.plan(1.2, 1.0, 9, 36, true): _check(is_equal_approx(float(stone.depth), float(stone.width)), "A column is as deep as it is wide")

func _deck() -> void:
	for across_x: bool in [true, false]:
		var deck := Node3D.new()
		deck.position = Vector3(5, 0, 2)
		root.add_child(deck)
		Deck.lay("stones", deck, 7.0 if across_x else 1.34, 1.34 if across_x else 7.0, across_x, -3.5, 3.5, 0.9, 0.0, 4242)
		var marked := 0
		for child: Node in deck.get_children():
			if child.has_meta(StoneHops.META):
				marked += 1
				var n := child as Node3D
				_check(absf(n.position.x if across_x else n.position.z) < 3.5, "A stone stands on the span")
				_check(n.find_children("*", "MeshInstance3D", true, false).size() >= 2, "A stone is a model of slots")
		_check(marked >= 5, "The stone deck marks each stone for the hop")
		var hops := StoneHops.new()
		hops.add_row(deck, across_x, -3.5, 3.5)
		_check(hops.active() and hops.rows[0].spots.size() == marked + 2, "The row is the stones and both banks")
		deck.queue_free()

## The falls' pool stones: what the world draws is what the core keeps pips to.
func _same_as_core() -> void:
	var level := Falls.definition()
	var rows := HopPath.rows_for(level, "the-falls-hop-row")
	for row: Dictionary in rows:
		var rect: Array = row.rect
		var axis := int(row.axis)
		var length := float(int(rect[axis + 2]) - int(rect[axis])) * 0.01
		var span := float(int(rect[2 - axis + 1]) - int(rect[1 - axis])) * 0.01
		var drawn := HopRow.plan(length, span, HopPath.seed_of(rect))
		_check(drawn.size() == row.stones.size(), "%s: the world draws the core's stones" % row.id)
		for index in range(drawn.size()):
			var low := int(rect[axis]) + roundi((float(drawn[index].along) - float(drawn[index].width) * 0.5) * 100.0)
			var high := int(rect[axis]) + roundi((float(drawn[index].along) + float(drawn[index].width) * 0.5) * 100.0)
			_check(absi(low - int(row.stones[index][0])) <= 1 and absi(high - int(row.stones[index][1])) <= 1, "%s: a drawn stone top is exactly a stone a pip rests on" % row.id)

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
