extends SceneTree
## The Pollen line after a turn on the real room screens (relay_preview.gd,
## presentation/pollen_result_line.gd), with a real room session against a fake
## server whose turn replies carry Pollen credits:
## - it lays out on one row in the Turn saved card, the waiting panel and the
##   chapter's end card, measured at the logical sizes of 1280x720, 1600x738
##   and 800x360 phones (canvas_items, expand, 1280x720 base), inside each
##   screen's scroll container; a long line wraps by words, never by letters;
## - the host and the guest each see the credit of every turn they earned on,
##   including the turn that finished the chapter;
## - a credit shows once: a redraw of the same screen keeps it, but reopening the
##   room, a pending turn or the end card never shows it again; a credit that
##   lands later (a claim) shows on the waiting screen's next draw.
const Preview = preload("res://relay_preview.gd")
const Session = preload("res://services/relay_online_session.gd")
const Registry = preload("res://services/chapter_registry.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Online = preload("res://tests/test_relay_online.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const ResultLine = preload("res://presentation/pollen_result_line.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Typed = preload("res://services/typed_values.gd")
const PlayerLevel = preload("res://services/player_level.gd")

# Synthetic ids only.
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "40173cc9d5bee436613f7a"
const SERVER := "https://synthetic.invalid"
## Logical screen sizes: a 1280x720 phone, the owner's 1600x738 phone and an 800x360 phone.
const SIZES := [Vector2i(1280, 720), Vector2i(1561, 720), Vector2i(1600, 720)]

var fixtures: Dictionary = {}
## Every turn body the phone sent, in order.
var sent: Array = []
## recording hash -> the turn reply's `pollen` for that turn.
var credits: Dictionary = {}
## Stage pay: what each player's room read carries beside the room (backend stageReceipts).
var stage_reads: Dictionary = {}
var checks := 0
var failures := 0
var wallet_path := ""
## Sessions read their identity through a Callable, which does not keep it alive.
var identities: Array = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for name: String in Online.FakeApi.TURNS[0] + Online.FakeApi.TURNS[1]:
		fixtures[name] = Online.FakeApi.fixture(name)
	wallet_path = "user://test-pollen-line-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	PollenWallet.use_shared(PollenWallet.new(wallet_path))
	PollenSurfaces.set_shared_for_tests(true)
	await _long_line_wraps_by_words()
	await _room_flow()
	await _stage_flow()
	PollenWallet.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(wallet_path + suffix): DirAccess.remove_absolute(wallet_path + suffix)
	await create_timer(1.0).timeout
	print("AFTER YOU POLLEN LINE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

# --- The fake server ---------------------------------------------------------

## A turn credit as the server sends it (JSON numbers arrive as floats).
static func _credit(earned: float, clear: float = 0.0) -> Dictionary:
	var turn_total := earned - clear
	var turn := {"kind": "bank", "base": turn_total, "bonuses": ["first_try"], "bonus_percent": 25.0, "amount": turn_total, "bloom": 1.0, "bloom_extra": 0.0,
		"boost_percent": 0.0, "boost": 0.0, "total": turn_total}
	var clears: Array = [{"kind": "clear", "level_id": "relay-isles", "amount": clear, "boost_percent": 0.0, "boost": 0.0, "total": clear}] if clear > 0.0 else []
	return {"schema_version": 1.0, "earned": earned, "balance": earned, "turn": turn, "clears": clears}

## A credit from a server that sends the base and each bonus's percent: the results card's rows.
static func _detailed(base: float, bonuses: Array, percents: Array, bloom: float = 1.0, clear: float = 0.0, extra: Dictionary = {}) -> Dictionary:
	var amount := roundf(base * (100.0 + percents.reduce(func(sum: float, percent: float) -> float: return sum + percent, 0.0)) / 100.0)
	var turn := {"kind": "bank", "base": base, "bonuses": bonuses, "bonus_percents": percents, "bonus_percent": percents.reduce(func(sum: float, percent: float) -> float: return sum + percent, 0.0),
		"amount": amount, "bloom": bloom, "bloom_extra": amount * (bloom - 1.0), "boost_percent": 0.0, "boost": 0.0, "total": amount * bloom}
	var clears: Array = [{"kind": "clear", "level_id": "relay-isles", "amount": clear, "boost_percent": 0.0, "boost": 0.0, "total": clear}] if clear > 0.0 else []
	var value := {"schema_version": 1.0, "earned": amount * bloom + clear, "balance": amount * bloom + clear, "turn": turn, "clears": clears}
	value.merge(extra, true)
	return value

func _server(request: Dictionary, api: Online.FakeApi) -> Dictionary:
	var path: String = request.path
	var body: Dictionary = request.body
	var owner: String = request.owner
	if path == "/v2/capabilities":
		var relay := Registry.descriptor(Registry.RELAY)
		return _ok({"api_version": 2, "recording_version": 2, "simulation_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "pollen_version": 1, "turn_tries_version": 1,
			"chapters": [{"level_id": relay.level_id, "level_version": relay.level_version, "definition_hash": relay.definition_hash, "premium": relay.premium, "simulation_version": relay.simulation_version, "recording_version": relay.recording_version}]})
	if path == "/v2/rooms" and request.method == HTTPClient.METHOD_GET:
		return _ok({"rooms": [api.server.view(owner)]})
	if path == "/v2/rooms/" + ROOM:
		api.server._read(owner, request.get("headers", PackedStringArray()))
		var read := _ok(api.server.view(owner))
		if stage_reads.has(owner): read["pollen"] = stage_reads[owner]
		return read
	if "/operations/" in path:
		# A receipt check answers the accepted turn without its credit, as the server does.
		var key := path.get_file()
		return _ok({"receipt": api.server.receipts[key], "room": api.server.view(owner)}) if api.server.receipts.has(key) else {"ok": false, "status": 404, "code": "operation_not_found"}
	if path.begins_with("/v2/rooms/" + ROOM + "/"):
		var answer: Dictionary = api.server.transport({"method": request.method, "path": path, "body": body, "headers": request.get("headers", PackedStringArray()), "owner_player_id": owner})
		if path.ends_with("/turns"):
			sent.append(body.duplicate(true))
			# rooms_api takes the credit out of the reply beside its data.
			if answer.get("ok", false) and credits.has(body.recording.recording_hash): answer["pollen"] = credits[body.recording.recording_hash]
		return answer
	return {"ok": false, "status": 404, "code": "not_found", "error": "Synthetic missing feature."}

func _ok(data: Dictionary) -> Dictionary:
	return {"ok": true, "status": 200, "data": data}

# --- Screens -----------------------------------------------------------------

## The room opened on `owner`'s phone, in a viewport of the first logical size.
func _open(api: Online.FakeApi, store: Online.MemoryStore, owner: String) -> Preview:
	api.player_id = owner
	var identity := Online.Identity.new()
	identity.player = owner
	identities.append(identity)
	var session := Session.new(api, identity.get_value, store)
	var opened: bool = await session.load_lobby() and await session.open_room(ROOM)
	_check(opened, "The room opens on the %s's phone" % ("host" if owner == HOST else "guest"))
	var viewport := SubViewport.new()
	viewport.size = SIZES[0]
	root.add_child(viewport)
	var preview := Preview.new()
	preview.chapter_key = session.chapter_key()
	preview.online_session = session
	preview.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "photo_prompts": false}
	viewport.add_child(preview)
	# A finished room's last turn is set up on a worker behind the wait card.
	for _frame in range(3000):
		if preview._scene_thread == null and preview.mode != "turn_wait": break
		await process_frame
	preview.set_process(false)
	preview.set_physics_process(false)
	await _settle()
	return preview

## Leaves the room as Main does: Back, then the screen goes.
func _close(preview: Preview) -> void:
	var viewport := preview.get_parent()
	preview._leave()
	viewport.remove_child(preview)
	preview.queue_free()
	viewport.queue_free()
	await _settle()

func _play(preview: Preview, name: String) -> void:
	preview._begin()
	# A later turn first plays the friend's turn back up to where this one takes over.
	var guard := 0
	while preview.mode == "watch" and guard < 6000:
		preview._physics_process(1.0 / 30.0)
		guard += 1
	if preview._glancing: preview._end_glance()
	var sim: RefCounted = preview.sim
	var frames: Array = sim.get_script().expand_recording_inputs(fixtures[name])
	guard = 0
	while preview.mode == "play" and preview.running and int(sim.tick) < frames.size() and guard < 6000:
		guard += 1
		# Every tick takes the turn's recorded input, also while a pip dozes at the goal.
		preview.advance_input(frames[int(sim.tick)])
	# An unfinished turn passes the stage on.
	if preview.mode == "play": preview._finish()
	if preview.mode == "bloom": preview._process(preview.COMPLETION_DURATION)
	_check(preview.mode == "review", "The turn reaches review: " + name)
	await preview._accept()
	if preview.mode == "photo":
		for button: Button in preview.find_children("*", "Button", true, false):
			if button.text in ["Skip", "Keep playing"] and button.is_visible_in_tree():
				button.pressed.emit()
				break
	await _settle()

func _settle() -> void:
	for frame in range(4): await process_frame

## The Pollen line on screen now, or null.
static func _line(preview: Preview) -> Control:
	var found: Array = preview.ui.find_children("PollenResultLine", "", true, false)
	return found[0] if not found.is_empty() and (found[0] as Control).is_visible_in_tree() else null

## Every label's text on the screen.
static func _label_texts(preview: Preview) -> Array:
	return preview.ui.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.is_visible_in_tree()).map(func(label: Label) -> String: return label.text)

