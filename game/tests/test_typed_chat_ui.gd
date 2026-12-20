extends SceneTree
## Typed chat screens: the rules (typed_chat_rules.gd), the one field (calm line keeps the text, paused field with its end
## date, shield, one send per tap), the flow (age first, one client id for a retry, a refusal's line), the age card, the bar
## (chips and field, replying), the room drawer (closed by default, unread dot, swipe, nothing else moves), the replyable
## bubble, and the game's wiring (dark while the flag is off, a sent text becomes the pip's bubble, a friend's line once).
const TypedChat = preload("res://services/typed_chat.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const Field = preload("res://presentation/typed_chat_field.gd")
const Flow = preload("res://presentation/typed_chat_flow.gd")
const Bar = preload("res://presentation/typed_chat_bar.gd")
const Drawer = preload("res://presentation/typed_chat_drawer.gd")
const AgeCard = preload("res://presentation/typed_chat_age.gd")
const Game = preload("res://presentation/typed_chat_game.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ROOM := "AbCdEfGhIjKlMnOpQrStUv"

var checks := 0
var failures := 0
var root_control: Control

class FakeApi extends RefCounted:
	var sent: Array = []
	var replies: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "no_reply"}

func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)

func _message(id: int, text: String, mine := false) -> Dictionary:
	return {"id": float(id), "mine": mine, "text": text, "at": 1.7e12}

func _view(messages: Array, tier: Variant = "friends", ready := true) -> Dictionary:
	return {"schema_version": 1.0, "tier": tier, "seat_ready": ready, "messages": messages}

func _status(age_set := true, strangers := true, restricted: Variant = null) -> Dictionary:
	var data := {"schema_version": 1.0, "age_set": age_set, "strangers": strangers}
	if restricted != null: data["restricted"] = restricted
	return {"ok": true, "status": 200, "data": data}

func _sent_ok(id: int, text: String) -> Dictionary:
	return {"ok": true, "status": 200, "data": {"schema_version": 1.0, "tier": "friends", "message": _message(id, text, true)}}

