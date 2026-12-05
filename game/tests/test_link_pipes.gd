extends SceneTree
## The line guard: a control leaves a permanent line in a level only where one
## fits. A link is a real one (a winch's thick rope to an eye) where the straight
## run is short, clean and over water, a pipe where a fair share of its way runs
## over water or a gap, or under a deck (kit/link_chooser.gd), never across open floor, and every
## other control draws nothing (style "glow", the name the bakes keep: its letter marks tie it). Reads the committed link bakes (content/link_routes/,
## which tests/control_links_sweep.gd proves match the router) of every stage of the
## latest version of each chapter:
## - every link has a style the chooser lays (crank, pipe, glow);
## - a real link is at most LinkChooser.LINK_MAX long, has no reason, shares its
##   crossing with no other real link and crosses none;
## - a pipe has no reason (the sweep proves its way mostly leaves open floor);
## - an unlined pair carries a reason the chooser names;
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
	_bead_shape()
	_stub_shape()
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

## The bead's own rules: its time follows its pipe's length between a least and a most, and a
## still bead takes one fixed time; no glow strip or ring code is left.
func _bead_shape() -> void:
	var source := FileAccess.get_file_as_string("res://presentation/kit/control_links.gd")
	_check(not source.contains("GLOW_SHADER") and not source.contains("ring_spots") and not source.contains("_strip_quads"), "no glow strip or ring is drawn")
	_check(is_equal_approx(ControlLinks.trip_seconds(0.1, false), ControlLinks.BEAD_MIN) and is_equal_approx(ControlLinks.trip_seconds(500.0, false), ControlLinks.BEAD_MAX), "a bead's time stays between its least and most")
	_check(ControlLinks.trip_seconds(6.0, false) <= ControlLinks.trip_seconds(12.0, false), "a longer pipe takes no less time")
	_check(is_equal_approx(ControlLinks.trip_seconds(6.0, true), ControlLinks.BEAD_STILL), "a still bead takes one fixed time")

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
