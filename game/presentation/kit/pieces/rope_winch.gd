extends "res://presentation/kit/pieces/piece.gd"
## World kit: a rope bridge's winch, on the Home-side end posts the bridge's own
## ropes are made fast to (deck.gd rope_ends): a drum on each side, in line with
## that side's rope and held between the end post and a post of its own behind
## it, wound with rope and turned by a spoke. The ropes run from the drums onto
## the bridge, so the drums turning is the bridge being pulled taut.
##   var winch := RopeWinch.build(bridge, width)
##   winch.wind(taut.progress())    # each frame, 0 slack to 1 taut
## Presentation only. Its drums are its moving parts (the static fold keeps them
## whole); the posts and the wound rope fold as usual.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
## How far behind the end posts the winch's own posts stand (m), and the drum's
## radius, its coil of rope's, and the coil's length.
const LENGTH := 0.34
const DRUM := 0.05
const COIL := 0.065
const COIL_LONG := 0.16
## How many turns the drums make while the bridge pulls taut.
const TURNS := 1.5
var _drums: Array[Node3D] = []

## A winch for the end posts at `at` (bridge-frame metres along the bridge, the
## winch behind them, toward -x) of a bridge `width` across, under `parent`.
static func build(parent: Node3D, width: float, at: float = 0.0) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/rope_winch.gd").new()
	piece._make(parent, width, at)
	return piece

func _make(parent: Node3D, width: float, at: float) -> void:
	style = "rope_winch"
	_root("RopeWinch", Vector3(at, 0, 0), parent)
	anchor = root
	for side: int in [-1, 1]:
		var edge := float(side) * Deck.rail_side(width)
		Parts.box(Vector3(0.05, Deck.RAIL_HEIGHT + 0.1, 0.05), Parts.TIMBER_DARK, Vector3(-LENGTH, Deck.RAIL_HEIGHT * 0.5 - 0.05, edge), root)
		# In line with the rope (its height), ends inside the two posts.
		var drum := Node3D.new()
		drum.position = Vector3(-LENGTH * 0.5, Deck.RAIL_HEIGHT, edge)
		root.add_child(drum)
		Parts.rod(DRUM, LENGTH, Parts.TIMBER, Vector3.ZERO, drum)
		Parts.rod(COIL, COIL_LONG, Deck.ROPE, Vector3(LENGTH * 0.12, 0, 0), drum)
		Parts.box(Vector3(0.03, 0.17, 0.03), Parts.CREAM, Vector3(-LENGTH * 0.34, 0, 0), drum)
		_drums.append(drum)

## Turns the drums to `share` (0 to 1) of their way round.
func wind(share: float) -> void:
	for drum: Node3D in _drums: drum.rotation.x = clampf(share, 0.0, 1.0) * TURNS * TAU

func moving_parts() -> Array[Node3D]:
	return _drums.duplicate()
