extends RefCounted
## Puzzle building blocks: the pieces chapters keep repeating, placed by name
## in a stage's "blocks" list and expanded into plain definition data (pads,
## levers, selectors, gates, drops, goals) before anything hashes it. A
## catalog returns expand(its source); the result is an ordinary definition,
## so the engines, the hashes and the recordings never see a block, and a
## stage written with blocks hashes the same as the same stage written by hand.
##
## Pure and deterministic: static functions on plain data, no state, no
## caches, nothing from presentation or services. Safe on any thread.
##
## A block is a Dictionary with "block" naming it. Pads, levers and selectors
## are given either as an id already placed (a String) or inline (a Dictionary
## with "id", "at" [x, z] cm, "surface", "owner" "p0"/"p1", optional "radius"
## and, on a journey, "height"); an inline one is placed where the block stands
## in the list. Each block appends to the stage's arrays (and the level's
## "drops" and "access_zones") in list order, after anything the stage already
## lists, so the order of blocks is the order of the published arrays.
##
## Blocks (C cooperative rules, schema 6; J journey rules, schema 7):
##   pad, lever          C J  place a pressure pad or a lever
##   selector              J  place a selector: "values", "initial". Selectors
##                            with one "joined" name turn as one, whichever of
##                            them is turned (the two ends of a ribbon)
##   open_route          C J  "routes" always open
##   hold_door           C J  "pad" holds "routes" open; with "lever", only
##                            while that lever is pulled too. "finish": hold
##                            ticks makes holding it the first turn's goal (C)
##   relay_lever         C J  "lever" opens "routes"; "second_lever" as well
##   selector_gate         J  "selector" opens each of "routes" {route: value
##                            or [values]} at its value
##   match_selectors       J  "routes" open while "selector" stands at the
##                            same value as "matches", one of "values"
##   weight_pad          C    a ball pad "id" for "ball" opens "routes"
##                            (optional "lever" too)
##   one_way_drop        C J  a drop "id", "rect", "from" surface "to" surface
##                            ("height", default 0), behind "lever" if given;
##                            "lip": {"id", "rect", "owner"} lets only that
##                            spirit onto its edge
##   ring_bell           C J  the stage's goal: a bell "id" at "at" for
##                            "owner"; "when" (J) holds it until then. A when
##                            that asks for an item carried ({"item_id",
##                            "carried": true}) is never written that way (owner,
##                            2026-11-22): the goal gets a pedestal item spot
##                            in front of it and the need becomes the item
##                            resting there (goal_pedestals, _goal_pedestals).
##                            "pedestal": [x, z] nudges the spot when the auto
##                            place does not fit (listed in ADDING-A-CHAPTER.md)
##   raw                 C J  appends its own arrays as written: the escape
##                            hatch for one-off wiring between blocks
## The new pieces (J, rules 20, core/physical/pieces_rules.gd; the level pins
## them with PiecesRules.pin):
##   fog_lantern           J  "lever" lights the lantern; its pump floods each
##                            of "floods" and drains each of "drains" ({route:
##                            when or {}}): a flooded route holds only while its
##                            when does and the lantern is out, a drained one
##                            only while its when does and the lantern burns.
##                            (A pan it fills is the weight_lift's "also".)
##   crank_bridge          J  "lever" (a crank) or "pads" (crank boards, any one
##                            held) lays each of "routes" across
##   weight_pan            J  "pad" (a pan: a pip, or one of "items" resting in
##                            it) holds each of "routes" open
##   platform              J  a moving platform "id" whose "stops" {route:
##                            when} it stands at while that when holds;
##                            "pace_cm" how fast it goes, cm a second;
##                            "solid": under its deck it is walls to a jump
##                            (core/physical/low_gravity.gd); with "rim"
##                            {"centre_cm": [x, height], "turn"} it is a cabin on a
##                            wheel and goes round between them (pieces_rules.gd)
##                            (a deck on a cart pulled from place to place: the static rolling_deck writes it and its pulls)
##   weight_lift           J  platform "id" at "high" while something heavy
##                            sits in one of "pads" (a pip, or one of "items")
##                            or "also" holds, and none in "top_pads"; at "low"
##                            otherwise
##   rope_raft             J  platform "id" at the stop "stops" {value: route}
##                            names for its rope wheel "selector"'s value
##   swing_span            J  a plank bridge "id" turning on its post at
##                            "pivot" [x, z] to the stop "stops" {value: route}
##                            names for its "tiller"'s value ({"id",
##                            "surface", "owner"}: a selector on the post, its
##                            values the stops' in order, the first to start);
##                            with no tiller it rests at its first stop, open
##   sinking_stones        J  "stones" that hold one pip each, open while
##                            "when" holds (always without one)
##   rope_ladder           J  "stairs" climbed up only, always hung
## Ladders, the wheel ride and rope bridges also say "hands": true (both
## hands needed: a pip that steps on carrying an item drops it and the turn ends).
##   wheel_ride            J  a big wheel carrying its bucket (platform "id") up
##                            from the stop "low" to the stop "high" while
##                            "when" holds and down while it does not; both
##                            stops need both hands. A pip left on the car at
##                            the top tips off (PiecesRules WHEEL_STAY_TICKS)
##   falls_path            J  "routes" behind a waterfall, dry while "lever"
##                            (its water gate) is on
##   swinging_bucket       J  swing "id" hung from a crane at "pivot" [x, z]
##                            sweeps "lane" {"surface", "rect"}
##                            on a steady beat (core/physical/swings.gd):
##                            "period", "sweep", "warn", "offset" ticks
##                            (90, 30, 30, 0), "outcome" ("drowned"). "brake"
##                            (a pad, inline or by id, or any when) parks it
##                            the next time it swings back, while it holds
##   light                 J  the stage's light (core/physical/light_pieces.gd)
##                            inside "bounds": "lamps" [{id, at, facing, when?}]
##                            (a lamp with a when lights only while it holds: a
##                            light pad, a lens in its cradle), "mirrors"
##                            (inline mirror controls with "initial"),
##                            "fixed_mirrors" [{id, at, orientation}] that only a
##                            selector turns, "selectors" (inline, with
##                            "optics" {value: {id: {orientation?, enabled?}}}),
##                            "receivers" [{id, at}] and "routes" {route:
##                            receiver or [receivers]}: each route open while
##                            its receiver (any of them) is lit. One a stage.
## An item term ("items", carried items on train/new-pieces-carry) is
## {"item_id", "spot_id"} with the pan's own id as its spot.

