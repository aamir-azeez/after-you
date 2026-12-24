extends RefCounted
## The one spot every pop-up takes (presentation/toast.gd, download_toast.gd, the redo note) and
## the one queue for it: a card at a time, centred in the free part of the screen (Home: the
## island beside the menu; elsewhere the safe area), its top edge TOP under the safe top.
## - The next card shows PAUSE_SEC after the one before has gone, in the order they came.
## - URGENT (why a tap was refused) shows at once, ahead of the queue; a newer one replaces it.
##   The card it interrupts comes back after it.
## - YIELDS (the download bar, up for minutes) never keeps anything waiting: it slides out
##   for the next card and comes back when nothing else wants the spot.
## - A panel that reaches up to the spot (a level's ready panel) is named with keep_clear: a
##   card that would cover it sits under it instead, while there is room there.
## The card is placed only when something that affects it changes: it takes the spot, its
## size changes, the screen or safe area does (SafeArea.watch), or Main says so (changed).
const SafeArea = preload("res://presentation/safe_area.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")

## Below page titles, balances, timers, Home's top buttons and a level's turn row.
const TOP := 112.0
## Kept clear at each side.
const SIDE_GAP := 16.0
## Below a panel kept clear.
const GAP := 8.0
## A free part narrower than this is not used: the whole safe width is.
const NARROWEST := 420.0
## Between one card going and the next one showing.
const PAUSE_SEC := 0.45
## The download bar's way out.
const SLIDE_SEC := 0.18
const URGENT := 0
const NORMAL := 1
const YIELDS := 2
const KEEP_CLEAR := &"toast_keep_clear"
const WATCHED := &"toast_spot_watched"

## This script. Signals and deferred calls take Callables of its static functions (hook),
## never a lambda kept in a static var: freeing one at shutdown crashes the engine.
const PATH := "res://presentation/toast_spot.gd"

## () -> Rect2: the free part of the screen up now; empty (or unset) for the whole safe area.
static var free_part: Callable
## The ticket holding the spot, empty for none: {card: Control, rank: int, show: Callable,
## hide: Callable(urgent: bool) -> bool (false: it does not come back), fit: Callable}.
static var _now: Dictionary = {}
## Tickets waiting, URGENT first and YIELDS last, otherwise in the order they came.
static var _queue: Array[Dictionary] = []
## Seconds before the next waiting card shows.
static var _pause := 0.0
static var _pending := false
## Times a card was placed (tests: nothing is placed on an idle frame).
static var placements := 0

static func hook(method: StringName) -> Callable:
	return Callable(LazyScripts.fetch(PATH), method)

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

## Asks for the spot: shown now if it is free (or the ticket may take it), else queued.
static func ask(ticket: Dictionary) -> void:
	SessionRelease.on_exit(hook(&"reset"))
	_watch(ticket.card)
	_prune()
	if not _now.is_empty():
		var takes: bool = ticket.rank < _now.rank and (ticket.rank == URGENT or _now.rank == YIELDS)
		if not takes and not (ticket.rank == URGENT and _now.rank == URGENT):
			_insert(ticket)
			return
		var was := _now
		_now = {}
		if was.hide.call(ticket.rank == URGENT) and takes: _insert(was, true)
		if ticket.rank == URGENT:
			_grant(ticket)
		else:
			_insert(ticket)
			_wait(SLIDE_SEC + 0.05)
		return
	if ticket.rank == URGENT or _queue.is_empty(): _grant(ticket)
	else: _insert(ticket)

## `ticket` takes the turn or the place in the queue of `card`, which it replaces.
static func swap(card: Control, ticket: Dictionary) -> void:
	if holds(card):
		_watch(ticket.card)
		_grant(ticket)
		return
	for index: int in _queue.size():
		if is_same(_queue[index].card, card):
			_watch(ticket.card)
			_queue[index] = ticket
			return
	ask(ticket)

static func holds(card: Control) -> bool:
	return not _now.is_empty() and is_same(_now.card, card)

## The tickets `card` has waiting, the next one first.
static func waiting(card: Control) -> Array[Dictionary]:
	return _queue.filter(func(ticket: Dictionary) -> bool: return is_same(ticket.card, card))

static func unqueue(ticket: Dictionary) -> void:
	for index: int in _queue.size():
		if is_same(_queue[index], ticket):
			_queue.remove_at(index)
			return

