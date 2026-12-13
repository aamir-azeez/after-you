extends Container
## A tab row that fills its whole width evenly (the Wardrobe's slot tabs in
## presentation/wardrobe_page.gd). plan() is the whole rule: the fewest lines in
## which every tab keeps its own least width, the tabs shared out across those
## lines as evenly as they go (8 tabs on 2 lines are 4 and 4, 7 are 4 and 3),
## and each line's tabs split that line's width into equal parts, so nothing is
## left empty at the right and no label is ever cut.
var separation := 8:
	set(value):
		separation = value
		queue_sort()
var _height := -1.0

## The tabs per line for `count` tabs whose widest least width is `least`, on a line `width` wide.
static func plan(width: float, least: float, gap: float, count: int) -> Array[int]:
	var lines: Array[int] = []
	if count <= 0: return lines
	var most := count
	for per_line in range(count, 0, -1):
		if (width - gap * (per_line - 1)) / float(per_line) >= least:
			most = per_line
			break
		most = 1
	var rows := ceili(float(count) / float(most))
	for row in range(rows):
		lines.append(count / rows + (1 if row < count % rows else 0))
	return lines

func _get_minimum_size() -> Vector2:
	var least := 0.0
	for node: Node in get_children():
		if node is Control and (node as Control).visible: least = maxf(least, (node as Control).get_combined_minimum_size().x)
	return Vector2(least, maxf(_height, 0.0))

func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN: return
	var items: Array = get_children().filter(func(node: Node) -> bool: return node is Control and (node as Control).visible and not (node as Control).top_level)
	var least := 0.0
	var tall := 0.0
	for item: Control in items:
		var need := item.get_combined_minimum_size()
		least = maxf(least, need.x)
		tall = maxf(tall, need.y)
	var lines := plan(size.x, least, separation, items.size())
	var index := 0
	var top := 0.0
	for count: int in lines:
		var each := (size.x - separation * (count - 1)) / float(count)
		for column in range(count):
			fit_child_in_rect(items[index], Rect2(Vector2((each + separation) * column, top), Vector2(each, tall)))
			index += 1
		top += tall + separation
	var height := maxf(top - separation, 0.0)
	if not is_equal_approx(height, _height):
		_height = height
		update_minimum_size()
