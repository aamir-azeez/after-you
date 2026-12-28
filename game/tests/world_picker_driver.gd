extends RefCounted
## What the suites that press chapters share: the world picker opens on its
## worlds page, so a level's tile is reached by showing the grid first.

## The grid page, whatever page the picker is on.
static func contents(picker: Control) -> void:
	if picker.state != picker.FLORA: picker.open_world(picker.FLORA)

## `key`'s Play (Host, Pick) tap, the whole picture of its tile, or null.
## Wait a frame before reading its rectangle.
static func button(picker: Control, key: String) -> Button:
	contents(picker)
	var tile: Variant = picker.tile_for(key)
	return null if tile == null else tile.open_button