const Solid = preload("res://core/solid_footprint.gd")
const GoalPlate = preload("res://core/goal_plate.gd")
const COOPERATIVE := "cooperative"
const JOURNEY := "journey"
## Default reach of each placed thing, cm.
const RADIUS := {"pad": 32, "lever": 28, "selector": 28, "mirror": 28, "bell": 28, "ball_pad": 36}
## Level arrays a block may append to; everything else is the stage's.
const LEVEL_ARRAYS := ["drops", "access_zones", "item_spots"]
## A goal's pedestal (the shared item spot a goal that needs an item gets, in the
## solid look First Steps' pedestal has): its spot radius, its solid drum and the
## reach a pip puts down from beside it (cm). Its cap is drawn PEDESTAL_DRAWN_CM
## from its centre and a goal (bell frame, plate and need tokens) GOAL_DRAWN_CM
## (kit/pieces/socket.gd, kit/pieces/goal.gd: test_goal_pedestal checks both), so the
## spot stands PEDESTAL_GAP_CM past both, in front of the goal (+z, toward the camera).
const PEDESTAL := {"radius_cm": 36, "solid": {"radius_cm": 28, "reach_cm": 20}}
const PEDESTAL_DRAWN_CM := 37
const GOAL_DRAWN_CM := 55
## A plate goal (core/goal_plate.gd) is drawn this far past its radius (cm): the base squircle's corners.
const PLATE_DRAWN_PAST_CM := 8
const PEDESTAL_GAP_CM := 8
## Drawn reach of what else stands on the floor (cm): a lever or selector (its knob
## swept up VIEW 60 cm), a pad or anything else flat.
const LEVER_DRAWN_CM := 30
const FLAT_DRAWN_CM := 50
const VIEW := Vector2(-3.0, -10.0) / 13.0
## Where the pedestal is tried round its goal, from straight in front, each turn
## (radians from +z, alternating sides); then the ring grows by RING_STEP_CM.
const PEDESTAL_TURNS := [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.2, -2.2, 3.1416]
const RING_STEP_CM := 24
## What each block must name.
const NEEDS := {
	"pad": ["id", "at", "surface", "owner"], "lever": ["id", "at", "surface", "owner"],
	"selector": ["id", "at", "surface", "owner", "values", "initial"],
	"open_route": ["routes"], "hold_door": ["pad", "routes"], "relay_lever": ["lever", "routes"],
	"selector_gate": ["selector", "routes"], "match_selectors": ["selector", "matches", "values", "routes"],
	"weight_pad": ["id", "at", "surface", "ball", "routes"], "one_way_drop": ["id", "rect", "from", "to"],
	"ring_bell": ["id", "at", "surface", "owner"], "raw": [],
	"fog_lantern": ["lever"], "crank_bridge": ["routes"], "weight_pan": ["pad", "routes"],
	"platform": ["id", "stops"], "weight_lift": ["id", "low", "high", "pads"],
	"rope_raft": ["id", "selector", "stops"], "sinking_stones": ["stones"], "rope_ladder": ["stairs"],
	"wheel_ride": ["id", "low", "high", "when"], "falls_path": ["lever", "routes"], "light": ["bounds"],
	"swinging_bucket": ["id", "pivot", "lane"], "swing_span": ["id", "pivot", "stops"],
}
## A swinging bucket's beat when the block gives none (ticks): a 3 s beat,
## 1 s across the lane after 1 s of warning.
const SWING_BEAT := {"period": 90, "sweep": 30, "warn": 30, "offset": 0}
## The new pieces' blocks (rules 20).
const PIECE_BLOCKS := ["fog_lantern", "crank_bridge", "weight_pan", "platform", "weight_lift", "rope_raft", "sinking_stones", "rope_ladder", "wheel_ride", "falls_path", "swinging_bucket", "swing_span", "light"]
## Blocks each family's rules can play.
const FAMILY_BLOCKS := {
	COOPERATIVE: ["pad", "lever", "open_route", "hold_door", "relay_lever", "weight_pad", "one_way_drop", "ring_bell", "raw"],
	JOURNEY: ["pad", "lever", "selector", "open_route", "hold_door", "relay_lever", "selector_gate", "match_selectors", "one_way_drop", "ring_bell", "raw"] + PIECE_BLOCKS,
}

## The definition with every stage's "blocks" expanded in place and removed.
## A block this family cannot play, or one missing what it needs, is left out;
## problems() names it. Hand controls get the one solid rule the chapter
## catalogs apply (core/solid_footprint.gd with_hands), so a stage written
## with blocks is the same definition as the stage written by hand.
static func expand(source: Dictionary) -> Dictionary:
	var level: Dictionary = source.duplicate(true)
	var family := family_of(level)
	for stage: Dictionary in level.get("stages", []):
		if not stage.has("blocks"): continue
		var blocks: Array = stage.blocks
		stage.erase("blocks")
		for block: Dictionary in blocks:
			if _missing(block, family).is_empty(): _emit(level, stage, block, family)
		_goal_pedestals(level, stage, blocks, family)
	return Solid.with_hands(level)

## "cooperative" for the schema-6 physical rules, "journey" for schema 7.
static func family_of(level: Dictionary) -> String:
	match int(level.get("schema_version", 0)):
		6: return COOPERATIVE
		7: return JOURNEY
	return ""

