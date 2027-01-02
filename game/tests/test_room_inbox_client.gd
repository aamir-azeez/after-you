extends SceneTree
const Client = preload("res://services/room_inbox_client.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")
const ExpiredGames = preload("res://services/expired_games.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
var ready := true
var epoch := 1
var response: Dictionary
var calls: Array = []
var client: RefCounted

class FakeApi:
	extends Node
	var base_url := "https://example.test"
	var player_id := "aaaaaaaaaaaaaaaaaaaaaa"
	var device_token := "token"
	var busy := false

func _initialize() -> void: _run.call_deferred()

var player := "aaaaaaaaaaaaaaaaaaaaaa"

func identity() -> Dictionary:
	return {"ready":ready,"player_id":player,"epoch":epoch}

func transport(method: int,path: String,body: Dictionary) -> Dictionary:
	calls.append({"method":method,"path":path,"body":body})
	return response

func room(id: String,sequence: int,at: int,status: String="your_turn") -> Dictionary:
	return {"api_version":2,"room_id":id,"chapter_key":"long-way-home@3","chapter_title":"Long Way Home","member_ids":["aaaaaaaaaaaaaaaaaaaaaa","bbbbbbbbbbbbbbbbbbbbbb"],"status":status,"revision":4,"remote_activity_sequence":sequence,"activity_at":at}

func server_room(id: String,sequence: int,status: String="your_turn") -> Dictionary:
	return {"room_id":id,"family":"relay","api_version":2,"chapter":{"id":"long-way-home","version":3},"membership":{"host_id":"aaaaaaaaaaaaaaaaaaaaaa","guest_id":"bbbbbbbbbbbbbbbbbbbbbb","you_are_host":true},"status":status,"revision":4,"remote_activity_sequence":sequence,"activity_at":"2026-10-09T13:00:00.000Z"}

func _run() -> void:
	var api := FakeApi.new()
	api.base_url += str(Time.get_ticks_usec())
	root.add_child(api)
	client = Client.new(api,identity,transport)
	var old_room := room("cccccccccccccccccccccc",2,10)
	var newer_room := room("dddddddddddddddddddddd",3,20)
	var equal_time := room("eeeeeeeeeeeeeeeeeeeeee",1,20)
	var seen := {Client.room_key(2,old_room.room_id):1}
	check(Client.is_unread(old_room,seen),"remote sequence newer than seen state is unread")
	check(not Client.is_unread(equal_time,{Client.room_key(2,equal_time.room_id):1}),"baseline existing room stays read")
	var ordered := Client.ordered([old_room,newer_room,equal_time],seen)
	check(ordered[0].room_id == old_room.room_id and ordered[1].room_id == newer_room.room_id,"unread rooms sort before read rooms")
	check(ordered[1].room_id == newer_room.room_id and ordered[2].room_id == equal_time.room_id,"activity sorts newest first within unread/read groups")
	var server_old := server_room(old_room.room_id,2)
	var server_new := server_room(newer_room.room_id,3)
	check(Client.valid_page({"schema_version":1,"rooms":[server_old,server_new]}),"accepts the backend nested room projection")
	for variant: Dictionary in WrongTypes.variants({"schema_version":1,"rooms":[server_old]}):
		check(not Client.valid_page(variant.value),"A rooms page with a wrongly typed field is refused: "+variant.path)
	response = {"ok":true,"data":{"schema_version":1,"rooms":[server_old,server_new]}}
	check(await client.refresh(),"inbox accepts schema-v1 room summaries")
	check(calls.size() == 1 and calls[0].path == "/v1/room-inbox","refresh is one explicit metadata request")
	var normalized: Dictionary = client.view().rooms[0]
	check(normalized.chapter_title == "Long Way Home" and normalized.member_ids.size() == 2,"nested metadata is normalized for the room cards")
	check(normalized.chapter_key == "long-way-home@3","chapter rooms map to their registry key")
	var island := server_room("gggggggggggggggggggggg",1)
	island.family = "legacy"
	island.api_version = 1
	island.chapter = {"id":"first-light","version":1}
	response = {"ok":true,"data":{"schema_version":1,"rooms":[server_old,server_new,island]}}
	check(await client.refresh() and client.view().rooms.size() == 2 and calls.size() == 2,"a room of the earlier islands is read and left out of the list")
	var relay_room := server_room("ffffffffffffffffffffff",1)
	relay_room.family = "relay"
	relay_room.api_version = 2
	relay_room.chapter = {"id":"high-and-low","version":2}
	var relay_view: Dictionary = client._normalize_room(relay_room)
	check(relay_view.chapter_key == "high-and-low@2" and relay_view.chapter_title == "High and Low","chapter rooms map id and version to the registry key and title")
	# Open turns: the room list's turn line reads the turn and cap, and turn 1's pip from whose turn it is now.
	var open_room := relay_room.duplicate(true)
	open_room.open_turns = {"turn":4,"cap":10}
	open_room.status = "waiting_for_their_turn"
	check(Client.valid_page({"schema_version":1,"rooms":[open_room]}),"A room in play may carry its open turns count")
	var open_view: Dictionary = client._normalize_room(open_room)
	check(open_view.get("open_turns") == {"turn":4,"cap":10,"first_slot":"p0"},"The friend plays turn 4, so the host played turn 1")
	check(Client.valid_room(open_view),"A kept room keeps its open turns count")
	for bad: Variant in [{"turn":11,"cap":10}, {"turn":0,"cap":10}, {"turn":2,"cap":22}, {"turn":2}, {"turn":"2","cap":10}]:
		open_room.open_turns = bad
		check(not Client.valid_page({"schema_version":1,"rooms":[open_room]}),"An open turns count out of shape is refused: "+str(bad))
	open_room.erase("open_turns")
	check(not client._normalize_room(open_room).has("open_turns"),"A room without the count draws no dots")
	# Hard rooms: the row carries hard (true only, to apps that send X-AfterYou-Room-Hard) for the room card's pill.
	var hard_room := relay_room.duplicate(true)
	hard_room.hard = true
	check(Client.valid_page({"schema_version":1,"rooms":[hard_room]}),"A Hard room's row may carry hard")
	var hard_view: Dictionary = client._normalize_room(hard_room)
	check(hard_view.get("hard") == true and Client.valid_room(hard_view),"A kept Hard room keeps hard")
	check(not client._normalize_room(relay_room).has("hard"),"An ordinary room's row carries no hard")
	for bad: Variant in [false, "yes", 1, null]:
		hard_room.hard = bad
		check(not Client.valid_page({"schema_version":1,"rooms":[hard_room]}),"A hard flag out of shape is refused: "+str(bad))
	# Duel rooms: the row carries duel (true only, to apps that send X-AfterYou-Room-Duel), and the room list leaves it to Duels.
	var duel_room := relay_room.duplicate(true)
	duel_room.duel = true
	check(Client.valid_page({"schema_version":1,"rooms":[duel_room]}),"A duel room's row may carry duel")
	var duel_view: Dictionary = client._normalize_room(duel_room)
	check(duel_view.get("duel") == true and Client.valid_room(duel_view),"A kept duel room keeps duel")
	var hub: Object = load("res://presentation/room_hub_screen.gd").new()
	check(hub._listed([client._normalize_room(relay_room), duel_view]).size() == 1,"The room list leaves a duel's room out, on a phone that never played it too")
	hub.free()
	duel_room.duel = false
	check(not Client.valid_page({"schema_version":1,"rooms":[duel_room]}),"A duel flag out of shape is refused")
	check(not client.unread(server_old),"first observation establishes a read baseline")
	server_old.remote_activity_sequence = 3
	response = {"ok":true,"data":{"schema_version":1,"rooms":[server_old,server_new]}}
	var refreshed_second: bool = await client.refresh()
	check(refreshed_second and client.unread(server_old),"later remote activity is unread and refresh does not clear it")
	check(not client.confirm_room_rendered(2,"ffffffffffffffffffffff"),"unknown room cannot be acknowledged")
	check(client.unread(server_old),"opening unknown room does not affect seen state")
	check(client.confirm_room_rendered(2,server_old.room_id),"caller may acknowledge after successful room render")
	check(not client.unread(server_old),"only explicit render confirmation clears activity")
	# A real reply is parsed JSON: every number, api_version included, is a float.
	response = {"ok":true,"data":JSON.parse_string(JSON.stringify({"schema_version":1,"rooms":[server_old,server_new]}))}
	check(response.data.rooms[0].api_version is float and await client.refresh(),"a parsed reply with float versions refreshes")
	check(not client.unread(server_old) and client.confirm_room_rendered(2,server_new.room_id),"parsed rooms keep the same integer room keys")
	check(Client.room_key(1,"x") == "1:x","room keys use the integer version")
	response = {"ok":false,"code":"network_error"}
	check(not await client.refresh(),"failed refresh reports failure")
	var stale_view: Dictionary = client.view()
	check(stale_view.stale and stale_view.rooms.size() == 2,"failed refresh retains cached rooms as stale/offline")
	var local_room := room("llllllllllllllllllllll",5,30)
	client.local = func() -> Array: return [local_room]
	var merged_view: Dictionary = client.view()
	check(merged_view.rooms.size() == 3,"local history rooms appear alongside cached inbox rooms")
	check(not client.unread(local_room),"a local-history room with no server baseline shows no unread dot")
	client.local = func() -> Array: return [local_room,room("cccccccccccccccccccccc",9,99)]
	check(client.view().rooms.size() == 3,"local history never duplicates a room the inbox already lists")
	var cold_api := FakeApi.new()
	cold_api.base_url = "https://cold.test" + str(Time.get_ticks_usec())
	root.add_child(cold_api)
	var cold := Client.new(cold_api,identity,transport)
	cold.local = func() -> Array: return [room("mmmmmmmmmmmmmmmmmmmmmm",0,0)]
	response = {"ok":false,"status":404}
	check(not await cold.refresh(),"a missing inbox endpoint reports a failed refresh")
	var cold_view: Dictionary = cold.view()
	check(cold_view.rooms.size() == 1 and cold_view.stale,"the hub still lists local history when the inbox endpoint is unavailable")
	var invalid := {"schema_version":1,"rooms":[server_old.duplicate(true)]}
	invalid.rooms[0].status = "unknown"
	check(not Client.valid_page(invalid),"unknown room status is rejected safely")
	var invalid_snapshot := server_room("ffffffffffffffffffffff",0,"unavailable")
	invalid_snapshot.chapter.extra = true
	check(not Client.valid_page({"schema_version":1,"rooms":[invalid_snapshot]}),"metadata projection rejects unexpected nested fields")
	await _transferred_room_case()
	await _account_switch_case()
	await _match_left_case()
	await _pages_case()
	await _refusal_case()
	if failures == 0: print("ROOM_INBOX_CLIENT_TESTS_PASSED")
	quit(1 if failures else 0)

## A finished room whose replay both players saved: the live server lists it
## as a placeholder with a null chapter. It must never read "<null>".
func _transferred_room_case() -> void:
	var api := FakeApi.new()
	api.base_url = "https://transferred.test" + str(Time.get_ticks_usec())
	root.add_child(api)
	var hub := Client.new(api,identity,transport)
	var me := "aaaaaaaaaaaaaaaaaaaaaa"
	var friend := "bbbbbbbbbbbbbbbbbbbbbb"
	var placeholder := {"room_id":"wwwwwwwwwwwwwwwwwwwwww","family":"relay","api_version":2,"chapter":{"id":null,"version":null},"membership":{"host_id":null,"guest_id":null,"you_are_host":true},"status":"unavailable","revision":null,"remote_activity_sequence":0,"activity_at":null}
	var gone := placeholder.duplicate(true)
	gone.room_id = "xxxxxxxxxxxxxxxxxxxxxx"
	response = {"ok":true,"data":JSON.parse_string(JSON.stringify({"schema_version":1,"rooms":[placeholder,gone]}))}
	check(await hub.refresh(),"the inbox accepts the server's placeholder rows")
	var bare: Dictionary = hub._normalize_room(response.data.rooms[0])
	check(bare.chapter_key == "unknown" and bare.chapter_title == "Unavailable room","a null chapter id normalizes to an unknown room, never <null>: %s" % [bare])
	var saved := {"api_version":2,"room_id":placeholder.room_id,"chapter_key":"the-wishing-well@2","chapter_title":"The Wishing Well","member_ids":[me,friend],"status":"completed","revision":0,"remote_activity_sequence":0,"activity_at":0,"family":"relay"}
	hub.finished = func() -> Array: return [saved]
	var rooms: Array = hub.view().rooms
	var named: Array = rooms.filter(func(row: Dictionary) -> bool: return row.room_id == placeholder.room_id)
	var unnamed: Array = rooms.filter(func(row: Dictionary) -> bool: return row.room_id == gone.room_id)
	check(rooms.size() == 2,"a saved replay names a listed room and adds none: %s" % [rooms])
	check(named.size() == 1 and named[0].chapter_title == "The Wishing Well" and named[0].status == "completed" and named[0].chapter_key == "the-wishing-well@2","the compacted room reads as the finished chapter: %s" % [named])
	check(unnamed.size() == 1 and unnamed[0].chapter_title == "Unavailable room" and unnamed[0].status == "unavailable","a room nothing on the phone knows stays a plain unavailable room: %s" % [unnamed])
	for row: Dictionary in rooms: check(not str(row).contains("<null>"),"no room row carries <null>: %s" % [row])
	# A 0.6.0 cache saved the placeholder as "<null>"; it resolves the same way.
	var cached := saved.duplicate(true)
	cached.chapter_key = "<null>"
	cached.chapter_title = "<null>"
	cached.status = "unavailable"
	hub._rooms.assign([cached])
	var history := saved.duplicate(true)
	hub.finished = Callable()
	hub.local = func() -> Array: return [history]
	var resolved: Array = hub.view().rooms
	check(resolved.size() == 1 and resolved[0].chapter_title == "The Wishing Well" and resolved[0].status == "completed","local history names a cached <null> row: %s" % [resolved])
	api.queue_free()

## A queue room its other player closed (or left by erasing their account) reads closed with `match_left`: told once,
## through the shared expired-games toast ("Your match left this room."), however often the list is read.
func _match_left_case() -> void:
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(ExpiredGames.PATH + suffix): DirAccess.remove_absolute(ExpiredGames.PATH + suffix)
	var api := FakeApi.new()
	api.base_url = "https://left.test" + str(Time.get_ticks_usec())
	root.add_child(api)
	var hub := Client.new(api,identity,transport)
	var left := server_room("nnnnnnnnnnnnnnnnnnnnnn",1,"closed")
	left.match_left = true
	var ended := server_room("oooooooooooooooooooooo",1,"closed")
	ended.expired = true
	check(Client.valid_page({"schema_version":1,"rooms":[left,ended]}),"A closed queue room may say its other player left, or that it ended by itself")
	for bad: Variant in [false, 1, "true", null]:
		var wrong := left.duplicate(true)
		wrong.match_left = bad
		check(not Client.valid_page({"schema_version":1,"rooms":[wrong]}),"match_left is true or absent: "+str(bad))
	var told: Array = []
	ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void: told.append(ExpiredGames.words(kind, extra))
	response = {"ok":true,"data":{"schema_version":1,"rooms":[left,ended]}}
	check(await hub.refresh() and await hub.refresh(),"the list reads both closed rooms")
	check(told == [{"line":PlayerCopy.QUEUE_ROOM_LEFT,"go":PlayerCopy.EXPIRED_GO_QUEUE},{"line":PlayerCopy.EXPIRED_QUEUE_ROOM,"go":PlayerCopy.EXPIRED_GO_QUEUE}],"Each is told once with its own line and Find a new match: %s" % [told])
	check(PlayerCopy.QUEUE_ROOM_LEFT == "Your match left this room." and PlayerCopy.EXPIRED_QUEUE_ROOM == "Your match ended after a week with no turns.","The lines name the leave and the week")
	ExpiredGames.listener = Callable()
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(ExpiredGames.PATH + suffix): DirAccess.remove_absolute(ExpiredGames.PATH + suffix)
	api.queue_free()

## The player changes on this phone while a refresh is out: the reply belongs
## to the earlier account, so none of its rooms may show for the new one.
func _account_switch_case() -> void:
	var api := FakeApi.new()
	api.base_url = "https://switch.test" + str(Time.get_ticks_usec())
	root.add_child(api)
	var page := {"ok":true,"data":{"schema_version":1,"rooms":[server_room("ssssssssssssssssssssss",1),server_room("tttttttttttttttttttttt",1)]}}
	var switch := [false]
	var client := Client.new(api,identity,func(_method: int,_path: String,_body: Dictionary) -> Dictionary:
		if switch[0]:
			player = "nnnnnnnnnnnnnnnnnnnnnn"
			api.player_id = player
		return page.duplicate(true))
	check(await client.refresh() and client.view().rooms.size() == 2,"the first account's rooms are listed")
	switch[0] = true
	check(not await client.refresh(),"a refresh whose account changed while it was out reports failure")
	check(client.view().rooms.is_empty(),"the new account sees none of the earlier account's rooms: %s" % [client.view().rooms])
	player = "aaaaaaaaaaaaaaaaaaaaaa"
	api.queue_free()

## A fresh phone with more rooms than one page: the older pages load on demand and merge by room id.
func _pages_case() -> void:
	var api := FakeApi.new()
	api.base_url = "https://pages.test" + str(Time.get_ticks_usec())
	root.add_child(api)
	var rooms: Array = []
	for index in 250: rooms.append(server_room("r%021d" % index,1))
	var asked: Array = []
	var fail := [{}]
	var client := Client.new(api,identity,func(_method: int,_path: String,body: Dictionary) -> Dictionary:
		await process_frame
		var offset := int(body.get("room_page",0))
		asked.append(offset)
		if not (fail[0] as Dictionary).is_empty(): return fail[0]
		var page := {"ok":true,"data":{"schema_version":1,"rooms":rooms.slice(offset,offset + 100)}}
		if offset + 100 < rooms.size(): page["room_next"] = offset + 100
		return page)
	check(not client.has_older() and not await client.load_older() and asked.is_empty(),"nothing older is asked for before the first read")
	check(await client.refresh() and client.view().rooms.size() == 100 and client.has_older(),"the first page lists 100 rooms and says older ones follow")
	# A failed older page keeps the list and says why; the page can be asked again.
	fail[0] = {"ok":false,"status":429,"code":"rate_limited","retry_after_ms":30000}
	check(not await client.load_older() and client.view().rooms.size() == 100 and client.has_older(),"a refused older page keeps the rooms and the page to ask again")
	check(client.last_error == RoomsApi.result_line(fail[0]) and client.last_error != "Rooms unavailable" and not client.view().stale,"the refusal's own line is kept and the first page is not marked stale: " + client.last_error)
	fail[0] = {}
	# The server's wait holds every read of the list: Home's, the hub's and the older pages.
	var line := client.last_error
	check(not await client.refresh() and not await client.load_older() and asked == [0,100] and client.last_error == line,"no read goes out before the server's wait ends, and the line still says to wait: %s, %s" % [asked,client.last_error])
	client._held_until = Time.get_ticks_msec()
	# Two taps at once send one request.
	var landed := []
	var tap := func() -> void: landed.append(await client.load_older())
	tap.call()
	var second: bool = await client.load_older()
	while landed.is_empty(): await process_frame
	check(not second and asked.count(100) == 2 and client.view().rooms.size() == 200,"a second tap while a page is out sends nothing and the page lands once")
	check(client.has_older() and await client.load_older() and client.view().rooms.size() == 250 and not client.has_older(),"the last page ends the older rooms")
	check(asked == [0,100,100,200],"pages are asked for at the offsets the server sent: %s" % [asked])
	# A refresh keeps the older rooms already loaded and merges by room id.
	check(await client.refresh() and client.view().rooms.size() == 250 and not client.has_older() and asked[-1] == 0,"a refresh keeps loaded older rooms without duplicates and does not ask for them again")
	# The room limit: only rooms in play on the page just read count, so an old older page never makes the list full.
	check(client.full(),"twenty rooms in play or more are the limit")
	for index in range(19,100): rooms[index] = server_room("r%021d" % index,2,"completed")
	check(await client.refresh() and not client.full(),"nineteen in play and older rooms still listed are not")
	check(client.confirmed({"api_version":2,"room_id":"r%021d" % 0}) and not client.confirmed({"api_version":2,"room_id":"r%021d" % 200}),"a room read only from an older page is not confirmed by a first page read")
	api.queue_free()

## A refused or failed read says why in the player's words and keeps the saved rooms, stale.
func _refusal_case() -> void:
	var api := FakeApi.new()
	api.base_url = "https://refusal.test" + str(Time.get_ticks_usec())
	root.add_child(api)
	var reply := [{"ok":true,"data":{"schema_version":1,"rooms":[server_room("uuuuuuuuuuuuuuuuuuuuuu",1)]}}]
	var client := Client.new(api,identity,func(_method: int,_path: String,_body: Dictionary) -> Dictionary: return reply[0])
	check(await client.refresh(),"the rooms load once")
	for case: Array in [["rate limited",{"ok":false,"status":429,"code":"rate_limited","retry_after_ms":45000}],["update required",{"ok":false,"status":426,"code":"client_update_required"}],["expired session",{"ok":false,"status":401,"code":"invalid_auth"}],["offline",{"ok":false,"status":0}]]:
		reply[0] = case[1]
		var expected := RoomsApi.result_line(case[1])
		check(not await client.refresh() and client.last_error == expected and expected != "Rooms unavailable","A refresh refused as %s says why: %s" % [case[0],client.last_error])
		var kept: Dictionary = client.view()
		check(kept.stale and kept.rooms.size() == 1 and kept.error == expected,"and keeps the saved rooms stale (%s)" % case[0])
		client._held_until = 0
	reply[0] = {"ok":true,"data":{"schema_version":1,"rooms":"nope"}}
	check(not await client.refresh() and client.last_error == "Rooms unavailable" and client.view().rooms.size() == 1,"a malformed reply reads as unavailable and keeps the rooms")
	api.queue_free()

var failures := 0
func check(value: bool,label: String) -> void:
	if not value: failures += 1; push_error(label)
