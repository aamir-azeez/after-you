extends SceneTree
## The one-time report warning: shows once, not again for the same warned_at, again for a newer one,
## and a status without the field shows nothing.
const ReportWarning = preload("res://services/report_warning.gd")
const ReportWarningCard = preload("res://presentation/report_warning_card.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PATH := "user://test-report-warning.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var shown: Array[int] = []
	ReportWarning.listener = func(_owner: String, at: int) -> void: shown.append(at)
	ReportWarning.note("p1", null, PATH)
	ReportWarning.note("p1", {"x": 1}, PATH)
	_check(shown.is_empty(), "An absent or odd warned_at shows nothing")
	ReportWarning.note("p1", 1000, PATH)
	_check(shown == [1000], "A first warned_at shows")
	var root := Control.new()
	get_root().add_child(root)
	var card := ReportWarningCard.show_over(root, "p1", 1000, PATH)
	_check(ReportWarningCard.show_over(root, "p1", 1000, PATH) == card and root.get_child_count() == 1, "It never stacks twice")
	_check(_texts(card).has(PlayerCopy.REPORT_WARNING_BODY) and _texts(card).has("OK"), "The card carries the approved text and an OK button")
	_check(PlayerCopy.REPORT_WARNING_BODY.count("public games") == 2 and not PlayerCopy.REPORT_WARNING_BODY.contains("duels"), "The warning says public games in both places, as the pause covers co-op too")
	var close := card.find_child("ModalClose", true, false) as Control
	_check(close != null and not close.visible, "OK is the only button")
	card.find_child("ModalConfirm", true, false).emit_signal("pressed")
	_check(not ReportWarning.due("p1", 1000, PATH), "OK keeps it as seen")
	ReportWarning.note("p1", 1000, PATH)
	_check(shown == [1000], "The same warned_at does not show again")
	_check(ReportWarning.due("p2", 1000, PATH), "Another player has not seen it")
	ReportWarning.note("p1", 2000, PATH)
	_check(shown == [1000, 2000], "A newer warned_at shows again")
	ReportWarning.listener = Callable()
	root.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("REPORT WARNING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in node.find_children("*", "", true, false):
		if child is Label or child is Button: out.append(child.text)
	return out

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: ", what)
