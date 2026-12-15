extends SceneTree
## The two busiest end screens fit a phone with their full content, without scrolling and with every action
## button whole inside the safe area: a public duel's result (title, both cards, the gap and goals line, the Pollen
## card with the duel bonus, three people, the XP row, Watch replay / Watch their run / Back to duels), and the room end
## card (see test_end_fit_room.gd). At 1280x720, 2400x1080 and 1024x768. Also that each end screen shows the shared
## XP row when its receipt carries XP. Synthetic ids only.
const SafeArea = preload("res://presentation/safe_area.gd")
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const BOARD := "sleeping-lighthouse@3"
const SERVER := "https://end-fit.example.test"
## [physical pixels, name].
const SCREENS := [[Vector2i(1280, 720), "1280x720"], [Vector2i(2400, 1080), "2400x1080"], [Vector2i(1024, 768), "1024x768"]]

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _settle() -> void:
	for i in range(4): await process_frame

func _run() -> void:
	var original := {"size": root.size, "content_scale_size": root.content_scale_size, "content_scale_mode": root.content_scale_mode,
		"content_scale_aspect": root.content_scale_aspect, "content_scale_factor": root.content_scale_factor}
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_factor = 1.0
	PlayerLevel.shared().note_view(SERVER, ME, {"abilities": {"player_level": {"rules": {"max_level": 30.0, "cost": {"base": 60.0, "step": 15.0},
		"xp": {"new_stage": 40.0, "replay": 10.0, "first_of_day": 30.0, "duel": 25.0}, "gates": {"sleep": 1.0}}, "xp": 0.0, "level": 1.0}}})
	for screen: Array in SCREENS:
		await _duel_result(screen[0], screen[1])
	SafeArea.simulate(Rect2())
	SafeArea.poll(self)
	await _settle()
	for property: String in original: root.set(property, original[property])
	await _settle()
	print("AFTER YOU END FIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## A decided public duel this player won on time: strangers on the other pair, your partner beside you.
static func public_won() -> Dictionary:
	return {"schema_version": 1, "duel_id": "c".repeat(32), "kind": "friend", "board": BOARD, "status": "decided", "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "eligible": true, "ends_in_ms": null,
		"result": {"outcome": "won", "reason": "faster", "margin_ticks": 540, "decided_ms": 9},
		"public": {"posted_ms": 1, "open_until_ms": 9, "seats_open": 0},
		"sides": [{"members": [ME, MAYA], "you": true, "steps": 12, "ticks": 5880, "turn": null, "finished": true, "left": false, "check": "passed", "room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true,
			"seats": [{"open": false, "you": true, "label": null}, {"open": false, "you": false, "label": null}], "looks": [{}, {}]},
			{"members": [null, null], "you": false, "steps": 12, "ticks": 6420, "turn": null, "finished": true, "left": false, "check": "passed",
			"seats": [{"open": false, "you": false, "label": "Finn"}, {"open": false, "you": false, "label": "Noor"}], "looks": [{}, {}]}]}

## The fullest public win: every Pollen line, the goals line, three people, XP.
func _full_result(xp: Dictionary) -> ResultPage:
	var page := ResultPage.new()
	page.me = ME
	page.name_of = func(id: Variant) -> String: return "You" if id == ME else "Maya" if id == MAYA else ""
	page.show_fruits = true
	page.show_pollen = true
	page.show_boost = true
	page.people_on = true
	page.people_state = func(_person: Dictionary) -> Dictionary: return {"friend": false, "sent": false}
	page.person_add = func(_person: Dictionary) -> bool: return true
	page.person_view = func(_person: Dictionary) -> void: pass
	page.xp_scope = {"server": SERVER, "owner": ME}
	page.xp_motion = {"reduced": true, "on_level": func() -> void: pass}
	page.held = {"amount": 120, "state": "paid", "reason": ""}
	page.view = DuelsClient.valid_view(public_won())
	page.pay = {"turns": 10, "plain": 480, "blooms": 20, "duel": 100, "duel_percent": 20, "boost": 60, "boost_percent": 10, "total": 660}.merged({"xp": xp} if not xp.is_empty() else {})
	page.win_bonus = {"amount": 200, "counted": false, "reason": "", "goal_reason": "same_pair"}
	return page

func _duel_result(size: Vector2i, name: String) -> void:
	root.size = size
	SafeArea.simulate(Rect2(Vector2.ZERO, Vector2(size)))
	SafeArea.poll(self)
	await _settle()
	var safe := SafeArea.rect(root)
	var lobby := DuelsScreen.new()
	lobby.me = ME
	root.add_child(lobby)
	await _settle()
	var page := _full_result({"gain": 25, "total": 25, "level": 1})
	lobby.open_overlay(page)
	await _settle()
	_check(page.root.find_child("PlayerXpLine", true, false) != null, "%s: a duel receipt with XP shows the shared XP row" % name)
	_check_page(page, safe, "%s, duel result" % name, ["DuelWatch", "DuelWatchTheirs", "DuelBackToDuels"])
	page.close()
	lobby.close()
	await _settle()
	# A receipt without XP has no row (a server that sends none yet).
	var plain := _full_result({})
	var again := DuelsScreen.new()
	again.me = ME
	root.add_child(again)
	again.open_overlay(plain)
	await _settle()
	_check(plain.root.find_child("PlayerXpLine", true, false) == null, "%s: no XP in the receipt, no XP row" % name)
	_check_page(plain, safe, "%s, duel result without XP" % name, ["DuelBackToDuels"])
	plain.close()
	again.close()
	await _settle()

## No scrolling, every button whole inside the safe area.
func _check_page(page: CanvasLayer, safe: Rect2, context: String, buttons: Array) -> void:
	var scroll := page.root.find_child(page.page_name() + "Scroll", true, false) as ScrollContainer
	_check(scroll != null and scroll.get_v_scroll_bar().max_value <= scroll.size.y + 0.5, "%s: fits without scrolling (%.0f of %.0f)" % [context, scroll.get_v_scroll_bar().max_value if scroll != null else -1.0, scroll.size.y if scroll != null else -1.0])
	for button_name: String in buttons:
		var button := page.root.find_child(button_name, true, false) as Control
		_check(button != null and button.is_visible_in_tree() and safe.grow(0.5).encloses(button.get_global_rect()), "%s: %s is inside the safe area (%s of %s)" % [context, button_name, button.get_global_rect() if button != null else "missing", safe])
	_check_inside(page.root, safe, context)

func _check_inside(node: Node, safe: Rect2, context: String) -> void:
	var control := node as Control
	if control != null and control.is_visible_in_tree() and (control is Button or control is Label) and control.size.x > 0.0:
		_check(safe.grow(0.5).encloses(control.get_global_rect()), "%s: %s is inside the safe area (%s)" % [context, control.name, control.get_global_rect()])
	for child: Node in node.get_children():
		_check_inside(child, safe, context)