## Every block that would be left out or wired to nothing, as messages.
static func problems(source: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var family := family_of(source)
	if family.is_empty(): found.append("Blocks need a cooperative (schema 6) or journey (schema 7) definition")
	for stage: Dictionary in source.get("stages", []):
		for block: Dictionary in stage.get("blocks", []):
			for message: String in _missing(block, family): found.append("%s: %s" % [stage.get("id", "?"), message])
		var lights: int = stage.get("blocks", []).filter(func(block: Dictionary) -> bool: return block.get("block") == "light").size()
		if lights > 1 or (lights == 1 and stage.has("optical_field")): found.append("%s: a stage has one light" % stage.get("id", "?"))
	if not found.is_empty(): return found
	var level := expand(source)
	var routes: Array = []
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []) + level.get("drops", []): routes.append(str(route.id))
	for stage: Dictionary in level.stages:
		var placed: Array = []
		for field: String in ["pressure_pads", "levers", "controls", "ball_pads"]:
			for item: Dictionary in stage.get(field, []):
				if str(item.id) in placed: found.append("%s: %s is placed twice" % [stage.id, item.id])
				placed.append(str(item.id))
		for gate: Dictionary in stage.get("gates", []):
			if str(gate.route_id) not in routes: found.append("%s: gate on a route the level lacks: %s" % [stage.id, gate.route_id])
			for id: String in _wired(gate, family):
				if id not in placed: found.append("%s: %s wires %s, which the stage does not place" % [stage.id, gate.route_id, id])
		for swing: Dictionary in stage.get("swings", []):
			var ids: Array = []
			_terms(swing.get("brake", {}), ids)
			for id: String in ids:
				if id not in placed: found.append("%s: swing %s brakes on %s, which the stage does not place" % [stage.id, swing.id, id])
	for drop: Dictionary in level.get("drops", []):
		var lever := str(drop.get("requires_lever", ""))
		if not lever.is_empty() and not level.stages.any(func(stage: Dictionary) -> bool: return stage.get("levers", []).any(func(item: Dictionary) -> bool: return item.id == lever)):
			found.append("Drop %s waits on lever %s, which no stage places" % [drop.id, lever])
	return found

## What a block lacks for this family, as messages: anything expand() would
## otherwise trip on or write wrongly.
static func _missing(block: Dictionary, family: String) -> Array[String]:
	var kind := str(block.get("block", ""))
	var found: Array[String] = []
	if not FAMILY_BLOCKS.get(family, []).has(kind):
		found.append("block %s does not play in the %s rules" % [kind, family])
		return found
	var needs: Array = NEEDS[kind]
	for field: String in needs:
		if not block.has(field): found.append("block %s needs %s" % [kind, field])
	if not found.is_empty(): return found
	for field: String in ["pad", "lever", "second_lever"]:
		var given: Variant = block.get(field)
		if given is Dictionary: _need(found, kind, field, given, ["id", "at", "surface", "owner"])
	for field: String in ["selector", "matches"]:
		var given: Variant = block.get(field)
		if given is Dictionary: _need(found, kind, field, given, ["id", "at", "surface", "owner", "values", "initial"])
	if kind == "selector": _need(found, kind, "selector", block, ["values"])
	if kind == "selector_gate":
		if not block.routes is Dictionary: found.append("block selector_gate's routes must map each route to its value")
	elif block.has("routes") and kind != "light" and not block.routes is Array: found.append("block %s's routes must be a list" % kind)
	_piece_missing(found, kind, block)
	if kind == "match_selectors" and not block.values is Array: found.append("block match_selectors's values must be a list")
	if block.get("lip") != null: _need(found, kind, "lip", block.lip, ["id", "rect", "owner"])
	for field: String in ["at", "rect"]:
		if block.has(field) and not block[field] is Array: found.append("block %s's %s must be a list" % [kind, field])
	if kind == "hold_door" and block.has("finish") and family != COOPERATIVE: found.append("block hold_door's finish is the cooperative hold rule")
	if kind == "raw":
		for field: String in block:
			if field != "block" and not block[field] is Array: found.append("block raw's %s must be a list" % field)
	return found

## The new pieces' own shapes (rules 20).
static func _piece_missing(found: Array[String], kind: String, block: Dictionary) -> void:
	match kind:
		"fog_lantern":
			for field: String in ["floods", "drains"]:
				if block.has(field) and (not block[field] is Dictionary or block[field].values().any(func(when: Variant) -> bool: return not when is Dictionary)): found.append("block fog_lantern's %s must map each route to a when ({} for none)" % field)
		"crank_bridge":
			if block.has("lever") == block.has("pads"): found.append("block crank_bridge needs a lever (a crank) or pads (crank boards), not both")
			if block.has("pads"): _pads_missing(found, kind, block, "pads")
		"weight_pan":
			if block.has("items") and not block.items is Array: found.append("block weight_pan's items must be a list")
		"wheel_ride":
			if not block.when is Dictionary: found.append("block wheel_ride's when must be a when")
		"rope_ladder":
			if not block.stairs is Array: found.append("block rope_ladder's stairs must be a list")
		"platform":
			if not block.stops is Dictionary or block.stops.size() < 2 or block.stops.values().any(func(when: Variant) -> bool: return not when is Dictionary): found.append("block platform's stops must map two routes or more to their whens")
		"weight_lift":
			for field: String in ["pads", "top_pads"]:
				if block.has(field): _pads_missing(found, kind, block, field)
			if block.has("also") and not block.also is Dictionary: found.append("block weight_lift's also must be a when")
			if block.has("items") and not block.items is Array: found.append("block weight_lift's items must be a list")
		"rope_raft":
			if not block.stops is Dictionary or block.stops.size() < 2: found.append("block rope_raft's stops must map two values or more to routes")
		"swing_span":
			if not block.stops is Dictionary or block.stops.size() < 2: found.append("block swing_span's stops must map two values or more to routes")
			if not (block.pivot is Array and block.pivot.size() == 2): found.append("block swing_span's pivot must be [x, z]")
			if block.has("tiller"): _need(found, kind, "tiller", block.tiller, ["id", "surface"])
		"swinging_bucket":
			_need(found, kind, "lane", block.lane, ["surface", "rect"])
			if not block.pivot is Array: found.append("block swinging_bucket's pivot must be a list")
			if block.get("brake") is Dictionary and block.brake.has("at"): _need(found, kind, "brake", block.brake, ["id", "at", "surface", "owner"])
		"sinking_stones":
			if not block.stones is Array: found.append("block sinking_stones's stones must be a list")
			if block.has("when") and not block.when is Dictionary: found.append("block sinking_stones's when must be a when")
		"light":
			if not block.bounds is Array or block.bounds.size() != 4: found.append("block light's bounds must be [x0, z0, x1, z1]")
			var parts := {"lamps": ["id", "at", "facing"], "mirrors": ["id", "at", "surface", "owner", "initial"], "fixed_mirrors": ["id", "at", "orientation"],
				"selectors": ["id", "at", "surface", "owner", "values", "initial", "optics"], "receivers": ["id", "at"]}
			for field: String in parts:
				if not block.has(field): continue
				if not block[field] is Array:
					found.append("block light's %s must be a list" % field)
					continue
				for given: Variant in block[field]: _need(found, kind, field, given, parts[field])
			for lamp: Variant in block.get("lamps", []):
				if lamp is Dictionary and lamp.has("when") and not lamp.when is Dictionary: found.append("block light's lamp %s: when must be a when" % lamp.get("id", "?"))
			if block.has("routes") and not block.routes is Dictionary: found.append("block light's routes must map each route to its receivers")

