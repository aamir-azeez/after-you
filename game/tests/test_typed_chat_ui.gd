extends SceneTree
## Typed chat screens: the rules (typed_chat_rules.gd), the one field (calm line keeps the text, paused field with its end
## date, shield, one send per tap), the flow (age first, one client id for a retry, a refusal's line), the age card, the bar
## (chips and field, replying), the room drawer (closed by default, unread dot, swipe, nothing else moves), the replyable
## bubble, and the game's wiring (dark while the flag is off, a sent text becomes the pip's bubble, a friend's line once).
const TypedChat = preload("res://services/typed_chat.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const Field = preload("res://presentation/typed_chat_field.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const Flow = preload("res://presentation/typed_chat_flow.gd")
const Bar = preload("res://presentation/typed_chat_bar.gd")
const Drawer = preload("res://presentation/typed_chat_drawer.gd")
const AgeCard = preload("res://presentation/typed_chat_age.gd")
const Game = preload("res://presentation/typed_chat_game.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LongPress = preload("res://presentation/long_press.gd")
const QuickChatPlayer = preload("res://presentation/quick_chat_player.gd")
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
	_player()
	_copy()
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
	var go_button: Button = modal.find_child("TypedAgeContinue", true, false)
	_check(not wheel.picked and wheel.newest == year - 3 and wheel.oldest == year - 100, "The wheel opens with no year picked and stops at 3 and 100")
	_check(go_button.disabled, "Continue is disabled until a year is picked")
	var sent_before := api.sent.size()
	go_button.pressed.emit()
	await process_frame
	_check(api.sent.size() == sent_before and wheel.picked == false, "Nothing is sent while no year is picked")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	wheel._gui_input(wheel_down)
	_check(wheel.picked and wheel.year == wheel.newest and not go_button.disabled, "One wheel step picks the newest year and enables Continue")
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
	var kid_wheel = root_control.get_node("TypedChatAge").find_child("YearWheel", true, false)
	kid_wheel.set_year(year - 13)
	root_control.get_node("TypedChatAge").find_child("TypedAgeContinue", true, false).pressed.emit()
	for _i in 6: await process_frame
	var kid: Node = root_control.get_node_or_null("TypedChatReady")
	_check(kid != null and kid.find_children("Off", "Control", true, false).size() == 1 and kid.find_children("On", "Control", true, false).size() == 1, "Under 13: quick chat only with people you don't know")
	kid.find_child("ModalConfirm", true, false).pressed.emit()
	for _i in 6: await process_frame
	TypedChat._forget_local()

func _bar() -> void:
	const BackLayers := preload("res://presentation/back_layers.gd")
	var bar := Bar.new()
	root_control.add_child(bar)
	_check(not KeyboardLift.attached(bar.field.input), "The bar lifts its whole panel itself, so its field is not attached to the keyboard lift")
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
	_check(BackLayers.top(root_control) == bar, "Back is the open bar's")
	bar.get_node("TypedChatPanel").find_child("TypedChatClose", true, false).pressed.emit()
	_check(not bar.visible and shut[0] == 1 and not bar.field.replying(), "X closes and forgets the reply")
	_check(BackLayers.top(root_control) == null, "A closed bar leaves Back to the level")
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
	_check(KeyboardLift.attached(drawer.field.input), "The room drawer has no keyboard handling, so its field is attached to the keyboard lift")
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
	const BackLayers := preload("res://presentation/back_layers.gd")
	_check(BackLayers.close_top(root_control) and not drawer.is_open() and BackLayers.top(root_control) == null, "Back closes the open drawer, and a closed one leaves Back to the room")
	drawer.open()
	var wide_drawer := Drawer.new()
	wide_drawer.reduced_motion = true
	root_control.add_child(wide_drawer)
	wide_drawer.build(flow, "Sam")
	wide_drawer.size = Vector2(1900, 540)
	for _i in 3: await process_frame
	_check(wide_drawer.field.input.placeholder_text == "Write to Sam", "The field is addressed to the friend")
	wide_drawer.queue_free()
	var long_drawer := Drawer.new()
	long_drawer.reduced_motion = true
	root_control.add_child(long_drawer)
	long_drawer.build(flow, "Seedling 35 of the Hills")
	long_drawer.size = root_control.size
	for _i in 3: await process_frame
	_check(long_drawer.field.input.placeholder_text == PlayerCopy.TYPED_WRITE_SHORT, "A name too long for the narrow field says Write here")
	long_drawer.queue_free()
	var blocked := [0]
	drawer.block = func() -> void: blocked[0] += 1
	var friend_pill: Control = drawer.get_node("DrawerPanel").find_child("DrawerMessage1", true, false).get_child(0)
	var own_pill: Control = drawer.get_node("DrawerPanel").find_child("DrawerMessage2", true, false).get_child(0)
	_check(friend_pill.mouse_filter == Control.MOUSE_FILTER_PASS and own_pill.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Only the friend's lines take a long press, and a drag still scrolls")
	drawer.report_menu(TypedChat.messages(ROOM)[0])
	var sheet: Node = root_control.find_child("TypedChatActions", true, false)
	_check(sheet != null and sheet.find_child("TypedReport", true, false) != null, "A long press on a friend's line in the drawer offers Report and Block")
	sheet.find_child("TypedBlock", true, false).pressed.emit()
	_check(blocked[0] == 1, "Block in the drawer asks the screen's block question")
	await process_frame
	api.replies = [{"ok": true, "status": 200, "data": {}}]
	flow.report(TypedChat.messages(ROOM)[0], "spam")
	for _i in 2: await process_frame
	_check(drawer.get_node("DrawerPanel").find_children("DrawerMessage*", "HBoxContainer", true, false).size() == 2, "A reported line leaves the drawer at once")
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

## The game forgets the friend line it already showed (a new turn's first tick).
func _shown_reset(game: Node) -> void:
	Game._shown.clear()
	game._replayed.clear()

## A friend's bubble stays off your own pip's head; your own bubble does not avoid it.
func _player() -> void:
	var hud := Control.new()
	hud.size = Vector2(1200, 540)
	root.add_child(hud)
	var player := QuickChatPlayer.new()
	player.hud = hud
	var head := Rect2(400, 250, 110, 120)
	player.clear_of = func(slot: String) -> Array: return [head] if slot == "p1" else []
	var bubble := ChatBubble.make("Wait up!", "mint")
	hud.add_child(bubble)
	bubble.set_meta("slot", "p1")
	var tip: Vector2 = player._placed(Vector2(455, 330), bubble)
	_check(not Rect2(tip - Vector2(bubble.size.x * 0.5, bubble.size.y), Vector2(bubble.size.x, bubble.body_height())).intersects(head), "A friend's bubble never covers your own pip's head")
	_check(tip == Vector2(455, 330) and bubble._stretch > 0.0, "A lifted bubble's tail stretches down to its own pip: " + str([tip, bubble._stretch]))
	bubble.set_meta("slot", "p0")
	_check(player._placed(Vector2(455, 330), bubble) == Vector2(455, 330), "Your own bubble stays over your own pip")
	player.clear_of = func(_slot: String) -> Array: return [Rect2(0, 0, 1200, 540)]
	_check(player._placed(Vector2(455, 330), bubble) == Vector2(455, 330), "A bubble with no clear spot above stays on its pip")
	hud.queue_free()

## The stranger rule line says nothing about numbers; no typed line does.
func _copy() -> void:
	_check(PlayerCopy.TYPED_STRANGER_RULES == "No links or contact info here.", "The stranger rule line")
	var source := FileAccess.get_file_as_string("res://presentation/player_copy.gd")
	var typed_lines: Array = Array(source.split("\n")).filter(func(line: String) -> bool: return line.begins_with("const TYPED_"))
	_check(typed_lines.size() > 10 and typed_lines.all(func(line: String) -> bool: return not line.to_lower().contains("number")) and not source.contains("TYPED_ROOM_OFF"), "No typed line mentions numbers, and the unused room line is gone")

func _bubble() -> void:
	var plain := ChatBubble.make("Wait up!", "peach")
	var reply := ChatBubble.make("Wait up!", "peach")
	reply.make_replyable()
	var taps := [0, 0]
	reply.tapped.connect(func() -> void: taps[0] += 1)
	reply.held.connect(func() -> void: taps[1] += 1)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	reply.gui_input.emit(press)
	reply.gui_input.emit(release)
	_check(reply.size.x > plain.size.x and taps == [1, 0] and plain.mouse_filter == Control.MOUSE_FILTER_IGNORE and reply.mouse_filter == Control.MOUSE_FILTER_STOP, "A friend's line ends in a reply arrow and a short press answers it; a quick line stays untappable")
	# A held press fires once and its release is not a tap (the timer's callback is run by hand: no real waiting).
	var held := [0, 0]
	var sample := Control.new()
	var long_press: RefCounted = LongPress.attach(sample, func() -> void: held[0] += 1, func() -> void: held[1] += 1)
	long_press.handle(press)
	long_press._fire(long_press._turn)
	long_press.handle(release)
	_check(held == [1, 0] and long_press.fired, "A held press runs once and its release is no tap")
	long_press.handle(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(0, 40)
	long_press.handle(drag)
	long_press._fire(long_press._turn)
	long_press.handle(release)
	_check(held == [1, 0], "A drag cancels both the hold and the tap")
	reply.set_glow(true)
	_check(reply.glow, "A bubble being answered glows")
	sample.free()
	plain.free()
	reply.free()

func _game() -> void:
	var api := FakeApi.new()
	var spoken: Array = []
	var toasts: Array = []
	var live := [true]
	var glow: Array = []
	var cleared: Array = []
	var blocks := [0]
	var tick := [0]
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
		"bubbles": func(slot: String, text: String, on_reply: Callable, on_hold: Callable) -> void: spoken.append([slot, text, on_reply.is_valid() and on_hold.is_valid()]),
		"answering": func(slot: String, on: bool) -> void: glow.append([slot, on]),
		"clear": func(slot: String) -> void: cleared.append(slot),
		"block": func() -> void: blocks[0] += 1,
		"place": func() -> Dictionary: return {"revision": 5, "tick": tick[0]},
		"revision": func() -> int: return 4,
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
	_check(glow == [["p1", true]], "The tapped bubble stays up and glows while the reply is written")
	api.replies = [_sent_ok(9, "Okay, I am coming")]
	game.bar.field.input.text = "Okay, I am coming"
	tick[0] = 37
	game.bar.field.send_button.pressed.emit()
	for _i in 6: await process_frame
	_check(api.sent[-1].body.get("place") == {"revision": 5, "tick": 37}, "A sent line says which turn and tick it was said on")
	_check(glow[-1] == ["p1", false], "The glow ends when the field closes")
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
	# Replay: the friend's line of turn 4 shows at its tick, once, and again when the turn restarts.
	spoken.clear()
	var placed := _message(20, "Almost there")
	placed["place"] = {"revision": 4.0, "tick": 10.0}
	var stray := _message(21, "Later")
	stray["place"] = {"revision": 6.0, "tick": 2.0}
	TypedChat.absorb(ROOM, _view([_message(1, "Wait up!"), _message(9, "Okay, I am coming", true), placed, stray]))
	game.note_state({"tick": 10})
	_check(spoken.is_empty(), "A line is not shown before its tick")
	game.note_state({"tick": 11})
	game.note_state({"tick": 12})
	_check(spoken == [["p1", "Almost there", true]], "A friend's typed line shows at the tick it was sent, once")
	game.note_state({"tick": 1})
	game.note_state({"tick": 11})
	_check(spoken.size() == 2, "A restarted turn plays its lines again")
	_shown_reset(game)
	spoken.clear()
	game.tick()
	_check(spoken.is_empty() or spoken[0][1] != "Almost there", "A line with a replay tick is not shown at once as a live line")
	# Report: long press opens the sheet; Block asks the screen; Report hides the line and sends it.
	var message: Dictionary = TypedChat.messages(ROOM).filter(func(m: Dictionary) -> bool: return int(m.id) == 20)[0]
	game._bubble_id = 20
	game.report_menu(message)
	var sheet: Node = hud.find_child("TypedChatActions", true, false)
	if sheet == null: sheet = root_control.find_child("TypedChatActions", true, false)
	_check(sheet != null and sheet.find_child("TypedReport", true, false) != null and sheet.find_child("TypedBlock", true, false) != null, "A long press on a friend's line offers Report and Block")
	sheet.find_child("TypedBlock", true, false).pressed.emit()
	_check(blocks[0] == 1, "Block asks the screen's block question")
	await process_frame
	api.replies = [{"ok": true, "status": 200, "data": {}}]
	toasts.clear()
	var reported: bool = await game.flow.report(message, "harassment")
	_check(reported and TypedChat.messages(ROOM).all(func(m: Dictionary) -> bool: return int(m.id) != 20) and cleared == ["p1"], "A reported line leaves the reporter's screen at once")
	_check(api.sent[-1].path.ends_with("/chat/report") and api.sent[-1].body.reason == "harassment" and api.sent[-1].body.message_id == 20 and toasts == [PlayerCopy.TYPED_REPORTED], "The report uses the shared reasons and a toast says it was sent")
	api.replies = [{"ok": false, "status": 0, "code": "no_reply"}]
	toasts.clear()
	reported = await game.flow.report(_message(1, "Wait up!"), "spam")
	var first_key := str(api.sent[-1].body.idempotency_key)
	_check(not reported and toasts == [PlayerCopy.TYPED_REPORT_FAILED] and TypedChat.messages(ROOM).any(func(m: Dictionary) -> bool: return int(m.id) == 1), "A report with no answer shows the line again and says so")
	api.replies = [{"ok": true, "status": 200, "data": {}}]
	await game.flow.report(_message(1, "Wait up!"), "spam")
	_check(str(api.sent[-1].body.idempotency_key) == first_key, "The retry uses the same key, so it lands once")
	live[0] = false
	game.close()
	game.open()
	_check(not game.is_open(), "No bar when the turn is not live")
	game.queue_free()
	hud.queue_free()
	TypedChat.forget(ROOM)
