extends Control
## A few small music notes that float up and fade, beside a playing record
## (the Wardrobe's pip preview). Drawn flat in one _draw: an oval head, a stem
## and a flag, in the cream of the Wardrobe. Idle until `active`; it draws only
## while a note is in the air, and Reduce motion shows none.
const NOTE_COLOR := Color("f3efdf")
const RISE := 64.0
const LIFE := 2.4
## Seconds between two notes, and how many are up at once.
const GAP := 0.9
const MAX_NOTES := 3

var active := false:
	set(value):
		active = value
		if value: set_process(true)
var reduced := false
var _notes: Array[Vector3] = []
var _clock := 0.0
var _count := 0

func _init() -> void:
	name = "RecordNotes"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

## The notes in the air, as (age, x drift, size).
func notes() -> Array[Vector3]:
	return _notes.duplicate()

func _process(delta: float) -> void:
	if reduced:
		_notes.clear()
		set_process(false)
		queue_redraw()
		return
	_clock += delta
	for index: int in range(_notes.size() - 1, -1, -1):
		_notes[index].x += delta
		if _notes[index].x >= LIFE: _notes.remove_at(index)
	if active and _clock >= GAP and _notes.size() < MAX_NOTES:
		_clock = 0.0
		_count += 1
		# A fixed pattern: each note drifts a little left or right and has its own size.
		_notes.append(Vector3(0.0, [-10.0, 6.0, -3.0, 12.0][_count % 4], [1.0, 0.8, 1.15][_count % 3]))
	if _notes.is_empty() and not active: set_process(false)
	queue_redraw()

func _draw() -> void:
	for note: Vector3 in _notes:
		var age := note.x / LIFE
		var at := Vector2(size.x * 0.5 + note.y * sin(age * 4.0) + note.y, size.y - RISE * age * 1.6)
		var fade := clampf(1.0 - age, 0.0, 1.0) * clampf(age * 8.0, 0.0, 1.0)
		var color := Color(NOTE_COLOR, fade)
		var unit := 7.0 * note.z
		draw_circle(at, unit * 0.62, color)
		draw_line(at + Vector2(unit * 0.55, 0), at + Vector2(unit * 0.55, -unit * 2.4), color, 2.0)
		draw_line(at + Vector2(unit * 0.55, -unit * 2.4), at + Vector2(unit * 1.5, -unit * 1.5), color, 2.0)
