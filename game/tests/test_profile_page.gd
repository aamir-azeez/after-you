extends SceneTree
## The player profile page (presentation/profile_page.gd) and its client (services/profile_client.gd):
## - the client cleans a reply to the fields the page shows, never keeps another player's id, and leaves a
##   number out (never zero) while the server sends null;
## - a read is kept ten minutes, an older answer is dropped when a newer read of the same ref replaced it,
##   a 404 reads as "missing" and any other failure as a failure, and a change of player drops everything;
## - the page shows your own tiles (Pollen and Fruits only when sent) or the four tiles of someone else,
##   a row per offered level with a dash for no time, the seven outfit cards the level badge
##   only with a level, a gentle line for a profile that is not available and Try again for one that failed;
## - Add friend and Block send once however fast they are tapped, and Block asks first;
## - the capability: profiles_supported reads `profiles_version` 1, and the request headers carry the outfit
##   field on the friends list only.
const BackLayers = preload("res://presentation/back_layers.gd")
const ProfileClient = preload("res://services/profile_client.gd")
const ProfilePage = preload("res://presentation/profile_page.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const HiddenNames = preload("res://services/hidden_names.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const FriendsScreen = preload("res://presentation/friends_screen.gd")
const Nicknames = preload("res://services/friend_nicknames.gd")
const FriendsFlow = preload("res://presentation/friends_flow.gd")
const LeaderboardRows = preload("res://presentation/leaderboard_rows.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const LeaderboardScreen = preload("res://presentation/leaderboard_screen.gd")
const DisplayNames = preload("res://services/display_names.gd")
const OwnProfile = preload("res://services/own_profile.gd")
const Usernames = preload("res://services/usernames.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const TalkScript = preload("res://services/talk_script.gd")
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const FirstWardrobeSuite = preload("res://tests/test_first_wardrobe.gd")
const Personality = preload("res://services/personality.gd")

const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const FRIEND := "bbbbbbbbbbbbbbbbbbbbbb"
const OTHER := "cccccccccccccccccccccc"
const SEAT := "duel:first-steps@1:0123456789abcdef0123456789abcdef:2"

var checks := 0
var failures := 0
var now := 1000
var identity_ready := true
var player := ME
var replies: Dictionary = {}
var calls: Array = []
var gates: Array = []
var api: Node

class Transport:
	extends Node
	var base_url := "https://example.test"
	var player_id := "aaaaaaaaaaaaaaaaaaaaaa"
	var device_token := "test-credential"

## The settings flow's one write, kept and counted.
class Keeper:
	var settings := {"personality": "calm"}
	var writes := 0
	func save_setting(key: String, value: Variant) -> bool:
		writes += 1
		settings[key] = value
		return true

class Notices:
	func friends_notice(_text: String, _news: bool) -> void: pass

## What the flow reads of Main for the capability.
class FlowHost extends Node:
	var relay_session: RefCounted
	var application_backgrounded := false
	var api := {"player_id": "MMMMMMMMMMMMMMMMMMMMMM", "base_url": "https://test.invalid"}
	func _init(session: RefCounted) -> void:
		relay_session = session
	## No friends list is kept in this suite, so nobody is a friend.
	func _friends_client(_make: bool) -> RefCounted:
		return null
	func _names_scope() -> Dictionary:
		return {"server": "https://test.invalid", "owner": "MMMMMMMMMMMMMMMMMMMMMM"}
	var saves := {"data": {"settings": {}}}
	var notification_flow := Notices.new()
	var friend_nicknames := Nicknames.new("user://profile-talk-nicks-%d.json" % Time.get_ticks_usec())
	func _paid_content_hidden() -> bool:
		return false
	func _relay_identity() -> Dictionary:
		return {"ready": false}

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _identity() -> Dictionary:
	return {"ready": identity_ready, "player_id": player, "epoch": 1}

## The server's answer for a path: held on a gate while `hold` is set so a test can finish answers out of order.
func _request(_method: int, path: String, _body: Dictionary) -> Dictionary:
	calls.append(path)
	var gate: Array = []
	gates.append(gate)
	var wanted: Dictionary = replies.get(path, {"ok": false, "status": 404, "code": "profile_not_found"})
	if wanted.get("hold", false):
		while gate.is_empty(): await process_frame
		wanted = gate[0]
	return JSON.parse_string(JSON.stringify(wanted))

func _client() -> RefCounted:
	var made: RefCounted = ProfileClient.new(api, _identity, _request)
	made.clock_ms = func() -> int: return now
	return made

## Two times, on the first two offered levels (the server keys them by level id).
static func _best() -> Dictionary:
	var keys: Array[String] = Registry.offered_keys()
	return {Registry.descriptor(keys[0]).level_id: 30 * 102 + 9, Registry.descriptor(keys[1]).level_id: 30 * 138}

static func _profile(own: bool, extra: Dictionary = {}) -> Dictionary:
	var value := {"schema_version": 1, "own": own, "display_name": "Robin" if own else "Finn", "username": null, "level": 14, "time_ticks": 30 * 60 * (48 * 60 + 12), "duels": 63, "win_percent": 58,
		"full_journey_since": "2026-03", "best": _best(), "favourite_level": "relay",
		"outfit": {"h": "0a1b2c3d", "ids": {"hat": "daisy", "body": "tide", "leaf": "bud", "trail": "leaves", "rest_face": "rest_bean", "back": "sleep:1"}}, "record": "rain_on_the_roof"}
	if own: value.merge({"games": 214, "solo_games": 131, "xp_into_level": 40, "pollen_earned": 12480, "fruits_earned": 36})
	value.merge(extra, true)
	return value

func _run() -> void:
	api = Transport.new()
	root.add_child(api)
	_cleaning()
	await _reads()
	await _pages()
	await _talk()
	await _offline_own()
	await _quick_own()
	await _own_overview_requests()
	Catalog.set_offered([])
	_capability()
	api.queue_free()
	print("PROFILE PAGE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

# The client's checks ----------------------------------------------------------------------------------

func _cleaning() -> void:
	var own := ProfileClient.clean(_profile(true))
	_check(own.own and own.name == "Robin" and own.level == 14 and own.games == 214 and own.pollen == 12480 and own.fruits == 36 and own.xp == 40, "An own profile keeps its figures")
	_check(own.since == "2026-03" and own.best.size() == 2 and own.favourite == "relay" and own.outfit.h == "0a1b2c3d" and own.outfit.ids.hat == "daisy" and own.record == "rain_on_the_roof", "And its month, times, favourite, look and record")
	var other := ProfileClient.clean(_profile(false))
	_check(not other.own and not other.has("games") and not other.has("pollen") and not other.has("fruits"), "Someone else's has none of the own-only figures")
	var named := ProfileClient.clean(_profile(false, {"display_name": null, "username": "TheBlueBeanie"}))
	_check(named.name == "TheBlueBeanie", "A username shows when there is no display name")
	var blank := ProfileClient.clean(_profile(false, {"level": null, "time_ticks": null, "duels": null, "win_percent": null, "full_journey_since": null, "best": {}, "favourite_level": null, "outfit": null, "record": null}))
	_check(not blank.is_empty() and not blank.has("level") and not blank.has("time_ticks") and not blank.has("duels") and not blank.has("win_percent") and blank.since == "" and blank.best.is_empty() and blank.outfit.is_empty() and blank.record == "", "A null is left out, never zero")
	var tricky := ProfileClient.clean(_profile(false, {"player_id": OTHER, "best": {"relay": -4, "Bad Key": 9, "fog-marsh": 300}, "full_journey_since": "March", "win_percent": 140}))
	_check(not tricky.has("player_id") and tricky.best == {"fog-marsh": 300} and tricky.since == "" and not tricky.has("win_percent"), "Only known fields and well formed values are kept, an id never")
	for bad: Variant in [null, [], "x", {}, {"schema_version": 2, "own": false}, {"schema_version": 1}, {"schema_version": 1, "own": "yes"}]:
		_check(ProfileClient.clean(bad).is_empty(), "Not a profile: %s" % str(bad))
	for ref: String in ["me", FRIEND, SEAT, "room:" + OTHER + ":host", "room:" + OTHER + ":guest"]:
		_check(ProfileClient.valid_ref(ref), "A ref the server takes: " + ref)
	for ref: Variant in ["", "you", "friend-" + FRIEND, "duel:x:y:z", "room:" + OTHER + ":third", "../me", null, 4]:
		_check(not ProfileClient.valid_ref(ref), "A ref it never asks for: %s" % str(ref))

func _reads() -> void:
	replies = {"/v1/profile/me": {"ok": true, "data": _profile(true)}, "/v1/profile/" + FRIEND: {"ok": true, "data": _profile(false)}}
	var client := _client()
	calls.clear()
	var first: Dictionary = await client.read("me")
	_check(first.ok and first.profile.name == "Robin" and calls == ["/v1/profile/me"], "A read asks the server once")
	var again: Dictionary = await client.read("me")
	_check(again.ok and again.get("kept", false) and calls.size() == 1, "A second read inside ten minutes answers from the kept copy")
	now += ProfileClient.TTL_MS - 1
	await client.read("me")
	_check(calls.size() == 1, "Still kept just under ten minutes")
	now += 2
	await client.read("me")
	_check(calls.size() == 2, "Read again past ten minutes")
	await client.read("me", true)
	_check(calls.size() == 3, "A forced read asks anyway")
	var held: Dictionary = await client.read(OTHER)
	_check(not held.ok and held.get("missing", false), "The server's 404 reads as missing")
	replies["/v1/profile/" + OTHER] = {"ok": false, "status": 500, "code": "server_error"}
	held = await client.read(OTHER)
	_check(not held.ok and not held.get("missing", false), "Any other failure is a failure, not a missing profile")
	replies["/v1/profile/" + OTHER] = {"ok": true, "data": {"schema_version": 1}}
	held = await client.read(OTHER)
	_check(not held.ok and not held.get("missing", false), "An answer that is not a profile is a failure")
	_check(not (await client.read("nope")).ok, "A ref that is not valid never asks")
	# Out of order: the first answer arrives after the second, and is dropped.
	calls.clear()
	gates.clear()
	replies["/v1/profile/" + FRIEND] = {"ok": true, "hold": true}
	var slow: Array = []
	var fast: Array = []
	var starter := func(into: Array) -> void: into.append(await client.read(FRIEND, true))
	starter.call(slow)
	await process_frame
	starter.call(fast)
	await process_frame
	gates[1].append({"ok": true, "data": _profile(false, {"level": 22})})
	await process_frame
	await process_frame
	gates[0].append({"ok": true, "data": _profile(false, {"level": 3})})
	await process_frame
	await process_frame
	_check(fast.size() == 1 and fast[0].ok and fast[0].profile.level == 22, "The newest read answers")
	_check(slow.size() == 1 and slow[0].get("stale", false), "The older answer that came late is dropped")
	_check(client.kept(FRIEND).level == 22, "And the kept copy is the newest")
	# Another player signs in: nothing kept answers for them.
	player = OTHER
	api.player_id = OTHER
	replies["/v1/profile/me"] = {"ok": true, "data": _profile(true, {"display_name": "Sam"})}
	calls.clear()
	var changed: Dictionary = await client.read("me")
	_check(changed.profile.name == "Sam" and calls.size() == 1 and client.kept(FRIEND).is_empty(), "A new player starts with nothing kept")
	player = ME
	api.player_id = ME
	identity_ready = false
	_check(not (await client.read("me")).ok, "No identity, no read")
	identity_ready = true

## Your overview opened before the server answers, with a username this phone saved: the name is that username,
## never the player id. The code waits until the friends list says what it is, then shows in place.
func _quick_own() -> void:
	var names := DisplayNames.new("user://test-overview-name-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode())
	DisplayNames.use_shared(names)
	names.set_username(api.base_url, ME, "TheBlueBeanie")
	var keys: Array[String] = []
	keys.assign(Registry.offered_keys())
	gates.clear()
	replies["/v1/profile/me"] = {"ok": true, "hold": true, "data": _profile(true, {"display_name": null, "username": "TheBlueBeanie"})}
	var page := _page(_client(), "me", keys, func(made: CanvasLayer) -> void: made.local_profile = func() -> Dictionary: return OwnProfile.build(api.base_url, ME))
	await _settle()
	_check(page.state() == "ready" and _text(page, "ProfileName") == "TheBlueBeanie", "Before the server answers, the saved username shows: %s" % _text(page, "ProfileName"))
	_check(_text(page, "ProfileName") != ME, "The player id never shows as the name")
	_check(page.find_child("ProfileId", true, false) == null, "The code waits: no tag before the friends list answers")
	page.set_code("friend-" + ME)
	await _settle()
	_check(page.find_child("ProfileId", true, false) != null, "The code fills in on the open page once it is known")
	page.set_code("")
	await _settle()
	_check(page.find_child("ProfileId", true, false) == null, "A code that is gone hides again")
	var friends: RefCounted = FriendsClient.new(api, _identity)
	_check(friends.username() == "TheBlueBeanie" and friends.share_id() == Usernames.key("TheBlueBeanie"), "Before the friends list, the kept username is the share name")
	gates.back().append({"ok": true, "data": _profile(true, {"display_name": "Robin", "username": "TheBlueBeanie"})})
	await _settle()
	_check(_text(page, "ProfileName") == "Robin", "The server's answer replaces the name in place")
	page.close()
	DisplayNames.use_shared(null)

# The page's checks -------------------------------------------------------------------------------------

## A page with `setup(page)` run before it enters the tree: the page reads when it enters, as in the app.
func _page(client: RefCounted, ref: String, keys: Array[String], setup: Callable = Callable()) -> CanvasLayer:
	var page: CanvasLayer = ProfilePage.new()
	page.client = client
	page.ref = ref
	page.chapter_keys.assign(keys)
	if setup.is_valid(): setup.call(page)
	root.add_child(page)
	return page

func _settle() -> void:
	for _i: int in 4: await process_frame

func _text(node: Node, name: String) -> String:
	var found := node.find_child(name, true, false)
	return (found as Label).text if found is Label else ""

func _pages() -> void:
	var keys: Array[String] = []
	keys.assign(Registry.offered_keys())
	Catalog.set_offered(["daisy", "tide", "bud", "leaves", "rest_bean", "rain_on_the_roof"])
	replies = {"/v1/profile/me": {"ok": true, "data": _profile(true)}, "/v1/profile/" + FRIEND: {"ok": true, "data": _profile(false)}}
	var client := _client()
	# Your own page.
	var shared := [0]
	var changes := [0]
	var page := _page(client, "me", keys, func(made: CanvasLayer) -> void:
		made.own_outfit = func() -> Dictionary: return {"hat": "daisy", "body": "tide", "leaf": "bud", "trail": "leaves", "rest_face": "rest_bean", "record": "rain_on_the_roof", "back": "sleep:1"}
		made.id_text = "friend-" + ME
		made.share_id = func() -> void: shared[0] += 1
		made.change_outfit = func() -> void: changes[0] += 1)
	await _settle()
	_check(page.state() == "ready" and _text(page, "ProfileName") == "Robin", "Your page shows your name")
	_check(page.find_child("ProfileLevel", true, false) != null and page.find_child("ProfileId", true, false) != null, "The level badge and the code show")
	for tile: String in ["Time", "Games", "Duels", "Solo", "Won", "Pollen", "Fruits", "FullJourney"]:
		_check(page.find_child("ProfileStat_" + tile, true, false) != null, "Your page has the %s tile" % tile)
	_check(_text(page.find_child("ProfileStat_Time", true, false), "Value") == "48 h 12 m" and _text(page.find_child("ProfileStat_Pollen", true, false), "Value") == "12,480", "Time and Pollen read as players read them")
	_check(_text(page.find_child("ProfileStat_FullJourney", true, false), "Value") == "since Mar 2026", "Full Journey shows the month")
	var rows := page.find_child("ProfileBest", true, false)
	rows = rows.find_child("ProfileBestRows", true, false)
	_check(rows != null and rows.get_child_count() == keys.size(), "One best time row per offered level")
	var shown_times: Array[String] = []
	for row: Node in rows.get_children(): shown_times.append(_text(row, "Time"))
	_check("1:42.3" in shown_times and "2:18.0" in shown_times and "–" in shown_times, "A time shows, and a level without one shows a dash: %s" % str(shown_times))
	_check(page.find_child("RecordPill", true, false) != null and page.find_child("ProfilePip", true, false).record_player_shown(), "The record pill and the record player show while a record is chosen")
	_check(page.find_child("ProfilePip", true, false)._rest_face == &"rest_bean", "The big pip rests in the face it wears")
	_check(page.find_child("ProfileChangeOutfit", true, false) == null and page.find_child("ProfileShare", true, false) != null, "Change outfit waits for the Outfit tab")
	page.find_child("ProfileShare", true, false).pressed.emit()
	_check(shared[0] == 1, "Share my id calls the flow")
	page.find_child("ProfileTab_outfit", true, false).pressed.emit()
	await _settle()
	for id: String in ["daisy", "tide", "bud", "leaves", "rest_bean", "rain_on_the_roof", "pack_sleep"]:
		_check(page.find_child("WardrobeCard_" + id, true, false) != null, "It is the Wardrobe's own card for %s, not an empty place" % id)
	_check(page.find_child("CardAction", true, false) == null, "A card on someone's profile has no Wear button")
	_check(page.find_child("ProfileOutfit", true, false).get_child_count() == 2, "Seven cards in two rows")
	_check(page.find_child("ProfileChangeOutfit", true, false) != null, "Change outfit shows on the Outfit tab")
	page.find_child("ProfileChangeOutfit", true, false).pressed.emit()
	_check(changes[0] == 1, "Change outfit calls the flow")
	page.own_outfit = func() -> Dictionary: return {"hat": "daisy"}
	page._render()
	await _settle()
	_check(page.find_child("ProfileEmpty_body", true, false) != null and page.find_child("WardrobeCard_daisy", true, false) != null and page.find_child("WardrobeCard_tide", true, false) == null, "A slot with nothing worn still has its place")
	var closed := [0]
	page.closed.connect(func() -> void: closed[0] += 1)
	BackLayers.close_top(page.get_parent())
	await _settle()
	_check(closed[0] == 1, "Back closes the page")
	# No level yet, no Pollen figure sent: the badge and the tiles go.
	replies["/v1/profile/me"] = {"ok": true, "data": _profile(true, {"level": null, "fruits_earned": null})}
	var plain_client := _client()
	page = _page(plain_client, "me", keys)
	await _settle()
	_check(page.find_child("ProfileLevel", true, false) == null, "The level badge stays hidden until there is a level")
	_check(page.find_child("ProfileStat_Fruits", true, false) == null and page.find_child("ProfileStat_Pollen", true, false) != null, "Fruits show only when the server sent them")
	page.close()
	# Someone else's page.
	var added := [0]
	var blocked := [0]
	var friend := _page(client, FRIEND, keys, func(made: CanvasLayer) -> void:
		made.name_for = func(given: String) -> String: return "Sunny" if given == "Finn" else given
		made.add_friend = func() -> String:
			added[0] += 1
			await process_frame
			return "" if added[0] == 2 else "Their friend list is full right now."
		made.block_player = func() -> String:
			blocked[0] += 1
			await process_frame
			return ""
		made.report_player = func() -> void: pass)
	await _settle()
	_check(_text(friend, "ProfileName") == "Sunny", "A friend shows under the name the player gave them")
	# A name reported from the open page goes quiet on it at once; your own page never changes.
	HiddenNames.reset("user://test-hidden-names-profile.json")
	HiddenNames.hide("Finn")
	friend.refresh_name()
	_check(_text(friend, "ProfileName") == PlayerCopy.PROFILE_NAME_FALLBACK and friend.shown_name().is_empty(), "A reported name is not shown: %s" % _text(friend, "ProfileName"))
	var own_page := _page(_client(), "me", keys)
	await _settle()
	var own_name := _text(own_page, "ProfileName")
	HiddenNames.hide(own_name)
	own_page.refresh_name()
	_check(not own_name.is_empty() and own_name != PlayerCopy.PROFILE_NAME_FALLBACK and _text(own_page, "ProfileName") == own_name, "Your own name stays: %s" % own_name)
	own_page.close()
	HiddenNames.clear()
	HiddenNames.reset()
	friend.refresh_name()
	for tile: String in ["Time", "Duels", "Won", "FullJourney"]:
		_check(friend.find_child("ProfileStat_" + tile, true, false) != null, "Someone else's page has the %s tile" % tile)
	for tile: String in ["Games", "Solo", "Pollen", "Fruits"]:
		_check(friend.find_child("ProfileStat_" + tile, true, false) == null, "And not the %s tile" % tile)
	_check(friend.find_child("ProfileShare", true, false) == null and friend.find_child("ProfileBlock", true, false) != null and friend.find_child("ProfileReport", true, false) != null, "Block and Report sit under it")
	var add: Button = friend.find_child("ProfileAddFriend", true, false)
	_check(add != null and friend.find_child("ProfileFriends", true, false) == null, "A player who is not a friend has Add friend")
	var said: Array = []
	friend.notice.connect(func(text: String, _news: bool) -> void: said.append(text))
	add.pressed.emit()
	add.pressed.emit()
	await _settle()
	_check(added[0] == 1 and said == ["Their friend list is full right now."] and friend.find_child("ProfileAddFriend", true, false) != null, "A refused Add friend says why through a toast and the button stays")
	said.clear()
	friend.find_child("ProfileAddFriend", true, false).pressed.emit()
	await _settle()
	_check(added[0] == 2 and friend.request_sent and said == [PlayerCopy.ROOM_ADD_FRIEND_SENT_PLAIN] and friend.find_child("ProfileRequestSent", true, false) != null and friend.find_child("ProfileAddFriend", true, false) == null, "Add friend sends once, and the button turns into Request sent")
	friend.is_friend = true
	friend._render()
	_check(friend.find_child("ProfileFriends", true, false) != null and friend.find_child("ProfileRequestSent", true, false) == null, "A friend reads Friends")
	friend.find_child("ProfileBlock", true, false).pressed.emit()
	await _settle()
	_check(blocked[0] == 0 and friend.find_child("BlockPopupCard", true, false) != null, "Block asks first")
	var modal: Control = friend.find_child("BlockPopupCard", true, false)
	var confirm: Button = _button(modal, PlayerCopy.PROFILE_BLOCK)
	confirm.pressed.emit()
	confirm.pressed.emit()
	await _settle()
	_check(blocked[0] == 1 and not is_instance_valid(friend), "Blocking sends once, and the page goes")
	await _settle()
	# A profile the server does not offer, and one that failed.
	var missing := _page(client, OTHER, keys)
	replies["/v1/profile/" + OTHER] = {"ok": false, "status": 404, "code": "profile_not_found"}
	await _settle()
	await missing._load(true)
	_check(missing.state() == "missing" and _text(missing, "ProfileNote") == PlayerCopy.PROFILE_MISSING and missing.find_child("ProfileRetry", true, false) == null and not _text(missing, "ProfileNote").contains("404"), "A profile that is not available is a gentle line, with no code")
	replies["/v1/profile/" + OTHER] = {"ok": false, "status": 500, "code": "server_error"}
	await missing._load(true)
	_check(missing.state() == "failed" and missing.find_child("ProfileRetry", true, false) != null, "A failed read offers Try again")
	replies["/v1/profile/" + OTHER] = {"ok": true, "data": _profile(false, {"display_name": "Quinn"})}
	missing.find_child("ProfileRetry", true, false).pressed.emit()
	await _settle()
	_check(missing.state() == "ready" and _text(missing, "ProfileName") == "Quinn", "Try again reads it again")
	missing.close()

## Your own overview with no server: it opens at once from what the phone keeps, has no error card, and keeps
## its own look when the read fails or there is no client at all. Someone else's refuses with a toast line.
func _offline_own() -> void:
	var keys: Array[String] = []
	keys.assign(Registry.offered_keys())
	var local := {"own": true, "name": "Robin", "level": 4, "pollen": 120, "best": {}, "outfit": {}, "record": "", "since": "", "favourite": ""}
	replies["/v1/profile/me"] = {"ok": false, "status": 500, "code": "server_error"}
	var failing := _page(_client(), "me", keys, func(page: CanvasLayer) -> void: page.local_profile = func() -> Dictionary: return local)
	await _settle()
	_check(failing.state() == "ready" and _text(failing, "ProfileName") == "Robin" and failing.find_child("ProfileRetry", true, false) == null and failing.find_child("ProfileNote", true, false) == null, "Your page stays on what the phone keeps when the read fails")
	_check(failing.find_child("ProfileLevel", true, false) != null and failing.find_child("ProfileStat_Pollen", true, false) != null, "With its level and Pollen")
	failing.close()
	replies["/v1/profile/me"] = {"ok": true, "data": _profile(true, {"display_name": null, "username": null})}
	var fresh := _page(_client(), "me", keys, func(page: CanvasLayer) -> void: page.local_profile = func() -> Dictionary: return local)
	await _settle()
	_check(fresh.state() == "ready" and _text(fresh, "ProfileName") == "Robin", "A player who never chose a name keeps the given one once the server answers: %s" % _text(fresh, "ProfileName"))
	fresh.close()
	var alone := _page(null, "me", keys, func(page: CanvasLayer) -> void: page.local_profile = func() -> Dictionary: return local)
	await _settle()
	_check(alone.state() == "ready" and _text(alone, "ProfileName") == "Robin", "Your page opens with no client at all")
	alone.close()
	var shown: Array[String] = []
	OfflineHold.say_default = func(text: String) -> void: shown.append(text)
	var flow := FriendsFlow.new(FlowHost.new(null))
	_check(not flow.profile_available() and shown == [PlayerCopy.PROFILE_UNAVAILABLE], "Someone else's overview with no profiles on says so")
	OfflineHold.say_default = Callable()

## Opening your own overview sends no burst: Friends under it (overview_host) reads and polls nothing, and the page's
## one profile read is kept, so opening it again sends none. A Friends page opened the usual way does read, as the control.
func _own_overview_requests() -> void:
	var keys: Array[String] = []
	keys.assign(Registry.offered_keys())
	replies = {"/v1/profile/me": {"ok": true, "data": _profile(true)}}
	var local := {"own": true, "name": "Robin", "level": 4, "pollen": 120, "best": {}, "outfit": {}, "record": "", "since": "", "favourite": ""}
	var sent: Array = []
	var friends := FriendsClient.new(api, _identity, func(method: int, path: String, _body: Dictionary) -> Dictionary:
		sent.append("%d %s" % [method, path])
		return {"ok": false, "status": 429, "code": "rate_limited", "retry_after_ms": 60000})
	var inbox := _Inbox.new(sent)
	var control := FriendsScreen.new()
	control.client = friends
	control.event_client = inbox
	control.nickname_store = Nicknames.new("user://own-overview-nicks-%d.json" % Time.get_ticks_usec())
	root.add_child(control)
	await _settle()
	_check(sent.size() >= 1, "A Friends page opened the usual way reads the list")
	control.queue_free()
	sent.clear()
	var host := FriendsScreen.new()
	host.overview_host = true
	host.client = friends
	host.event_client = inbox
	host.nickname_store = Nicknames.new("user://own-overview-nicks-%d.json" % Time.get_ticks_usec())
	root.add_child(host)
	await _settle()
	host.hosting_hint()
	await _settle()
	_check(sent.is_empty(), "Friends under your own overview sends no request: %s" % str(sent))
	calls.clear()
	var client := _client()
	for _i: int in 3:
		var page := _page(client, "me", keys, func(p: CanvasLayer) -> void: p.local_profile = func() -> Dictionary: return local)
		await _settle()
		_check(page.state() == "ready", "Your overview is up from what the phone keeps")
		page.close()
	_check(calls == ["/v1/profile/me"], "Opening your overview three times sends one profile read in all: %s" % str(calls))
	host.queue_free()

class _Inbox extends RefCounted:
	var busy := false
	var sent: Array
	func _init(into: Array) -> void: sent = into
	func inbox() -> Dictionary:
		sent.append("inbox")
		return {"ok": false}
	func hosting_preferences() -> Dictionary: return {}

func _button(node: Node, words: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if (child as Button).text == words: return child
	return null

# The capability and the request headers ------------------------------------------------------------------

## A leaderboard pair row's pips: buttons only when the caller hands an opener, each calling it with its slot, and the screen
## hands one only for a listed row that shows both names, while the server takes the ref.
func _leaderboard_pips() -> void:
	var row := {"rank": 1, "entry_id": "a".repeat(32), "ticks": 3000, "names": ["Ada", "Bo"], "gold_leaf": false, "looks": []}
	_board_taps(row)
	var plain: Control = LeaderboardRows.ranked(row, false, false, [])
	_check(plain.find_child("LeaderboardPip0", true, false) == null, "No opener: the pips are only pips")
	plain.free()
	var opened: Array = []
	var line: Control = LeaderboardRows.ranked(row, false, false, [LeaderboardRows.watch_cell(func() -> void: pass, false)], func(slot: int) -> void: opened.append(slot))
	for slot: int in [1, 0]: (line.find_child("LeaderboardPip%d" % slot, true, false) as Button).pressed.emit()
	_check(opened == [1, 0], "Each pip opens its own slot")
	_check(line.find_child("LeaderboardWatch", true, false) != null, "Watch stays beside the pips")
	line.free()
	var screen := LeaderboardScreen.new()
	var seen: Array = []
	var on := [false]
	_check(not screen._pip_opener("relay-isles@3", row).is_valid(), "No opener until the flow hands one over")
	screen.view_player = func(board: String, shown: Dictionary, slot: int) -> void: seen.append([board, shown.entry_id, slot])
	var opener: Callable = screen._pip_opener("relay-isles@3", row)
	_check(opener.is_valid(), "An opener once the flow hands one over")
	opener.call(1)
	_check(seen == [["relay-isles@3", "a".repeat(32), 1]], "The opener hands the board, the row and the slot to the flow")
	_check(screen._pip_opener("relay-isles@3", {"entry_id": "a".repeat(32), "names": null}).is_valid() and screen._pip_opener("relay-isles@3", {"entry_id": "a".repeat(32), "names": ["Ada", "Bo"], "pending": true}).is_valid(), "Hidden names and waiting runs get one too: the flow says why they cannot open")
	screen.free()

## A tap on a row's pip or name reaches the opener with that player's slot; the flow's ref for the slot, and the toast
## when there is none.
func _board_taps(row: Dictionary) -> void:
	var opened: Array = []
	var line: Control = LeaderboardRows.ranked(row, false, false, [], func(slot: int) -> void: opened.append(slot))
	(line.find_child("LeaderboardName", true, false) as Button).pressed.emit()
	_check(opened.size() == 1 and opened[0] in [0, 1], "The name is a button that opens a player")
	line.free()
	var plain: Control = LeaderboardRows.ranked(row, false, false, [])
	_check(plain.find_child("LeaderboardName", true, false) == null, "No opener: the name is only text")
	plain.free()
	var font := ThemeDB.fallback_font
	var first := font.get_string_size("Ada", HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	var through := font.get_string_size(PlayerCopy.LEADERBOARD_NAMES % ["Ada", ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	_check(LeaderboardRows.name_slot(["Ada", "Bo"], font, 21, 1.0) == 0 and LeaderboardRows.name_slot(["Ada", "Bo"], font, 21, first - 1.0) == 0, "A tap on the first name picks slot 0")
	_check(LeaderboardRows.name_slot(["Ada", "Bo"], font, 21, through + 1.0) == 1 and LeaderboardRows.name_slot(["Ada", "Bo"], font, 21, through + 100.0) == 1, "A tap on the second name picks slot 1")
	_check(LeaderboardRows.name_slot(null, font, 21, 500.0) == 0, "Hidden names have one slot to ask for")
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	var flow := FriendsFlow.new(FlowHost.new(session))
	var key := "relay-isles@3"
	var id := "a".repeat(32)
	_check(flow.board_player_ref(key, row, 1) == "board:%s:%s:1" % [key, id], "A listed row's player is its board ref")
	_check(flow.board_player_ref(key, {"entry_id": id, "names": null}, 0).is_empty(), "A row that hides its names has no ref")
	_check(flow.board_player_ref(key, {"entry_id": "", "names": ["Ada", "Bo"]}, 0).is_empty(), "Nor a row with no entry id")
	_check(flow.board_player_ref(key, {"entry_id": id, "names": ["Ada", "Bo"], "pending": true}, 0) == "me" and flow.board_player_ref(key, {"entry_id": id, "names": ["Ada", "Bo"], "pending": true}, 1).is_empty(), "A waiting run's first pip is you, its partner has no ref yet")
	_check(flow.board_player_ref(key, {"entry_id": id, "names": ["Ada", "Bo"], "pending": true, "seat": 1}, 1) == "me" and flow.board_player_ref(key, {"entry_id": id, "names": ["Ada", "Bo"], "pending": true, "seat": 1}, 0).is_empty(), "and the second pip for who joined as a guest")
	var mine: String = load("res://services/display_names.gd").shared().own_shown("https://test.invalid", "MMMMMMMMMMMMMMMMMMMMMM")
	_check(flow.board_player_ref(key, {"entry_id": id, "names": ["Ada", mine]}, 1) == "me" and flow.board_player_ref(key, {"entry_id": id, "names": ["Ada", mine]}, 0) == "board:%s:%s:0" % [key, id], "The name that is yours opens your own overview, the other one theirs")
	_check(flow.board_player_ref(key, {"entry_id": id, "names": [mine, mine]}, 0).begins_with("board:"), "Two alike names are neither taken for you")
	var shown: Array = []
	OfflineHold.say_default = func(text: String) -> void: shown.append(text)
	_check(flow.show_board_player(flow, key, {"entry_id": id, "names": null}, 0) == null and shown == [PlayerCopy.REFUSED_UNAVAILABLE], "A row without a ref toasts")
	shown.clear()
	_check(flow.show_board_player(flow, key, row, 0) == null and shown == [PlayerCopy.PROFILE_UNAVAILABLE], "A server without profile refs toasts")
	OfflineHold.say_default = Callable()
	flow.host.free()
	flow.free()

# How their pip talks -------------------------------------------------------------------------------

## A finger down and up on the middle of `control`.
func _touch(control: Control) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		root.push_input(event, true)

## Your own pill asks Elder's question and keeps a pick once; anybody else's is a label that opens nothing and writes
## nothing; with no word from the server there is no pill; and every level's best time can be reached.
func _talk() -> void:
	OS.set_environment(ChapterIndex.STORY_ENV, "1")
	var folder: String = TalkScript.folder
	TalkScript.folder = "user://profile-talk-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(TalkScript.folder)
	var words := TalkScript.path(FirstWardrobe.KEY)
	var file := FileAccess.open(words, FileAccess.WRITE)
	file.store_string(JSON.stringify(FirstWardrobeSuite.stand_in()))
	file.close()
	_check(ProfileClient.clean(_profile(false, {"personality": "calm"})).personality == "calm", "A listed personality is read")
	for value: Variant in ["sleepy", 4, null]:
		_check(not ProfileClient.clean(_profile(false, {"personality": value})).has("personality"), "Anything else is left out: %s" % [value])
	_check(not ProfileClient.clean(_profile(false)).has("personality"), "and so is none at all")
	var keys: Array[String] = []
	keys.assign(Registry.offered_keys())
	var keeper := Keeper.new()
	# Your own page.
	var own := _page(null, "me", keys, func(made: CanvasLayer) -> void:
		made.local_profile = func() -> Dictionary: return ProfileClient.clean(_profile(true))
		made.talk_now = func() -> String: return Personality.own(keeper.settings)
		made.pick_talk = func(mood: String) -> bool: return Personality.save(keeper, mood))
	await _settle()
	var pick := own.find_child("ProfileTalkPick", true, false) as Button
	_check(pick != null and pick.accessibility_name == PlayerCopy.PROFILE_TALKS % "Calm", "Your pill says how your pip talks")
	_check(own.find_child("TalkCard", true, false) == null, "Nothing is asked until it is tapped")
	_touch(pick)
	await _settle()
	var card := own.find_child("TalkCard", true, false) as Control
	_check(card != null and card.find_child("WardrobeGuide", true, false).visible and card.find_child("Answer_calm", true, false).picked, "A tap asks Elder's question with yours ringed")
	if card != null:
		(card.find_child("Answer_grumbly", true, false) as Button).pressed.emit()
		await _settle()
		_check(keeper.writes == 1 and keeper.settings.personality == "grumbly" and card.find_child("Answer_grumbly", true, false).picked, "A pick is saved once and ringed")
		_check((own.find_child("ProfileTalkPick", true, false) as Button).accessibility_name == PlayerCopy.PROFILE_TALKS % "Grumbly", "and the pill follows")
		BackLayers.close_top(own.get_parent())
		await _settle()
		_check(own.find_child("TalkCard", true, false) == null and own.find_child("ProfileBack", true, false) != null, "Back closes the card, not the page")
	own.close()
	await _settle()
	# A friend, a stranger in a duel and a top 10 player, opened as the app opens them.
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	session.capabilities = {"profiles_version": 1.0, "profile_refs_version": 1.0}
	var flow := FriendsFlow.new(FlowHost.new(session))
	# The real client is made from the real api; this suite answers from its own.
	flow._profile_client = _client()
	for ref: String in [FRIEND, SEAT, "board:relay-isles@3:" + "a".repeat(32) + ":1"]:
		var page: CanvasLayer = flow._profile_for(ref, false, {})
		if not _check(page != null, "The page opens for " + ref): continue
		_check(not page.pick_talk.is_valid() and not page.talk_now.is_valid(), "It is handed no way to read or write your setting")
		replies["/v1/profile/" + ref] = {"ok": true, "data": _profile(false, {"personality": "curious"})}
		page.client = _client()
		root.add_child(page)
		await _settle()
		var pill := page.find_child("ProfileTalk", true, false) as Control
		if _check(pill != null and page.find_child("ProfileTalkPick", true, false) == null and pill.find_children("*", "BaseButton", true, false).is_empty(), "Theirs is a label, not a button"):
			_touch(pill)
			await _settle()
			_check(page.find_child("TalkCard", true, false) == null and flow.host.saves.data.settings.is_empty() and keeper.writes == 1, "A tap on it opens nothing and changes nothing")
		page.close()
		await _settle()
		# Unknown: no pill, never a guess.
		replies["/v1/profile/" + ref] = {"ok": true, "data": _profile(false)}
		page = _page(_client(), ref, keys)
		await _settle()
		_check(page.state() == "ready" and page.find_child("ProfileTalk", true, false) == null, "No word from the server, no pill")
		page.close()
		await _settle()
	flow.host.free()
	flow.free()
	# Every level listed, several times over: the list scrolls inside the page.
	var many: Array[String] = []
	for _round in 3: many.append_array(keys)
	var full := _page(null, "me", many, func(made: CanvasLayer) -> void:
		made.local_profile = func() -> Dictionary: return ProfileClient.clean(_profile(true)))
	await _settle()
	var tabs := full.find_child("ProfileTabs", true, false) as Control
	var scroll := full.find_child("ProfileBestScroll", true, false) as ScrollContainer
	_check(tabs.get_global_rect().end.y <= root.get_visible_rect().size.y, "The tabs stay on screen: %s" % [tabs.get_global_rect()])
	_check(scroll.get_child(0).size.y > scroll.size.y and scroll.get_global_rect().end.y <= tabs.get_global_rect().position.y, "The best times scroll above them")
	full.close()
	await _settle()
	DirAccess.remove_absolute(words)
	DirAccess.remove_absolute(TalkScript.folder)
	TalkScript.folder = folder
	OS.set_environment(ChapterIndex.STORY_ENV, "")

func _capability() -> void:
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	for item: Array in [[{}, false], [{"profiles_version": 1.0}, true], [{"profiles_version": 2.0}, false], [{"profiles_version": true}, false], [{"duels_version": 1.0}, false]]:
		session.capabilities = item[0]
		_check(session.profiles_supported() == item[1], "Capability %s: profiles %s" % [item[0], item[1]])
	for item: Array in [[{}, false], [{"profile_refs_version": 1.0}, true], [{"profile_refs_version": 2.0}, false], [{"profile_refs_version": true}, false], [{"profiles_version": 1.0}, false]]:
		session.capabilities = item[0]
		_check(session.profile_refs_supported() == item[1], "Capability %s: profile refs %s" % [item[0], item[1]])
	session.capabilities = {}
	var board_ref := "board:relay-isles@3:" + "a".repeat(32) + ":"
	_check(ProfileClient.valid_ref(board_ref + "0") and ProfileClient.valid_ref(board_ref + "1"), "A board ref with slot 0 or 1 is a profile ref")
	_check(not ProfileClient.valid_ref(board_ref + "2") and not ProfileClient.valid_ref("board:relay-isles@3:short:0") and not ProfileClient.valid_ref("board:Bad@3:" + "a".repeat(32) + ":0"), "Another slot, entry or board is not")
	# With the capability absent the flow opens nothing: no page, no client.
	var flow := FriendsFlow.new(FlowHost.new(session))
	_check(not flow.profiles_on(), "No profiles capability: the flow says off")
	flow.open_profile("me")
	_check(flow._profile_page == null and flow._profile_client == null, "And opens nothing")
	session.capabilities = {"profiles_version": 1.0}
	_check(flow.profiles_on(), "The capability turns it on")
	# Requests and leaderboard players need profile_refs_version too: on profiles alone nothing opens or shows.
	_check(not flow.profile_refs_on() and flow.show_board_player(flow, "relay-isles@3", {"entry_id": "a".repeat(32), "names": ["Ada", "Bo"]}, 0) == null, "Profiles alone: no leaderboard player opens")
	session.capabilities = {"profiles_version": 1.0, "profile_refs_version": 1.0}
	_check(flow.profile_refs_on(), "Profile refs on with both")
	session.capabilities = {"profile_refs_version": 1.0}
	_check(not flow.profile_refs_on(), "Profile refs without profiles stay off")
	_leaderboard_pips()
	# A room's other member (a room hub row, a shared replays header, Match found): their role in the room, none for a room of one.
	session.capabilities = {"profiles_version": 1.0}
	var me := "MMMMMMMMMMMMMMMMMMMMMM"
	var other := "OOOOOOOOOOOOOOOOOOOOOO"
	var room_id := "R".repeat(22)
	_check(flow.room_partner_ref(room_id, me, other) == "room:%s:guest" % room_id, "As host, the partner is the room's guest")
	_check(flow.room_partner_ref(room_id, other, me) == "room:%s:host" % room_id, "As guest, the partner is the room's host")
	_check(flow.room_partner_ref(room_id, me, "").is_empty() and flow.room_partner_ref(room_id, other, "XXXXXXXXXXXXXXXXXXXXXX").is_empty(), "No partner yet, or not a member: nothing opens")
	session.capabilities = {}
	_check(flow.room_partner_ref(room_id, me, other).is_empty() and flow.show_room_partner(flow, room_id, me, other) == null, "No room partner opens while profiles are off")
	flow.host.free()
	flow.free()
	var friends := RoomsApi.capability_headers(HTTPClient.METHOD_GET, "/v1/friends")
	_check(RoomsApi.OUTFITS_HEADER in friends, "The friends list asks for each friend's outfit")
	_check(RoomsApi.OUTFITS_HEADER == "X-AfterYou-Outfits: 1", "The header is the one the server reads")

	for path: String in ["/v2/capabilities", "/v1/pollen", "/v1/profile/me", "/v1/safety/blocks"]:
		_check(not RoomsApi.OUTFITS_HEADER in RoomsApi.capability_headers(HTTPClient.METHOD_GET, path), "No other read asks for outfits: " + path)
	_check(not RoomsApi.OUTFITS_HEADER in RoomsApi.capability_headers(HTTPClient.METHOD_POST, "/v1/friends"), "A friends write does not")
