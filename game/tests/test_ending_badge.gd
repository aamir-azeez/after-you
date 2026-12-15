extends SceneTree
## The round badge on a turn-ending card (presentation/ending_badge.gd): every way a
## turn ends (turn_endings.gd KINDS) names its own picture, each picture exists, and
## the Hard run band reaches the same pictures for its reasons. Bubbles are the
## drowned picture only.
const TurnEndings = preload("res://presentation/turn_endings.gd")
const EndingBadge = preload("res://presentation/ending_badge.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardModeView = preload("res://presentation/hard_mode_view.gd")
## The picture each turn ending shows (the owner's picks from hard-badge options-2).
const PICKED := {"drowned": "bubbles", "fell": "fell_pit", "dropped": "dropped", "floated": "float_dock", "thrown": "thrown", "slipped": "slip_lock", "started_over": "again", "last_turn": "clock"}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func _run() -> void:
	var seen := {}
	for kind: String in TurnEndings.KINDS:
		var picture := str(TurnEndings.KINDS[kind].get("picture", ""))
		_check(EndingBadge.PICTURES.has(picture), "%s names a real picture: '%s'" % [kind, picture])
		_check(not seen.has(picture), "%s has its own picture, not %s's" % [kind, seen.get(picture, "")])
		seen[picture] = kind
		var badge := EndingBadge.new()
		var ending: Dictionary = TurnEndings.KINDS[kind].duplicate(true)
		ending.color = "peach"
		badge.setup(ending, 118.0)
		_check(badge.has_method("_draw_" + str(EndingBadge.PICTURES[picture].draw)), "%s's picture has a drawing" % kind)
		badge.free()
	for kind: String in PICKED:
		_check(str(TurnEndings.KINDS[kind].picture) == PICKED[kind], "%s shows its picked picture %s" % [kind, PICKED[kind]])
	_check(EndingBadge.PICTURES.size() == PICKED.size(), "Exactly the picked pictures exist, no removed one is left behind")
	_check(str(TurnEndings.KINDS.slipped.badge) == "annoyed" and str(TurnEndings.KINDS.fell.badge) == "dizzy" and str(TurnEndings.KINDS.floated.badge) == "surprised", "Slipped looks annoyed, fell dizzy, floated surprised")
	for reason: String in HardMode.REASONS:
		var badge: Dictionary = HardModeView.failure_badge({"reason": reason, "by": "friend"})
		_check(EndingBadge.PICTURES.has(str(badge.get("picture", ""))) and badge.color == "mint", "Hard reason %s shows a real picture" % reason)
	_check(HardModeView.failure_badge({"reason": "drowned"}).picture == "bubbles" and HardModeView.failure_badge({"reason": "dropped"}).picture == "dropped", "Hard drowned and dropped match the card's")
	var pictures := {}
	for reason: String in HardMode.REASONS:
		var picture := str(HardModeView.failure_badge({"reason": reason}).picture)
		_check(not pictures.has(picture), "Hard reason %s has its own picture, not %s's" % [reason, pictures.get(picture, "")])
		pictures[picture] = reason
	_check(HardModeView.failure_badge({"reason": "failed_turn"}).picture == "slip_lock" and HardModeView.failure_badge({"reason": "retry"}).picture == "again", "Hard failed_turn slips and retry shows the ring arrow, neither a fall")
	print("AFTER YOU ENDING BADGE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
