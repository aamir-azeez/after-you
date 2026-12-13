extends SceneTree
## One shared map turns a server refusal into the player's line, with the wait for a 429 and a flag
## for whether trying again can help (RoomsApi.error_message, retry_helps, PlayerCopy.ERR_LINES).
const PlayerCopy = preload("res://presentation/player_copy.gd")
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
			["room_partner_required", 409], ["invalid_safety_request", 400], ["usernames_disabled", 503], ["room_finished", 409]]:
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
	# Whether trying again can help.
	_check(not RoomsApi.retry_helps("friend_list_full", 409) and not RoomsApi.retry_helps("room_member_left", 409), "a refusal is not offered a retry")
	_check(not RoomsApi.retry_helps("usernames_disabled", 503) and not RoomsApi.retry_helps("public_list_full", 503), "a switched-off feature is not offered a retry")
	_check(RoomsApi.retry_helps("rate_limited", 429) and RoomsApi.retry_helps("connection_interrupted", 0) and RoomsApi.retry_helps("service_unavailable", 503), "a wait, no answer and an outage are")
	_check(RoomsApi.retry_helps("request_busy", 409) and RoomsApi.retry_helps("history_offload_active", 409), "a busy tap and a tidy-up are")
	_check(waited.retry_helps and not (await _ask(api, _answer(409, "friend_list_full"))).retry_helps, "the flag rides on the result")
	# A result built from a bare code (a transport or fake) gets its line and flag made here.
	_check(RoomsApi.result_line({"code": "friend_list_full"}) == PlayerCopy.ERR_LINES.friend_list_full and not RoomsApi.result_retry_helps({"code": "friend_list_full", "status": 409}), "a bare code result is mapped")
	api.queue_free()
	print("Error messages: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _ask(api: ScriptedApi, reply: Array) -> Dictionary:
	api.reply = reply
	return await api.request_json(HTTPClient.METHOD_POST, "/v1/friends", {"schema_version": 1})

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
