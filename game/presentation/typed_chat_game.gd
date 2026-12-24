extends Node
## Typed chat inside a level (boards 1a, 1c, 2, 3, 5, 6): owns the bar (typed_chat_bar.gd), the flow (typed_chat_flow.gd) and
## the friend's typed lines over their pip, for relay_preview.gd, which hands in what it knows through `Host`. One entry
## point for both ways in: the chat button (`open`, with the quick chips) and a tap on a friend's bubble or its reply arrow
## (`open_reply`, marked "Replying to <name>"); both land in the same field. A sent text shows as the pip's normal bubble.
## Nothing happens unless `available()`: the server's typed chat flag, a live turn in a chat room.
const Bar = preload("res://presentation/typed_chat_bar.gd")
const Flow = preload("res://presentation/typed_chat_flow.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const Safety = preload("res://presentation/typed_chat_safety.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const TypedChat = preload("res://services/typed_chat.gd")
const POLL_SECONDS := 1.0
## room id -> the newest friend message id already shown as a bubble (kept across turns and redraws).
static var _shown: Dictionary = {}
## What the screen gives: Callables, so tests drive this without a level.
## supported: Callable() -> bool (the server offers typed chat); hud: Callable() -> Control; slots: Callable() -> {"mine": "p0", "friend": "p1"}; live: Callable() -> bool;
## bubbles: the quick chat player (show_text(slot, text, on_reply, on_hold), either callable may be none); answering: Callable(slot, on) keeps a bubble up and glowing;
## clear: Callable(slot) drops a bubble; place: Callable() -> {"revision", "tick"} for a sent line; revision: Callable() -> int, the
## room revision of the friend's turn now replayed (-1 for none); block: Callable() asks to block the friend; toast: Callable(String); pick: Callable(Array) a quick chip; parent: Callable() -> Control
var host: Dictionary = {}
var service: RefCounted
var room_id := ""
var partner := ""
var flow: Flow
var bar: Bar
var settings: Dictionary = {}
var _timer: Timer
var _answering := ""
## Ids of the replay lines already shown in the stretch now playing (one turn, from `_from` on), and the last tick seen.
var _replayed: Dictionary = {}
var _last_tick := -1
var _last_revision := -1
var _from := 0
var _sheet: CanvasLayer
## The id of the friend line now over their pip.
var _bubble_id := 0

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
	flow.messages_changed.connect(_hide_reported)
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
	bar.shield_tapped.connect(func() -> void: host.toast.call(PlayerCopy.TYPED_STRANGER_RULES))
	bar.paused_tapped.connect(func() -> void: host.toast.call(bar.field.paused_note()))
	bar.closed.connect(_stop_answering)
	return bar

## The chat button: opens the bar with the quick chips (1a).
func open() -> void:
	_open({})

## A tap on the friend's bubble or reply arrow: the same bar, marked with who and what is answered (1c).
func open_reply(message: Dictionary) -> void:
	if available():
		_stop_answering()
		_answering = str(host.slots.call().get("friend", ""))
		if not _answering.is_empty(): host.answering.call(_answering, true)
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

## The tapped bubble goes back to fading once the reply field closes.
func _stop_answering() -> void:
	if _answering.is_empty(): return
	host.answering.call(_answering, false)
	_answering = ""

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

## Send: through the flow; the text shows as the pip's own bubble. The bar closes unless the player typed on meanwhile. A
## refusal keeps the text and says why in one calm line.
func _send(text: String) -> void:
	if not is_open(): return
	var field = bar.field
	field.set_busy(true)
	var typed_then: String = field.input.text
	var result: Dictionary = await flow.send(text, bar, host.place.call())
	if not is_instance_valid(bar): return
	_apply_mode()
	var left := Rules.typed_since(typed_then, field.input.text)
	field.finish(bool(result.get("ok", false)), str(result.get("line", "")), left)
	if not result.get("ok", false): return
	var slots: Dictionary = host.slots.call()
	host.bubbles.call(str(slots.get("mine", "")), text, Callable(), Callable())
	if left.is_empty(): close()
	else: _stop_answering()

## Once a second: marks this seat a reader (or the server never sends it the friend's lines), and in a live turn shows the
## newest friend line that arrived since the last one shown, with a reply arrow. A line said on a tick of the replayed turn
## or one before it belongs to that turn's replay (note_state), never here.
func tick() -> void:
	if flow == null or not bool(host.supported.call()): return
	flow.ready()
	if not available(): return
	_apply_mode()
	var replayed := int(host.revision.call())
	var newest: Dictionary = Rules.last_from_friend(flow.messages().filter(func(message: Dictionary) -> bool:
		var place: Dictionary = message.get("place", {})
		return not place.has("tick") or int(place.revision) > replayed))
	if newest.is_empty() or int(newest.id) <= int(_shown.get(room_id, 0)): return
	_shown[room_id] = int(newest.id)
	var slots: Dictionary = host.slots.call()
	if str(slots.get("friend", "")).is_empty(): return
	_show_friend(str(slots.friend), newest)

## A friend's typed line over their pip: a tap answers it while typing is open (none while their turn is only watched, so
## it has no arrow then), a long press offers Report and Block.
func _show_friend(slot: String, message: Dictionary) -> void:
	var line := message.duplicate(true)
	_bubble_id = int(line.get("id", 0))
	var answer := func() -> void: open_reply(line)
	host.bubbles.call(slot, str(line.text), answer if available() else Callable(), func() -> void: report_menu(line))

## The friend's lines of the turn now replayed, each when its tick comes (the way a quick line shows from its recorded tick).
## Called after every shown tick, `at` being the tick of the friend's own turn: the take-over goes on from where the watching
## stopped. After any jump (another turn, one begun again, a skip) only the lines from there on show, never the ones passed.
## The text lives only in the room's chat, never in the recording.
func note_tick(at: int) -> void:
	if service == null or room_id.is_empty() or not bool(host.supported.call()): return
	arrive()
	var revision := int(host.revision.call())
	if at != _last_tick + 1 or revision != _last_revision:
		_replayed.clear()
		_from = at - 1
	_last_tick = at
	_last_revision = revision
	if revision < 0: return
	var friend := str(host.slots.call().get("friend", ""))
	if friend.is_empty(): return
	var due: Array = TypedChat.replay_lines(room_id, revision, _from, at - 1).filter(func(message: Dictionary) -> bool: return not _replayed.has(int(message.id)))
	if due.is_empty(): return
	for message: Dictionary in due: _replayed[int(message.id)] = true
	_show_friend(friend, due[-1])

## Long press: Report and Block for this friend message.
func report_menu(message: Dictionary) -> void:
	if flow == null or is_instance_valid(_sheet): return
	_sheet = Safety.open(host.parent.call(), flow, message, partner, host.block)

## A reported line leaves its bubble at once (the message is hidden here); a failed report leaves it be.
func _hide_reported() -> void:
	if _bubble_id == 0 or TypedChat.messages(room_id).any(func(message: Dictionary) -> bool: return int(message.id) == _bubble_id): return
	_bubble_id = 0
	var slot := str(host.slots.call().get("friend", ""))
	if not slot.is_empty(): host.clear.call(slot)
	# A reply bar still marked with the reported line goes with it.
	if not _answering.is_empty(): close()

## A turn is played or watched here: starts reading the room's messages, once. The screen calls it on every tick; the
## timer does the rest.
func arrive() -> void:
	if flow != null or service == null or room_id.is_empty(): return
	_ensure()
	tick()
