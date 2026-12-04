extends SceneTree
## The pipe guard: a control's link is a rod, chain, rope or crank (kit/link_chooser.gd)
## and a pipe only where none fits. Reads the committed link bakes (content/link_routes/,
## which tests/control_links_sweep.gd proves match the router) of every stage of the latest
## version of each chapter and counts the pipes per level:
## - every pipe carries a reason the chooser names, and a pipe is only left where the way
##   over the floors is longer than a chain follows (LinkChooser.WAY_MAX), so no pipe is
##   used where a chain along the way fits;
## - every other link has a style the chooser lays and no reason;
## - the pipes left are exactly the list in fixtures/link_pipes.json (a new pipe fails until
##   the chooser lays a real link for it or the list names it, with its reason).
## Rewrite the list after an intended change with AFTER_YOU_WRITE_PIPES=<absolute path of
## game/tests/fixtures/link_pipes.json>.
const LinkChooser = preload("res://presentation/kit/link_chooser.gd")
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
	var found: Dictionary = {}
	var per_level: Dictionary = {}
	var latest: Array = Sweep.latest_keys()
	for key: String in latest:
		var pipes := 0
		var links := 0
		for file: String in DirAccess.get_files_at("res://content/link_routes"):
			if not file.begins_with(key + "-") or not file.ends_with(".json"): continue
			var baked: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/link_routes/" + file))
			_check(baked is Dictionary, "%s parses" % file)
			if not baked is Dictionary: continue
			var stage := file.trim_prefix(key + "-").trim_suffix(".json")
			for link: Dictionary in baked.links:
				links += 1
				var style := str(link.get("style", ""))
				var reason := str(link.get("reason", ""))
				var where := "%s %s: %s to %s" % [key, stage, link.control, link.gate]
				if style == "pipe":
					pipes += 1
					var at := "%s %s|%s|%s" % [key, stage, link.control, link.gate]
					found[at] = reason
					_check(reason in LinkChooser.REASONS, "%s: a pipe's reason is one the chooser names (%s)" % [where, reason])
					_check(_way_length(link) > LinkChooser.WAY_MAX, "%s: a pipe is left only where the way is longer than a chain follows (%.1f m, most %.1f m)" % [where, _way_length(link), LinkChooser.WAY_MAX])
				else:
					_check(style in LinkChooser.STYLES, "%s: the link is a rod, chain, rope or crank (%s)" % [where, style])
					_check(reason.is_empty(), "%s: a real link has no reason (%s)" % [where, reason])
		per_level[key] = [links, pipes]
	for key: String in per_level: print("PIPES %s: %d of %d links" % [key, per_level[key][1], per_level[key][0]])
	var target := OS.get_environment(WRITE_ENV)
	if not target.is_empty():
		var out := FileAccess.open(target, FileAccess.WRITE)
		out.store_string(JSON.stringify(found, "\t", true) + "\n")
		out.close()
		print("WROTE ", target)
		quit(0)
		return
	var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	_check(listed is Dictionary, "The pipe list parses: %s" % LIST)
	if listed is Dictionary:
		for at: String in found: _check(listed.has(at), "%s is a new pipe: lay a real link for it, or list it in %s with its reason" % [at, LIST])
		for at: String in listed: _check(found.has(at), "%s is no longer a pipe: take it off %s" % [at, LIST])
		for at: String in found: _check(not listed.has(at) or listed[at] == found[at], "%s: its reason changed" % at)
	print("LINK PIPES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The metres a link runs.
static func _way_length(link: Dictionary) -> float:
	var flat := Marshalls.base64_to_raw(str(link.pts)).to_float32_array()
	var length := 0.0
	for index in range(3, flat.size(), 3):
		length += Vector3(flat[index], flat[index + 1], flat[index + 2]).distance_to(Vector3(flat[index - 3], flat[index - 2], flat[index - 1]))
	return length
