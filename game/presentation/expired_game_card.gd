extends RefCounted
## The big pop-up for a game that ran out of time (services/expired_games.gd calls it through main.gd): the
## shared in-game card (in_game_modal.gd) with one case line, one line for what to do next, the next action
## as its main button and Close beside it. One function for every case; it never stacks twice.
const InGameModal = preload("res://presentation/in_game_modal.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ExpiredGames = preload("res://services/expired_games.gd")

const NODE_NAME := "ExpiredGameModal"

## {line, next, go}: the case's words from PlayerCopy and its main button's label.
static func copy_for(kind: String) -> Dictionary:
	match kind:
		ExpiredGames.CHALLENGE_MINE: return {"line": PlayerCopy.EXPIRED_CHALLENGE_MINE, "next": PlayerCopy.EXPIRED_NEXT_CHALLENGE, "go": PlayerCopy.EXPIRED_GO_CHALLENGE}
		ExpiredGames.CHALLENGE_THEIRS: return {"line": PlayerCopy.EXPIRED_CHALLENGE_THEIRS, "next": PlayerCopy.EXPIRED_NEXT_DUEL, "go": PlayerCopy.EXPIRED_GO_DUEL}
		ExpiredGames.DUEL_STALLED: return {"line": PlayerCopy.EXPIRED_DUEL_STALLED, "next": PlayerCopy.EXPIRED_NEXT_DUEL, "go": PlayerCopy.EXPIRED_GO_DUEL}
		ExpiredGames.DUEL_NOBODY: return {"line": PlayerCopy.EXPIRED_DUEL_NOBODY, "next": PlayerCopy.EXPIRED_NEXT_QUEUE, "go": PlayerCopy.EXPIRED_GO_QUEUE}
		ExpiredGames.INVITE: return {"line": PlayerCopy.EXPIRED_INVITE, "next": PlayerCopy.EXPIRED_NEXT_INVITE, "go": PlayerCopy.EXPIRED_GO_INVITE}
	return {"line": PlayerCopy.EXPIRED_QUEUE, "next": PlayerCopy.EXPIRED_NEXT_QUEUE, "go": PlayerCopy.EXPIRED_GO_QUEUE}

## Opens the card over `parent` (or returns the one showing). `go` runs after the card closes, when the main
## button is tapped. `extra.refunded` adds the sprout line to a queue's.
static func show_over(parent: Control, kind: String, extra: Dictionary, go: Callable) -> Control:
	var open := parent.get_node_or_null(NODE_NAME) as Control
	if open != null and not open.is_queued_for_deletion(): return open
	var words := copy_for(kind)
	var modal := InGameModal.open(parent, NODE_NAME, PlayerCopy.EXPIRED_TITLE) as InGameModal
	var line: String = words.line
	if kind in [ExpiredGames.QUEUE_DUEL, ExpiredGames.QUEUE_FRIEND] and extra.get("refunded", false): line += " " + PlayerCopy.QUEUE_REFUND
	modal.label(line, 21).name = "ExpiredLine"
	modal.label(words.next, 19).name = "ExpiredNext"
	var main_button: Button = modal.add_actions(words.go, func() -> void:
		modal.close(false)
		if go.is_valid(): go.call(), PlayerCopy.EXPIRED_CLOSE)
	main_button.grab_focus()
	return modal