func _run() -> void:
	TypedChat.store_path = "user://typed_chat_ui_test_%d.cfg" % Time.get_ticks_usec()
	TypedChat.clear()
	root_control = Control.new()
	root_control.size = Vector2(1200, 540)
	root.add_child(root_control)
	_rules()
	_field()
	await _flow()
	await _age()
	await _bar()
	await _drawer()
	_bubble()
	await _game()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TypedChat.store_path))
	TypedChat.clear()
	RoomsApi.typed_chat_supported = false
	print("AFTER YOU TYPED CHAT UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _rules() -> void:
	var now := {"age_set": true, "strangers": true, "restricted": {}}
	_check(Rules.mode(now, "friends") == Rules.MODE_FIELD and Rules.mode(now, "strangers") == Rules.MODE_FIELD, "A 13 or over player types in every room")
	_check(Rules.mode({"age_set": true, "strangers": false, "restricted": {}}, "strangers") == Rules.MODE_QUICK_ONLY and Rules.mode({"age_set": true, "strangers": false, "restricted": {}}, "friends") == Rules.MODE_FIELD, "An under 13 player has quick lines only with strangers")
	_check(Rules.mode({"age_set": false, "strangers": false, "restricted": {}}, "strangers") == Rules.MODE_FIELD, "The field shows before the age question (the first send asks)")
	_check(Rules.mode({"age_set": true, "strangers": true, "restricted": {"until": 1, "reason": "filter"}}, "friends") == Rules.MODE_RESTRICTED, "A pause swaps the field")
	_check(Rules.until_text(1766188800000) == "Dec 20" and Rules.until_text(1766188800) == "Dec 20", "The end date reads in milliseconds or seconds")
	_check(Rules.paused_line({"reason": "filter"}) != Rules.paused_line({"reason": "reports"}) and Rules.paused_line({"reason": "report_upheld"}) == Rules.paused_line({"reason": "reports"}) and Rules.paused_line({"reason": "safety"}).contains("Quick lines still work"), "Each pause has a short reason and says quick lines work")
	_check(Rules.refusal_line("chat_filtered") == PlayerCopy.TYPED_CANT_SEND and Rules.refusal_line("chat_filtered_contact") == PlayerCopy.TYPED_CANT_SEND and Rules.refusal_line("chat_rate_limited") == PlayerCopy.TYPED_SLOW_DOWN and Rules.refusal_line("chat_age_required").is_empty() and Rules.refusal_line("name_filter_unavailable") == PlayerCopy.TYPED_UNAVAILABLE and Rules.refusal_line("typed_chat_unavailable") == PlayerCopy.TYPED_UNAVAILABLE, "Every refusal has one calm line")
	_check(Rules.unread([_message(1, "a"), _message(2, "b", true), _message(3, "c")], 1) == 1 and Rules.unread([_message(1, "a")], 1) == 0 and Rules.last_from_friend([_message(1, "a"), _message(2, "b", true)]).get("id") == 1, "Unread counts the friend's newer lines only")
	_check(not Rules.available(false, true), "Nothing exists while the server's flag is off")
	_check(Rules.available(true, true) and not Rules.available(true, false), "Typing needs the flag and a chat room")
	_check(Rules.CHIPS.size() == 6 and Rules.CHIPS.all(func(id: int) -> bool: return not (load("res://core/physical/chat_lines.gd").phrase(id) as Dictionary).is_empty()), "Each chip is a real quick line")

func _field() -> void:
	var field := Field.new("Write to Sam")
	root_control.add_child(field)
	var sent: Array = []
	field.submitted.connect(func(text: String) -> void: sent.append(text))
	field.input.text = "  Meet   you at the bridge!  "
	field.send_button.pressed.emit()
	_check(sent == ["Meet you at the bridge!"], "Send gives the cleaned text")
	field.set_busy(true)
	field.send_button.pressed.emit()
	field.input.text_submitted.emit("x")
	_check(sent.size() == 1, "A second tap while one is on its way does nothing")
	field.finish(false, PlayerCopy.TYPED_CANT_SEND)
	_check(field.input.text == "  Meet   you at the bridge!  " and field.calm_text() == PlayerCopy.TYPED_CANT_SEND and not field.send_button.disabled, "A refusal keeps the text and shows one calm line")
	_check(field.get_node("TypedChatCalm").get_combined_minimum_size().x > 250.0, "The calm line is one readable line, never a sliver")
	field.input.text_changed.emit("z")
	_check(field.calm_text().is_empty(), "Typing again clears the calm line")
	field.input.text = "ok"
	field.set_reply("Sam", "Wait for me!")
	_check(field.replying() and field.get_node("TypedChatReplying").visible, "Replying shows the pill")
	field.finish(true)
	_check(field.input.text.is_empty() and not field.replying(), "A sent message clears the field and the reply")
	field.set_shield(true)
	_check(field.get_node("TypedChatRow/TypedChatInput/TypedChatShield").visible, "A stranger room shows the shield")
	field.set_mode(Rules.MODE_RESTRICTED, {"until": 1766188800000, "reason": "filter"})
	_check(not field.input.visible and field.get_node("TypedChatRow/TypedChatPaused").visible and field.get_node("TypedChatRow/TypedChatPaused").find_child("TypedChatBackOn", true, false).text == "Back on Dec 20" and not field.send_button.visible, "A pause swaps the field for the reason and the end date")
	field.set_mode(Rules.MODE_QUICK_ONLY)
	_check(not field.find_child("TypedChatBackOnChip", true, false).visible and field.get_node("TypedChatRow/TypedChatPaused").visible, "Quick lines only has no date")
	field.set_mode(Rules.MODE_FIELD)
	field.set_shield(false)
	_check(field.input.visible and not field.get_node("TypedChatRow/TypedChatInput/TypedChatShield").visible, "The field comes back")
	field.free()

func _flow() -> void:
	var api := FakeApi.new()
	var chat := TypedChat.new(api)
	var flow := Flow.new(chat, ROOM)
	var toasts: Array = []
	flow.toast = func(line: String) -> void: toasts.append(line)
	flow.card_parent = func() -> Control: return null
	api.replies = [_status(false, false)]
	var first: Dictionary = await flow.send("hello")
	_check(not first.ok and first.kind == "age" and api.sent.size() == 1, "No age answer yet: the question comes first and nothing is sent")
	flow.status = {"age_set": true, "strangers": true, "restricted": {}}
	api.replies = [_sent_ok(7, "hello")]
	var sent: Dictionary = await flow.send("hello")
	_check(sent.ok and sent.message.id == 7 and api.sent[-1].path == "/v2/rooms/%s/chat" % ROOM, "A message goes to the room")
	api.replies = [{"ok": false, "status": 0, "code": "typed_chat_unavailable"}, _sent_ok(8, "again")]
	var lost: Dictionary = await flow.send("again")
	var id_one := str(api.sent[-1].body.client_id)
	var retried: Dictionary = await flow.send("again")
	_check(not lost.ok and lost.line == PlayerCopy.TYPED_UNAVAILABLE and retried.ok and str(api.sent[-1].body.client_id) == id_one, "A send with no answer is retried under the same id")
	api.replies = [{"ok": false, "status": 422, "code": "chat_filtered", "data": {}}]
	var refused: Dictionary = await flow.send("text me on 555 0142")
	_check(not refused.ok and refused.line == PlayerCopy.TYPED_CANT_SEND and refused.kind == "refused", "A filtered message says so calmly")
	api.replies = [{"ok": false, "status": 429, "code": "chat_rate_limited"}]
	_check((await flow.send("fast")).line == PlayerCopy.TYPED_SLOW_DOWN, "A rate limit says to slow down")
	api.replies = [{"ok": false, "status": 403, "code": "chat_restricted", "data": {"error": {"restricted": {"until": 1.9e12, "reason": "reports"}}}}]
	var paused: Dictionary = await flow.send("hi")
	_check(paused.kind == "restricted" and flow.mode() == Rules.MODE_RESTRICTED and flow.status.restricted.reason == "reports", "A pause on the server swaps the field at once")
	flow.status = {"age_set": true, "strangers": false, "restricted": {}}
	TypedChat.absorb(ROOM, _view([], "strangers"))
	var asked := api.sent.size()
	var quick: Dictionary = await flow.send("hi")
	_check(quick.kind == "quick_only" and api.sent.size() == asked, "An under 13 player in a stranger room sends nothing")
	TypedChat.forget(ROOM)

func _age() -> void:
	var api := FakeApi.new()
	var chat := TypedChat.new(api)
	var toasts: Array = []
	var card := AgeCard.new()
	var result := [null]
	var year: int = Time.get_date_dict_from_system(true).year
	var waiting := func() -> void: result[0] = await card.ask(root_control, chat, func(line: String) -> void: toasts.append(line))
	waiting.call()
	await process_frame
	var modal: Node = root_control.get_node_or_null("TypedChatAge")
	_check(modal != null, "The question opens as a pop-up card")
	var wheel = modal.find_child("YearWheel", true, false)
	_check(wheel.year == year - 10 and wheel.newest == year - 3 and wheel.oldest == year - 100, "The wheel starts ten years back and stops at 3 and 100")
	wheel.set_year(year - 10 + 40)
	_check(wheel.year == wheel.newest, "The wheel stays inside its years")
	wheel.set_year(year - 13)
	api.replies = [{"ok": false, "status": 0, "code": "x"}]
	modal.find_child("TypedAgeContinue", true, false).pressed.emit()
	await process_frame
	await process_frame
	_check(toasts == [PlayerCopy.PEOPLE_FAILED] and is_instance_valid(modal) and result[0] == null, "A failed answer keeps the card and says so")
	api.replies = [_status(true, true)]
	modal.find_child("TypedAgeContinue", true, false).pressed.emit()
	for _i in 6: await process_frame
	_check(api.sent[-1].path == "/v1/chat/age" and int(api.sent[-1].body.birth_year) == year - 13, "Continue sends the picked year once")
	var ready: Node = root_control.get_node_or_null("TypedChatReady")
	_check(ready != null and ready.find_children("TypedReadyRow*", "PanelContainer", true, false).size() == 2 and ready.find_children("On", "Control", true, false).size() == 2, "Thirteen or over: typing is on with friends and with others")
	ready.find_child("ModalConfirm", true, false).pressed.emit()
	for _i in 6: await process_frame
	_check(result[0] == true, "Got it finishes the question as answered")
	# Under 13: the second row is off. Not now declines.
	TypedChat._forget_local()
	var again := AgeCard.new()
	var second := [null]
	var waiting_two := func() -> void: second[0] = await again.ask(root_control, chat, Callable())
	waiting_two.call()
	await process_frame
	root_control.get_node("TypedChatAge").find_child("TypedAgeNotNow", true, false).pressed.emit()
	for _i in 8: await process_frame
	_check(second[0] == false, "Not now leaves it unanswered")
	var third := AgeCard.new()
	var last := [null]
	var waiting_three := func() -> void: last[0] = await third.ask(root_control, chat, Callable())
	waiting_three.call()
	await process_frame
	api.replies = [_status(true, false)]
	root_control.get_node("TypedChatAge").find_child("TypedAgeContinue", true, false).pressed.emit()
	for _i in 6: await process_frame
	var kid: Node = root_control.get_node_or_null("TypedChatReady")
	_check(kid != null and kid.find_children("Off", "Control", true, false).size() == 1 and kid.find_children("On", "Control", true, false).size() == 1, "Under 13: quick chat only with people you don't know")
	kid.find_child("ModalConfirm", true, false).pressed.emit()
	for _i in 6: await process_frame
	TypedChat._forget_local()

func _bar() -> void:
	var bar := Bar.new()
	root_control.add_child(bar)
	var lines: Array = []
	var typed: Array = []
	var more := [0]
	bar.line_picked.connect(func(args: Array) -> void: lines.append(args))
	bar.typed.connect(func(text: String) -> void: typed.append(text))
	bar.more_pressed.connect(func() -> void: more[0] += 1)
	_check(not bar.visible, "Closed until the chat button asks")
	bar.open("Write to Sam")
	await process_frame
	_check(bar.visible and bar.chips_shown() and bar.chips.get_child_count() == 7 and bar.chips.get_node("ChipMore").get_child_count() == 0 and bar.field.input.placeholder_text == "Write to Sam", "1a: a slim chip row over the field")
	bar.chips.get_node("Chip14").pressed.emit()
	bar.chips.get_node("ChipMore").pressed.emit()
	_check(lines == [[14]] and more[0] == 1, "A chip says its line; the dots open the full list")
	_check(bar.chips.get_children().all(func(chip: Button) -> bool: return chip.custom_minimum_size.y >= 56.0), "Chips are big enough to tap")
	bar.field.input.text = "Meet you at the bridge!"
	bar.field.send_button.pressed.emit()
	_check(typed == ["Meet you at the bridge!"], "The field sends typed text")
	_check(bar.get_node("TypedChatPanel").position.y + bar.get_node("TypedChatPanel").size.y <= bar.size.y + 0.5, "The bar sits at the bottom edge")
	bar.close()
	bar.open("Write to Sam", {"name": "Sam", "text": "Wait for me!", "color": "mint"})
	await process_frame
	_check(not bar.chips_shown() and bar.field.replying() and bar.field.get_node("TypedChatReplying").find_child("*", true, false) != null, "1c: the same field, marked Replying, chips tucked away")
	bar.get_node("TypedChatPanel").find_child("TypedChatLines", true, false).pressed.emit()
	_check(bar.chips_shown(), "The lines button brings the chips back")
	var shut := [0]
	bar.closed.connect(func() -> void: shut[0] += 1)
	bar.get_node("TypedChatPanel").find_child("TypedChatClose", true, false).pressed.emit()
	_check(not bar.visible and shut[0] == 1 and not bar.field.replying(), "X closes and forgets the reply")
	bar.free()

func _drawer() -> void:
	RoomsApi.typed_chat_supported = true
	var api := FakeApi.new()
	var flow := Flow.new(TypedChat.new(api), ROOM)
	flow.toast = func(_line: String) -> void: pass
	flow.status = {"age_set": true, "strangers": true, "restricted": {}}
	TypedChat.absorb(ROOM, _view([_message(1, "Ready when you are!"), _message(2, "Okay, coming now", true), _message(3, "I'm at the bridge")]))
	var drawer := Drawer.new()
	drawer.reduced_motion = true
	root_control.add_child(drawer)
	var neighbours := root_control.get_children().size()
	drawer.build(flow, "Sam")
	drawer.size = root_control.size
	await process_frame
	_check(not drawer.is_open() and drawer.get_node("DrawerPanel").position.x < 0.0 and drawer.get_node("DrawerTab").position.x >= -1.0, "4b: closed by default, only the tab shows")
	_check(drawer.get_node("DrawerTab/TabUnread").visible and drawer.get_node("DrawerTab/TabUnread").text == "2" and drawer.unread_count() == 2, "The tab carries an unread dot with the count")
	_check(root_control.get_children().size() == neighbours + 0 or root_control.get_children().size() == neighbours, "Nothing else on the page changes")
	_check(drawer.get_node("DrawerTab").get_index() > drawer.get_node("DrawerEdge").get_index(), "The tab sits above the edge strip, so all of it takes taps")
	drawer.get_node("DrawerTab").pressed.emit()
	await process_frame
	_check(drawer.is_open() and absf(drawer.get_node("DrawerPanel").position.x) < 0.5 and not drawer.get_node("DrawerTab/TabUnread").visible and flow.drawer_open and flow.drawer_seen == 3, "4c: the tab opens the drawer, the dot clears")
	_check(drawer.get_node("DrawerPanel").find_children("DrawerMessage*", "HBoxContainer", true, false).size() == 3, "The room's messages show")
	_check(drawer.field.input.placeholder_text == "Write to Sam", "The field is addressed to the friend")
	drawer.get_node("DrawerTab").pressed.emit()
	_check(drawer.is_open(), "The release that ends a swipe is not a tap")
	drawer._opened_at = -1000
	drawer.get_node("DrawerTab").pressed.emit()
	_check(not drawer.is_open() and not flow.drawer_open, "The tab closes it again")
	drawer._swipe_from = Vector2(4, 300)
	drawer._swiping = true
	drawer._check_swipe(Vector2(60, 300), true)
	_check(drawer.is_open(), "A swipe from the left edge opens it")
	drawer.close()
	TypedChat.absorb(ROOM, _view([_message(4, "Here!")]))
	drawer._refresh_messages()
	_check(drawer.unread_count() == 1 and drawer.get_node("DrawerTab/TabUnread").visible, "A new line while closed lights the dot")
	flow.status = {"age_set": true, "strangers": true, "restricted": {"until": 1.9e12, "reason": "filter"}}
	drawer.apply_mode()
	_check(not drawer.field.input.visible, "A pause shows its reason in the drawer too")
	await process_frame
	_check(drawer.get_node("DrawerPanel").size.x <= drawer.panel_width() + 8.0 and drawer.get_node("DrawerPanel").get_combined_minimum_size().x <= drawer.panel_width(), "A paused drawer keeps its width: the reason wraps")
	flow.status = {"age_set": true, "strangers": true, "restricted": {}}
	TypedChat.absorb(ROOM, _view([], "strangers"))
	drawer.apply_mode()
	_check(drawer.field.get_node("TypedChatRow/TypedChatInput/TypedChatShield").visible, "A stranger room shows the shield")
	drawer.free()
	TypedChat.forget(ROOM)

func _bubble() -> void:
	var plain := ChatBubble.make("Wait up!", "peach")
	var reply := ChatBubble.make("Wait up!", "peach")
	reply.make_replyable()
	var taps := [0]
	reply.tapped.connect(func() -> void: taps[0] += 1)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	reply._tap_input(tap)
	_check(reply.size.x > plain.size.x and taps[0] == 1 and plain.mouse_filter == Control.MOUSE_FILTER_IGNORE and reply.mouse_filter == Control.MOUSE_FILTER_STOP, "A friend's line ends in a reply arrow and a tap answers it; a quick line stays untappable")
	plain.free()
	reply.free()

func _game() -> void:
	var api := FakeApi.new()
	var spoken: Array = []
	var toasts: Array = []
	var live := [true]
	var game := Game.new()
	game.service = TypedChat.new(api)
	game.room_id = ROOM
	game.partner = "Sam"
	root.add_child(game)
	var hud := Control.new()
	hud.size = Vector2(1200, 540)
	root.add_child(hud)
	game.host = {
		"live": func() -> bool: return live[0],
		"supported": func() -> bool: return RoomsApi.typed_chat_supported,
		"hud": func() -> Control: return hud,
		"parent": func() -> Control: return root_control,
		"toast": func(line: String) -> void: toasts.append(line),
		"slots": func() -> Dictionary: return {"mine": "p0", "friend": "p1"},
		"bubbles": func(slot: String, text: String, on_reply: Callable) -> void: spoken.append([slot, text, on_reply.is_valid()]),
		"pick": func(_args: Array) -> bool: return true,
		"more": func() -> void: pass,
	}
	RoomsApi.typed_chat_supported = false
	game.open()
	_check(not game.is_open() and not game.available(), "Dark while the server's flag is off")
	RoomsApi.typed_chat_supported = true
	TypedChat.absorb(ROOM, _view([_message(1, "Wait up!")]))
	game.arrive()
	game.tick()
	_check(spoken == [["p1", "Wait up!", true]], "The friend's line shows once over their pip, with a reply arrow")
	game.tick()
	_check(spoken.size() == 1, "The same line never pops twice")
	api.replies = [_status(true, true), {"ok": true, "status": 200, "data": _view([], "friends", true)}]
	game.open()
	for _i in 4: await process_frame
	_check(game.is_open() and game.bar.chips_shown(), "The chat button opens the bar with the chips")
	game.close()
	game.open_reply(TypedChat.messages(ROOM)[0])
	for _i in 4: await process_frame
	_check(game.is_open() and game.bar.field.replying() and not game.bar.chips_shown(), "Tapping the friend's bubble opens the same bar, replying")
	api.replies = [_sent_ok(9, "Okay, I am coming")]
	game.bar.field.input.text = "Okay, I am coming"
	game.bar.field.send_button.pressed.emit()
	for _i in 6: await process_frame
	_check(spoken[-1] == ["p0", "Okay, I am coming", false] and not game.is_open(), "A sent text is the pip's own bubble and the bar closes")
	game.open()
	for _i in 3: await process_frame
	api.replies = [{"ok": false, "status": 422, "code": "chat_filtered", "data": {}}]
	game.bar.field.input.text = "text me on 555 0142"
	game.bar.field.send_button.pressed.emit()
	for _i in 6: await process_frame
	_check(game.is_open() and game.bar.field.input.text == "text me on 555 0142" and game.bar.field.calm_text() == PlayerCopy.TYPED_CANT_SEND, "A refused text stays in the field with a calm line")
	game.flow.status = {"age_set": true, "strangers": true, "restricted": {"until": 1766188800000, "reason": "filter"}}
	game._apply_mode()
	toasts.clear()
	game.bar.field.paused_tapped.emit()
	_check(toasts.size() == 1 and toasts[0].contains("Back on Dec 20") and toasts[0].contains("Quick lines still work"), "A tap on the paused field says why, with the date")
	game.flow.status = {"age_set": true, "strangers": true, "restricted": {}}
	live[0] = false
	game.close()
	game.open()
	_check(not game.is_open(), "No bar when the turn is not live")
	game.queue_free()
	hud.queue_free()
	TypedChat.forget(ROOM)
