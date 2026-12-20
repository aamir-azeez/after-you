extends SceneTree
const Client = preload("res://services/friends_client.gd")
const Roster = preload("res://services/friend_roster.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")
var failures := 0
var now := 1000
var epoch := 1
var ready := true
const OWNER := "aaaaaaaaaaaaaaaaaaaaaa"
const PEER := "bbbbbbbbbbbbbbbbbbbbbb"
const REQUEST := "cccccccccccccccccccccc"
var response: Dictionary
var calls: Array = []
var hold := false
signal release
var api: Node
var client: RefCounted

class Transport:
	extends Node
	var base_url := "https://example.test"
	var player_id := "aaaaaaaaaaaaaaaaaaaaaa"
	var device_token := "test-credential"
	var busy := false

func _initialize() -> void: _run.call_deferred()
func check(value: bool, label: String) -> void:
	if not value: failures += 1; push_error(label)
func identity() -> Dictionary: return {"ready":ready,"player_id":OWNER,"epoch":epoch}
func request(method: int, path: String, body: Dictionary) -> Dictionary:
	calls.append({"method":method,"path":path,"body":body})
	if hold: await release
	# HTTPRequest parses JSON numbers as floats, including API versions.
	var wire: Dictionary = JSON.parse_string(JSON.stringify(response))
	return wire
func page() -> Dictionary:
	return {"schema_version":1,"friend_code":OWNER,"refresh_after_seconds":30,"shared_room":null,"friends":[{"player_id":PEER,"request_id":REQUEST,"status":"accepted","online":true,"expires_after_seconds":90,"join_available":true}]}
