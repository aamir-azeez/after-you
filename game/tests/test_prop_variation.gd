extends SceneTree
## Repeated dressing props vary a little (kit/props.gd vary, used by kit rows
## and placement.gd edge rows): each prop of a row gets its own seeded size,
## turn and slip within the gentle limits, the same on every build, a row that
## says "vary": false stays exactly as written, and a row of pots gets
## distinct clay and bloom colours, built the same every time.
const Props = preload("res://presentation/kit/props.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _row(extra: Dictionary = {}) -> Dictionary:
	var row := {"kind": "row", "of": {"kind": "pot", "size": 1.0}, "from": [0, 0], "to": [700, 0], "count": 8, "surface": "deck"}
	row.merge(extra, true)
	return row

func _run() -> void:
	var first := Props.expand([_row()])
	var again := Props.expand([_row()])
	_check(first.size() == 8, "the row expands to its count")
	_check(JSON.stringify(first) == JSON.stringify(again), "a row varies the same on every build")
	var sizes := {}
	var turns := {}
	var tints := {}
	var blooms := {}
	for item: Dictionary in first:
		var size := float(item.get("size", 1.0))
		_check(size >= 0.92 - 0.001 and size <= 1.08 + 0.001, "size stays within 8%%: %f" % size)
		var rot := float(item.get("rot", 0))
		_check(absf(rot) <= 12.0, "turn stays within 12 degrees: %f" % rot)
		_check(absf(float(item.at[1])) <= 2.0 + 0.5, "slip across the row stays small")
		sizes[snappedf(size, 0.001)] = true
		turns[rot] = true
		var root := Node3D.new()
		Props.build(item, root, 0.0, false)
		var look := _look(root)
		tints[look[0]] = true
		blooms[look[1]] = true
		root.free()
	_check(sizes.size() >= 5, "sizes differ along the row: %d distinct" % sizes.size())
	_check(turns.size() >= 4, "turns differ along the row: %d distinct" % turns.size())
	_check(tints.size() >= 2, "pot clay differs along the row: %d distinct" % tints.size())
	_check(blooms.size() >= 2, "bloom colours differ along the row: %d distinct" % blooms.size())
	var plain := Props.expand([_row({"vary": false})])
	for item: Dictionary in plain:
		_check(not item.has("rot") and float(item.get("size", 1.0)) == 1.0, "a row that says vary false stays as written")
	var single := Props.expand([_row({"count": 1})])
	_check(not single[0].has("rot"), "a single prop is left as written")
	print("PROP VARIATION: %d failures" % failures)
	quit(1 if failures else 0)

## The pot's clay and bloom colours, from its built leaves.
func _look(root: Node3D) -> Array:
	var clay := Color.BLACK
	var bloom := Color.BLACK
	for part: Node in root.find_children("*", "MeshInstance3D", true, false):
		var leaf := part as MeshInstance3D
		var colour := (leaf.material_override as StandardMaterial3D).albedo_color
		if leaf.name == "pot": clay = colour
		if leaf.name == "bloom": bloom = colour
	return [clay.to_html(), bloom.to_html()]
