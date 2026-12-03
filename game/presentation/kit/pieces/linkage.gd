extends RefCounted
## World kit: a physical link from a control to a crossing it works, in place of
## a pipe (kit/control_links.gd). Where a control stands a few metres from its
## crossing, the real thing joining them is drawn: a chain lying along the floor
## ("chain"), a rope held a little off it, sagging between its ends ("rope"), or
## a rod in two timber guides ("rod"), ending in an iron staple on the crossing.
## The descriptor's "linkages" ({control id: style}) names the controls that get
## one; kit/new_pieces.gd lays a run to every crossing such a control's gates
## name that is within MAX_RUN, and reports each pair as shown (shown_links), so
## ControlLinks draws no pipe for it. A link never moves: the control's own
## piece (a winch's coil, a bolt) shows the pull.
## Presentation only: nothing here feeds the simulation.
const Parts = preload("res://presentation/kit/pieces/parts.gd")

const STYLES := ["chain", "rope", "rod"]
## The longest run laid (m); a farther pair keeps its pipe.
const MAX_RUN := 4.0
## How far over the floor each style runs, and how far a rope sags (a share of its run).
const LIFT := {"chain": 0.03, "rope": 0.34, "rod": 0.12}
const SAG := 0.07
const ROPE := Color("c9b48a")
const ROPE_WIDTH := 0.034
const CHAIN_WIDTH := 0.04
## A chain's links: each this long with a gap between.
const LINK := 0.085
const LINK_GAP := 0.035
const ROD_WIDTH := 0.04
## Where a run ends at a crossing: a staple this tall.
const STAPLE := 0.22

## Whether `style` is a link style.
static func is_style(style: String) -> bool:
	return style in STYLES

## Lays a run of `style` from `from` to `to` (parent space, floor points) under
## `parent`: its ends meet the floor at both, rising to the style's height
## between. Returns the node holding it.
static func build(style: String, from: Vector3, to: Vector3, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Linkage_" + style
	parent.add_child(root)
	var lift: float = LIFT[style]
	var a := from + Vector3(0, lift if style != "chain" else 0.05, 0)
	var b := to + Vector3(0, lift, 0)
	var length := a.distance_to(b)
	if length < 0.05: return root
	match style:
		"rod": _rod(from, to, a, b, root)
		"chain": _chain(a, b, root)
		_: _rope(a, b, root)
	_staple(to, lift, root)
	return root

static func _rod(from: Vector3, to: Vector3, a: Vector3, b: Vector3, root: Node3D) -> void:
	_bar(a, b, ROD_WIDTH, Parts.IRON_LIGHT, root)
	# Two timber guides the rod lies in, a third each way along it.
	for share: float in [0.33, 0.67]:
		var floor_at := from.lerp(to, share)
		var rod_y := lerpf(a.y, b.y, share)
		var tall := rod_y - floor_at.y
		Parts.box(Vector3(0.07, tall, 0.07), Parts.TIMBER, floor_at + Vector3(0, tall * 0.5 - 0.02, 0), root)
	Parts.ball(0.05, Parts.BRASS, a, root)

static func _chain(a: Vector3, b: Vector3, root: Node3D) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var count := maxi(1, int(floor(length / (LINK + LINK_GAP))))
	for index in range(count):
		var at := a + along * ((float(index) + 0.5) * length / float(count))
		var link := Parts.box(Vector3(CHAIN_WIDTH if index % 2 == 0 else CHAIN_WIDTH * 0.55, CHAIN_WIDTH * 0.55 if index % 2 == 0 else CHAIN_WIDTH, LINK), Parts.IRON if index % 2 == 0 else Parts.IRON_LIGHT, at, root)
		link.basis = Basis.looking_at(along, Vector3.UP) * link.basis

static func _rope(a: Vector3, b: Vector3, root: Node3D) -> void:
	var length := a.distance_to(b)
	var steps := clampi(int(ceil(length / 0.45)), 3, 14)
	var previous := a
	for index in range(1, steps + 1):
		var s := float(index) / float(steps)
		var at := a.lerp(b, s) - Vector3(0, SAG * length * 4.0 * s * (1.0 - s), 0)
		_bar(previous, at, ROPE_WIDTH, ROPE, root)
		previous = at

## The iron staple a run ends in at the crossing, standing on the floor.
static func _staple(at: Vector3, lift: float, root: Node3D) -> void:
	Parts.box(Vector3(0.06, STAPLE, 0.06), Parts.IRON, at + Vector3(0, STAPLE * 0.5, 0), root)
	Parts.ball(0.055, Parts.BRASS, at + Vector3(0, maxf(lift, 0.05), 0), root)

static func _bar(a: Vector3, b: Vector3, width: float, color: Color, parent: Node3D) -> MeshInstance3D:
	if absf((b - a).normalized().y) > 0.99: return Parts.box(Vector3(width, a.distance_to(b), width), color, (a + b) / 2.0, parent)
	return Parts.Primitives.bar_between(a, b, width, Parts.Primitives.shared_material(color), parent)
