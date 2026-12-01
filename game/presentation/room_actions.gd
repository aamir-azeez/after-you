extends RefCounted
## The in-chapter room's actions: one row per action, and where each room panel
## state shows it. relay_preview.gd draws a state by walking its slots in order;
## this table owns which actions appear, their order, their labels, their
## icons, their Room options section, when they apply and how each slot draws
## them (LOOKS). The screen's _room_action_hooks() holds each row's handler, as
## method references, so renaming a handler is a parse error.
##
## Moving a plain row is moving its id between two lists of one state in
## LAYOUT, for example from "turn" to "options" in "waiting_panel". Room options
## lists every row of a state's options slot that applies, grouped by its
## section, so a row may also sit in a panel slot of the same state.
## A widget row (the invitation code field or button, Share, Turn alerts' status
## line, Room options) has a screen hook that builds and wires it. In Room
## options the invitation code and Share answer on their own row, so they also
## have a hook that wires that row.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const ActionButtons = preload("res://presentation/action_buttons.gd")

# Shared with the Friends screen.
const SHARE := "Share current room"
const SHARE_SCOPE := "All friends"
const SHARED := "Shared with friends"
const STOP_SHARING := "Stop sharing room"
const ASK_FOR_REDO := PlayerCopy.REDO_ASK
const PLAY_AGAIN := PlayerCopy.REDO_PLAY_AGAIN
const KEEP_TURN := PlayerCopy.REDO_KEEP
const RETRY_REQUEST := PlayerCopy.REDO_RETRY
const RETRY_ICON := preload("res://assets/ui/retry.svg")