func _run() -> void:
	api = Transport.new()
	root.add_child(api)
	client = Client.new(api,identity,request)
	client.clock_ms = func(): return now
	response = {"ok":true,"data":page()}
	check(await client.refresh(),"friends load")
	check(client.view().friends[0].online,"accepted friend is online")
	check(await client.refresh() and calls.size() == 1,"reopening within interval makes no request")
	check(client.refresh_wait_ms(true) == 30000 and client.refresh_wait_ms() == 60000,"Manual and automatic refresh expose separate server-safe countdowns")
	now += 29999
	await client.refresh(true)
	check(calls.size() == 1,"Manual refresh cannot bypass the server's minimum interval")
	now += 1
	check(client.refresh_due(true) and not client.refresh_due(),"Manual refresh becomes available before automatic polling")
	check(await client.refresh(true) and calls.size() == 2,"Explicit refresh reads once when its cooldown expires")
	now += 91000
	check(not client.view().friends[0].online and client.view().friends[0].join_available,"An expired presence lease leaves an explicitly shared asynchronous room joinable")
	check(await client.refresh() and calls.size() == 3,"one refresh after interval")
	var altered := page()
	altered.friends[0].status = "incoming"
	check(not Client.valid_page(altered,OWNER),"pending friend cannot expose presence")
	altered = page()
	altered.friends[0].online = false
	altered.friends[0].expires_after_seconds = 0
	check(Client.valid_page(altered,OWNER),"An offline accepted friend may share a room")
	for variant: Dictionary in WrongTypes.variants(page()):
		check(not Client.valid_page(variant.value,OWNER),"A friends page with a wrongly typed field is refused: "+variant.path)
	altered.friends[0].status = "incoming"
	check(not Client.valid_page(altered,OWNER),"An unaccepted request cannot expose an offline shared room")
	altered = page()
	altered.friends.append(altered.friends[0].duplicate(true))
	check(not Client.valid_page(altered,OWNER),"duplicate peer rejected")
	altered = page()
	altered.friend_code = PEER
	check(not Client.valid_page(altered,OWNER),"wrong identity page rejected")
	altered = page()
	altered.erase("shared_room")
	altered["unknown_room"] = null
	check(not Client.valid_page(altered,OWNER),"Missing nullable shared_room cannot be replaced with an unknown field")
	var code := "0123456789ABCDEF0123"
	response = {"ok":true,"data":{"schema_version":1,"api_version":2,"room_id":("v2:"+code).sha256_text().substr(0,22),"invite_code":code}}
	check(not (await client.join_friend(page().friends[0])).is_empty(),"verified chapter invitation allowed")
	var count := calls.size()
	check((await client.join_friend(page().friends[0])).is_empty() and calls.size() == count,"Repeated Join is held by a short local cooldown without HTTP")
	check(client.last_error == PlayerCopy.FRIEND_JOIN_WAIT,"A Join tap in the cooldown says to give it a moment")
	now += Client.JOIN_COOLDOWN_MS
	response.data.room_id = "dddddddddddddddddddddd"
	check((await client.join_friend(page().friends[0])).is_empty() and calls.size() == count + 1,"mismatched room invitation rejected after an actual descriptor reply")
	now += Client.JOIN_COOLDOWN_MS
	response = {"ok":false,"code":"friend_not_joinable"}
	check((await client.join_friend(page().friends[0])).is_empty() and client.last_error == PlayerCopy.ERR_LINES.friend_not_joinable,"A no-longer-shared room gets a useful error")
	check(not client.view().friends[0].join_available,"Unavailable descriptor retires a stale cached Join affordance")
	now += Client.JOIN_COOLDOWN_MS
	var offline := client.view().friends[0] as Dictionary
	offline.online = false
	offline.expires_after_seconds = 0
	response = {"ok":true,"data":{"schema_version":1,"api_version":2,"room_id":("v2:"+code).sha256_text().substr(0,22),"invite_code":code}}
	count = calls.size()
	check(not (await client.join_friend(offline)).is_empty(),"Check room discovers a newly shared offline room before a list refresh")
	check(calls.size() == count + 1 and calls.back().path == "/v1/friends/"+PEER+"/join" and not client.refresh_due(),"Check room resolves only the selected friend and never forces a list poll")
	now += Client.JOIN_COOLDOWN_MS
	response = {"ok":true,"data":{"schema_version":1,"api_version":1,"room_id":code.sha256_text().substr(0,22),"invite_code":code}}
	check((await client.join_friend(offline)).is_empty() and client.last_error == "Room unavailable","A friend's room from the earlier islands cannot be joined")
	now += Client.JOIN_COOLDOWN_MS
	response = {"ok":true,"data":{"schema_version":1,"api_version":3,"room_id":("v2:"+code).sha256_text().substr(0,22),"invite_code":code,"campaign_key":{}}}
	check((await client.join_friend(offline)).is_empty(),"Friends cannot admit an archived Story descriptor")
	response = {"ok":false,"code":"rate_limited","retry_after_ms":120000}
	now += 60000
	check(not await client.refresh(),"server backoff observed")
	count = calls.size()
	now += 61000
	await client.refresh()
	await client.refresh(true)
	await client.join_friend(offline)
	check(calls.size() == count and client.refresh_wait_ms(true) == 59000 and client.join_wait_ms() == 59000,"Manual refresh, polling and Check room cannot bypass Retry-After")
	now += 120001
	# A busy tap (the server limits each kind of tap on its own) holds only itself, never the list or Join.
	response = {"ok":false,"code":"rate_limited","retry_after_ms":60000}
	check(not await client.accept_friend({"player_id":PEER,"request_id":REQUEST}) and client.last_error == PlayerCopy.ERR_SLOW_DOWN + " " + PlayerCopy.wait_line(60000),"A busy tap says how long to wait")
	check(client.join_wait_ms() == 0,"A busy tap never holds Join or the list")
	response = {"ok":true,"data":page()}
	hold = true
	_delayed_change.call_deferred()
	check(not await client.refresh(),"late reply after identity change rejected")
	check(client.view().is_empty() and not client.busy,"identity change clears friends and busy state")
	hold = false
	check(await client.refresh(),"new identity context can load after invalidation")
	client.invalidate()
	response = {"ok":false,"code":"rate_limited","retry_after_ms":120000}
	check(not await client.refresh(),"empty page request fails")
	count = calls.size()
	await client.refresh()
	check(calls.size() == count,"empty page respects request backoff")
	response = {"ok":true,"data":{"schema_version":1,"shared_room":null}}
	count = calls.size()
	check(await client.share_room(null),"Explicit unshare completes its mutation")
	check(calls.size() == count + 1 and calls.back().method == HTTPClient.METHOD_POST,"Mutation completion leaves the next read to a foreground screen")
	check(client.view().is_empty() and not client.refresh_due() and not client.refresh_due(true),"Sharing with no cached page does not invent peers, reset backoff or start a hidden refresh")
	client.invalidate()
	response = {"ok":true,"data":page()}
	response.data.refresh_after_seconds = 120
	check(await client.refresh() and client.refresh_wait_ms(true) == 120000 and client.refresh_wait_ms() == 120000,"Longer server refresh floors apply to both controls")
	count = calls.size()
	now += 60000
	await client.refresh(true)
	await client.refresh()
	check(calls.size() == count,"Neither refresh path shortens a longer server floor")
	var observed: int = client._observed_at
	check(Client.same_room({"api_version":2.0,"room_id":PEER},{"api_version":2,"room_id":PEER}),"JSON numeric variants identify the same ordinary room")
	check(not Client.same_room({"api_version":1,"room_id":PEER},{"api_version":2,"room_id":PEER}) and not Client.same_room({"api_version":2,"room_id":PEER},{"api_version":2,"room_id":OWNER}),"Sharing comparison still distinguishes room family and exact room ID")
	check(not Client.same_room({"api_version":3,"room_id":PEER},{"api_version":3,"room_id":PEER}) and not Client.same_room({"api_version":2,"room_id":PEER,"extra":true},{"api_version":2,"room_id":PEER}),"Sharing comparison rejects retired families and extra descriptor fields")
	response = {"ok":true,"data":{"schema_version":1,"shared_room":{"api_version":2,"room_id":PEER}}}
	check(await client.share_room({"api_version":2,"room_id":PEER}) and client.view().shared_room == response.data.shared_room,"Share confirmation updates the named current room immediately")
	check(client._observed_at == observed and client.view().friends.size() == 1 and not client.refresh_due(true),"Sharing does not renew presence leases, hide peers or bypass the list floor")
	response.data.shared_room = null
	check(not await client.share_room({"api_version":2,"room_id":PEER}),"A mismatched sharing acknowledgement is not shown as accepted")
	response = {"ok":true,"data":{"schema_version":1,"shared_room":{"api_version":2,"room_id":PEER}}}
	await client.share_room({"api_version":2,"room_id":PEER})
	response = {"ok":true,"data":{"schema_version":1,"shared_room":null}}
	count = calls.size()
	await client.unshare_closed(2,OWNER)
	check(calls.size() == count and client.view().shared_room != null,"Closing another room leaves the shared room alone")
	await client.unshare_closed(2,PEER)
	check(calls.size() == count + 1 and client.view().shared_room == null and client.shared_room() == null,"Closing the shared room clears it on the card and tells the server")
	# A cold client told of a closed room: the next read that still shows it shared drops it and tells the server.
	var cold := Client.new(api,identity,request)
	cold.clock_ms = func(): return now
	cold.unshare_closed(2,PEER)
	var stale_page := page()
	stale_page.shared_room = {"api_version":2,"room_id":PEER}
	response = {"ok":true,"data":stale_page}
	count = calls.size()
	check(await cold.refresh() and cold.shared_room() == null and cold.view().shared_room == null and calls.size() == count + 2 and calls[calls.size() - 1].body.room == null,"A read that shows a room closed this session drops it and unshares it")
	var row := page().friends[0] as Dictionary
	response = {"ok":true,"data":{"schema_version":1,"player_id":PEER,"request_id":REQUEST,"status":"accepted"}}
	check(await client.accept_friend(row) and client.view().friends[0].status == "accepted" and not client.view().friends[0].join_available,"Accepted link acknowledgement immediately offers Check room without inventing room availability")
	check(not client.view().friends[0].online and client._observed_at == observed and not client.refresh_due(true),"Link updates cannot renew presence or shorten the list cooldown")
	response.data.request_id = "f".repeat(22)
	check(not await client.accept_friend(row) and client.view().friends[0].request_id == REQUEST,"Accept rejects an acknowledgement for a different friendship request")
	response = {"ok":true,"data":{"schema_version":1,"player_id":"d".repeat(22),"request_id":"e".repeat(22),"status":"outgoing"}}
	check(await client.add_friend("d".repeat(22)) and client.view().friends.size() == 2,"Add acknowledgement retains existing peers and shows the new request immediately")
	for typed: String in ["friend-" + "d".repeat(22), " Friend-" + "d".repeat(22) + " ", "https://aamirazeez.com/after-you/link#friend-" + "d".repeat(22), "https://aamirazeez.com/after-you/link/?c=friend-" + "d".repeat(22)]:
		check(await client.add_friend(typed) and calls.back().path == "/v1/friends/request" and calls.back().body == {"schema_version":1,"friend_code":"d".repeat(22)},"Typed, prefixed and invite-link input sends only the bare ID: " + typed)
	count = calls.size()
	for rejected: Array in [["room-0123456789ABCDEF0123",PlayerCopy.SHARE_CODE_ROOM_NOT_FRIEND],["0123456789ABCDEF0123",PlayerCopy.SHARE_CODE_ROOM_NOT_FRIEND],["friend-" + OWNER,PlayerCopy.FRIEND_CODE_OWN],[OWNER,PlayerCopy.FRIEND_CODE_OWN],["friend-" + "d".repeat(21),PlayerCopy.FRIEND_CODE_INVALID],["https://aamirazeez.com/after-you#friend-" + "d".repeat(22),PlayerCopy.FRIEND_CODE_INVALID],["",PlayerCopy.FRIEND_CODE_INVALID]]:
		check(not await client.add_friend(rejected[0]) and client.last_error == rejected[1] and calls.size() == count,"Rejected add input never reaches the server: " + str(rejected[0]))
	response = {"ok":true,"data":{"schema_version":1,"removed":true}}
	check(await client.remove_friend(row) and client.view().friends.size() == 1 and client.view().friends[0].player_id == "d".repeat(22),"Remove only retires its exact acknowledged peer and leaves the other row visible")
	check(not client.refresh_due(true),"Friend mutations preserve the server refresh floor")
	await _short_names()
	await _live_hints()
	await _live_schedule()
	await _accept_opens_named_read()
	await _presence_hint()
	ready = false
	check(client.view().is_empty(),"unavailable identity sees no friends")
	api.queue_free()
	await process_frame
	print("Friends client: ",failures," failures")
	quit(0 if failures == 0 else 1)
