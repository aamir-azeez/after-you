extends SceneTree
## Names the player reported as a bad name (services/hidden_names.gd): kept by lowercase name in one file, and every
## screen that takes another player's name leaves them out: DisplayNames and Usernames valid_remote (friends rows, room
## and queue partners), a name kept before the report, a public duel's seat label, a duel room's partner label and a
## leaderboard row's pair.
const HiddenNames = preload("res://services/hidden_names.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Usernames = preload("res://services/usernames.gd")
const DuelModel = preload("res://services/duel_model.gd")
const LeaderboardRows = preload("res://presentation/leaderboard_rows.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

# Synthetic ids only.
const BASE := "https://example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const MAYA := "bbbbbbbbbbbbbbbbbbbbbb"
const SAM := "cccccccccccccccccccccc"
const FILE := "user://test-hidden-names.json"
const NAMES := "user://test-hidden-names-store.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	HiddenNames.reset(FILE)
	HiddenNames.clear()
	HiddenNames.reset(FILE)
	_check(not HiddenNames.has("Maple.Leaf") and HiddenNames.shown("Maple.Leaf", "x") == "Maple.Leaf", "Nothing is hidden at first")
	HiddenNames.hide("Maple.Leaf")
	_check(HiddenNames.has("maple.leaf") and HiddenNames.has(" MAPLE.LEAF ") and not HiddenNames.has("Maple") and not HiddenNames.has(null) and not HiddenNames.has(""), "A hidden name matches in any case and only whole")
	_check(HiddenNames.shown("Maple.Leaf", "A player") == "A player" and HiddenNames.shown("Sam", "A player") == "Sam", "A hidden name shows the fallback")
	HiddenNames.hide("")
	HiddenNames.reset(FILE)
	_check(HiddenNames.has("Maple.Leaf"), "It survives a restart")
	for index: int in HiddenNames.MAX_HIDDEN + 5: HiddenNames.hide("name%d" % index)
	HiddenNames.reset(FILE)
	_check(not HiddenNames.has("Maple.Leaf") and not HiddenNames.has("name0") and HiddenNames.has("name54"), "The oldest are forgotten past the cap")

	HiddenNames.clear()
	HiddenNames.reset(FILE)
	HiddenNames.hide("Maple.Leaf")
	HiddenNames.hide("Sam")
	_check(not DisplayNames.valid_remote("Sam") and DisplayNames.valid_remote("Kite"), "A hidden display name is not taken from the server")
	_check(not Usernames.valid_remote("Maple.Leaf") and Usernames.valid_remote("Kite.Pip"), "A hidden username is not taken from the server")
	_check(DisplayNames.valid_own("Sam") and Usernames.valid_own("Maple.Leaf"), "The player's own name is never hidden by a report of the same name")
	var store: RefCounted = DisplayNames.new(NAMES)
	HiddenNames.clear()
	HiddenNames.reset(FILE)
	store.take_friends_page(BASE, ME, {"display_name": "Kite", "friends": [
		{"player_id": MAYA, "request_id": MAYA, "status": "accepted", "online": false, "expires_after_seconds": 0, "join_available": false, "display_name": "Sam", "username": null}]})
	_check(store.chosen(BASE, ME, MAYA) == "Sam", "A friend's name is kept")
	HiddenNames.hide("sam")
	_check(store.chosen(BASE, ME, MAYA).is_empty() and store.shown(BASE, ME, MAYA) == DisplayNames.anonymous_name(MAYA), "A name kept before the report goes quiet: the anonymous name shows")
	store.take_friends_page(BASE, ME, {"display_name": "Kite", "friends": [
		{"player_id": SAM, "request_id": SAM, "status": "accepted", "online": false, "expires_after_seconds": 0, "join_available": false, "display_name": "Sam", "username": null}]})
	_check(store.chosen(BASE, ME, SAM).is_empty(), "A hidden name on the next friends page is not kept")

	var view := {"public": {"posted_ms": 1}, "sides": [{"members": [null, null], "seats": [{"you": false, "label": "Sam"}, {"you": false, "label": "Kite"}], "you": false}], "mine": 0}
	var no_names := func(_id: Variant) -> String: return ""
	_check(DuelModel.seat_name(view, 0, 0, no_names) == PlayerCopy.PUBLIC_A_PLAYER and DuelModel.seat_name(view, 0, 1, no_names) == "Kite", "A hidden stranger's seat reads A player")

	# A board row: the reported name alone goes quiet, the row keeps what the server sent, and your own name stays.
	var row := {"names": ["Sam", "Kite"]}
	_check(LeaderboardRows.pair_title(row) == PlayerCopy.LEADERBOARD_NAMES % [PlayerCopy.PUBLIC_A_PLAYER, "Kite"] and row.names == ["Sam", "Kite"], "A hidden name on a board reads A player: %s" % LeaderboardRows.pair_title(row))
	HiddenNames.hide("Kite")
	_check(LeaderboardRows.shown_names(row).is_empty() and LeaderboardRows.pair_title(row) == PlayerCopy.LEADERBOARD_A_PAIR, "Both hidden read A pair")
	store.adopt(BASE, ME, "Sam")
	store.scope_source = func() -> Dictionary: return {"server": BASE, "owner": ME}
	DisplayNames.use_shared(store)
	_check(store.own_current() == "Sam" and LeaderboardRows.shown_names(row) == ["Sam", PlayerCopy.PUBLIC_A_PLAYER], "The player's own name stays on their row: %s" % [LeaderboardRows.shown_names(row)])
	DisplayNames.use_shared(null)

	HiddenNames.clear()
	HiddenNames.reset(FILE)
	for path: String in [NAMES, FILE]:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU HIDDEN NAMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
