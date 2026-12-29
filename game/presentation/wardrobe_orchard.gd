extends VBoxContainer
## The Wardrobe's Orchard (Fruits board 4a): what the shop panel shows in place of
## the item grid while the Orchard chip is picked (presentation/wardrobe_page.gd).
## The panel, its All items and Owned tabs, "Every item stays in the shop", the
## chip row (and, off the Orchard tab, the Featured shelf) are the shop's own, drawn by the
## same code in the Orchard's plum (kit/orchard_surface.gd); this holds only the
## Orchard's cards: the items on cream plinths, each on a still pip wearing it
## (kit/pip_avatar.gd), with its name, its tier's tag and its Fruit price (or
## Yours and Wearing); the sprigs as leaf tiles under "Sprigs · 20 each"; and
## each Orchard set's card with the full price struck and the set
## price. The picked card or tile has the ripe ring.
##
## Nothing scrolls sideways: the cards share the width in as few rows as keep each
## at least CARD_LEAST wide, their plinths take the height the page leaves above the
## sprigs and set band, and `fit` is told that height (the page's own scroll view).
## Only where even the least plinths can't fit does the page's one vertical scroll
## take over, in whole rows with the page's fade under it.
##
## A view only: render(model) redraws from the Wardrobe's model
## (presentation/wardrobe_flow.gd); a tap asks through the signals. Cards are
## made again only when what they show changes; a new pick only moves the ring.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const OrchardSurface = preload("res://presentation/kit/orchard_surface.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const InkMesh = preload("res://presentation/kit/ink_mesh.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const Outfit = preload("res://services/outfit.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const ModelWear = preload("res://presentation/pip_wear/model_wear.gd")

const FRUITS := "fruits"
## The plinth's cream and the ring of the picked card.
const PLINTH := Color("f3efdf")
const RIPE := OrchardSurface.PEACH
## The selector's and the set card's dark glass on plum, and the set card's rim.
const GLASS := Color(0.078, 0.031, 0.086, 0.45)
const SET_RIM := Color(0.949, 0.718, 0.612, 0.35)
## An item card is never narrower than this (its name and price still fit) nor wider
## than CARD_MOST; its plinth is at least PLINTH_LEAST tall and at most PLINTH_TALL
## times its width.
static var CARD_LEAST: float = ShopKit.tile(112.0)
static var CARD_MOST: float = ShopKit.tile(220.0)
static var PLINTH_LEAST: float = ShopKit.tile(44.0)
const PLINTH_TALL := 1.5
const CARD_GAP := 10.0
## How far a view reaches past its cards on every side, so the picked card's ring
## (6 out from its plinth) is never clipped.
const RING_ROOM := 8
## The set card's least width; its least height.
const SET_LEAST := 290.0
const SET_HEIGHT := 64.0
## The sprig tile's side: the first of these that lets the cards keep their least plinth (56 is the smallest still thumb-sized).
const TILES := [64.0, 56.0]
const RADIUS := 22

signal item_chosen(id: String)

var _cards: CardGrid
var _band: ShareRow
## The height the page gives this view (its scroll's, less RING_ROOM both sides); 0 until told.
var _view_height := 0.0
var _sprigs: HBoxContainer
var _tile_side: float = TILES[0]
var _each: Label
var _sets: VBoxContainer
var _model: Dictionary = {}
var _key := ""
## The player's Reduce motion setting: with it off, a card whose item moves
## on its own shows it moving (kit/pip_avatar.gd animate_moving).
var reduced := false

func _init() -> void:
	name = "WardrobeOrchard"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_cards = CardGrid.new(CARD_LEAST, CARD_MOST, PLINTH_LEAST)
	_cards.name = "OrchardItems"
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_cards)
	var bottom := ShareRow.new(24)
	_band = bottom
	add_child(bottom)
	resized.connect(_refit)
	var sprig_column := VBoxContainer.new()
	sprig_column.name = "OrchardSprigs"
	sprig_column.add_theme_constant_override("separation", 6)
	sprig_column.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(sprig_column)
	var sprig_title := HBoxContainer.new()
	sprig_title.add_theme_constant_override("separation", 6)
	sprig_title.add_child(ShopKit.text(PlayerCopy.ORCHARD_SPRIGS, 20, OrchardSurface.TEXT, ShopKit.bold_font()))
	_each = ShopKit.text("", 20, OrchardSurface.TEXT_SOFT)
	_each.name = "OrchardSprigsEach"
	sprig_title.add_child(_each)
	sprig_column.add_child(sprig_title)
	_sprigs = HBoxContainer.new()
	_sprigs.name = "OrchardSprigTiles"
	_sprigs.add_theme_constant_override("separation", 15)
	sprig_column.add_child(_sprigs)
	_sets = VBoxContainer.new()
	_sets.name = "OrchardSets"
	_sets.add_theme_constant_override("separation", 10)
	_sets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_sets)