static func _pads_missing(found: Array[String], kind: String, block: Dictionary, field: String) -> void:
	if not block[field] is Array or block[field].is_empty():
		found.append("block %s's %s must be a list of pads" % [kind, field])
		return
	for pad: Variant in block[field]:
		if pad is Dictionary: _need(found, kind, field, pad, ["id", "at", "surface", "owner"])

static func _need(found: Array[String], kind: String, field: String, given: Variant, parts: Array) -> void:
	if not given is Dictionary:
		found.append("block %s's %s must be a dictionary" % [kind, field])
		return
	for part: String in parts:
		if not given.has(part): found.append("block %s's %s needs %s" % [kind, field, part])
	for part: String in ["at", "rect"]:
		if given.has(part) and not given[part] is Array: found.append("block %s's %s %s must be a list" % [kind, field, part])
	if given.has("values") and not given.values is Array: found.append("block %s's %s values must be a list" % [kind, field])

static func _emit(level: Dictionary, stage: Dictionary, block: Dictionary, family: String) -> void:
	match str(block.block):
		"pad": _add(level, stage, "pressure_pads", _point(block, "pad", family))
		"lever": _add(level, stage, "levers", _point(block, "lever", family))
		"selector": _add(level, stage, "controls", _selector(block))
		"open_route":
			for route: String in block.routes: _add(level, stage, "gates", _gate(family, route, {}))
		"hold_door":
			var pad := _place(level, stage, block.pad, "pressure_pads", "pad", family)
			var lever := _place(level, stage, block.get("lever", ""), "levers", "lever", family)
			for route: String in block.routes: _add(level, stage, "gates", _gate(family, route, {"pad_id": pad, "lever_id": lever}))
			if block.has("finish"):
				stage["source_policy"] = {"kind": "hold_switch", "pad_id": pad, "lever_id": lever, "minimum_hold_ticks": int(block.finish)}
		"relay_lever":
			var lever := _place(level, stage, block.lever, "levers", "lever", family)
			var second := _place(level, stage, block.get("second_lever", ""), "levers", "lever", family)
			for route: String in block.routes: _add(level, stage, "gates", _gate(family, route, {"lever_id": lever, "second_lever_id": second}))
		"selector_gate":
			var control := _place(level, stage, block.selector, "controls", "selector", family)
			for route: String in block.routes:
				var values: Array = block.routes[route] if block.routes[route] is Array else [block.routes[route]]
				var when: Dictionary = _value(control, values[0]) if values.size() == 1 else {"any": values.map(func(value: Variant) -> Dictionary: return _value(control, value))}
				_add(level, stage, "gates", {"route_id": route, "when": when})
		"match_selectors":
			var control := _place(level, stage, block.selector, "controls", "selector", family)
			var matches := _place(level, stage, block.matches, "controls", "selector", family)
			for route: String in block.routes:
				var any: Array = []
				for value: Variant in block.values: any.append({"all": [_value(control, value), _value(matches, value)]})
				_add(level, stage, "gates", {"route_id": route, "when": {"any": any}})
		"weight_pad":
			_add(level, stage, "ball_pads", {"id": block.id, "position_cm": block.at.duplicate(), "surface_id": block.surface, "radius_cm": int(block.get("radius", RADIUS.ball_pad)), "prop_id": block.ball})
			var lever := _place(level, stage, block.get("lever", ""), "levers", "lever", family)
			for route: String in block.routes: _add(level, stage, "gates", _gate(family, route, {"ball_pad_id": block.id, "lever_id": lever}))
		"one_way_drop":
			var lever := _place(level, stage, block.get("lever", ""), "levers", "lever", family)
			var drop := {"id": block.id, "rect_cm": block.rect.duplicate(), "surface_id": block.from, "destination_surface": block.to, "height_cm": int(block.get("height", 0))}
			# The cooperative rules always name the lever ("" for none); journey drops name one only when they have it.
			if family == COOPERATIVE or not lever.is_empty(): drop["requires_lever"] = lever
			_add(level, stage, "drops", drop)
			if block.get("lip") is Dictionary:
				_add(level, stage, "access_zones", {"id": block.lip.id, "rect_cm": block.lip.rect.duplicate(), "surface_id": block.from, "owner_slot": block.lip.owner})
		"ring_bell":
			stage["goal"] = _point(block, "bell", family)
			# "plate": true counts a pip at the goal on its own half of the squircle plate
			# (core/goal_plate.gd) instead of in the radius circle; the goal is big enough for it.
			if block.get("plate", false):
				assert(int(stage.goal.radius_cm) >= GoalPlate.MIN_RADIUS_CM, "A plate goal is %d cm across or more" % GoalPlate.MIN_RADIUS_CM)
				stage.goal["plate"] = true
				var plate := GoalPlate.half_cm(int(stage.goal.radius_cm))
				stage.goal["plate_cm"] = [plate.x, plate.y]
			stage["goal_policy"] = {"kind": "ring"}
			if block.has("when"): stage.goal_policy["when"] = block.when.duplicate(true)
		"fog_lantern":
			var lantern := _place(level, stage, block.lever, "levers", "lever", family)
			var lit := {"lever_id": lantern}
			for field: String in ["floods", "drains"]:
				var needs: Dictionary = {"not": lit} if field == "floods" else lit
				for route: String in block.get(field, {}):
					var when: Dictionary = block[field][route]
					_add(level, stage, "gates", {"route_id": route, "when": needs.duplicate(true) if when.is_empty() else {"all": [when.duplicate(true), needs.duplicate(true)]}})
		"crank_bridge":
			var held: Array = []
			if block.has("lever"): held.append({"lever_id": _place(level, stage, block.lever, "levers", "lever", family)})
			for pad: Variant in block.get("pads", []): held.append({"pad_id": _place(level, stage, pad, "pressure_pads", "pad", family)})
			for route: String in block.routes:
				_add(level, stage, "gates", {"route_id": route, "when": _any_of(held)})
				_needs_hands(level, route)
		"weight_pan":
			var heavy := _pan(level, stage, block.pad, block.get("items", []), family)
			for route: String in block.routes: _add(level, stage, "gates", {"route_id": route, "when": heavy.duplicate(true)})
		"platform":
			var more := {}
			if bool(block.get("solid", false)): more["solid"] = true
			if block.has("pace_cm"): more["pace_cm"] = int(block.pace_cm)
			if block.has("cart_cm"): more["cart_cm"] = block.cart_cm
			if block.has("rim"): more["rim"] = block.rim
			_platform(level, stage, str(block.id), block.stops, "", more)
		"weight_lift":
			var heavy: Array = []
			for pad: Variant in block.pads: heavy.append(_pan(level, stage, pad, block.get("items", []), family))
			if block.has("also"): heavy.append(block.also.duplicate(true))
			var up := _any_of(heavy)
			if block.has("top_pads"):
				var top: Array = []
				for pad: Variant in block.top_pads: top.append(_pan(level, stage, pad, block.get("items", []), family))
				up = {"all": [up, {"not": _any_of(top)}]}
			_platform(level, stage, str(block.id), {str(block.low): {"not": up}, str(block.high): up})
		"rope_raft":
			var rope := _place(level, stage, block.selector, "controls", "selector", family)
			var stops: Dictionary = {}
			for value: Variant in block.stops: stops[str(block.stops[value])] = _value(rope, value)
			_platform(level, stage, str(block.id), stops)
		"swing_span":
			var values: Array = block.stops.keys()
			var tiller := ""
			if block.has("tiller"):
				var spec := {"id": block.tiller.id, "at": block.pivot, "surface": block.tiller.surface, "owner": block.tiller.get("owner", ""), "height": block.tiller.get("height", 0), "values": values, "initial": values[0]}
				tiller = _place(level, stage, spec, "controls", "selector", family)
			var stops: Dictionary = {}
			for value: Variant in values: stops[str(block.stops[value])] = _value(tiller, value) if not tiller.is_empty() else {} if value == values[0] else {"any": []}
			var span := {"pivot_cm": block.pivot.duplicate()}
			if not tiller.is_empty(): span["tiller"] = tiller
			_platform(level, stage, str(block.id), stops, "", span)
		"sinking_stones":
			for stone: Variant in block.stones:
				var gate := {"route_id": str(stone)}
				if not block.get("when", {}).is_empty(): gate["when"] = block.when.duplicate(true)
				_add(level, stage, "gates", gate)
				_add(level, stage, "sinking", str(stone))
				# Sinking stones are a hop row: the pips hop them stone to stone (core/physical/hop_path.gd).
				_hop_row(level, str(stone))
		"wheel_ride":
			_platform(level, stage, str(block.id), {str(block.low): {"not": block.when.duplicate(true)}, str(block.high): block.when.duplicate(true)}, str(block.high))
			_needs_hands(level, str(block.low))
			_needs_hands(level, str(block.high))
		"rope_ladder":
			for id: Variant in block.stairs:
				for stair: Dictionary in level.get("stairs", []):
					if stair.id == str(id):
						stair["one_way"] = "up"
						stair["hands"] = true
				_add(level, stage, "gates", {"route_id": str(id), "when": block.when.duplicate(true)} if block.has("when") and not block.when.is_empty() else {"route_id": str(id)})
		"swinging_bucket":
			var swing := {"id": str(block.id), "pivot_cm": block.pivot.duplicate(),
				"lane": {"surface_id": str(block.lane.surface), "rect_cm": block.lane.rect.duplicate()}}
			for field: String in SWING_BEAT: swing[field + "_ticks"] = int(block.get(field, SWING_BEAT[field]))
			swing["outcome"] = str(block.get("outcome", "drowned"))
			# A brake given as a pad (by id, or inline with "at") is that pad held; any other when as written.
			var brake: Variant = block.get("brake")
			if brake is String or (brake is Dictionary and brake.has("at")): swing["brake"] = {"pad_id": _place(level, stage, brake, "pressure_pads", "pad", family)}
			elif brake is Dictionary and not brake.is_empty(): swing["brake"] = brake.duplicate(true)
			_add(level, stage, "swings", swing)
		"falls_path":
			var water_gate := _place(level, stage, block.lever, "levers", "lever", family)
			for route: String in block.routes: _add(level, stage, "gates", {"route_id": route, "when": {"lever_id": water_gate}})
		"light":
			_light(level, stage, block, family)
		"raw":
			for field: String in block:
				if field == "block": continue
				# An empty list still writes the field: a stage lists "ball_pads": [] when it has none.
				var owner: Dictionary = level if field in LEVEL_ARRAYS else stage
				if not owner.has(field): owner[field] = []
				for item: Variant in block[field]: _add(level, stage, field, item.duplicate(true) if item is Dictionary else item)

