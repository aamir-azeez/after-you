extends "res://tests/test_relay_room_coordinator.gd"
## A co-op finish earns keepsakes through the one friend path (RelayRoomCoordinator
## _accept_persisted -> HomeKeepsakes.record_friend_prefix), whatever made the room:
## a friend room, a public queue match or a duel's room (an ordinary room with
## `duel: true`). Only a snapshot the phone verified (checkpoint proof) counts, only
## the stages the room finished count, and a co-op-only clear shows the base keepsake.
const Keepsakes = preload("res://services/home_keepsakes.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const States = preload("res://services/home_keepsake_states.gd")

func _run() -> void:
	_load_fixtures()
	await _finish("friend room", {})
	await _finish("public queue room", {})
	await _finish("duel room", {"duel": true})
	await _refused()
	_base_from_coop_only()
	print("Duel keepsakes: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _heard(room: Dictionary) -> Array:
	var heard: Array = []
	Keepsakes._unclaimed.clear()
	Keepsakes.award_observer = func(ids: Array, variant: String) -> void: heard.append([ids, variant])
	var boundary := Boundary.new()
	var coordinator = _coordinator(boundary)
	coordinator.bind_room(ROOM)
	boundary.responses.append(_ok(room))
	var accepted: bool = await coordinator.refresh()
	Keepsakes.award_observer = Callable()
	Keepsakes._unclaimed.clear()
	return [accepted, heard]

func _finish(label: String, extra: Dictionary) -> void:
	var places := Catalog.chapter_places(Registry.RELAY)
	var room := _snapshot(HOST, 1)
	room.merge(extra)
	var result := await _heard(room)
	_check(result[0] and result[1] == [[[places[0]], "friend"]], "%s: one finished stage marks exactly its place as friend: %s" % [label, result[1]])
	var done := _snapshot(HOST, 2, 0, 2)
	done.merge(extra)
	result = await _heard(done)
	_check(result[0] and result[1] == [[places, "friend"]], "%s: the finished room marks every place: %s" % [label, result[1]])
	var none := _snapshot(HOST, 0)
	none.merge(extra)
	result = await _heard(none)
	_check(result[0] and result[1].is_empty(), "%s: no finished stage, no mark" % label)

func _refused() -> void:
	for extra: Dictionary in [{}, {"duel": true}]:
		var forged := _snapshot(HOST, 1)
		forged.merge(extra)
		forged.checkpoint = fixtures["initial-checkpoint"].duplicate(true)
		var result := await _heard(forged)
		_check(not result[0] and result[1].is_empty(), "An unverified finish is refused and marks nothing (%s)" % [extra])

func _base_from_coop_only() -> void:
	var entries := States.entries()
	var entry: Dictionary = entries.filter(func(e: Dictionary) -> bool: return e.id == "relay-isles")[0]
	var earned: Array = []
	for id: Variant in entry.places: earned.append({"id": id, "solo": false, "friend": true})
	var state: Dictionary = States.states([entry], earned, {}, false).items[0]
	_check(state.base and state.together and state.look == "keepsake", "A co-op-only clear shows the base keepsake and Together, with no solo clear")