## Tells the view how tall the page's scroll is, so the cards' plinths take what the
## sprigs and set band leave. Called by the page whenever its scroll resizes.
func fit_height(view_height: float) -> void:
	_view_height = view_height
	_refit()

## Whether even the least plinths overflow the view (the page's vertical scroll then works).
func overflows() -> bool:
	return _view_height > 0.0 and get_combined_minimum_size().y > _view_height + 0.5

func _refit() -> void:
	# Sprigs at 64 where the cards still keep their least plinth, else at 56.
	var side: float = TILES.back()
	for candidate: float in TILES:
		_set_tile(candidate)
		if _view_height <= 0.0 or (_plinth_with_band() >= PLINTH_LEAST and (size.x <= 0.0 or _band.get_combined_minimum_size().x <= size.x + 0.5)):
			side = candidate
			break
	_set_tile(side)
	_cards.room = Vector2(size.x, maxf(_view_height - _band.get_combined_minimum_size().y - get_theme_constant("separation"), 0.0) if _view_height > 0.0 else 0.0)
	_cards.update_minimum_size()
	_cards.queue_sort()

## The plinth the cards would get beside the band as it is now (the grid's own plan, so one rule).
func _plinth_with_band() -> float:
	var left := _view_height - _band.get_combined_minimum_size().y - get_theme_constant("separation")
	if left <= 0.0: return -1.0
	_cards.room = Vector2(size.x, left)
	return float(_cards.plan().raw)

## Sets every sprig tile to `side` square.
func _set_tile(side: float) -> void:
	_tile_side = side
	for tile: Node in _sprigs.get_children():
		if tile is Control: (tile as Control).custom_minimum_size = Vector2(side, side)
	_band.update_minimum_size()

## Whether an entry is drawn as a sprig tile (else an item card).
static func is_sprig(entry: Dictionary) -> bool:
	return str(entry.get("tier", "")) == "sprig"

## The tier's word ("Hat"), the card's tag in capitals and the big pip's line.
static func tier_word(tier: String) -> String:
	return str(PlayerCopy.ORCHARD_TIERS.get(tier, ""))

## Redraws from the Wardrobe's model.
func render(model: Dictionary) -> void:
	_model = model
	var owned_only := bool(model.get("owned_only", false))
	var entries: Array = (model.get("items", []) as Array).filter(func(entry: Dictionary) -> bool: return entry.get("currency") == FRUITS and entry.get("slot") != "record" and (not owned_only or bool(entry.get("owned", false))))
	var cards: Array = entries.filter(func(entry: Dictionary) -> bool: return not is_sprig(entry))
	var sprigs: Array = entries.filter(is_sprig)
	var sets: Array = model.get("sets", [])
	var key := var_to_str([cards, sprigs, sets])
	if key != _key:
		_key = key
		_fill(_cards, cards.map(_card))
		_fill(_sprigs, sprigs.map(_tile))
		_fill(_sets, sets.map(_set_card))
		_each.text = _each_line(sprigs)
		(_sprigs.get_parent() as Control).visible = not sprigs.is_empty()
	_restyle()

## "· 20 each" while every sprig sells at one price, else nothing.
static func _each_line(sprigs: Array) -> String:
	var prices := {}
	for entry: Dictionary in sprigs:
		if bool(entry.sold) and not bool(entry.owned): prices[int(entry.price)] = true
	return PlayerCopy.ORCHARD_EACH % PollenMoney.grouped(int(prices.keys()[0])) if prices.size() == 1 else ""

static func _fill(box: Container, made: Array) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for node: Control in made: box.add_child(node)

## A transparent button that shows the ring (its child "OrchardRing") while picked.
func _pickable(id: String, accessible: String, minimum: Vector2) -> Button:
	var button := Button.new()
	button.custom_minimum_size = minimum
	button.toggle_mode = true
	button.accessibility_name = accessible
	button.set_meta("item_id", id)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(func() -> void: item_chosen.emit(id))
	return button

