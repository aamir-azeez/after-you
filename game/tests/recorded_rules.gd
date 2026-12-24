extends RefCounted
## The recorded fixtures were played under the rules their levels pin, before pips bonked. A suite
## that plays them preloads this (golden_support.gd, chapter_witness.gd, chapter_chain.gd and
## retained_chapter_fixture.gd do already), so the runs it starts take the same rules.
const Registry = preload("res://services/chapter_registry.gd")
static var _set := _pin()

static func _pin() -> bool:
	Registry.new_runs_bonk = false
	return true
