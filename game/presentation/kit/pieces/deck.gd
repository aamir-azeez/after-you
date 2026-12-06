extends RefCounted
## World kit: a crossing's deck in one of the new pieces' styles
## (content/dressing/prop_styles.gd "deck"; content/dressing/piece_styles.gd
## picks which, by the crossing's id). "plank" is the world's own deck
## (light_world._lay_deck); these are laid into the same deck node, which
## the world shows while the crossing is open and hides while it is shut, so
## the open deck is the visible cause either way:
##
##   "rope": a rope bridge (rules 20's crank_bridge block). Thin slats that sag
##       a little in the middle on two foot ropes, a rope handrail each side on
##       posts at both ends. Let out (shut), it hangs slack between the posts
##       (rope_ends()), as every held crossing's deck does
##       (kit/pieces/taut_bridge.gd), and is pulled taut as it opens.
##   "ladder": a plank crossing that needs both hands (a leap). The shared
##       ladder piece (kit/pieces/ladder.gd) laid flat across the gap, its top
##       at the walk, so it reads like every other both-hands crossing. It is
##       picked for a "hands" plank bridge by a chapter pin (piece_styles
##       {crossing id: "ladder"}), so a level writes one line.
##   "falls_path": the path behind a waterfall (falls_path). Wet flagstones
##       with a mossy lip, laid while the water gate holds the falls back;
##       while the falls run, their water pours over it off a rock lip
##       (kit/pieces/falls_curtain.gd), so the closed path shows why.
##   "stones": sinking stones (sinking_stones). Flat stones, each its own
##       shape (kit/hop_row.gd), laid across the gap a small hop apart with water between them. Under
##       water (shut) they are gone.
## Every part stays inside the crossing's rectangle and at or under its walk,
## except the handrails, which stand on its long edges.
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const HopRow = preload("res://presentation/kit/hop_row.gd")
const Models = preload("res://presentation/kit/models.gd")
const Ladder = preload("res://presentation/kit/pieces/ladder.gd")
const STYLES := ["rope", "stones", "falls_path", "ladder"]
const ROPE := Color("c9b48a")
const SLAT := Color("a98a64")
const SAG := 0.05
const RAIL_HEIGHT := 0.5
## How far past a slat's end a foot rope's middle runs (m).
const FOOT_ROPE_OUT := 0.016
## The slats span this share of the crossing's width.
const SLAT_SHARE := 0.86
const FLAG := Color("8a8f8a")
const MOSS := Color("6f8f5a")
## How far a stone reaches down from its top (m) when its world gives no
## other (a water world builds each to its bed, water_world.gd stone_drop).
const STONE_DROP := 0.53