## The picked ring around `around` (a plinth or tile), shown by _restyle.
static func _ring(around: Control, radius: int) -> void:
	var ring := Panel.new()
	ring.name = "OrchardRing"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := ThemeRules.rounded(Color.TRANSPARENT, radius + 6, RIPE)
	style.draw_center = false
	style.set_border_width_all(3)
	style.set_expand_margin_all(6)
	ring.add_theme_stylebox_override("panel", style)
	ring.visible = false
	around.add_child(ring)

static func _plinth(minimum: Vector2, radius: int) -> PanelContainer:
	var plinth := PanelContainer.new()
	plinth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plinth.custom_minimum_size = minimum
	plinth.add_theme_stylebox_override("panel", ThemeRules.rounded(PLINTH, radius))
	return plinth

## An Orchard item: the pip wearing it on its plinth (which takes the card's spare
## height), the name, then the price and the tier's tag.
func _card(entry: Dictionary) -> Control:
	var card := _pickable(str(entry.id), str(entry.name), Vector2.ZERO)
	card.name = "OrchardCard_" + str(entry.id)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(column)
	var plinth := _plinth(Vector2(0, PLINTH_LEAST), 17)
	plinth.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(plinth)
	var pip := PipAvatar.new(reduced, SpiritLook.PEACH, Vector2(48, 58), true)
	pip.place = PipOutfit.WARDROBE
	pip.outfit = Outfit.of(str(entry.id))
	pip.animate_moving = true
	pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plinth.add_child(pip)
	_ring(plinth, 17)
	var label := ShopKit.text(str(entry.name), ShopKit.tile_text(16), OrchardSurface.TEXT, ShopKit.bold_font())
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.name = "OrchardName"
	column.add_child(label)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(foot)
	var price := _price(entry, ShopKit.tile_text(18))
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(price)
	var tag := ShopKit.text(tier_word(str(entry.tier)).to_upper(), ShopKit.tile_text(13), OrchardSurface.TEXT_SOFT, ShopKit.bold_font())
	tag.name = "OrchardTag"
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(tag)
	card.custom_minimum_size = Vector2(CARD_LEAST, 0.0)
	return card

## The price in Fruits, or Yours and Wearing once owned.
static func _price(entry: Dictionary, font_size: int) -> Control:
	if bool(entry.owned):
		var owned := ShopKit.text(PlayerCopy.WARDROBE_WEARING if bool(entry.worn) else PlayerCopy.WARDROBE_OWNED_TAG, font_size - 2, RIPE, ShopKit.bold_font())
		owned.name = "OrchardOwned"
		return owned
	var price := ShopKit.amount(int(entry.price), font_size, RIPE, "", "", FRUITS)
	price.name = "OrchardPrice"
	return price

## A sprig: its leaf, in its own colour, on a small cream tile.
func _tile(entry: Dictionary) -> Control:
	var tile := _pickable(str(entry.id), str(entry.name), Vector2(_tile_side, _tile_side))
	tile.name = "OrchardSprig_" + str(entry.id)
	var plinth := _plinth(Vector2.ZERO, 16)
	plinth.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tile.add_child(plinth)
	var leaf := Leaf.new()
	leaf.id = str(entry.id)
	plinth.add_child(leaf)
	_ring(plinth, 16)
	if bool(entry.owned):
		var mark := ShopKit.text(PlayerCopy.WARDROBE_OWNED_TAG, 11, OrchardSurface.PEACH_INK, ShopKit.bold_font())
		mark.name = "OrchardOwned"
		mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		mark.grow_horizontal = Control.GROW_DIRECTION_BOTH
		mark.grow_vertical = Control.GROW_DIRECTION_BEGIN
		mark.offset_bottom = -3
		tile.add_child(mark)
	return tile

## An Orchard set (every Orchard item): its name, the full price struck and the set price.
func _set_card(entry: Dictionary) -> Control:
	var card := _pickable(str(entry.id), str(entry.name), Vector2(SET_LEAST, SET_HEIGHT))
	card.name = "OrchardSet_" + str(entry.id)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var back := Panel.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := ThemeRules.rounded(GLASS, 17, SET_RIM)
	style.set_border_width_all(2)
	back.add_theme_stylebox_override("panel", style)
	card.add_child(back)
	_ring(back, 17)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: Array in [["left", 19], ["right", 19], ["top", 14], ["bottom", 14]]: margin.add_theme_constant_override("margin_" + side[0], side[1])
	card.add_child(margin)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 2)
	margin.add_child(rows)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	rows.add_child(top)
	var title := ShopKit.text(str(entry.name), 20, OrchardSurface.TEXT, ShopKit.bold_font())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(title)
	if not bool(entry.owned) and int(entry.full) > int(entry.price):
		top.add_child(_struck(PollenMoney.grouped(int(entry.full)), 17))
	top.add_child(_price(entry, 27))
	return card

