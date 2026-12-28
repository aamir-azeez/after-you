extends SceneTree
## The way somebody walks in a scene (services/ending_way.gd), and one pip that lets the other by (services/ending_scene.gd): as numbers.
const EndingScene = preload("res://services/ending_scene.gd")
const Way = preload("res://services/ending_way.gd")
const BENCH := {"rect": Rect2(1.0, -0.6, 0.4, 1.2), "low": 0.0, "high": 0.5}
const POT := {"rect": Rect2(1.0, -0.2, 0.4, 0.4), "round": true, "low": 0.0, "high": 0.5}
const FROM := Vector3(-1, 0, 0)
const TO := Vector3(3, 0, 0)

var checks := 0
var failures := 0

func _initialize() -> void:
	_round()
	_narrow()
	_by()
	print("ENDING WAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _round() -> void:
	for block: Dictionary in [BENCH, POT]:
		var way := _way([block])
		var stops: Array[Vector3] = way.stops(FROM, TO)
		_check(stops.size() > 1 and stops[-1] == TO and _nearest(stops, block) > Way.PIP - 0.03, "Round it, with room for a body (%s)" % [stops])
		_check(bool(way.stops(FROM, TO) == stops), "the same way every time")
	_check(_way([]).stops(FROM, TO).size() == 1, "Straight with nothing there")
	_check(_way([BENCH]).stops(FROM + Vector3(0, 0, 3), TO + Vector3(0, 0, 3)).size() == 1, "and past it")
	_check(_way([BENCH]).stops(FROM + Vector3(0, 0.6, 0), TO + Vector3(0, 0.6, 0)).size() == 1, "and over it")
	var way := _way([BENCH])
	way.floored = func(spot: Vector3) -> bool: return spot.z > -0.5
	_check(way.stops(FROM, TO).all(func(stop: Vector3) -> bool: return stop.z > -0.5) and way.stops(FROM, TO).size() > 1, "By the side that has a floor")
	_check(way.stops(FROM, Vector3(1.2, 0, 0)).size() == 1, "To the thing itself it goes straight")
	var beside: Array[Vector3] = way.stops(Vector3(1.2, 0, 0.8), Vector3(1.2, 0, -0.8))
	_check(beside.size() > 1 and _nearest(beside, BENCH) > 0.15, "Whoever stands close to it goes round it as close as that (%s)" % [beside])
	_check(not Way.clear([POT], Vector3(1.5, 0, 0)) and Way.clear([POT], Vector3(1.8, 0, 0)), "A pip has no room right by it")

func _narrow() -> void:
	var posts: Array = []
	for z in range(-4, 5): posts.append({"rect": Rect2(1.0, z * 0.72 - 0.06, 0.12, 0.12), "round": true, "low": 0.0, "high": 1.0})
	var stops: Array[Vector3] = _way(posts).stops(FROM, TO)
	_check(posts.all(func(post: Dictionary) -> bool: return _nearest(stops, post) > 0.2), "Between two posts, in the middle (%s)" % [stops])

## Two whose ways cross: the second waits until the first is by.
func _by() -> void:
	var cross := func(to: Array) -> Dictionary:
		var data := {"cast": {"fallback": "p0"}, "props": {}, "steps": [{"do": "walk", "who": "carrier", "to": [3, 0, 2], "together": true}, {"do": "walk", "who": "other", "to": to}]}
		_check(EndingScene.check(data).is_empty(), "the scene is one")
		var at := {"carrier": Vector3(0, 0, 0), "other": Vector3(0, 0, 2), "origin": Vector3.ZERO, "camera": Vector3.ZERO, "camera_size": 6.0, "way": _way([]), "bodies": {}}
		return EndingScene.compile(data, at)
	var compiled: Dictionary = cross.call([3, 0, 0])
	var near := INF
	var t := 0.0
	while t < 4.0:
		near = minf(near, EndingScene.position_of(compiled, "carrier", t).distance_to(EndingScene.position_of(compiled, "other", t)))
		t += 0.05
	_check(near > 0.55, "They pass each other with room (%.2f m)" % near)
	_check(EndingScene.position_of(compiled, "other", 9.0).is_equal_approx(Vector3(3, 0, 0)), "and the one that waited gets there")
	compiled = cross.call([0, 0, 5])
	_check(EndingScene.position_of(compiled, "other", 0.3).z > 2.5, "Nobody waits for one who goes another way")

static func _way(blocks: Array) -> RefCounted:
	var way := Way.new()
	way.blocks = blocks
	return way

## How near the way from FROM by `stops` comes to `block`'s own edge.
static func _nearest(stops: Array[Vector3], block: Dictionary) -> float:
	var near := INF
	for index in stops.size() - 1:
		for part in 21:
			var at: Vector3 = stops[index].lerp(stops[index + 1], part / 20.0)
			near = minf(near, Way._off(block, at))
	return near

func _check(okay: bool, label: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	print("FAIL: " + label)
