extends SceneTree
## The line guard: a control leaves a permanent line in a level only where one
## fits. A link is a real one (a winch's thick rope to an eye) where the straight
## run is short, clean and over water, a pipe where a fair share of its way runs
## over water or a gap, or under a deck (kit/link_chooser.gd), never across open floor, and every
## other control shows nothing at rest (style "glow"; a glow lights up its way only
## while the control is used). Reads the committed link bakes (content/link_routes/,
## which tests/control_links_sweep.gd proves match the router) of every stage of the
## latest version of each chapter:
## - every link has a style the chooser lays (crank, pipe, glow);
## - a real link is at most LinkChooser.LINK_MAX long, has no reason, shares its
##   crossing with no other real link and crosses none;
## - a pipe has no reason (the sweep proves its way mostly leaves open floor);
## - a glow carries a reason the chooser names;
## - the real links, glows and pipes per level are exactly fixtures/link_pipes.json (a
##   level that gains a line fails until the list names it).
## Rewrite the list after an intended change with AFTER_YOU_WRITE_PIPES=<absolute path of
## game/tests/fixtures/link_pipes.json>.
const LinkChooser = preload("res://presentation/kit/link_chooser.gd")
const ControlLinks = preload("res://presentation/kit/control_links.gd")
const LinkRoute = preload("res://presentation/kit/link_route.gd")
const Sweep = preload("res://tests/control_links_sweep.gd")
const LIST := "res://tests/fixtures/link_pipes.json"
const WRITE_ENV := "AFTER_YOU_WRITE_PIPES"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL: ", what)

