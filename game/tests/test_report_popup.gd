extends SceneTree
## The one report pop-up (presentation/report_popup.gd): Send report is held until a reason is picked, the eight reasons
## send their codes, the X closes without sending, each target type reaches its own client call, the toast says what
## happened, and the card fits a small landscape screen inside the safe area without scrolling.
const ReportPopup = preload("res://presentation/report_popup.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SafetyStore = preload("res://services/safety_store.gd")
const HiddenNames = preload("res://services/hidden_names.gd")
const CODES := {"Sexual content": "sexual_content", "Child safety": "child_safety", "Threats or harassment": "harassment", "Hateful content": "hate", "Someone's private information": "privacy", "Rude or unsafe name": "bad_name", "Pretending to be someone": "impersonation", "Something else": "other"}

## The safety client's three report calls, recording what reached them.
class FakeClient extends RefCounted:
	var calls: Array = []
	var ok := true
	var last_error := "No recent match."
	func report(room: Dictionary, reason: String, photo: Variant = null) -> bool:
		calls.append(["report", room, reason, photo])
		return ok
	func report_friend(peer_id: String, reason: String) -> bool:
		calls.append(["report_friend", peer_id, reason])
		return ok
	func report_seat(board: String, duel_id: String, seat: int, reason: String) -> bool:
		calls.append(["report_seat", board, duel_id, seat, reason])
		return ok

var checks := 0
var failures := 0
var toasts: Array = []
var closed := 0
var view: SubViewport

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, text: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(text)

func _frames() -> void:
	for _i in 6: await process_frame

func _toast(line: String) -> void:
	toasts.append(line)

func _open(target: Dictionary) -> CanvasLayer:
	var popup: CanvasLayer = ReportPopup.open(view, target, _toast, func() -> void: closed += 1)
	await _frames()
	return popup

func _reason(popup: CanvasLayer, code: String) -> Button:
	return popup.find_child("Reason_" + code, true, false) as Button

func _run() -> void:
	view = SubViewport.new()
	view.size = Vector2i(960, 540)
	root.add_child(view)
	var client := FakeClient.new()
	var room := {"room_family": "relay", "room_id": "RRRRRRRRRRRRRRRRRRRRRR", "peer_id": "GGGGGGGGGGGGGGGGGGGGGG", "photos": []}

	# Send report is held until a reason is picked, and nothing is sent by opening.
	var popup := await _open({"name": "Finn", "client": client, "room": room})
	_check(popup.send_button.disabled and popup.send_button.text == PlayerCopy.REPORT_POPUP_SEND, "Send report is held before a pick")
	popup.send_button.pressed.emit()
	await _frames()
	_check(client.calls.is_empty() and is_instance_valid(popup), "A held Send report sends nothing and keeps the card")
	_check(popup.modal.title_label.text == "Report Finn?", "The title names the player")
	_reason(popup, "hate").button_pressed = true
	_check(not popup.send_button.disabled, "A pick frees Send report")
	_reason(popup, "privacy").button_pressed = true
	_check(not _reason(popup, "hate").button_pressed and client.calls.is_empty(), "One reason at a time, and a pick sends nothing")
	popup.go_back()
	await _frames()
	_check(client.calls.is_empty() and toasts.is_empty() and closed == 1 and not is_instance_valid(popup), "Back closes without sending")

	# The X closes it without sending, even with a reason picked.
	popup = await _open({"name": "Finn", "client": client, "room": room})
	_reason(popup, "hate").button_pressed = true
	(popup.modal.find_child("ModalClose", true, false) as Button).pressed.emit()
	await _frames()
	_check(client.calls.is_empty() and toasts.is_empty() and closed == 2 and not is_instance_valid(popup), "The X closes without sending")

	# No body text, no text box: the card is the title, the eight reasons and the one button.
	popup = await _open({"name": "Finn", "client": client, "room": room})
	var labels: Array[String] = []
	for label: Label in popup.find_children("*", "Label", true, false): labels.append(label.text)
	_check(labels == ["Report Finn?"] and popup.find_children("*", "LineEdit", true, false).is_empty() and popup.find_children("*", "TextEdit", true, false).is_empty(), "No explainer lines and no text box: %s" % [labels])
	var shown: Array[String] = []
	for button: Button in popup.find_child("ReportReasons", true, false).get_children(): shown.append(button.text)
	_check(shown == CODES.keys() and ReportPopup.REASONS.size() == 8 and ReportPopup.REASONS.size() % 2 == 0 and ReportPopup.REASONS.map(func(reason: Array) -> String: return str(reason[1])) == SafetyStore.REASONS, "The eight reasons in order, the codes the server takes: %s" % [shown])
	popup.go_back()
	await _frames()

	# Each reason sends its own code, through the room report.
	for text: String in CODES:
		client.calls.clear()
		toasts.clear()
		popup = await _open({"name": "Finn", "client": client, "room": room})
		_check(_reason(popup, CODES[text]) != null and _reason(popup, CODES[text]).text == text and _reason(popup, CODES[text]).icon != null, "%s has its toggle and icon" % text)
		_reason(popup, CODES[text]).button_pressed = true
		popup.send_button.pressed.emit()
		await _frames()
		_check(client.calls == [["report", room, CODES[text], null]] and toasts == [PlayerCopy.SAFETY_SCREEN_258F2B933FD3] and not is_instance_valid(popup), "%s sends %s and says it was received" % [text, CODES[text]])

	# A bad name report that was received hides that name on this phone at once; any other reason, a refusal, a
	# generic title or a name the screens already show as nobody's does not.
	HiddenNames.reset("user://test_hidden_names_report.json")
	for item: Array in [["Finn", "bad_name", true, true], ["Mina", "impersonation", true, false], ["Rory", "bad_name", false, false], ["a friend", "bad_name", true, false], ["A player", "bad_name", true, false]]:
		client.ok = item[2]
		popup = await _open({"name": item[0], "client": client, "friend": "GGGGGGGGGGGGGGGGGGGGGG"})
		_reason(popup, item[1]).button_pressed = true
		popup.send_button.pressed.emit()
		await _frames()
		_check(HiddenNames.has(item[0]) == item[3], "%s reported as %s (received %s): hidden %s" % [item[0], item[1], item[2], item[3]])
	client.ok = true
	_check(HiddenNames.has("finn") and not HiddenNames.has("Fin"), "A hidden name matches in any case, and only whole")
	HiddenNames.clear()
	HiddenNames.reset()
	client.calls.clear()

	# Each target type reaches its own client call.
	client.calls.clear()
	var photo := {"turn_id": "t1", "photo_id": "p1"}
	var cases := [
		["a room", {"name": "Finn", "client": client, "room": room}, [["report", room, "harassment", null]]],
		["a room's photo", {"name": "Finn", "client": client, "room": room, "photo": photo}, [["report", room, "harassment", photo]]],
		["a friend", {"name": "Finn", "client": client, "friend": "GGGGGGGGGGGGGGGGGGGGGG"}, [["report_friend", "GGGGGGGGGGGGGGGGGGGGGG", "harassment"]]],
		["a duel seat", {"name": "", "client": client, "seat": {"board": "relay-isles@3", "duel_id": "ab12".repeat(8), "seat": 2}}, [["report_seat", "relay-isles@3", "ab12".repeat(8), 2, "harassment"]]],
	]
	for item: Array in cases:
		client.calls.clear()
		popup = await _open(item[1])
		_reason(popup, "harassment").button_pressed = true
		popup.send_button.pressed.emit()
		await _frames()
		_check(client.calls == item[2], "%s goes to the matching client call: %s" % [item[0], client.calls])
	# A sender of its own (the public duel card keeps its keyed send and toast): it gets the code, and the popup adds no toast.
	var given: Array = []
	toasts.clear()
	popup = await _open({"name": "Finn", "send": func(reason: String) -> bool:
		given.append(reason)
		return true})
	_reason(popup, "child_safety").button_pressed = true
	popup.send_button.pressed.emit()
	await _frames()
	_check(given == ["child_safety"] and toasts.is_empty(), "A sender of its own gets the code and keeps its own toast")

	# A refused send says why, in the same toast.
	client.ok = false
	client.calls.clear()
	toasts.clear()
	popup = await _open({"name": "Finn", "client": client, "friend": "GGGGGGGGGGGGGGGGGGGGGG"})
	_reason(popup, "other").button_pressed = true
	popup.send_button.pressed.emit()
	await _frames()
	_check(toasts == [client.last_error], "A refused report says why: %s" % [toasts])
	client.ok = true

	# No name, or "a friend": the title says this player.
	for unnamed: String in ["", "a friend"]:
		popup = await _open({"name": unnamed, "client": client, "room": room})
		_check(popup.modal.title_label.text == PlayerCopy.REPORT_POPUP_UNNAMED, "'%s' is titled for an unnamed player" % unnamed)
		popup.go_back()
		await _frames()

	# Fit: the card is no scroller, taller than nothing and inside the screen and the safe area, a cutout on both sides.
	SafeArea.simulate(Rect2(44, 0, 872, 540))
	popup = await _open({"name": "Someone with a rather long chosen name", "client": client, "room": room})
	var panel: Control = popup.find_child("ModalPanel", true, false)
	var safe := SafeArea.rect(view)
	_check(popup.find_children("*", "ScrollContainer", true, false).is_empty(), "The card has no scrolling")
	_check(safe.encloses(panel.get_global_rect()) and panel.size.y <= 540.0 and panel.size.y > 0.0, "The card fits 960x540 inside the safe area: %s in %s" % [panel.get_global_rect(), safe])
	var reasons := popup.find_child("ReportReasons", true, false)
	_check(reasons.get_global_rect().size.x <= panel.size.x, "The reasons stay inside the card")
	popup.go_back()
	await _frames()
	SafeArea.simulate(Rect2())
	view.queue_free()
	await process_frame
	print("Report popup: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