## The full price, struck through.
static func _struck(text: String, font_size: int) -> Control:
	var label := ShopKit.text(text, font_size, OrchardSurface.TEXT_SOFT)
	label.name = "OrchardSetFull"
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = OrchardSurface.TEXT_SOFT
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.anchor_top = 0.5
	line.anchor_bottom = 0.5
	line.offset_top = 0.0
	line.offset_bottom = 2.0
	label.add_child(line)
	return label

## The ring on the picked card, tile or set; the rest without it.
func _restyle() -> void:
	var picked := str(_model.get("selected", ""))
	for box: Container in [_cards, _sprigs, _sets]:
		for node: Node in box.get_children():
			if not node is Button: continue
			var on := str(node.get_meta("item_id", "")) == picked
			(node as Button).set_pressed_no_signal(on)
			var ring: Node = node.find_child("OrchardRing", true, false)
			if ring != null: (ring as Control).visible = on

## A sprig tile's leaf, the worn leaf's own shape seen flat, its faces back to front with their edges smoothed; kept
## as one mesh a sprig and size (kit/ink_mesh.gd), so a tile is one draw call.
class Leaf extends Control:
	var id := ""
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		InkMesh.draw(self, ["sprig", id, size], size * 0.5, _paint)
	func _paint(pen: Variant, middle: Vector2) -> void:
		var mesh := ModelWear.flat(id)
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var box := mesh.get_aabb()
		var fit := minf(size.x, size.y) * 0.68 / maxf(box.size.x, box.size.y)
		var tilt := Transform2D(deg_to_rad(20.0), middle)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		# Back to front, one colour after another as the part lists them: the blade, then the vein lying on it, which
		# depth alone would cut up where the leaf leans back.
		var layers: Array[Color] = []
		var faces: Array = []
		for first in range(0, index.size(), 3):
			var layer := colours[index[first]]
			if not layer in layers: layers.append(layer)
			faces.append([layers.find(layer) * 10.0 + verts[index[first]].z + verts[index[first + 1]].z + verts[index[first + 2]].z, first])
		faces.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for face: Array in faces:
			var points := PackedVector2Array()
			for corner in range(3):
				var at: Vector3 = verts[index[face[1] + corner]] - box.get_center()
				points.append(tilt * (Vector2(at.x, -at.y) * fit))
			var first_vertex := index[face[1]]
			var shade := 0.86 + 0.14 * absf(normals[first_vertex].z)
			var colour := colours[first_vertex]
			var shaded := Color(colour.r * shade, colour.g * shade, colour.b * shade)
			# A polygon has hard edges: a smoothed line along each, in its colour, under its fill. One line an edge, as a
			# line round a sliver face shoots a spike out of its sharp corner.
			for corner in range(3):
				pen.draw_polyline(PackedVector2Array([points[corner], points[(corner + 1) % 3]]), shaded, 1.0, true)
			if absf((points[1] - points[0]).cross(points[2] - points[0])) > 0.01: pen.draw_colored_polygon(points, shaded)

