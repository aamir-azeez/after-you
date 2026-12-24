extends RefCounted
## The one spot every toast takes (presentation/toast.gd, download_toast.gd, the redo note):
## centred in the free part of the screen (Home: the island beside the menu; elsewhere the
## safe area), its top edge TOP under the safe top, below every header row. One that comes
## while another is up sits right under it, and moves up when that one goes.
## A panel that reaches up to the spot (a level's ready panel) is named with keep_clear: a
## card that would cover it sits under it instead, while there is room there.
## Cards are placed only when something that affects them changes: one joins or leaves, its
## size changes, the screen or safe area does (SafeArea.watch), or Main says so (changed).
const SafeArea = preload("res://presentation/safe_area.gd")

## Below page titles, balances, timers, Home's top buttons and a level's turn row.
const TOP := 112.0
## Kept clear at each side.
const SIDE_GAP := 16.0
## Between two cards up together.
const GAP := 8.0
## A free part narrower than this is not used: the whole safe width is.
const NARROWEST := 420.0

const KEEP_CLEAR := &"toast_keep_clear"

## () -> Rect2: the free part of the screen up now; empty (or unset) for the whole safe area.
static var free_part: Callable
## {card, fit} of the cards up, in the order they came.
static var _up: Array[Dictionary] = []
static var _pending := false
## changed and _flush as one kept Callable each, for signals and the deferred call.
static var on_change := func() -> void: changed()
static var _on_flush := func() -> void: _flush()
## Times the cards were placed (tests: nothing is placed on an idle frame).
static var placements := 0

## The part of `viewport` a card centres in and sits at the top of.
static func room(viewport: Viewport) -> Rect2:
	var safe := SafeArea.rect(viewport)
	var part: Variant = free_part.call() if free_part.is_valid() else null
	if part is Rect2 and part.has_area():
		var shared := safe.intersection(part)
		if shared.size.x >= NARROWEST: return Rect2(shared.position.x, safe.position.y, shared.size.x, safe.size.y)
	return safe

## A card's width: `most`, or what the spot has room for.
static func width(viewport: Viewport, most: float) -> float:
	return minf(most, room(viewport).size.x - SIDE_GAP * 2.0)

## Puts `card` (in the tree) on the spot and keeps it there until it leaves the tree or
## leave(). `fit` sizes it for the room, before each placement. `instead_of` is a card it
## replaces, whose turn it takes.
static func join(card: Control, fit: Callable = Callable(), instead_of: Control = null) -> void:
	var at := _find(instead_of if instead_of != null else card)
	var entry := {"card": card, "fit": fit}
	if at < 0: _up.append(entry)
	else: _up[at] = entry
	if not card.resized.is_connected(on_change):
		SafeArea.watch(card, on_change)
		card.resized.connect(on_change)
		card.minimum_size_changed.connect(on_change)
		card.tree_exited.connect(on_change)
	arrange()

static func leave(card: Control) -> void:
	var at := _find(card)
	if at < 0: return
	_up.remove_at(at)
	arrange()

## Cards never cover `control` while it shows.
static func keep_clear(control: Control) -> void:
	control.add_to_group(KEEP_CLEAR)
	control.item_rect_changed.connect(on_change)
	control.visibility_changed.connect(on_change)
	control.tree_exited.connect(on_change)

## Something a card's place depends on changed: they are placed once, at the end of the frame.
static func changed() -> void:
	if _pending or _up.is_empty(): return
	_pending = true
	_on_flush.call_deferred()

static func _flush() -> void:
	_pending = false
	arrange()

static func _find(card: Control) -> int:
	for index: int in _up.size():
		if is_same(_up[index].card, card): return index
	return -1

## Places every card up now.
static func arrange() -> void:
	# Untyped on purpose: a freed card must be read without a type check.
	_up = _up.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry.card) and entry.card.is_inside_tree())
	var above: Array[Control] = []
	for entry: Dictionary in _up.duplicate():
		var card: Control = entry.card
		var space := room(card.get_viewport())
		if (entry.fit as Callable).is_valid(): entry.fit.call()
		var at := Vector2(space.position.x + maxf(0.0, roundf((space.size.x - card.size.x) * 0.5)), space.position.y + TOP)
		for panel: Control in card.get_tree().get_nodes_in_group(KEEP_CLEAR):
			var taken := panel.get_global_rect()
			if not panel.is_visible_in_tree() or panel.get_viewport() != card.get_viewport() or not taken.intersects(Rect2(at, card.size)): continue
			if taken.end.y + GAP + card.size.y <= space.end.y: at.y = taken.end.y + GAP
		for other: Control in above:
			if other.get_viewport() == card.get_viewport(): at.y = maxf(at.y, other.global_position.y + other.size.y + GAP)
		# Always on screen, so its buttons can be tapped.
		at.y = maxf(space.position.y, minf(at.y, space.end.y - card.size.y))
		card.global_position = at
		above.append(card)
		placements += 1
