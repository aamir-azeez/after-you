extends RefCounted
## Names a room's chapter from the room's own level id and version. Every room
## title on the Friends screen, the hub, recent rooms and saved replays comes
## from here, so a title never comes from a picker choice or the first chapter.
## A chapter this build cannot name gets the caller's neutral fallback.
const Registry = preload("res://services/chapter_registry.gd")
const Typed = preload("res://services/typed_values.gd")
## The neutral name for a room whose chapter this build does not know.
const UNKNOWN := "Saved chapter"

## The registry key ("<id>@<version>") for a level id and version, or "".
static func key(level_id: Variant, version: Variant) -> String:
	if not level_id is String or level_id.is_empty() or level_id.contains("@") or not Typed.whole_number(version): return ""
	return "%s@%d" % [level_id, int(version)]

## The title of a chapter key.
static func title(chapter_key: String, fallback: String = UNKNOWN) -> String:
	var text := "" if chapter_key.is_empty() else str(Registry.descriptor(chapter_key).get("title", ""))
	return text if not text.is_empty() else fallback

## The title of a chapter room from its level_id and level_version fields; a
## room on an earlier version of a level this build has keeps that level's name.
static func for_room(room: Dictionary, fallback: String = UNKNOWN) -> String:
	var held := key(room.get("level_id"), room.get("level_version"))
	return title(Registry.latest_key(held) if not held.is_empty() else held, fallback)
