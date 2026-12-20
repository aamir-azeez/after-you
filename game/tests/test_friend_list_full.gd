extends SceneTree
## Add friend on a full list: each server code (friend_list_full, friend_list_full_peer) gives its own line,
## the client is free to tap again, and nothing stays pending.
const Client = preload("res://services/friends_client.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OWNER := "aaaaaaaaaaaaaaaaaaaaaa"
const PEER := "bbbbbbbbbbbbbbbbbbbbbb"
var failures := 0
var code := ""

class Transport:
	extends Node
	var base_url := "https://example.test"
	var player_id := "aaaaaaaaaaaaaaaaaaaaaa"
	var device_token := "test-credential"
	var busy := false

func _initialize() -> void: _run.call_deferred()
func check(value: bool, label: String) -> void:
	if not value: failures += 1; push_error(label)
func request(_method: int, _path: String, _body: Dictionary) -> Dictionary:
	return {"ok": false, "status": 409, "code": code}

func _run() -> void:
	var api := Transport.new()
	root.add_child(api)
	var client: RefCounted = Client.new(api, func() -> Dictionary: return {"ready": true, "player_id": OWNER, "epoch": 1}, request)
	for case: Array in [["friend_list_full", PlayerCopy.FRIEND_LIST_FULL], ["friend_list_full_peer", PlayerCopy.FRIEND_LIST_FULL_PEER]]:
		code = case[0]
		check(not await client.add_friend(PEER), "Add fails on " + code)
		check(client.last_error == case[1] and client.last_code == code, "Line for " + code + ": " + client.last_error)
		check(not client.busy, "Nothing pending after " + code)
	code = "friend_list_full"
	check(not await client.accept_friend({"player_id": PEER, "request_id": "c".repeat(22)}), "Accept fails on a full list")
	check(client.last_error == PlayerCopy.FRIEND_LIST_FULL_ACCEPT and client.last_code == code, "Accept says why: " + client.last_error)
	check(PlayerCopy.FRIEND_LIST_FULL != PlayerCopy.FRIEND_LIST_FULL_PEER and PlayerCopy.friend_full_line("rate_limited").is_empty(), "Lines differ and other codes get none")
	quit(1 if failures > 0 else 0)
