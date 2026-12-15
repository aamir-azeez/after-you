extends SceneTree
## The Duels lobby's right panel switching between Going and Finished moves nothing outside it: the
## left column (Open duels, its list and the Race a recorded run card), the party card, the header and
## the tab row keep their exact rects, whatever each tab holds (nothing, tiles, queue-free Not played)
## and on every window shape. Synthetic ids only, no requests.
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const FINN := "FFFFFFFFFFFFFFFFFFFFFF"
const BOARD := "sleeping-lighthouse@3"
## The window shapes: the owner's test window, the base 16:9, a narrow phone and a tablet.
const SIZES := [Vector2i(1311, 697), Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1024, 768)]
## Controls outside the right panel's own area, by name; each must hold its rect across a tab switch.
const STEADY := ["DuelsParty", "DuelsOpen", "DuelsOpenList", "DuelsRaceRecorded", "DuelsYours", "DuelsTabs", "DuelsTab_going", "DuelsTab_finished"]

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)
func _settle() -> void:
	for i in range(4): await process_frame

func _wire(id: String, status: String, kind: String = "friend") -> Dictionary:
	var decided := status == "decided"
	var wire := {"schema_version": 1, "duel_id": id.repeat(16), "kind": kind, "board": BOARD, "status": status, "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "eligible": true, "ends_in_ms": null if decided else 29 * 86_400_000,
		"result": {"outcome": "won", "reason": "faster", "margin_ticks": 720, "decided_ms": 9} if decided else null,
		"sides": [{"members": [ME, MAYA], "you": true, "steps": 12 if decided else 6, "ticks": 3240, "turn": null if decided else 0, "finished": decided, "left": false, "check": "none", "room_id": "RRRRRRRRRRRRRRRRRRRRRR", "invite_code": "abcdefabcdefabcdefab", "hosting": true},
			{"members": [FINN, null], "you": false, "steps": 12 if decided else 4, "ticks": 3960, "turn": null if decided else 1, "finished": decided, "left": false, "check": "none"}]}
	if kind == "ghost":
		wire.sides[1] = null
		wire.ghost = {"source": "developer", "entry_id": null, "rank": null, "ticks": 1470, "names": null}
	return wire

func _lobby(duels: Array) -> Dictionary:
	return DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": duels})

func _rects(screen: CanvasLayer) -> Dictionary:
	var found := {}
	for control_name: String in STEADY:
		var control := screen.root.find_child(control_name, true, false) as Control
		_check(control != null, "%s exists" % control_name)
		if control != null: found[control_name] = control.get_global_rect()
	return found

func _run() -> void:
	var original := {"size": root.size, "content_scale_size": root.content_scale_size, "content_scale_mode": root.content_scale_mode,
		"content_scale_aspect": root.content_scale_aspect, "content_scale_factor": root.content_scale_factor}
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_factor = 1.0
	# What the two tabs hold: no duels at all, one result (the owner's screen), a full Going and one result,
	# and a Finished tab with results plus a challenge that never started (its Not played list).
	var cases := {
		"empty": [],
		"one result": [_wire("d3", "decided")],
		"three going, one result": [_wire("d1", "running"), _wire("d2", "running", "ghost"), _wire("d4", "running"), _wire("d3", "decided")],
		"results and not played": [_wire("d3", "decided"), _wire("d5", "decided"), _wire("e1", "declined"), _wire("e2", "expired")],
	}
	for size: Vector2i in SIZES:
		root.size = size
		await _settle()
		for label: String in cases:
			var screen := DuelsScreen.new()
			screen.me = ME
			screen.name_of = func(id: Variant) -> String: return "You" if id == ME else "Maya" if id == MAYA else "Finn"
			root.add_child(screen)
			await _settle()
			screen.show_lobby(_lobby(cases[label]))
			await _settle()
			var context := "%s, %s" % [size, label]
			var base := _rects(screen)
			for tab: String in ["finished", "going", "finished", "going"]:
				screen.show_tab(tab)
				await _settle()
				var now := _rects(screen)
				for control_name: String in base:
					if not now.has(control_name): continue
					_check(now[control_name] == base[control_name], "%s: %s moved from %s to %s on the %s tab" % [context, control_name, base[control_name], now[control_name], tab])
			screen.close()
			await _settle()
	for property: String in original: root.set(property, original[property])
	await _settle()
	print("AFTER YOU DUELS TAB STEADY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
