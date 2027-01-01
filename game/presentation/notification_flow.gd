extends Node
## Turn and hosting notifications inside the app: the notification service's
## save, secret and identity callbacks, the notification rows of Settings >
## Friends & notifications (their values; presentation/settings_rows.gd draws
## them) and the Enable offer on room cards, alerts that arrive while the app is open, and
## opening the room or Friends that a tapped alert names, or Home for a tapped
## monthly Pollen alert. A tap from a cold start or a resume stays in the
## service's pending route until opening it is safe.
## Friends news goes to the pop-up (Main.toast): the Friends screen's own lines,
## and on any other screen a hosting alert or a live friends hint's news, with
## View to open Friends once leaving the screen is safe.
##
## Main hosts it as a child. Main creates the notification service and its native
## bridge and keeps the service (turn_notifications); this flow configures it.
## The flow reads Main through this host contract (read at call time, so Main or
## a test can swap a service):
## - services: api, saves, secrets, turn_notifications,
##   hosting_notification_preferences, relay_session
## - screens: mode, relay_child, toast, ui
## - state: application_backgrounded, identity_loading, identity_busy,
##   identity_read_state, IdentityReadState, relay_identity_epoch,
##   lifecycle_generation
## - rules: _relay_identity, _token_digest, _await_secret,
##   _update_gate_active, _friend_display_name
## - entry points: ensure_relay_session, _show_friends, _show_home, friends_flow (is_open, hosting_hint, refresh),
##   _enter_online_relay, _request_update_gate, settings_flow (is_open,
##   refresh: Settings redraws its notification rows when the service changes),
##   _friends_client, INVITE_LINK_TTL_MS, in_play
## - modes: NOTIFICATION_ROUTE_MODES (the screens a tap may leave)
## - card kit: _paragraph, _button, _toast
## It also calls two private members, as Main did: the online session's
## _room_gone (RELAY_ONLINE) and TurnNotifications._integer.
## Main calls service_route() every frame while the service exists, and
## service_friends() every frame.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const TurnNotifications = preload("res://services/turn_notifications.gd")
## Loaded with the session Main makes before any route opens (main.gd RELAY_ONLINE).
const RELAY_ONLINE := "res://services/relay_online_session.gd"
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const Toast = preload("res://presentation/toast.gd")
const Typed = preload("res://services/typed_values.gd")
const LocalSave = preload("res://services/local_save.gd")
const RelayLobbyFlow = preload("res://presentation/relay_lobby_flow.gd")
const RedoPrompts = preload("res://services/redo_prompts.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const QueueClient = preload("res://services/queue_client.gd")
const RefreshClock = preload("res://services/refresh_schedule.gd")
const ExpiredGames = preload("res://services/expired_games.gd")
const InGameNotices = preload("res://services/in_game_notices.gd")
var host: Node
## A tapped alert that could not open waits until this time before another try.
var route_retry_ms := 0
## The tapped monthly Pollen alert seen last, and until when it may still open Home.
var _pollen_event := ""
var _pollen_until_ms := 0
var _route_busy := false
var _deferred_event := ""
## The tapped alert whose failure was already told, so a retry every few seconds stays quiet.
var _failed_event := ""
var _failed_line := ""
var _hint: Label
var _offer: Button
## A live friends hint came while Friends was closed; one list read is owed.
var _friends_hint := false
## Match found anywhere in the menus: the queue's own read while a queue waits, and the check for a new match.
var _match_reads := RefreshClock.new()
var _match_check_ms := 0
var _match_playing := false
var _friends_reading := false
var _view_opening := false
## The in-game notices waiting to show (services/in_game_notices.gd) and the room list read they last took news from.
var notices := InGameNotices.new()
var _reads_seen := 0

func _init(main: Node = null) -> void:
	host = main

## Wires the service Main created to the saves, secrets and identity it reads.
func configure_service(service: Node, native: Node) -> void:
	service.configure(host.api, native, _identity, _read_binding, _write_binding, _preference, _save_preference)
	service.configure_hosting(host.hosting_notification_preferences.read,host.hosting_notification_preferences.save)
	service.configure_requests(_request_preference, _save_request_preference)
	service.changed.connect(update_offer)
	service.foreground_hint.connect(foreground_hint)
	service.route_available.connect(func():
		# A monthly Pollen tap only opens Home, so it has no room to announce.
		if service.pending_route().get("kind") in [TurnNotifications.POLLEN_KIND, TurnNotifications.MATCH_KIND, TurnNotifications.GAVE_UP_KIND, TurnNotifications.LEFT_KIND] or is_social(service.pending_route()): return
		# Only where Main's own screens show; a room or Friends says why on its own.
		if is_instance_valid(host.toast) and is_instance_valid(host.ui) and host.ui.visible: host._toast(PlayerCopy.MAIN_6FE6B224FD24))

func _identity() -> Dictionary:
	return {"ready": host._relay_identity().ready, "settled": not host.identity_loading and host.identity_read_state not in [host.IdentityReadState.UNCHECKED, host.IdentityReadState.LOADING], "owner": host.api.player_id if host.api != null else "", "credential_hash": host._token_digest() if host.api != null and not host.api.device_token.is_empty() else ""}

func _preference() -> bool:
	return Typed.equal(host.saves.data.settings.get("turn_notifications", false), true)

func _save_preference(value: bool) -> bool:
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	next.turn_notifications = value
	return host.saves.update_values({"settings": next})

func _request_preference() -> bool:
	return Typed.equal(host.saves.data.settings.get("turn_request_notifications", false), true)

func _save_request_preference(value: bool) -> bool:
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	next.turn_request_notifications = value
	return host.saves.update_values({"settings": next})

func _read_binding() -> Dictionary:
	var result: Dictionary = await host._await_secret(host.secrets.get_secret("notification_binding"))
	var payload: Variant = result.get("payload")
	if not result.get("ok", false) or not payload is Dictionary: return {"ok": false}
	if Typed.equal(payload.get("found"), false) and payload.get("value") == null: return {"ok": true, "value": {}}
	if not Typed.equal(payload.get("found"), true) or not payload.get("value") is String: return {"ok": false}
	var value: Variant = LocalSave.parse_json(payload.value)
	return {"ok": value is Dictionary, "value": value}

func _write_binding(value: Dictionary) -> Dictionary:
	var result: Dictionary = await host._await_secret(host.secrets.put_secret("notification_binding", JSON.stringify(value)))
	return {"ok": result.get("ok", false) and Typed.equal(result.get("payload", {}).get("stored"), true)}

## What a room's own Enable offer shows.
func status() -> Dictionary:
	return {"enabled": host.turn_notifications.enabled(), "registered": host.turn_notifications.registered(), "busy": host.turn_notifications.busy(), "message": host.turn_notifications.status_text}

func enable() -> void:
	host.turn_notifications.set_enabled(true)
	update_offer()

## Settings > Friends & notifications reads and changes these (settings_rows.gd).
func reconcile() -> void:
	if is_instance_valid(host.turn_notifications): host.turn_notifications.queue_reconcile()

func turn_notifications_on() -> bool:
	return is_instance_valid(host.turn_notifications) and host.turn_notifications.enabled()

func set_turn_notifications(value: bool) -> bool:
	if not is_instance_valid(host.turn_notifications) or not host.turn_notifications.set_enabled(value): return false
	update_offer()
	return true

func turn_requests_on() -> bool:
	return _request_preference()

## A sub-option of turn notifications: off pauses it and keeps the choice.
func set_turn_requests(value: bool) -> bool:
	return is_instance_valid(host.turn_notifications) and host.turn_notifications.set_requests_enabled(value)

func turn_off() -> void:
	set_turn_notifications(false)

## Asked once, when a redo request first matters to this player (asking for
## one, or seeing a friend's in the app): whether to hear about redo requests.
## Skipped while they are already on, or once the question was answered (any
## close counts as Not now). Yes turns them on through the usual permission
## flow (turn notifications first when they are off).
func offer_redo_alerts(parent: Control) -> void:
	var prompts: RefCounted = RedoPrompts.shared()
	if not is_instance_valid(parent) or not is_instance_valid(host.turn_notifications) or prompts.alerts_asked() or turn_requests_on() and turn_notifications_on(): return
	prompts.note_alerts_asked()
	var modal: Control = InGameModal.open(parent, "RedoAlertsPrompt", PlayerCopy.REDO_ALERTS_TITLE)
	modal.add_actions(PlayerCopy.REDO_ALERTS_YES, func() -> void:
		if is_instance_valid(modal): modal.close(false)
		if not turn_notifications_on(): set_turn_notifications(true)
		set_turn_requests(true), PlayerCopy.REDO_NOT_NOW, false, true)

func friend_alerts_on() -> bool:
	return is_instance_valid(host.turn_notifications) and host.turn_notifications.friends_wanted()

## A sub-option of turn notifications: friend requests, team invites and duel results.
func set_friend_alerts(value: bool) -> bool:
	return is_instance_valid(host.turn_notifications) and host.turn_notifications.set_friends_enabled(value)

## Asked once, at a natural moment (after the first friend room turn, or the first friend added), never at launch:
## whether to hear about friends. The card comes first and the phone's own permission question only after Yes
## (set_turn_notifications asks it). Skipped while friend alerts are already on, or once answered (any close counts
## as Not now). A player who already gets turn alerts is asked too: friend alerts start off. Settings keeps the switch.
func offer_push(parent: Control) -> void:
	var prompts: RefCounted = RedoPrompts.shared()
	if not is_instance_valid(parent) or not is_instance_valid(host.turn_notifications) or prompts.push_asked() or host.turn_notifications.friends_enabled(): return
	prompts.note_push_asked()
	var modal: Control = InGameModal.open(parent, "PushPrompt", PlayerCopy.PUSH_ASK_TITLE)
	modal.add_actions(PlayerCopy.PUSH_ASK_YES, func() -> void:
		if is_instance_valid(modal): modal.close(false)
		set_friend_alerts(true)
		set_turn_notifications(true), PlayerCopy.REDO_NOT_NOW, false, true)

## The service's own line about where notifications stand.
func status_line() -> String:
	return str(host.turn_notifications.status_text) if is_instance_valid(host.turn_notifications) else ""

func update_offer() -> void:
	if not is_instance_valid(host.turn_notifications): return
	if is_instance_valid(host.relay_child): host.relay_child.update_notification_offer()
	if host.settings_flow != null and host.settings_flow.is_open(): host.settings_flow.refresh()

## An alert that arrived while the app is open.
func foreground_hint(route: Dictionary) -> void:
	if not host.turn_notifications.accepts(route): return
	# Monthly Pollen with the app open: the phone shows no banner and there is
	# nothing to open. Home's own wallet reads bring the Pollen in
	# (services/pollen_client.gd); a read just for this alert is not made.
	if route.get("kind") == TurnNotifications.POLLEN_KIND: return
	# A found match with the app open: the queue screens read their own entries and
	# show the Match found card (queue_client.gd announce). In a room the card would
	# block play, so it is the shared toast with Play instead (_match_toast).
	if route.get("kind") == TurnNotifications.MATCH_KIND:
		if is_instance_valid(host.relay_child): _match_toast(route)
		elif route.get("mode") == "friend": _read_match()
		return
	# A teammate's give-up with the app open: the shared toast at once, wherever the player is. The Duels lobby read tells the
	# same give-up too (expired_games.gd) and finds it seen.
	if route.get("kind") == TurnNotifications.GAVE_UP_KIND:
		ExpiredGames.note(str(host.api.player_id), ExpiredGames.PARTNER_GAVE_UP, str(route.duel_id), {"line": host.duels_flow.partner_gave_up_line(str(route.duel_id))})
		# The duel's room, if it is open, stops waiting (duels_flow.gd hear_over).
		host.duels_flow.hear_over(str(route.duel_id))
		return
	# A queue room's other player left it, with the app open: the shared toast at once, wherever the player is. The room
	# list read tells the same leave too (room_inbox_client.gd match_left) and finds it seen.
	if route.get("kind") == TurnNotifications.LEFT_KIND:
		_match_left(route)
		return
	if is_social(route):
		_social_toast(route)
		return
	if route.get("kind") == "friend_room_available":
		# Android shows no banner while the app is open, so say it here: the pop-up
		# offers View, in a room too.
		var message: String = FriendNicknames.sentence_start(host._friend_display_name(str(route.host_id))) + " has a room ready"
		if host.friends_flow.is_open(): host.friends_flow.hosting_hint()
		else: _friends_news(message)
		return
	# The friend answered this player's redo request: that room's own read shows its pop-up
	# (redo_flow.gd answered); anywhere else the shared toast says it, with Open.
	if route.get("kind") in TurnNotifications.REDO_ANSWERS and not _in_room(str(route.room_id)):
		_redo_answer_toast(route)
		return
	if is_instance_valid(host.relay_child):
		host.relay_child.notification_room_hint(route.room_id)
	# The ordinary refresh schedulers enforce mode, identity, busy and cooldown
	# guards. Receiving a hint never reconciles a POST or changes the open room.

## Friends drew its hosting list.
func hosting_view_ready(_events: Array) -> void:
	var route: Dictionary = host.turn_notifications.pending_route()
	# A rendered authenticated inbox also resolves revoked or expired publications.
	if route.get("kind") == "friend_room_available" and host.turn_notifications.accepts(route):
		host.turn_notifications.acknowledge_route(str(route.event_id))

## True when a tapped alert may change the screen now.
func route_safe(route: Dictionary) -> bool:
	host.let_turn_go(str(route.get("room_id", "")))
	# Home for monthly Pollen; never from the lobby, whose own Back closes it.
	if route.get("kind") == TurnNotifications.POLLEN_KIND: return host.mode != RelayLobbyFlow.MODE_LOBBY and _can_leave(false) and host.turn_notifications.accepts(route)
	if route.get("kind") in [TurnNotifications.MATCH_KIND, TurnNotifications.GAVE_UP_KIND, TurnNotifications.LEFT_KIND]: return _can_leave(false) and host.turn_notifications.accepts(route)
	if is_social(route): return _can_leave(_to_friends(route)) and host.turn_notifications.accepts(route)
	if not _can_leave(route.get("kind") == "friend_room_available"): return false
	return host.turn_notifications.accepts(route)

## True when nothing in progress stops leaving this screen: no request,
## identity work, open room or draft. Friends may stay up only when `friends_ok`.
func _can_leave(friends_ok: bool) -> bool:
	if host.application_backgrounded or host.identity_loading or host.identity_busy or host.in_play() or host.saves.read_only: return false
	if host.mode not in host.NOTIFICATION_ROUTE_MODES and not (host.mode == "friends" and friends_ok): return false
	if not host._relay_identity().ready: return false
	if host.relay_session != null:
		if host.relay_session.busy() or not host.relay_session.can_leave(): return false
		if host.relay_session.turn_in_play(): return false
	return true

## A line from the open Friends screen. Its news needs no View: the row it
## names is on the page.
func friends_notice(text: String, news: bool) -> void:
	if not is_instance_valid(host.toast): return
	# A line that is no news answers a tap on Friends, so it shows at once.
	if news: host.toast.post(text, Toast.FRIENDS_ICON)
	else: host.toast.say(text)

## A friends read nobody asked for failed: it waits its turn.
func friends_poll_failed(text: String) -> void:
	host.toast.post(text)

## Friends news that arrived on another screen, a room included: the pop-up
## offers View (it waits its turn behind any line showing, presentation/toast.gd).
func _friends_news(text: String) -> void:
	if text.is_empty(): return
	if is_instance_valid(host.toast): host.toast.post(text, Toast.FRIENDS_ICON, PlayerCopy.FRIENDS_VIEW, view_friends.bind(_identity_key()), friends_ready)

## The signed-in player changed: their friends news and a waiting View go
## (every pop-up's kept View with them, presentation/toast.gd drop_actions).
func forget_friends_news() -> void:
	_friends_hint = false
	if is_instance_valid(host.toast): host.toast.drop_actions()

## The live socket says the friends list changed. Friends reads its own hints.
## On any other screen only a request hint (not `early`) is read: a friend
## request has no phone alert, while a shared room has the hosting alert. One
## list read, once the shared client allows it, finds what is new. The socket
## is only open on the online screens.
func friends_hint(early: bool) -> void:
	if early or host.friends_flow.is_open(): return
	var client: RefCounted = host._friends_client(false)
	if client != null: client.hint(false)
	_friends_hint = true

## Main calls this every frame: an owed friends read.
func service_friends() -> void:
	if not _friends_hint or _friends_reading: return
	if host.friends_flow.is_open():
		_friends_hint = false
		return
	if host.application_backgrounded or not host._relay_identity().ready: return
	var client: RefCounted = host._friends_client(true)
	if client.busy or not client.refresh_due(): return
	_friends_hint = false
	_friends_reading = true
	var before: Dictionary = client.view()
	var identity := _identity_key()
	var read: bool = await client.refresh()
	_friends_reading = false
	# A read the server held back for its own floor is owed again; the client
	# already waits that floor, so this is not a poll.
	if not read and client.last_code == "friends_refresh_limited": _friends_hint = true
	if not read or identity != _identity_key() or host.friends_flow.is_open() or host.application_backgrounded: return
	# With no earlier page, a waiting request or room is the news the hint is about.
	var after: Dictionary = client.view()
	var notice := FriendsClient.change_notice(before if not before.is_empty() else {"friends": []}, after)
	if notice.begins_with("New friend request"):
		# The request is named, and told with the other notices (never over a level that is not a room).
		var line := InGameNotices.request_line(_new_requesters(before, after))
		if notice.ends_with("Room available"): line += " · Room available"
		notices.add({"kind": InGameNotices.REQUEST, "line": line, "icon": Toast.FRIENDS_ICON, "action_text": PlayerCopy.FRIENDS_VIEW, "action": view_friends.bind(identity), "ready": friends_ready, "key": "request:" + line})
	else:
		_friends_news(notice)

## The names of the friends whose request is new between two friends list reads.
func _new_requesters(before: Dictionary, after: Dictionary) -> Array:
	var prior := {}
	for peer: Dictionary in before.get("friends", []): prior[peer.player_id] = peer
	var names: Array = []
	for peer: Dictionary in after.get("friends", []):
		var old: Dictionary = prior.get(peer.player_id, {})
		if peer.status == "incoming" and (old.get("status") != "incoming" or old.get("request_id") != peer.request_id): names.append(host._friend_display_name(str(peer.player_id)))
	return names

## Main calls this every frame: news from a new room list read (any screen's: Home's, the hub's) joins the
## in-game notices, and the notices show through the shared toast, a level or room included (the match found
## pop-up does the same). The toast and the dots never read the Turn notifications setting.
func service_notices() -> void:
	if host.application_backgrounded or not host._relay_identity().ready or not is_instance_valid(host.toast): return
	var client: RefCounted = host.room_hub_flow.rooms_client()
	if client.reads != _reads_seen:
		_reads_seen = client.reads
		take_read(client)
	show_next()

## Shows the waiting notices through the shared toast (several are one line). `waits`: Callable(room_id, sequence)
## -> bool, whether a turn still waits (default: the list still says so and the room is not open).
func show_next(waits: Callable = Callable()) -> void:
	if notices.empty(): return
	var next := notices.take(true, waits if waits.is_valid() else _turn_waits)
	if next.is_empty(): return
	var action: Callable = next.get("action", Callable())
	var action_text := str(next.get("action_text", ""))
	var ready: Callable = next.get("ready", Callable())
	if next.kind == InGameNotices.TURN and int(next.many) == 1:
		action = _open_turn_room.bind(str(next.room_id))
		action_text = PlayerCopy.YOUR_TURN_OPEN
		ready = Callable() if is_instance_valid(host.relay_child) else _turn_open_ready
	elif next.kind == InGameNotices.TURN:
		action = host.room_hub_flow.show_rooms
		action_text = PlayerCopy.YOUR_TURN_OPEN
		ready = _turn_open_ready
	# Your turn wears the check and cross of Match found (presentation/toast.gd): the cross only dismisses, the room stays.
	var decline: Callable = _keep_room if next.kind == InGameNotices.TURN else Callable()
	host.toast.post(str(next.line), next.get("icon", Toast.FRIENDS_ICON), action_text, action, ready, decline, PlayerCopy.YOUR_TURN_DISMISS)

## What a room list read found: friends' turns, new duel invites, and more friend requests than before (a friends read names them).
func take_read(client: RefCounted) -> void:
	var owner := str(host.api.player_id)
	notices.collect_turns(owner, client.listed(), Time.get_unix_time_from_system(), func(room_id: String) -> bool: return _in_room(room_id) or not str(host.duels_flow.room_kind(room_id)).is_empty())
	# A duel's partner who left or gave up is told from the same read, once (expired_games.gd), push setting or not.
	notices.tell_left(owner, client.listed(), host.duels_flow.room_kind)
	if host.duels_flow.supported():
		for view: Dictionary in host.duels_flow.client().last_lobby().get("duels", []): ExpiredGames.tell_duel(owner, view)
		host.duels_flow.hear_listed(client.listed())
	notices.collect_invites(owner, client.duel_invites(), host._friend_display_name, host.mode == "home")
	if client.request_rise: _friends_hint = true

## Whether that turn still waits: the room is not the open one and the list still says it is this player's turn.
func _turn_waits(room_id: String, sequence: int) -> bool:
	if _in_room(room_id): return false
	for room: Dictionary in host.room_hub_flow.rooms_client().listed():
		if str(room.get("room_id", "")) == room_id: return room.get("status") == "your_turn" and int(room.get("remote_activity_sequence", 0)) == sequence
	return false

## The cross on a your-turn line closes it and changes nothing.
func _keep_room() -> void:
	pass

func _turn_open_ready() -> bool:
	return _can_leave(false) and host._top_modal() == null

## Open on the your-turn pop-up: from inside another room it leaves that room first, as Accept does for a match.
func _open_turn_room(room_id: String) -> void:
	if _route_busy: return
	if is_instance_valid(host.relay_child):
		if not host.relay_child.leave():
			host._toast(PlayerCopy.MAIN_55E41B8A33F9)
			return
		_route_busy = true
		await host.get_tree().process_frame
		await host.relay_lobby_flow.lobby_action("open", room_id)
		_route_busy = false
		return
	_route_busy = true
	await host.relay_lobby_flow.lobby_action("open", room_id)
	_route_busy = false

## Whether a pop-up's View may open Friends now (the pop-up keeps a View
## tapped while it may not, presentation/toast.gd when_free).
func friends_ready() -> bool:
	return _can_leave(true)

## A friend request, its answer, a team invite or a duel result (backend SocialHint).
static func is_social(route: Variant) -> bool:
	return route is Dictionary and route.get("kind") is String and TurnNotifications.SOCIAL_WORDS.has(route.get("kind"))

## Friend request and its answer belong to Friends; the other two to Duels.
static func _to_friends(route: Dictionary) -> bool:
	return str(route.get("kind")) in ["friend_request", "friend_accepted"]

## An alert for a social event that arrived while the app is open: the shared pop-up with View, not on the screen it
## names (Friends and Duels read their own live hints). A request and a team invite carry no name here and their own
## read tells them by name, so the alert only asks for that read: one event, one pop-up.
func _social_toast(route: Dictionary) -> void:
	if not is_instance_valid(host.toast): return
	var friends := _to_friends(route)
	if (host.friends_flow.is_open() if friends else host.duels_flow.is_open()): return
	if route.kind == "friend_request":
		_friends_hint = true
		return
	if route.kind == "duel_invite":
		_read_invites()
		return
	var line: String = PlayerCopy.PUSH_TOASTS[str(route.kind)]
	if friends: _friends_news(line)
	else: host.toast.post(line, Toast.FRIENDS_ICON, PlayerCopy.FRIENDS_VIEW, view_duels.bind(_identity_key()), duels_ready)

## One read of the shared room list, which names a new team invite: take_read tells it, or Home's own card does.
func _read_invites() -> void:
	var client: RefCounted = host.room_hub_flow.rooms_client()
	# A read under way may have left before the invite was made.
	if client.busy: await client.settled
	await client.refresh()
	host.redo_home_card.show_card()

## Whether a pop-up's View may open Duels now.
func duels_ready() -> bool:
	return _can_leave(false)

## View on a Duels pop-up, run once leaving this screen is safe: the same guards as view_friends.
func view_duels(identity: String) -> void:
	if identity.is_empty() or identity != _identity_key() or host.duels_flow.is_open() or _view_opening: return
	_view_opening = true
	await host._show_duels()
	_view_opening = false

## "Your match left this room.", once per room (expired_games.gd), with Find a new match.
func _match_left(route: Dictionary) -> void:
	ExpiredGames.note(str(host.api.player_id), ExpiredGames.QUEUE_ROOM_LEFT, str(route.room_id))

## View on the pop-up, run once leaving this screen is safe (friends_ready):
## Friends opens. A View from another identity, or with Friends up, does nothing.
func view_friends(identity: String) -> void:
	if identity.is_empty() or identity != _identity_key() or host.friends_flow.is_open() or _view_opening: return
	_view_opening = true
	await host._show_friends()
	_view_opening = false

func _identity_key() -> String:
	var key := TurnNotifications.identity_key(_identity())
	return "" if key.is_empty() else key + ":" + str(host.relay_identity_epoch)

func _route_context() -> String:
	return JSON.stringify([TurnNotifications.identity_key(_identity()), host.relay_identity_epoch, host.lifecycle_generation, host.mode])

func _route_current(route: Dictionary, context: String) -> bool:
	return context == _route_context() and route_safe(route) and host.turn_notifications.pending_route().get("event_id") == route.event_id

## Opens the pending tapped alert once it is safe, one at a time.
func service_route() -> void:
	if _route_busy or Time.get_ticks_msec() < route_retry_ms: return
	var route: Dictionary = host.turn_notifications.pending_route()
	if route.is_empty(): return
	# While this build is too old, a tap on an alert brings up the update screen
	# on Home rather than opening a room or Friends. The alert is used up once.
	if host._update_gate_active():
		host.turn_notifications.acknowledge_route(route.event_id)
		host._request_update_gate()
		return
	if route.get("kind") == TurnNotifications.POLLEN_KIND:
		_service_pollen(route)
		return
	if route.get("kind") == TurnNotifications.MATCH_KIND:
		if route_safe(route):
			_route_busy = true
			await _open_match(route)
			_route_busy = false
		elif not host.application_backgrounded and _deferred_event != route.event_id:
			_deferred_event = route.event_id
			host._toast(PlayerCopy.MAIN_55E41B8A33F9)
		return
	# A tapped queue room partner's leave has nothing to open (the room is gone): it is the toast, which offers a new
	# match, and is used up at once.
	if route.get("kind") == TurnNotifications.LEFT_KIND:
		host.turn_notifications.acknowledge_route(str(route.event_id))
		_match_left(route)
		return
	# A tapped teammate's give-up opens Duels, where the result card is; the toast already told it if the app was open.
	if route.get("kind") == TurnNotifications.GAVE_UP_KIND:
		if route_safe(route):
			_route_busy = true
			host.turn_notifications.acknowledge_route(str(route.event_id))
			await host._show_duels()
			_route_busy = false
		elif not host.application_backgrounded and _deferred_event != route.event_id:
			_deferred_event = route.event_id
			host._toast(PlayerCopy.MAIN_55E41B8A33F9)
		return
	# A tapped friend request or its answer opens Friends; a team invite or a duel result opens Duels. Used up once opened.
	if is_social(route):
		if route_safe(route):
			_route_busy = true
			host.turn_notifications.acknowledge_route(str(route.event_id))
			if _to_friends(route):
				if host.friends_flow.is_open(): await host.friends_flow.refresh()
				else: await host._show_friends()
			else:
				await host._show_duels()
			_route_busy = false
		elif not host.application_backgrounded and _deferred_event != route.event_id:
			_deferred_event = route.event_id
			host._toast(PlayerCopy.MAIN_55E41B8A33F9)
		return
	if not route_safe(route):
		if not host.application_backgrounded and _deferred_event != route.event_id:
			_deferred_event = route.event_id
			var message := PlayerCopy.MAIN_55E41B8A33F9
			if is_instance_valid(host.relay_child): host.relay_child.notification_deferred(message)
			else: host._toast(message)
		return
	_route_busy = true
	await _open_route(route)
	_route_busy = false

## A tapped monthly Pollen alert opens Home once leaving this screen is safe,
## within Main.INVITE_LINK_TTL_MS of being seen (like View). After that it is
## dropped, so a tap made during a level never pulls the player Home long after.
## On Home it changes nothing. It waits without a pop-up: those are about rooms.
func _service_pollen(route: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if _pollen_event != route.event_id:
		_pollen_event = route.event_id
		_pollen_until_ms = now + host.INVITE_LINK_TTL_MS
	if route_safe(route):
		if host.mode != "home": host._show_home()
	elif now < _pollen_until_ms: return
	host.turn_notifications.acknowledge_route(str(route.event_id))

const MATCH_CHECK_MS := 500

## Match found for public Play with a friend, wherever the player is in the menus (owner, 2026-12-14): the
## shared pop-up with Play, once per match (queue_client.gd keeps the mark across restarts, so a match
## shown, or left alone, never shows again; its room is in Your rooms as usual). Over a level, a room or
## a replay it waits until a menu is up. Your rooms draws its own card (room_hub_flow.gd _announce).
func _process(_delta: float) -> void:
	if not host.has_method("_match_notice_free") or not host._match_notice_free() or not _match_ready(): return
	var now := Time.get_ticks_msec()
	_match_reads.bind("match/" + str(host.api.player_id), now, RefreshClock.QUEUE_INTERVAL_MS)
	var ticket: Dictionary = _match_reads.begin_if_due(now, _match_queue().waiting("friend"), false)
	if not ticket.is_empty():
		await _read_match()
		_match_reads.complete(ticket, Time.get_ticks_msec(), true)
	if now >= _match_check_ms:
		_match_check_ms = now + MATCH_CHECK_MS
		match_notice()

func _match_ready() -> bool:
	return host.get("api") != null and not str(host.api.player_id).is_empty() and host.get("room_hub_flow") != null and host.room_hub_flow.queue_on()

func _match_queue() -> RefCounted:
	return QueueClient.shared(host.api, str(host.api.player_id))

func _read_match() -> void:
	if not host._match_notice_free() or not _match_ready(): return
	var answer: Dictionary = await _match_queue().read("friend")
	if answer.get("ok", false): match_notice()

## Posts the pop-up for the first match not shown yet, when a menu (not Your rooms) is up.
func match_notice() -> bool:
	if not host._match_notice_free() or not _match_ready() or host.room_hub_flow.is_open() or not is_instance_valid(host.toast): return false
	var kept := _match_queue()
	var found: Dictionary = kept.announce("friend")
	if found.is_empty(): return false
	kept.mark_shown(found)
	var room_id := str(found.match.get("room_id", ""))
	host.toast.post(PlayerCopy.QUEUE_MATCH_TITLE, Toast.FRIENDS_ICON, PlayerCopy.QUEUE_MATCH_PLAY, _play_found.bind(room_id), host._match_notice_free, _decline_match.bind("friend", room_id), PlayerCopy.QUEUE_MATCH_DECLINE)
	return true

## Play on the pop-up: Your rooms with the match's room, as a tapped alert does.
func _play_found(room_id: String) -> void:
	if _match_playing or room_id.is_empty(): return
	_match_playing = true
	if not host.room_hub_flow.is_open(): host.room_hub_flow.open_hub("", false)
	await host.room_hub_flow.play_match(room_id)
	_match_playing = false

## Match found while a room is open: Play leaves the room as its Home button does (relay_preview.gd leave:
## the room and an unsent turn stay as they are, the same path as Back), then opens the match like a tapped
## alert. Ignoring the toast leaves the match in the queue list, where its card shows at the next read.
## Whether the room page open now is `room_id`'s.
func _in_room(room_id: String) -> bool:
	return is_instance_valid(host.relay_child) and host.relay_session != null and host.relay_session.last_room() == room_id

func _redo_answer_toast(route: Dictionary) -> void:
	if not is_instance_valid(host.toast): return
	var friend := FriendNicknames.sentence_start(FriendNicknames.FALLBACK)
	var line: String = (PlayerCopy.REDO_YES_TOAST if route.kind == "redo_accepted" else PlayerCopy.REDO_NO_TOAST) % friend
	host.toast.post(line, Toast.FRIENDS_ICON, PlayerCopy.REDO_HELD_OPEN, _open_answer.bind(route))

## Open on the toast: the room, as a tapped alert opens it, once leaving this screen is safe.
func _open_answer(route: Dictionary) -> void:
	if _route_busy: return
	if not route_safe(route):
		host._toast(PlayerCopy.MAIN_55E41B8A33F9)
		return
	_route_busy = true
	await _open_route(route)
	_route_busy = false

func _match_toast(route: Dictionary) -> void:
	if not is_instance_valid(host.toast): return
	host.toast.post(PlayerCopy.QUEUE_MATCH_TITLE, Toast.FRIENDS_ICON, PlayerCopy.QUEUE_MATCH_PLAY, _play_match_from_room.bind(route), Callable(), _decline_match.bind(str(route.get("mode", "friend")), str(route.get("target_id", ""))), PlayerCopy.QUEUE_MATCH_DECLINE)

## The cross on Match found: the queue's own Leave for that match (queue_client.gd leave, the call the queue screens
## make), so the server frees the entry and tells the other player as it does for any leave. No new route.
func _decline_match(mode: String, target_id: String) -> void:
	if target_id.is_empty() or not mode in QueueClient.MODES: return
	var kept := _match_queue()
	var item: Dictionary = kept.matched(mode, target_id)
	# Nothing reads the queue inside a room, so the alert's match may not be kept yet.
	if item.is_empty():
		var read: Dictionary = await kept.read(mode)
		item = kept.matched(mode, target_id)
		if item.is_empty():
			host._toast(PlayerCopy.QUEUE_MATCH_GONE if read.get("ok", false) else PlayerCopy.QUEUE_FAILED)
			return
	var answer: Dictionary = await kept.leave(mode, str(item.entry_id))
	if not answer.get("ok", false): host._toast(PlayerCopy.QUEUE_MATCHING if str(answer.get("code", "")) == "queue_matching" else PlayerCopy.QUEUE_FAILED)
	elif answer.get("refunded", false): host._toast(PlayerCopy.QUEUE_REFUND)

func _play_match_from_room(route: Dictionary) -> void:
	if _route_busy or not is_instance_valid(host.relay_child): return
	if not host.relay_child.leave():
		# A load, a world build or an unsaved turn keeps the player here: the match waits.
		host._toast(PlayerCopy.MAIN_55E41B8A33F9)
		return
	_route_busy = true
	await host.get_tree().process_frame
	await _open_match(route)
	_route_busy = false

## A tapped Match found alert opens the duel or the room the match made, from the
## queue's own matched path (duels_flow.play_match, room_hub_flow.play_match).
func _open_match(route: Dictionary) -> void:
	var target := str(route.target_id)
	if route.mode == "duel":
		await host._show_duels()
		if not host.duels_flow.is_open():
			route_retry_ms = Time.get_ticks_msec() + 5000
			return
		host.turn_notifications.acknowledge_route(str(route.event_id))
		await host.duels_flow.play_match(target)
	else:
		if not host.room_hub_flow.is_open(): host.room_hub_flow.open_hub("", false)
		host.turn_notifications.acknowledge_route(str(route.event_id))
		await host.room_hub_flow.play_match(target)

func _open_route(route: Dictionary) -> void:
	if not route_safe(route): return
	if route.get("kind") == "friend_room_available":
		route_retry_ms = Time.get_ticks_msec() + 15000
		if host.friends_flow.is_open(): await host.friends_flow.refresh()
		else: await host._show_friends()
		return
	var context := _route_context()
	var path := "/v2/rooms/" + str(route.room_id)
	var response: Dictionary = await host.api.request_json(HTTPClient.METHOD_GET, path)
	# The user may tap a newer room notification while the network is waiting.
	# Check the native selection again before applying this older response.
	await host.turn_notifications.refresh_pending_route()
	if not _route_current(route, context): return
	var room: Variant = response.get("data")
	if room is Dictionary: room = room.get("room", room)
	if not response.get("ok", false):
		route_retry_ms = Time.get_ticks_msec() + maxi(5000, int(response.get("retry_after_ms", 0)))
		if int(response.get("status", 0)) in [401, 403, 404, 410]:
			host.turn_notifications.acknowledge_route(route.event_id)
		# A room the friend closed says so; other failures keep the general note.
		var failed_line := PlayerCopy.ROOMS_API_A7ACF38988EE if LazyScripts.fetch(RELAY_ONLINE)._room_gone(response) else (PlayerCopy.ERR_UNREACHED if int(response.get("status", 0)) <= 0 else PlayerCopy.MAIN_15214ED7911C)
		_toast_failure(route, failed_line)
		return
	if not _owned_room(room, route):
		host.turn_notifications.acknowledge_route(route.event_id)
		host._toast(PlayerCopy.MAIN_310F42091578)
		return
	if not Typed.equal(room.get("api_version"), 2) or ChapterRegistry.resolve(room).is_empty():
		host.turn_notifications.acknowledge_route(route.event_id)
		host._toast(PlayerCopy.MAIN_F4F6AF4420A6)
		return
	host.ensure_relay_session()
	if host.relay_session.capabilities.is_empty():
		var loaded: bool = await host.relay_session.load_lobby()
		if not _route_current(route, context): return
		if not loaded:
			route_retry_ms = Time.get_ticks_msec() + 15000
			_toast_failure(route, PlayerCopy.MAIN_571E92F64ED1)
			return
	var opened: bool = await host.relay_session.open_room(route.room_id)
	await host.turn_notifications.refresh_pending_route()
	if not _route_current(route, context): return
	if not opened:
		route_retry_ms = Time.get_ticks_msec() + 15000
		_toast_failure(route, PlayerCopy.MAIN_BE8E691311EE)
		return
	host._enter_online_relay()
	host.turn_notifications.acknowledge_route(route.event_id)

## A failed open is told once per alert and reason; the quiet retries do not repeat the toast, a new outcome is told.
func _toast_failure(route: Dictionary, line: String) -> void:
	if _failed_event == str(route.event_id) and _failed_line == line: return
	_failed_event = str(route.event_id)
	_failed_line = line
	host._toast(line)

func _owned_room(room: Variant, route: Dictionary) -> bool:
	return room is Dictionary and Typed.equal(room.get("room_id"), route.room_id) and host.api.player_id in [room.get("host_id"), room.get("guest_id")] and TurnNotifications._integer(room.get("revision")) and int(room.revision) >= int(route.revision)
