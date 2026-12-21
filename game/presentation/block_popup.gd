extends CanvasLayer
## The one block pop-up: the kit's InGameModal asking "Block <name>?" with Block and Keep. Every block entry point
## opens it through BlockPopup.open(parent, name, confirm, on_closed): a friend's overview and a room's Block button.
## The popup closes first, then confirm() sends the block (each caller keeps its own sending and its own line).
## An optional `note` adds one line under the question (the duel card's partner line); empty adds nothing.
## `friend` is false for a stranger (the duel card), who has no friends-list line to come off.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Modal = preload("res://presentation/in_game_modal.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

var modal: Control
var _root: Control

## Opens the pop-up over `parent`; returns it (go_back() closes it, as Android Back does). on_closed runs when it
## closes, confirmed or not.
static func open(parent: Node, who: String, confirm: Callable, on_closed: Callable = Callable(), note: String = "", friend: bool = true) -> CanvasLayer:
	var popup: CanvasLayer = LazyScripts.fetch("res://presentation/block_popup.gd").new()
	popup.name = "BlockPopup"
	parent.add_child(popup)
	popup._build(who, confirm, on_closed, note, friend)
	return popup

func go_back() -> void:
	if is_instance_valid(modal): modal.go_back()

func _build(who: String, confirm: Callable, on_closed: Callable, note: String, friend: bool) -> void:
	# Over the screen it was opened from: a tie with an ancestor canvas layer is not settled by tree order.
	layer = 80
	var above := get_parent()
	while above != null and not above is CanvasLayer: above = above.get_parent()
	if above is CanvasLayer: layer = maxi(layer, (above as CanvasLayer).layer + 10)
	_root = Control.new()
	_root.name = "BlockRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	SafeArea.watch(self, _inset)
	_inset()
	modal = Modal.open(_root, "BlockPopupCard", PlayerCopy.PROFILE_BLOCK_TITLE % who)
	if note != "": modal.label(note)
	modal.label(PlayerCopy.PROFILE_BLOCK_BODY if friend else PlayerCopy.PROFILE_BLOCK_BODY_STRANGER)
	var ask := func() -> void:
		modal.close(false)
		confirm.call()
	modal.add_actions(PlayerCopy.PROFILE_BLOCK, ask, PlayerCopy.PROFILE_BLOCK_KEEP, true)
	modal.closed.connect(func() -> void:
		if on_closed.is_valid(): on_closed.call()
		queue_free())

func _inset() -> void:
	if is_instance_valid(_root): SafeArea.inset(_root, SafeArea.rect(get_viewport()))
