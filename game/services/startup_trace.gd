extends RefCounted
## Startup timing: one mark per boot phase, in ms since the engine started (Time.get_ticks_msec).
## The first autoload, main.gd and Home mark their phases; main.gd prints one STARTUP line once
## Home takes taps, so a phone's log shows where its startup went (adb logcat -s godot).
## "--startup-trace" after "--" also prints every frame slower than HITCH_MS for SETTLE_MS after
## that, each with the work noted during it (note()), then quits (claude-20261010\tools\startup-trace.ps1
## reads it on desktop). Without the flag a note is one bool test and nothing is kept.

const HITCH_MS := 50
const SETTLE_MS := 8000

## [[phase name, ms since engine start], ...] in the order they happened.
static var marks: Array = []
static var _reported := false
## True only while a --startup-trace run watches for hitches.
static var _noting := false
## [[label, ms since engine start], ...] noted while _noting.
static var _notes: Array = []

static func mark(phase: String) -> void:
	marks.append([phase, Time.get_ticks_msec()])

## Names work that may hold a frame (a warmer's step, a worker joined), so a hitch
## under --startup-trace says what ran in it. Costs one test otherwise.
static func note(label: String) -> void:
	if _noting: _notes.append([label, Time.get_ticks_msec()])

## True while a --startup-trace run notes work: a caller builds a costly label only then.
static func noting() -> bool:
	return _noting

static func since(phase: String) -> int:
	for entry: Array in marks:
		if entry[0] == phase: return int(entry[1])
	return -1

## "STARTUP total=1234 engine=200 main_loaded=+800 ..." : the first mark absolute, the rest as steps.
static func line() -> String:
	var parts := PackedStringArray()
	var last := 0
	for entry: Array in marks:
		var at := int(entry[1])
		parts.append("%s=%s%d" % [entry[0], "" if parts.is_empty() else "+", at - last])
		last = at
	return "STARTUP total=%d %s" % [last, " ".join(parts)]

static func tracing() -> bool:
	return "--startup-trace" in OS.get_cmdline_user_args()

## The labels noted from `from` (exclusive) to `to` (inclusive), ms since engine start;
## with none, the last label noted before (marked "<"), since a frame can hold for
## work its previous frame started (a draw, a worker's lock).
static func _noted(from: int, to: int) -> String:
	var labels := PackedStringArray()
	var before := ""
	for entry: Array in _notes:
		var at := int(entry[1])
		if at <= from: before = entry[0]
		elif at <= to and not labels.has(entry[0]): labels.append(entry[0])
	if labels.is_empty(): return "[<%s]" % before if not before.is_empty() else ""
	return "[%s]" % ",".join(labels)

## Marks the first drawn frame and the first frame after it (input is read then), prints the
## line once, and under --startup-trace reports the slow frames that follow, then quits.
static func finish(tree: SceneTree) -> void:
	if _reported: return
	_reported = true
	_noting = tracing()
	await RenderingServer.frame_post_draw
	mark("first_frame")
	await tree.process_frame
	mark("interactive")
	print(line())
	if not _noting: return
	var start := Time.get_ticks_msec()
	var prev := start
	var hitches := PackedStringArray()
	while Time.get_ticks_msec() - start < SETTLE_MS:
		await tree.process_frame
		var now := Time.get_ticks_msec()
		if now - prev > HITCH_MS: hitches.append("%d@%d%s" % [now - prev, now - start, _noted(prev, now)])
		prev = now
	print("STARTUP hitches=%d %s" % [hitches.size(), " ".join(hitches)])
	tree.quit(0)
