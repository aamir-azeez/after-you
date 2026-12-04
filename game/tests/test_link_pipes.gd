extends SceneTree
## The line guard: no control leaves a permanent pipe line in a level. A control's
## link is a real one (a winch's thick rope to an eye) only where the
## straight run is short, clean and over water (kit/link_chooser.gd), and every other control
## shows nothing at rest (style "glow"; a glow runs along its way only while the
## control is used). Reads the committed link bakes (content/link_routes/, which
## tests/control_links_sweep.gd proves match the router) of every stage of the
## latest version of each chapter:
## - no pipe-end piece (cap, collar, strap, bracket) is left in the link kit;
## - no link has the style "pipe" or any style the chooser does not lay, and the
##   baked mesh has no pipe surface;
## - a real link is at most LinkChooser.LINK_MAX long, has no reason, shares its
##   crossing with no other real link and crosses none;
## - a glow carries a reason the chooser names;
## - the real links and glows per level are exactly fixtures/link_pipes.json (a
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
	var source := FileAccess.get_file_as_string("res://presentation/kit/control_links.gd")
	for word: String in ["func _pipe(", "func _cap(", "func _brackets(", "func _chain(", "COLLAR", "STRAP_EVERY", "BRACKET_EVERY"]:
		_check(not source.contains(word), "control_links.gd has no pipe-end piece or pipe fitting (%s)" % word)
	_check(not ("pipe" in ControlLinks.SURFACES) and not ("fitting" in ControlLinks.SURFACES), "the baked mesh has no pipe or fitting surface")
	var per_level: Dictionary = {}
	var latest: Array = Sweep.latest_keys()
	for key: String in latest:
		var real := 0
		var glow := 0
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
				real += 1
				_check(style in LinkChooser.STYLES, "%s: no pipe line is laid, a link is a winch rope (%s)" % [where, style])
				_check(reason.is_empty(), "%s: a real link has no reason (%s)" % [where, reason])
				_check(_way_length(link) <= LinkChooser.LINK_MAX + 0.01, "%s: a real link is short (%.1f m, most %.1f m)" % [where, _way_length(link), LinkChooser.LINK_MAX])
				for other: Dictionary in kept:
					_check(str(other.gate) != str(link.gate), "%s: another control's link already reaches %s" % [where, link.gate])
					_check(not ControlLinks.bake_cross(link, other), "%s: crosses the link of %s" % [where, other.control])
				kept.append(link)
		per_level[key] = [real, glow]
	for key: String in per_level: print("LINKS %s: %d real, %d glow" % [key, per_level[key][0], per_level[key][1]])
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
			_check(listed.has(key) and int(listed[key][0]) == per_level[key][0] and int(listed[key][1]) == per_level[key][1], "%s: %s real and glow links, listed %s: rewrite %s if intended" % [key, per_level[key], listed.get(key), LIST])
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
