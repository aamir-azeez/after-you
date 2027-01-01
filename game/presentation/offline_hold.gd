extends Node
## The one greyed look for a button that needs the server. It greys while the phone is offline
## (services/connectivity.gd) and, for an online play button, while the server wants a Play
## Games or Game Center account (services/online_gate.gd), and gives the button back the moment
## that is over, with no screen built again (a sign-in lights the buttons up, no restart).
##
## One per button, an internal child of it: OfflineHold.hold(button, say).
## hold_online: also greyed by the platform rule (play with a friend, rooms, duels). hold_platform:
## only that rule (Friends opens offline, so offline alone does not grey it).
## Without its own `say`, the reason goes to `say_default` (Main's toast).
## While held the button takes its own disabled look (each style already
## draws one) and stays where it is; a tap on it offline says why through `say` (the
## screen's toast or notice) and asks the server once (Connectivity.check_now),
## so a connection that came back re-enables everything at once; a tap on a platform
## hold opens the card (OnlineGate.tap, platform_games_flow.gd show_card). Only a button
## this hold disabled is enabled again: one its screen disabled for its own
## reason (busy, nothing typed) stays as the screen left it; a screen that
## changes a held button later goes through set_enabled. A screen that makes
## its buttons again on each draw holds each new one.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Connectivity = preload("res://services/connectivity.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OnlineGate = preload("res://services/online_gate.gd")
const TapReach = preload("res://presentation/kit/tap_reach.gd")
const PATH := "res://presentation/offline_hold.gd"
const NAME := "OfflineHold"
## Mouse emulation sends a touch twice; one reason per tap.
const TAP_GAP_MS := 400
## A press that moved further than this before it lifted was a scroll, not a tap.
const TAP_SLOP := 24.0
## How much of a held button's own drawn children shows.
const DIM := 0.45

## (text) -> void: where a reason goes when a hold has no `say` of its own (Main sets its toast).
static var say_default: Callable

var _button: BaseButton
var _say: Callable
## Which reasons grey this button: being offline, the platform rule.
var _offline := true
var _platform := false
var _held := false
var _faded := false
var _last_tap := -TAP_GAP_MS
var _pressed_at := Vector2.INF
## What a tap says while the screen itself has the button greyed (explain).
var _reason := ""

## Holds `button` while offline; `say(text)` shows the reason on a tap. Holding
## the same button again only changes where the reason goes.
static func hold(button: BaseButton, say: Callable = Callable(), platform: bool = false, offline: bool = true) -> Node:
	if button == null: return null
	var existing := button.get_node_or_null(NodePath(NAME))
	if existing != null:
		if say.is_valid(): existing._say = say
		existing._platform = existing._platform or platform
		existing._offline = existing._offline or offline
		existing._apply()
		return existing
	var made: Node = LazyScripts.fetch(PATH).new()
	made.name = NAME
	made._button = button
	made._say = say
	made._platform = platform
	made._offline = offline
	button.add_child(made, false, Node.INTERNAL_MODE_BACK)
	return made

## A button its own screen greys (locked, not enough XP, waiting): a tap on it says `reason` in
## `say` (else the toast). Call again as the reason changes; "" says nothing. Never greys anything.
static func explain(button: BaseButton, reason: String, say: Callable = Callable()) -> void:
	if button == null or (reason.is_empty() and button.get_node_or_null(NodePath(NAME)) == null): return
	hold(button, say, false, false)._reason = reason

## An online play button: greyed offline and while the platform rule asks for an account.
static func hold_online(button: BaseButton, say: Callable = Callable()) -> Node:
	return hold(button, say, true)

## A button that works offline but not under the platform rule (Home's Friends row).
static func hold_platform(button: BaseButton, say: Callable = Callable()) -> Node:
	return hold(button, say, true, false)

## A screen enables or disables a button that may be held: while offline a
## held button stays greyed and comes back enabled with the connection; one
## without a hold just takes `enabled`.
static func set_enabled(button: BaseButton, enabled: bool) -> void:
	if button == null: return
	var existing := button.get_node_or_null(NodePath(NAME))
	if existing == null or not existing.is_inside_tree():
		button.disabled = not enabled
		return
	existing._held = enabled and existing._blocked()
	button.disabled = not enabled or existing._held
	existing._dim()

## The one refusal for anything that needs the server: while offline it says
## why through `say` (else say_default, Main's toast), asks the server once and
## returns true; online it returns false and the caller goes on.
static func refuse(say: Callable = Callable()) -> bool:
	if Connectivity.shared().online(): return false
	say_reason(PlayerCopy.OFFLINE_NEEDS_CONNECTION, say)
	Connectivity.shared().check_now()
	return true

## The one way a refused tap says why: `text` goes to the screen's `say`, else Main's toast. A tap that is
## turned down (gated, locked, off, offline) never ends in a bare return; it calls this first.
static func say_reason(text: String, say: Callable = Callable()) -> void:
	var sink := say if say.is_valid() else say_default
	if sink.is_valid(): sink.call(text)

## Whether `button` is greyed out by a hold now.
static func held(button: BaseButton) -> bool:
	var existing := button.get_node_or_null(NodePath(NAME)) if button != null else null
	return existing != null and existing._held

func _enter_tree() -> void:
	var state: RefCounted = Connectivity.shared()
	if not state.changed.is_connected(_apply): state.changed.connect(_apply)
	var gate: RefCounted = OnlineGate.shared()
	if not gate.changed.is_connected(_apply): gate.changed.connect(_apply)
	if not _button.gui_input.is_connected(_on_input): _button.gui_input.connect(_on_input)
	_apply()

func _exit_tree() -> void:
	var state: RefCounted = Connectivity.shared()
	if state.changed.is_connected(_apply): state.changed.disconnect(_apply)
	var gate: RefCounted = OnlineGate.shared()
	if gate.changed.is_connected(_apply): gate.changed.disconnect(_apply)

## Whether a reason this button greys for holds now.
func _blocked() -> bool:
	if _offline and not Connectivity.shared().online(): return true
	return _platform and OnlineGate.shared().platform_reason() != OnlineGate.OPEN

func _apply(_open: bool = true) -> void:
	if not is_instance_valid(_button): return
	var blocked := _blocked()
	if blocked and not _button.disabled:
		_button.disabled = true
		_held = true
	elif not blocked and _held:
		_held = false
		_button.disabled = false
	_dim()

## What a button draws as its own children (an icon slot, a chevron, a content
## row) fades with it while held; its own text and fill take its disabled look.
func _dim() -> void:
	var faded := _held
	if faded == _faded: return
	_faded = faded
	for child: Node in _button.get_children():
		if child is CanvasItem: (child as CanvasItem).modulate.a = DIM if faded else 1.0

## A tap on the greyed button: pressed and lifted on it without moving like a
## scroll. A drag through a list that starts on it says nothing.
func _on_input(event: InputEvent) -> void:
	if not _held and not (_button.disabled and not _reason.is_empty()): return
	var touch: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch
	if not touch: return
	var at: Vector2 = event.position
	if event.pressed:
		_pressed_at = at
		return
	var started := _pressed_at
	_pressed_at = Vector2.INF
	if started == Vector2.INF or started.distance_to(at) > TAP_SLOP or not TapReach.takes(_button, at): return
	var now := Time.get_ticks_msec()
	if now - _last_tap < TAP_GAP_MS: return
	_last_tap = now
	if not _held: say_reason(_reason, _say)
	elif _offline and not Connectivity.shared().online(): refuse(_say)
	else: OnlineGate.shared().tap(OnlineGate.shared().platform_reason())