## A presence hint lights one offline row until its lease ends, ignores rows and requests the page lacks and
## out-of-order or shorter leases, and gives way to a list read that began after it.
func _presence_hint() -> void:
	client.invalidate()
	client.live_health(true)
	var offline := page()
	offline.friends[0].online = false
	offline.friends[0].expires_after_seconds = 0
	response = {"ok":true,"data":offline}
	check(await client.refresh(),"offline page")
	check(not client.view().friends[0].online,"The friend starts offline")
	check(not client.note_online("z".repeat(22),REQUEST,90),"A hint for a row the page lacks is ignored")
	check(not client.note_online(PEER,"z".repeat(22),90),"A hint for another request is ignored")
	check(not client.note_online(PEER,REQUEST,0) and not client.note_online(PEER,REQUEST,91),"A lease outside 1 to 90 s is ignored")
	check(not client.view().friends[0].online,"Ignored hints light nothing")
	check(client.note_online(PEER,REQUEST,30),"A hint for a row on the page lights it")
	var row: Dictionary = client.view().friends[0]
	check(row.online and row.expires_after_seconds > 0,"It shows the row online")
	check(not client.note_online(PEER,REQUEST,20),"A hint ending no later than the dot is ignored")
	now += 1000
	check(client.note_online(PEER,REQUEST,90),"A later lease extends it")
	check(client.view().friends[0].online and client.refresh_wait_ms() > 0,"The dot is lit and no read was asked for")
	var hinted_at := now
	now = hinted_at + 91000
	check(client.view().friends[0].online,"Under a healthy socket the hinted dot is held past its lease like a read's")
	now = hinted_at + Client.LIVE_DOT_HOLD_MS
	check(not client.view().friends[0].online,"It goes out when the held dot's time is up")
	now = hinted_at
	client.live_health(false)
	now = hinted_at + 91000
	check(not client.view().friends[0].online,"Without the socket the dot ends with its lease")
	client.live_health(true)
	now = hinted_at + 5000
	check(client.view().friends[0].online,"The dot is lit before the read")
	now += Client.LIVE_REFRESH_MS
	response = {"ok":true,"data":offline}
	check(await client.refresh(true),"a later read")
	check(not client.view().friends[0].online,"A list read that began after the hint is the truth again")
	client.invalidate()
	check(not client.note_online(PEER,REQUEST,30),"No page, no hint")

