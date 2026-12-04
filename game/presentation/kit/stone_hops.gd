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
## its rim: the rim itself, because a pip rests anywhere on a stone's top
## (core/physical/hop_path.gd) and is only ever in the air over a gap.
const TAKE_OFF := 1.0
## A pip crouches to take off over this last stretch (m) of a landing before
## each gap and takes the same stretch on landing, so a resting pip (which
## never moves) and a pip in the air never crouch, and chained hops read as
## crouch, spring, land.
const CROUCH_ZONE := 0.10
## Piece type -> its hop: the arc's `height` (m) and how far to either side of
## the line between two landings (`reach`, m) a pip still hops. A new hopping
## piece (a floating log, a lily pad) adds one row and marks its landings.
const TYPES := {
	"stone": {"height": 0.30, "reach": 0.4},
	"log": {"height": 0.24, "reach": 0.4},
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
	return _sample(at).x

## Sets `actor`'s hop (SpiritVisual.hop_lift, hop_crouch, hop_kind) from where it
## is drawn and, the frame its feet come back to a landing, tells it so
## (hop_landed). Position only, so live play, replays and endings draw it alike.
func apply(actor: Object, at: Vector2) -> void:
	var now := _sample(at) if not rows.is_empty() else Vector3.ZERO
	var was: float = actor.hop_lift
	actor.hop_lift = now.x
	actor.hop_crouch = now.y if now.x <= 0.0 else 0.0
	if now.x > 0.0: actor.hop_kind = str(rows[int(now.z)].kind)
	elif was > 0.0: actor.hop_landed.emit(actor.hop_kind)

## Test probe: (lift, crouch) at `at` without touching a pip.
func apply_probe(at: Vector2) -> Vector2:
	var found := _sample(at)
	return Vector2(found.x, found.y if found.x <= 0.0 else 0.0)

## (lift m, crouch 0 to 1, index of the row it is on) for a pip drawn at `at`.
func _sample(at: Vector2) -> Vector3:
	var best := Vector3.ZERO
	for row_index in range(rows.size()):
		var row: Dictionary = rows[row_index]
		var spots: Array = row.spots
		var type: Dictionary = TYPES[row.kind]
		for index in range(spots.size() - 1):
			var arc := _arc(at, spots[index], spots[index + 1], float(type.height), float(type.reach), CROUCH_ZONE)
			if arc.x > best.x or (best.x <= 0.0 and arc.y > best.y): best = Vector3(arc.x, arc.y, row_index)
	return best

## (lift, crouch) over the gap between landings `from` and `to`. Crouch is 1 at a rim
## and eases to 0 over `zone` m back along the landing.
static func _arc(at: Vector2, from: Dictionary, to: Dictionary, height: float, reach: float, zone: float) -> Vector2:
	var line: Vector2 = (to.at as Vector2) - (from.at as Vector2)
	var length := line.length()
	var start: float = float(from.radius) * TAKE_OFF
	var end: float = length - float(to.radius) * TAKE_OFF
	if length < 0.001 or end <= start: return Vector2.ZERO
	var offset: Vector2 = at - (from.at as Vector2)
	var along: float = offset.dot(line / length)
	if absf(offset.cross(line / length)) > reach: return Vector2.ZERO
	if along <= start: return Vector2(0.0, clampf(1.0 - (start - along) / zone, 0.0, 1.0) if along > start - zone else 0.0)
	if along >= end: return Vector2(0.0, clampf(1.0 - (along - end) / zone, 0.0, 1.0) if along < end + zone else 0.0)
	return Vector2(height * sin(PI * (along - start) / (end - start)), 0.0)
