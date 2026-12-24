extends RefCounted
## Quick chat: the one phrase table and the rules of a recorded line. A line is
## a phrase id (and, for "Wait a bit", a step into SECONDS), never typed text,
## so the wire and the record hold numbers and the words live here only.
##
## Open turns only (runtime.gd _open_turns), and only in a room whose members'
## apps all read it (runtime.gd `chat_enabled`; the server says `chat_room`).
## A line is one more input beside move_x, move_z, interact and the ability:
##   "chat": [id] or [id, step]
## The record keeps them in one optional header key, RECORD_KEY: one string of
## "tick:id" or "tick:id:step", joined by "," (header()). expand_frames puts
## them back on the frames, so live play, the friend's replay, the memory and a
## retry all show the same line on the same tick. A line is presentation only:
## it never reaches the world, so it is not in the state hash, and
## recording_hash covers the header, so it cannot be edited. The server checks
## the same shape (backend/src/v2/quick-chat.ts).
const RECORD_KEY := "chat"
const USE := "chat"
const TAB_HELLO := "hello"
const TAB_PLANS := "plans"
## Which tab a phrase sits on, in order. A tab fills a fixed 4 x 2 grid.
const TABS := [TAB_HELLO, TAB_PLANS]
const TAB_NAMES := {TAB_HELLO: "Hello", TAB_PLANS: "Plans"}
## The phrase that takes a number (its step indexes SECONDS).
const WAIT_ID := 12
const SECONDS := [5, 10, 20, 30, 60]
const PHRASES := [
	{"id": 1, "tab": TAB_HELLO, "text": "Hi!"},
	{"id": 2, "tab": TAB_HELLO, "text": "Hello!"},
	{"id": 3, "tab": TAB_HELLO, "text": "Good luck!"},
	{"id": 4, "tab": TAB_HELLO, "text": "Good job!"},
	{"id": 5, "tab": TAB_HELLO, "text": "Thanks!"},
	{"id": 6, "tab": TAB_HELLO, "text": "Nice!"},
	{"id": 7, "tab": TAB_HELLO, "text": "Oops!"},
	{"id": 8, "tab": TAB_HELLO, "text": "Bye!"},
	{"id": 11, "tab": TAB_PLANS, "text": "Wait for me"},
	{"id": 12, "tab": TAB_PLANS, "text": "Wait a bit"},
	{"id": 13, "tab": TAB_PLANS, "text": "Wait here"},
	{"id": 14, "tab": TAB_PLANS, "text": "Follow me"},
	{"id": 15, "tab": TAB_PLANS, "text": "Over here!"},
	{"id": 16, "tab": TAB_PLANS, "text": "I'm coming!"},
	{"id": 17, "tab": TAB_PLANS, "text": "Let's go!"},
]
## Lines a turn may hold, and the least ticks between two (3 s at 30 a second).
const MAX_LINES := 8
const COOLDOWN_TICKS := 90

static func phrase(id: int) -> Dictionary:
	for entry: Dictionary in PHRASES:
		if int(entry.id) == id: return entry
	return {}

static func phrases_on(tab: String) -> Array:
	return PHRASES.filter(func(entry: Dictionary) -> bool: return entry.tab == tab)

## Whether `args` is a line: [id], or [WAIT_ID, step] (and only that one takes a step).
static func valid_use(args: Variant) -> bool:
	if not args is Array or args.is_empty() or args.size() > 2: return false
	for value: Variant in args:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) != floor(float(value)): return false
	var id := int(args[0])
	if phrase(id).is_empty(): return false
	if id == WAIT_ID: return args.size() == 2 and int(args[1]) >= 0 and int(args[1]) < SECONDS.size()
	return args.size() == 1

## The words of a line ("Wait a bit" with its step reads "Wait 10 sec"), or "" when it is not one.
static func text_of(args: Variant) -> String:
	if not valid_use(args): return ""
	var id := int(args[0])
	if id == WAIT_ID: return "Wait %d sec" % int(SECONDS[int(args[1])])
	return str(phrase(id).text)

## The wire form of a line without its tick: "id" or "id:step" (the end-of-turn line's form too).
static func code_of(args: Array) -> String:
	return ":".join(args.map(func(value: Variant) -> String: return str(int(value))))

## A line from its wire form, [] when it is not one.
static func parse_code(text: Variant) -> Array:
	if not text is String or text.is_empty(): return []
	var args: Array = []
	for part: String in text.split(":"):
		if not part.is_valid_int() or str(part.to_int()) != part: return []
		args.append(part.to_int())
	return args if valid_use(args) else []

## The uses as the header's one string: each [tick, id(, step)] as "tick:id(:step)".
static func header(uses: Array) -> String:
	return ",".join(uses.map(func(use: Array) -> String: return code_of(use)))

## The uses of a header string as [tick, id(, step)], or [] when it is not in its one exact form.
static func parse_uses(text: Variant) -> Array:
	if not text is String or text.is_empty(): return []
	var uses: Array = []
	for part: String in text.split(","):
		var use := _ints(part)
		if use.size() < 2 or not valid_use(use.slice(1)): return []
		uses.append(use)
	return uses

static func _ints(part: String) -> Array:
	var out: Array = []
	for number: String in part.split(":"):
		if not number.is_valid_int() or str(number.to_int()) != number: return []
		out.append(number.to_int())
	return out

## `frames` (one input a tick) with `record`'s lines put back on, each on its tick.
static func expand_frames(record: Dictionary, frames: Array) -> Array:
	var value: Variant = record.get(RECORD_KEY)
	if not value is String: return frames
	for use: Array in parse_uses(value):
		var at := int(use[0])
		if at >= 0 and at < frames.size(): frames[at][USE] = use.slice(1)
	return frames

## Why `value` (a record's RECORD_KEY) is malformed for a turn `duration` ticks long, or "".
static func header_error(value: Variant, duration: int) -> String:
	if not value is String or value.is_empty(): return "Invalid chat."
	var uses := parse_uses(value)
	if uses.is_empty() or uses.size() > MAX_LINES or header(uses) != value: return "Invalid chat."
	var last := -COOLDOWN_TICKS
	for use: Array in uses:
		if int(use[0]) < last + COOLDOWN_TICKS or int(use[0]) >= duration: return "Invalid chat."
		last = int(use[0])
	return ""