## Owner-reserved short names (friend-aamir): sent lowercased for the server to resolve.
func _short_names() -> void:
	var aliased := page()
	aliased["friend_alias"] = "aamir"
	check(Client.valid_page(aliased,OWNER),"A page may carry the player's short name")
	for bad: Variant in ["Aamir","aa","a--mir","-aamir","",7,null]:
		aliased.friend_alias = bad
		check(not Client.valid_page(aliased,OWNER),"A malformed short name rejects the page: " + str(bad))
	var extra := page()
	extra["nickname"] = "aamir"
	check(not Client.valid_page(extra,OWNER),"Any other extra key still rejects the page")
	check(client.friend_alias() == "" and client.share_id() == OWNER,"Without a short name the player shares their ID")
	response = {"ok":true,"data":{"schema_version":1,"player_id":"g".repeat(22),"request_id":"h".repeat(22),"status":"outgoing"}}
	for typed: String in ["friend-aamir","Friend-Aamir","aamir","AAMIR"," https://aamirazeez.com/after-you/link#friend-aamir ","https://aamirazeez.com/after-you/link/?c=friend-Aamir"]:
		check(await client.add_friend(typed) and calls.back().path == "/v1/friends/request" and calls.back().body == {"schema_version":1,"friend_code":"aamir"},"A short name is sent lowercased for the server to resolve: " + typed)
	var count := calls.size()
	for rejected: String in ["friend-aa","a!mir","friend-" + "a".repeat(19)]:
		check(not await client.add_friend(rejected) and client.last_error == PlayerCopy.FRIEND_CODE_INVALID and calls.size() == count,"A malformed short name never reaches the server: " + rejected)
	client.invalidate()
	aliased = page()
	aliased["friend_alias"] = "aamir"
	response = {"ok":true,"data":aliased}
	check(await client.refresh() and client.friend_alias() == "aamir" and client.share_id() == "aamir","A player with a short name shares it")
	count = calls.size()
	for own: String in ["friend-aamir","Aamir","friend-" + OWNER]:
		check(not await client.add_friend(own) and client.last_error == PlayerCopy.FRIEND_CODE_OWN and calls.size() == count,"Adding your own short name is refused locally: " + own)

