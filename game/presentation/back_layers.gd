extends RefCounted
## The one owner of Android Back: a press closes the topmost thing open over the
## screen (a card, sheet, list, picker or page) and nothing under it.
##
## - What opens over a screen calls add(self, close) once. InGameModal does, so
##   every card built on it is covered. A closed, freed or hidden one is skipped.
## - A screen that answers NOTIFICATION_WM_GO_BACK_REQUEST asks reaches(self)
##   first and runs its own Back only on true.
const GROUP := &"back_layer"
const STEP := &"back_layer_step"

## The page that answered the current press, and its frame: every node hears one press in one go.
static var _press_page := 0
static var _press_frame := -1

## `layer` takes Back while it shows: `step` closes it, or goes back a step inside it.
static func add(layer: Node, step: Callable) -> void:
	layer.set_meta(STEP, step)
	layer.add_to_group(GROUP)

static func remove(layer: Node) -> void:
	layer.remove_meta(STEP)
	layer.remove_from_group(GROUP)

## Whether this Back press is `page`'s own to act on. False when the page is hidden, when another
## page had the press already, or when something open over the page took it: that closes once the
## tree is done handing the press round, since until then it refuses to add or remove screens.
static func reaches(page: Node) -> bool:
	if not _shown(page) or not page.is_inside_tree(): return false
	var frame := Engine.get_process_frames()
	# The same page asking again in one frame is a second press.
	if frame == _press_frame and page.get_instance_id() != _press_page: return false
	_press_frame = frame
	_press_page = page.get_instance_id()
	var layer := top(page, true)
	if layer == null: return true
	(layer.get_meta(STEP) as Callable).call_deferred()
	return false

## Goes back on the topmost layer over `page`; false when none is open.
static func close_top(page: Node) -> bool:
	var layer := top(page)
	if layer == null: return false
	(layer.get_meta(STEP) as Callable).call()
	return true

## The topmost layer open in `page` as it draws: the highest canvas layer, then the later in the tree.
## `over`: also what another part of the app opened on a canvas layer over the page, on the same screen
## (a canvas layer only draws over what shares its viewport).
static func top(page: Node, over: bool = false) -> Node:
	var found: Node = null
	var highest := 0
	if not page.is_inside_tree(): return null
	for layer: Node in page.get_tree().get_nodes_in_group(GROUP):
		if layer.is_queued_for_deletion() or not _shown(layer): continue
		var drawn := _canvas_layer(layer)
		if not page.is_ancestor_of(layer) and not (over and layer != page and layer.get_viewport() == page.get_viewport() and drawn > _canvas_layer(page)): continue
		if found == null or drawn >= highest:
			found = layer
			highest = drawn
	return found

## A canvas layer still draws under a hidden parent, so every one above is looked at too.
static func _shown(node: Node) -> bool:
	if node == null: return true
	if node is CanvasLayer: return (node as CanvasLayer).visible and _shown(node.get_parent())
	if node is CanvasItem and not (node as CanvasItem).visible: return false
	return _shown(node.get_parent())

static func _canvas_layer(node: Node) -> int:
	if node is CanvasItem: node = (node as CanvasItem).get_canvas_layer_node()
	return (node as CanvasLayer).layer if node is CanvasLayer else 0