## The stage's light (core/physical/light_pieces.gd): its optical field, its
## mirror and selector controls, its lamps' lit_when and a gate per route.
static func _light(level: Dictionary, stage: Dictionary, block: Dictionary, family: String) -> void:
	var field := {"schema_version": 1, "bounds_cm": block.bounds.duplicate(), "emitters": [], "mirrors": [], "receivers": [], "blockers": []}
	for lamp: Dictionary in block.get("lamps", []):
		field.emitters.append({"id": lamp.id, "position_cm": lamp.at.duplicate(), "enabled": true, "direction": lamp.facing})
		if lamp.has("when"):
			if not stage.has("lit_when"): stage["lit_when"] = {}
			stage.lit_when[lamp.id] = lamp.when.duplicate(true)
	for mirror: Dictionary in block.get("mirrors", []):
		var control := _point(mirror, "mirror", family)
		control.merge({"kind": "mirror", "initial": mirror.initial, "values": ["slash", "backslash"]})
		_add(level, stage, "controls", control)
		field.mirrors.append({"id": mirror.id, "position_cm": mirror.at.duplicate(), "enabled": true, "orientation": mirror.initial})
	for mirror: Dictionary in block.get("fixed_mirrors", []):
		field.mirrors.append({"id": mirror.id, "position_cm": mirror.at.duplicate(), "enabled": true, "orientation": mirror.orientation})
	for selector: Dictionary in block.get("selectors", []):
		var control := _selector(selector)
		control["optics"] = selector.optics.duplicate(true)
		_add(level, stage, "controls", control)
	for receiver: Dictionary in block.get("receivers", []):
		field.receivers.append({"id": receiver.id, "position_cm": receiver.at.duplicate(), "enabled": true})
	stage["optical_field"] = field
	var routes: Dictionary = block.get("routes", {})
	for route: String in routes:
		var ids: Array = routes[route] if routes[route] is Array else [routes[route]]
		var signals: Array = ids.map(func(id: Variant) -> Dictionary: return {"signal_id": str(id)})
		_add(level, stage, "gates", {"route_id": route, "when": _any_of(signals)})

