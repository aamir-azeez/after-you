extends Node
## Friends (presentation/friends_screen.gd) and its glue: it builds the screen
## for the room this phone is in, and routes the screen's Leave, Host a room,
## Return to the current room and Join a friend's room.
##
## Main hosts it as a child and keeps the entry checks (_show_friends, which the
## room hub awaits inside its tap gate), the Friends and room event clients,
## friend_share_target, the room flows and room sharing. The flow keeps the
## screen and where its Back leads. It asks Main to navigate through the signals
## below, and reads Main only through this host contract (read at call time, so
## Main or a test can swap a service):
## - services: api, saves, relay_session, friend_nicknames, turn_notifications,
##   room_sharing, live_connection, _friends_client, _friend_events
## - identity: _relay_identity, _identity_context
## - screen: mode, ui, application_backgrounded, lifecycle_generation,
##   _sync_presence
## - room flow: friend_share_target, _friends_to_rooms, relay_lobby_flow
##   (open_lobby, lobby_action)
## - pop-up: notification_flow (friends_notice), which shows the screen's lines
## - names: display_name_flow (chip, flush, maybe_ask), for the header chip and
##   the first-run name prompt
## - node: add_child (the Friends layer stays Main's child)
## - leaderboards: ensure_relay_session, relay_session (capabilities), api
##   (player_id), _paid_content_hidden and saves (Reduce motion), for the page
##   opened over Friends; and for a run's replay,
##   presentation/shared_replay_launch.gd's host contract
## - sound: soundscape when Main has it (play_fixed_cue), for a celebration's tier
## Main asks is_open() and drives the screen through close(), hosting_hint(),
## refresh() and confirm_invite_link(). refresh() calls the screen's private
## _refresh, as Main's alert routing did.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const Typed = preload("res://services/typed_values.gd")
const FRIENDS_SCREEN_PATH := "res://presentation/friends_screen.gd"
const LEADERBOARD_SCREEN_PATH := "res://presentation/leaderboard_screen.gd"
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
const SharedReplayLaunch = preload("res://presentation/shared_replay_launch.gd")
const LeaderboardClient = preload("res://services/leaderboard_client.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
const Safety = preload("res://services/safety_client.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Usernames = preload("res://services/usernames.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const Personality = preload("res://services/personality.gd")
const PROFILE_PAGE_PATH := "res://presentation/profile_page.gd"
const ProfileClient = preload("res://services/profile_client.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const InviteShare = preload("res://services/invite_share.gd")
const OwnLook = preload("res://services/own_look.gd")
const FriendRoster = preload("res://services/friend_roster.gd")
## A leaderboard celebration sounds on the host's soundscape (play_on).
const Soundscape = preload("res://services/soundscape.gd")
## Main's mode while Friends is up.
const MODE_FRIENDS := "friends"

signal home_requested
signal rooms_requested
## Friends drew its hosting list.
signal hosting_view_ready(events: Array)

var host: Node
var screen: CanvasLayer
## A leaderboard run's replay this flow opened (_watch_replay), while it plays.
var _replay: Node3D
## Back from Friends goes Home when Friends opened from Home, else to the hub.
var _return_home := false
## The profile page up now, the kept profile reads (services/profile_client.gd) and the safety page a Report opened.
var _profile_page: CanvasLayer
var _profile_client: RefCounted
var _safety_page: CanvasLayer  # the report pop-up

func _init(main: Node = null) -> void:
	host = main

## Builds Friends once Main's entry checks have passed and the hub has gone.
## Whether Back from Friends goes Home (else to the rooms page).
func returns_home() -> bool:
	return _return_home

func open(from_home: bool, overview_host: bool = false) -> void:
	_return_home = from_home
	var client: RefCounted = host._friends_client(true)
	var events: RefCounted = host._friend_events()
	var shareable := {}
	var current := _current_room()
	var title := ""
	if current.get("api_version") == 2:
		var room: Dictionary = host.relay_session.coordinator.snapshot()
		title = RoomChapterTitle.for_room(room,"Current room")
		if room.get("host_id") == host.api.player_id: shareable = current.duplicate(true)
	host.mode = MODE_FRIENDS
	host._sync_presence()
	host.ui.visible = false
	screen = LazyScripts.fetch(FRIENDS_SCREEN_PATH).new()
	screen.overview_host = overview_host
	screen.client = client
	screen.event_client = events
	screen.nickname_store = host.friend_nicknames
	screen.name_chip = host.display_name_flow.chip
	if not client.page_read.is_connected(_page_read): client.page_read.connect(_page_read)
	screen.notification_transport = host.turn_notifications
	screen.live = host.live_connection
	screen.hosting_view_ready.connect(hosting_view_ready.emit)
	screen.room_shared.connect(host.room_sharing.send_owed_alert)
	screen.notice.connect(host.notification_flow.friends_notice)
	screen.poll_failed.connect(host.notification_flow.friends_poll_failed)
	screen.shareable_room = shareable
	screen.room_title = title
	screen.shared_room_title = _shared_room_title
	if not current.is_empty():
		var snapshot: Dictionary = host.relay_session.coordinator.snapshot()
		screen.room_status = "Waiting for friend" if snapshot.get("guest_id") == null else "Friend joined"
	screen.openable_room = not current.is_empty()
	screen.closed.connect(_leave)
	screen.host_requested.connect(_host)
	screen.open_requested.connect(_return_to_room)
	screen.join_requested.connect(_join)
	screen.block_player = _block_friend
	screen.view_profile = func(peer: Dictionary) -> void: open_profile(str(peer.player_id), false, peer)
	screen.profiles_on = profiles_on
	screen.profile_refs_on = profile_refs_on
	host.add_child(screen)
	_offer_leaderboards(screen)

## Blocks a friend or a request's sender from their Friends row through the shared
## safety client (its blocked list and saved names), with no shared room needed.
## "" when blocked, else the line Friends shows.
func _block_friend(row: Dictionary) -> String:
	var safety: RefCounted = Safety.new(host.api, host._relay_identity)
	if await safety.block_friend(row): return ""
	return safety.last_error if not safety.last_error.is_empty() else "Friends unavailable"

## The board open over a finish card (open_leaderboard_over).
var _board_over: CanvasLayer

## Reads the server's capabilities when this session has not yet.
func _offer_leaderboards(page: CanvasLayer) -> void:
	host.ensure_relay_session()
	var session: RefCounted = host.relay_session
	if session.capabilities.is_empty(): await session.load_capabilities(func() -> bool: return is_instance_valid(page) and page == screen)
	if not is_instance_valid(page) or page != screen: return
	# Profiles come on with the same answer: the rows draw again, so each friend's picture can open theirs.
	if session.profiles_supported(): screen._render_when_free()

## Leaderboards over Friends, open on `chapter_key` ("" for the first chapter):
## Home's podium (`from_home`: Back from the board goes straight Home), or a
## celebration's View board.
func open_leaderboards(chapter_key: String, from_home: bool = false) -> void:
	if not is_open() or host.application_backgrounded: return
	var board := _leaderboard_page(chapter_key)
	if from_home: board.closed.connect(func() -> void: if is_open(): screen.close.call_deferred())
	board.watch_requested.connect(func(parts: Array, chapter_key: String, reactions: Dictionary) -> void: _watch_replay(board, parts, chapter_key, reactions))
	screen.open_overlay(board)

## The one way a finish card (a room's end card, a duel's result) opens its level's board over itself; Back
## returns to that card as it is. Its runs don't play from here: the replay viewer takes the whole screen.
## Null, with the reason said, when boards are off or the phone is offline; null too while one is already up.
func open_leaderboard_over(over: Node, chapter_key: String) -> CanvasLayer:
	if is_instance_valid(_board_over) and not _board_over.is_queued_for_deletion(): return null
	if not host._leaderboards_offered():
		OfflineHold.say_reason(PlayerCopy.REFUSED_UNAVAILABLE)
		return null
	if OfflineHold.refuse(): return null
	var board := _leaderboard_page(chapter_key)
	board.watching = false
	# The level just played is listed and open, whatever this phone owns (a friend's Full Journey room).
	var shown: Callable = board.chapter_filter
	board.chapter_filter = func(key: String) -> bool: return key == chapter_key or bool(shown.call(key))
	board.chapter_lock_reason = func(key: String) -> String: return "" if key == chapter_key else _chapter_lock_reason(key)
	over.add_child(board)
	# Above the duel pages, under a player's overview.
	board.layer = 65
	_board_over = board
	return board

## The leaderboard screen wired to this player, not yet shown.
func _leaderboard_page(chapter_key: String) -> CanvasLayer:
	var board = LazyScripts.fetch(LEADERBOARD_SCREEN_PATH).new()
	board.chapter_key = chapter_key
	board.reduced_motion = bool(host.saves.data.settings.get("reduced_motion", false))
	board.play_cue = func(cue: String) -> void: Soundscape.play_on(host, cue)
	board.duels_on = host.relay_session != null and host.relay_session.duels_supported()
	board.client = LeaderboardClient.shared(host.api, str(host.api.player_id))
	board.player_id = str(host.api.player_id)
	board.chapter_filter = func(key: String) -> bool: return not (host._paid_content_hidden() and bool(Registry.descriptor(key).get("premium", false)))
	board.chapter_lock_reason = _chapter_lock_reason
	board.view_player = func(key: String, row: Dictionary, slot: int) -> void: show_board_player(board, key, row, slot)
	board.notice.connect(host.notification_flow.friends_notice)
	return board

## Why the player has not unlocked the chapter, "" when they have: the level browser's check and words (Journey's entries).
func _chapter_lock_reason(key: String) -> String:
	var item := ChapterArt.entry(key)
	item.locked = item.premium and not host._full_journey_access()
	ChapterUnlocks.lock_entry(item, host._chapter_unlocks())
	if not bool(item.locked): return ""
	var reason := str(item.get("unlock_reason", ""))
	return reason if not reason.is_empty() else PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY

## Whether the server has player profiles on for this session (relay_online_session.gd profiles_supported).
func profiles_on() -> bool:
	return host.relay_session != null and host.relay_session.profiles_supported()

## Whether the overview of a friend request's player or a top 10 leaderboard player may open: profiles on, and the server
## reads those refs (relay_online_session.gd profile_refs_supported). A server without it shows no button.
func profile_refs_on() -> bool:
	return profiles_on() and host.relay_session.profile_refs_supported()

## Whether someone else's overview can open now. When it cannot (the server has no profiles, or the phone is
## offline) the toast says so, so a tap never does nothing.
func profile_available() -> bool:
	if not profiles_on():
		OfflineHold.say_reason(PlayerCopy.PROFILE_UNAVAILABLE)
		return false
	return not OfflineHold.refuse()

## The overview of the player in `slot` of the board row `row` (leaderboard_rows.gd) on board `key`, over `over`.
## Your own player opens from this phone (offline too): a waiting run's first pip, or the name on the row that is
## yours. Anyone else's needs the server to read the ref and the phone online; a row that hides its names has no
## ref. Each refusal says why through a toast.
func show_board_player(over: Node, key: String, row: Dictionary, slot: int) -> CanvasLayer:
	var ref := board_player_ref(key, row, slot)
	if ref.is_empty():
		OfflineHold.say_reason(PlayerCopy.REFUSED_UNAVAILABLE)
		return null
	if ref != ProfileClient.ME and not profile_refs_on():
		OfflineHold.say_reason(PlayerCopy.PROFILE_UNAVAILABLE)
		return null
	return show_profile_over(over, ref)

## The overview ref of the player in `slot` of `row`: "me" for your own, "board:..." for another listed player,
## "" when the row has none (names hidden, or a waiting run's partner).
func board_player_ref(key: String, row: Dictionary, slot: int) -> String:
	var pending := bool(row.get("pending", false))
	if pending: return ProfileClient.ME if slot == int(row.get("seat", 0)) else ""
	var names: Variant = row.get("names")
	if not names is Array or names.size() != 2 or str(row.get("entry_id", "")).is_empty(): return ""
	if slot == _own_name_slot(names): return ProfileClient.ME
	return "board:%s:%s:%d" % [key, str(row.entry_id), slot]

## The slot of `names` that is your own shown name, or -1 (also when both read alike, so neither is taken for you).
func _own_name_slot(names: Array) -> int:
	var scope: Dictionary = host._names_scope()
	var mine: String = DisplayNames.shared().own_shown(str(scope.get("server", "")), str(scope.get("owner", "")))
	var found := -1
	for slot in range(names.size()):
		if str(names[slot]) != mine: continue
		if found >= 0: return -1
		found = slot
	return found

## The overview ref for the other member of a room ("" when there is none to open): a friend by id, else their role in the
## room (the server reads a room ref for a member of it). `host_id` and `guest_id` as the room names them.
func room_partner_ref(room_id: String, host_id: String, guest_id: String) -> String:
	var me := str(host.api.player_id)
	if not profiles_on() or room_id.is_empty() or host_id.is_empty() or guest_id.is_empty() or me not in [host_id, guest_id]: return ""
	# A public duel's stand-in partner has no room to ask by (the duel's own seats open it).
	if not RoomPartnerNames.public_partner(room_id, func(_friend: String) -> String: return "").is_empty(): return ""
	var partner := guest_id if host_id == me else host_id
	return partner if is_friend(partner) else "room:%s:%s" % [room_id, "guest" if host_id == me else "host"]

## The overview of a room's other member over `over` (room_partner_ref); null when there is none.
func show_room_partner(over: Node, room_id: String, host_id: String, guest_id: String) -> CanvasLayer:
	var ref := room_partner_ref(room_id, host_id, guest_id)
	if ref.is_empty():
		OfflineHold.say_reason(PlayerCopy.PROFILE_UNAVAILABLE if not profiles_on() else PlayerCopy.REFUSED_UNAVAILABLE)
		return null
	var me := str(host.api.player_id)
	return show_profile_over(over, ref, 70, guest_id if host_id == me else host_id)

## A room row's two members as [host, guest]: a room list entry names them `member_ids`, a room's own snapshot
## `host_id` and `guest_id`. [] when it does not name two.
static func room_members(room: Dictionary) -> Array:
	var members: Array = room.get("member_ids", [])
	if members.size() == 2: return members
	if room.get("host_id") != null and room.get("guest_id") != null: return [room.host_id, room.guest_id]
	return []

## Whether `room` (a room list entry or snapshot) has another member whose overview can open now.
func room_has_overview(room: Dictionary) -> bool:
	var members := room_members(room)
	return members.size() == 2 and not room_partner_ref(str(room.get("room_id", "")), str(members[0]), str(members[1])).is_empty()

## The overview of `room`'s other member over `over` (show_room_partner); a room without two members says so.
func show_room_of(over: Node, room: Dictionary) -> CanvasLayer:
	var members := room_members(room)
	if members.size() != 2:
		OfflineHold.say_reason(PlayerCopy.REFUSED_UNAVAILABLE)
		return null
	return show_room_partner(over, str(room.get("room_id", "")), str(members[0]), str(members[1]))

## A profile page over Friends: `ref` is "me" (Home's avatar: `from_home` sends Back straight Home), a friend's
## id with their Friends row `row`, or a seat ref ("duel:..." or "room:...") the profile client allows. Your own
## always opens (from what this phone keeps); anyone else's needs the server's profiles and says so when it
## cannot. A second tap on the page already up changes nothing.
func open_profile(ref: String, from_home: bool = false, row: Dictionary = {}) -> CanvasLayer:
	if not is_open(): return null
	var page := _profile_for(ref, from_home, row)
	if page != null: screen.open_overlay(page)
	return page

## The profile page for `ref`, ready to add, or null while nothing may open: your own always may; anyone else's
## needs the server's profiles on and the phone online (else a toast says so), and a second ask for the page
## already up changes nothing.
func _profile_for(ref: String, from_home: bool, row: Dictionary, report_id: String = "", seat_report: Dictionary = {}) -> CanvasLayer:
	if host.application_backgrounded: return null
	if not ProfileClient.valid_ref(ref):
		OfflineHold.say_reason(PlayerCopy.REFUSED_UNAVAILABLE)
		return null
	var is_me := ref == ProfileClient.ME
	if not is_me and not profile_available(): return null
	if is_instance_valid(_profile_page) and not _profile_page.is_queued_for_deletion() and _profile_page.ref == ref: return null
	if _profile_client == null: _profile_client = ProfileClient.new(host.api, host._relay_identity)
	var page = LazyScripts.fetch(PROFILE_PAGE_PATH).new()
	# Your own page without server profiles never asks the server: it is built from this phone alone.
	page.client = _profile_client if not is_me or profiles_on() else null
	if is_me: page.local_profile = host._own_profile_local
	page.ref = ref
	page.soundscape = host.get("soundscape")
	page.reduced_motion = bool(host.saves.data.settings.get("reduced_motion", false))
	page.chapter_keys.assign(Registry.shared_keys().filter(func(key: String) -> bool: return not (host._paid_content_hidden() and bool(Registry.descriptor(key).get("premium", false)))))
	if ref == ProfileClient.ME:
		var own: RefCounted = host._friends_client(true)
		page.own_outfit = OwnLook.outfit
		page.talk_now = func() -> String: return Personality.own(host.saves.data.settings)
		page.pick_talk = func(mood: String) -> bool: return Personality.save(host.get("settings_flow"), mood)
		page.id_text = _own_code(own)
		# The friends list answers after launch: the code then fills in on the open page, never the raw player id first.
		if own.view().is_empty():
			# A page opened before the list answered left its own wait behind: this page takes its place.
			if own.page_read.is_connected(_fill_own_code): own.page_read.disconnect(_fill_own_code)
			own.page_read.connect(_fill_own_code.bind(page, own), CONNECT_ONE_SHOT)
		page.share_id = _share_my_id
		page.change_outfit = host._change_outfit_from_profile
	elif not row.is_empty():
		var friend := str(row.player_id)
		page.block_player = func() -> String: return await _block_friend(row)
		if can_report_friend(row): page.report_player = func() -> void: _report_friend(page, friend)
	elif can_report_player(report_id):
		page.report_player = func() -> void: _report_friend(page, report_id)
		# A friend met in a duel or room can be blocked from here too: Block needs their row on the Friends list.
		var known := _friend_row(report_id)
		if known.has("request_id"): page.block_player = func() -> String: return await _block_friend(known)
	elif can_report_seat(seat_report):
		page.report_player = func() -> void: _report_friend(page, "", seat_report)
	if ref != ProfileClient.ME:
		var known_id := str(row.get("player_id", "")) if not row.is_empty() else (report_id if not report_id.is_empty() else ref)
		_identify(page, known_id, row)
		_wire_add_friend(page, ref, known_id, seat_report)
	page.notice.connect(host.notification_flow.friends_notice)
	if from_home: page.closed.connect(func() -> void: if is_open(): screen.close.call_deferred())
	_profile_page = page
	return page

## Friend requests this session sent from an overview, by ref: the page opens again reading Request sent for a player
## whose id this phone does not have (request_out).
var _asked_refs: Dictionary = {}

## The one Add friend of every overview (hidden on your own, Friends for a friend, Request sent while one is out), whichever
## screen opened it: a lobby, a leaderboard, a duel, Friends, a result. `known_id` is the player's id when this phone has it
## (else the ref itself, which only an id-shaped ref makes an id). It goes by id, by a public duel's seat (`seat_report`), or by
## ref for a top 10 or room player the server resolves. A refusal answers the reason line the page shows as a toast.
func _wire_add_friend(page, ref: String, known_id: String, seat_report: Dictionary) -> void:
	var by_id := Typed.valid_id(known_id)
	# Whether this player is a friend is not known yet: nothing is offered until the list arrives.
	if not can_offer(known_id):
		_offer_once_known(page, ref, known_id, seat_report)
		return
	page.request_sent = request_out(known_id if by_id else "", _asked_refs.has(ref))
	page.add_friend = func() -> String:
		var line := await _send_friend_request(ref, known_id if by_id else "", seat_report)
		if line.is_empty(): _asked_refs[ref] = true
		return line

## Whether a request to player `id` is out, for every Add friend button. The friends list says so once it is read, so a
## request cancelled, declined or since accepted and undone offers Add friend again; `asked` (this session sent one)
## stands in only while there is no list or no id.
func request_out(id: String, asked: bool) -> bool:
	if id.is_empty(): return asked
	return _link_status(id) == "outgoing" or asked and _list().is_empty()

## "" once Add friend for the player `ref` names went, else the words for why not.
func _send_friend_request(ref: String, id: String, seat_report: Dictionary) -> String:
	if not id.is_empty():
		return "" if await befriend(id) else befriend_failure()
	var duels: Variant = host.get("duels_flow")
	if not seat_report.is_empty() and duels != null:
		return await duels.public().befriend_line(str(seat_report.board), str(seat_report.duel_id), int(seat_report.seat))
	if ref.begins_with("duel:") or _profile_client == null or not host.relay_session.profile_friend_supported(): return PlayerCopy.PROFILE_UNAVAILABLE
	var answer: Dictionary = await _profile_client.befriend(ref)
	if answer.get("ok", false): return ""
	var code := str(answer.get("code", ""))
	if code == "friend_unavailable": return PlayerCopy.PROFILE_FRIEND_UNAVAILABLE
	var full := PlayerCopy.friend_full_line(code)
	return full if not full.is_empty() else PlayerCopy.PEOPLE_FAILED

## The friends list this session has read; {} until then.
func _list() -> Dictionary:
	var client: RefCounted = host._friends_client(false)
	return {} if client == null else client.view()

## Whether this phone can say who is a friend: a list read this session, or one kept from before, else the list is
## asked for (services/partner_friends.gd known, as the room screens ask).
func link_known() -> bool:
	if not _list().is_empty(): return true
	var partner: Variant = host.get("partner_friends")
	return partner != null and partner.known()

## Whether an Add friend (or Friends) may show for player `id` yet. Without an id (a duel stranger, a ref) there is
## nobody to know.
func can_offer(id: String) -> bool:
	return not Typed.valid_id(id) or link_known()

## A people strip person's Add friend fields for player `id` (presentation/kit/people_strip.gd).
func friend_fields(id: String, asked: bool) -> Dictionary:
	var fields := {"known": can_offer(id), "friend": not id.is_empty() and is_friend(id), "sent": request_out(id, asked)}
	var partner: Variant = host.get("partner_friends")
	if not fields.known and partner != null: fields.merge({"arrived": partner.arrived, "again": friend_fields.bind(id, asked)})
	return fields

## The overview open before the list arrived gets its Add friend, or Friends, when it does.
func _offer_once_known(page, ref: String, known_id: String, seat_report: Dictionary) -> void:
	var partner: Variant = host.get("partner_friends")
	if partner == null: return
	var waiting: WeakRef = weakref(page)
	partner.arrived.connect(func() -> void:
		var open: Variant = waiting.get_ref()
		if open == null or not link_known(): return
		_identify(open, known_id, {})
		_wire_add_friend(open, ref, known_id, seat_report)
		open.refresh_actions(), CONNECT_ONE_SHOT)

## "accepted", "outgoing", "incoming" or "" for `id`: by the list this session read, else by the kept roster, so a
## restart forgets no friend and costs no read.
func _link_status(id: String) -> String:
	var list := _list()
	if not list.is_empty():
		for row: Dictionary in list.get("friends", []):
			if row.player_id == id: return str(row.get("status", ""))
		return ""
	var api: Variant = host.get("api")
	return "" if api == null else FriendRoster.shared().status(str(api.base_url), str(api.player_id), id)

## Your code on your own page: "" until the friends list has said whether you have a username or short name, so the
## raw player id never shows as the code first (a player with neither shares the id from then on).
func _own_code(own: RefCounted) -> String:
	if own.view().is_empty() and own.username().is_empty(): return ""
	return ShareCodes.display(ShareCodes.FRIEND, own.share_id())

## The friends list answered: the open own page takes its code (a page closed meanwhile is skipped).
func _fill_own_code(page, own: RefCounted) -> void:
	if is_instance_valid(page) and not page.is_queued_for_deletion(): page.set_code(_own_code(own))

## The one place a page for another player gets its name and, for an accepted friend, the friend badge and id,
## whichever screen opened it (a Friends row, a board, a duel, a room): the same player reads the same everywhere.
## `player_id` is "" for a seat ref (a stranger's id stays hidden), then the page keeps the server's name or "Player".
func _identify(page, player_id: String, row: Dictionary) -> void:
	if not Typed.valid_id(player_id):
		page.name_for = Callable()
		return
	var known := row if not row.is_empty() else _friend_row(player_id)
	var base := str(host.api.base_url)
	var me := str(host.api.player_id)
	page.name_for = func(given: String) -> String:
		var shown: String = host.friend_nicknames.display_name(base, me, player_id, given)
		return "" if shown == FriendNicknames.FALLBACK else shown
	if known.get("status") != "accepted": return
	page.is_friend = true
	# A friend only the kept roster knows has no name to build the code from yet.
	if not known.has("request_id") and row.is_empty(): return
	var username := str(known.get("username", ""))
	page.id_text = ShareCodes.display(ShareCodes.FRIEND, Usernames.key(username) if Usernames.valid_remote(known.get("username")) else player_id)

## A profile page over an end page (a duel's result, Turn saved) that is not Friends: `ref` is a friend's id or a
## seat ref, `over` the page it covers, and `layer_above` the layer it draws on. Nothing opens without profiles on.
## `report_id` is the player's id when this phone knows it and played a match with them (a stranger's id stays hidden,
## so a seat ref has none): the page then has Report, which the server takes for 30 days after a match.
## `seat_report` is {board, duel_id, seat} for a stranger of a public duel this phone sat in: Report then goes by seat.
func show_profile_over(over: Node, ref: String, layer_above: int = 70, report_id: String = "", seat_report: Dictionary = {}) -> CanvasLayer:
	var page := _profile_for(ref, false, {}, report_id, seat_report)
	if page == null: return null
	over.add_child(page)
	page.layer = layer_above
	return page

## The accepted Friends row of `id` on the list this phone last read; {} when there is none. Before a list is read,
## a friend the kept roster knows has a row with no request_id (nothing can be sent about it yet).
func _friend_row(id: String) -> Dictionary:
	if id.is_empty(): return {}
	var list := _list()
	if list.is_empty(): return {"player_id": id, "status": "accepted"} if _link_status(id) == "accepted" else {}
	for row: Dictionary in list.get("friends", []):
		if row.player_id == id and row.get("status") == "accepted": return row
	return {}

## Whether `id` is an accepted friend, as far as this phone knows.
func is_friend(id: String) -> bool:
	return not _friend_row(id).is_empty()

## Asks `id` to be a friend (the friend request every Add friend sends); true once it went.
func befriend(id: String) -> bool:
	var client: RefCounted = host._friends_client(true)
	if id.is_empty() or client == null: return false
	return await client.add_friend(id)

## The words for the last Add friend that failed: the shared server-code map's line, else the general one.
func befriend_failure() -> String:
	var client: RefCounted = host._friends_client(false)
	return client.last_error if client != null and not client.last_error.is_empty() else PlayerCopy.PEOPLE_FAILED

## Your own friend code, shared as Home's invite does (the share sheet, else copied).
func _share_my_id() -> void:
	var client: RefCounted = host._friends_client(false)
	var alias: String = client.friend_alias() if client != null else ""
	InviteShare.share(alias if not alias.is_empty() else str(host.api.player_id), host.invite_share_text, host.invite_clipboard_copy)

## Whether Report shows on the profile of this Friends row: an accepted friend, and the server takes by-id reports.
func can_report_friend(row: Dictionary) -> bool:
	return row.get("status") == "accepted" and can_report_player(str(row.get("player_id", "")))

## Whether Report shows for a player met in a match, by id: the server takes by-id reports, and the id is known.
func can_report_player(id: String) -> bool:
	return Typed.valid_id(id) and host.relay_session != null and host.relay_session.friend_report_supported()

## Whether Report shows for a public duel's stranger, by seat: the server takes seat reports and the duel and seat are known.
func can_report_seat(seat_report: Dictionary) -> bool:
	return not seat_report.is_empty() and host.relay_session != null and host.relay_session.seat_report_supported()

## Report from any player's overview, whatever opened it (Friends, a duel result, a room, a board): the shared
## report pop-up (report_popup.gd) opens over the overview, which stays up behind its dim and and it holds the
## page's own cards (hold_modal). Nothing opens without a live overview.
func _report_friend(page: CanvasLayer, friend: String, seat_report: Dictionary = {}) -> void:
	if is_instance_valid(_safety_page) and not _safety_page.is_queued_for_deletion(): return
	if not is_instance_valid(page) or not page.is_inside_tree() or host.application_backgrounded: return
	var target := {"name": page.shown_name(), "hide": page.given_name(), "client": Safety.new(host.api, host._relay_identity)}
	if seat_report.is_empty(): target["friend"] = friend
	else: target["seat"] = seat_report
	_safety_page = ReportPopup.open(page, target, func(line: String) -> void:
		if is_instance_valid(page): page.refresh_name()
		host._toast(line))
	page.hold_modal(_safety_page.modal)

## A leaderboard run's replay in the shared replay viewer, full screen as Replays
## plays one (presentation/shared_replay_launch.gd). Friends and the board hide
## meanwhile; leaving shows them again, and closing Friends closes it too.
func _watch_replay(board: CanvasLayer, parts: Array, chapter_key: String, reactions: Dictionary = {}) -> void:
	if not is_open() or host.application_backgrounded or is_instance_valid(host.shared_replay_child) or parts.is_empty():
		board.replay_closed()
		return
	_replay = SharedReplayLaunch.make(host, parts)
	_replay.leaderboard_chapter = chapter_key
	_replay.board_reactions = reactions
	_replay.closed.connect(func() -> void: _leave_replay(board))
	screen.visible = false
	SharedReplayLaunch.show(host, _replay)

func _leave_replay(board: CanvasLayer) -> void:
	if not is_instance_valid(_replay) or host.shared_replay_child != _replay: return
	_replay = null
	SharedReplayLaunch.close(host)
	if is_open(): screen.visible = true
	if is_instance_valid(board): board.replay_closed()

## A friends list read while Friends is up: display names may have just come
## on (the chip appears and the first-run prompt opens once), and a name
## waiting to be sent goes.
func _page_read() -> void:
	host.display_name_flow.flush()
	if not is_open(): return
	screen.show_name_chip()
	host.display_name_flow.maybe_ask(screen.page_root())

## A username this player just took (display_name_flow.gd): the kept friends
## page carries it, so an open Friends shows the new friend code at once.
func username_changed(name: String) -> void:
	var client: RefCounted = host._friends_client(false)
	if client != null: client.note_username(name)
	if is_open(): screen._render_when_free()

## Whether Friends is up.
func is_open() -> bool:
	return is_instance_valid(screen)

## Closes Friends for a screen Main shows instead. Main sets its mode first, so
## the screen's close does not navigate.
func close() -> void:
	if not is_instance_valid(screen): return
	# A run's replay opened from Friends goes with it (an account change, a room opening).
	if is_instance_valid(_replay) and host.shared_replay_child == _replay:
		_replay = null
		SharedReplayLaunch.close(host)
	var friends := screen
	screen = null
	friends.close()

## A hosting alert arrived while Friends is up: it reads its inbox now.
func hosting_hint() -> void:
	screen.hosting_hint()

## Reads the open Friends list again.
func refresh() -> void:
	await screen._refresh()

## An invite link names a friend: Friends asks before it sends the request.
func confirm_invite_link(friend: String) -> void:
	screen.confirm_invite_link(friend)

## The chapter of a room shared with friends, from that room's own record on
## this phone; "" when the phone does not have it.
func _shared_room_title(room: Dictionary) -> String:
	var room_id := str(room.get("room_id",""))
	if room.get("api_version") == 2 and host.relay_session != null:
		return RoomChapterTitle.title(host.relay_session.room_chapter(room_id),"")
	return ""

## The room Friends offers to return to: friend_share_target, while this player
## is still in it on this phone.
func _current_room() -> Dictionary:
	if not host._relay_identity().ready: return {}
	var room := {}
	var target: Dictionary = host.friend_share_target
	if target.get("api_version") == 2 and host.relay_session != null and host.relay_session.coordinator != null:
		room = host.relay_session.coordinator.snapshot()
	if room.get("room_id") != target.get("room_id") or host.api.player_id not in [room.get("host_id"),room.get("guest_id")]: return {}
	return target.duplicate(true)

func _host() -> void:
	if host.mode != MODE_FRIENDS or host.application_backgrounded or not host._relay_identity().ready: return
	host._friends_to_rooms()
	rooms_requested.emit()

func _return_to_room() -> void:
	if host.mode != MODE_FRIENDS or host.application_backgrounded: return
	var target := _current_room()
	if target.is_empty(): return
	host._friends_to_rooms()
	host.relay_lobby_flow.lobby_action("open",target.room_id)

func _leave() -> void:
	screen = null
	# Reads this page asked for and no longer needs stop waiting, so none holds
	# the room session busy after it (Home's Play with your friend waits for it).
	if host.api != null and host.api.has_method("drop_unwanted_requests"): host.api.drop_unwanted_requests()
	if host.mode == MODE_FRIENDS:
		host.ui.visible = true
		if _return_home: home_requested.emit()
		else: rooms_requested.emit()

func _join(descriptor: Dictionary) -> void:
	if host.mode != MODE_FRIENDS or host.application_backgrounded or not host._relay_identity().ready: return
	# The screen closes after emitting. Set the destination first so its close
	# callback cannot replace a successful room join with the rooms menu.
	host._friends_to_rooms()
	if descriptor.get("api_version") == 2:
		var room_id := str(descriptor.get("room_id",""))
		if host.relay_session != null and (room_id in host.relay_session.room_ids() or (host.relay_session.coordinator != null and host.relay_session.coordinator.snapshot().get("room_id") == room_id)):
			host.relay_lobby_flow.lobby_action("open",room_id)
		else:
			var identity: String = host._identity_context()
			# The lobby's own check carries the join over a pause and resume.
			var current: bool = await host.relay_lobby_flow.open_lobby()
			if not current or host.application_backgrounded or identity != host._identity_context(): return
			if room_id in host.relay_session.room_ids(): host.relay_lobby_flow.lobby_action("open",room_id)
			else: host.relay_lobby_flow.lobby_action("join",str(descriptor.get("invite_code","")))