## A live hint makes the list due early: a friends hint (which the server
## grants) a few seconds after the last read, a reopened socket only as early
## as a manual refresh may.
func _live_hints() -> void:
	client.invalidate()
	response = {"ok":true,"data":page()}
	check(await client.refresh(),"hint setup read")
	var count := calls.size()
	client.hint(false)
	check(not client.refresh_due() and client.refresh_wait_ms() == 30000,"A reopened socket waits for the server's own floor")
	client.hint(true)
	check(client.refresh_wait_ms() == Client.LIVE_FLOOR_MS,"A friends hint right after a read waits only the live floor")
	now += Client.LIVE_FLOOR_MS
	check(client.refresh_due() and await client.refresh() and calls.size() == count + 1,"The hinted read runs once")
	check(not client.refresh_due() and client.refresh_wait_ms() == 60000,"After it the page keeps its usual interval")
	now += 10000
	client.hint(true)
	check(client.refresh_due(),"A later hint makes the list due at once")
	ready = false
	client.hint(true)
	ready = true
	# A hint while a read is out: that read may predate the change, so one more follows within the floor.
	now += 60000
	hold = true
	client.refresh()
	client.hint(true)
	hold = false
	release.emit()
	await process_frame
	check(not client.busy and client.refresh_wait_ms() == Client.LIVE_FLOOR_MS,"A hint during a read makes one more read due a few seconds after it (%d)" % client.refresh_wait_ms())
	# The server had not opened that early read: it waits for the list's own floor, not the generic minute.
	now += 10000
	response = {"ok":false,"status":429,"code":"friends_refresh_limited","retry_after_ms":60000,"error":"Friends unavailable"}
	check(not await client.refresh(),"the early read is refused")
	var wait: int = client.refresh_wait_ms()
	check(wait >= 2 * Client.LIVE_FLOOR_MS and wait <= 30000,"A refused early read waits for the server's floor, not a minute (%d)" % wait)
	response = {"ok":true,"data":page()}