static func _press(preview: Preview, button_name: String) -> void:
	var button := preview.ui.find_child(button_name, true, false) as Button
	if button != null: button.pressed.emit()

static func _words(line: Control) -> Array:
	return [] if line == null else line.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)

## The line on this screen, measured at every phone size: each of its labels
## takes one row as wide as its words, inside the screen and its scroll box.
func _check_layout(preview: Preview, redraw: Callable, context: String) -> void:
	var viewport := preview.get_parent() as SubViewport
	for size: Vector2i in SIZES:
		viewport.size = size
		redraw.call()
		await _settle()
		var line := _line(preview)
		_check(line != null, "The line is on the %s at %s" % [context, size])
		if line == null: continue
		var scroll: ScrollContainer = null
		var parent := line.get_parent()
		while parent != null and scroll == null:
			if parent is ScrollContainer: scroll = parent
			parent = parent.get_parent()
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		for label: Label in line.find_children("*", "Label", true, false):
			var font := label.get_theme_font("font")
			var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			var rect := label.get_global_rect()
			_check(label.get_line_count() == 1 and label.size.x + 0.5 >= width, "'%s' lays out on one row, %d wide for %d of words (%d rows), on the %s at %s" % [label.text, label.size.x, width, label.get_line_count(), context, size])
			# A line led by a flower, pip or mark keeps its words right beside it (a results row leads with its words).
			if label.get_parent() is HBoxContainer and label.get_index() == 1 and not label.get_parent().get_child(0) is Label:
				var icon := label.get_parent().get_child(0) as Control
				_check(icon != label and absf(rect.position.x - icon.get_global_rect().end.x) <= 12.0, "'%s' sits right beside its flower or pip on the %s at %s" % [label.text, context, size])
			_check(screen.encloses(rect) and scroll != null and rect.position.x >= scroll.get_global_rect().position.x - 0.5 and rect.end.x <= scroll.get_global_rect().end.x + 0.5, "'%s' stays inside the screen and its scroll box on the %s at %s" % [label.text, context, size])
	viewport.size = SIZES[0]
	redraw.call()
	await _settle()

