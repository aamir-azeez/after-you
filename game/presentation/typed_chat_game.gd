extends Node
## Typed chat inside a level (boards 1a, 1c, 2, 3, 5, 6): owns the bar (typed_chat_bar.gd), the flow (typed_chat_flow.gd) and
## the friend's typed lines over their pip, for relay_preview.gd, which hands in what it knows through `Host`. One entry
## point for both ways in: the chat button (`open`, with the quick chips) and a tap on a friend's bubble or its reply arrow
## (`open_reply`, marked "Replying to <name>"); both land in the same field. A sent text shows as the pip's normal bubble.
## Nothing happens unless `available()`: the server's typed chat flag, a live turn in a chat room.
const Bar = preload("res://presentation/typed_chat_bar.gd")
const Flow = preload("res://presentation/typed_chat_flow.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const TypedChat = preload("res://services/typed_chat.gd")
const POLL_SECONDS := 1.0
## room id -> the newest friend message id already shown as a bubble (kept across turns and redraws).
static var _shown: Dictionary = {}
## What the screen gives: Callables, so tests drive this without a level.
## supported: Callable() -> bool (the server offers typed chat); hud: Callable() -> Control; slots: Callable() -> {"mine": "p0", "friend": "p1"}; live: Callable() -> bool;
## bubbles: the quick chat player (show_text); toast: Callable(String); pick: Callable(Array) a quick chip; parent: Callable() -> Control
var host: Dictionary = {}
var service: RefCounted
var room_id := ""
var partner := ""
var flow: Flow
var bar: Bar
var settings: Dictionary = {}
var _timer: Timer

func _init() -> void:
	name = "TypedChatGame"

## Whether typing exists for this turn.
func available() -> bool:
	return Rules.available(bool(host.supported.call()), bool(host.live.call())) and service != null and not room_id.is_empty()

func _ensure() -> void:
	if flow != null: return
	flow = Flow.new(service, room_id)
	flow.toast = host.toast
	flow.card_parent = host.parent
	flow.status_changed.connect(_apply_mode)
	_timer = Timer.new()
	_timer.wait_time = POLL_SECONDS
	_timer.timeout.connect(tick)
	add_child(_timer)
	_timer.start()

func _bar() -> Bar:
	if bar != null and is_instance_valid(bar): return bar
	bar = Bar.new()
	bar.settings = settings
	var hud: Control = host.hud.call()
	hud.add_child(bar)
	bar.typed.connect(_send)
	bar.line_picked.connect(_chip)
	bar.more_pressed.connect(_more)
	bar.shield_tapped.connect(func() -> void: host.toast.call(PlayerCopy.TYPED_SHIELD_TOAST))
	bar.paused_tapped.connect(func() -> void: host.toast.call(bar.field.paused_note()))
	bar.closed.connect(func() -> void: pass)
	return bar

## The chat button: opens the bar with the quick chips (1a).
func open() -> void:
	_open({})

## A tap on the friend's bubble or reply arrow: the same bar, marked with who and what is answered (1c).
func open_reply(message: Dictionary) -> void:
	_open({"name": partner if not partner.is_empty() else "your friend", "text": str(message.get("text", "")), "color": _friend_color()})

func _open(reply: Dictionary) -> void:
	if not available(): return
	_ensure()
	var shown := _bar()
	shown.open(PlayerCopy.TYPED_WRITE_TO % (partner if not partner.is_empty() else "your friend"), reply)
	_apply_mode()
	await flow.refresh()
	flow.ready()
	_apply_mode()

func is_open() -> bool:
	return bar != null and is_instance_valid(bar) and bar.is_open()

func close() -> void:
	if is_open(): bar.close()

func _apply_mode() -> void:
	if bar == null or not is_instance_valid(bar): return
	var status: Dictionary = flow.status
	bar.field.set_mode(flow.mode(), status.get("restricted", {}))
	bar.field.set_shield(Rules.shielded(flow.tier()))

func _friend_color() -> String:
	var slots: Dictionary = host.slots.call()
	return "mint" if str(slots.get("friend", "")) == "p1" else "peach"

## A quick chip: the screen's own quick chat path (its cooldown and cap toasts), then the bar closes.
func _chip(args: Array) -> void:
	if bool(host.pick.call(args)): close()

func _more() -> void:
	close()
	host.more.call()

## Send: through the flow; the text shows as the pip's own bubble. A refusal keeps the text and says why in one calm line.
func _send(text: String) -> void:
	if not is_open(): return
	var field = bar.field
	field.set_busy(true)
	var result: Dictionary = await flow.send(text, bar)
	if not is_instance_valid(bar): return
	_apply_mode()
	field.finish(bool(result.get("ok", false)), str(result.get("line", "")))
	if not result.get("ok", false): return
	var slots: Dictionary = host.slots.call()
	host.bubbles.call(str(slots.get("mine", "")), text, Callable())
	_shown[room_id] = maxi(int(_shown.get(room_id, 0)), int(result.message.id))
	close()

## The friend's typed lines that arrived since the last one shown: the newest shows over their pip with a reply arrow.
func tick() -> void:
	if flow == null or not available(): return
	_apply_mode()
	var messages: Array = flow.messages()
	var newest: Dictionary = Rules.last_from_friend(messages)
	if newest.is_empty() or int(newest.id) <= int(_shown.get(room_id, 0)): return
	_shown[room_id] = int(newest.id)
	var slots: Dictionary = host.slots.call()
	if str(slots.get("friend", "")).is_empty(): return
	var tapped := newest.duplicate(true)
	host.bubbles.call(str(slots.friend), str(newest.text), func() -> void: open_reply(tapped))

## Called when a live turn starts or the screen draws: starts watching the room's messages.
func arrive() -> void:
	if not available(): return
	_ensure()
	tick()