## Appends to the stage's array, or the level's for a level array.
static func _add(level: Dictionary, stage: Dictionary, field: String, item: Variant) -> void:
	var owner: Dictionary = level if field in LEVEL_ARRAYS else stage
	if not owner.has(field): owner[field] = []
	owner[field].append(item)

## The id of a pad, lever or selector given by id, after placing it when it
## is given inline. "" stays "" (none).
static func _place(level: Dictionary, stage: Dictionary, given: Variant, field: String, kind: String, family: String) -> String:
	if not given is Dictionary: return str(given)
	_add(level, stage, field, _selector(given) if kind == "selector" else _point(given, kind, family))
	return str(given.id)

## A placed thing as each family's rules write it: cooperative points carry
## no height; journey points always do.
static func _point(spec: Dictionary, kind: String, family: String) -> Dictionary:
	var point := {"id": spec.id, "position_cm": spec.at.duplicate(), "surface_id": spec.surface, "radius_cm": int(spec.get("radius", RADIUS[kind])), "owner_slot": spec.owner}
	if family == JOURNEY: point["height_cm"] = int(spec.get("height", 0))
	# A lever that stays as it is once worked (pieces_rules.gd).
	if spec.get("once", false): point["once"] = true
	return point

static func _selector(spec: Dictionary) -> Dictionary:
	var control := _point(spec, "selector", JOURNEY)
	control.merge({"kind": "selector", "values": spec.values.duplicate(), "initial": spec.initial})
	# What a turn button calls it, when "switch" is wrong ("reel").
	if spec.has("word"): control["word"] = str(spec.word)
	if spec.has("joined"): control["joined"] = str(spec.joined)
	# A pull (pieces_rules.gd "moves").
	if spec.has("moves"): control.merge({"moves": spec.moves.duplicate(true), "deck": str(spec.deck)})
	return control

static func _value(control: String, value: Variant) -> Dictionary:
	return {"control_id": control, "value": value}

static func _any_of(terms: Array) -> Dictionary:
	return terms[0] if terms.size() == 1 else {"any": terms}

## A crossing of hop landings (core/physical/hop_path.gd): "hop": "stone".
static func _hop_row(level: Dictionary, route: String) -> void:
	for bridge: Dictionary in level.get("bridges", []):
		if bridge.id == route and not bridge.has("hop"): bridge["hop"] = "stone"

## A rope bridge needs both hands (carried items: a pip holding something
## that steps onto a "hands" crossing drops it and the turn ends).
static func _needs_hands(level: Dictionary, route: String) -> void:
	for bridge: Dictionary in level.get("bridges", []):
		if bridge.id == route: bridge["hands"] = true

## A pan (rules 20): the pad held by a pip, or any of `items` resting at the
## spot of the pan's own id. Places an inline pad.
static func _pan(level: Dictionary, stage: Dictionary, pad: Variant, items: Array, family: String) -> Dictionary:
	var id := _place(level, stage, pad, "pressure_pads", "pad", family)
	var terms: Array = [{"pad_id": id}]
	for item: Variant in items: terms.append({"item_id": str(item), "spot_id": id})
	return _any_of(terms)

## A big wheel, for a level's source: {"bridges", "blocks"} to add to it, one "platform" block with a "rim" for each cabin
## and one crossing for each place a cabin stops. `spec`: {"id", "centre": [x, z], "height" (the axle's), "radius",
## "size": [across, deep], "count" cabins evenly round it, "first": the degrees cabin 0 hangs at to begin with (270 is
## the bottom), "winds": [{"when", "turn"}] (pieces_rules.gd), "from", "to": the floors it joins}. Cabin i stands on
## "<id>-<i>-<k>" when the wheel has gone k stops round from where it began, the way "turn" 1 goes.
static func big_wheel(spec: Dictionary) -> Dictionary:
	var found := {"bridges": [], "blocks": []}
	var count := int(spec.count)
	for cabin in range(count):
		var stops: Dictionary = {}
		for gone in range(count):
			var angle := deg_to_rad(float(spec.first) + float((cabin + gone) * 360) / float(count))
			var x := int(spec.centre[0]) + roundi(cos(angle) * float(spec.radius)) - int(spec.size[0]) / 2
			var z := int(spec.centre[1]) - int(spec.size[1]) / 2
			var id := "%s-%d-%d" % [spec.id, cabin, gone]
			found.bridges.append({"id": id, "rect_cm": [x, z, x + int(spec.size[0]), z + int(spec.size[1])], "from_surface": str(spec.from), "to_surface": str(spec.to), "height_cm": int(spec.height) + roundi(sin(angle) * float(spec.radius))})
			# No gate opens a stop: the wheel stands where it was wound to.
			stops[id] = {"any": []}
		found.blocks.append({"block": "platform", "id": "%s-%d" % [spec.id, cabin], "stops": stops, "rim": {"centre_cm": [int(spec.centre[0]), int(spec.height)], "turn": 0, "winds": spec.winds.duplicate(true)}})
	return found

