extends RefCounted
## The stamp book's record, on this phone and in its backups (backup_plan.gd, cloud_save_bundle.gd): nothing is sent to
## the server, and no turn, hash, replay or board reads it. A level shows
## empty until it is cleared, then a plain ring, and its picture stamp once it was finished while the book was already
## there. Whether a level is cleared comes from what the game keeps anyway (services/home_keepsake_states.gd), so only the
## picture stamps are written here. Everything is off while the story is (content/chapters/index.gd story_on()). A solo only
## level (the tutorial) has no place in the book.
const Index = preload("res://content/chapters/index.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const PATH := "user://stamp-book-v1.json"
const VERSION := 1
## The rule, by level id (a key before "@"):
##   "opens_after"  clearing this level shows the book, and its Home button
##   "ring_always"  never get a picture stamp
##   "given"        marked as had when the level is finished, so none lands on the finish card
##   "scene"        the talk played the first time the book is opened, in the "opens_after" level's talk file (its id there)
const RULE := {"opens_after": "fog-marsh", "ring_always": ["fog-marsh"], "given": ["sleeping-lighthouse"], "scene": "marsh_4"}
## How many unfinished rooms are remembered at most.
const MOST_ROOMS := 64
const EMPTY := "empty"
const RING := "ring"
const PICTURE := "picture"

static var _path := PATH

## Tests use their own file.
static func use_path(path: String) -> void:
	_path = path

static func on() -> bool:
	return Index.story_on()

static func path() -> String:
	return _path

## The picture stamps for the cloud copy, {level: whether it landed}; none while the story is off.
static func marks() -> Dictionary:
	return _load().pictures.duplicate() if on() else {}

## The cloud copy's picture stamps joined with this phone's: none is lost, and one that landed stays landed.
static func adopt(pictures: Dictionary) -> bool:
	if not on() or pictures.is_empty(): return true
	var data := _load()
	var changed := false
	for level: String in pictures:
		var held: Variant = data.pictures.get(level)
		var down: bool = pictures[level] == true or held == true
		if held == down: continue
		data.pictures[level] = down
		changed = true
	return _save(data) if changed else true

static func is_open() -> bool:
	return on() and _load().open

## True the one time the book is to open by itself, on the first visit Home has with it.
static func offer() -> bool:
	if not is_open(): return false
	var data := _load()
	if data.offered: return false
	data.offered = true
	return _save(data)

## Home's look at the levels cleared so far: the book is there once the level it opens after is among them.
static func sync(cleared: Array) -> void:
	if not on() or RULE.opens_after not in cleared: return
	var data := _load()
	if data.open: return
	data.open = true
	_save(data)

## A friend room of level `key` seen unfinished: its finish counts when it is seen later (finished()).
static func waiting(room: String, key: String) -> void:
	if not on() or room.is_empty(): return
	var data := _load()
	if data.waiting.has(room): return
	while data.waiting.size() >= MOST_ROOMS: data.waiting.erase(data.waiting.keys()[0])
	data.waiting[room] = key.get_slice("@", 0)
	_save(data)

## Whether this phone last saw `room` unfinished, so that its finish is news here (level_talk.gd left_off() too).
static func waits(room: String) -> bool:
	return on() and _load().waiting.has(room)

## A finished level on screen. `here`: it finished on this visit; else it counts only for a `room` that was waiting.
## `outside`: seen without opening the room, where its finish is still news.
static func finished(key: String, here: bool, room: String = "", outside: bool = false) -> void:
	if not on(): return
	var data := _load()
	var waited: bool = data.waiting.has(room)
	if not outside: data.waiting.erase(room)
	if not here and not waited: return
	var level := key.get_slice("@", 0)
	if level == RULE.opens_after: data.open = true
	elif level in RULE.given: data.pictures[level] = true
	elif data.open and not Index.data(key).get("solo_only", false) and level not in RULE.ring_always and not data.pictures.has(level): data.pictures[level] = false
	_save(data)

## What the book shows for level id `level`: EMPTY, RING or PICTURE.
static func stamp(level: String, cleared: bool) -> String:
	if _load().pictures.has(level): return PICTURE
	return RING if cleared else EMPTY

## Whether the picture stamp of this level still has to land on its finish card.
static func due(key: String) -> bool:
	return is_open() and _load().pictures.get(key.get_slice("@", 0)) == false

static func landed(key: String) -> void:
	var data := _load()
	var level := key.get_slice("@", 0)
	if data.pictures.get(level) != false: return
	data.pictures[level] = true
	_save(data)

## {"open", "offered": it has opened by itself, "pictures": {level: whether it landed}, "waiting": {room: level}}. A missing or broken file reads as none.
static func _load() -> Dictionary:
	var parsed: Variant = AtomicFile.read_json(_path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("version"), VERSION) and value.get("open") is bool and value.get("pictures") is Dictionary and value.get("waiting") is Dictionary)
	if not parsed is Dictionary: return {"open": false, "offered": false, "pictures": {}, "waiting": {}}
	return {"open": parsed.open, "offered": parsed.get("offered") == true, "pictures": parsed.pictures, "waiting": parsed.waiting}

static func _save(data: Dictionary) -> bool:
	data.version = VERSION
	return AtomicFile.write_text(_path, JSON.stringify(data))
