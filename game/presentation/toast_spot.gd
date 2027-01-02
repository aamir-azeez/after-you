extends RefCounted
## The one spot every pop-up takes (presentation/toast.gd, download_toast.gd, the redo note) and
## the one queue for it on each screen (viewport; the game has one): a card at a time, centred in the free part of the screen (Home: the
## island beside the menu; elsewhere the safe area), its top edge TOP under the safe top.
## - The next card shows PAUSE_SEC after the one before has gone, in the order they came.
## - URGENT (the answer to a tap) shows at once, ahead of the queue. The card it interrupts
##   comes back after it. A newer answer (ticket.answer, toast.gd say) drops every older one,
##   so no old refusal comes back after it.
##   A `kept` answer (a purchase result) is never dropped: it comes back until it has been read.
## - YIELDS (the download bar, up for minutes) never keeps anything waiting: it slides out
##   for the next card and comes back when nothing else wants the spot.
## - A panel that reaches up to the spot (a level's ready panel) is named with keep_clear: a
##   card that would cover it sits under it instead, while there is room there.
## - A page with no room under the spot (the stamp book) is named with quiet_while: the download bar waits while it shows.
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
const QUIET := &"toast_quiet_while"
const WATCHED := &"toast_spot_watched"

## This script. Signals and deferred calls take Callables of its static functions (hook),
## never a lambda kept in a static var: freeing one at shutdown crashes the engine.
const PATH := "res://presentation/toast_spot.gd"

const SCREEN := &"toast_spot_screen"

## One per screen, by its viewport's id:
## - free_part: () -> Rect2, the free part of the screen up now; empty (or unset) for the whole safe area.
## - now: the ticket holding the spot, empty for none: {card: Control, rank: int, answer: bool (optional), kept: bool (optional), show: Callable,
##   hide: Callable(urgent: bool) -> bool (false: it does not come back), fit: Callable}.
## - queue: tickets waiting, URGENT first and YIELDS last, otherwise in the order they came.
## - pause: seconds before the next waiting card shows.
static var _screens: Dictionary = {}
static var _pending := false
## Times a card was placed (tests: nothing is placed on an idle frame).
static var placements := 0

static func hook(method: StringName) -> Callable:
	return Callable(LazyScripts.fetch(PATH), method)

## The id of `viewport`'s screen; the window's for none (a card not in the tree yet).
static func _id(viewport: Viewport) -> int:
	if viewport == null: viewport = (Engine.get_main_loop() as SceneTree).root
	return viewport.get_instance_id()

static func _screen(id: int) -> Dictionary:
	if not _screens.has(id):
		SessionRelease.on_exit(hook(&"reset"))
		var queue: Array[Dictionary] = []
		_screens[id] = {"free_part": Callable(), "now": {}, "queue": queue, "pause": 0.0}
	return _screens[id]

## The screen `card` last asked for a place on.
static func _of(card: Control) -> Dictionary:
	return _screen(card.get_meta(SCREEN) if card.has_meta(SCREEN) else _id(card.get_viewport() if card.is_inside_tree() else null))

static func free_part(viewport: Viewport) -> Callable:
	return _screen(_id(viewport)).free_part

static func set_free_part(viewport: Viewport, part: Callable) -> void:
	_screen(_id(viewport)).free_part = part

## The part of `viewport` a card centres in and sits at the top of.
static func room(viewport: Viewport) -> Rect2:
	var safe := SafeArea.rect(viewport)
	var free := free_part(viewport)
	var part: Variant = free.call() if free.is_valid() else null
	if part is Rect2 and part.has_area():
		var shared := safe.intersection(part)
		if shared.size.x >= NARROWEST: return Rect2(shared.position.x, safe.position.y, shared.size.x, safe.size.y)
	return safe

## A card's width: `most`, or what the spot has room for.
static func width(viewport: Viewport, most: float) -> float:
	return minf(most, room(viewport).size.x - SIDE_GAP * 2.0)