## The item cards in as few rows as keep each at least CARD_LEAST wide, left to
## right, top to bottom. `room` is the width and the height they may fill (0 high:
## not told yet): a plinth takes what the room leaves above the cards' text, kept
## between PLINTH_LEAST and PLINTH_TALL times the card's width. The grid's least
## height is what its rows need, so a room too short for them lets the page scroll.
class CardGrid extends Container:
	var room := Vector2.ZERO
	var least := 0.0
	var most := 0.0
	var plinth_least := 0.0

	func _init(card_least: float, card_most: float, plinth_floor: float) -> void:
		least = card_least
		most = card_most
		plinth_least = plinth_floor

	func _cards() -> Array[Control]:
		var shown: Array[Control] = []
		for child: Node in get_children():
			if child is Control and (child as Control).visible: shown.append(child)
		return shown

	## {cols, rows, width, plinth, text} for the cards now in the grid.
	func plan() -> Dictionary:
		var cards := _cards()
		if cards.is_empty(): return {"cols": 0, "rows": 0, "width": 0.0, "plinth": 0.0, "raw": INF, "text": 0.0}
		var text: float = (cards[0].get_child(0) as Control).get_combined_minimum_size().y - plinth_least
		var wide := maxf(room.x, least)
		var cols := clampi(floori((wide + CARD_GAP) / (least + CARD_GAP)), 1, cards.size())
		var rows := ceili(float(cards.size()) / cols)
		cols = ceili(float(cards.size()) / rows)
		var width := minf(most, (wide - (cols - 1) * CARD_GAP) / cols)
		var plinth := plinth_least
		var raw := plinth_least
		if room.y > 0.0:
			raw = (room.y - rows * text - (rows - 1) * CARD_GAP) / rows
			plinth = clampf(raw, plinth_least, width * PLINTH_TALL)
		else: plinth = clampf(width * 0.9, plinth_least, width * PLINTH_TALL)
		return {"cols": cols, "rows": rows, "width": width, "plinth": maxf(plinth, plinth_least), "raw": raw, "text": text}

	func _get_minimum_size() -> Vector2:
		var p := plan()
		if int(p.rows) == 0: return Vector2.ZERO
		return Vector2(least, int(p.rows) * (float(p.plinth) + float(p.text)) + (int(p.rows) - 1) * CARD_GAP)

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN: return
		var p := plan()
		var cards := _cards()
		for index in range(cards.size()):
			var col: int = index % int(p.cols)
			var row: int = index / int(p.cols)
			var high: float = float(p.plinth) + float(p.text)
			fit_child_in_rect(cards[index], Rect2(col * (float(p.width) + CARD_GAP), row * (high + CARD_GAP), float(p.width), high))

## A row that gives each child its least width, then shares what is left
## equally up to each child's cap (its ShareRow.CAP meta, or no cap for one
## that expands, else its least width); the rest stays empty at the end. So
## the Orchard's cards keep their board size on a wide screen and narrow
## together on a 16:9 phone. A child that shrinks to the end or centre
## vertically keeps its own height; the others fill the row's height.
class ShareRow extends Container:
	const CAP := &"share_cap"
	var gap := 0.0

	func _init(separation: float) -> void:
		gap = separation

	func _shown() -> Array[Control]:
		var shown: Array[Control] = []
		for child: Node in get_children():
			if child is Control and (child as Control).visible and not (child as Control).top_level: shown.append(child)
		return shown

	func _get_minimum_size() -> Vector2:
		var least := Vector2.ZERO
		var shown := _shown()
		for child: Control in shown:
			var each := child.get_combined_minimum_size()
			least = Vector2(least.x + each.x, maxf(least.y, each.y))
		return least + Vector2(gap * maxi(shown.size() - 1, 0), 0)

	## Each child's width when the row is `room` wide.
	static func widths(floors: Array, caps: Array, room: float) -> Array:
		var given := floors.duplicate()
		var spare := room
		for width: float in floors: spare -= width
		while spare > 0.01:
			var open := range(given.size()).filter(func(index: int) -> bool: return given[index] < caps[index] - 0.01)
			if open.is_empty(): break
			var share := spare / open.size()
			for index: int in open:
				var add := minf(share, caps[index] - given[index])
				given[index] += add
				spare -= add
		return given

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN: return
		var shown := _shown()
		var floors := shown.map(func(child: Control) -> float: return child.get_combined_minimum_size().x)
		var caps := shown.map(func(child: Control) -> float: return maxf(float(child.get_meta(CAP)), child.get_combined_minimum_size().x) if child.has_meta(CAP) else (INF if child.size_flags_horizontal & Control.SIZE_EXPAND else child.get_combined_minimum_size().x))
		var given := widths(floors, caps, size.x - gap * maxi(shown.size() - 1, 0))
		var x := 0.0
		for index in range(shown.size()):
			var child := shown[index]
			var tall := child.get_combined_minimum_size().y
			var y := 0.0
			if child.size_flags_vertical & Control.SIZE_SHRINK_END: y = size.y - tall
			elif child.size_flags_vertical & Control.SIZE_SHRINK_CENTER: y = (size.y - tall) * 0.5
			else: tall = size.y
			fit_child_in_rect(child, Rect2(x, y, given[index], tall))
			x += given[index] + gap
