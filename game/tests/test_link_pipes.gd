extends SceneTree
## The line guard: a control leaves a permanent line in a level only where a short,
## clean one fits (kit/link_chooser.gd verdict, which tests/control_links_sweep.gd
## holds every drawn line to): a winch's rope or chain to an eye, or a pipe; every
## other control draws nothing (style "glow", the name the bakes keep: its letter
## marks tie it). Reads the committed link bakes (content/link_routes/, which the
## sweep proves match the router) of every stage of the latest version of each chapter:
## - every link has a style the chooser lays (crank, pipe, glow);
## - a drawn link has no reason; no two drawn links (ropes and pipes alike) reach
##   the same crossing or leave the same control, and no rope crosses another;
## - an unlined pair carries a reason the chooser names;
## - the real links, glows and pipes per level are exactly fixtures/link_pipes.json (a
##   level that gains a line fails until the list names it).
## Rewrite the list after an intended change with AFTER_YOU_WRITE_PIPES=<absolute path of
## game/tests/fixtures/link_pipes.json>.
const LinkChooser = preload("res://presentation/kit/link_chooser.gd")
const ControlLinks = preload("res://presentation/kit/control_links.gd")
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
				for other: Dictionary in kept:
					# A crossing may be reached once at each end (ControlLinks._reach_key): two links to one gate end at different posts.
					_check(str(other.gate) != str(link.gate) or _ends(other).distance_to(_ends(link)) > 0.5, "%s: the %s of %s already reaches %s" % [where, other.style, other.control, link.gate])
					_check(str(other.control) != str(link.control), "%s: %s already has its %s, to %s" % [where, link.control, other.style, other.gate])
					if style == "crank" and str(other.style) == "crank": _check(not ControlLinks.bake_cross(link, other), "%s: crosses the rope of %s" % [where, other.control])
				kept.append(link)
				if style == LinkChooser.PIPE:
					piped += 1
					_check(reason.is_empty(), "%s: a pipe has no reason (%s)" % [where, reason])
					continue
				real += 1
				_check(reason.is_empty(), "%s: a real link has no reason (%s)" % [where, reason])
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

func _bead_shape() -> void:
	var source := FileAccess.get_file_as_string("res://presentation/kit/control_links.gd")
	_check(not source.contains("GLOW_SHADER") and not source.contains("ring_spots") and not source.contains("_strip_quads"), "no glow strip or ring is drawn")
	_check(is_equal_approx(ControlLinks.trip_seconds(0.1, false), ControlLinks.BEAD_MIN) and is_equal_approx(ControlLinks.trip_seconds(500.0, false), ControlLinks.BEAD_MAX), "a bead's time stays between its least and most")
	_check(ControlLinks.trip_seconds(6.0, false) <= ControlLinks.trip_seconds(12.0, false), "a longer pipe takes no less time")
	_check(is_equal_approx(ControlLinks.trip_seconds(6.0, true), ControlLinks.BEAD_STILL), "a still bead takes one fixed time")


## Where a baked link ends (its last point, packed in "pts").
func _ends(link: Dictionary) -> Vector3:
	var flat := Marshalls.base64_to_raw(str(link.pts)).to_float32_array()
	return Vector3(flat[flat.size() - 3], flat[flat.size() - 2], flat[flat.size() - 1])
