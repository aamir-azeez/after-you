extends RefCounted
## Calls the characters something else in this test process (services/cast_names.gd), `names` in the shape of
## content/cast_names.json, or {} to see the placeholders themselves. What was filled in as it loaded is filled in again.
const CastNames = preload("res://services/cast_names.gd")
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const KeepsakeCatalog = preload("res://services/home_keepsake_catalog.gd")

static func call_them(names: Dictionary) -> void:
	CastNames.use(names)
	Index._data = Index._by_key()
	Registry._descriptors = {}
	KeepsakeCatalog.ROWS = KeepsakeCatalog._rows()
	PlayerCopy._solo_by_line = {}
