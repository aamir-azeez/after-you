extends SceneTree
## Every crossing that needs both hands (core/physical/carried_items.gd
## hands_routes) is drawn from the "leap" look slot (content/dressing/prop_styles.gd),
## in every level's latest version, built by its own world: the shared ladder
## unless the level's dressing picks "rope_walk". A both-hands crossing drawn as a
## plain plank, or any other deck of its own, fails here. Left out, because they
## have looks of their own: stepping stones (a "hop" row) and the stops of a wheel
## ride or a raft. ROPE_WALKS lists the crossings that are rope-walks on purpose.
## The laid and pull-up ladder is also checked on long and sloped spans: a rung
## every RUNG_GAP at the most, the rails reaching from the foot to the head.
const Registry = preload("res://services/chapter_registry.gd")
const Carried = preload("res://core/physical/carried_items.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const Ladder = preload("res://presentation/kit/pieces/ladder.gd")
## Both-hands crossings that are rope-walks, by level key, with why.
const ROPE_WALKS := {
	"the-wishing-well@2": {"rope-walk": "the dressing's leap pick: a hung walk with posts and hand ropes", "well-ladder": "the way out of the well is the shared rope bridge, wound in from the winch"},
	"the-falls@1": {"rope-bridge": "a crank rope bridge: its slack and taut rope is the visible cause", "rope-span": "a crank rope bridge: its slack and taut rope is the visible cause"},
	"relay-isles@3": {"relay-east": "a crank rope bridge: its slack and taut rope is the visible cause"},
}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_check(Styles.has_style("leap", "ladder") and Styles.has_style("leap", "rope_walk") and "leap" in Styles.LOOK_SLOTS, "The leap slot offers the ladder and the rope walk")
	_check(str(Styles.DEFAULT_PICKS.get("leap", "")) == "ladder", "Every level's both-hands crossing is a ladder unless it picks otherwise")
	var seen := 0
	for key: String in Registry.keys():
		if Registry.latest_key(key) != key: continue
		var level := Registry.definition(key)
		if not Registry.is_journey(key) or Carried.hands_routes(level).is_empty(): continue
		seen += 1
		await _chapter(key, level)
	_check(seen >= 4, "The check reaches the levels with both-hands crossings (%d)" % seen)
	_spans()
	print("LEAP LOOK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _chapter(key: String, level: Dictionary) -> void:
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.reduced_motion = true
	world.set_process(false)
	await world.load_level(level)
	await world.show_stage(level.stages[0])
	var pieces: RefCounted = world.new_pieces
	_check(pieces != null, "%s: the stage has its new pieces" % key)
	var hands := Carried.hands_routes(level)
	var stairs: Array = level.get("stairs", [])
	var allowed: Dictionary = ROPE_WALKS.get(key, {})
	var rope_walks: Array = []
	for route: Dictionary in level.get("bridges", []) + stairs:
		var id := str(route.id)
		if pieces == null or not hands.has(id) or route.has("hop") or pieces.is_wheel_stop(id): continue
		var look: String = pieces.leap_look(id)
		# A raft's stop is no both-hands crossing of its own.
		if look == "": continue
		if look == "rope_walk":
			rope_walks.append(id)
			_check(allowed.has(id), "%s: %s is a rope walk, which this level does not list" % [key, id])
			continue
		# A way out laid as the shared rope bridge (the well's) registers its piece with the world's crossings.
		if stairs.has(route) and allowed.has(id) and world.crossing_pieces.has(id):
			rope_walks.append(id)
			continue
		_check(look == "ladder", "%s: %s needs both hands but is not drawn from the leap slot (%s)" % [key, id, look])
		var drawn := false
		if stairs.has(route):
			var piece: Variant = pieces._ladders.get(id, {}).get("piece")
			drawn = piece != null and piece.style == Ladder.STYLE
		else:
			var deck: Node3D = world._decks.get(id)
			drawn = deck != null and deck.find_child("Ladder", true, false) != null
		_check(drawn, "%s: %s needs both hands and is not drawn as the ladder" % [key, id])
	for id: String in allowed: _check(rope_walks.has(id), "%s: %s is listed as a rope walk but is not one" % [key, id])
	world.queue_free()
	await process_frame

## The rung and rail positions of a ladder over `rect` (m, along x) from `foot` to `head` (m).
func _span(rect: Rect2, foot: float, head: float, overrun: float, flat: bool) -> Dictionary:
	var holder := Node3D.new()
	root.add_child(holder)
	var piece: RefCounted = Ladder.build(rect, foot, head, true, true, holder, overrun, flat)
	var rungs: Array[Vector3] = []
	var rails: Array[Vector3] = []
	for part: Node3D in piece.root.get_children():
		# A rung is scaled wide across the ladder; a rail tile is only scaled long.
		var wide := absf(part.transform.basis.x.length() - 1.0) > 0.02
		(rungs if wide else rails).append(part.position)
	holder.queue_free()
	rungs.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	return {"rungs": rungs, "rails": rails}

func _spans() -> void:
	var cases := {
		"a long flat span": [Rect2(0, 0, 6.0, 0.9), 0.0, 0.0, 0.0, true],
		"a steep climb": [Rect2(0, 0, 0.9, 0.7), 0.0, 1.92, 0.4, false],
		"a long sloped climb": [Rect2(0, 0, 2.0, 0.8), 0.0, 1.92, 0.4, false],
		"a short leap": [Rect2(0, 0, 1.6, 0.9), 0.0, 0.0, 0.0, true],
	}
	for name: String in cases:
		var spec: Array = cases[name]
		var rect: Rect2 = spec[0]
		var found := _span(rect, spec[1], spec[2], spec[3], spec[4])
		var rungs: Array = found.rungs
		var rails: Array = found.rails
		var worst := 0.0
		for index in range(1, rungs.size()): worst = maxf(worst, rungs[index].distance_to(rungs[index - 1]))
		_check(rungs.size() >= 3 and worst <= Ladder.RUNG_GAP * 1.25, "%s: a rung every %.2f m at the most (%.2f)" % [name, Ladder.RUNG_GAP * 1.25, worst])
		var low := INF
		var high := -INF
		for at: Vector3 in rails:
			low = minf(low, at.x)
			high = maxf(high, at.x)
		# Each rail tile is a metre or so long, so its middle lies within 0.65 m of its end.
		_check(not rails.is_empty() and low <= -rect.size.x * 0.5 + 0.65 and high >= rect.size.x * 0.5 - 0.65, "%s: the rails reach both ends (%.2f to %.2f)" % [name, low, high])

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
