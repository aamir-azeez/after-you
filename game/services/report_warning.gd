extends RefCounted
## The one-time warning a player gets the first time enough players report them in public duels
## (backend duels/public-routes.ts: `warned_at`, ms, absent when none). The newest `warned_at` the
## player has seen is kept per player id; a newer one calls `listener` (main.gd shows the card,
## presentation/report_warning_card.gd), and OK keeps it so the same warning never shows twice.
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")

const PATH := "user://report-warning.json"
const MAX_PLAYERS := 8

## Called with (owner, warned_at) when a warning the player has not seen arrives.
static var listener: Callable = Callable()

static func _read(path: String) -> Dictionary:
	var value: Variant = AtomicFile.read_json(path, func(candidate: Variant) -> bool: return candidate is Dictionary) if FileAccess.file_exists(path) else null
	var out := {}
	if not value is Dictionary: return out
	for owner: Variant in value:
		if owner is String and Typed.whole_number(value[owner]): out[owner] = maxi(0, int(value[owner]))
	return out

## Whether `warned_at` is a warning newer than the last this player saw.
static func due(owner: String, warned_at: Variant, path: String = PATH) -> bool:
	if owner.is_empty() or not Typed.whole_number(warned_at) or int(warned_at) <= 0: return false
	return int(warned_at) > int(_read(path).get(owner, 0))

## A status reply's `warned_at` (a lobby's public part or the switch's answer): tells the listener when it is new.
static func note(owner: String, warned_at: Variant, path: String = PATH) -> void:
	if listener.is_valid() and due(owner, warned_at, path): listener.call(owner, int(warned_at))

## OK: this warning and every older one are seen.
static func acknowledge(owner: String, warned_at: int, path: String = PATH) -> void:
	if not due(owner, warned_at, path): return
	var held := _read(path)
	held.erase(owner)
	while held.size() >= MAX_PLAYERS: held.erase(held.keys()[0])
	held[owner] = warned_at
	AtomicFile.write_text(path, JSON.stringify(held))
