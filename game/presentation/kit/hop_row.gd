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
## The looks a hop row can take, named by the row's kind in the level's data ("hop": "log", read by
## core/physical/hop_path.gd for the row's size too, so what is drawn is what the pip stands on): each a
## Blender model with four variants (tools/blender/models/hop_stones.py, hop_logs.py), the colours of
## its slots, the slots that take a tone (`toned`), the slot a
## column under it is drawn in (`foot`) and how deep (m) the model's own foot reaches under its top; a
## `moving` look is one mesh with its slot colours on its vertices (kit/models.gd moving: one draw call a
## log, however many slots), for rows whose decks sink and rise whole and so cannot fold into the scenery.
const LOOKS := {
	"stone": {"model": "res://assets/models/hop_stones.glb", "variants": ["hop_stone_a", "hop_stone_b", "hop_stone_c", "hop_stone_d"],
		"colors": {"stone": Color("9a9890"), "stone_dark": Color("6f746f"), "moss": Color("6f8f5a"), "pebble": Color("b9b5a8")},
		"toned": ["stone", "stone_dark"], "foot": "stone_dark", "foot_depth": 0.64},
	"log": {"model": "res://assets/models/hop_logs.glb", "variants": ["hop_log_a", "hop_log_b", "hop_log_c", "hop_log_d"],
		"colors": {"bark": Color("735740"), "bark_dark": Color("4c3b2d"), "cut": Color("c4a070"), "ring": Color("876646"), "moss": Color("6f8f5a")},
		"toned": ["bark", "bark_dark", "cut", "ring"], "foot": "bark", "foot_depth": 0.76, "foot_radius": 0.45, "moving": true},
}
const DEFAULT_LOOK := "stone"
## Three tones a stone's top and sides take (lighter, plain, darker).
const TONES := [0.06, 0.0, -0.06]

## The stones of the hop crossing `rect_cm` (its rect, as the simulation has it) laid along x when
## `across_x`, in a deck whose middle stands at `origin` m along that axis: each {"along" (m from the
## deck's middle, its middle), "width", "depth", "variant", "tone"}, `span` m deep. The places are the
## core's own (HopPath.layout over the whole crossing, its seed), so a drawn stone top is exactly where
## the simulation lets a pip rest, wherever the world puts its deck. `kind` the row's look and size (stone or log; HopPath.base_of);
## `round_stones` draws every stone as wide as it is deep (a column).
static func plan(rect_cm: Array, across_x: bool, origin: float, span: float, kind: String = DEFAULT_LOOK, round_stones := false) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var axis := 0 if across_x else 1
	var seed := HopPath.seed_of(rect_cm)
	var stones := HopPath.layout_of(int(rect_cm[axis]), int(rect_cm[axis + 2]), seed, kind)
	var last := -1
	for index in range(stones.size()):
		var low: int = stones[index][0]
		var high: int = stones[index][1]
		var variant := HopPath.look(seed, index + 1000) % HopPath.VARIANTS
		if variant == last: variant = (variant + 1) % HopPath.VARIANTS
		last = variant
		var width := float(high - low) * 0.01
		found.append({"along": float(low + high) * 0.005 - origin, "width": width, "depth": width if round_stones else span, "variant": variant, "tone": HopPath.look(seed, index + 2000) % TONES.size()})
	return found

## The look `name` names, the stone's when it names none.
static func look_of(name: String) -> Dictionary:
	return LOOKS.get(name, LOOKS[DEFAULT_LOOK])

## The model variant of a stone (a part name) in `look`.
static func part(stone: Dictionary, look: String = DEFAULT_LOOK) -> String:
	return look_of(look).variants[int(stone.variant)]

## The slot colours of a stone in `look`: its toned slots lighter or darker by the stone's tone.
static func colors(stone: Dictionary, look: String = DEFAULT_LOOK) -> Dictionary:
	var found: Dictionary = {}
	var spec := look_of(look)
	for slot: String in spec.colors: found[slot] = tint(spec.colors[slot], stone) if slot in spec.toned else spec.colors[slot]
	return found

## A stone's tone: `color` lighter or darker by one of TONES.
static func tint(color: Color, stone: Dictionary) -> Color:
	var step: float = TONES[int(stone.tone)]
	return color.lightened(step) if step >= 0.0 else color.darkened(-step)