## Asks for the spot: shown now if it is free (or the ticket may take it), else queued.
static func ask(ticket: Dictionary) -> void:
	var screen := _enter(ticket.card)
	_prune(screen)
	var answer: bool = ticket.get("answer", false)
	if answer:
		for index: int in range(screen.queue.size() - 1, -1, -1):
			if _droppable(screen.queue[index]): screen.queue.remove_at(index)
	var now: Dictionary = screen.now
	if not now.is_empty():
		var urgent: bool = ticket.rank == URGENT
		if not (urgent or (ticket.rank < now.rank and now.rank == YIELDS)):
			_insert(screen, ticket)
			return
		screen.now = {}
		# The card it takes the spot from comes back, ahead of those of its rank.
		if now.hide.call(urgent) and not (answer and _droppable(now)): _insert(screen, now, true)
		if urgent:
			_grant(screen, ticket)
		else:
			_insert(screen, ticket)
			_wait(screen, SLIDE_SEC + 0.05)
		return
	if ticket.rank == URGENT or (screen.queue.all(_hushed) and screen.pause <= 0.0 and not _hushed(ticket)): _grant(screen, ticket)
	else: _insert(screen, ticket)

## An older answer a newer one takes the place of.
static func _droppable(ticket: Dictionary) -> bool:
	return ticket.get("answer", false) and not ticket.get("kept", false)

## `card` takes a place on the screen it is on now.
static func _enter(card: Control) -> Dictionary:
	card.set_meta(SCREEN, _id(card.get_viewport() if card.is_inside_tree() else null))
	_watch(card)
	return _of(card)

## `ticket` takes the turn or the place in the queue of `card`, which it replaces.
static func swap(card: Control, ticket: Dictionary) -> void:
	if not is_instance_valid(card):
		ask(ticket)
		return
	var screen := _of(card)
	if holds(card):
		_enter(ticket.card)
		_grant(screen, ticket)
		return
	for index: int in screen.queue.size():
		if is_same(screen.queue[index].card, card):
			_enter(ticket.card)
			screen.queue[index] = ticket
			return
	ask(ticket)

static func holds(card: Control) -> bool:
	if not is_instance_valid(card): return false
	var now: Dictionary = _of(card).now
	return not now.is_empty() and is_same(now.card, card)

## Whether a new line would show at once on `viewport`: nothing holds the spot but the
## download bar, which slides out for it, and nothing else waits.
static func is_free(viewport: Viewport) -> bool:
	var screen := _screen(_id(viewport))
	_prune(screen)
	if not screen.now.is_empty() and screen.now.rank != YIELDS: return false
	return screen.queue.all(func(ticket: Dictionary) -> bool: return ticket.rank == YIELDS)

## The tickets `card` has waiting, the next one first.
static func waiting(card: Control) -> Array[Dictionary]:
	if not is_instance_valid(card): return []
	return _of(card).queue.filter(func(ticket: Dictionary) -> bool: return is_same(ticket.card, card))

static func unqueue(ticket: Dictionary) -> void:
	var queue: Array = _of(ticket.card).queue
	for index: int in queue.size():
		if is_same(queue[index], ticket):
			queue.remove_at(index)
			return

## The card's turn is over.
static func done(card: Control) -> void:
	if not holds(card): return
	var screen := _of(card)
	screen.now = {}
	if not screen.queue.is_empty(): _wait(screen, PAUSE_SEC)

## The card no longer wants the spot, now or later.
static func forget(card: Control) -> void:
	if not is_instance_valid(card): return
	var queue: Array = _of(card).queue
	for index: int in range(queue.size() - 1, -1, -1):
		if is_same(queue[index].card, card): queue.remove_at(index)
	done(card)

## Forgets everything (tests, and at shutdown so no kept ticket outlives what it calls).
static func reset() -> void:
	_screens.clear()

## Counts the pauses down and shows the next cards. Runs off the frame signal only while
## there is a pause (tests call it).
static func tick(delta: float) -> void:
	var waits := false
	for screen: Dictionary in _screens.values():
		if screen.pause <= 0.0: continue
		screen.pause -= delta
		if screen.pause > 0.0:
			waits = true
			continue
		_prune(screen)
		if screen.now.is_empty() and not screen.queue.is_empty() and not _hushed(screen.queue[0]): _grant(screen, screen.queue.pop_front())
	var tree := Engine.get_main_loop() as SceneTree
	if not waits and tree.process_frame.is_connected(hook(&"_on_frame")): tree.process_frame.disconnect(hook(&"_on_frame"))

