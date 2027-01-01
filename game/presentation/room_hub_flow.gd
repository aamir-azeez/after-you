extends Node
## Play with a friend: the room hub (presentation/room_hub_screen.gd) and its
## glue. It opens and rebuilds the hub, lists Your rooms from the room inbox,
## this session's rooms and saved replays, removes and retries rooms, and routes
## the hub's Open, Host, Join and Friends taps, and Home's Play with your friend,
## through one busy-tap gate.
##
## Main hosts it as a child and keeps the room session, Friends and the relay
## lobby. The flow keeps the hub's own state: the screen, its
## inbox, and the chapter and visibility last chosen. It asks Main to navigate
## through the signals below, and reads Main only through this host contract
## (read at call time, so Main or a test can swap a service):
## - services: api, relay_session, shared_replays, live_connection (read once, in _ready)
## - identity and access: _relay_identity, _ensure_identity, _identity_context,
##   _hosting_lock_reason,
##   _paid_content_hidden, _online_gated, _friend_display_name, _chapter_marks,
##   _chapter_unlocks, fruit_spend_flow (unlock_level, for a chapter its Fruit price locks)
## Main's chapter unlocks read known_rooms(), from the same room list client
## the hub draws (rooms_client()).
## - screen: mode, ui, overlay, store_view_generation, lifecycle_generation,
##   application_backgrounded, _toast
## - room flow: _return_to_room_hub, _settle_room_flow, _room_session_idle, _prepare_ordinary_navigation, _friends_route_context,
##   _friends_route_current, _show_friends, forget_removed_room,
##   relay_lobby_flow (open_lobby,
##   lobby_action, join_room)
## - card kit: _card, _label, _paragraph, _list_button, _back_button
## - names and friends: display_name_flow (maybe_ask, the first-run name prompt),
##   partner_friends (Add friend on a finished room's menu)
## - node: add_child (the hub layer stays Main's child)
## Main asks is_open() and drives the hub through go_back(), redraw_chapters()
## and refresh(). It calls release() when another screen replaces the hub, and
## drop() when Friends takes over or the identity changes.
## RelayLobbyFlow calls select_chapter() when a chapter's rooms are checked.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const BusyTapGate = preload("res://presentation/busy_tap_gate.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const RelayLobbyFlow = preload("res://presentation/relay_lobby_flow.gd")
const ROOM_HUB_SCREEN_PATH := "res://presentation/room_hub_screen.gd"
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const ChapterThumbnailCatalog = preload("res://services/chapter_thumbnail_catalog.gd")
const RoomInboxClient = preload("res://services/room_inbox_client.gd")
const RetiredRoomMarks = preload("res://services/retired_room_marks.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const RoomLeaveSupport = preload("res://services/room_leave_support.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const SharedReplays = preload("res://services/shared_replay_collection.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const PartnerFriends = preload("res://services/partner_friends.gd")
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
const Typed = preload("res://services/typed_values.gd")
const CREAM := UiTokens.CREAM
## Main's mode while the hub (or its no-service card) is up.
const MODE_ROOMS := "rooms"
const RefreshClock = preload("res://services/refresh_schedule.gd")
const QueueClient = preload("res://services/queue_client.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const Safety = preload("res://services/safety_client.gd")
const QueueKit = preload("res://presentation/queue_kit.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const EnergyMeter = preload("res://presentation/duels/energy_meter.gd")
const EnergyFlow = preload("res://presentation/duels/duel_energy_flow.gd")
const DuelKit = preload("res://presentation/duels/duel_kit.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
## The hub has no timer of its own: its hint-driven reads never come due by time.
const LIVE_ONLY_INTERVAL_MS := 86400000

signal home_requested
signal journey_requested
signal hosting_locked_requested(chapter_key: String)
signal shared_replay_requested(room_id: String)

var host: Node
## The chapter last chosen or hosted in Play with a friend. Every rebuilt hub
## starts from it, so leaving for Friends or a room keeps the choice; First
## Steps is only the default before the first choice.
var selected_chapter := ChapterRegistry.latest_key(ChapterRegistry.FIRST_STEPS)
var host_visibility := "friends"
## The host panel's Hard chip as last chosen (services/hard_mode.gd).
var host_hard := false
var screen: CanvasLayer
var inbox: RefCounted
## The hub's taps (Continue, Open, Host, Join, Friends) go through one busy-tap
## gate (presentation/busy_tap_gate.gd): a tap made while earlier work its flow
## would refuse during is still running waits, with the tapped control saying
## so; a later tap replaces it; it runs only while this hub is still up.
## Requests themselves wait their turn in the API's request queue.
var _gate: BusyTapGate
var _tap_room := ""
## Whether the server offers Leave room, read only once the list shows a
## confirmed finished room. A failed leave forgets it.
var leave_support := RoomLeaveSupport.new()

## The room list client the hub and the chapter unlocks share (rooms_client()),
## and the API it was made for.
var _client: RefCounted
var _client_api: Node

## Hint-driven reads of the open hub's rooms (services/refresh_schedule.gd):
## one at a time, one more for hints that arrive while a read is out.
var _live_reads := RefreshClock.new()
## The queue's own read while Your rooms is up and a queue waits (REFRESH QUEUE_INTERVAL_MS), and a Match found card shown now.
var _queue_reads := RefreshClock.new()
var _match_card: Control
var _safety_page: CanvasLayer  # the report pop-up

func _init(main: Node = null) -> void:
	host = main

## A room changed (a turn, a join, a close), or the socket came back after
## dropping (LiveConnection.missed_hints): the open hub reads its rooms once.
func _ready() -> void:
	var live: Node = host.get("live_connection") if host != null else null
	if not is_instance_valid(live): return
	live.room_changed.connect(func(_room: String, _seq: int) -> void: _live_hint())
	live.missed_hints.connect(_live_caught_up)

func _live_hint() -> void:
	if is_open(): _live_reads.hint(Time.get_ticks_msec())

## Hints were missed since `since_ms` (the socket dropped, or the app was paused): one catch-up read.
func _live_caught_up(since_ms: int) -> void:
	if is_open(): _live_reads.hint(Time.get_ticks_msec(), since_ms)

func _process(_delta: float) -> void:
	if not is_open():
		_live_reads.bind("", 0)
		return
	var now := Time.get_ticks_msec()
	_live_reads.bind(str(screen.get_instance_id()), now, LIVE_ONLY_INTERVAL_MS)
	var shown: bool = host.mode == MODE_ROOMS and not host.application_backgrounded
	_queue_reads.bind("queue/%d" % screen.get_instance_id(), now, RefreshClock.QUEUE_INTERVAL_MS)
	var queue_ticket: Dictionary = _queue_reads.begin_if_due(now, shown and queue_on() and queue().waiting("friend"), false)
	if not queue_ticket.is_empty():
		var asked := screen
		await _read_queue(asked)
		_queue_reads.complete(queue_ticket, Time.get_ticks_msec(), true)
	var ticket: Dictionary = _live_reads.begin_if_due(now, host.mode == MODE_ROOMS and not screen.refreshing(), false)
	if ticket.is_empty(): return
	var hub := screen
	await refresh_when_idle(hub)
	_live_reads.complete(ticket, Time.get_ticks_msec(), true)

func show_rooms() -> void:
	if host._online_gated(): return
	if not host.api.configured():
		host.mode=MODE_ROOMS
		var frame: VBoxContainer = host._card(700)
		frame.add_child(host._label(PlayerCopy.MAIN_3A4A78824AC3,34,CREAM,true))
		frame.add_child(host._paragraph(PlayerCopy.MAIN_C372E9DBD93A))
		frame.add_child(host._list_button("Practice on your own",func(): journey_requested.emit()))
		frame.add_child(host._back_button("Back",func(): home_requested.emit(),false,host.BACK_LOOK))
		return
	if is_instance_valid(screen): return
	var view: int = host.store_view_generation
	var lifecycle: int = host.lifecycle_generation
	if not await host._ensure_identity(): return
	if view != host.store_view_generation or lifecycle != host.lifecycle_generation or host.application_backgrounded: return
	# A note from the check stays on the hub's own notice.
	var report := {"text": ""}
	if not await host._prepare_ordinary_navigation(func(text: String) -> void: report.text = text):
		if not report.text.is_empty(): host._toast(report.text)
		return
	open_hub(report.text)

## Home's Play with your friend (`source` is its button). The room session can
## still be busy with work that outlives its screen, such as a finished room's
## replay save after Watch replay or after that room's play; show_rooms cannot
## check the last room until it ends. The tap waits for it in the busy-tap gate,
## the button reading "Opening…", then opens the hub; a wait that runs out says why.
func open_from_home(source: Control) -> void:
	if _gate == null or _gate.area() != host.overlay:
		_gate = BusyTapGate.new(host.overlay)
		# Opening the hub is safe to start again, so a check stuck behind a slow server never leaves Play dead.
		_gate.bounded_run = true
	await _gate.tap(source, PlayerCopy.HUB_OPENING,
		_session_settled,
		show_rooms,
		func() -> bool: return host.mode == "home",
		func() -> void: host._toast(PlayerCopy.ROOMS_API_DA75E6F7A674))
	# The first time with names on, the name prompt opens over the room list.
	if is_instance_valid(screen): host.display_name_flow.maybe_ask(screen.page_root(), true)

## What Play waits for: the session free, or out only for a capabilities read,
## which show_rooms then waits for (Main._prepare_ordinary_navigation).
func _session_settled() -> bool:
	return not host.session_holds_tap()

## True while a tap on Play waits for the busy session or runs.
func tap_pending() -> bool:
	return _gate != null and (_gate.waiting() or _gate.running)

## Builds the hub without the entry checks of show_rooms; every room flow
## returns here. A notice, such as why a room could not be opened, shows above
## the room list.
func open_hub(notice: String = "", refresh: bool = true) -> void:
	if is_instance_valid(screen):
		screen.show_notice(notice)
		return
	host.mode=MODE_ROOMS
	host.ui.visible=false
	inbox = rooms_client()
	screen = LazyScripts.fetch(ROOM_HUB_SCREEN_PATH).new()
	screen.client = inbox
	screen.restore_choice(selected_chapter,host_visibility)
	screen.set_chapters(together_chapters())
	screen.completion_marks = host._chapter_marks()
	screen.display_name = _member_name
	# Show quick chat (services/quick_chat.gd): off hides the friend's line on a room row.
	screen.quick_chat = Callable(QuickChat, "enabled").bind(host.saves.data.settings)
	# A duel's room carries a small Duel tag (presentation/duels/duels_flow.gd room_kind).
	screen.duel_kind = host.duels_flow.room_kind if "duels_flow" in host and host.duels_flow != null else Callable()
	screen.turns_to_send = _turns_to_send
	screen.partner_friend = _partner_friend
	screen.partner_profile = _partner_profile
	screen.add_friend_requested.connect(_add_partner_friend)
	if host.get("partner_friends") != null: host.partner_friends.arrived.connect(screen.friends_arrived)
	screen.stranger_room = _stranger_room
	screen.report_requested.connect(_report_partner)
	screen.thumbnail_for = func(key: String) -> String: return ChapterThumbnailCatalog.path(key)
	screen.closed.connect(close)
	screen.friends_requested.connect(_open_friends)
	screen.chapter_picked.connect(func(key: String): selected_chapter = key)
	screen.locked_chapter_picked.connect(func(key: String, opener: Control) -> void: _refused(key, opener))
	screen.visibility_picked.connect(func(value: String): host_visibility = value)
	screen.hard_picked.connect(func(on: bool): host_hard = on)
	screen.room_open_requested.connect(_open_room)
	screen.cards_redrawn.connect(_follow_tap)
	screen.host_requested.connect(_host_room)
	screen.join_code_requested.connect(_join)
	screen.retry_requested.connect(_retry)
	screen.room_remove_requested.connect(_remove_room)
	screen.room_show_requested.connect(_show_room)
	screen.queue_join_requested.connect(_queue_join)
	screen.queue_locked_tapped.connect(func(reason: String) -> void: host._toast(reason))
	screen.full_journey_tapped.connect(func(chapter_key: String) -> void:
		_leave()
		hosting_locked_requested.emit(chapter_key))
	screen.queue_levels_requested.connect(func(entry: Dictionary) -> void: if is_open(): screen.change_queue(entry))
	screen.queue_leave_requested.connect(_queue_leave)
	screen.set_held_request.callv(_held_room_request())
	screen.set_leave_finished(_leave_offered())
	host.add_child(screen)
	screen.show_notice(notice)
	_show_queue(screen)
	_offer_hard(screen)
	if refresh: refresh_when_idle(screen)

## The chapter a hosted or checked room is for becomes the hub's choice.
func select_chapter(chapter_key: String) -> void:
	selected_chapter = chapter_key

## Whether the hub is up.
func is_open() -> bool:
	return is_instance_valid(screen)

## Android Back or Escape while the hub is up: the hub's own Back.
func go_back() -> void:
	screen.go_back()

## Draws the chapter cards again, for a change in hosting access.
func redraw_chapters() -> void:
	screen.set_chapters(together_chapters())

## Home's keepsake check ended while the hub was up (Main._service_hub_keepsakes):
## the chapter cards are drawn again with their locks. A tap the hub's gate
## holds or runs keeps the screen it was made on (its label and its chapter),
## so the redraw waits for it to run or give up, and for any finger to lift
## (at most RELEASE_WAIT_MS), checking both every frame: a finger lifting off
## Host or Join makes a tap in that same frame.
const RELEASE_WAIT_MS := 5000
func redraw_locks() -> void:
	var drawn := screen
	var tree := Engine.get_main_loop() as SceneTree
	var release_deadline := Time.get_ticks_msec() + RELEASE_WAIT_MS
	while _hub_still(drawn):
		var tap_held := _gate != null and _gate.area() == drawn and (_gate.waiting() or _gate.running)
		# The finger's wait starts once no tap is held (a held tap may wait longer).
		if tap_held: release_deadline = Time.get_ticks_msec() + RELEASE_WAIT_MS
		elif not TouchInput.press_held(drawn) or Time.get_ticks_msec() >= release_deadline: break
		await tree.process_frame
	if _hub_still(drawn): redraw_chapters()

func _hub_still(drawn: CanvasLayer) -> bool:
	return is_instance_valid(drawn) and drawn == screen and host.mode == MODE_ROOMS

## Reads the open hub's rooms again once earlier requests are done.
func refresh() -> void:
	await refresh_when_idle(screen)

## The hub is a layer above the overlay; any other screen replaces it, or the
## hub would cover that screen and take its taps.
func release() -> void:
	if not is_instance_valid(screen): return
	screen.queue_free()
	screen = null
	inbox = null
	host.ui.visible = true

## Frees the hub and leaves Main's ui as it is: Friends draws its own layer, and
## an identity change settles the screens itself.
func drop() -> void:
	if is_instance_valid(screen):
		screen.queue_free()
		screen = null
		inbox = null

## The hub gives way to the screen a tap leads to. Opening a room passes
## keep_inbox and leaves the inbox set, as it always has.
func _leave(keep_inbox: bool = false) -> void:
	if is_instance_valid(screen): screen.queue_free()
	screen = null
	if not keep_inbox: inbox = null
	host.ui.visible = true

## The host panel's Hard chip: shown only once the server says it hosts hard
## rooms, as the relay session or the hub's own capabilities read
## (services/room_leave_support.gd) last heard.
func _offer_hard(hub: Node) -> void:
	if not is_instance_valid(hub): return
	var session: RefCounted = host.relay_session
	var hosted: bool = (session != null and session.hard_mode_supported()) or leave_support.hard_offered(host._identity_context())
	hub.set_hard(hosted, host.hard_states(hosted), host_hard)

func refresh_when_idle(hub: CanvasLayer) -> void:
	# The hub's read takes its turn after a room save or replay delivery still
	# out, and keeps its saved list meanwhile.
	if not is_instance_valid(hub) or hub != screen: return
	host.send_unsent_turns()
	await hub.refresh()
	if is_instance_valid(hub) and hub == screen: hub.set_held_request.callv(_held_room_request())
	if queue_on(): await _read_queue(hub)
	# One capabilities read per identity: for Leave room on a finished room,
	# and for the Hard chip.
	var identity: String = host._identity_context()
	if not _lists_finished_room() and leave_support.known(identity): return
	await leave_support.read(host.api, identity, func() -> bool: return identity == host._identity_context())
	if is_instance_valid(hub) and hub == screen:
		hub.set_leave_finished(_leave_offered())
		_offer_hard(hub)
		_show_queue(hub)

## Only a list with a confirmed finished server room needs to know about Leave room.
func _lists_finished_room() -> bool:
	if inbox == null: return false
	for room: Dictionary in inbox.view().get("rooms",[]):
		if room.get("status") == "completed" and int(room.get("api_version",0)) == 2 and inbox.confirmed(room): return true
	return false

func _leave_offered() -> bool:
	return leave_support.offered(host._identity_context())

## After the hub's confirm step: "close" ends a room still in play for both
## members (DELETE), "leave" drops a room the other member closed,
## "leave_finished" leaves a finished room (the server erases this player's
## photos and reactions there and the friend keeps the room), and "hide" takes
## a finished room off this device's list without a request. The other
## member's inbox then shows a closed room as closed.
func _remove_room(room: Dictionary, action: String) -> void:
	var version := int(room.get("api_version",0))
	var room_id := str(room.get("room_id",""))
	if host.mode != MODE_ROOMS or not is_instance_valid(screen) or inbox == null or not host._relay_identity().ready or room_id.is_empty(): return
	var hub := screen
	var client: RefCounted = inbox
	if action == "hide":
		client.hide(room)
		hub.show_notice("")
		return
	if version != 2: return
	var identity: String = host._identity_context()
	var path := "/v%d/rooms/%s" % [version,room_id]
	hub.set_removing(true)
	var response: Dictionary
	if action == "close":
		response = await host.api.request_json(HTTPClient.METHOD_DELETE,path)
		# Already closed by the other member: the room is gone, so only the link remains.
		if not response.get("ok",false) and str(response.get("code","")) == "room_not_found" and identity == host._identity_context():
			response = await host.api.request_json(HTTPClient.METHOD_POST,path+"/leave",{"schema_version":1})
	elif action == "leave_finished":
		response = await host.api.request_json(HTTPClient.METHOD_POST,path+"/leave",{"schema_version":1,"leave_finished":true})
		if not response.get("ok",false):
			leave_support.forget()
			response["error"] = PlayerCopy.ROOM_LEAVE_IN_PLAY if str(response.get("code","")) == "room_not_closed" else PlayerCopy.ROOM_LEAVE_FAILED if int(response.get("status",0)) == 0 else PlayerCopy.ROOM_LEAVE_UNAVAILABLE
	else:
		response = await host.api.request_json(HTTPClient.METHOD_POST,path+"/leave",{"schema_version":1})
	# The server has acted even if the player has moved on; keep this device in step.
	if response.get("ok",false) and identity == host._identity_context():
		client.forget(version,room_id)
		host.forget_removed_room(version,room_id)
	if not is_instance_valid(hub) or hub != screen: return
	hub.set_removing(false)
	if response.get("ok",false): hub.show_notice("")
	else:
		hub.show_notice(str(response.get("error",PlayerCopy.ERR_UNKNOWN)))
		refresh_when_idle(hub)

## Show again on a hidden room: it returns to the list on this device.
func _show_room(room: Dictionary) -> void:
	if host.mode != MODE_ROOMS or not is_instance_valid(screen) or inbox == null: return
	inbox.show_again(room)
	screen.show_notice("")

## A create or join request saved before its reply arrived (it holds other rooms until it is
## retried), or a room with an unfinished redo request (only a note naming that room: it holds
## nothing else). Returns [kind, the redo room's title].
func _held_room_request() -> Array:
	if host.relay_session == null: return ["", ""]
	if not host.relay_session.pending_lobby().is_empty(): return ["lobby", ""]
	var room_id: String = host.relay_session.pending_redo_room()
	return ["redo", host.relay_session.room_title(room_id)] if not room_id.is_empty() else ["", ""]

func _retry(kind: String) -> void:
	if host.mode != MODE_ROOMS or host.relay_session == null or not host._relay_identity().ready: return
	var pending_redo: String = host.relay_session.pending_redo_room()
	_leave()
	# A retry needs the service's chapters, which a fresh start has not read yet.
	if not await host.relay_lobby_flow.open_lobby(): return
	if kind == "lobby": await host.relay_lobby_flow.lobby_action("retry")
	elif not pending_redo.is_empty(): await host.relay_lobby_flow.lobby_action("open",pending_redo)
	else: host._return_to_room_hub()

## The room list client: one for the flow, kept while the API in use is the
## same, so the hub and the chapter unlocks read one saved list and never
## parse it again per draw. It binds to the identity in use on each read.
func rooms_client() -> RefCounted:
	if _client == null or _client_api != host.api:
		_client = RoomInboxClient.new(host.api,host._relay_identity)
		_client.local = _local_history
		# Saved replays name rooms the server can no longer read; the hub
		# loads them, the chapter unlocks read only what is loaded.
		_client.finished = func() -> Array: return _saved_replay_rooms(is_open())
		_client_api = host.api
	return _client

## Every room this phone knows, as chapter keys, for the chapter unlocks
## (services/chapter_unlocks.gd): {"chapters": every room's, "finished":
## rooms finished on the server's word (the room list's own "completed") or
## the online session's (its last turn played)}. A room known from a saved
## replay counts as known only: that list holds waiting rooms and rooms in
## play too, and the hub's list names a placeholder row from it.
func known_rooms() -> Dictionary:
	var client := rooms_client()
	var chapters: Array = []
	var finished: Array = []
	for room: Dictionary in client.view().get("rooms", []): chapters.append(str(room.get("chapter_key", "")))
	for room: Dictionary in client.listed():
		if room.get("status") == "completed" and not RoomInboxClient.unresolved(room): finished.append(str(room.chapter_key))
	for room: Dictionary in _local_history():
		chapters.append(str(room.chapter_key))
		if room.status == "completed": finished.append(str(room.chapter_key))
	for room: Dictionary in _saved_replay_rooms(false): chapters.append(str(room.chapter_key))
	# Rooms on retired level versions are gone from every list, but what they unlocked stays (services/retired_room_marks.gd).
	var kept := RetiredRoomMarks.marks(str(host.api.player_id))
	chapters.append_array(kept.chapters)
	finished.append_array(kept.finished)
	return {"chapters": chapters, "finished": finished}

## Chapter picker entries for Play with a friend. The hub lists offered chapters
## and hosts them; once the server's chapters are known, a chapter it cannot
## create is tagged unavailable online.
## Locks follow hosting access, which the GitHub APK never gives (it sells nothing).
## A build that sells nothing lists only the free chapters to host; joining a
## friend's room by code is unchanged. A chapter the chain has not reached
## (services/chapter_unlocks.gd) is locked with its reason ("unlock_reason"),
## ahead of any hosting lock: it cannot be chosen until it opens.
func together_chapters() -> Array[Dictionary]:
	var reason: String = host._hosting_lock_reason()
	var free_only: bool = host._paid_content_hidden()
	var known: bool = host.relay_session != null and not host.relay_session.capabilities.is_empty()
	var unlocks: Dictionary = host._chapter_unlocks()
	var news: Array = host.journey_flow.unseen_chapters() if host.get("journey_flow") != null else []
	var result: Array[Dictionary] = []
	for offered: String in ChapterRegistry.shared_keys():
		var item := ChapterArt.entry(offered)
		if free_only and item.premium: continue
		# A chapter the chain reached that the player has not seen: its picker line shows an unread dot.
		item.news = ChapterUnlocks.chain_key(offered) in news
		var tag := ""
		if known and not host.relay_session.supports_creation(offered): tag = " · unavailable online"
		item.locked = item.premium and not reason.is_empty()
		item.tag = tag
		if not ChapterUnlocks.lock_entry(item, unlocks) and item.locked:
			item.lock_reason = reason
		result.append(item)
	return result

func _local_history() -> Array:
	# Hosted and joined rooms the player already reached this session, mapped
	# into the inbox room shape so the hub lists them even while the inbox
	# endpoint is unavailable. Turn state is unknown without the inbox, so a
	# live room is shown as openable without claiming it is the player's turn.
	var rooms: Array = []
	if host.relay_session == null or not host._relay_identity().ready: return rooms
	var me := str(host.api.player_id)
	for summary: Dictionary in host.relay_session.room_summaries():
		var role := str(summary.get("active_role",""))
		rooms.append({
			"api_version": 2,
			"room_id": str(summary.get("room_id","")),
			"chapter_key": _history_chapter(summary),
			"chapter_title": str(summary.get("title","Saved chapter")),
			"member_ids": [me],
			"status": "completed" if role == "complete" else "waiting_for_their_turn",
			"revision": 0,
			"remote_activity_sequence": 0,
			"activity_at": 0,
			"family": "relay",
		})
	return rooms

## Rooms whose replay this phone saved, in the inbox room shape. Once both
## players save a finished room's replay the server keeps only a compact record,
## so this names such a room when the inbox cannot. `make` makes the saved
## replays' collection when Main has none yet.
func _saved_replay_rooms(make: bool = true) -> Array:
	var rooms: Array = []
	if not host._relay_identity().ready: return rooms
	if host.shared_replays == null and not make: return rooms
	if host.shared_replays == null: host.shared_replays = SharedReplays.new(host.api,host._relay_identity)
	for room: Dictionary in host.shared_replays.rooms():
		if room.get("family") != "chapter": continue
		var members: Array[String] = []
		for member: Variant in [room.get("host_id"),room.get("guest_id")]:
			if member is String: members.append(member)
		rooms.append({
			"api_version": 2,
			"room_id": str(room.get("room_id","")),
			"chapter_key": str(room.get("chapter_key","")),
			"chapter_title": str(room.get("title","")),
			"member_ids": members,
			"status": "completed",
			"revision": 0,
			"remote_activity_sequence": 0,
			"activity_at": 0,
			"family": "relay",
		})
	return rooms

func _history_chapter(summary: Dictionary) -> String:
	# Two versions of a chapter share a title, so match the room's own key.
	var key: String = host.relay_session.room_chapter(str(summary.get("room_id","")))
	return key if not key.is_empty() else "unknown"

## A Your rooms card's member line: the friend's name opens the line, and the
## player is left out.
## Whether a room row's other member has an overview (`open` false), and opens it over the hub (`open` true): the shared
## path of friends_flow.gd show_room_partner. A room of one member has none.
func _partner_profile(room: Dictionary, open: bool) -> bool:
	var friends: Variant = host.get("friends_flow")
	if friends == null: return false
	if not open: return friends.room_has_overview(room)
	return friends.show_room_of(screen, room) != null

## Whether a finished room's menu offers to add its partner as a friend
## (services/partner_friends.gd, Main's partner_friends): {"state", "partner"}.
func _partner_friend(room: Dictionary) -> Dictionary:
	var partner := ""
	for member: Variant in room.get("member_ids", []):
		if str(member) != str(host.api.player_id): partner = str(member)
	var family := str(room.get("family", ""))
	return {"state": host.partner_friends.state(partner, family if family == "relay" else "", str(room.get("room_id", ""))), "partner": partner}

## Add friend from a finished room's menu: the ordinary friend request.
func _add_partner_friend(room: Dictionary, partner: String) -> void:
	if _partner_friend(room).get("state") != PartnerFriends.ADDABLE: return
	var line := PlayerCopy.add_friend_sent(host._friend_display_name(partner))
	var sent: bool = await host.partner_friends.send(partner)
	var full := PlayerCopy.friend_full_line(host.partner_friends.last_code)
	host._toast(line if sent else full if not full.is_empty() else PlayerCopy.ROOM_ADD_FRIEND_FAILED)

## Whether a queue match made this room: its partner is a stranger, so its menu offers Report (friend rooms never do).
func _stranger_room(room: Dictionary) -> bool:
	return queue_on() and queue().stranger_room("friend", str(room.get("room_id", "")))

## Report from a stranger-matched room's menu: the shared report pop-up, with the room named.
func _report_partner(room: Dictionary) -> void:
	var hub := screen
	if not is_open() or is_instance_valid(_safety_page) or not _stranger_room(room): return
	var partner: String = _partner_friend(room).partner
	if partner.is_empty(): return
	var context := {"room_family": "relay", "room_id": str(room.get("room_id", "")), "peer_id": partner, "photos": []}
	var done := func() -> void:
		_safety_page = null
		if is_instance_valid(hub): hub.refresh()
	var target := {"name": _member_name(partner, room), "client": Safety.new(host.api, host._relay_identity, null, Callable(), host._room_context_factory()), "room": context}
	_safety_page = ReportPopup.open(hub, target, host._toast, done)

## A member's name on a room's card ("" for this player). In a public duel's room the partner
## is who the duel says (services/room_partner_names.gd), never "a friend" for a stand-in id.
func _member_name(member: String, room: Dictionary = {}) -> String:
	if member == str(host.api.player_id): return ""
	var public := RoomPartnerNames.public_partner(str(room.get("room_id", "")), func(friend: String) -> String: return str(host._friend_display_name(friend)))
	if not public.is_empty(): return public
	return FriendNicknames.sentence_start(host._friend_display_name(member))

func close() -> void:
	_leave()
	home_requested.emit()

func _open_friends(source: Control = null) -> void:
	if host.mode != MODE_ROOMS: return
	# The hub stays up until Friends opens (_show_friends drops it then), so
	# a refused open reports its reason on the hub.
	await _tap(source, PlayerCopy.HUB_OPENING, Callable(), PlayerCopy.HUB_FRIENDS_WAIT_EXPIRED, host._show_friends.bind(message))

func _tap(source: Control, label: String, ready: Callable, expired: String, run: Callable, room_id: String = "") -> void:
	_tap_room = room_id
	var hub := screen
	if not is_instance_valid(hub):
		await run.call() # No hub: nothing on screen to label or wait for.
		return
	# A new tap clears the last one's reason.
	hub.show_notice("")
	if _gate == null or _gate.area() != hub: _gate = BusyTapGate.new(hub)
	await _gate.tap(source, label, ready, run,
		func() -> bool: return host.mode == MODE_ROOMS and is_instance_valid(hub) and hub == screen,
		func() -> void: message(expired))

## A refresh that rebuilt the room cards while a room's tap waits: the new card's button carries its label.
func _follow_tap() -> void:
	if _gate != null and _gate.waiting() and not _tap_room.is_empty() and is_instance_valid(screen):
		_gate.follow(screen.room_action(_tap_room))

## A reason the hub tap stopped, on the hub when it is up, or on Home's toast
## after the room flow settles back to the hub.
func message(text: String) -> void:
	if host.mode == MODE_ROOMS and is_instance_valid(screen):
		screen.show_notice(text)
		return
	if not text.is_empty(): host._toast(text)
	host._settle_room_flow()

func _open_room(room: Dictionary, source: Control = null) -> void:
	if host.mode != MODE_ROOMS: return
	if not host._relay_identity().ready:
		message(PlayerCopy.REFUSED_ACCOUNT_OPENING)
		return
	var version := int(room.get("api_version",0))
	var room_id := str(room.get("room_id",""))
	if room_id.is_empty(): return
	# Watch replay on a finished room opens the Together page at once; it handles
	# a save still in progress itself. A room in play waits for its flow.
	var waits_for: Callable = Callable() if _opens_replay(room) else host._room_session_idle.bind(room_id)
	await _tap(source, PlayerCopy.HUB_OPENING_ROOM, waits_for, PlayerCopy.MAIN_8184DEB41266, _open_room_now.bind(room), room_id)

## The rooms that still have a turn of this phone's to send (services/unsent_turns.gd).
func _turns_to_send() -> Array:
	var session: RefCounted = host.relay_session
	return session.unsent().rooms_to_send() if session != null and session.has_method("unsent") else []

## A turn of a room that is not open was sent, or found waiting: the list says it.
func unsent_changed(sent: bool) -> void:
	var hub := screen
	if not is_open(): return
	hub.redraw_rooms()
	if not sent: return
	# The list read already out may be from before the turn.
	while is_instance_valid(hub) and hub.refreshing(): await host.get_tree().process_frame
	if is_instance_valid(hub) and hub == screen: hub.refresh()

## A finished room opens its replay, unless this phone's turn there was never
## confirmed or its finale is still owed here: only the room itself can do either.
func _opens_replay(room: Dictionary) -> bool:
	if room.get("status") != "completed": return false
	if EndingFlow.finale_owed(str(room.get("chapter_key", "")), str(room.get("room_id", ""))): return false
	var session: RefCounted = host.relay_session
	return session == null or not session.has_method("holds_unsent_turn") or not session.holds_unsent_turn(str(room.get("room_id", "")))

func _open_room_now(room: Dictionary) -> void:
	var version := int(room.get("api_version",0))
	var room_id := str(room.get("room_id",""))
	var client: RefCounted = inbox
	var replay := _opens_replay(room)
	_leave(true)
	if replay:
		# Completed rooms open their exact shared replay, which also counts as
		# seeing the room's latest activity.
		if client != null: client.confirm_room_rendered(version,room_id)
		shared_replay_requested.emit(room_id)
		return
	if version == 2:
		await host.relay_lobby_flow.lobby_action("open",room_id)
		if host.mode == "relay_online" and host.relay_session != null and host.relay_session.coordinator != null and host.relay_session.coordinator.snapshot().get("room_id") == room_id:
			if client != null: client.confirm_room_rendered(2,room_id)
	else:
		host._return_to_room_hub("This room can't be opened on this version of After You.")

# --- The match queue for public Play with a friend (services/queue_client.gd, capability queue_friends) ---

## Whether the server has this queue open: without it the hub looks exactly as it always did.
func queue_on() -> bool:
	return host.relay_session != null and host.relay_session.has_method("queue_supported") and host.relay_session.queue_supported("friend")

func queue() -> RefCounted:
	return QueueClient.shared(host.api, str(host.api.player_id))

## Hands the hub the queue's waiting entries, tells a refund, and shows Match found.
func _show_queue(hub: CanvasLayer) -> void:
	if not is_instance_valid(hub) or hub != screen: return
	var on := queue_on()
	var kept := queue()
	var energy: bool = on and DuelEnergy.shared().enabled(str(host.api.base_url), str(host.api.player_id))
	hub.set_queue(on, kept.queued("friend") if on else [], kept.limit("friend"), energy)
	# The same Energy meter the Duels header shows (energy_meter.gd pill), made whenever the queue is on: it hides
	# itself until the one kept meter has a value and shows the moment one arrives.
	var store := DuelEnergy.shared()
	if not store.changed.is_connected(_energy_changed): store.changed.connect(_energy_changed)
	if not on: hub.set_energy_meter(null)
	elif not hub.has_energy_meter():
		var base := str(host.api.base_url)
		# A meter missing or older than its fresh time is read once, with the wallet, as Duels does when it opens.
		if store.ask_fresh(base, str(host.api.player_id)): EnergyFlow.read_wallet(host)
		hub.set_energy_meter(EnergyMeter.pill(store, {"server": base, "owner": str(host.api.player_id)}))
	if on: _announce(hub)

## Energy switched on or a value kept: the Queue cost chip follows (the meter draws itself).
func _energy_changed(_server: String, _owner: String) -> void:
	if is_open() and queue_on(): _show_queue(screen)

func _read_queue(hub: CanvasLayer) -> void:
	var answer: Dictionary = await queue().read("friend")
	if answer.get("ok", false): _show_queue(hub)

## The Match found card, once per match.
func _announce(hub: CanvasLayer) -> void:
	if DuelKit.showing(_match_card) or hub.room_menu() != null: return
	var found: Dictionary = queue().announce("friend")
	if found.is_empty(): return
	queue().mark_shown(found)
	var me := str(host.api.player_id)
	var others: Array = found.match.members.filter(func(id: Variant) -> bool: return str(id) != me)
	var other: Variant = others[0] if not others.is_empty() else null
	# A stranger who shows their name is named by the match (no room read has noted it yet); a friend by the friends list.
	var shown := str(found.match.get("partner_name", ""))
	var who := PlayerCopy.QUEUE_MATCH_WITH % (shown if not shown.is_empty() else _member_name(str(other)) if other != null else PlayerCopy.DUEL_PARTNER)
	var pips: Control = DuelKit.pips(Vector2(30, 40), [me, other], me, [{}, {}])
	# The room the match made, once the hub holds it: the partner's overview opens from the pips (a stranger by their role in it).
	var made := _room_named(str(found.match.get("room_id", "")))
	if not made.is_empty() and _partner_profile(made, false): pips = ProfileTap.over(pips, "MatchPlayer", func() -> void: _partner_profile(made, true))
	_match_card = QueueKit.match_card(hub.page_root(), found, who, pips, func() -> void: _play_match(hub, found), func() -> void: _refresh_after_later(hub))

## Later: the list read ran before the queue announced this match, so it may lack the new room; read it again.
func _refresh_after_later(hub: CanvasLayer) -> void:
	if is_instance_valid(hub) and hub == screen: hub.refresh()

## Play: the room the match made, from a fresh list when the kept one lacks it.
func _play_match(hub: CanvasLayer, found: Dictionary) -> void:
	var room_id := str(found.match.room_id)
	queue().accept(room_id)
	var room := _room_named(room_id)
	var read_ok := false
	if room.is_empty() and is_instance_valid(hub) and hub == screen:
		read_ok = await hub.refresh()
		room = _room_named(room_id)
	if room.is_empty():
		message(PlayerCopy.QUEUE_MATCH_GONE if read_ok else PlayerCopy.QUEUE_FAILED)
		return
	_open_room(room)

## A tapped Match found alert: the same Play as the card's, for the room the push named.
func play_match(room_id: String) -> void:
	if is_open(): await _play_match(screen, {"match": {"room_id": room_id}})

func _room_named(room_id: String) -> Dictionary:
	if inbox == null or room_id.is_empty(): return {}
	for room: Variant in inbox.view().get("rooms", []):
		if room is Dictionary and str(room.get("room_id", "")) == room_id: return room
	return {}

## Queue (or Save levels). The sprout is spent when the queue is joined: with none left nothing is sent
## and the existing out-of-energy words show.
func _queue_join(keys: Array, control: Control) -> void:
	if not is_open() or host.mode != MODE_ROOMS or OfflineHold.refuse(Callable(self, "message")): return
	var changing: Dictionary = screen._queue_changing
	var server := str(host.api.base_url)
	var me := str(host.api.player_id)
	if changing.is_empty() and DuelEnergy.shared().empty_now(server, me):
		message(PlayerCopy.QUEUE_ENERGY_OUT)
		return
	if changing.is_empty() and not await host.display_name_flow.require_username(screen.page_root()): return
	if not is_open() or host.mode != MODE_ROOMS: return
	var hub := screen
	await _tap(control, "...", Callable(), "", func() -> void:
		var answer: Dictionary
		if changing.is_empty(): answer = await queue().join("friend", keys)
		else: answer = await queue().replace("friend", str(changing.entry_id), keys)
		if not is_instance_valid(hub) or hub != screen: return
		if answer.get("ok", false):
			hub.finish_queue_change()
			_show_queue(hub)
		elif str(answer.get("code", "")) == "energy_empty": message(PlayerCopy.QUEUE_ENERGY_OUT)
		elif "duels_flow" in host and host.duels_flow != null and host.duels_flow.public().rules_stopped(answer, func() -> void: if is_instance_valid(control): _queue_join(keys, control)): pass
		else: message(QueueKit.join_refusal(str(answer.get("code", "")), queue().limit("friend"), str(answer.get("error", "")))))

## The trash on a queue row, after its confirm: leave, and say the sprout is back.
func _queue_leave(entry: Dictionary) -> void:
	if not is_open() or host.mode != MODE_ROOMS or OfflineHold.refuse(Callable(self, "message")): return
	var hub := screen
	var answer: Dictionary = await queue().leave("friend", str(entry.entry_id))
	if not is_instance_valid(hub) or hub != screen: return
	_show_queue(hub)
	if not answer.get("ok", false):
		message(QueueKit.leave_refusal(str(answer.get("code", ""))))
		if str(answer.get("code", "")) == "queue_matching": _read_queue(hub)
	elif answer.get("refunded", false): message(PlayerCopy.QUEUE_REFUND)

func _host_room(chapter_key: String, visibility: String, source: Control = null) -> void:
	if host.mode != MODE_ROOMS: return
	if not host._relay_identity().ready:
		message(PlayerCopy.REFUSED_ACCOUNT_OPENING)
		return
	if _refused(chapter_key, source): return
	selected_chapter = chapter_key
	host_visibility = visibility
	var hard: bool = is_instance_valid(screen) and screen.hard_selected()
	await _tap(source, PlayerCopy.HUB_OPENING_ROOM, host._room_session_idle, PlayerCopy.MAIN_8184DEB41266, _host_room_now.bind(chapter_key, hard))

## Whether the chapter cannot be hosted yet, the tap then answered as Play Solo answers it
## (ChapterUnlocks.tap): the host picker's locked tiles and Host a room both ask.
func _refused(chapter_key: String, source: Control) -> bool:
	var unlocks: Dictionary = host._chapter_unlocks()
	match ChapterUnlocks.tap(chapter_key, unlocks):
		ChapterUnlocks.Tap.SAY:
			screen.close_chapter_picker()
			message(ChapterUnlocks.reason(chapter_key, unlocks))
			return true
		ChapterUnlocks.Tap.FRUITS:
			host.fruit_spend_flow.unlock_level(chapter_key, screen.card_parent(host.ui.theme), source)
			return true
		ChapterUnlocks.Tap.GO:
			# Hosting a paid island needs the Full Journey; show how to unlock it
			# before entering the lobby. Never auto-create a room afterwards.
			if not ChapterRegistry.descriptor(chapter_key).get("premium", false) or host._hosting_lock_reason().is_empty(): return false
	_leave()
	hosting_locked_requested.emit(chapter_key)
	return true

## Start over on a room this phone could not verify (main.gd): a new room of
## its chapter, through the same checks and wait as Host. The old room stays
## in the list, where Leave room still works.
func host_again(chapter_key: String) -> void:
	if not is_instance_valid(screen): return
	await _host_room(chapter_key, host_visibility)

func _host_room_now(chapter_key: String, hard: bool = false) -> void:
	_leave()
	await host.relay_lobby_flow.open_lobby(chapter_key)
	if host.mode != RelayLobbyFlow.MODE_LOBBY or host.relay_session == null: return
	if host.relay_session.supports_creation(chapter_key):
		await host.relay_lobby_flow.lobby_action("create",chapter_key,hard)
	else:
		host._return_to_room_hub(host.relay_session.last_error if not host.relay_session.last_error.is_empty() else PlayerCopy.MAIN_73FEF220EAF1)

func _join(code: String, source: Control = null) -> void:
	if host.mode != MODE_ROOMS: return
	if not host._relay_identity().ready:
		message(PlayerCopy.REFUSED_ACCOUNT_OPENING)
		return
	# Accept room-<code> and unprefixed input; a friend code gets a clear local error.
	var parsed := ShareCodes.parse(code,ShareCodes.ROOM)
	if not parsed.ok:
		message(ShareCodes.error_message(parsed,PlayerCopy.ROOMS_API_57B8AA801916))
		return
	await _tap(source, PlayerCopy.HUB_JOINING, host._room_session_idle, PlayerCopy.HUB_JOIN_WAIT_EXPIRED, _join_code.bind(str(parsed.id)))

func _join_code(code: String) -> void:
	# A refusal reports its reason on the hub.
	if not await host._prepare_ordinary_navigation(message) or host.mode != MODE_ROOMS: return
	var context: Dictionary = host._friends_route_context()
	var response: Dictionary = await host.api.request_json(HTTPClient.METHOD_POST,"/v1/invitations/resolve",{"invite_code":code},host._friends_route_current.bind(context))
	if not host._friends_route_current(context): return
	if not response.get("ok",false):
		if int(response.get("status",0)) in [0,404,405,501]:
			# The resolver is not deployed yet. Fall back to the existing modern
			# join; the visible invitation field remains a single mutating call.
			_leave()
			await host.relay_lobby_flow.join_room(code)
			host._settle_room_flow()
			return
		message(str(response.get("error","Invitation unavailable")))
		return
	var data: Variant = response.get("data")
	if not data is Dictionary or data.size() != 3 or not Typed.equal(data.get("schema_version"), 1) or data.get("family") != "relay" or RoomsApi.json_int(data.get("api_version")) != 2:
		message("Invitation unavailable")
		return
	_leave()
	await host.relay_lobby_flow.join_room(code)
	# A join that stopped short (refused, or not allowed now) brings the hub
	# back with its reason; one that opened a room leaves it be.
	host._settle_room_flow()