## The finished room's panel at a phone, a wide phone and a tablet shape: nothing scrolls, and every button (pinned under
## the content) and the XP row sit whole inside the screen.
func _check_end_fit(preview: Preview) -> void:
	var viewport := preview.get_parent() as SubViewport
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(1280, 960)]:
		viewport.size = size
		preview._show_completed()
		await _settle()
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		var scroll := preview.overlay.find_child("RoomActionsScroll", true, false) as ScrollContainer
		_check(scroll != null and scroll.get_v_scroll_bar().max_value <= scroll.size.y + 0.5, "The end card fits without scrolling at %s (%.0f of %.0f)" % [size, scroll.get_v_scroll_bar().max_value if scroll != null else -1.0, scroll.size.y if scroll != null else -1.0])
		var footer := preview.overlay.find_child("RoomActionsFooter", true, false) as Control
		_check(footer != null and footer.visible and footer.get_child_count() > 0, "The end card's buttons are pinned in the footer at %s" % size)
		for button: Button in preview.overlay.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and button.size.x > 0.0: _check(screen.encloses(button.get_global_rect()), "'%s' is whole inside the screen at %s (%s)" % [button.text, size, button.get_global_rect()])
		var xp := preview.overlay.find_child("PlayerXpLine", true, false) as Control
		_check(xp != null and screen.encloses(xp.get_global_rect()), "The XP row is inside the screen at %s" % size)
	viewport.size = SIZES[0]
	preview._show_completed()
	await _settle()