## Lays `style` into `deck` (a crossing `width` by `depth` m, along x when
## `across_x`), over its open span `low`..`high` (deck-local m along it); a
## "stones" stone reaches `drop` down from its top, `rect_cm` the crossing's rect as the simulation has it
## (its stones stand where core/physical/hop_path.gd puts them, `deck` at the crossing's place), drawn
## in the `hop` look, the row's kind in the level's data (stones or logs, kit/hop_row.gd LOOKS).
static func lay(style: String, deck: Node3D, width: float, depth: float, across_x: bool, low: float, high: float, drop: float = STONE_DROP, bank: float = 0.0, rect_cm: Array = [], hop := HopRow.DEFAULT_LOOK) -> void:
	var length := high - low
	var middle := (low + high) * 0.5
	var span := depth if across_x else width
	match style:
		"rope":
			# The slats lie over the open gap only: a bank's drawn top (`bank` m past the ends, a
			# floor's top the slats would cross within a millimetre of) is left bare; the ropes and
			# posts still reach the ends.
			var run := maxf(length - 2.0 * bank, 0.12)
			var count := maxi(6, roundi(run / 0.12))
			for index in range(count):
				var along := middle + (-0.5 + (float(index) + 0.5) / float(count)) * run
				var sag := -SAG * (1.0 - pow((along - middle) / maxf(run * 0.5, 0.01), 2.0))
				var size := Vector3(run / float(count) - 0.025, 0.035, span * SLAT_SHARE) if across_x else Vector3(span * SLAT_SHARE, 0.035, run / float(count) - 0.025)
				Parts.box(size, SLAT.darkened(0.06 * float(index % 2)), _on(across_x, along, sag - 0.02, 0.0), deck)
			# The posts stand for good (rope_ends()).
			for side: int in [-1, 1]:
				var edge := float(side) * (span * 0.5 - 0.03)
				Parts.box(_along(across_x, length, 0.025), ROPE, _on(across_x, middle, RAIL_HEIGHT - SAG, edge), deck)
				# The foot rope runs just outside the slats' ends, so no face of
				# it lies on a slat's.
				Parts.box(_along(across_x, length, 0.02), ROPE, _on(across_x, middle, -0.04 - SAG * 0.5, float(side) * (span * 0.43 + FOOT_ROPE_OUT)), deck)
		"ladder":
			# The ladder lies in the deck's own frame (its centre at the deck's middle, along x
			# when `across_x`), its rails just under the walk, as long as the open gap and as wide as the crossing.
			var rect := Rect2(Vector2(low, -span * 0.5), Vector2(length, span)) if across_x else Rect2(Vector2(-span * 0.5, low), Vector2(span, length))
			Ladder.build(rect, -Ladder.LAID_DROP, -Ladder.LAID_DROP, across_x, true, deck, 0.0, true)
		"falls_path":
			var count := maxi(2, roundi(length / 0.4))
			for index in range(count):
				var along := low + (float(index) + 0.5) * length / float(count)
				# A centimetre short of each side: the path is drawn as wide as
				# the pip reaches (kit/walk_reach.gd).
				var size := Vector3(length / float(count) - 0.03, 0.08, span - 0.02) if across_x else Vector3(span - 0.02, 0.08, length / float(count) - 0.03)
				Parts.box(size, FLAG.darkened(0.08 * float(index % 2)), _on(across_x, along, -0.04, 0.0), deck)
			Parts.box(_along(across_x, length, 0.05, 0.04), MOSS, _on(across_x, middle, -0.015, span * 0.5 - 0.025), deck)
		"stones":
			# A row of hop landings (kit/hop_row.gd): the core's own places, each stone filling the
			# crossing's width, each its own Blender variant and tone, in the row's own look (stones or logs).
			var look := HopRow.look_of(hop)
			var row := HopRow.plan(rect_cm, across_x, deck.position.x if across_x else deck.position.z, span, hop)
			for index in range(row.size()):
				var stone: Dictionary = row[index]
				var along := float(stone.along)
				var holder := Node3D.new()
				holder.name = "HopStone%d" % index
				holder.position = _on(across_x, along, 0.0, 0.0)
				# The model is a metre square, its x along the row.
				holder.rotation.y = 0.0 if across_x else PI * 0.5
				holder.scale = Vector3(float(stone.width), 1.0, float(stone.depth))
				deck.add_child(holder)
				var colors := HopRow.colors(stone, hop)
				if look.get("moving", false): Models.moving(look.model, HopRow.part(stone, hop), colors, holder)
				else: Models.still(look.model, HopRow.part(stone, hop), colors, holder)
				# Under the model's own foot, down to the water's bed.
				if drop > look.foot_depth + 0.02:
					if look.has("foot_radius"):
						# A round column of the model's own radius, in the stone's own stretch (the model's foot ends with that
						# radius), so the log runs straight from its top to the bed with no step at the water.
						var round_foot: float = look.foot_radius
						# Turned a quarter so its corners stand where the model's own do (its x reaches full, its z a hair short).
						var column := Parts.disc(round_foot, drop - look.foot_depth, colors[look.foot], Vector3(0.0, -(look.foot_depth + drop) * 0.5, 0.0), holder, round_foot, 14)
						column.rotation.y = PI * 0.5
					else:
						var foot := minf(float(stone.width), float(stone.depth)) * 0.4
						Parts.disc(foot, drop - look.foot_depth, colors[look.foot], _on(across_x, along, -(look.foot_depth + drop) * 0.5, 0.0), deck, foot * 0.9, 8)

## A "rope" crossing's end posts, standing open or shut, under `parent` at
## the deck's own `place`, in the deck's terms (lay()); its deck hangs slack
## between them while it is shut (kit/pieces/taut_bridge.gd).
static func rope_ends(parent: Node3D, place: Vector3, width: float, depth: float, across_x: bool, low: float, high: float) -> Node3D:
	var span := depth if across_x else width
	var ends := Node3D.new()
	ends.name = "RopeEnds"
	ends.position = place
	parent.add_child(ends)
	for side: int in [-1, 1]:
		var edge := float(side) * (span * 0.5 - 0.03)
		for end: float in [low, high]: Parts.box(Vector3(0.05, RAIL_HEIGHT + 0.1, 0.05), Parts.TIMBER_DARK, _on(across_x, end, RAIL_HEIGHT * 0.5 - 0.05, edge), ends)
	return ends

static func _on(across_x: bool, along: float, y: float, side: float) -> Vector3:
	return Vector3(along, y, side) if across_x else Vector3(side, y, along)

static func _along(across_x: bool, length: float, thick: float, tall: float = -1.0) -> Vector3:
	var height := thick if tall < 0.0 else tall
	return Vector3(length, height, thick) if across_x else Vector3(thick, height, length)
