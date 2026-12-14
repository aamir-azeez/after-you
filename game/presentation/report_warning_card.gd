extends RefCounted
## The report warning pop-up: the shared in-game card (in_game_modal.gd, full-screen dim that bleeds under
## a cutout and holds a tap outside) with the danger-styled OK as its one button. It opens over whatever
## screen is showing and never twice; OK keeps the warning as seen (services/report_warning.gd).
const InGameModal = preload("res://presentation/in_game_modal.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ReportWarning = preload("res://services/report_warning.gd")

const NODE_NAME := "ReportWarningModal"

## Shows the card on `parent` for `warned_at`, or returns the one already showing.
static func show_over(parent: Control, owner: String, warned_at: int, path: String = ReportWarning.PATH) -> Control:
	var open := parent.get_node_or_null(NODE_NAME) as Control
	if open != null and not open.is_queued_for_deletion(): return open
	var modal := InGameModal.open(parent, NODE_NAME, PlayerCopy.REPORT_WARNING_TITLE) as InGameModal
	(modal.header.find_child("ModalClose", true, false) as Control).visible = false
	modal.label(PlayerCopy.REPORT_WARNING_BODY, 20)
	modal.add_actions(PlayerCopy.REPORT_WARNING_OK, func() -> void: modal.close(), "", true)
	modal.closed.connect(func() -> void: ReportWarning.acknowledge(owner, warned_at, path))
	return modal