## A deck on a cart that is pulled along a track of places and tips at every roll, for a level's source: {"bridges",
## "blocks"} to add to it, as big_wheel: one platform (its "cart_cm" the cart's own [x, z] at each stop) and one pull
## (pieces_rules.gd "moves") for each of "pulls", all on one value, "up-<place>" or "down-<place>". Only the values the
## cart can ever stand at are made.
## `spec`: {"id", "places": [x, ...], "z", "size": [across, deep], "up", "down": [the deck's middle past the cart's x,
## its height], "start" (a value), "pulls": [{"id", "at", "surface", "height", "way": 1 on or -1 back}], "from", "to" (the
## floors it joins), "pace" cm a second, "wet"?: {gap: when}, "held"?: {gap: when}}. Gap i lies between places i and
## i + 1. Rolling over a gap tips the deck from up to down or down to up, but over a wet one, while its when holds, the
## cart floats and the deck stays as it is. A held gap is passed only while its when holds.
static func rolling_deck(spec: Dictionary) -> Dictionary:
	var places: Array = spec.places
	var values: Array = [str(spec.start)]
	var moves := {1: {}, -1: {}}
	var head := 0
	while head < values.size():
		var value: String = values[head]
		head += 1
		var pose := value.get_slice("-", 0)
		var place := int(value.get_slice("-", 1))
		for way: int in [1, -1]:
			if place + way < 0 or place + way >= places.size(): continue
			var gap := mini(place, place + way)
			var ways: Array = []
			if spec.get("wet", {}).has(gap): ways.append({"to": "%s-%d" % [pose, place + way], "when": spec.wet[gap]})
			ways.append({"to": "%s-%d" % ["down" if pose == "up" else "up", place + way]})
			if spec.get("held", {}).has(gap):
				for move: Dictionary in ways: move["when"] = {"all": [spec.held[gap], move.when]} if move.has("when") else spec.held[gap]
			moves[way][value] = ways
			for move: Dictionary in ways:
				if move.to not in values: values.append(move.to)
	values.sort_custom(func(a: String, b: String) -> bool: return [int(a.get_slice("-", 1)), a] < [int(b.get_slice("-", 1)), b])
	var found := {"bridges": [], "blocks": []}
	var stops: Dictionary = {}
	var cart: Dictionary = {}
	for value: String in [spec.start] + values.filter(func(each: String) -> bool: return each != spec.start):
		var at: Array = spec[value.get_slice("-", 0)]
		var x := int(places[int(value.get_slice("-", 1))])
		var left := x + int(at[0]) - int(spec.size[0]) / 2
		var top := int(spec.z) - int(spec.size[1]) / 2
		var id := "%s-%s" % [spec.id, value]
		found.bridges.append({"id": id, "rect_cm": [left, top, left + int(spec.size[0]), top + int(spec.size[1])], "from_surface": str(spec.from), "to_surface": str(spec.to), "height_cm": int(at[1])})
		stops[id] = _value(str(spec.pulls[0].id), value)
		cart[id] = [x, int(spec.z)]
	for pull: Dictionary in spec.pulls:
		found.blocks.append({"block": "selector", "id": pull.id, "at": pull.at, "surface": pull.surface, "owner": pull.get("owner", "p0"), "height": pull.get("height", 0), "values": values, "initial": spec.start, "joined": spec.id, "moves": moves[int(pull.way)], "deck": spec.id})
	found.blocks.append({"block": "platform", "id": spec.id, "stops": stops, "pace_cm": int(spec.pace), "cart_cm": cart})
	return found

## A moving platform (rules 20): a gate for each stop, in order, and the
## stage's "platforms" entry naming them.
static func _platform(level: Dictionary, stage: Dictionary, id: String, stops: Dictionary, tips: String = "", more: Dictionary = {}) -> void:
	for route: String in stops:
		var when: Dictionary = stops[route]
		_add(level, stage, "gates", {"route_id": route, "when": when.duplicate(true)} if not when.is_empty() else {"route_id": route})
	var platform := {"id": id, "stops": stops.keys()}
	if not tips.is_empty(): platform["tips"] = tips
	platform.merge(more.duplicate(true))
	_add(level, stage, "platforms", platform)

## One gate in the family's own form. Cooperative gates list every condition,
## "" for none, and all must hold; journey gates hold a "when" tree.
static func _gate(family: String, route: String, needs: Dictionary) -> Dictionary:
	if family == COOPERATIVE:
		var gate := {"route_id": route, "pad_id": str(needs.get("pad_id", "")), "lever_id": str(needs.get("lever_id", "")), "ball_pad_id": str(needs.get("ball_pad_id", ""))}
		if not str(needs.get("second_lever_id", "")).is_empty(): gate["second_lever_id"] = needs.second_lever_id
		return gate
	var terms: Array = []
	for field: String in ["pad_id", "lever_id", "second_lever_id"]:
		var id := str(needs.get(field, ""))
		if not id.is_empty(): terms.append({("lever_id" if field == "second_lever_id" else field): id})
	if terms.is_empty(): return {"route_id": route}
	return {"route_id": route, "when": terms[0] if terms.size() == 1 else {"all": terms}}

## Ids a gate waits on, by the family's form.
static func _wired(gate: Dictionary, family: String) -> Array:
	var ids: Array = []
	if family == COOPERATIVE:
		for field: String in ["pad_id", "lever_id", "second_lever_id", "ball_pad_id"]:
			if not str(gate.get(field, "")).is_empty(): ids.append(str(gate[field]))
	else: _terms(gate.get("when", {}), ids)
	return ids

static func _terms(when: Dictionary, ids: Array) -> void:
	for child: Dictionary in when.get("all", []) + when.get("any", []): _terms(child, ids)
	if when.get("not") is Dictionary: _terms(when["not"], ids)
	for field: String in ["pad_id", "lever_id", "control_id"]:
		if when.has(field): ids.append(str(when[field]))

## {item id: item spot id} of the pedestals a goal `goal_id` with this `when` gets:
## one for each item it asks carried, the first named "<goal id>-pedestal".
static func goal_pedestals(goal_id: String, when: Variant) -> Dictionary:
	var items: Array = []
	_carried(when, items)
	var found: Dictionary = {}
	for index in range(items.size()):
		found[items[index]] = "%s-pedestal%s" % [goal_id, "" if index == 0 else "-%d" % (index + 1)]
	return found

static func _carried(when: Variant, items: Array) -> void:
	if when is Dictionary:
		if when.has("item_id") and when.get("carried", false) == true:
			if str(when.item_id) not in items: items.append(str(when.item_id))
		for key: Variant in when: _carried(when[key], items)
	elif when is Array:
		for part: Variant in when: _carried(part, items)

## `when` with every carried item term turned into the item resting at its pedestal.
static func _rested(when: Variant, spots: Dictionary) -> Variant:
	if when is Dictionary:
		if when.has("item_id") and when.get("carried", false) == true and spots.has(str(when.item_id)):
			return {"item_id": str(when.item_id), "spot_id": spots[str(when.item_id)]}
		var result: Dictionary = {}
		for key: Variant in when: result[key] = _rested(when[key], spots)
		return result
	if when is Array: return when.map(func(part: Variant) -> Variant: return _rested(part, spots))
	return when

