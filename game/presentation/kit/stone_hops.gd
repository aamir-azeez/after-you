extends RefCounted
## World kit: the cute hop a pip's body does from one stepping stone (or log)
## to the next. Presentation only: the simulation, the pip's position, its
## recording and every fingerprint stay as they are. The one shared path for
## every world and every level (zero per-level code), driven by the piece
## type: a deck that lays hop landings (kit/pieces/deck.gd "stones", Tide's
## stepping stones) marks each with `mark()`, the lighthouse world's
## `_build_bridge` collects a crossing's landings with `add_row()`, and the
## world gives each pip's drawn position to `lift()` every frame.
##
## The lift is a function of where the pip is drawn, never of time: over a
## landing's middle it is 0, between two landings it is an arc (height * sin
## of the way across), so live play, a replay and fast-forward draw the same
## hop at the same spots. SpiritVisual.hop_lift lays it on the body; Reduce
## motion draws none.
const META := &"hop"
## A pip takes off and lands this share of the way from a landing's middle to
## its rim, so a close row of stones is a row of little bounces.
const TAKE_OFF := 0.5
## Piece type -> its hop: the arc's `height` (m) and how far to either side of
## the line between two landings (`reach`, m) a pip still hops. A new hopping
## piece (a floating log, a lily pad) adds one row and marks its landings.
const TYPES := {
	"stone": {"height": 0.16, "reach": 0.4},
	"log": {"height": 0.12, "reach": 0.4},
}

## [{"kind", "spots": [{"at": Vector2, "radius": float}]}], one per crossing,
## its spots in order along it, in the world's metres on the ground plane.
var rows: Array = []

## Marks `node` as a landing of piece type `kind`, `radius` m wide.
static func mark(node: Node3D, kind: String, radius: float) -> void:
	node.set_meta(META, {"kind": kind, "radius": radius})

func clear() -> void:
	rows.clear()

## Whether any crossing laid a landing: a world without any does no work.
func active() -> bool:
	return not rows.is_empty()

## Collects the landings marked under `deck` (at the deck's own place) and
## the banks at its ends: the span `low`..`high` m along it (`across_x`),
## where a pip steps on from the floor and off again. A deck with fewer than
## one landing adds nothing.
func add_row(deck: Node3D, across_x: bool, low: float, high: float) -> void:
	var spots: Array = []
	var kind := ""
	for child: Node in deck.get_children():
		if not child.has_meta(META) or not child is Node3D: continue
		var info: Dictionary = child.get_meta(META)
		if not TYPES.has(info.kind): continue
		kind = str(info.kind)
		spots.append({"at": Vector2(deck.position.x + child.position.x, deck.position.z + child.position.z), "radius": float(info.radius)})
	if spots.is_empty(): return
	var axis := Vector2(1, 0) if across_x else Vector2(0, 1)
	var origin := Vector2(deck.position.x, deck.position.z)
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.at - origin).dot(axis) < (b.at - origin).dot(axis))
	spots.push_front({"at": origin + axis * low, "radius": 0.0})
	spots.push_back({"at": origin + axis * high, "radius": 0.0})
	rows.append({"kind": kind, "spots": spots})

## How high a pip drawn at `at` (the ground plane, the world's metres) lifts:
## the highest arc over every gap it is crossing, else 0.
func lift(at: Vector2) -> float:
	var best := 0.0
	for row: Dictionary in rows:
		var spots: Array = row.spots
		var type: Dictionary = TYPES[row.kind]
		for index in range(spots.size() - 1):
			best = maxf(best, _arc(at, spots[index], spots[index + 1], float(type.height), float(type.reach)))
	return best

static func _arc(at: Vector2, from: Dictionary, to: Dictionary, height: float, reach: float) -> float:
	var line: Vector2 = (to.at as Vector2) - (from.at as Vector2)
	var length := line.length()
	var start: float = float(from.radius) * TAKE_OFF
	var end: float = length - float(to.radius) * TAKE_OFF
	if length < 0.001 or end <= start: return 0.0
	var offset: Vector2 = at - (from.at as Vector2)
	var along: float = offset.dot(line / length)
	if along <= start or along >= end: return 0.0
	if absf(offset.cross(line / length)) > reach: return 0.0
	return height * sin(PI * (along - start) / (end - start))
