extends RefCounted
## The in-chapter room's actions: one row per action, and where each room panel
## state shows it. relay_preview.gd draws a state by walking its slots in order;
## this table owns which actions appear, their order, their labels, their
## icons, when they apply and how each slot draws
## them (LOOKS). room_page_flow.gd action_hooks() holds each row's handler, as
## method references that test_room_action_hooks.gd checks.
##
## Moving a plain row is moving its id between two lists of one state in
## LAYOUT, for example from "turn" to "pair" in "waiting_panel".
## A widget row (the invitation code field or button, Share, Turn alerts' status
## line) has a screen hook that builds and wires it.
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
##   icon: its icon on the wide room panel (a strip action is icon only);
##   a shared button brings its own.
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
	"copy_code": {"text": "Copy invitation code", "icon": preload("res://assets/ui/social/copy.svg"), "when": ["invited", "!joined"]},
	"copy_code_button": {"text": "Copy invitation code", "when": ["invited", "!joined"]},
	"share": {"text": SHARE, "icon": preload("res://assets/ui/social/share-network.svg"), "line": SHARE_SCOPE, "when": ["share"]},
	"check_saved": {"button": "check_saved", "when": ["pending"]},
	"keep_held": {"text": PlayerCopy.RELAY_PREVIEW_D4FF2D8D4CDF, "when": ["held"]},
	"alerts": {"text": "Notifications", "heading": true, "when": ["!pending", "alerts", "!redo_accept"]},
	"notify": {"text": PlayerCopy.MAIN_C4B947AAAE59, "primary": true, "icon": preload("res://assets/ui/whats_new/bell.svg"), "when": ["!pending", "notifications", "!redo_accept"]},
	# A finale left for the lobby (relay_preview._to_lobby) goes on from here.
	"go_on": {"button": "continue", "when": ["finale_held"]},
	"resume": {"button": "resume", "bind": ["resume"], "when": ["draft"]},
	"record": {"button": "record", "bind": ["record"], "when": ["!resume_only"]},
	"replays": {"button": "replays", "when": ["online", "watchable"]},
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
	"photo": {"text": "Photo for your last contribution", "icon": preload("res://assets/ui/room/camera.svg"), "with_receipt": true, "when": ["online", "photo"]},
	# A finished solo hard run starts again from its first stage (services/hard_mode.gd).
	"hard_again": {"text": PlayerCopy.HARD_AGAIN, "primary": true, "when": ["hard", "solo"]},
	# A finished chapter with an ending scene plays it again (presentation/ending_flow.gd).
	"ending": {"text": PlayerCopy.ENDING_WATCH, "icon": preload("res://assets/ui/play.svg"), "when": ["ending", "!finale_held"]},
	# A duel's finished room leads to its duel (result, times, their run) in place of a new room.
	"duel_result": {"text": PlayerCopy.DUELS_SEE_RESULT, "primary": true, "when": ["duel"]},
	"new_room": {"text": "New room", "primary": true, "when": ["online", "!duel"]},
	# A room partner who is not a friend yet: the ordinary friend request
	# (services/partner_friends.gd), then "Request sent" until they answer.
	"add_friend": {"text": PlayerCopy.ROOM_ADD_FRIEND, "icon": preload("res://assets/ui/social/plus.svg"), "when": ["online", "partner_addable"]},
	"friend_requested": {"text": PlayerCopy.ROOM_FRIEND_REQUESTED, "icon": preload("res://assets/ui/check.svg"), "when": ["online", "partner_requested"]},
	"safety": {"text": PlayerCopy.REPORT_OR_BLOCK, "icon": Icons.REPORT, "when": ["online", "safety"]},
	# The panel's two icon buttons beside the partner's name: the shared report pop-up, and Block's question.
	"report": {"text": PlayerCopy.ROOM_REPORT, "icon": Icons.REPORT, "when": ["online", "safety"]},
	"block": {"text": PlayerCopy.ROOM_BLOCK, "icon": preload("res://assets/ui/room/block.svg"), "when": ["online", "safety"]},
	# The finished level's board, over the end card (friends_flow.gd open_leaderboard_over).
	"leaderboard": {"text": PlayerCopy.LEADERBOARDS, "icon": Icons.LEADERBOARD, "when": ["online", "leaderboard"]},
	"back": {"button": "back", "when": []},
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
	"strip": {"icon_only": true},
	"status": {},
	"invite": {"icon": true, "height": [64, 54], "field": [56, 50], "field_font": [18, 18], "copy_width": [124, 124]},
	"primary": {"icon": true, "cream": true, "height": [64, 54]},
	"turn": {"icon": true, "cream": false, "height": [52, 52]},
	"pair": {"icon": true, "cream": false, "fill": true, "height": [52, 52]},
	"last": {"icon": true, "cream": false, "height": [52, 52]},
}