## A long line (why a turn paid a little) in a narrow scroll box wraps by words.
func _long_line_wraps_by_words() -> void:
	var store := PollenWallet.new(wallet_path + "-narrow")
	store.set_enabled(SERVER, HOST, true)
	var credit := _credit(98.0)
	credit.turn.merge({"kind": "after_bank", "bonuses": [], "bonus_percent": 0.0, "reason": "bank_empty"}, true)
	store.note_receipt(SERVER, HOST, ROOM, fixtures["relay-a"].recording_hash, credit)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(600, 400)
	root.add_child(viewport)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size = Vector2(300, 400)
	viewport.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	var line := ResultLine.build({"server": SERVER, "owner": HOST}, ROOM, fixtures["relay-a"].recording_hash, Color.WHITE, store)
	_check(line != null, "The long line builds")
	if line != null:
		stack.add_child(line)
		await _settle()
		for label: Label in line.find_children("*", "Label", true, false):
			# A line beside its Pollen mark, flower or pip keeps its few words on one row instead.
			if label.get_parent() is HBoxContainer: continue
			_check(label.get_line_count() <= 2 and label.size.x >= 250.0, "'%s' wraps by words in a narrow box: %d rows, %d wide" % [label.text, label.get_line_count(), label.size.x])
	viewport.queue_free()
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(wallet_path + "-narrow" + suffix): DirAccess.remove_absolute(wallet_path + "-narrow" + suffix)
	await _settle()

# --- The flow ----------------------------------------------------------------

