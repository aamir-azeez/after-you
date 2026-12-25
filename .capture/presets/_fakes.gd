extends RefCounted




const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const SUNNY := "cccccccccccccccccccccc"
const ROOM := "40173cc9d5bee436613f7a"
const SERVER := "https://synthetic.invalid"

const NAMES := {HOST: "Sam", GUEST: "Maya", SUNNY: "Sunny"}

static func id_of(who: String) -> String:
	match who:
		"host", "sam": return HOST
		"guest", "maya": return GUEST
		"sunny": return SUNNY
	return who

class MemoryStore:
	extends RefCounted
	var values: Dictionary = {}
	func load_scope(scope: String) -> Dictionary:
		return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		values[scope] = JSON.parse_string(JSON.stringify(value))
		return {"ok": true}

class Identity:
	extends RefCounted
	var player := ""
	func get_value() -> Dictionary:
		return {"ready": true, "player_id": player, "epoch": 1}

class FakeApi:
	extends Node
	var player_id := ""
	var device_token := "synthetic-device-token"
	var base_url := "https://synthetic.invalid"
	var responder: Callable
	func configured() -> bool:
		return true
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		var response: Dictionary = responder.call({"method": method, "path": path, "body": body.duplicate(true), "owner": player_id})
		await Engine.get_main_loop().process_frame
		return JSON.parse_string(JSON.stringify(response))

class Names:
	extends RefCounted
	var names: Dictionary = {}
	func display_name(_server: String, _owner: String, friend: String) -> String:
		return str(names.get(friend, "Friend"))

class Inbox:
	extends RefCounted
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(_room: Dictionary) -> bool: return false
	func confirmed(_room: Dictionary) -> bool: return true
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

static func ok(data: Dictionary) -> Dictionary:
	return {"ok": true, "status": 200, "data": data}

static func missing() -> Dictionary:
	return {"ok": false, "status": 404, "code": "not_found", "error": "Synthetic missing feature."}