## While the socket is healthy its hints carry the list's changes, so the timed
## read comes every LIVE_REFRESH_MS and keeps online dots lit until just after
## the next one; without it the minute poll and the leases are back at once.
func _live_schedule() -> void:
	client.invalidate()
	client.live_health(true)
	response = {"ok":true,"data":page()}
	check(await client.refresh() and client.refresh_wait_ms() == Client.LIVE_REFRESH_MS,"A healthy socket reads the list every LIVE_REFRESH_MS (%d)" % client.refresh_wait_ms())
	check(client.refresh_wait_ms(true) == 30000,"A manual refresh keeps the server's own floor")
	var read_at := now
	now = read_at + 91000
	check(client.view().friends[0].online,"A dot read under a healthy socket outlives its 90 s lease until the next read")
	now = read_at + Client.LIVE_DOT_HOLD_MS
	check(not client.view().friends[0].online,"It goes out a little after the next timed read was due")
	var short := page()
	short.friends[0].expires_after_seconds = 5
	response = {"ok":true,"data":short}
	now += 200000
	check(await client.refresh(true),"short-lease read")
	read_at = now
	now = read_at + 4000
	check(client.view().friends[0].online,"A short lease still shows its dot")
	now = read_at + 5000 + Client.LIVE_REFRESH_MS
	check(not client.view().friends[0].online,"A held dot ends one poll after its own lease, not at the flat hold")
	response = {"ok":true,"data":page()}
	now = read_at + 91000
	client.hint(true)
	check(client.refresh_due(),"A friends hint still reads at once")
	check(await client.refresh(),"hinted read")
	read_at = now
	now += 20000
	client.live_health(false)
	check(client.refresh_wait_ms() == 40000,"A socket that drops brings back the minute poll from the last read (%d)" % client.refresh_wait_ms())
	now = read_at + 91000
	check(not client.view().friends[0].online,"and the dots last only as long as their leases")
	client.live_health(true)
	check(not client.view().friends[0].online,"A page whose socket dropped holds no dot when it comes back")
	client.live_health(false)
	var many := page()
	many.friends = []
	for i: int in Client.MAX_FRIENDS:
		var row: Dictionary = page().friends[0].duplicate()
		row.player_id = "%022d" % i
		row.request_id = "r%021d" % i
		many.friends.append(row)
	check(Client.valid_page(many,OWNER),"A page of MAX_FRIENDS rows is read")
	var extra: Dictionary = page().friends[0].duplicate()
	extra.player_id = "x".repeat(22)
	extra.request_id = "y".repeat(22)
	many.friends.append(extra)
	check(not Client.valid_page(many,OWNER),"A longer page is refused")
	many.friends.pop_back()
	var roster_path := "user://test_friend_roster_50.json"
	var roster := Roster.new(roster_path)
	roster.take_page("srv",OWNER,many)
	var reloaded := Roster.new(roster_path)
	var kept := 0
	for row: Dictionary in many.friends:
		if reloaded.status("srv",OWNER,row.player_id) == "accepted": kept += 1
	check(kept == Client.MAX_FRIENDS and Roster.MAX_ENTRIES > Client.MAX_FRIENDS,"The roster keeps every row of a full friends list (%d)" % kept)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(roster_path))

## Accepting a request makes due the list read that names the new friend, a
## few seconds after the last read, as a new outgoing request does (its card
## shows the username and look only once read); a friend who was already
## accepted keeps the usual interval.
func _accept_opens_named_read() -> void:
	client.invalidate()
	var asked := page()
	asked.friends[0].status = "incoming"
	asked.friends[0].online = false
	asked.friends[0].expires_after_seconds = 0
	asked.friends[0].join_available = false
	response = {"ok":true,"data":asked}
	check(await client.refresh() and client.refresh_wait_ms() == 60000,"accept setup read")
	now += 1000
	response = {"ok":true,"data":{"schema_version":1,"player_id":PEER,"request_id":REQUEST,"status":"accepted"}}
	check(await client.accept_friend(asked.friends[0]) and client.refresh_wait_ms() == Client.LIVE_FLOOR_MS - 1000,"Accept makes the naming read due a few seconds after the last read (%d)" % client.refresh_wait_ms())
	now += Client.LIVE_FLOOR_MS
	var count := calls.size()
	response = {"ok":true,"data":page()}
	check(client.refresh_due() and await client.refresh() and calls.size() == count + 1,"The naming read runs once")
	now += 1000
	response = {"ok":true,"data":{"schema_version":1,"player_id":PEER,"request_id":REQUEST,"status":"accepted"}}
	check(await client.accept_friend(page().friends[0]) and client.refresh_wait_ms() == 59000,"A friend already accepted opens no early read")
	response = {"ok":true,"data":{"schema_version":1,"player_id":"d".repeat(22),"request_id":"e".repeat(22),"status":"outgoing"}}
	check(await client.add_friend("d".repeat(22)) and client.refresh_wait_ms() == Client.LIVE_FLOOR_MS - 1000,"A new outgoing request opens the read that names it")
	response = {"ok":true,"data":{"schema_version":1,"player_id":"g".repeat(22),"request_id":"h".repeat(22),"status":"accepted"}}
	check(await client.add_friend("g".repeat(22)) and client.refresh_wait_ms() == Client.LIVE_FLOOR_MS - 1000,"Add on someone who had asked becomes a friendship and opens the naming read too")
	response = {"ok":true,"data":page()}

func _delayed_change() -> void:
	epoch += 1
	release.emit()