func _room_flow() -> void:
	var api := Online.FakeApi.new()
	api.responder = _server.bind(api)
	root.add_child(api)
	var store := Online.MemoryStore.new()
	var wallet: RefCounted = PollenWallet.shared()
	# The host's first turn: the board's double bloom (base, first try, gold pace, This turn, the bloom tag).
	# The guest's pass brought an item, in a room where both have Full Journey (the owner's 0.7.8 card: 111 + 22).
	# The guest's first garden turn is a plain line (a credit that comes later, from a claim); the host's garden pass
	# is a plain turn; the guest's closing turn pays the first clear, which the host's end card shows later.
	var boosted := _detailed(89.0, ["first_try"], [25.0], 1.0, 0.0, {"item_bloom": {"tier": "common", "item_id": "daisy"}, "earned": 133.0, "balance": 133.0})
	boosted.turn.merge({"boost_percent": 20.0, "boost": 22.0, "total": 133.0, "boost_from": ["you", "partner"]}, true)
	credits = {fixtures["relay-a"].recording_hash: _detailed(89.0, ["first_try", "gold_pace"], [25.0, 15.0], 2.0),
		fixtures["relay-b"].recording_hash: boosted,
		fixtures["garden-b"].recording_hash: _detailed(89.0, ["first_try"], [25.0]),
		fixtures["garden-c"].recording_hash: _detailed(89.0, ["first_try"], [25.0], 1.0, 300.0, {"xp": {"gain": 60.0, "total": 380.0, "level": 3.0}})}
	# The level rules the closing turn's XP row reads (the end card's shared XP row).
	PlayerLevel.shared().note_view(SERVER, GUEST, {"abilities": {"player_level": {"rules": {"max_level": 30.0, "cost": {"base": 100.0, "step": 50.0},
		"xp": {"new_stage": 20.0, "replay": 5.0, "first_of_day": 10.0, "duel": 40.0}, "gates": {}}, "xp": 320.0, "level": 2.0}}})
	# Each bonus with its percent and the Pollen it added ("+[grain] 22"; Base and This turn have no plus): 22 + 14 is the 36 the server added.
	var bloom_rows := ["Base", "89", "First try (25%)", "+", "22", "Gold pace (15%)", "+", "14", "This turn", "125", "A lucky bloom: ×2", "250"]

	# The host's first turn, with the friend in the room: Turn saved shows its credit, then the room goes on.
	var host := await _open(api, store, HOST)
	_check(host.mode == "ready" and host.role == "a", "The host starts the first stage")
	await _play(host, "relay-a")
	# Through the real sending path: a first try sends its count of 1, which is what the server pays First try on.
	_check(not sent.is_empty() and Typed.equal(sent[-1].get("tries"), 1), "A first try sends its count of 1: " + str(sent[-1].get("tries", "none") if not sent.is_empty() else "nothing sent"))
	_check(host.mode == "turn_saved" and _words(_line(host)) == bloom_rows and _line(host).find_child("PollenBloomFlower", true, false) != null and _line(host).find_children("PollenMark", "", true, false).size() == 5,
		"Turn saved shows the turn's rows, with the mark beside each amount and the flower in the bloom's tag: " + str(_words(_line(host))))
	_check(_label_texts(host).has("Turn saved") and _label_texts(host).any(func(text: String) -> bool: return text.begins_with("The Relay Isles · stage 1 · your turn for")), "Turn saved names the chapter, the stage and whose turn it was: " + str(_label_texts(host)))
	_check(host.ui.find_child("TurnSavedWear", true, false) == null, "No Wear it without an item")
	await _check_layout(host, func() -> void: host._show_turn_saved(), "host's Turn saved card")
	_check(_words(_line(host)) == bloom_rows, "A redraw of the same card keeps the rows")
	_press(host, "TurnSavedDone")
	await _settle()
	_check(host.mode == "online_waiting" and _line(host) == null, "Done goes on to the waiting panel, which never shows the same credit again")
	host._show_online_waiting()
	await _settle()
	_check(_line(host) == null, "Nor does a redraw of it")
	await _close(host)
	host = await _open(api, store, HOST)
	_check(host.mode == "online_waiting" and _line(host) == null, "Reopening the room never shows the same credit again")
	await _close(host)

	# The guest's pass: the Turn saved card shows its credit.
	var guest := await _open(api, store, GUEST)
	_check(guest.mode == "ready" and guest.role == "b", "The guest follows the host's first turn")
	var worn: Array = []
	var wear_works := [true]
	guest.wear_item = func(item: String) -> bool:
		worn.append(item)
		return wear_works[0]
	guest.wear_available = func() -> bool: return true
	await _play(guest, "relay-b")
	var item_rows := ["Base", "89", "First try (25%)", "+", "22", "Full Journey (2 × 10%)", "+", "22", "This turn", "133", "A lucky bloom: a new Daisy!", "Added to your Wardrobe. Common."]
	_check(guest.mode == "turn_saved" and _words(_line(guest)) == item_rows and _line(guest).find_child("PollenItemBloomPip", true, false) != null, "The guest's Turn saved shows the Full Journey row as Base's shape, naming no one, and the item bloom on their own pip: " + str(_words(_line(guest))))
	_check(_line(guest).find_children("PollenMark", "", true, false).size() == 4, "A grain beside Base, First try, Full Journey and This turn")
	var each: Array = _line(guest).find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.text.contains("×"))
	_check(each.size() == 1 and (each[0] as Label).get_theme_font("font").has_char(0xD7), "The card's font has the × the Full Journey row uses")
	_check(_label_texts(guest).any(func(text: String) -> bool: return text.begins_with("The Relay Isles · stage 1 · your turn with")), "A following turn is with the friend")
	await _check_layout(guest, func() -> void: guest._show_turn_saved(), "guest's Turn saved card with an item")
	_check(guest.ui.find_child("TurnSavedWear", true, false) != null, "An item brings Wear it")
	_press(guest, "TurnSavedWear")
	_press(guest, "TurnSavedWear")
	await _settle()
	_check(worn == ["daisy"] and guest.mode in ["ready", "online_waiting"] and _line(guest) == null, "Wear it wears the new item once, however often it is tapped, and goes on, with no second line: " + str(worn))
	# A wear that does not go through says so; Done still goes on.
	wear_works[0] = false
	guest._show_turn_saved()
	await _settle()
	_press(guest, "TurnSavedWear")
	await _settle()
	var wear := guest.ui.find_child("TurnSavedWear", true, false) as Button
	var done := guest.ui.find_child("TurnSavedDone", true, false) as Button
	_check(guest.mode == "turn_saved" and _label_texts(guest).has(PlayerCopy.POLLEN_WEAR_FAILED) and wear.disabled and not done.disabled, "A failed wear stays on the card and says so, with Done to go on")
	_press(guest, "TurnSavedDone")
	await _settle()
	_check(guest.mode in ["ready", "online_waiting"], "Done goes on after a failed wear")
	await _close(guest)

	# The host closes the first stage; the guest starts the next one.
	host = await _open(api, store, HOST)
	_check(host.mode == "ready" and host.role == "b", "The host plays the turn that closes the first stage")
	await _play(host, "relay-c")
	await _close(host)

	# The guest's first garden turn with a lost reply: no line from the earlier turn while it is pending.
	guest = await _open(api, store, GUEST)
	_check(guest.mode == "ready" and guest.role == "a", "The guest starts the next stage")
	api.drop_next = true
	await _play(guest, "garden-a")
	_check(guest.mode == "online_waiting" and not guest.journey.pending().is_empty(), "A lost reply leaves the turn pending")
	_check(_line(guest) == null, "A pending turn never shows the earlier turn's credit: " + str(_words(_line(guest))))
	await guest._online_refresh()
	await _settle()
	_check(guest.journey.pending().is_empty() and _line(guest) == null, "The receipt check confirms the turn; its credit is not known yet")
	# The claim lands later: the waiting screen shows it on its next draw, once.
	wallet.settle_claim(SERVER, GUEST, ROOM, fixtures["garden-a"].recording_hash, {"status": "credited", "receipt": _credit(64.0)})
	guest._show_online_waiting()
	await _settle()
	_check(_words(_line(guest)) == ["Pollen", "64", "First try: +25%"], "A credit that lands later shows on the waiting screen, as the plain line an older receipt has: " + str(_words(_line(guest))))
	await _check_layout(guest, guest._show_online_waiting, "guest's waiting panel")
	await _close(guest)

	# The host's garden pass: a plain Turn saved card.
	host = await _open(api, store, HOST)
	_check(host.mode == "ready" and host.role == "b", "The host follows the guest's first garden turn")
	await _play(host, "garden-b")
	_check(host.mode == "turn_saved" and _words(_line(host)) == ["Base", "89", "First try (25%)", "+", "22", "This turn", "111"], "A pass shows its rows on the Turn saved card: " + str(_words(_line(host))))
	_press(host, "TurnSavedDone")
	await _settle()
	await _close(host)

	# The guest's closing turn finishes the chapter: the end card shows the turn and the first clear.
	guest = await _open(api, store, GUEST)
	_check(guest.mode == "ready" and guest.role == "b", "The guest plays the last turn")
	await _play(guest, "garden-c")
	_check(guest.mode == "complete" and _words(_line(guest)) == ["Base", "89", "First try (25%)", "+", "22", "This turn", "111", "First clear", "300", "Pollen earned", "411"], "The end card shows the finishing turn's rows and its first clear, with no Turn saved first: " + str(_words(_line(guest))))
	await _check_layout(guest, guest._show_completed, "closing player's end card")
	_check(guest.overlay.find_child("PlayerXpLine", true, false) != null, "The end card shows the shared XP row when the receipt carries XP")
	await _check_end_fit(guest)
	await _close(guest)

	# The host sees the finished room: their last credit showed already, so the end card has none.
	host = await _open(api, store, HOST)
	_check(host.mode == "complete" and _line(host) == null, "The host's end card never repeats a credit they saw: " + str(_words(_line(host))))
	# Seeing it finished queued the room's first clear claim. Its answer, after the card is up,
	# says what the guest's finish paid the host: it joins the end card, once.
	_check(wallet.clear_claims(SERVER, HOST).any(func(entry: Dictionary) -> bool: return entry.key == "room:" + ROOM), "The finished room's first clear waits to be claimed")
	var paid := {"schema_version": 1.0, "earned": 0.0, "balance": 1455.0, "clears": [], "paid_clears": [{"kind": "clear", "level_id": "relay-isles", "amount": 300.0, "boost_percent": 0.0, "boost": 0.0, "total": 300.0}]}
	wallet.settle_clear(SERVER, HOST, "room:" + ROOM, {"room_id": ROOM, "status": "credited", "receipt": paid})
	await _settle()
	_check(_words(_line(host)) == ["First clear", "300"], "The host's end card shows the first clear the finish paid them: " + str(_words(_line(host))))
	await _check_layout(host, host._show_completed, "friend's end card")
	await _close(host)
	host = await _open(api, store, HOST)
	_check(host.mode == "complete" and _line(host) == null, "Reopening the finished room never shows the first clear again")
	await _close(host)
	api.queue_free()
	await _settle()