## id: the action.
##   button: an action_buttons.gd id (its label, icon and look), or
##   text: the label of a plain card button, primary: its cream look on a card.
##   icon: its icon on the wide room panel and in Room options (a header action
##   is icon only); a shared button brings its own.
##   section: its Room options group (SECTIONS); a row in an options slot has one.
##   bind: the arguments its handler (the screen's run hook) takes;
##   with_receipt: the handler also takes the turn receipt the row was drawn for.
##   line: a line under the row where its slot's look shows lines.
##   alert: on the panel, a coral edge while the row waits for an answer.
##   quiet: a destructive row kept out of the way (ControlTheme.danger_quiet), listed last.
##   danger: the coral button of an action that removes things (ControlTheme.danger).
##   heading: where its slot's look shows headings, its label heads it, above
##   a divider.
##   when: facts the screen must report true, in order ("!" negates).
const ACTIONS := {
	"copy_code": {"text": "Copy invitation code", "icon": preload("res://assets/ui/social/copy.svg"), "section": "invite", "when": ["invited", "!joined"]},
	"copy_code_button": {"text": "Copy invitation code", "when": ["invited", "!joined"]},
	"share": {"text": SHARE, "icon": preload("res://assets/ui/social/share-network.svg"), "line": SHARE_SCOPE, "section": "invite", "when": ["share"]},
	"check_saved": {"button": "check_saved", "when": ["pending"]},
	"keep_held": {"text": PlayerCopy.RELAY_PREVIEW_D4FF2D8D4CDF, "when": ["held"]},
	"alerts": {"text": "Notifications", "heading": true, "when": ["!pending", "alerts", "!redo_accept"]},
	"notify": {"text": PlayerCopy.MAIN_C4B947AAAE59, "primary": true, "icon": preload("res://assets/ui/whats_new/bell.svg"), "section": "turns", "when": ["!pending", "notifications", "!redo_accept"]},
	"resume": {"button": "resume", "bind": ["resume"], "when": ["draft"]},
	"record": {"button": "record", "bind": ["record"], "when": ["!resume_only"]},
	"refresh": {"button": "refresh", "icon": preload("res://assets/ui/social/arrows-clockwise.svg"), "when": ["online", "!pending"]},
	"replays": {"button": "replays", "section": "turns", "when": ["online", "watchable"]},
	"local_replays": {"button": "replays", "when": ["solo", "watchable"]},
	# A friend's redo request (presentation/redo_flow.gd): one tap plays the
	# turn again, or the turn is kept. It leads the waiting panel.
	"redo_play": {"text": PLAY_AGAIN, "primary": true, "icon": preload("res://assets/ui/play.svg"), "when": ["!hard", "redo", "redo_accept"]},
	"redo_keep": {"text": KEEP_TURN, "when": ["!hard", "redo", "redo_accept"]},
	# The second player asks; then the row says what became of it (redo_status).
	"redo": {"text": ASK_FOR_REDO, "icon": preload("res://assets/ui/whats_new/people.svg"), "when": ["!hard", "redo", "redo_ask"]},
	# Its row (a widget) reads "Asked Sam" or "Sam kept their turn"; the label names the row.
	"redo_status": {"text": ASK_FOR_REDO, "when": ["!hard", "redo", "redo_answered"]},
	# A request or answer whose reply was lost: its recovery screen (redo_screen.gd).
	"redo_retry": {"text": RETRY_REQUEST, "icon": preload("res://assets/ui/retry.svg"), "alert": true, "when": ["redo_unsettled"]},
	# Play my turn again while the friend has not fetched it, or solo any time after a save
	# (redo_flow.gd replace); while it plays, Keep it as it is goes back to the saved turn.
	"redo_self": {"text": PLAY_AGAIN, "primary": true, "icon": preload("res://assets/ui/play.svg"), "when": ["!hard", "redo_self"]},
	"redo_self_keep": {"text": KEEP_TURN, "when": ["replacing"]},
	# Start over (redo_flow.gd): either player asks; then the row says what became of it
	# (start_over_status), and the friend asked agrees or keeps playing. Solo, it asks
	# itself and the chapter goes back to its first stage.
	"start_over": {"text": PlayerCopy.START_OVER_ASK, "icon": RETRY_ICON, "quiet": true, "when": ["!hard", "start_over_ask"]},
	"start_over_status": {"text": PlayerCopy.START_OVER_ASK, "when": ["!hard", "start_over_answered"]},
	"start_over_agree": {"text": PlayerCopy.START_OVER_AGREE, "primary": true, "icon": RETRY_ICON, "danger": true, "when": ["!hard", "start_over_answer"]},
	"start_over_keep": {"text": PlayerCopy.START_OVER_KEEP, "when": ["!hard", "start_over_answer"]},
	"photo": {"text": "Photo for your last contribution", "icon": preload("res://assets/ui/room/camera.svg"), "section": "turns", "with_receipt": true, "when": ["online", "photo"]},
	# A finished solo hard run starts again from its first stage (services/hard_mode.gd).
	"hard_again": {"text": PlayerCopy.HARD_AGAIN, "primary": true, "when": ["hard", "solo"]},
	# A finished chapter with an ending scene plays it again (presentation/ending_flow.gd).
	"ending": {"text": PlayerCopy.ENDING_WATCH, "icon": preload("res://assets/ui/play.svg"), "when": ["ending"]},
	"new_room": {"text": "New room", "primary": true, "when": ["online"]},
	# A room partner who is not a friend yet: the ordinary friend request
	# (services/partner_friends.gd), then "Request sent" until they answer.
	"add_friend": {"text": PlayerCopy.ROOM_ADD_FRIEND, "icon": preload("res://assets/ui/social/plus.svg"), "section": "partner", "when": ["online", "partner_addable"]},
	"friend_requested": {"text": PlayerCopy.ROOM_FRIEND_REQUESTED, "icon": preload("res://assets/ui/check.svg"), "section": "partner", "when": ["online", "partner_requested"]},
	"safety": {"text": PlayerCopy.REPORT_OR_BLOCK, "icon": Icons.REPORT, "section": "safety", "when": ["online", "safety"]},
	"room_options": {"text": "Room options", "icon": preload("res://assets/ui/room/dots.svg"), "when": ["options"]},
	"your_rooms": {"text": "Your rooms", "icon": preload("res://assets/ui/room/door-exit.svg"), "when": []},
	"back": {"button": "back", "when": []},
}

