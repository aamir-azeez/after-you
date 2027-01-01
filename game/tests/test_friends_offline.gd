extends "res://tests/test_friends_client.gd"
## Friends offline (presentation/friends_screen.gd with presentation/offline_hold.gd):
## every action that needs the server greys and says why in the pop-up (Add
## friend, Accept, Decline, Cancel request, Join, Notify, Remove friend, Host a
## room, Return to room, Share, Stop sharing, Refresh, Leaderboards); Back, your
## code's Copy and Share Invite and a friend's nickname stay; everything comes
## back online on its own, typing a code offline keeps Add friend greyed, and
## the countdown's own enabling never undoes the grey.
const Screen = preload("res://presentation/friends_screen.gd")
const Connectivity = preload("res://services/connectivity.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const RoomActions = preload("res://presentation/room_actions.gd")
var screen: CanvasLayer
var said: Array = []

func _run() -> void:
	var state: RefCounted = Connectivity.new()
	Connectivity.use_shared(state)
	api = Transport.new()
	root.add_child(api)
	client = Client.new(api,identity,request)
	client.clock_ms = func(): return now
	var data := page()
	data.shared_room = {"api_version":1,"room_id":OWNER}
	data.friends.append({"player_id":REQUEST,"request_id":PEER,"status":"incoming","online":false,"expires_after_seconds":0,"join_available":false})
	response = {"ok":true,"data":data}
	await client.refresh()
	screen = Screen.new()
	screen.client = client
	screen.shareable_room = {"api_version":1,"room_id":PEER}
	screen.room_title = "Relay Isles"
	screen.openable_room = true
	screen.notice.connect(func(text: String, _news: bool) -> void: said.append(text))
	root.add_child(screen)
	await process_frame
	await process_frame
	state.force(false)
	# Incoming requests live under the Requests tab, which stays open offline.
	await _open_tab(Screen.TAB_REQUESTS)
	for description: String in ["Accept","Decline"]:
		var icon := _icon(description)
		check(icon != null and icon.disabled and OfflineHold.held(icon),"Offline Requests greys %s" % description)
	await _open_tab(Screen.TAB_FRIENDS)
	var greyed := _buttons_named(["Join","Host a room","Return to room",RoomActions.SHARE,RoomActions.STOP_SHARING])
	for name: String in greyed:
		var button: Button = greyed[name]
		check(button.disabled and OfflineHold.held(button) and button.is_visible_in_tree(),"Offline Friends greys %s and keeps it on the page" % name)
	var removal := _icon("Remove friend")
	check(removal != null and removal.disabled and OfflineHold.held(removal),"Offline Friends greys Remove friend")
	for description: String in ["Back"]:
		var icon := _icon(description)
		check(icon != null and not icon.disabled,"Offline Friends keeps %s" % description)
	var copy: Button = screen.find_child("CopyFriendCode",true,false)
	var share := find_button(screen,"Share Invite")
	var rename := _icon("Edit nickname")
	check(copy != null and not copy.disabled and share != null and not share.disabled,"Offline your code's Copy and Share Invite stay (no server needed)")
	check(rename != null and not rename.disabled,"Offline a friend's nickname stays editable (kept on this phone)")
	# Typing a code offline never enables Add friend.
	var field: LineEdit = screen.find_child("FriendCode",true,false)
	check(field != null,"The add-friend field is on the page")
	if field != null:
		field.text = "friend-" + PEER
		field.text_changed.emit(field.text)
	var add := find_button(screen,"Add friend")
	check(add != null and add.disabled,"Typing a code offline keeps Add friend greyed")
	var asked := calls.size()
	said.clear()
	field.text_submitted.emit(field.text)
	await process_frame
	check(calls.size() == asked and said.has(PlayerCopy.OFFLINE_NEEDS_CONNECTION),"Enter in the code field offline sends nothing and says why")
	# The countdown's own enabling (every second) keeps the grey.
	screen._update_countdowns()
	check(_buttons_named(["Join"]).values().all(func(b: Button) -> bool: return b.disabled),"The countdown's refresh keeps Join greyed")
	check(_icon("Refresh").disabled,"And Refresh")
	client.clock_ms = func(): return now + 600000
	screen._update_countdowns()
	check(_icon("Refresh").disabled and OfflineHold.held(_icon("Refresh")),"Refresh's wait ending offline leaves it greyed by the hold")
	# A tap on a greyed one says why in the pop-up.
	var hold: Node = greyed["Join"].get_node(NodePath(OfflineHold.NAME))
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = false
	hold._on_input(tap)
	check(said.has(PlayerCopy.OFFLINE_NEEDS_CONNECTION),"A tap on a greyed action says why in Friends' pop-up")
	state.note_reached()
	for name: String in ["Join","Host a room","Return to room",RoomActions.SHARE,RoomActions.STOP_SHARING,"Add friend"]:
		var button := find_button(screen,name)
		check(button != null and not button.disabled,"Online again %s comes back by itself" % name)
	check(not _icon("Refresh").disabled,"And the icon actions come back, Refresh too")
	await _open_tab(Screen.TAB_REQUESTS)
	check(not _icon("Accept").disabled and not _icon("Decline").disabled,"Online again Accept and Decline come back")
	await _open_tab(Screen.TAB_FRIENDS)
	field = screen.find_child("FriendCode",true,false)
	field.text = ""
	field.text_changed.emit("")
	check(find_button(screen,"Add friend").disabled,"Online an empty code still keeps Add friend off")
	screen.queue_free()
	Connectivity.use_shared(null)
	await process_frame
	await _after_a_background_read()
	print("AFTER YOU FRIENDS OFFLINE: %d failures" % failures)
	quit(1 if failures else 0)

## A list never read when Friends opens: after a background read that failed, opening reads at once; after a server
## rate limit it says why; and while the background read is still out, the page draws it when it lands.
func _after_a_background_read() -> void:
	for failure: Dictionary in [{"ok": false, "status": 0, "code": "connection_interrupted"}, {"ok": false, "status": 429, "code": "rate_limited"}]:
		client = Client.new(api,identity,request)
		client.clock_ms = func(): return now
		response = failure
		await client.refresh()
		var asked := calls.size()
		response = {"ok":true,"data":page()}
		await _open_screen()
		if failure.code == "rate_limited":
			check(calls.size() == asked and _says(client.last_error) and not _says("Refreshing…"),"A rate limited read waits and says why")
		else:
			check(calls.size() == asked + 1 and not _says("Refreshing…"),"Opening reads at once after a failed background read")
			check(await client.read_for_tap() == "","And the list is there to pick from")
		screen.queue_free()
		await process_frame
	client = Client.new(api,identity,request)
	client.clock_ms = func(): return now
	response = {"ok": false, "status": 0, "code": "connection_interrupted"}
	await client.refresh()
	var reads := calls.size()
	response = {"ok":true,"data":page()}
	check(await client.read_for_tap() == "" and calls.size() == reads + 1,"A duel's picker reads after a failed background read")
	client = Client.new(api,identity,_held)
	client.clock_ms = func(): return now
	client.refresh()
	await _open_screen()
	check(_says("Refreshing…"),"A read still out reads as refreshing")
	var empty := page()
	empty.friends = []
	answered.emit({"ok":true,"data":empty})
	# The page looks for a landed read twice a second: make that look due.
	screen._next_local_refresh = 0
	for i in 3: await process_frame
	check(not _says("Refreshing…"),"The page draws the empty list when it lands")
	screen.queue_free()
	await process_frame

signal answered(reply: Dictionary)

func _held(_method: int, _path: String, _body: Dictionary) -> Dictionary:
	return await answered

func _open_screen() -> void:
	screen = Screen.new()
	screen.client = client
	root.add_child(screen)
	await process_frame
	await process_frame

func _says(words: String) -> bool:
	return screen.find_children("*","Label",true,false).any(func(label: Label) -> bool: return label.text == words and not label.is_queued_for_deletion())

func _buttons_named(names: Array) -> Dictionary:
	var found := {}
	for name: String in names:
		var button := find_button(screen,name)
		check(button != null,"Friends shows %s" % name)
		if button != null: found[name] = button
	return found

func _open_tab(tab: String) -> void:
	(screen.find_child("FriendsTab_" + tab,true,false) as Button).pressed.emit()
	await process_frame

func _icon(description: String) -> Button:
	for button: Button in screen.find_children("*","Button",true,false):
		if button.tooltip_text.begins_with(description): return button
	return null

func find_button(node: Node, text: String) -> Button:
	if node is Button and (node.text == text or node.tooltip_text == text or node.name == text and node.is_in_group("check_cross_button")): return node
	for child: Node in node.get_children():
		var found := find_button(child,text)
		if found != null: return found
	return null