## Stage pay (backend STAGE_POLLEN): Turn saved keeps its summary with no Pollen
## lines; the stage cleared card shows the stage's Pollen, at once for the player
## who closed it and beside the room read for the friend, and the end card the same.
func _stage_flow() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	var path := "user://test-pollen-line-stages-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	PollenWallet.use_shared(PollenWallet.new(path))
	var api := Online.FakeApi.new()
	api.responder = _server.bind(api)
	root.add_child(api)
	var store := Online.MemoryStore.new()
	var marker := {"schema_version": 1.0, "stage_pay": true}
	var paid := _detailed(93.0, ["first_try"], [25.0])
	paid.turn["stage"] = true
	credits = {}
	for name: String in ["relay-a", "relay-b", "garden-a", "garden-b"]: credits[fixtures[name].recording_hash] = marker
	credits[fixtures["relay-c"].recording_hash] = paid
	credits[fixtures["garden-c"].recording_hash] = paid
	stage_reads = {}
	var stage_rows := ["Base", "93", "First try (25%)", "+", "23", PlayerCopy.POLLEN_ROW_THIS_STAGE, "116"]

	var host := await _open(api, store, HOST)
	await _play(host, "relay-a")
	_check(host.mode == "turn_saved" and _line(host) == null and _label_texts(host).has("Turn saved") and _label_texts(host).any(func(text: String) -> bool: return text.begins_with("The Relay Isles · stage 1 · your turn for")),
		"Under stage pay a first turn's Turn saved keeps its summary with no Pollen lines: " + str(_label_texts(host)))
	_press(host, "TurnSavedDone")
	await _settle()
	await _close(host)
	var guest := await _open(api, store, GUEST)
	await _play(guest, "relay-b")
	_check(guest.mode == "turn_saved" and _line(guest) == null and _label_texts(guest).any(func(text: String) -> bool: return text.begins_with("The Relay Isles · stage 1 · your turn with")), "and so does a pass, naming the friend")
	_press(guest, "TurnSavedDone")
	await _settle()
	await _close(guest)
	_check(PollenWallet.shared().claims(SERVER, GUEST).is_empty() and PollenWallet.shared().claims(SERVER, HOST).is_empty(), "A turn that pays nothing itself is never claimed")

	# The host closes the stage: the stage cleared card, with the stage's rows.
	host = await _open(api, store, HOST)
	await _play(host, "relay-c")
	var title := str(host.chapter.checkpoint_title)
	_check(host.mode == "turn_saved" and _label_texts(host).has(title) and not _label_texts(host).has("Turn saved") and _words(_line(host)) == stage_rows, "The closing turn shows the stage cleared card with the stage's Pollen: " + str(_label_texts(host)) + " " + str(_words(_line(host))))
	await _check_layout(host, func() -> void: host._show_turn_saved(), "closer's stage cleared card")
	_press(host, "TurnSavedDone")
	await _settle()
	_check(_line(host) == null, "Done goes on, never showing it again")
	await _close(host)

	# The guest's room read brings their share: the stage cleared news shows it, once.
	stage_reads[GUEST] = {"schema_version": 1.0, "stages": {fixtures["relay-c"].recording_hash: paid}}
	guest = await _open(api, store, GUEST)
	_check(guest.mode == "ready" and guest.role == "a" and _label_texts(guest).has(title) and _words(_line(guest)) == stage_rows, "The friend's stage cleared news shows the same stage Pollen from the room read: " + str(_words(_line(guest))))
	await _close(guest)
	guest = await _open(api, store, GUEST)
	_check(_line(guest) == null, "Reopening never shows it again")
	await _play(guest, "garden-a")
	_check(guest.mode == "turn_saved" and _line(guest) == null, "The next stage's first turn has no lines either")
	_press(guest, "TurnSavedDone")
	await _settle()
	await _close(guest)
	host = await _open(api, store, HOST)
	await _play(host, "garden-b")
	_press(host, "TurnSavedDone")
	await _settle()
	await _close(host)

	# The guest finishes the chapter: the end card shows the last stage's rows once.
	guest = await _open(api, store, GUEST)
	await _play(guest, "garden-c")
	_check(guest.mode == "complete" and _words(_line(guest)) == stage_rows, "The end card shows the last stage's Pollen once: " + str(_words(_line(guest))))
	await _close(guest)
	stage_reads[HOST] = {"schema_version": 1.0, "stages": {fixtures["garden-c"].recording_hash: paid, fixtures["relay-c"].recording_hash: paid}}
	host = await _open(api, store, HOST)
	_check(host.mode == "complete" and _words(_line(host)) == stage_rows, "The friend's end card shows their share of the last stage: " + str(_words(_line(host))))
	await _close(host)
	api.queue_free()
	stage_reads = {}
	await _settle()
	PollenWallet.use_shared(null)
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
