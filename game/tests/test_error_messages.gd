extends SceneTree
## One shared map turns a server refusal into the player's line, with the wait for a 429 and a flag
## for whether trying again can help (RoomsApi.error_message, retry_helps, PlayerCopy.ERR_LINES).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LeaderboardClient = preload("res://services/leaderboard_client.gd")
const DisplayNames = preload("res://services/display_names.gd")
const DisplayNameClient = preload("res://services/display_name_client.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
var checks := 0
var failures := 0

class ScriptedApi extends "res://services/rooms_api.gd":
	var reply: Array = []
	func _send(_method: int, _path: String, _headers: PackedStringArray, _body: String) -> Array:
		return reply
	func _send_raw(_method: int, _path: String, _headers: PackedStringArray, _body: PackedByteArray) -> Array:
		return reply

func _initialize() -> void:
	_run.call_deferred()

static func _answer(status: int, code: String, headers: PackedStringArray = PackedStringArray(), extra: Dictionary = {}) -> Array:
	var error := {"code": code}
	error.merge(extra)
	return [HTTPRequest.RESULT_SUCCESS, status, headers, JSON.stringify({"error": error}).to_utf8_buffer()]

func _run() -> void:
	var api := ScriptedApi.new()
	api.base_url = "https://synthetic.invalid"
	root.add_child(api)
	# A sample of each area says its own reason, and none of them falls to the general line.
	for pair: Array in [["friend_list_full", 409], ["friend_request_changed", 409], ["friend_subscription_limit", 409],
			["room_member_left", 409], ["hard_run_over", 409], ["history_offload_active", 409], ["incomplete_first_turn", 422],
			["opponent_busy", 409], ["block_list_full", 409], ["party_friends_only", 403], ["duels_disabled", 503],
			["provider_deletion_pending", 503], ["deletion_in_progress", 503], ["deletion_not_ready", 409],
			["room_partner_required", 409], ["invalid_safety_request", 400], ["usernames_disabled", 503], ["room_finished", 409],
			["challenge_withdrawn", 409], ["challenge_declined", 409], ["challenge_decided", 409], ["challenge_unfinished", 409], ["challenge_running", 409], ["challenge_expired", 409], ["challenge_pair_gone", 409],
			["party_invite_gone", 409], ["party_full", 409], ["give_up_capped", 409], ["duel_not_yours", 403], ["energy_unavailable", 503], ["duels_busy", 503],
			["hard_run_complete", 409], ["hard_not_your_turn", 409], ["hard_run_retry", 409], ["recording_context_mismatch", 409],
			["turn_must_finish", 409], ["turn_already_seen", 409], ["unsupported_chapter", 422], ["unsupported_catalog", 422]]:
		var answer: Dictionary = await _ask(api, _answer(pair[1], pair[0]))
		_check(answer.error == str(PlayerCopy.ERR_LINES[pair[0]]) and answer.error != PlayerCopy.ERR_UNKNOWN, "%s says its own line" % pair[0])
	# A 429 says how long to wait: the Retry-After header, or the body's own seconds.
	var waited: Dictionary = await _ask(api, _answer(429, "rate_limited", PackedStringArray(["Retry-After: 180"])))
	_check(waited.error == PlayerCopy.ERR_SLOW_DOWN + " " + PlayerCopy.ERR_WAIT_MINUTES % 3 and waited.retry_after_ms == 180000, "a busy tap names the wait in minutes")
	var limited: Dictionary = await _ask(api, _answer(429, "username_limited", PackedStringArray(["Retry-After: 60"]), {"retry_after_seconds": 7200}))
	_check(limited.error.ends_with(PlayerCopy.ERR_WAIT_HOURS % 2) and limited.retry_after_ms == 7200000, "the body's seconds win and read in hours")
	var report: Dictionary = await _ask(api, _answer(429, "report_rate_limited", PackedStringArray(["Retry-After: 30"])))
	_check(report.error.contains("wasn't sent") and report.error.ends_with(PlayerCopy.ERR_WAIT_SECONDS), "a report limit says the report was not sent")
	var photo: Dictionary = await _ask(api, _answer(429, "history_rate_limited", PackedStringArray(["Retry-After: 60"])))
	_check(photo.error.begins_with(PlayerCopy.ERR_SLOW_DOWN) and photo.error.ends_with(PlayerCopy.ERR_WAIT_MINUTE), "any other rate limit code gets the wait line")
	_check(PlayerCopy.wait_line(0) == PlayerCopy.ERR_WAIT_SOON and PlayerCopy.wait_line(100 * 60000) == PlayerCopy.ERR_WAIT_HOURS % 2, "no wait reads soft, a long one reads in hours")
	# A reply that is not JSON: busy for a 429 or an outage page, unreached only when nothing came back.
	var page := PackedByteArray("<html>busy</html>".to_utf8_buffer())
	var html429: Dictionary = await _ask(api, [HTTPRequest.RESULT_SUCCESS, 429, PackedStringArray(["Retry-After: 120"]), page])
	_check(html429.error == PlayerCopy.ERR_SLOW_DOWN + " " + PlayerCopy.ERR_WAIT_MINUTES % 2, "a page 429 reads as a wait")
	var html503: Dictionary = await _ask(api, [HTTPRequest.RESULT_SUCCESS, 503, PackedStringArray(), page])
	_check(html503.error == PlayerCopy.ERR_SERVER_BUSY, "a page 503 says the server is busy")
	var none: Dictionary = await _ask(api, [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()])
	_check(none.error == PlayerCopy.ERR_UNREACHED, "no answer says it did not reach the server")
	var odd: Dictionary = await _ask(api, _answer(500, "something_new"))
	_check(odd.error == PlayerCopy.ERR_UNKNOWN, "an unknown code gets the general line")
	# A room this build cannot join says to update, and asking again never helps; a refused send keeps the rehearsal.
	for code: String in PlayerCopy.ERR_NEEDS_UPDATE:
		_check(RoomsApi.error_message(code, HTTPClient.METHOD_POST, "/v2/rooms/join", 422) == PlayerCopy.JOIN_NEEDS_UPDATE and not RoomsApi.retry_helps(code, 422), "%s tells the joiner to update" % code)
	_check(RoomsApi.error_message("unsupported_chapter", HTTPClient.METHOD_POST, "/v2/rooms/join", 422) == PlayerCopy.ROOM_BEFORE_UPDATE, "a room on a dropped level says to host a new room, not to update")
	_check(PlayerCopy.ERR_LINES["hard_not_your_turn"] == PlayerCopy.HARD_RESET_REFUSED, "a refused hard reset says the room moved on")
	for code: String in ["hard_run_retry", "recording_context_mismatch", "turn_must_finish", "turn_already_seen"]:
		_check(PlayerCopy.ERR_LINES[code].ends_with(PlayerCopy.ROOM_TURN_KEPT) and not RoomsApi.retry_helps(code, 409), "%s keeps the rehearsal and is not retried" % code)
	_check(PlayerCopy.TURN_PHONE_NEEDS_UPDATE.ends_with(PlayerCopy.ROOM_TURN_KEPT), "a sender on an old phone keeps the rehearsal")
	# The turn sending lines say what happened in plain words.
	for line: String in [PlayerCopy.RELAY_PREVIEW_53416F9C53E3, PlayerCopy.SHARED_TURN_HELD_HINT, PlayerCopy.RELAY_ROOM_COORDINATOR_98C0DD025DA0, PlayerCopy.RELAY_ROOM_COORDINATOR_F33051125010,
			PlayerCopy.RELAY_ROOM_COORDINATOR_97B931D8DEE0, PlayerCopy.RELAY_ROOM_COORDINATOR_073A691CD782, PlayerCopy.MAIN_A776CD47C8D9, PlayerCopy.MAIN_21155817127A]:
		_check(not line.to_lower().contains("receipt") and not line.to_lower().contains("submission") and not line.to_lower().contains("identity") and not line.to_lower().contains("verification"), "no jargon in: " + line)
	_check(not PlayerCopy.RELAY_ROOM_COORDINATOR_97B931D8DEE0.contains("newer"), "an unreadable turn does not claim a newer version")
	var portal: Dictionary = await _ask(api, [HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), page])
	_check(portal.error == PlayerCopy.ERR_PUBLIC_WIFI, "a sign-in page answered with 200 points at public Wi-Fi")
	var off: Dictionary = await _ask(api, _answer(503, "some_new_feature_disabled"))
	_check(off.error == PlayerCopy.ERR_FEATURE_OFF and not off.retry_helps, "a switched-off feature without its own line says so")
	# Whether trying again can help.
	_check(not RoomsApi.retry_helps("friend_list_full", 409) and not RoomsApi.retry_helps("room_member_left", 409), "a refusal is not offered a retry")
	_check(not RoomsApi.retry_helps("usernames_disabled", 503), "a switched-off feature is not offered a retry")
	_check(RoomsApi.retry_helps("rate_limited", 429) and RoomsApi.retry_helps("connection_interrupted", 0) and RoomsApi.retry_helps("service_unavailable", 503), "a wait, no answer and an outage are")
	_check(RoomsApi.retry_helps("request_busy", 409) and RoomsApi.retry_helps("history_offload_active", 409), "a busy tap and a tidy-up are")
	_check(waited.retry_helps and not (await _ask(api, _answer(409, "friend_list_full"))).retry_helps, "the flag rides on the result")
	# A result built from a bare code (a transport or fake) gets its line and flag made here.
	_check(RoomsApi.result_line({"code": "friend_list_full"}) == PlayerCopy.ERR_LINES.friend_list_full and not RoomsApi.result_retry_helps({"code": "friend_list_full", "status": 409}), "a bare code result is mapped")
	await _round_two(api)
	api.queue_free()
	print("Error messages: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Leaderboard report and sync, public pause, display name limits, unknown friend code, join cooldown and sign in lines.
func _round_two(api: ScriptedApi) -> void:
	var gone: Dictionary = await _ask(api, _answer(404, "entry_not_found"))
	_check(gone.error == PlayerCopy.ERR_LINES.entry_not_found and not gone.error.contains("Try again") and not gone.retry_helps, "a removed entry says it is gone")
	_check((await _ask(api, _answer(403, "public_paused"))).error == PlayerCopy.PUBLIC_PAUSED, "a paused player gets the PUBLIC_PAUSED line from the shared map")
	_check(PlayerCopy.PUBLIC_PAUSED == "You're paused from public games for now. Games with friends still work.", "The paused line says games with friends still work")
	_check(RoomsApi.error_message("friend_unavailable", HTTPClient.METHOD_POST, "/v1/friends/request") == PlayerCopy.FRIEND_CODE_UNKNOWN, "an unknown friend code says to check the code")
	_check(RoomsApi.error_message("friend_unavailable", HTTPClient.METHOD_POST, "/v1/friends/accept") == PlayerCopy.ERR_LINES.friend_unavailable, "a friend gone elsewhere keeps its own line")
	_check(PlayerCopy.ERR_LINES.friend_not_joinable.contains("isn't open any more"), "an unjoinable room says it is not open")
	_check(RoomsApi.error_message("display_name_limited", HTTPClient.METHOD_PUT, "/v1/profile/name", 429, 7200000).ends_with(PlayerCopy.ERR_WAIT_HOURS % 2) and not PlayerCopy.DISPLAY_NAME_ERRORS.display_name_limited.contains("tomorrow"), "a name limit uses the wait, not tomorrow")
	# The leaderboard client: a refused report carries its line, and a name choice it gives up on says why.
	var board := LeaderboardClient.new(api, "owner-1", "user://test-error-choice.json")
	var report: Dictionary = {}
	api.reply = _answer(404, "entry_not_found")
	report = await board.report("fastest@1", "a".repeat(32))
	_check(not report.ok and report.error == PlayerCopy.ERR_LINES.entry_not_found and not report.retry_helps, "a report on a removed entry carries the gone line")
	api.reply = _answer(500, "boom")
	_check((await board.report("fastest@1", "a".repeat(32))).retry_helps, "an outage on a report may be retried")
	var lines: Array = []
	board.sync_gave_up.connect(func(line: String) -> void: lines.append(line))
	board._choice = {"show": true, "pending": true, "synced": false}
	api.reply = _answer(429, "rate_limited", PackedStringArray(["Retry-After: 1"]))
	for _i in range(LeaderboardClient.MAX_RESENDS + 1):
		await board._sync_once()
	_check(lines.size() == 1 and lines[0].begins_with(PlayerCopy.ERR_SLOW_DOWN), "a name choice that stays rate limited says so after its resends")
	# The display name client: a rate limit ends the send as not saved, with the wait line.
	var names := DisplayNames.new("user://test-error-names.json")
	var transport := func(_method: int, _path: String, _body: Dictionary) -> Dictionary:
		return {"ok": false, "status": 429, "code": "rate_limited", "retry_after_ms": 120000}
	var name_client := DisplayNameClient.new(api, func() -> Dictionary: return {"server": "srv", "owner": "abcdefghij0123456789AB"}, transport, names)
	names.set_enabled("srv", "abcdefghij0123456789AB", true)
	names.choose("srv", "abcdefghij0123456789AB", "typed", "Robin")
	var sent: Dictionary = await name_client.send(1000)
	_check(sent.get("done", false) and not sent.ok and names.own("srv", "abcdefghij0123456789AB").state == DisplayNames.REFUSED and str(sent.get("text", "")).ends_with(PlayerCopy.ERR_WAIT_MINUTES % 2), "a rate limited name is not left as Not sent yet")

func _ask(api: ScriptedApi, reply: Array) -> Dictionary:
	api.reply = reply
	return await api.request_json(HTTPClient.METHOD_POST, "/v1/friends", {"schema_version": 1})

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