static func _wait(screen: Dictionary, seconds: float) -> void:
	screen.pause = seconds
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.process_frame.is_connected(hook(&"_on_frame")): tree.process_frame.connect(hook(&"_on_frame"))

static func _on_frame() -> void:
	tick((Engine.get_main_loop() as SceneTree).root.get_process_delta_time())

static func _grant(screen: Dictionary, ticket: Dictionary) -> void:
	screen.now = ticket
	ticket.show.call()
	arrange()

static func _insert(screen: Dictionary, ticket: Dictionary, ahead: bool = false) -> void:
	var queue: Array = screen.queue
	var at := 0
	while at < queue.size() and (queue[at].rank < ticket.rank or (not ahead and queue[at].rank == ticket.rank)): at += 1
	queue.insert(at, ticket)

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
	else:
		for screen: Dictionary in _screens.values(): _prune(screen)

## Drops tickets whose card was freed.
static func _prune(screen: Dictionary) -> void:
	var queue: Array = screen.queue
	for index: int in range(queue.size() - 1, -1, -1):
		# No type on purpose: a freed card must be read without a type check.
		if not is_instance_valid(queue[index].card): queue.remove_at(index)
	if not screen.now.is_empty() and not is_instance_valid(screen.now.card):
		screen.now = {}
		if not queue.is_empty(): _wait(screen, PAUSE_SEC)

## Cards never cover `control` while it shows.
static func keep_clear(control: Control) -> void:
	control.add_to_group(KEEP_CLEAR)
	for moved: Signal in [control.item_rect_changed, control.visibility_changed, control.tree_exited]: moved.connect(hook(&"changed"))

## The download bar waits while `control` shows, and comes back once it has gone.
static func quiet_while(control: Control) -> void:
	control.add_to_group(QUIET)
	for moved: Signal in [control.tree_entered, control.visibility_changed, control.tree_exited]: moved.connect(hook(&"_hush"), CONNECT_DEFERRED)

## Whether `ticket` is a download bar on a screen with a quiet page up.
static func _hushed(ticket: Dictionary) -> bool:
	if ticket.rank != YIELDS or not ticket.card.is_inside_tree(): return false
	return ticket.card.get_tree().get_nodes_in_group(QUIET).any(func(page: Control) -> bool: return page.is_visible_in_tree() and page.get_viewport() == ticket.card.get_viewport())

## A quiet page came or went: the bar steps aside for it, or has its turn again.
static func _hush() -> void:
	for screen: Dictionary in _screens.values():
		_prune(screen)
		var now: Dictionary = screen.now
		if now.is_empty():
			if not screen.queue.is_empty() and screen.pause <= 0.0: _wait(screen, PAUSE_SEC)
		elif _hushed(now):
			screen.now = {}
			if now.hide.call(false): _insert(screen, now, true)

## Something a card's place depends on changed: it is placed once, at the end of the frame.
static func changed() -> void:
	if _pending or _screens.values().all(func(screen: Dictionary) -> bool: return screen.now.is_empty()): return
	_pending = true
	hook(&"_flush").call_deferred()

static func _flush() -> void:
	_pending = false
	arrange()

## Places the card holding each screen's spot.
static func arrange() -> void:
	for screen: Dictionary in _screens.values(): _place(screen)

static func _place(screen: Dictionary) -> void:
	_prune(screen)
	if screen.now.is_empty() or not screen.now.card.is_inside_tree(): return
	var card: Control = screen.now.card
	var space := room(card.get_viewport())
	if (screen.now.fit as Callable).is_valid(): screen.now.fit.call()
	var at := Vector2(space.position.x + maxf(0.0, roundf((space.size.x - card.size.x) * 0.5)), space.position.y + TOP)
	for panel: Control in card.get_tree().get_nodes_in_group(KEEP_CLEAR):
		var taken := panel.get_global_rect()
		if not panel.is_visible_in_tree() or panel.get_viewport() != card.get_viewport() or not taken.intersects(Rect2(at, card.size)): continue
		if taken.end.y + GAP + card.size.y <= space.end.y: at.y = taken.end.y + GAP
	# Always on screen, so its buttons can be tapped.
	at.y = maxf(space.position.y, minf(at.y, space.end.y - card.size.y))
	card.global_position = at
	placements += 1