## Room options groups, in order: the heading and the sheet column each sits
## in. danger draws the section's rows in the coral warning colour.
const SECTIONS := {
	"invite": {"title": PlayerCopy.ROOM_OPTIONS_INVITE, "column": 0},
	"turns": {"title": PlayerCopy.ROOM_OPTIONS_TURNS, "column": 1},
	"partner": {"title": PlayerCopy.ROOM_OPTIONS_PARTNER, "column": 0},
	"safety": {"title": PlayerCopy.ROOM_OPTIONS_SAFETY, "column": 1, "danger": true},
}

## How a slot draws its rows. Every card slot draws "card"; a panel slot draws
## its own. Pairs are [normal, short screen].
##   icon: the row's icon beside its label; icon_only: the icon alone;
##   cream: the primary look (a slot without it takes the row's primary); height: the row's height; field, field_font and
##   copy_width: the invitation code field's height, text size and its Copy
##   button's width; fill: rows share the line's width; line and heading: the
##   row's line and heading (ACTIONS) show.
const LOOKS := {
	"card": {"height": [50, 50], "field": [52, 52], "field_font": [20, 20], "copy_width": [140, 140], "line": true, "heading": true},
	"header": {"icon_only": true},
	"status": {},
	"invite": {"icon": true, "height": [64, 54], "field": [56, 50], "field_font": [18, 18], "copy_width": [124, 124]},
	"primary": {"icon": true, "cream": true, "height": [64, 54]},
	"turn": {"icon": true, "cream": false, "height": [52, 52]},
	"pair": {"icon": true, "cream": false, "fill": true, "height": [52, 52]},
	"last": {"icon": true, "cream": false, "height": [52, 52]},
}

