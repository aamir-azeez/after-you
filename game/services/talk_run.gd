extends RefCounted
## One full talk from its first line to its last, whoever draws it (presentation/level_talk.gd now, the talk scene later):
## which line is up, the replies on offer, and how it ended. A line may have "replies", 2 to 4 of them:
##   {"text": the button, "then": [the lines that follow it, each a line like any other, with replies of its own if it likes],
##    "does": "leave" (the level is left once those lines are over)}
## Any length works, since a reply's lines simply go in front of the rest.
##
## A talk counts as seen only when it ends or is skipped, and not when a reply left the level (`seen`, services/ending_seen.gd's list in its own file). Left in the
## middle, by Back, the pause menu or the app closing, it is forgotten with every answer given in it and plays from the top
## next time: nothing is written before the end. A pause holds it where it is, and going on shows the same line again.
const Seen = preload("res://services/ending_seen.gd")
const SEEN_PATH := "user://talks_seen.json"
const LEAVE := "leave"
## A line is up: the same line again after a pause. `replies` is [] when a tap goes on.
signal line_up(line: Dictionary, replies: Array)
## Asked before a line with a "hook": answer with hook_answered().
signal hook_due(hook: String)
## Over: `leaves` when a reply asked to leave the level, `answers` {line id: the reply's place} of the whole talk.
signal ended(leaves: bool, answers: Dictionary)
## Every scene of the script fits, however many it grows to.
var seen := Seen.new(SEEN_PATH, 0)
var running := false
var paused := false
var _id := ""
var _left: Array = []
var _line: Dictionary = {}
var _waiting := ""
var _answers: Dictionary = {}
var _leaves := false
var _again := false

func due(id: String) -> bool:
	return not seen.seen(id)

## `again`: asked for once more, so nothing is written.
func start(id: String, lines: Array, again: bool = false) -> void:
	_forget()
	_again = again
	_id = id
	_left = lines.duplicate()
	running = true
	_next()

## The id of the talk that is on, "" for none.
func on() -> String:
	return _id

## The line on screen ({} for none, or while a hook is being answered).
func line() -> Dictionary:
	return _line

## The lines still to come after it, as far as they are known: what an answer leads to is not among them yet.
func coming() -> Array:
	return _left

func replies() -> Array:
	return _line.get("replies", []) if _line.get("replies") is Array else []

## A tap: the next line, unless a reply is wanted.
func go_on() -> void:
	if running and not paused and not _line.is_empty() and replies().is_empty(): _next()

func reply(index: int) -> void:
	if not running or paused or index < 0 or index >= replies().size(): return
	var picked: Dictionary = replies()[index]
	_answers[str(_line.get("id", ""))] = index
	var then: Variant = picked.get("then", [])
	if str(picked.get("does", "")) == LEAVE:
		_leaves = true
		_left = []
	if then is Array: _left = then + _left
	_next()

## A line about what a hook asked for is said only when something came back, if it needs to ("needs_answer").
func hook_answered(answer: String) -> void:
	if not running or _waiting.is_empty(): return
	_waiting = ""
	var asked: Dictionary = _left.pop_front()
	if not asked.has("text") or (bool(asked.get("needs_answer", false)) and answer.is_empty()):
		# Its other pages go with it.
		while not _left.is_empty() and _left[0].has("page_of") and _left[0].page_of == asked.get("id"): _left.pop_front()
		_next()
	else: _show(asked)

func pause() -> void:
	paused = running

func resume() -> void:
	if not running or not paused: return
	paused = false
	if not _line.is_empty(): line_up.emit(_line, replies())
	elif _waiting.is_empty(): _next()

## Skip: over at once, and seen.
func skip() -> void:
	if running: _end()

## The screen is leaving with the talk unfinished.
func abandon() -> void:
	_forget()

func _next() -> void:
	_line = {}
	if _left.is_empty():
		_end()
		return
	var hook := str(_left[0].get("hook", ""))
	if hook.is_empty(): _show(_left.pop_front())
	else:
		_waiting = hook
		hook_due.emit(hook)

func _show(next: Dictionary) -> void:
	_line = next
	if not paused: line_up.emit(_line, replies())

func _end() -> void:
	if not _leaves and not _again: seen.mark(_id)
	var leaves := _leaves
	var answers := _answers
	_forget()
	ended.emit(leaves, answers)

func _forget() -> void:
	running = false
	paused = false
	_id = ""
	_left = []
	_line = {}
	_waiting = ""
	_answers = {}
	_leaves = false