## state: {slot: action ids in screen order}. A state is drawn slot by slot.
## Panel states (the wide side panel of an online room) use:
##   strip: the icon buttons at the right of
##   the friend strip's name row; status: lines under the waiting
##   heading; invite: under the friend strip; primary: the cream actions;
##   turn: outlined rows; pair: the last line, whose rows share it.
## A panel state is one column of the owner's mapping: my turn (a solo
## chapter's too), my turn before the friend joins, waiting, waiting before the
## friend joins, a sent turn with no receipt yet (panel_state picks it), and the
## finished chapter.
## Card states are the centred card (any room or solo chapter on a narrow
## screen) and use invite, turn and, after the sync status line, more.
const LAYOUT := {
	"ready_panel": {
		"strip": ["report", "block"],
		"primary": ["start_over_agree", "resume", "record"],
		"turn": ["start_over_keep", "redo_self_keep", "redo_self", "redo", "redo_status", "redo_retry"],
		"pair": ["replays", "local_replays"],
		"last": ["start_over", "start_over_status"],
	},
	"ready_panel_invite": {
		"strip": ["report", "block"],
		"invite": ["copy_code", "share"],
		"primary": ["resume", "record"],
	},
	"waiting_panel": {
		"strip": ["report", "block"],
		"status": ["alerts"],
		"primary": ["redo_play", "start_over_agree", "redo_self", "notify"],
		"turn": ["redo_keep", "start_over_keep", "redo_retry"],
		"pair": ["replays"],
		"last": ["start_over", "start_over_status"],
	},
	"waiting_panel_invite": {
		"strip": ["report", "block"],
		"status": ["alerts"],
		"invite": ["copy_code"],
		"primary": ["share"],
		"turn": ["notify"],
	},
	"waiting_panel_pending": {
		"strip": ["report", "block"],
		"invite": ["copy_code"],
		"primary": ["check_saved"],
		"turn": ["keep_held"],
		"pair": ["replays"],
	},
	"ready_card": {
		"invite": ["copy_code_button", "share"],
		"turn": ["start_over_agree", "start_over_keep", "redo_self_keep", "resume", "record", "redo_self", "redo", "redo_status", "redo_retry", "local_replays", "add_friend", "friend_requested", "safety", "photo", "start_over", "start_over_status", "back"],
	},
	"waiting_card": {
		"invite": ["copy_code"],
		"turn": ["check_saved", "keep_held", "redo_play", "redo_keep", "start_over_agree", "start_over_keep", "redo_self", "redo_retry", "alerts", "notify", "share"],
		"more": ["replays", "add_friend", "friend_requested", "safety", "photo", "start_over", "start_over_status", "back"],
	},
	"complete_panel": {
		"strip": ["report", "block"],
		"primary": ["go_on", "hard_again", "duel_result", "new_room"],
		"turn": ["ending", "redo_self"],
		"pair": ["replays", "local_replays", "leaderboard"],
		"last": ["start_over"],
	},
	"complete": {
		"turn": ["go_on", "hard_again", "ending", "redo_self", "replays", "local_replays", "duel_result", "new_room", "leaderboard", "add_friend", "friend_requested", "safety", "photo", "start_over", "back"],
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
		if applies(id, fact, state): ids.append(id)
	return ids

static func applies(id: String, fact: Callable, state: String = "") -> bool:
	for name: String in ACTIONS[id].when:
		if name.begins_with("!") == bool(fact.call(name.trim_prefix("!"), state)): return false
	return true

static func label(id: String, fact: Callable = Callable()) -> String:
	# With a saved draft, the record row starts that turn over.
	if id == "record" and fact.is_valid() and bool(fact.call("draft", "")): return "Restart turn"
	var row: Dictionary = ACTIONS[id]
	return str(ActionButtons.DEFINITIONS[row.button].label) if row.has("button") else str(row.text)

## A row's icon: its own, or its shared button's.
static func icon(id: String) -> Texture2D:
	var row: Dictionary = ACTIONS[id]
	if row.has("icon"): return row.icon
	return ActionButtons.ICONS[ActionButtons.DEFINITIONS[row.button].icon] if row.has("button") else null
