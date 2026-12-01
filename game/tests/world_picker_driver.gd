extends RefCounted
## What the suites that press chapters share: the world picker opens on its
## worlds page and shows one line open at a time, so a chapter's button is
## reached by showing the contents and opening that chapter's line.

## The contents page, whatever page the picker is on.
static func contents(picker: Control) -> void:
	if picker.state != picker.FLORA: picker.open_world(picker.FLORA)

## Opens `key`'s line and returns its Play (Host, Pick) button, or null.
## Wait a frame before reading its rectangle.
static func button(picker: Control, key: String) -> Button:
	contents(picker)
	var index: int = picker._index_of(key)
	if index < 0: return null
	if picker.selected != index: picker.select_chapter(index)
	return picker.row_for(key).find_child("WorldPlay", true, false) as Button