## state: {slot: action ids in screen order}. A state is drawn slot by slot.
## Panel states (the wide side panel of an online room) use:
##   header: icons in the panel's title row; status: lines under the waiting
##   heading; invite: under the friend strip; primary: the cream actions;
##   turn: outlined rows; pair: the last line, whose rows share it; options:
##   the Room options sheet.
## A panel state is one column of the owner's mapping: my turn (a solo
## chapter's too), my turn before the friend joins, waiting, waiting before the
## friend joins, a sent turn with no receipt yet (panel_state picks it), and the
## finished chapter.
## Card states are the centred card (any room or solo chapter on a narrow
## screen) and use invite, turn and, after the sync status line, more.
const LAYOUT := {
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

## Cards outside the room panel (pause, review) add these rows when they apply.
const REDO_ACTIONS := ["redo", "redo_status", "redo_retry"]
## A turn stopped before it was kept (the pause card, a turn ending's card)
## adds them too, and Play last turn again: the turn before it may be what has to change.
const TURN_REDO_ACTIONS := REDO_ACTIONS + ["redo_self"]
## A stage whose last turn ended unfinished (turn_endings.gd "last_turn") offers Start over too.
const START_OVER_ACTIONS := ["start_over", "start_over_status"]

## The wide panel's state for a room screen, "ready" or "waiting".
static func panel_state(screen: String, fact: Callable) -> String:
	if screen == "waiting" and fact.call("pending", ""): return "waiting_panel_pending"
	var invite: bool = fact.call("invited", "") and not fact.call("joined", "")
	return screen + "_panel" + ("_invite" if invite else "")

static func is_panel(state: String) -> bool:
	return state.contains("_panel")

## The look of one slot of one state, its pairs resolved for a short screen
## (see LOOKS). Rows drawn outside a state take no look.
static func look(state: String, slot: String, short: bool) -> Dictionary:
	var resolved := {"short": short}
	var source: Dictionary = LOOKS.get(slot, {}) if is_panel(state) else LOOKS.card
	for key: String in source: resolved[key] = source[key][1 if short else 0] if source[key] is Array else source[key]
	return resolved

## The slots a state draws, in screen order: the first primary-looking row
## among them is the one white action.
const DRAW_ORDER := ["invite", "status", "primary", "turn", "more", "pair", "last"]

## Whether a row wants the primary (white) look in `look`: its slot's cream, or
## its own (a shared button's, or the row's primary).
static func wants_primary(id: String, look: Dictionary) -> bool:
	if look.has("cream"): return bool(look.cream)
	var row: Dictionary = ACTIONS[id]
	if row.has("button"): return bool(ActionButtons.DEFINITIONS[row.button].primary)
	return bool(row.get("primary", false))

## The one row of a state drawn white: the first that wants it, in screen
## order, so the likeliest action leads and the rest stay quiet.
static func lead(state: String, fact: Callable) -> String:
	for slot: String in DRAW_ORDER:
		var slot_look := look(state, slot, false)
		for id: String in shown(state, slot, fact):
			if wants_primary(id, slot_look): return id
	return ""

## The ids of one slot of one state that apply now. `fact(name, state)`
## answers a fact with a bool; facts are read in row order and only as far as
## needed.
static func shown(state: String, slot: String, fact: Callable) -> Array[String]:
	var ids: Array[String] = []
	for id: String in LAYOUT.get(state, {}).get(slot, []):
		if id == "room_options":
			# One option left is no sheet: it shows as a normal button here instead.
			var left := option_ids(state, fact)
			if left.size() == 1:
				ids.append(left[0])
				continue
		if applies(id, fact, state): ids.append(id)
	return ids

## The rows Room options lists for a state: its options slot that apply now and
## are not already a visible button on the screen (a row the panel or card
## draws itself is never repeated in the sheet), so a state whose options are
## all on screen has no Room options button. A sheet never holds one row: that
## row shows as its own button in the room_options place (see shown).
static func option_ids(state: String, fact: Callable) -> Array[String]:
	var visible := {}
	for slot: String in ["header"] + DRAW_ORDER:
		for id: String in LAYOUT.get(state, {}).get(slot, []):
			if id != "room_options" and applies(id, fact, state): visible[id] = true
	return shown(state, "options", fact).filter(func(id: String) -> bool: return not visible.has(id))

## Room options for one state: two columns, each a list of
## {"section": name, "ids": [...]}, sections in SECTIONS order and rows in the
## state's options order. Empty sections are left out.
static func option_columns(state: String, fact: Callable) -> Array:
	var ids := option_ids(state, fact)
	var columns := [[], []]
	# Two rows share one row: one in each column, with no headings.
	if ids.size() == 2: return [[{"section": ACTIONS[ids[0]].get("section", ""), "ids": [ids[0]], "bare": true}], [{"section": ACTIONS[ids[1]].get("section", ""), "ids": [ids[1]], "bare": true}]]
	for section: String in SECTIONS:
		var rows := ids.filter(func(id: String): return ACTIONS[id].get("section", "") == section)
		if not rows.is_empty(): columns[SECTIONS[section].column].append({"section": section, "ids": rows})
	return columns

static func applies(id: String, fact: Callable, state: String = "") -> bool:
	for name: String in ACTIONS[id].when:
		if name.begins_with("!") == bool(fact.call(name.trim_prefix("!"), state)): return false
	return true

static func label(id: String, fact: Callable = Callable()) -> String:
	# A saved draft's record is a second go at a turn already begun.
	if id == "record" and fact.is_valid() and bool(fact.call("draft", "")): return "Record again"
	var row: Dictionary = ACTIONS[id]
	return str(ActionButtons.DEFINITIONS[row.button].label) if row.has("button") else str(row.text)

## A row's icon: its own, or its shared button's.
static func icon(id: String) -> Texture2D:
	var row: Dictionary = ACTIONS[id]
	if row.has("icon"): return row.icon
	return ActionButtons.ICONS[ActionButtons.DEFINITIONS[row.button].icon] if row.has("button") else null
