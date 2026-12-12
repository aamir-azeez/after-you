extends Container
## The one layout for the shop's tiles (the Wardrobe's item grid, its Reactions
## faces and the "Featured this week" shelf). plan() is the whole rule.
## - A grid: as many columns as hold the tile's width and the gap, then the
##   tiles widen to share the row exactly, so nothing is left empty at the right;
##   a last partial row starts at the left at the same width.
## - A single row (the shelf): every tile on one line, never wrapping, never
##   dropped, sharing the line exactly: wider than the tile up to MAX_WIDEN times
##   its width, narrower down to MIN_SCALE of it at least (tap targets stay
##   usable). A tile is as tall as its face needs (the child named by the FACE
##   meta); where it is narrower than the tile the face shrinks with it, text
##   and price too, and long names end in dots (the card's own label).
## The Orchard's scrolling cards (wardrobe_orchard.gd ShareRow) are a different
## thing: a row that scrolls sideways with a peek of the next card.
const FACE := &"tile_face"
const MIN_SCALE := 0.4
const MAX_WIDEN := 2.0

## A tile's full size.
var tile := Vector2.ZERO:
	set(value):
		tile = value
		update_minimum_size()
		queue_sort()
var separation := 10:
	set(value):
		separation = value
		queue_sort()
var single_row := false:
	set(value):
		single_row = value
		update_minimum_size()
		queue_sort()
## Tiles as tall as their content needs (a row as tall as its tallest tile) instead of a fixed height: `tile.y`
## is then only the least. The Abilities cards, which hold wrapped lines.
var fit_height := false:
	set(value):
		fit_height = value
		update_minimum_size()
		queue_sort()
var _height := -1.0

## The columns and each tile's width for `count` tiles `tile_width` wide on a line `width` wide with `gap` between them.
static func plan(width: float, tile_width: float, gap: float, count: int, one_row: bool) -> Dictionary:
	if tile_width <= 0.0: return {"columns": 1, "width": 0.0}
	if one_row:
		var each := (width - gap * (maxi(count, 1) - 1)) / float(maxi(count, 1))
		return {"columns": maxi(count, 1), "width": clampf(each, tile_width * MIN_SCALE, tile_width * MAX_WIDEN)}
	var columns := maxi(1, floori((width + gap) / (tile_width + gap)))
	return {"columns": columns, "width": maxf(tile_width, (width - gap * (columns - 1)) / columns)}

func _get_minimum_size() -> Vector2:
	var least := floorf(tile.x * MIN_SCALE) if single_row else tile.x
	return Vector2(least, _height if _height >= 0.0 else tile.y)

func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN: return
	var items: Array = get_children().filter(func(node: Node) -> bool: return node is Control and (node as Control).visible and not (node as Control).top_level)
	var made := plan(size.x, tile.x, separation, items.size(), single_row)
	var columns: int = made.columns
	var each := Vector2(float(made.width), tile.y)
	var factor := 1.0
	var content := tile.y
	if single_row:
		# As tall as the faces need, never above the tile.
		var needed := 0.0
		for item: Control in items:
			if item.has_meta(FACE): needed = maxf(needed, (item.get_meta(FACE) as Control).get_combined_minimum_size().y)
		if needed > 0.0: content = minf(tile.y, needed)
		each.x = floorf(each.x)
		factor = minf(1.0, each.x / tile.x)
		each.y = floorf(content * factor)
	# One height per row: the tile's, or with fit_height the tallest content in that row.
	var heights: Array[float] = []
	for index in range(items.size()):
		var row := index / columns
		if heights.size() <= row: heights.append(0.0 if fit_height else each.y)
		if fit_height: heights[row] = maxf(heights[row], need_height(items[index], tile.y))
	var top := 0.0
	var row_top: Array[float] = []
	for row_height: float in heights:
		row_top.append(top)
		top += row_height + separation
	for index in range(items.size()):
		var item: Control = items[index]
		if single_row and item.custom_minimum_size != each: item.custom_minimum_size = each
		if single_row and item.has_meta(FACE):
			var face: Control = item.get_meta(FACE)
			var laid := Vector2(each.x / factor, content)
			if face.size != laid: face.size = laid
			face.pivot_offset = Vector2.ZERO
			face.scale = Vector2.ONE * factor
		var row := index / columns
		fit_child_in_rect(item, Rect2(Vector2((each.x + separation) * (index % columns), row_top[row]), Vector2(each.x, heights[row])))
	var height := 0.0 if heights.is_empty() else top - separation
	if height != _height:
		_height = height
		update_minimum_size()

## What `item` needs to be tall at its current width, never below `least`.
static func need_height(item: Control, least: float) -> float:
	return maxf(least, ceilf(item.get_combined_minimum_size().y))
