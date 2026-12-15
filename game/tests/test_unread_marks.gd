extends SceneTree
## The unread dots: the one service that keeps what was seen (services/unread_marks.gd), the lists it is asked
## about (services/unread_sources.gd), the one kit dot (presentation/kit/unread_dot.gd), Home's rows
## (home_menu.gd set_dots) and the count the room list carries (room_inbox_client.gd friend_requests).
const UnreadMarks = preload("res://services/unread_marks.gd")
const Sources = preload("res://services/unread_sources.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const HomeMenu = preload("res://presentation/home_menu.gd")
const FriendRoster = preload("res://services/friend_roster.gd")
const RoomInboxClient = preload("res://services/room_inbox_client.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PATH := "user://test-unread-marks.json"
const ROSTER := "user://test-unread-roster.json"
var checks := 0
var failures := 0
var scope := {"server": "https://a.test", "owner": "aaaaaaaaaaaaaaaaaaaaaa"}
var changes := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _fresh() -> RefCounted:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var marks := UnreadMarks.new(PATH)
	marks.scope_source = func() -> Dictionary: return scope
	return marks

func _run() -> void:
	await _service()
	_sources()
	await _dot()
	await _home()
	_roster()
	_inbox_field()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ROSTER))
	print("AFTER YOU UNREAD MARKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _service() -> void:
	var marks := _fresh()
	changes = 0
	marks.changed.connect(func() -> void: changes += 1)
	# First ask seeds with what is there: no flood; later ones are news.
	_check(marks.unseen("wardrobe", ["a", "b"]).is_empty(), "the first ask seeds from what the player already has")
	_check(marks.unseen("wardrobe", ["a", "b", "c"]) == ["c"], "a later item is unseen")
	_check(changes == 0, "seeding is silent")
	marks.mark_seen("wardrobe", ["c"])
	_check(marks.unseen("wardrobe", ["a", "b", "c"]).is_empty() and changes == 1, "marking seen clears it, one change")
	marks.mark_seen("wardrobe", ["c"])
	_check(changes == 1, "marking the same again says nothing")
	# Data that has not loaded seeds nothing.
	_check(marks.unseen("chapters", [], false).is_empty(), "an unloaded list shows nothing")
	_check(marks.unseen("chapters", ["x"], true).is_empty() and marks.unseen("chapters", ["x", "y"]) == ["y"], "and seeds once it has loaded")
	# A source nobody asked about is not seeded by a mark.
	marks.mark_seen("duel_results", ["d1"])
	_check(marks.unseen("duel_results", ["d1", "d2"]).is_empty(), "a mark on an unasked source leaves its first ask to seed everything")
	# Glances: kept visible until committed.
	marks.glance("wardrobe", ["n1"])
	_check(marks.glanced("wardrobe") == ["n1"] and marks.unseen("wardrobe", ["a", "b", "c", "n1"]) == ["n1"], "a glanced id is still unseen")
	marks.commit_glances()
	_check(marks.unseen("wardrobe", ["a", "b", "c", "n1"]).is_empty() and marks.glanced("wardrobe").is_empty(), "committing the glances marks them seen")
	# Raised flags.
	marks.raise("friend_accepted", "p1")
	marks.raise("friend_accepted", "p1")
	_check(marks.raised("friend_accepted") == ["p1"], "a flag raised twice is one")
	marks.lower("friend_accepted", "p1")
	_check(marks.raised("friend_accepted").is_empty(), "lowering clears it")
	# Scopes are separate, and the file survives a restart.
	marks.raise("duels", "turn:1")
	var other := {"server": "https://a.test", "owner": "bbbbbbbbbbbbbbbbbbbbbb"}
	scope = other
	_check(marks.raised("duels").is_empty() and marks.unseen("wardrobe", ["a", "z"]).is_empty(), "another player has their own marks")
	scope = {"server": "https://a.test", "owner": "aaaaaaaaaaaaaaaaaaaaaa"}
	var again := UnreadMarks.new(PATH)
	again.scope_source = func() -> Dictionary: return scope
	_check(again.raised("duels") == ["turn:1"] and again.unseen("wardrobe", ["a", "b", "c", "n1", "m"]) == ["m"], "kept across a restart, per scope")
	# Offline from local data: signed out shows nothing and asks nothing.
	scope = {}
	_check(marks.unseen("wardrobe", ["q"]).is_empty() and marks.raised("duels").is_empty(), "signed out: no dots")
	scope = {"server": "https://a.test", "owner": "aaaaaaaaaaaaaaaaaaaaaa"}
	_check(marks.clear_owner("aaaaaaaaaaaaaaaaaaaaaa") and marks.raised("duels").is_empty(), "account deletion forgets a player's marks")

class NewsClient extends RefCounted:
	var rooms: Array = []
	var unread_ids := {}
	func view() -> Dictionary: return {"rooms": rooms}
	func unread(room: Dictionary) -> bool: return unread_ids.has(room.get("room_id"))
	func duel_invites() -> Array: return []

func _room_news() -> void:
	var client := NewsClient.new()
	var asked := {"room_id": "r1", "redo": {"state": "asked_you", "stage_index": 1}}
	client.rooms = [asked, {"room_id": "r2", "redo": {"state": "you_asked", "stage_index": 1}}]
	var none := func(_id: String) -> String: return ""
	_check(Sources.room_news(client, asked) and not Sources.room_news(client, client.rooms[1]), "a redo asked of you is room news, one you asked is not")
	_check(Sources.rooms(client, none).play, "Home dots a redo asked of you")
	client.rooms = [{"room_id": "r1", "redo": {"state": "start_over_asked_you", "stage_index": 1}}]
	_check(Sources.room_news(client, client.rooms[0]) and Sources.rooms(client, none).play, "and a start over request")
	client.rooms = [{"room_id": "r1", "redo": {"state": "kept", "stage_index": 1}}]
	_check(not Sources.room_news(client, client.rooms[0]) and not Sources.rooms(client, none).play, "answered, the dot clears")
	client.unread_ids["r1"] = true
	_check(Sources.room_news(client, client.rooms[0]) and Sources.rooms(client, none).play, "unread activity is room news")
	client.unread_ids.clear()
	_check(not Sources.room_news(client, client.rooms[0]) and not Sources.room_news(null, client.rooms[0]), "seen, it clears")

func _sources() -> void:
	_room_news()
	var marks := _fresh()
	var got := Sources.wardrobe_ids({"items": ["hat"], "offered": ["hat", "scarf"]})
	_check(got.ids == ["hat", "scarf"] and got.ready and not Sources.wardrobe_ids({}).ready, "wardrobe ids are owned plus offered, ready once read")
	_check(not Sources.chapter_ids({"unsettled": true, "frontier": 99, "touched": {}}).ready, "chapters are not ready while the ledger is unsettled")
	var lobby := {"duels": [
		{"duel_id": "c1", "status": "challenged", "mine": 1},
		{"duel_id": "c2", "status": "challenged", "mine": 0},
		{"duel_id": "f1", "status": "decided", "mine": 0}]}
	Sources.sync_duels(marks, {"duels": [{"duel_id": "f0", "status": "decided", "mine": 0}]}, "me")
	Sources.sync_duels(marks, lobby, "me")
	_check(Sources.duel_news(marks, "challenge") == ["c1"], "only a challenge to you is news")
	_check(Sources.duel_news(marks, "result") == ["f1"], "a finished duel after the first read is news, one already finished is not")
	Sources.results_seen(marks, ["f1"])
	_check(Sources.duel_news(marks, "result").is_empty(), "a result shown is seen")
	Sources.sync_duels(marks, {"duels": []}, "me")
	_check(Sources.duel_news(marks, "challenge").is_empty(), "an answered challenge drops out on the next read")
	Sources.sync_duels(marks, {"duels": [{"duel_id": "c9", "status": "challenged", "mine": 1}]}, "me")
	Sources.sync_duels(marks, {}, "me")
	_check(Sources.duel_news(marks, "challenge") == ["c9"], "a failed read changes nothing")

func _dot() -> void:
	var host := Button.new()
	host.text = "Friends"
	root.add_child(host)
	var dot := UnreadDot.show_on(host, true)
	_check(dot != null and UnreadDot.shown_on(host) and dot.name == UnreadDot.NAME, "the kit dot goes on a control")
	_check(UnreadDot.show_on(host, true) == dot and host.get_child_count() == 1, "never a second dot on one control")
	_check(dot.mouse_filter == Control.MOUSE_FILTER_IGNORE, "a dot never takes taps")
	var style := dot.get_theme_stylebox("panel") as StyleBoxFlat
	_check(style.bg_color == UnreadDot.YELLOW and style.border_width_left == UnreadDot.RING_WIDTH, "yellow with a dark ring")
	UnreadDot.show_on(host, false)
	_check(not UnreadDot.shown_on(host), "hidden again")
	var pill := UnreadDot.show_on(host, true, 2)
	await process_frame
	var number := pill.get_node("Count") as Label
	_check(number.text == "2" and number.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and number.vertical_alignment == VERTICAL_ALIGNMENT_CENTER, "the count is centred in its pill")
	_check(number.anchor_right == 1.0 and number.anchor_bottom == 1.0 and number.offset_left == 0.0 and number.offset_right == 0.0, "and fills it, so centring is the pill's own centre")
	_check(UnreadDot.count_on(host) == 2, "the count reads back")
	# A container host (a card) lays its children out itself: the dot rides a layer and still sits in the top-right corner.
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(300, 120)
	root.add_child(card)
	var inside := UnreadDot.show_on(card, true)
	await process_frame
	await process_frame
	var corner := inside.global_position - card.global_position
	_check(inside.size.x < 40.0 and corner.x > 240.0 and corner.y >= 0.0 and corner.y < 20.0, "a dot on a card sits in its top-right corner, not stretched over it: %s %s" % [str(corner), str(inside.size)])
	_check(UnreadDot.shown_on(card), "and is found there")
	card.queue_free()
	UnreadDot.reduced_motion = true
	host.queue_free()
	var fresh := Button.new()
	root.add_child(fresh)
	var still := UnreadDot.show_on(fresh, true)
	await process_frame
	_check(still.scale == Vector2.ONE, "no pop under Reduce motion")
	UnreadDot.reduced_motion = false
	fresh.queue_free()

func _home() -> void:
	var menu := HomeMenu.new()
	root.add_child(menu)
	menu.size = Vector2(1280, 720)
	menu.build({"play": func(_b: Button) -> void: pass, "solo": func() -> void: pass, "friends": func() -> void: pass, "duels": func() -> void: pass, "replays": func() -> void: pass, "wardrobe": func() -> void: pass, "invite": func() -> void: pass, "whats_new": func() -> void: pass, "leaderboard": func() -> void: pass, "settings": func() -> void: pass, "full_journey": func() -> void: pass}, ThemeDB.fallback_font)
	menu.show_wardrobe(true)
	menu.show_duels(true)
	await process_frame
	menu.set_dots({"play": true, "solo": false, "friends": 3, "duels": true, "wardrobe": true})
	await process_frame
	_check(UnreadDot.shown_on(menu.play_button) and not UnreadDot.shown_on(menu.solo_button), "Home shows the dot only on rows with news")
	_check(UnreadDot.count_on(menu.friends_button) == 3, "Friends shows the count")
	_check(UnreadDot.shown_on(menu.duels_button) and UnreadDot.shown_on(menu.wardrobe_button), "Duels and the Wardrobe too")
	for row: Button in [menu.play_button, menu.friends_button, menu.duels_button, menu.wardrobe_button]:
		var dot := row.get_node(UnreadDot.NAME) as Control
		var font := row.get_theme_font("font")
		var words := font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size")).x
		_check(dot.offset_left > words and dot.offset_right < row.size.x - 30.0, "the dot sits after the words, clear of the chevron: " + row.name)
	menu.set_dots({})
	_check(UnreadDot.all_under(menu).all(func(dot: Control) -> bool: return not dot.visible), "an empty state clears every dot")
	menu.queue_free()

func _roster() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ROSTER))
	var roster := FriendRoster.new(ROSTER)
	var s := "https://a.test"
	var o := "aaaaaaaaaaaaaaaaaaaaaa"
	roster.take_page(s, o, {"friends": [{"player_id": "bbbbbbbbbbbbbbbbbbbbbb", "status": "incoming"}, {"player_id": "cccccccccccccccccccccc", "status": "outgoing"}]})
	_check(roster.incoming_count(s, o) == 1, "the count is the incoming rows of the last list")
	roster.note_incoming_count(s, o, 4)
	_check(roster.incoming_count(s, o) == 4, "the room list's own count is fresher")
	roster.take_page(s, o, {"friends": [{"player_id": "bbbbbbbbbbbbbbbbbbbbbb", "status": "incoming"}, {"player_id": "cccccccccccccccccccccc", "status": "outgoing"}]})
	_check(roster.incoming_count(s, o) == 1, "a friends list read replaces it")
	var marks := _fresh()
	UnreadMarks.use_shared(marks)
	scope = {"server": s, "owner": "dddddddddddddddddddddd"}
	roster.take_page(s, o, {"friends": [{"player_id": "bbbbbbbbbbbbbbbbbbbbbb", "status": "incoming"}, {"player_id": "cccccccccccccccccccccc", "status": "accepted"}]})
	_check(marks.raised(Sources.FRIEND_ACCEPTED) == [], "another scope's roster read raises nothing for the active player")
	scope = {"server": s, "owner": o}
	roster.take_page(s, o, {"friends": [{"player_id": "bbbbbbbbbbbbbbbbbbbbbb", "status": "incoming"}, {"player_id": "cccccccccccccccccccccc", "status": "outgoing"}]})
	roster.take_page(s, o, {"friends": [{"player_id": "bbbbbbbbbbbbbbbbbbbbbb", "status": "incoming"}, {"player_id": "cccccccccccccccccccccc", "status": "accepted"}]})
	_check(marks.raised(Sources.FRIEND_ACCEPTED) == ["cccccccccccccccccccccc"], "a request you sent that became a friend is raised")
	UnreadMarks.use_shared(null)

func _inbox_field() -> void:
	var page := {"schema_version": 1, "rooms": [], "friend_requests": 2}
	_check(RoomInboxClient.valid_page(page), "the room list may carry friend_requests")
	_check(not RoomInboxClient.valid_page({"schema_version": 1, "rooms": [], "friend_requests": -1}), "a negative count is refused")
	_check(not RoomInboxClient.valid_page({"schema_version": 1, "rooms": [], "friend_requests": "2"}), "a count that is not a number is refused")
	_check(RoomInboxClient.valid_page({"schema_version": 1, "rooms": []}), "an older server's page still reads")