## The card's turn is over.
static func done(card: Control) -> void:
	if not holds(card): return
	_now = {}
	if not _queue.is_empty(): _wait(PAUSE_SEC)

## The card no longer wants the spot, now or later.
static func forget(card: Control) -> void:
	_queue = _queue.filter(func(ticket: Dictionary) -> bool: return not is_same(ticket.card, card))
	done(card)

## Forgets everything (tests, and at shutdown so no kept ticket outlives what it calls).
static func reset() -> void:
	_now = {}
	_queue.clear()
	_pause = 0.0

## Counts the pause down and shows the next card. Runs off the frame signal only while
## there is a pause (tests call it).
static func tick(delta: float) -> void:
	if _pause <= 0.0: return
	_pause -= delta
	if _pause > 0.0: return
	var tree := Engine.get_main_loop() as SceneTree
	if tree.process_frame.is_connected(hook(&"_on_frame")): tree.process_frame.disconnect(hook(&"_on_frame"))
	_prune()
	if _now.is_empty() and not _queue.is_empty(): _grant(_queue.pop_front())

static func _wait(seconds: float) -> void:
	_pause = seconds
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.process_frame.is_connected(hook(&"_on_frame")): tree.process_frame.connect(hook(&"_on_frame"))

static func _on_frame() -> void:
	tick((Engine.get_main_loop() as SceneTree).root.get_process_delta_time())

static func _grant(ticket: Dictionary) -> void:
	_now = ticket
	ticket.show.call()
	arrange()

static func _insert(ticket: Dictionary, ahead: bool = false) -> void:
	var at := 0
	while at < _queue.size() and (_queue[at].rank < ticket.rank or (not ahead and _queue[at].rank == ticket.rank)): at += 1
	_queue.insert(at, ticket)

static func _watch(card: Control) -> void:
	if card.has_meta(WATCHED): return
	card.set_meta(WATCHED, true)
	SafeArea.watch(card, hook(&"changed"))
	card.resized.connect(hook(&"changed"))
	card.minimum_size_changed.connect(hook(&"changed"))
	card.tree_exited.connect(hook(&"_gone").bind(card.get_instance_id()))

## A card left the tree: it is out, and the next one has its turn.
static func _gone(id: int) -> void:
	var card := instance_from_id(id) as Control
	if card != null: forget(card)
	else: _prune()

## Drops tickets whose card was freed.
static func _prune() -> void:
	# Untyped on purpose: a freed card must be read without a type check.
	_queue = _queue.filter(func(ticket: Dictionary) -> bool: return is_instance_valid(ticket.card))
	if not _now.is_empty() and not is_instance_valid(_now.card):
		_now = {}
		if not _queue.is_empty(): _wait(PAUSE_SEC)

## Cards never cover `control` while it shows.
static func keep_clear(control: Control) -> void:
	control.add_to_group(KEEP_CLEAR)
	for moved: Signal in [control.item_rect_changed, control.visibility_changed, control.tree_exited]: moved.connect(hook(&"changed"))

## Something the card's place depends on changed: it is placed once, at the end of the frame.
static func changed() -> void:
	if _pending or _now.is_empty(): return
	_pending = true
	hook(&"_flush").call_deferred()

static func _flush() -> void:
	_pending = false
	arrange()

## Places the card holding the spot.
static func arrange() -> void:
	_prune()
	if _now.is_empty() or not _now.card.is_inside_tree(): return
	var card: Control = _now.card
	var space := room(card.get_viewport())
	if (_now.fit as Callable).is_valid(): _now.fit.call()
	var at := Vector2(space.position.x + maxf(0.0, roundf((space.size.x - card.size.x) * 0.5)), space.position.y + TOP)
	for panel: Control in card.get_tree().get_nodes_in_group(KEEP_CLEAR):
		var taken := panel.get_global_rect()
		if not panel.is_visible_in_tree() or panel.get_viewport() != card.get_viewport() or not taken.intersects(Rect2(at, card.size)): continue
		if taken.end.y + GAP + card.size.y <= space.end.y: at.y = taken.end.y + GAP
	# Always on screen, so its buttons can be tapped.
	at.y = maxf(space.position.y, minf(at.y, space.end.y - card.size.y))
	card.global_position = at
	placements += 1
