extends RefCounted
## A public duel's seats as every surface draws them (boards 2 to 6): each
## seat is a still pip (duel_kit.gd pip, so it wears its player's look: your
## own through OwnLook, anyone else's as sent, a stranger's through
## services/duel_model.gd stranger_look) with its name under it.
## The lobby tiles and the duel page build from here, so a seat looks the same everywhere. Everything is still: nothing draws per frame.
const Kit = preload("res://presentation/duels/duel_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const DuelModel = preload("res://services/duel_model.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

## One seat: {you, look} plus `name` (the words under it). A seat that is this
## player's is their own pip. `slot`, where it is drawn in the pair, picks the pip colour.
## With `tap`, the seat is a flat button that calls tap(). Without `named`, no words under it (a lobby tile).
static func seat(held: Dictionary, slot: int, edge: float, tap: Callable = Callable(), font_size: int = 13, named: bool = true, face: StringName = Kit.PipStage.REST_FACE) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(Kit.pip(Vector2(edge * 0.86, edge), Kit.FIRST_PIP if slot % 2 == 0 else Kit.SECOND_PIP, held.get("you", false), held.get("look", {}), face))
	if named:
		var words := Kit.text(str(held.get("name", "")), font_size, UiTokens.CREAM)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Kit.fitted(words, edge, edge + 26.0)
		column.add_child(words)
	if not tap.is_valid(): return column
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = column.get_combined_minimum_size() + Vector2(4, 4)
	button.accessibility_name = str(held.get("name", ""))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state, ThemeRules.rounded(Color(1, 1, 1, 0.06) if state.begins_with("hover") else Color.TRANSPARENT, 10))
	button.add_theme_stylebox_override("focus", ThemeRules.rounded(Color.TRANSPARENT, 10, UiTokens.CREAM))
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(column)
	button.pressed.connect(tap)
	return button

## The order a side's two seats (view_seats) are drawn in (duel_kit.gd pair_order).
static func order(seats: Array) -> Array[int]:
	return Kit.pair_order(1 if seats[1].get("you", false) else 0)

## The small gold PUBLIC tag beside a public duel's title (boards 3 to 5).
static func tag(font_size: int = 14) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "PublicTag"
	var style := ThemeRules.rounded(UiTokens.SOLO, 8)
	ThemeRules.padded(style, 9.0, 1.0)
	box.add_theme_stylebox_override("panel", style)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(Kit.text(PlayerCopy.PUBLIC_TAG, font_size, UiTokens.INK, true))
	return box

## A public duel view's side as seat() draws it: names from services/duel_model.gd seat_name, looks from its looks().
static func view_seats(view: Dictionary, index: int, me: String, name_of: Callable) -> Array:
	var looks := DuelModel.looks(view, index)
	var seats: Array = []
	for slot in range(2):
		var held := DuelModel.seat(view, index, slot)
		var own: bool = held.get("you", false) or view.sides[index].members[slot] == me
		seats.append({"you": own, "name": DuelModel.seat_name(view, index, slot, name_of), "look": looks[slot]})
	return seats