func _run() -> void:
	_check("pipe" in LinkChooser.STYLES and "crank" in LinkChooser.STYLES and not ("glow" in LinkChooser.STYLES), "the chooser lays ropes and pipes; a glow is no line")
	_glow_shape()
	_stub_shape()
	_check(LinkChooser.strip_fits(3.0, 3.0) and LinkChooser.strip_fits(3.5, 2.8) and not LinkChooser.strip_fits(4.5, 4.5) and not LinkChooser.strip_fits(3.9, 2.5) and not LinkChooser.strip_fits(40.0, 13.0), "a glow strip is only for a way under STRIP_MAX_ROUTE and under STRIP_MAX_RATIO of its straight line")
	var per_level: Dictionary = {}
	var latest: Array = Sweep.latest_keys()
	for key: String in latest:
		var real := 0
		var glow := 0
		var piped := 0
		for file: String in DirAccess.get_files_at("res://content/link_routes"):
			if not file.begins_with(key + "-") or not file.ends_with(".json"): continue
			var baked: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/link_routes/" + file))
			_check(baked is Dictionary, "%s parses" % file)
			if not baked is Dictionary: continue
			var stage := file.trim_prefix(key + "-").trim_suffix(".json")
			var kept: Array[Dictionary] = []
			for link: Dictionary in baked.links:
				var style := str(link.get("style", ""))
				var reason := str(link.get("reason", ""))
				var where := "%s %s: %s to %s" % [key, stage, link.control, link.gate]
				if style == LinkChooser.GLOW:
					glow += 1
					_check(reason in LinkChooser.REASONS, "%s: a glow's reason is one the chooser names (%s)" % [where, reason])
					continue
				_check(style in LinkChooser.STYLES, "%s: a link is a winch rope or a pipe (%s)" % [where, style])
				if style == LinkChooser.PIPE:
					piped += 1
					_check(reason.is_empty(), "%s: a pipe has no reason (%s)" % [where, reason])
					continue
				real += 1
				_check(reason.is_empty(), "%s: a real link has no reason (%s)" % [where, reason])
				_check(_way_length(link) <= LinkChooser.LINK_MAX + 0.01, "%s: a real link is short (%.1f m, most %.1f m)" % [where, _way_length(link), LinkChooser.LINK_MAX])
				for other: Dictionary in kept:
					_check(str(other.gate) != str(link.gate), "%s: another control's link already reaches %s" % [where, link.gate])
					_check(not ControlLinks.bake_cross(link, other), "%s: crosses the link of %s" % [where, other.control])
				kept.append(link)
		per_level[key] = [real, glow, piped]
	for key: String in per_level: print("LINKS %s: %d real, %d glow, %d pipe" % [key, per_level[key][0], per_level[key][1], per_level[key][2]])
	var target := OS.get_environment(WRITE_ENV)
	if not target.is_empty():
		var out := FileAccess.open(target, FileAccess.WRITE)
		out.store_string(JSON.stringify(per_level, "\t", true) + "\n")
		out.close()
		print("WROTE ", target)
		quit(0)
		return
	var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	_check(listed is Dictionary, "The line list parses: %s" % LIST)
	if listed is Dictionary:
		for key: String in per_level:
			_check(listed.has(key) and listed[key].size() == 3 and int(listed[key][0]) == per_level[key][0] and int(listed[key][1]) == per_level[key][1] and int(listed[key][2]) == per_level[key][2], "%s: %s real, glow and pipe links, listed %s: rewrite %s if intended" % [key, per_level[key], listed.get(key), LIST])
		for key: String in listed: _check(per_level.has(key), "%s is no longer a level: take it off %s" % [key, LIST])
	print("LINK LINES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The metres a link runs.
static func _way_length(link: Dictionary) -> float:
	var flat := Marshalls.base64_to_raw(str(link.pts)).to_float32_array()
	var length := 0.0
	for index in range(3, flat.size(), 3):
		length += Vector3(flat[index], flat[index + 1], flat[index + 2]).distance_to(Vector3(flat[index - 3], flat[index - 2], flat[index - 1]))
	return length

## The glow's own rules, on a made-up way: the whole strip lights together (a fade in, a
## hold and a fade out, no head running along it), its length scales its time between a least
## and a most, a stair stays lit while a drop down a wall and the way under a deck do not,
## and a ring marks the control and what it moves.
func _glow_shape() -> void:
	var source := FileAccess.get_file_as_string("res://presentation/kit/control_links.gd")
	_check(not source.contains("GLOW_TRAIL") and not source.contains("instance uniform float head"), "the glow has no head running along a tail")
	_check(is_equal_approx(ControlLinks.envelope(0.0), 0.0) and is_equal_approx(ControlLinks.envelope(1.0), 0.0), "the glow starts and ends dark")
	_check(is_equal_approx(ControlLinks.envelope(0.5), 1.0), "the glow holds fully lit through the middle of its trip")
	_check(ControlLinks.envelope(0.1) > 0.0 and ControlLinks.envelope(0.1) < 1.0 and ControlLinks.envelope(0.95) > 0.0 and ControlLinks.envelope(0.95) < 1.0, "the glow fades in and out")
	_check(is_equal_approx(ControlLinks.trip_seconds(0.1, false), ControlLinks.GLOW_MIN) and is_equal_approx(ControlLinks.trip_seconds(500.0, false), ControlLinks.GLOW_MAX), "a glow's time stays between its least and most")
	_check(ControlLinks.trip_seconds(6.0, false) < ControlLinks.trip_seconds(12.0, false), "a longer way lights longer")
	_check(is_equal_approx(ControlLinks.trip_seconds(6.0, true), ControlLinks.GLOW_STILL), "a still glow takes one fixed time")
	var radius := 0.045
	var top := LinkRoute.ROOF + radius
	var pts := PackedVector3Array([Vector3(0, top, 0), Vector3(2, top, 0), Vector3(3, top + 0.8, 0), Vector3(5, top + 0.8, 0), Vector3(5, top + 0.8, 3), Vector3(5, top - 0.2, 3.05), Vector3(5, top - 0.2, 4)])
	var floors := [{"y": 0.0, "pieces": [Rect2(-1, -1, 3.2, 2)], "bounds": Rect2()}, {"y": 0.8, "pieces": [Rect2(2.8, -1, 3, 4.2)], "bounds": Rect2()}]
	var under := PackedByteArray([0, 0, 0, 0, 0, 0, 0])
	var length := 0.0
	for index in range(1, pts.size()): length += pts[index - 1].distance_to(pts[index])
	var link := {"pts": pts, "under": under, "length": length, "radius": radius, "floors": floors}
	var quads: Dictionary = ControlLinks._strip_quads(link)
	# The level piece on the lower floor, the stair and the level piece on the upper floor are lit;
	# the drop down a wall and the piece over the void below it are not.
	_check((quads.verts as PackedVector3Array).size() == 4 * 4, "a stair stays lit, a drop down a wall and the void do not (%d corners)" % (quads.verts as PackedVector3Array).size())
	var climbs := false
	for vert: Vector3 in quads.verts: climbs = climbs or vert.y > 0.5
	_check(climbs, "the lit stair rises with the stair")
	under[1] = 1
	link["under"] = under
	_check((ControlLinks._strip_quads(link).verts as PackedVector3Array).size() < (quads.verts as PackedVector3Array).size(), "the way under a deck is not lit")
	link["anchor"] = Vector3(-0.5, 0.4, 0.0)
	link["foot"] = 0.4
	link["target"] = {"centre": Vector2(5, 3), "radius": 0.7}
	var rings := ControlLinks.ring_spots(link)
	_check(rings.size() == 2 and absf((rings[0].at as Vector3).x + 0.5) < 0.001 and absf((rings[1].at as Vector3).z - 3.0) < 0.001, "a ring lies at the control and one at what it moves")
	link["target"] = {"centre": Vector2(0.4, 0.6), "radius": 0.7}
	_check(ControlLinks.ring_spots(link).size() == 1, "a control and what it moves within 1.5 m show one ring")
	link["target"] = {"centre": Vector2(1.6, 0.0), "radius": 1.5}
	var apart := ControlLinks.ring_spots(link)
	var gap := Vector2((apart[1].at as Vector3).x - (apart[0].at as Vector3).x, (apart[1].at as Vector3).z - (apart[0].at as Vector3).z).length()
	_check(apart.size() == 2 and gap >= (float(apart[0].size) + float(apart[1].size)) * 0.5 - 0.001, "two rings farther apart never overlap")

## A pipe lies on open floor only as a short stub (LinkChooser.PIPE_STUB_MAX): a way that runs
## a metre onto a floor and down a wall fits, one that crosses the floor for metres does not
## (the sweep, tests/control_links_sweep.gd, holds every chapter's pipes to it).
func _stub_shape() -> void:
	var radius := 0.045
	var top := LinkRoute.ROOF + radius
	var floors := [{"y": 0.0, "pieces": [Rect2(-1, -1, 8, 3)], "bounds": Rect2()}]
	var short := PackedVector3Array([Vector3(0, top, 0), Vector3(0.8, top, 0), Vector3(0.8, top - 1.0, 0.1), Vector3(0.8, top - 1.0, 3.0)])
	var across := PackedVector3Array([Vector3(0, top, 0), Vector3(2.5, top, 0), Vector3(2.5, top - 1.0, 0.1), Vector3(2.5, top - 1.0, 3.0)])
	var fits := []
	for pts: PackedVector3Array in [short, across]:
		var link := {"pts": pts, "under": PackedByteArray([0, 0, 0, 0]), "radius": radius, "floors": floors}
		fits.append(LinkChooser.pipe_fits(ControlLinks.way_stats(link)))
	_check(fits[0] and not fits[1], "a pipe fits with a short stub on the floor and not across it: %s" % [fits])
