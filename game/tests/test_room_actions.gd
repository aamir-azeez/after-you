extends SceneTree
## The room action table (presentation/room_actions.gd): every action has a
## label and a place (test_room_action_hooks.gd checks its handler); each panel state is one column of the owner's
## mapping (2026-10-18) and each card state lists today's actions in today's
## order; Room options groups rows by section; and the solo chapter's cards
## draw exactly what the table says.
const RoomActions = preload("res://presentation/room_actions.gd")
const ActionButtons = preload("res://presentation/action_buttons.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Journey = preload("res://services/relay_journey.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")
const SETTINGS := {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}

## The owner's mapping for the wide panel (one state per column), and the
## card placements copied from the hand-built cards this table replaced.
const GOLDEN := {
	"ready_panel": {
		"header": ["refresh"],
		"primary": ["start_over_agree", "resume", "record"],
		"turn": ["start_over_keep", "redo_self_keep", "redo_self", "redo", "redo_status", "redo_retry"],
		"pair": ["room_options", "local_replays"],
		"last": ["start_over", "start_over_status"],
		"options": ["share", "replays", "photo", "add_friend", "friend_requested", "safety"],
	},
	"ready_panel_invite": {
		"header": ["refresh"],
		"invite": ["copy_code", "share"],
		"primary": ["resume", "record"],
		"pair": ["room_options"],
		"options": ["copy_code", "share", "photo"],
	},
	"waiting_panel": {
		"header": ["refresh"],
		"status": ["alerts"],
		"primary": ["redo_play", "start_over_agree", "redo_self", "notify"],
		"turn": ["redo_keep", "start_over_keep", "redo_retry"],
		"pair": ["room_options", "your_rooms"],
		"last": ["start_over", "start_over_status"],
		"options": ["share", "replays", "photo", "add_friend", "friend_requested", "safety"],
	},
	"waiting_panel_invite": {
		"header": ["refresh"],
		"status": ["alerts"],
		"invite": ["copy_code"],
		"primary": ["share"],
		"turn": ["notify"],
		"pair": ["room_options", "your_rooms"],
		"options": ["copy_code", "share", "photo"],
	},
	"waiting_panel_pending": {
		"invite": ["copy_code"],
		"primary": ["check_saved"],
		"turn": ["keep_held"],
		"pair": ["room_options", "your_rooms"],
		"options": ["copy_code", "share", "replays", "add_friend", "friend_requested", "safety"],
	},
	"ready_card": {
		"invite": ["copy_code_button", "share"],
		"turn": ["start_over_agree", "start_over_keep", "redo_self_keep", "resume", "record", "redo_self", "redo", "redo_status", "redo_retry", "refresh", "local_replays", "add_friend", "friend_requested", "safety", "photo", "start_over", "start_over_status", "back"],
	},
	"waiting_card": {
		"invite": ["copy_code"],
		"turn": ["check_saved", "keep_held", "redo_play", "redo_keep", "start_over_agree", "start_over_keep", "redo_self", "redo_retry", "alerts", "notify", "refresh", "share"],
		"more": ["replays", "add_friend", "friend_requested", "safety", "photo", "start_over", "start_over_status", "back"],
	},
	"complete_panel": {
		"primary": ["hard_again", "new_room"],
		"turn": ["ending", "redo_self"],
		"pair": ["replays", "local_replays", "room_options"],
		"last": ["start_over"],
		"options": ["photo", "add_friend", "friend_requested", "safety"],
	},
	"complete": {
		"turn": ["hard_again", "ending", "redo_self", "replays", "local_replays", "new_room", "add_friend", "friend_requested", "safety", "photo", "start_over", "back"],
	},
}
const PANEL_SLOTS := ["header", "status", "invite", "primary", "turn", "pair", "last", "options"]
const CARD_SLOTS := ["invite", "turn", "more"]
## A panel's drawn rows in screen order (the header's icons and Room options' sheet aside).
const PANEL_ROWS := ["invite", "primary", "turn", "pair", "last"]

var checks := 0
var failures := 0
var paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	_rows()
	_layout()
	_facts()
	_labels()
	await _solo_cards()
	for path: String in paths:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	print("ROOM ACTIONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every action has a label and at least one place.
func _rows() -> void:
	var placed := {}
	for state: String in RoomActions.LAYOUT:
		for slot: String in RoomActions.LAYOUT[state]:
			for id: String in RoomActions.LAYOUT[state][slot]: placed[id] = true
	for id: String in RoomActions.ACTIONS:
		var row: Dictionary = RoomActions.ACTIONS[id]
		_check(not RoomActions.label(id).is_empty(), "Action has a label: " + id)
		_check(not row.has("button") or ActionButtons.DEFINITIONS.has(row.button), "A shared button action exists: " + id)
		_check(row.has("button") != row.has("text"), "Action is either a shared button or a plain labelled button: " + id)
		_check(placed.has(id), "Action has at least one place: " + id)
		_check(row.has("when"), "Action says when it applies: " + id)
		_check(not row.has("section") or RoomActions.SECTIONS.has(row.section), "A row's Room options section exists: " + id)
	_check(RoomActions.ACTIONS.photo.get("with_receipt", false) and RoomActions.ACTIONS.photo.get("bind", []).is_empty(), "The photo handler takes one argument, the receipt")

## Each state lists today's actions in today's order; no state shows an action
## twice; custom actions sit only in invite or turn slots; header actions are
## plain rows with an icon.
func _layout() -> void:
	_check(RoomActions.LAYOUT == GOLDEN, "Every panel state is its mapping column and every card keeps today's placements")
	for state: String in RoomActions.LAYOUT:
		var panel := RoomActions.is_panel(state)
		var seen := {}
		for slot: String in RoomActions.LAYOUT[state]:
			_check(slot in (PANEL_SLOTS if panel else CARD_SLOTS), "A state uses only its kind's slots: %s.%s" % [state, slot])
			for id: String in RoomActions.LAYOUT[state][slot]:
				_check(RoomActions.ACTIONS.has(id), "Placed action exists: %s in %s" % [id, state])
				var row: Dictionary = RoomActions.ACTIONS[id]
				# Room options also lists rows its panel shows.
				if slot != "options":
					_check(not seen.has(id), "A state shows an action once: %s in %s" % [id, state])
					seen[id] = true
				if slot == "options":
					_check(row.has("section") and RoomActions.icon(id) != null, "A Room options row has a section and an icon: %s in %s" % [id, state])
				elif panel:
					_check(RoomActions.LOOKS.has(slot), "A panel slot has a look: %s.%s" % [state, slot])
				if slot == "header": _check(row.has("icon"), "A header action has an icon: " + id)
		_check(panel == state.contains("_panel"), "Panel states are named as panels: " + state)
	var sections: Array = RoomActions.SECTIONS.keys()
	_check(sections == ["invite", "turns", "partner", "safety"] and RoomActions.SECTIONS.values().all(func(section: Dictionary): return section.column in [0, 1] and not str(section.title).is_empty()), "Room options has its four sections, each in a column")
	_check(RoomActions.SECTIONS.partner.title == "Friends" and RoomActions.ACTIONS.add_friend.section == "partner" and RoomActions.ACTIONS.friend_requested.section == "partner", "Add friend and Request sent sit under Room partner")
	_check([RoomActions.SECTIONS.invite.title, RoomActions.SECTIONS.turns.title, RoomActions.SECTIONS.safety.title] == ["Invite", "Turns", "Safety"], "The owner's section headings")
	_check(RoomActions.SECTIONS.safety.get("danger", false) and RoomActions.SECTIONS.values().filter(func(section: Dictionary): return section.get("danger", false)).size() == 1, "Only Safety is drawn in the warning colour")
	_check(RoomActions.REDO_ACTIONS == ["redo", "redo_status", "redo_retry"], "The review card adds the room's redo rows, as the room's cards do")
	_check(RoomActions.TURN_REDO_ACTIONS == RoomActions.REDO_ACTIONS + ["redo_self"], "Pause and a turn ending's card add Play last turn again too, from the one rule set")
	var solo_paused := func(name: String, _state: String) -> bool: return name in ["solo", "redo_self"]
	var hard_paused := func(name: String, _state: String) -> bool: return name in ["solo", "redo_self", "hard"]
	_check(RoomActions.applies("redo_self", solo_paused) and not RoomActions.TURN_REDO_ACTIONS.any(func(id: String) -> bool: return RoomActions.applies(id, hard_paused)), "Play last turn again shows when it may and never in a hard run")
	# The looks that were screen code: the taller cream Record, the icon rows,
	# the invitation field and Share's line, and the Notifications heading.
	var record := RoomActions.look("ready_panel", "primary", false)
	_check(record.cream and record.icon and record.height == 64 and RoomActions.look("ready_panel", "primary", true).height == 54, "A panel's primary rows are cream, with an icon, 64 tall (54 on a short screen)")
	_check(RoomActions.look("waiting_panel", "pair", false).fill and RoomActions.look("ready_panel", "turn", false).height == 52 and RoomActions.look("ready_panel", "header", false).icon_only, "Outlined panel rows are 52 tall, the last line's rows share it, and the header is icon only")
	_check(not RoomActions.look("ready_panel", "turn", false).cream and not RoomActions.look("complete_panel", "pair", false).cream and not RoomActions.look("ready_card", "turn", false).has("cream"), "Turn and pair rows stay outlined under the cream Record; a card row keeps its own look")
	_check(RoomActions.look("ready_panel_invite", "invite", false).field == 56 and RoomActions.look("ready_panel_invite", "invite", true).field == 50 and not RoomActions.look("ready_panel_invite", "invite", false).has("line"), "The panel's invitation field is 56 tall (50 short) and Share has no line under it")
	var card := RoomActions.look("waiting_card", "turn", true)
	_check(card.height == 50 and card.field == 52 and card.line and card.heading and not card.has("icon"), "Every card slot draws plain 50 tall rows, the 52 field, Share's line and the Notifications heading")
	_check(RoomActions.look("waiting_card", "more", false) == RoomActions.look("ready_card", "invite", false), "Card slots share one look")
	_check(RoomActions.ACTIONS.alerts.get("heading", false) and RoomActions.label("alerts") == "Notifications" and RoomActions.ACTIONS.share.line == RoomActions.SHARE_SCOPE, "Turn alerts head their card rows; Share's line is its scope")
	var source := FileAccess.get_file_as_string("res://relay_preview.gd")
	var body := source.substr(source.find("func _add_room_action("), source.find("## Widget rows") - source.find("func _add_room_action("))
	_check(not body.is_empty() and not body.contains("_room_state ==") and not body.contains("match id") and not body.contains("id =="), "Drawing a row reads the table, with no per-state or per-id branches")

## Rows apply when their facts hold, read in order and only as far as needed;
## each state's slot filters to what the hand-built panel showed.
func _facts() -> void:
	var read: Array[String] = []
	var none := func(name: String, _state: String) -> bool:
		read.append(name)
		return false
	_check(RoomActions.shown("ready_card", "turn", none) == ["record", "back"], "With no facts the ready card is Record and Back")
	_check(not read.has("pending") and not read.has("watchable"), "Facts after a failed one are not read")
	var solo := _facts_from({"solo": true, "redo_self": true, "start_over_ask": true})
	_check(RoomActions.panel_state("ready", solo) == "ready_panel", "A solo turn is the room's my turn column")
	_check(RoomActions.shown("ready_panel", "primary", solo) == ["record"] and RoomActions.shown("ready_panel", "turn", solo) == ["redo_self"] and RoomActions.shown("ready_panel", "pair", solo).is_empty() and RoomActions.shown("ready_panel", "last", solo) == ["start_over"], "A solo saved turn: Record, Play my turn again, then Start over last")
	_check(RoomActions.shown("ready_card", "turn", solo) == ["record", "redo_self", "start_over", "back"], "Its narrow card: Record, Play my turn again, Start over, Back")
	_check(RoomActions.shown("ready_panel", "turn", _facts_from({"solo": true, "replacing": true})) == ["redo_self_keep"], "A turn played again: Keep it as it is")
	solo = _facts_from({"solo": true, "watchable": true, "redo_self": true, "start_over_ask": true, "draft": true})
	_check(RoomActions.shown("ready_card", "turn", solo) == ["resume", "record", "redo_self", "local_replays", "start_over", "back"], "A solo draft with a kept stage adds Resume and Replays, with Start over after them")
	_check(RoomActions.shown("ready_panel", "pair", solo) == ["local_replays"], "On the panel Replays has the last line")
	_check(RoomActions.shown("complete_panel", "turn", solo) == ["redo_self"] and RoomActions.shown("complete_panel", "pair", solo) == ["local_replays"] and RoomActions.shown("complete_panel", "last", solo) == ["start_over"] and RoomActions.shown("complete_panel", "primary", solo).is_empty(), "A finished solo chapter: Play my turn again, Replays, then Start over")
	_check(RoomActions.shown("complete", "turn", solo) == ["redo_self", "local_replays", "start_over", "back"], "Its narrow card adds Back")
	var ended := _facts_from({"solo": true, "ending": true, "redo_self": true})
	_check(RoomActions.shown("complete_panel", "turn", ended) == ["ending", "redo_self"] and RoomActions.shown("complete", "turn", ended)[0] == "ending", "A finished chapter with an ending scene offers it again first")
	var hard_solo := _facts_from({"solo": true, "hard": true, "redo_self": true, "start_over_ask": true})
	_check(RoomActions.shown("ready_panel", "turn", hard_solo).is_empty() and RoomActions.shown("complete", "turn", hard_solo) == ["hard_again", "back"], "A hard run offers neither")
	var host := _facts_from({"online": true, "invited": true, "share": true, "my_turn": true, "photo": true, "about": true, "options": true})
	_check(RoomActions.panel_state("ready", host) == "ready_panel_invite", "A host before the friend joins is on the invite column")
	_check(RoomActions.shown("ready_panel_invite", "invite", host) == ["copy_code", "share"], "A host before the friend joins copies the code and shares inline")
	_check(RoomActions.shown("ready_panel_invite", "primary", host) == ["record"] and RoomActions.shown("ready_panel_invite", "pair", host) == ["photo"], "Then Record, and the one option left (Photo) as its own button, with no Room options sheet")
	_check(RoomActions.shown("ready_panel_invite", "header", host) == ["refresh"], "The ready panel keeps Refresh in its header")
	_check(RoomActions.shown("ready_panel_invite", "options", host) == ["copy_code", "share", "photo"] and RoomActions.option_ids("ready_panel_invite", host) == ["photo"], "Room options never repeats the invitation buttons the panel already shows")
	var lobby := _facts_from({"online": true, "invited": true, "share": true, "my_turn": true})
	_check(RoomActions.option_ids("ready_panel_invite", lobby).is_empty(), "In the lobby, where Copy invitation code and Share are buttons, Room options has nothing to list, so its button is not shown")
	var mid_game := _facts_from({"online": true, "joined": true, "share": true, "my_turn": true})
	_check(RoomActions.option_ids("ready_panel", mid_game) == ["share"], "Mid-game, where they are not on screen, Room options offers Share")
	_check(RoomActions.option_columns("ready_panel", _facts_from({"online": true, "joined": true, "share": true, "watchable": true})) == [[{"section": "invite", "ids": ["share"], "bare": true}], [{"section": "turns", "ids": ["replays"], "bare": true}]], "A sheet of two rows lays them side by side in one row")
	var guest := _facts_from({"online": true, "joined": true, "redo": true, "my_turn": true, "watchable": true, "photo": true, "about": true, "safety": true, "options": true})
	_check(RoomActions.panel_state("ready", guest) == "ready_panel", "A guest's turn is the my turn column")
	_check(RoomActions.shown("ready_panel", "primary", guest) == ["record"] and RoomActions.shown("ready_panel", "turn", guest).is_empty() and RoomActions.shown("ready_panel", "pair", guest) == ["room_options"], "My turn shows only Record and Room options")
	_check(RoomActions.shown("ready_panel", "options", guest) == ["replays", "photo", "safety"], "My turn's Room options: Replays, Photo, Report (Ask for a redo is on the turn card)")
	var waiting := _facts_from({"online": true, "joined": true, "notifications": true, "share": true, "redo": true, "watchable": true, "photo": true, "about": true, "safety": true, "options": true})
	_check(RoomActions.panel_state("waiting", waiting) == "waiting_panel", "A host waiting with a friend is the waiting column")
	_check(RoomActions.shown("waiting_panel", "primary", waiting) == ["notify"] and RoomActions.shown("waiting_panel", "pair", waiting) == ["room_options", "your_rooms"], "Waiting with a friend: Notify, then Room options beside Your rooms")
	_check(RoomActions.shown("waiting_panel", "options", waiting) == ["share", "replays", "photo", "safety"] and RoomActions.option_ids("waiting_panel", waiting) == ["share", "replays", "photo", "safety"], "Waiting Room options: Share, Replays, Photo, Report (Notify is never in the sheet; it is the panel's own button)")
	var columns := RoomActions.option_columns("waiting_panel", waiting)
	_check(columns == [[{"section": "invite", "ids": ["share"]}], [{"section": "turns", "ids": ["replays", "photo"]}, {"section": "safety", "ids": ["safety"]}]], "Room options puts Invite on the left, Turns and Safety on the right: " + str(columns))
	_check(RoomActions.shown("waiting_card", "turn", waiting) == ["notify", "refresh", "share"], "The narrow waiting card keeps Refresh in its list, and a friend's request only when there is one")
	_check(RoomActions.shown("waiting_card", "more", waiting) == ["replays", "safety", "photo", "back"], "The narrow waiting card ends with Replays, Report, Photo and Back")
	# A partner who is not a friend: Add friend under Room partner, on the left;
	# once sent, Request sent in its place. Never in solo play.
	var addable := _facts_from({"online": true, "joined": true, "notifications": true, "share": true, "redo": true, "watchable": true, "photo": true, "about": true, "safety": true, "options": true, "partner_addable": true})
	_check(RoomActions.option_ids("waiting_panel", addable) == ["share", "replays", "photo", "add_friend", "safety"], "A partner who is not a friend: Room options offers Add friend")
	_check(RoomActions.option_columns("waiting_panel", addable)[0] == [{"section": "invite", "ids": ["share"]}, {"section": "partner", "ids": ["add_friend"]}], "Add friend sits under Room partner in the left column")
	var requested := _facts_from({"online": true, "joined": true, "my_turn": true, "about": true, "safety": true, "options": true, "partner_requested": true})
	_check(RoomActions.shown("ready_panel", "options", requested) == ["friend_requested", "safety"], "Once sent, Request sent takes its place")
	_check(RoomActions.shown("waiting_card", "more", addable) == ["replays", "add_friend", "safety", "photo", "back"], "The narrow waiting card offers it too")
	_check(RoomActions.shown("complete", "turn", _facts_from({"online": true, "partner_addable": true})) == ["new_room", "add_friend", "back"], "and the finished chapter's card")
	_check(not RoomActions.shown("complete", "turn", _facts_from({"solo": true, "partner_addable": true})).has("add_friend"), "Solo play never offers it")
	var before_join := _facts_from({"online": true, "invited": true, "notifications": true, "share": true, "photo": true, "about": true, "options": true})
	_check(RoomActions.panel_state("waiting", before_join) == "waiting_panel_invite", "A host waiting before the friend joins is the waiting invite column")
	_check(RoomActions.shown("waiting_panel_invite", "invite", before_join) == ["copy_code"] and RoomActions.shown("waiting_panel_invite", "primary", before_join) == ["share"], "Before the friend joins, the code and a cream Share")
	_check(RoomActions.shown("waiting_panel_invite", "turn", before_join) == ["notify"] and RoomActions.option_ids("waiting_panel_invite", before_join) == ["photo"] and RoomActions.shown("waiting_panel_invite", "pair", before_join) == ["photo", "your_rooms"], "Before the friend joins, Notify is its own button; the one option left (Photo) is a button too, so there is no Room options sheet")
	var answer := _facts_from({"online": true, "joined": true, "redo": true, "redo_accept": true, "alerts": true, "notifications": true, "about": true, "options": true})
	_check(RoomActions.shown("waiting_panel", "primary", answer) == ["redo_play"] and RoomActions.shown("waiting_panel", "turn", answer) == ["redo_keep"], "A friend's redo request leads the waiting panel: Play my turn again, then Keep it as it is")
	_check(RoomActions.shown("waiting_panel", "status", answer).is_empty() and RoomActions.shown("waiting_panel", "options", answer).is_empty(), "The request replaces the alerts lines, and the panel has no Room options")
	var ask := _facts_from({"online": true, "joined": true, "redo": true, "redo_ask": true, "my_turn": true})
	_check(RoomActions.shown("ready_panel", "turn", ask) == ["redo"] and RoomActions.shown("ready_card", "turn", ask).has("redo"), "The second player asks from the turn card")
	var asked := _facts_from({"online": true, "joined": true, "redo": true, "redo_answered": true, "my_turn": true})
	_check(RoomActions.shown("ready_panel", "turn", asked) == ["redo_status"], "Asked or kept takes the button's place")
	_check(RoomActions.shown("ready_panel", "turn", _facts_from({"online": true, "hard": true, "redo": true, "redo_ask": true})).is_empty(), "Never in a hard run")
	_check(RoomActions.shown("waiting_panel", "turn", _facts_from({"online": true, "redo_unsettled": true})) == ["redo_retry"], "A request whose reply was lost keeps Retry request")
	var pending_before_join := _facts_from({"online": true, "invited": true, "share": true, "pending": true, "about": true, "options": true})
	_check(RoomActions.shown("waiting_panel_pending", "invite", pending_before_join) == ["copy_code"] and RoomActions.option_ids("waiting_panel_pending", pending_before_join) == ["share"], "A pending turn before the friend joins keeps the code inline and lists Share in Room options")
	var pending := _facts_from({"online": true, "joined": true, "pending": true, "held": true, "watchable": true, "about": true, "safety": true, "options": true})
	_check(RoomActions.panel_state("waiting", pending) == "waiting_panel_pending" and RoomActions.panel_state("ready", pending) == "ready_panel", "A sent turn without a receipt is the pending column")
	_check(RoomActions.shown("waiting_panel_pending", "primary", pending) == ["check_saved"] and RoomActions.shown("waiting_panel_pending", "turn", pending) == ["keep_held"], "A held turn: Check status, then keep it")
	_check(RoomActions.shown("waiting_panel_pending", "options", pending) == ["replays", "safety"] and RoomActions.shown("waiting_panel_pending", "header", pending).is_empty(), "A pending turn's Room options: Replays, Report; no Refresh")
	var online_done := _facts_from({"online": true, "watchable": true, "safety": true})
	_check(RoomActions.shown("complete", "turn", online_done) == ["replays", "new_room", "safety", "back"], "A finished room: Replays, New room, Report, Back")
	var source := FileAccess.get_file_as_string("res://relay_preview.gd")
	var names := {}
	for id: String in RoomActions.ACTIONS:
		for name: String in RoomActions.ACTIONS[id].when: names[name.trim_prefix("!")] = true
	for name: String in names.keys() + ["my_turn"]:
		_check(source.contains("\t\t\"%s\": return " % name), "The room screen reads the fact: " + name)

## Labels come from the shared buttons or the row.
func _labels() -> void:
	_check(RoomActions.label("record") == "Record" and RoomActions.label("refresh") == "Refresh", "Shared buttons keep their own labels")
	_check(RoomActions.label("share") == "Share current room" and RoomActions.SHARE_SCOPE == "All friends", "Share keeps its labels")
	_check(RoomActions.label("redo_self") == "Play last turn again" and RoomActions.label("start_over") == "Start over", "Solo and rooms share Play my turn again and Start over")
	_check(RoomActions.label("redo") == "Ask for a redo" and RoomActions.label("redo_play") == "Play last turn again" and RoomActions.label("redo_keep") == "Keep it as it is" and RoomActions.label("redo_retry") == "Retry request", "The redo rows' labels")
	for path: String in ["res://presentation/friends_screen.gd"]:
		var text := FileAccess.get_file_as_string(path)
		_check(not text.contains("\"Share current room\"") and not text.contains("\"All friends\"") and not text.contains("\"Ask for a redo\"") and not text.contains("\"Play my turn again\""), "Uses the table's Share and redo labels: " + path)

## The solo relay chapter's panel draws the table's rows, in order.
func _solo_cards() -> void:
	var path := "user://room-actions-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	paths.append(path)
	_check(Retained.seed(path, Registry.RELAY), "Seed the published older journal")
	var app: Node = load(Registry.solo_scene(Registry.RELAY)).instantiate()
	app.chapter_key = Registry.RELAY
	app.journey = Journey.new(path, null, Registry.RELAY)
	app.settings = SETTINGS.duplicate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	for frame in range(3): await process_frame
	_check(_texts(app) == ["Record", "Start over"], "The older rules' first turn: Record, Start over: " + str(_texts(app)))
	_check(_texts(app) == _table_texts(app, "ready_panel", PANEL_ROWS), "The first panel is exactly the table's rows")
	_check(app.journey.accept_recording(_fixture("relay-a")), "The first turn is saved")
	app._show_ready()
	_check(_texts(app) == ["Record", PlayerCopy.REDO_PLAY_AGAIN, "Start over"], "The second turn's panel follows the table: " + str(_texts(app)))
	_check(_texts(app) == _table_texts(app, "ready_panel", PANEL_ROWS), "The panel is exactly the table's rows")
	for name: String in ["relay-b", "garden-a", "garden-b"]: _check(app.journey.accept_recording(_fixture(name)), "Saved " + name)
	app._show_ready()
	_check(app.mode == "complete" and _texts(app) == [PlayerCopy.REDO_PLAY_AGAIN, "Replays", "Start over"], "The finished panel follows the table: " + str(_texts(app)))
	_check(_texts(app) == _table_texts(app, "complete_panel", PANEL_ROWS), "The finished panel is exactly the table's rows")
	app.queue_free()
	for frame in range(3): await process_frame

func _table_texts(app: Node, state: String, slots: Array) -> Array:
	var facts: Callable = app._room_facts()
	var texts := []
	for slot: String in slots:
		for id: String in RoomActions.shown(state, slot, facts): texts.append(RoomActions.label(id, facts))
	return texts

func _texts(app: Node) -> Array:
	# The panel's Back is an icon alone.
	return app.overlay.find_children("*", "Button", true, false).filter(func(button: Button): return button.is_visible_in_tree() and not button.text.is_empty()).map(func(button: Button): return button.text)

func _facts_from(values: Dictionary) -> Callable:
	return func(name: String, _state: String) -> bool: return values.get(name, false)

func _fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v2/" + name + ".json"))

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAILED: " + description)
