extends RefCounted
## World kit: how a row of hop landings (stepping stones; the core's hop path,
## core/physical/hop_path.gd, decides where they stand and where a pip may rest)
## is drawn. The one shared path for every hop piece in every level: a deck that
## lays stones (kit/pieces/deck.gd "stones", tide_world's "stones") asks plan()
## and draws what it returns, so no level carries numbers of its own.
##
## - Places: HopPath.layout, whole centimetres, the same numbers the simulation
##   keeps pips to: a stone's top is exactly where a pip may stand. Each stone
##   fills the crossing's width.
## - Variety: width (HopPath), the model variant and its tone, all from the
##   crossing's seed and the stone's number, so they are the same on every
##   device, in every replay and every rebuild.
## - Walk: every stone's top is at the deck's height.
const HopPath = preload("res://core/physical/hop_path.gd")
## The field a crossing marks itself a hop row with (core/physical/hop_path.gd).
const KIND := HopPath.KIND
const MODEL := "res://assets/models/hop_stones.glb"
const VARIANTS := ["hop_stone_a", "hop_stone_b", "hop_stone_c", "hop_stone_d"]
## Looks: the model's slots (a style or theme may pass its own).
const LOOK := {"stone": Color("9a9890"), "stone_dark": Color("6f746f"), "moss": Color("6f8f5a"), "pebble": Color("b9b5a8")}
## Three tones a stone's top and sides take (lighter, plain, darker).
const TONES := [0.06, 0.0, -0.06]

## The stones of the hop crossing `rect_cm` (its rect, as the simulation has it) laid along x when
## `across_x`, in a deck whose middle stands at `origin` m along that axis: each {"along" (m from the
## deck's middle, its middle), "width", "depth", "variant", "tone"}, `span` m deep. The places are the
## core's own (HopPath.layout over the whole crossing, its seed), so a drawn stone top is exactly where
## the simulation lets a pip rest, wherever the world puts its deck. `base_cm` a stone's usual width;
## `round_stones` draws every stone as wide as it is deep (a column).
static func plan(rect_cm: Array, across_x: bool, origin: float, span: float, base_cm: int = HopPath.BASE_CM, round_stones := false) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var axis := 0 if across_x else 1
	var seed := HopPath.seed_of(rect_cm)
	var stones := HopPath.layout(int(rect_cm[axis]), int(rect_cm[axis + 2]), seed, base_cm)
	var last := -1
	for index in range(stones.size()):
		var low: int = stones[index][0]
		var high: int = stones[index][1]
		var variant := HopPath.look(seed, index + 1000) % VARIANTS.size()
		if variant == last: variant = (variant + 1) % VARIANTS.size()
		last = variant
		var width := float(high - low) * 0.01
		found.append({"along": float(low + high) * 0.005 - origin, "width": width, "depth": width if round_stones else span, "variant": variant, "tone": HopPath.look(seed, index + 2000) % TONES.size()})
	return found

## The model variant of a stone (a part name).
static func part(stone: Dictionary) -> String:
	return VARIANTS[int(stone.variant)]

## A stone's tone: `color` lighter or darker by one of TONES.
static func tint(color: Color, stone: Dictionary) -> Color:
	var step: float = TONES[int(stone.tone)]
	return color.lightened(step) if step >= 0.0 else color.darkened(-step)