## A stage's goal that asks for a carried item (a pip holding it while it stands at
## the goal) gets a pedestal item spot in front of it instead and asks for the item
## resting there. Placed after the stage's other blocks, so it clears them all.
static func _goal_pedestals(level: Dictionary, stage: Dictionary, blocks: Array, family: String) -> void:
	if family != JOURNEY or not stage.get("goal") is Dictionary or not stage.get("goal_policy") is Dictionary: return
	var goal: Dictionary = stage.goal
	var spots := goal_pedestals(str(goal.id), stage.goal_policy.get("when", {}))
	if spots.is_empty(): return
	var nudges: Array = []
	for block: Dictionary in blocks:
		if str(block.get("block", "")) == "ring_bell" and str(block.get("id", "")) == str(goal.id) and block.get("pedestal") is Array: nudges = block.pedestal
	var index := 0
	# One place, or one a pedestal.
	if nudges.size() == 2 and not nudges[0] is Array: nudges = [nudges]
	for item: Variant in spots:
		var at: Array = nudges[index] if index < nudges.size() else _pedestal_at(level, stage, goal)
		var spot := PEDESTAL.duplicate(true)
		spot.merge({"id": spots[item], "surface_id": goal.surface_id, "position_cm": at, "height_cm": int(goal.get("height_cm", 0))})
		_add(level, stage, "item_spots", spot)
		index += 1
	stage.goal_policy["when"] = _rested(stage.goal_policy.when, spots)

## How far a goal is drawn from its centre (cm): GOAL_DRAWN_CM, or past its radius by
## PLATE_DRAWN_PAST_CM for a plate goal (its big squircle base).
static func _goal_drawn_cm(goal: Dictionary) -> int:
	return maxi(GOAL_DRAWN_CM, int(goal.radius_cm) + PLATE_DRAWN_PAST_CM) if goal.get("plate", false) else GOAL_DRAWN_CM

## Where a pedestal for `goal` stands: PEDESTAL_DRAWN_CM + GOAL_DRAWN_CM + PEDESTAL_GAP_CM
## from its centre, straight in front when that floor has room, else the next place round
## it, then further out (the least crowded place when none is free). Whole cm.
static func _pedestal_at(level: Dictionary, stage: Dictionary, goal: Dictionary) -> Array:
	var drawn := _goal_drawn_cm(goal)
	var centre := Vector2(float(goal.position_cm[0]), float(goal.position_cm[1]))
	var surface := str(goal.surface_id)
	var height := int(goal.get("height_cm", 0))
	var rect: Array = []
	for island: Dictionary in level.get("islands", []):
		if str(island.id) == surface: rect = island.rect_cm
	var others := _bodies(level, stage, surface, height)
	var crossings := _crossings(level, surface)
	var best := Vector2i(roundi(centre.x), roundi(centre.y) + PEDESTAL_DRAWN_CM + drawn + PEDESTAL_GAP_CM)
	var best_room := -INF
	for ring in range(4):
		var radius := float(PEDESTAL_DRAWN_CM + drawn + PEDESTAL_GAP_CM + ring * RING_STEP_CM)
		for turn: float in PEDESTAL_TURNS:
			var at := Vector2i((centre + Vector2(sin(turn), cos(turn)) * radius).round())
			var room := _room(at, rect, others, crossings)
			if room >= 0.0: return [at.x, at.y]
			if room > best_room:
				best_room = room
				best = at
	return [best.x, best.y]

## How much room a pedestal at `at` has (cm, negative when it stands in something or
## its floor has no room to walk round it: the rule hand controls use, Solid.fits).
static func _room(spot: Vector2i, rect: Array, others: Array, crossings: Array) -> float:
	if rect.size() == 4 and not Solid.fits({"position_cm": [spot.x, spot.y]}, rect, PEDESTAL.solid, Solid.BODY_CM): return -9999.0
	var at := Vector2(spot)
	var room := INF
	for body: Dictionary in others:
		var apart: float = Geometry2D.get_closest_point_to_segment(at, body.from, body.to).distance_to(at)
		room = minf(room, apart - float(body.radius) - float(PEDESTAL_DRAWN_CM + PEDESTAL_GAP_CM))
	for crossing: Rect2 in crossings:
		var gap := maxf(maxf(crossing.position.x - at.x, at.x - crossing.end.x), maxf(crossing.position.y - at.y, at.y - crossing.end.y))
		room = minf(room, gap - float(PEDESTAL_DRAWN_CM))
	return room

## What stands on `surface` at `height` that a pedestal keeps clear of: {from, to, radius}
## (a lever's knob is swept up the camera's view).
static func _bodies(level: Dictionary, stage: Dictionary, surface: String, height: int) -> Array:
	var found: Array = []
	for field: String in ["levers", "controls", "pressure_pads", "ball_pads"]:
		for thing: Dictionary in stage.get(field, []):
			if str(thing.get("surface_id", "")) != surface or absi(int(thing.get("height_cm", 0)) - height) > 1: continue
			var at := Vector2(float(thing.position_cm[0]), float(thing.position_cm[1]))
			var tall := field in ["levers", "controls"]
			found.append({"from": at, "to": at + VIEW * 60.0 if tall else at, "radius": LEVER_DRAWN_CM if tall else maxi(FLAT_DRAWN_CM, int(thing.get("radius_cm", 0)))})
	for spot: Dictionary in level.get("item_spots", []):
		if str(spot.get("surface_id", "")) != surface or absi(int(spot.get("height_cm", 0)) - height) > 1: continue
		var at := Vector2(float(spot.position_cm[0]), float(spot.position_cm[1]))
		found.append({"from": at, "to": at, "radius": maxi(FLAT_DRAWN_CM, int(spot.get("radius_cm", 0)))})
	var goal: Dictionary = stage.goal
	var centre := Vector2(float(goal.position_cm[0]), float(goal.position_cm[1]))
	found.append({"from": centre, "to": centre, "radius": _goal_drawn_cm(goal)})
	return found

## The rects of the crossings that reach `surface` (a pedestal never stands on one).
static func _crossings(level: Dictionary, surface: String) -> Array:
	var found: Array = []
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if str(route.get("from_surface", "")) != surface and str(route.get("to_surface", "")) != surface: continue
		var r: Array = route.rect_cm
		found.append(Rect2(float(r[0]), float(r[1]), float(r[2] - r[0]), float(r[3] - r[1])))
	return found
