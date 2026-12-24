extends RefCounted
## What a typed message does from a tap on Send to the room: read the player's chat status once (age answered, paused or
## not), ask the age question before the first message, mark this seat a reader, send with one client id that a retry
## after no answer reuses, and say in one calm line why a refusal happened. The in-game bar and the room drawer both send
## through here, so there is one chat and one set of rules. The service is services/typed_chat.gd; the rules are
## typed_chat_rules.gd. Every call is dark while the server's typed chat flag is off (Rules.available).
const TypedChat = preload("res://services/typed_chat.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const AgeCard = preload("res://presentation/typed_chat_age.gd")
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
signal status_changed
## A message was hidden or shown again here (a report went out or failed).
signal messages_changed
## A send is over, with what send() answers: the drawer that began it may be gone (its page was redrawn), the new one hears it.
signal send_ended(result: Dictionary)
var room_id := ""
var typed: RefCounted
## Callable(String): the screen's toast.
var toast: Callable
## Callable() -> Control: where the age card opens.
var card_parent: Callable
var status: Dictionary = {}
## The room page drawer's state across page redraws: open, and the newest message id it showed.
var drawer_open := false
var drawer_seen := 0
## Its unsent words and caret too, the frame a redraw took the field away while it was typed in, and whether a send is out.
var draft := ""
var draft_caret := 0
var typing_cut_at := -1
var sending := false
var _retry := {}
## message id -> the key of a report that got no answer, so its retry lands once.
var _report_keys := {}
var _status_busy := false

func _init(service: RefCounted, room: String) -> void:
	typed = service
	room_id = room

## The server's judgement of the room, and until it has judged one (no message or ready mark yet) what this phone already knows:
## a public duel's room is a stranger's, so its shield and quick-only rules show from the first look.
func tier() -> String:
	var judged := TypedChat.room_tier(room_id)
	return judged if not judged.is_empty() or RoomPartnerNames.presence_shown(room_id) else "strangers"

func messages() -> Array:
	return TypedChat.messages(room_id)

## The mode the field shows now (Rules.mode) from what is known; the plain field before the status is read.
func mode() -> String:
	return Rules.mode(status, tier()) if not status.is_empty() else Rules.MODE_FIELD

## Reads the status once, and again whenever asked (a pause may have ended). Keeps the old one when the read fails.
func refresh() -> Dictionary:
	if _status_busy: return status
	_status_busy = true
	var reply: Dictionary = await typed.refresh_status()
	_status_busy = false
	if reply.get("ok", false):
		status = {"age_set": reply.age_set, "strangers": reply.strangers, "restricted": reply.restricted}
	elif typed.restricted.size() > 0:
		status["restricted"] = typed.restricted.duplicate()
	status_changed.emit()
	return status

## This seat reads typed chat: without it the friend's text is not shown to this phone. Asked as often as a screen looks; the
## service sends it once, and again only a while after it failed.
func ready() -> void:
	if not TypedChat.seat_ready(room_id): await typed.ready(room_id)

## Sends `text`. Returns {ok, message} or {ok: false, line, kind} where `line` is the calm line to show ("" for none) and
## `kind` is "age", "restricted", "quick_only" or "refused". The text is the caller's to keep on a refusal.
func send(text: String, opener: Control = null, place: Dictionary = {}) -> Dictionary:
	sending = true
	var typed_then := draft.strip_edges(false, true)
	var result: Dictionary = await _deliver(text, opener, place)
	sending = false
	# Only the words typed on since stay in the draft.
	if result.ok and TypedChat.clean(typed_then) == text and draft.begins_with(typed_then): draft = draft.substr(typed_then.length()).strip_edges(true, false)
	send_ended.emit(result)
	return result

func _deliver(text: String, opener: Control, place: Dictionary) -> Dictionary:
	if status.is_empty(): await refresh()
	if not bool(status.get("age_set", false)):
		var answered := await _ask_age(opener)
		if not answered: return {"ok": false, "line": "", "kind": "age"}
	var now_mode := mode()
	if now_mode == Rules.MODE_RESTRICTED: return {"ok": false, "line": "", "kind": "restricted"}
	if now_mode == Rules.MODE_QUICK_ONLY: return {"ok": false, "line": Rules.refusal_line("chat_quick_only"), "kind": "quick_only"}
	var same: bool = _retry.get("text", "") == text
	var reply: Dictionary = await typed.send(room_id, text, str(_retry.get("client_id", "")) if same else "", place)
	if reply.get("ok", false):
		_retry = {}
		return {"ok": true, "message": reply.message}
	var code := str(reply.get("code", ""))
	# No answer at all: the same text goes again under the same id, so a retry lands once.
	_retry = {"text": text, "client_id": str(reply.get("client_id", ""))} if int(reply.get("status", 0)) == 0 or code in ["typed_chat_unavailable", "request_cancelled"] else {}
	if code == "chat_age_required":
		status["age_set"] = false
		status_changed.emit()
		return {"ok": false, "line": "", "kind": "age"}
	if code in ["chat_restricted", "chat_filtered"] and not typed.restricted.is_empty():
		status["restricted"] = typed.restricted.duplicate()
		status_changed.emit()
		# A message that earned a pause: the field now says so; the calm line still names this one.
		if code == "chat_restricted": return {"ok": false, "line": "", "kind": "restricted"}
	if code == "chat_quick_only":
		status["age_set"] = true
		status["strangers"] = false
		status_changed.emit()
	return {"ok": false, "line": Rules.refusal_line(code), "kind": "refused"}

## Reports a friend's message: it hides here at once, then goes out; a toast says how it went. True when the server took it.
func report(message: Dictionary, reason: String) -> bool:
	var id := int(message.get("id", 0))
	TypedChat.hide_local(room_id, id)
	messages_changed.emit()
	var reply: Dictionary = await typed.report(room_id, id, reason, str(_report_keys.get(id, "")))
	var ok: bool = reply.get("ok", false)
	if ok:
		_report_keys.erase(id)
	else:
		_report_keys[id] = str(reply.get("key", ""))
		TypedChat.unhide_local(room_id, id)
		messages_changed.emit()
	if toast.is_valid(): toast.call(PlayerCopy.TYPED_REPORTED if ok else PlayerCopy.TYPED_REPORT_FAILED)
	return ok

func _ask_age(opener: Control) -> bool:
	var parent: Control = card_parent.call() if card_parent.is_valid() else null
	if not is_instance_valid(parent): return false
	var card := AgeCard.new()
	var answered: bool = await card.ask(parent, typed, toast, opener)
	if answered:
		await refresh()
	return answered
