extends RefCounted
## Explicit friends operations; polling is owned by the visible friends screen.
const Presence = preload("res://services/friend_presence.gd")
const Api = preload("res://services/rooms_api.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Typed = preload("res://services/typed_values.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Usernames = preload("res://services/usernames.gd")
const OutfitPicture = preload("res://presentation/kit/outfit_picture.gd")
const FriendRoster = preload("res://services/friend_roster.gd")
const LiveConnection = preload("res://services/live_connection.gd")
const REFRESH_MS := 60000
const MIN_REFRESH_MS := 30000
## While the live socket is healthy its friends hints bring every change to the
## list and its presence hints light a friend who comes online, so the timed read only
## renews the online dots, at this multiple of the socket's own safety poll (LiveConnection.interval_ms).
const LIVE_REFRESH_MS := 2 * LiveConnection.SAFETY_POLL_MS
## An online dot from a read made while the socket was healthy stays lit until
## a little after the next timed read, but never longer than one poll after its
## own lease ends (a friend who just left goes dark soon); a lease alone shows 90 s at most.
const LIVE_DOT_HOLD_MS := LIVE_REFRESH_MS + 15000
## The most rows a list page may carry (the server's FRIEND_CAP_50 list).
const MAX_FRIENDS := FriendRoster.MAX_FRIENDS
const JOIN_COOLDOWN_MS := 3000
## A live hint's early read comes no sooner than this after the last read; the
## server grants the same early read when it sends the hint.
const LIVE_FLOOR_MS := 3000
## A list read succeeded and its page is kept (display names and the roster
## have taken it in).
signal page_read
var busy := false
var last_error := ""
## The server's error code for the last failed request, e.g. "room_not_found".
var last_code := ""
var clock_ms: Callable = Time.get_ticks_msec
var _api: Node
var _identity: Callable
var _transport: Callable
var _binding: Dictionary = {}
var _generation := 0
var _page: Dictionary = {}
var _observed_at := 0
## When the last list read started.
var _polled_at := 0
var _next_refresh := 0
## Whether the live socket is healthy now (live_health), and has been ever since the kept page was read.
var _live_healthy := false
var _dots_held := false
## Rows a presence hint lit, by player id: {request_id, at, seconds}. A list read that began after the hint replaces it.
var _lit: Dictionary = {}
var _next_manual_refresh := 0
var _refresh_floor_ms := MIN_REFRESH_MS
var _retry_until := 0
var _next_join := 0
## When the last list reply arrived (always after the server served it, so a
## floor timed from here never comes before the server's own).
var _last_read_at := -LIVE_FLOOR_MS
## A friends hint came while a list read was out; that read may predate the change.
var _hinted_mid_read := false
## The room the server last confirmed as shared with friends (or null), from a
## share reply or a list page, so a room card can show it without a list read.
var _shared: Variant = null
## Rooms this player closed or left this session: a read that still shows one as shared drops it and tells the server.
var _closed: Array = []

func _init(api: Node, identity: Callable, transport: Callable = Callable()) -> void:
	_api = api
	_identity = identity
	_transport = transport

func context() -> Dictionary:
	var value: Variant = _identity.call() if _identity.is_valid() else null
	if not value is Dictionary or value.get("ready") != true or not Presence.valid_id(value.get("player_id")): return {}
	if not is_instance_valid(_api) or _api.player_id != value.player_id or _api.device_token.is_empty(): return {}
	return {"player_id":value.player_id,"epoch":value.get("epoch",0),"base_url":_api.base_url,"credential_hash":str(_api.device_token).sha256_text()}

func invalidate() -> void:
	_generation += 1
	_binding = {}
	_page = {}
	_polled_at = 0
	_dots_held = false
	_lit = {}
	_next_refresh = 0
	_next_manual_refresh = 0
	_refresh_floor_ms = MIN_REFRESH_MS
	_retry_until = 0
	_next_join = 0
	_last_read_at = -LIVE_FLOOR_MS
	_hinted_mid_read = false
	_shared = null
	busy = false
	last_error = ""

func view() -> Dictionary:
	if context().is_empty() or context() != _binding: return {}
	var result := _page.duplicate(true)
	var now := int(clock_ms.call())
	for row: Dictionary in result.get("friends",[]):
		var until := _read_until(row)
		var lit := _lit_until(row)
		if lit > until and now < lit:
			row.online = true
			row.expires_after_seconds = maxi(1,ceili(float(lit - now) / 1000.0))
		elif now >= until:
			row.online = false
			row.expires_after_seconds = 0
	return result

## When the kept page says this row's dot ends.
func _read_until(row: Dictionary) -> int:
	var until := _observed_at + int(row.expires_after_seconds) * 1000
	if _dots_held and Typed.equal(row.online, true): until = maxi(until, mini(_observed_at + LIVE_DOT_HOLD_MS, until + LIVE_REFRESH_MS))
	return until

## When a presence hint says this row's dot ends; 0 with none.
func _lit_until(row: Dictionary) -> int:
	var beat: Dictionary = _lit.get(row.player_id,{})
	return 0 if beat.is_empty() or beat.request_id != row.request_id else _hint_until(beat)

## A hint's dot is held past its lease like a read's dot while the socket is healthy.
func _hint_until(beat: Dictionary) -> int:
	var until := int(beat.at) + int(beat.seconds) * 1000
	if _live_healthy: until = maxi(until, mini(int(beat.at) + LIVE_DOT_HOLD_MS, until + LIVE_REFRESH_MS))
	return until

## The live socket says a friend came online (a presence hint): this row's dot lights for `seconds`, as a list read would
## show it. A row this page lacks, a request that is not the row's, or a lease that ends no later than the dot already
## does (an out-of-order hint) is ignored. True when the page now shows something different.
func note_online(player_id: String, request_id: String, seconds: int) -> bool:
	if context().is_empty() or context() != _binding or seconds < 1 or seconds > 90: return false
	for row: Dictionary in _page.get("friends",[]):
		if row.player_id != player_id or row.request_id != request_id or row.status != "accepted": continue
		var beat := {"request_id":request_id,"at":int(clock_ms.call()),"seconds":seconds}
		if _hint_until(beat) <= maxi(_read_until(row),_lit_until(row)): return false
		_lit[player_id] = beat
		return true
	return false

## The room this player shares with friends, or null.
func shared_room() -> Variant:
	if context().is_empty() or context() != _binding: return null
	return _shared.duplicate(true) if _shared is Dictionary else null

## The player's short name from the current page (e.g. "aamir"), or "".
func friend_alias() -> String:
	var alias: Variant = view().get("friend_alias","")
	return alias if ShareCodes.is_alias(alias) else ""

## The player's username from the current page, with its capitals (e.g. "TheBlueBeanie"), or "".
func username() -> String:
	var name: Variant = view().get("username","")
	if Usernames.valid_own(name): return name
	# Before the friends list is read (just after launch), the username this phone kept answers.
	var who := context()
	if who.is_empty(): return ""
	var kept: String = DisplayNames.shared().username(str(who.base_url), str(who.player_id))
	return kept if Usernames.valid_own(kept) else ""

## What this player shares: their username in lowercase when they have one, else
## the short name, else their player ID.
func share_id() -> String:
	if not username().is_empty(): return Usernames.key(username())
	var alias := friend_alias()
	return alias if not alias.is_empty() else str(context().get("player_id",""))

func refresh_wait_ms(manual: bool = false) -> int:
	return maxi(0,maxi(_next_manual_refresh if manual else _next_refresh,_retry_until)-int(clock_ms.call()))

func refresh_due(manual: bool = false) -> bool:
	return refresh_wait_ms(manual) == 0

func join_wait_ms() -> int:
	return maxi(0,maxi(_next_join,_retry_until)-int(clock_ms.call()))

func refresh(manual: bool = false) -> bool:
	if not _bind() or busy: return false
	if not refresh_due(manual): return not _page.is_empty()
	var started := int(clock_ms.call())
	_polled_at = started
	_hinted_mid_read = false
	_next_refresh = started + maxi(_poll_ms(),_refresh_floor_ms)
	_next_manual_refresh = started + _refresh_floor_ms
	var response := await _request(HTTPClient.METHOD_GET,"/v1/friends")
	if not response.get("ok",false):
		# An early read the server had not opened (the change landed before it
		# served the previous one, or another phone of this player read the list)
		# waits for the server's own floor, not a minute, and never less than a few seconds.
		if str(response.get("code","")) == "friends_refresh_limited": _next_refresh = maxi(int(clock_ms.call()) + 2 * LIVE_FLOOR_MS, _last_read_at + _refresh_floor_ms)
		# A read that failed with no wait from the server holds back only the timed and background reads: the player's
		# own tap reads at once. The server's rate limits still hold it (_retry_until, the floor above).
		elif int(response.get("retry_after_ms",0)) <= 0 and last_code != "rate_limited": _next_manual_refresh = 0
		return false
	var data: Variant = response.get("data")
	if not valid_page(data,_binding.get("player_id","")):
		last_error = "Friends unavailable"
		return false
	_page = data.duplicate(true)
	for id: String in _lit.keys():
		if int(_lit[id].at) <= started: _lit.erase(id)
	_shared = _page.shared_room
	var stale := _shared != null and _closed.any(func(room: Dictionary) -> bool: return same_room(_shared,room))
	if stale:
		_shared = null
		_page.shared_room = null
	_observed_at = started
	_refresh_floor_ms = int(data.refresh_after_seconds) * 1000
	_next_manual_refresh = started + _refresh_floor_ms
	_next_refresh = started + maxi(_poll_ms(),_refresh_floor_ms)
	_dots_held = _live_healthy
	_last_read_at = int(clock_ms.call())
	if _hinted_mid_read:
		_hinted_mid_read = false
		_next_refresh = mini(_next_refresh, _last_read_at + LIVE_FLOOR_MS)
	_take_page()
	page_read.emit()
	if stale: await share_room(null)
	return true

## The read behind a tap that needs the list (a duel's friends to pick from): it waits out a read already on its way
## and is not held back by a failed background one. "" once there is a list, else the line for why not.
func read_for_tap() -> String:
	await _until_idle()
	if view().is_empty(): await refresh(true)
	return "" if not view().is_empty() else last_error

## A username this player just took (display_name_flow.gd): the kept page shows
## it, and the display name that follows it, until the next read.
func note_username(name: String) -> void:
	if not _page.has("username") or not Usernames.valid_own(name): return
	_page.username = name
	if _page.has("display_name"): _page.display_name = name

## Hands the kept page to the stores that outlive this client: the names
## friends chose and who is already a friend (for rooms and the room list).
func _take_page() -> void:
	var server := str(_binding.get("base_url",""))
	var owner := str(_binding.get("player_id",""))
	DisplayNames.shared().take_friends_page(server,owner,_page)
	FriendRoster.shared().take_page(server,owner,_page)

## The short news line between two list pages: a new friend request, a room a
## friend made available, or both; "" when nothing new. Friends and the live
## hint on other screens both use it, on the one shared page, so the same news
## is never said twice.
static func change_notice(before: Dictionary, after: Dictionary) -> String:
	if before.is_empty(): return ""
	var prior := {}
	for peer: Dictionary in before.get("friends",[]): prior[peer.player_id] = peer
	var request := false
	var room := false
	for peer: Dictionary in after.get("friends",[]):
		var old: Dictionary = prior.get(peer.player_id,{})
		if peer.status == "incoming" and (old.get("status") != "incoming" or old.get("request_id") != peer.request_id): request = true
		if peer.join_available and (not old.get("join_available",false) or old.get("request_id") != peer.request_id): room = true
	if request and room: return "New friend request · Room available"
	return "New friend request" if request else "Room available" if room else ""

## The live socket became healthy or stopped being so (live_connection.gd
## health_changed). Without it the timed read comes every REFRESH_MS again,
## counted from the last one, and dots last only as long as their leases.
func live_health(healthy: bool) -> void:
	_live_healthy = healthy
	if healthy: return
	_dots_held = false
	_next_refresh = mini(_next_refresh, _polled_at + maxi(REFRESH_MS,_refresh_floor_ms))

func _poll_ms() -> int:
	return LiveConnection.interval_ms(_live_healthy, REFRESH_MS, LIVE_REFRESH_MS)

## The live socket says the list changed. `granted` (a friends hint) makes the
## next read due now, at least LIVE_FLOOR_MS after the last; otherwise (the
## socket reopened) it comes as early as a manual refresh may.
func hint(granted: bool) -> void:
	if context().is_empty() or context() != _binding: return
	if granted and busy: _hinted_mid_read = true
	var due := maxi(int(clock_ms.call()), (_last_read_at + LIVE_FLOOR_MS) if granted else _next_manual_refresh)
	_next_refresh = mini(_next_refresh, due)

## How long a tap waits for a request already in flight before it gives up.
const IDLE_WAIT_MS := 6000

func add_friend(code: String) -> bool:
	# Accepts friend-<id>, a legacy bare ID or an invite link; the API receives only the bare ID.
	# A username or short name (friend-aamir) is sent as is and the server resolves it.
	var parsed := ShareCodes.parse(code,ShareCodes.FRIEND)
	if not parsed.ok or not (Presence.valid_id(parsed.id) or ShareCodes.is_alias(parsed.id)):
		last_error = ShareCodes.error_message(parsed,PlayerCopy.FRIEND_CODE_INVALID)
		return false
	if parsed.id in [context().get("player_id"),friend_alias(),Usernames.key(username())]: last_error = PlayerCopy.FRIEND_CODE_OWN; return false
	return await _mutation(HTTPClient.METHOD_POST,"/v1/friends/request",{"schema_version":1,"friend_code":parsed.id})

func accept_friend(row: Dictionary) -> bool:
	if not _row(row): return false
	var accepted := await _mutation(HTTPClient.METHOD_POST,"/v1/friends/accept",{"schema_version":1,"player_id":row.player_id,"request_id":row.request_id})
	# A full friend list refuses an Accept with its own line, so the tap always says why.
	if not accepted and last_code == "friend_list_full": last_error = PlayerCopy.FRIEND_LIST_FULL_ACCEPT
	return accepted

func remove_friend(row: Dictionary) -> bool:
	if not _row(row): return false
	return await _mutation(HTTPClient.METHOD_DELETE,"/v1/friends/"+str(row.player_id),{"schema_version":1,"request_id":row.request_id})

## Drops a row another service already took off the server's lists (a block from
## Friends, services/safety_client.gd block_friend), as a removal here does.
func drop_row(row: Dictionary) -> void:
	if not _row(row) or _page.is_empty(): return
	_page.friends = _page.friends.filter(func(peer: Dictionary) -> bool: return peer.player_id != row.player_id or peer.request_id != row.request_id)
	_take_page()

func share_room(room: Variant) -> bool:
	if room != null and not _room(room): return false
	var response := await _request(HTTPClient.METHOD_POST,"/v1/friends/share",{"schema_version":1,"room":room})
	if not response.get("ok",false): return false
	var data: Variant = response.get("data")
	if not data is Dictionary or data.size() != 2 or not Typed.equal(data.get("schema_version"), 1) or not data.has("shared_room") or not same_room(data.shared_room,room):
		last_error = "Friends unavailable"
		return false
	# The response confirms only our sharing choice. Keep friends and their
	# original presence observation time without forcing another list request.
	_shared = room.duplicate(true) if room is Dictionary else null
	if not _page.is_empty(): _page.shared_room = room.duplicate(true) if room is Dictionary else null
	return true

## A room this player closed or left stops being the shared one: the card drops it at once and the
## server is told (the server keeps a share until told otherwise).
func unshare_closed(version: int, room_id: String) -> void:
	var closed := {"api_version": version, "room_id": room_id}
	if not _closed.any(func(room: Dictionary) -> bool: return same_room(room,closed)): _closed = (_closed + [closed]).slice(-8)
	if not same_room(shared_room(), {"api_version": version, "room_id": room_id}): return
	_shared = null
	if not _page.is_empty(): _page.shared_room = null
	await share_room(null)

func join_friend(row: Dictionary) -> Dictionary:
	if not _row(row) or not _bind() or busy: return {}
	if join_wait_ms() > 0:
		# A tap in the cooldown says so instead of doing nothing.
		last_code = "join_cooldown"
		last_error = PlayerCopy.FRIEND_JOIN_WAIT
		return {}
	_next_join = int(clock_ms.call()) + JOIN_COOLDOWN_MS
	var response := await _request(HTTPClient.METHOD_POST,"/v1/friends/"+str(row.player_id)+"/join",{"schema_version":1,"request_id":row.request_id})
	if not response.get("ok",false):
		if response.get("code","") in ["friend_not_joinable","friend_room_unavailable","room_full","friend_unavailable","friend_not_found","player_blocked","friend_request_changed"]:
			for peer: Dictionary in _page.get("friends",[]):
				if peer.player_id == row.player_id and peer.request_id == row.request_id: peer.join_available = false
		return {}
	var data: Variant = response.get("data")
	if not data is Dictionary or data.size() != 4 or not Typed.equal(data.get("schema_version"), 1) or not _room({"api_version":data.get("api_version"),"room_id":data.get("room_id")}) or data.api_version != 2:
		# A room from the earlier islands, which are no longer in the game, cannot be joined.
		last_error = "Room unavailable"; return {}
	var code: Variant = data.get("invite_code")
	if not code is String or code.length() != 20: last_error = "Room unavailable"; return {}
	for character: String in code:
		if character not in "0123456789ABCDEF": last_error = "Room unavailable"; return {}
	var expected: String = ("v2:" + code).sha256_text().substr(0,22)
	if expected != data.room_id: last_error = "Room unavailable"; return {}
	return data.duplicate(true)

func _mutation(method: int, path: String, body: Dictionary) -> bool:
	var response := await _request(method,path,body)
	if not response.get("ok",false): return false
	var data: Variant = response.get("data")
	if method == HTTPClient.METHOD_DELETE:
		if not data is Dictionary or data.size() != 2 or not Typed.equal(data.get("schema_version"), 1) or not Typed.equal(data.get("removed"), true):
			last_error = "Friends unavailable"; return false
		if not _page.is_empty():
			_page.friends = _page.friends.filter(func(peer: Dictionary) -> bool: return peer.player_id != path.get_file() or peer.request_id != body.request_id)
	else:
		# A short name comes back as the player ID the server resolved it to.
		if not data is Dictionary or data.size() != 4 or not Typed.equal(data.get("schema_version"), 1) or not _row(data) or data.get("status") not in ["incoming","outgoing","accepted"] or data.player_id == _binding.get("player_id") or (data.player_id != body.get("player_id",body.get("friend_code")) and not ShareCodes.is_alias(body.get("friend_code"))):
			last_error = "Friends unavailable"; return false
		if path.ends_with("/accept") and (data.request_id != body.request_id or data.status != "accepted"):
			last_error = "Friends unavailable"; return false
		var index: int = -1
		for i in range(_page.get("friends",[]).size()):
			if _page.friends[i].player_id == data.player_id: index = i; break
		# A link that just became a friendship (Accept, or Add on someone who
		# had asked): the reply carries no name and the server names only
		# accepted rows, so the read that names the new friend is due now, a
		# few seconds after the last as a live hint makes it. Storing the
		# acceptance reopened the server's own list floor.
		if data.status == "accepted" and (index < 0 or _page.friends[index].status != "accepted"): hint(true)
		# A request just sent shows the other player's username and look only once the list is read, so that read is due now too.
		elif data.status == "outgoing" and index < 0: hint(true)
		if not _page.is_empty():
			# A link acknowledgement proves consent, not presence or sharing.
			# Its accepted row can immediately resolve a room via Check room.
			var row := {"player_id":data.player_id,"request_id":data.request_id,"status":data.status,"online":false,"expires_after_seconds":0,"join_available":false}
			# The row it replaces keeps its name and look, so a card never falls back to the stand-in picture between reads.
			if index >= 0:
				for kept: String in ["display_name","username","outfit"]:
					if _page.friends[index].has(kept): row[kept] = _page.friends[index][kept]
				_page.friends[index] = row
			elif _page.friends.size() < MAX_FRIENDS: _page.friends.append(row)
			else: _page = {}
		if path == "/v1/friends/request": FriendRoster.shared().note_request(str(_binding.get("base_url","")),str(_binding.get("player_id","")),str(data.player_id))
	if not _page.is_empty(): FriendRoster.shared().take_page(str(_binding.get("base_url","")),str(_binding.get("player_id","")),_page)
	return true

func _bind() -> bool:
	var current := context()
	if current.is_empty(): last_error = "Friends unavailable"; return false
	if current != _binding:
		invalidate()
		_binding = current
	return true

func _request(method: int, path: String, body: Dictionary = {}) -> Dictionary:
	# A tap (Add, Accept, Share, Remove) that lands while the list is being read waits its turn: the list read ends
	# in a moment, and a bare return here made Add friend answer "could not send" for a request that never went.
	if method != HTTPClient.METHOD_GET and busy: await _until_idle()
	if not _bind() or busy:
		last_error = "Friends unavailable"
		return {}
	busy = true
	last_error = ""
	last_code = ""
	var generation := _generation
	var response: Variant = await _transport.call(method,path,body.duplicate(true)) if _transport.is_valid() else await _api.request_json(method,path,body,func() -> bool: return generation == _generation and context() == _binding)
	if generation != _generation: return {}
	if context() != _binding:
		invalidate()
		return {}
	busy = false
	if not response is Dictionary: last_error = "Friends unavailable"; return {}
	if not response.get("ok",false):
		var code := str(response.get("code",""))
		last_code = code
		var retry := maxi(0,int(response.get("retry_after_ms",0)))
		if code == "rate_limited": retry = maxi(REFRESH_MS,retry)
		# The list's own floor: refresh() waits for exactly that, not the generic minute.
		var list_floor := code == "friends_refresh_limited" and method == HTTPClient.METHOD_GET and path == "/v1/friends"
		# A busy tap (Add, Accept, Share, Remove: the server limits each kind of tap on its own) holds only itself,
		# never the list's refresh or Join.
		var own_tap := code == "rate_limited" and method != HTTPClient.METHOD_GET and not path.ends_with("/join")
		if retry > 0 and not list_floor and not own_tap: _retry_until = maxi(_retry_until,int(clock_ms.call()) + retry)
		if method == HTTPClient.METHOD_GET and path == "/v1/friends" and not list_floor:
			_next_refresh = maxi(_next_refresh,int(clock_ms.call()) + REFRESH_MS)
		# The one shared map (RoomsApi.error_message) says why: full list, wait, gone room, outage.
		last_error = Api.error_message(code,method,path,int(response.get("status",0)),int(response.get("retry_after_ms",0)))
	return response

## Waits (at most IDLE_WAIT_MS) for the request in flight to end.
func _until_idle() -> void:
	var waited := 0
	while busy and waited < IDLE_WAIT_MS:
		await Engine.get_main_loop().create_timer(0.05).timeout
		waited += 50

## A display name as the wire carries it: null or a short string.
static func _name_shape(value: Variant) -> bool:
	return value == null or (value is String and value.length() <= 64)

static func _row(value: Dictionary) -> bool:
	return Presence.valid_id(value.get("player_id")) and Presence.valid_id(value.get("request_id"))

static func _room(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 2 or not Presence.valid_id(value.get("room_id")): return false
	var version: Variant = value.get("api_version")
	return (version is int or version is float) and (version == 1 or version == 2)

static func same_room(left: Variant, right: Variant) -> bool:
	if left == null or right == null: return left == null and right == null
	# JSON decodes integral numbers as floats. Compare the validated fields,
	# not Dictionary equality, which also compares the numeric variant types.
	return _room(left) and _room(right) and left.api_version == right.api_version and left.room_id == right.room_id

static func valid_page(value: Variant, owner: String) -> bool:
	# Optional keys, each only when the request asks for it: friend_alias (the
	# player's short name) and display_name (the player's own chosen name, and
	# each friend's on their row; services/display_names.gd), and username (the
	# same for usernames, on every row; services/usernames.gd). A name is only
	# checked for shape here: one that breaks the name rules is ignored later,
	# never a reason to refuse the page.
	if value is Dictionary and value.has("friend_alias") and not ShareCodes.is_alias(value.friend_alias): return false
	if value is Dictionary and value.has("display_name") and not _name_shape(value.display_name): return false
	if value is Dictionary and value.has("username") and not _name_shape(value.username): return false
	if not value is Dictionary or value.size() != 5 + int(value.has("friend_alias")) + int(value.has("display_name")) + int(value.has("username")) or not value.has("shared_room") or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("friend_code"), owner) or not value.get("friends") is Array or value.friends.size() > MAX_FRIENDS: return false
	var refresh: Variant = value.get("refresh_after_seconds")
	if not (refresh is int or refresh is float) or not is_finite(refresh) or refresh < 30 or refresh > 3600 or refresh != floor(refresh): return false
	if value.get("shared_room") != null and not _room(value.shared_room): return false
	var peers := {}
	for row: Variant in value.friends:
		if not row is Dictionary or row.size() != 6 + int(row.has("display_name")) + int(row.has("username")) + int(row.has("outfit")) or (row.has("outfit") and not OutfitPicture.valid(row.outfit)) or (row.has("display_name") and not _name_shape(row.display_name)) or (row.has("username") and not _name_shape(row.username)) or not _row(row) or row.player_id == owner or peers.has(row.player_id) or row.get("status") not in ["incoming","outgoing","accepted"] or not row.get("online") is bool or not row.get("join_available") is bool: return false
		var ttl: Variant = row.get("expires_after_seconds")
		if not (ttl is int or ttl is float) or not is_finite(ttl) or ttl < 0 or ttl > 90 or ttl != floor(ttl): return false
		if row.online != (ttl > 0) or ((row.online or row.join_available) and row.status != "accepted"): return false
		peers[row.player_id] = true
	return true
