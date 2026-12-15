extends RefCounted
## Turn endings that are not the usual review: a turn the rules ended early
## (journey tide rules: a spirit drowned, or fell off a stone its water left
## high; the pieces rules: a pip carrying something stepped onto a crossing
## needing both hands and dropped it; a current carried its item away for good), or under open turns the stage's last turn
## (its cap) over without the stage finished, which no pass can follow. Each
## kind is data here; the chapter
## screen shows any of them the same way (relay_preview.gd _show_ending_card,
## _show_ending_beat), so a future failure ending is one more row.
##   badge:  the spirit expression on the ending's badge (spirit_look.gd); a
##           look without it shows the spirit's usual face.
##   picture: what the badge draws beside the spirit, one per kind (ending_badge.gd PICTURES): bubbles for
##           a drowned spirit, a pit for a fall, the item falling, floating off a dock or thrown, a clock, a padlock, a ring arrow.
##   rows:   the card's buttons, row by row: shared action ids
##           (action_buttons.gd), "redo" for the screen's redo actions
##           (Play last turn again, or a friend room's request) and "start_over"
##           for its Start over.
##           Its way home is the card's Home square, as on every card.
##   beat:   physics frames of the beat (badge and line over the dimmed world)
##           before the card; tapping skips it.
## Whether such a turn may be kept (a draft, a replay, an upload) is the
## rules' call (the simulation's keeps_draft()), not the card's.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const KINDS := {
	"drowned": {"badge": &"knocked_out", "picture": "bubbles", "rows": [["try_again"], ["preview", "redo"]], "beat": 30},
	"fell": {"badge": &"dizzy", "picture": "fell_pit", "rows": [["try_again"], ["preview", "redo"]], "beat": 30},
	"dropped": {"badge": &"surprised", "picture": "dropped", "rows": [["try_again"], ["preview", "redo"]], "beat": 30},
	# The item drifts away while the beat plays, so it runs long enough to watch it go.
	"floated": {"badge": &"surprised", "picture": "float_dock", "rows": [["try_again"], ["preview", "redo"]], "beat": 120},
	# A throw (the Throw ability) that came down in water or off the map.
	"thrown": {"badge": &"surprised", "picture": "thrown", "rows": [["try_again"], ["preview", "redo"]], "beat": 30},
	# Hard mode's own endings (hard_mode_view.gd REASON_KINDS): a turn the run could not keep, a stage started over.
	"slipped": {"badge": &"annoyed", "picture": "slip_lock", "rows": [["try_again"], ["preview", "redo"]], "beat": 30},
	"started_over": {"badge": &"annoyed", "picture": "again", "rows": [["try_again"], ["preview", "redo"]], "beat": 30},
	"last_turn": {"badge": &"sad", "picture": "clock", "rows": [["try_again"], ["preview", "redo"], ["start_over"]], "beat": 30},
}
## Each spirit's colour on a badge, as the world draws them.
const SLOT_COLORS: Dictionary = preload("res://presentation/spirit_look.gd").SLOT_COLOR_NAMES

## The ending a snapshot shows, or {} for the usual review:
## {"kind", "slot" (whose spirit), "line" (the editable line), ...KINDS[kind]}.
## solo: the partner is the player's own memory (PlayerCopy solo wording).
## world: the world showing it, which names a dropped item's crossing
## (hands_crossing: ladder, rope ladder, wheel or rope bridge); without one
## it is a ladder.
static func of(snapshot: Dictionary, solo: bool, world: Object = null) -> Dictionary:
	var drowned: Dictionary = snapshot.get("drowned", {})
	if drowned.is_empty(): return _last_turn(snapshot)
	var kind := "floated" if drowned.has("floated") else "thrown" if drowned.has("thrown") else "dropped" if drowned.has("dropped") else "fell" if drowned.has("fell") else "drowned"
	var ending: Dictionary = KINDS[kind].duplicate(true)
	ending.kind = kind
	ending.slot = str(drowned.get("slot", ""))
	ending.color = SLOT_COLORS.get(ending.slot, "peach")
	ending.line = PlayerCopy.from_canonical(str(snapshot.get("commit_reason", "")), solo)
	if kind == "floated": ending.line = PlayerCopy.floated_line(str(drowned.floated))
	if kind == "thrown": ending.line = PlayerCopy.thrown_line(str(drowned.thrown))
	if kind == "dropped":
		var route := str(drowned.get("route", ""))
		var crossing := str(world.call("hands_crossing", route)) if world != null and world.has_method("hands_crossing") else "ladder"
		ending.line = PlayerCopy.dropped_line(ending.slot == str(snapshot.get("active_slot", "")), solo, str(drowned.dropped), crossing)
	return ending

## The card a missed jump in an ending scene shows (presentation/ending_player.gd's `failed`): the fall's own card, with
## its badge and line, and only its Try again (which plays the ending over). `slot` is the pip that fell in.
static func ending_fell(slot: String) -> Dictionary:
	var ending: Dictionary = KINDS.fell.duplicate(true)
	ending.kind = "fell"
	ending.slot = slot
	ending.color = SLOT_COLORS.get(slot, "peach")
	ending.line = PlayerCopy.from_canonical("Your pip fell! Try again?")
	ending.rows = [["try_again"]]
	return ending

## The stage's last turn over with the stage not finished: no pass may follow
## it (the snapshot's must_finish, core/physical/runtime.gd), so the turn is
## played again or an earlier one is taken back. {} for any other turn.
static func _last_turn(snapshot: Dictionary) -> Dictionary:
	if not bool(snapshot.get("must_finish", false)) or not bool(snapshot.get("finished", false)) or bool(snapshot.get("complete", false)) or bool(snapshot.get("passed", false)): return {}
	var ending: Dictionary = KINDS.last_turn.duplicate(true)
	ending.kind = "last_turn"
	ending.slot = str(snapshot.get("active_slot", ""))
	ending.color = SLOT_COLORS.get(ending.slot, "peach")
	ending.line = PlayerCopy.OPEN_TURNS_OUT_OF_TURNS
	return ending

## The line split after its first sentence, for a two-tone title:
## ["Oh no, you drowned!", "Try again?"], or [line, ""].
static func line_parts(line: String) -> Array:
	for mark: String in ["! ", "? ", ". "]:
		var at := line.find(mark)
		if at >= 0 and at + 2 < line.length(): return [line.left(at + 1), line.substr(at + 2)]
	return [line, ""]
