extends RefCounted
## World kit: how a stage's new pieces (rules 20, core/physical/pieces_rules.gd)
## look, all read from the stage plan, so a level author writes nothing for
## them. cooperative_world hosts one per stage (the journey worlds' base):
##   - each crossing's deck in its "deck" style (kit/pieces/deck.gd): a crank
##     bridge's rope, sinking stones (the default for a stage's "sinking"
##     crossings), the path behind a waterfall, with the falls' water hung over
##     it while it is shut; "plank" leaves the world's own deck;
##   - each moving platform as one piece riding between its stops, whose own
##     decks stay empty: a lift (kit/pieces/lift.gd, "lift" style) where its
##     stops share a rectangle at two heights (a lift in its "wheel" style is a
##     big wheel carrying its bucket up the rim), else a raft (kit/pieces/raft.gd,
##     "raft" style); it eases to the stop the snapshot opens, and whatever
##     stands or rests on its stop rides its deck (ride);
##   - each one way stair as a pull-up ladder: the shared ladder rolled into a
##     bundle at its head (kit/pieces/ladder.gd), or, where the dressing's "leap"
##     pick is "rope_walk", a rope ladder (kit/pieces/rope_ladder.gd, "ladder"
##     style); hung while a pip is at its foot or on it, rolled up otherwise;
##   - each two way stair that needs both hands ("hands") as the shared ladder
##     (kit/pieces/ladder.gd), always standing;
##   - water in a weight lift's pan while a lantern its lift reads burns (the
##     lantern pump fills the pan);
##   - a platform with a "pivot_cm" as a swing span (kit/pieces/swing_span.gd,
##     "span" style): a plank deck turning on a post at the pivot, its tiller
##     (the control the platform names) a capstan fixed on it; it turns to the
##     stop the snapshot opens and whatever stands or rests on it is turned
##     about the pivot with it (ride);
##   - a platform with a "cart_cm" as a deck on a cart (kit/pieces/cart.gd) that rolls and tips between its stops, each of
##     its pulls (pull_way) a post with a rope and an arrow the way it goes;
##   - each swing (core/physical/swings.gd) in its "swing" style
##     (kit/pieces/swing.gd): an old crane's bucket over its lane, drawn back
##     and creaking before each beat's sweep, parked while braked;
##   - the fog round lantern levers (kit/fog.gd, the dressing's "fog" pick),
##     and the thick fog over the whole stage when the dressing's look has a
##     cover (kit/fog_cover.gd), thinned round every control and opened for
##     good where the stage's pips have walked (kit/turn_paths.gd).
## The lantern lever, the weight pans, the boards and the rope wheel are ordinary lever, pad
## and selector styles the world builds itself.
## Presentation only: nothing here feeds the simulation.
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const HopRow = preload("res://presentation/kit/hop_row.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Raft = preload("res://presentation/kit/pieces/raft.gd")
const Cart = preload("res://presentation/kit/pieces/cart.gd")
const Dip = preload("res://presentation/kit/pieces/dip.gd")
const EdgeRail = preload("res://presentation/kit/pieces/edge_rail.gd")
const Track = preload("res://presentation/kit/cart_track.gd")
## How high a pip's middle is over its floor (cm).
const PIP_MIDDLE_CM := 35.0
## Two pulls this near each other share a post (cm).
const PULL_PAIR_CM := 160
const Sets = preload("res://content/space/sets.gd")
const Swings = preload("res://core/physical/swings.gd")
const Lift = preload("res://presentation/kit/pieces/lift.gd")
const DriveLine = preload("res://presentation/kit/drive_line.gd")
const ControlLinks = preload("res://presentation/kit/control_links.gd")
const RopeLadder = preload("res://presentation/kit/pieces/rope_ladder.gd")
const Ladder = preload("res://presentation/kit/pieces/ladder.gd")
const Fog = preload("res://presentation/kit/fog.gd")
const FogCover = preload("res://presentation/kit/fog_cover.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const FallsCurtain = preload("res://presentation/kit/pieces/falls_curtain.gd")
const Swing = preload("res://presentation/kit/pieces/swing.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const SwingSpan = preload("res://presentation/kit/pieces/swing_span.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const RimWheel = preload("res://presentation/kit/pieces/rim_wheel.gd")
## A brake rope's colour, radius and the brass eye it ties on (m).
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
## The water in a filled pan.
const PAN_WATER := Color("7fa7b0")
## A lift's ride, metres a second, the simulation's own pace for it.
const LIFT_RATE := PiecesRules.LIFT_CM_A_SECOND / 100.0
## How many times faster a platform eases while it carries a pip that has
## already stepped off it (ride_off).
const HURRY := 4.0
## How near a stair's foot (m) a pip lets its ladder down.
const FOOT_REACH := 0.8
## How high up a lever a lift's line ties on (m).
const LEVER_LINE := 0.5

var _world: Node3D
var _view: Dictionary
## Stop crossing id -> true; stones id -> true.
var _stops: Dictionary = {}
var _stones: Dictionary = {}
## Both-hands (carried_items.gd hands_routes) crossing id -> true, minus the hop rows:
## the bridges, the two way stairs (always the standing ladder) and the one way ones.
var _hands: Dictionary = {}
var _climbs: Dictionary = {}
var _pulls: Dictionary = {}
## [{"piece", "stops": [ids], "heights": [m], "anchors": [the piece's root
## at each stop], "half": the deck's half size (m), "lift": bool, "shown": m, "target": m, "at": the stop it
## goes to, "hurry": bool (ride_off)}]
var _platforms: Array = []
## The drive lines geared to a wheel: [{"line", "lift", "ride" (its _platforms entry), "pad", and the hoist its windlass winds: "current", "hoist" (its start spot)}].
var _drives: Array = []
## The wheels a belt joins already: [x, x cm, way].
var _belted: Array = []
## Whether the last snapshot was of a finished stage.
var _done := false
## The dips in a cart's track that can hold water: {"piece", "platform" (its _platforms entry), "control", "value"}.
var _dips: Array[Dictionary] = []
## The track of the level's carts (kit/cart_track.gd plan()), {} without one.
var _track: Dictionary = {}
## The rails along the floors beside the level's carts' tracks (kit/pieces/edge_rail.gd).
var _rails: Array[RefCounted] = []
## The carts the simulation still has on their way (the snapshot's "rolling").
var _rolling: Array = []
## Stair id -> {"piece", "rect" (m), "foot" (m)}.
var _ladders: Dictionary = {}
## Path id -> the falls' water hung over it while shut.
var _curtains: Dictionary = {}
## [{"node", "lever"}]: water in a pan while its lantern burns.
var _fills: Array = []
## [control, crossing] pairs a piece shows a link for (shown_links).
var _shown: Array = []
var fog: RefCounted
var cover: RefCounted
## Swing id -> its piece (kit/pieces/swing.gd).
var _swings: Dictionary = {}
## Swing id -> its definition, and the slots the last snapshot has in its lane.
var _swing_defs: Dictionary = {}
var _in_lane: Dictionary = {}

func _init(world: Node3D, view: Dictionary) -> void:
	_world = world
	_view = view
	for platform: Dictionary in view.get("platforms", []):
		for id: Variant in platform.get("stops", []): _stops[str(id)] = true
	for id: Variant in view.get("sinking", []): _stones[str(id)] = true
	var hands := CarriedItems.hands_routes(view)
	for route: Dictionary in view.get("bridges", []):
		if hands.has(str(route.id)) and not route.has("hop"): _hands[str(route.id)] = true
	for stair: Dictionary in view.get("stairs", []):
		if hands.has(str(stair.id)): (_pulls if stair.has("one_way") else _climbs)[str(stair.id)] = true

## Takes the places the carts of a level's other `stages` stand at out of this stage's `view`: a cart is drawn whole by its
## own stage, and nothing of it is left behind or waits ahead.
static func drop_other_carts(view: Dictionary, stages: Array) -> void:
	var gone: Dictionary = {}
	for stage: Dictionary in stages:
		if str(stage.id) == str(view.stage_id): continue
		for platform: Dictionary in stage.get("platforms", []):
			for stop: String in platform.get("cart_cm", {}): gone[stop] = true
	if not gone.is_empty(): view["bridges"] = view.bridges.filter(func(route: Dictionary) -> bool: return not gone.has(str(route.id)))

## Where the cart of stage `stage_id`'s platform comes from as the stage opens: where the stage before left its own, drawn
## `before` (the world's last pieces, which may be none or of another stage), else at the stop where that stage's goal is
## reached. {} when no stage before has one.
static func cart_before(stages: Array, bridges: Array, stage_id: String, before: RefCounted) -> Dictionary:
	var index: int = stages.find_custom(func(stage: Dictionary) -> bool: return str(stage.id) == stage_id)
	if index < 1: return {}
	var last: Dictionary = stages[index - 1]
	if before != null and before.finished_stage() == str(last.id):
		for entry: Dictionary in before.platforms():
			if entry.piece.style == "cart": return entry.piece.left_at()
	for platform: Dictionary in last.get("platforms", []):
		var best: Dictionary = {}
		for stop: Dictionary in bridges:
			if not platform.get("cart_cm", {}).has(str(stop.id)) or int(stop.get("height_cm", 0)) != int(last.goal.get("height_cm", 0)): continue
			var off := absf(float(stop.rect_cm[0] + stop.rect_cm[2]) * 0.5 - float(last.goal.position_cm[0]))
			if best.is_empty() or off < best.off: best = {"stop": stop, "off": off}
		if best.is_empty(): continue
		var at: Array = platform.cart_cm[str(best.stop.id)]
		var rect: Array = best.stop.rect_cm
		var heights: Array = bridges.filter(func(stop: Dictionary) -> bool: return platform.cart_cm.has(str(stop.id))).map(func(stop: Dictionary) -> int: return int(stop.height_cm))
		return {"deck": Vector3(float(rect[0] + rect[2]) / 200.0, float(best.stop.height_cm) / 100.0, float(rect[1] + rect[3]) / 200.0), "cart": Vector3(float(at[0]) / 100.0, 0, float(at[1]) / 100.0), "up": int(best.stop.height_cm) == int(heights.max())}
	return {}

## The id of the stage these pieces showed, once it was finished; "" before.
func finished_stage() -> String:
	return str(_view.get("stage_id", "")) if _done else ""

## The stage's cart waits where the last one stood (cart_before) and rolls in once play runs.
func roll_in(from: Dictionary) -> void:
	for entry: Dictionary in _platforms:
		if not from.is_empty() and entry.piece.style == "cart": entry.piece.roll_in(from)

## Whether crossing `id` is a stop of a platform drawn as a wheel ride.
func is_wheel_stop(id: String) -> bool:
	for entry: Dictionary in _platforms:
		if entry.stops.has(id): return entry.lift and entry.piece.style == "wheel"
	return false

## The deck style of crossing `id`: "" for a platform's stop (the platform
## piece draws it), else its "deck" pick, sinking stones by default.
func deck_style(id: String) -> String:
	if _stops.has(id): return ""
	var style: String = _world._piece_style("deck", id)
	if style != "plank": return style
	if _stones.has(id): return "stones"
	# A plank crossing that needs both hands is laid as the ladder (leap_look).
	return "ladder" if _hands.has(id) and leap_look(id) == "ladder" else style

## How crossing `id` that needs both hands looks (the "leap" slot): "ladder", the
## shared ladder (a laid one over a gap, the standing or pull-up one up a climb),
## or "rope_walk", the hung walk with posts and hand ropes (a dressing's pick, or a
## rope deck, which is one; a two way stair is always the ladder); "" for a crossing that
## does not need both hands, or has a look of its own (stepping stones, a wheel ride's or raft's stop).
func leap_look(id: String) -> String:
	if _climbs.has(id): return "ladder"
	if _stops.has(id) or not (_hands.has(id) or _pulls.has(id)): return ""
	if Deck.ROPED.has(_world._piece_style("deck", id)): return "rope_walk"
	return _world._piece_style("leap", id)

## Whether crossing `id` hangs between two end posts on hand ropes (deck.gd ROPED).
func roped(id: String) -> bool:
	return Deck.ROPED.has(deck_style(id))

## Whether this kit lays crossing `definition`'s deck (the world lays plank).
func lays(definition: Dictionary) -> bool:
	return deck_style(str(definition.id)) != "plank"

func lay_deck(definition: Dictionary, deck: Node3D, width: float, depth: float, across_x: bool, low: float, high: float) -> void:
	var style := deck_style(str(definition.id))
	# A stone is built once, down to its water's bed (water_world.gd stone_drop).
	var drop: float = _world.stone_drop(definition) if style == "stones" and _world.has_method("stone_drop") else Deck.STONE_DROP
	if not style.is_empty(): Deck.lay(style, deck, width, depth, across_x, low, high, drop, 0.0, definition.rect_cm, str(definition.get("hop", HopRow.DEFAULT_LOOK)))
	if Deck.ROPED.has(style):
		# The posts stand for good; shut, the deck hangs slack between them
		# (light_world _pulls_deck, kit/pieces/taut_bridge.gd).
		Deck.rope_ends(deck.get_parent() as Node3D, deck.position, width, depth, across_x, low, high)

## The rock lip over a falls path and the falls' water pouring off it, shown
## while the path is shut (kit/pieces/falls_curtain.gd), built in a step of
## its own once the deck stands (the world's _finish_bridge): the deck's
## stones and this are each big enough to fill a step. Beside the deck at the
## deck's own height, so whatever lifts the deck lifts it. Its water lands in
## the pool below the path (the world's, when it has one).
func build_curtain(definition: Dictionary, deck: Node3D) -> void:
	if deck_style(str(definition.id)) != "falls_path": return
	var pool: float = _world.pool_drop(definition) if _world.has_method("pool_drop") else FallsCurtain.POOL
	_curtains[str(definition.id)] = FallsCurtain.build(_rect(_world.drawn_rect(definition)), deck.position.y, deck.get_parent() as Node3D, pool)

## A one way stair's ladder, in place of the world's treads; a two way stair
## that needs both hands is the shared ladder (kit/pieces/ladder.gd) instead.
func build_ladder(stair: Dictionary) -> void:
	var rect := _rect(_world.drawn_rect(stair))
	var foot := float(stair.from_height_cm) / 100.0
	var head := float(stair.to_height_cm) / 100.0
	var rising := head >= foot
	var piece: RefCounted
	var pulls: bool = stair.has("one_way")
	if pulls and leap_look(str(stair.id)) == "rope_walk":
		piece = RopeLadder.build(_world._piece_style("ladder", str(stair.id)), rect, minf(foot, head), maxf(foot, head), str(stair.axis) == "x", rising, _world.terrain)
	else: piece = Ladder.build(rect, foot, head, str(stair.axis) == "x", rising, _world.terrain, Ladder.OVERRUN, false, pulls, pulls and _world._piece_style("ladder_pull", str(stair.id)) == "plate")
	var foot_at := rect.get_center()
	var half := (rect.size.x if str(stair.axis) == "x" else rect.size.y) * 0.5 * (-1.0 if rising else 1.0)
	if str(stair.axis) == "x": foot_at.x += half
	else: foot_at.y += half
	_ladders[str(stair.id)] = {"piece": piece, "rect": rect, "foot": foot_at, "low": minf(foot, head), "high": maxf(foot, head), "fixed": piece.style == Ladder.STYLE and not pulls}

## The platforms and the fog, once the stage's crossings and levers stand.
func build(lantern_spots: Dictionary) -> void:
	var bridges: Dictionary = {}
	for bridge: Dictionary in _view.get("bridges", []): bridges[str(bridge.id)] = bridge
	for platform: Dictionary in _view.get("platforms", []):
		var stops: Array = Array(platform.stops).map(func(id: Variant) -> Dictionary: return bridges[str(id)])
		# Drawn past the stop's walkable edge (island_world drawn_rect).
		var rect := _rect(_world.drawn_rect(stops[0]))
		var heights: Array = stops.map(func(stop: Dictionary) -> float: return float(stop.get("height_cm", 0)) / 100.0)
		var span: bool = platform.has("pivot_cm")
		var lift: bool = not span and stops.all(func(stop: Dictionary) -> bool: return stop.rect_cm == stops[0].rect_cm)
		var anchors: Array = []
		for index in range(stops.size()): anchors.append(Vector3(_rect(stops[index].rect_cm).get_center().x, heights[index], _rect(stops[index].rect_cm).get_center().y))
		# A span turns on its post: its root stays there, so that is every stop's anchor.
		if span: anchors = anchors.map(func(_anchor: Vector3) -> Vector3: return Vector3(float(platform.pivot_cm[0]) / 100.0, heights[0], float(platform.pivot_cm[1]) / 100.0))
		var entry := {"id": str(platform.id), "stops": Array(platform.stops).map(func(id: Variant) -> String: return str(id)), "heights": heights, "anchors": anchors, "half": _rect(stops[0].rect_cm).size / 2.0, "lift": lift, "span": span, "shown": heights[0], "target": heights[0], "at": 0, "landed": 0, "tiller": str(platform.get("tiller", "")), "hurry": false}
		if lift:
			var lift_style: String = _world._piece_style("lift", str(platform.id))
			var drive := _drive(platform)
			if Sets.row(lift_style).get("works", {}).has("line"): _tie_lines(platform, drive)
			drive["toward"] = _higher_side(stops[0])
			if lift_style == "canvas": drive.merge(_canvas_pulls(platform, _rect(stops[0].rect_cm)), true)
			entry.piece = Lift.build(lift_style, rect, heights.min(), heights.max(), _world.terrain, drive)
			# Its own rope to those spots shows their link (shown_links).
			if Lift.shows_link(lift_style):
				for id: String in drive.ids:
					for stop: String in entry.stops: _shown.append([id, stop])
			entry.piece.set_height(heights[0])
			_fill_pans(platform, lantern_spots)
		elif platform.has("rim"): _hang(entry, platform, stops)
		elif platform.has("cart_cm"):
			var decks: Array[Vector3] = []
			decks.assign(anchors)
			entry.piece = Cart.build(decks, platform.stops.map(func(id: Variant) -> Array: return platform.cart_cm[str(id)]), Track.plan(_world.chapter_definition), _stage_number(), _world.terrain)
			_tie_front(entry)
			entry.piece.rate = float(platform.pace_cm) / 100.0
			_dig_dips(entry, platform, bridges)
			for stop: String in entry.stops: _world.control_links.skip("", stop)
		elif span:
			entry.piece = SwingSpan.build(_world._piece_style("span", str(platform.id)), {"pivot_cm": platform.pivot_cm, "height": heights[0], "stops": stops.map(func(stop: Dictionary) -> Array: return stop.rect_cm), "floors": _view.get("islands", []).map(func(island: Dictionary) -> Array: return island.rect_cm), "knob": _knob_of(platform), "tiller": platform.has("tiller")}, _world.terrain)
		else:
			var centres: Array[Vector3] = []
			centres.assign(anchors)
			var wheels: Array[Vector3] = []
			var wheel_ids: Array[String] = []
			for control: Dictionary in _view.get("controls", []):
				if _world._piece_style("selector", str(control.get("id", ""))) == "rope_wheel":
					wheels.append(_world._at(control))
					wheel_ids.append(str(control.id))
			var shores: Array[Vector2] = []
			for stop: Dictionary in stops: shores.append(_shore(stop))
			var raft_style: String = _world._piece_style("raft", str(platform.id))
			# A set's car on wheels has no line. With no water to stand posts in, a raft's line runs to the cranks that work it,
			# which shows their link.
			var drive: Dictionary = {} if _world.has_method("ride_water_under") or Sets.row(raft_style).has("lift") else _drive(platform)
			for id: String in drive.get("ids", []):
				for stop: String in entry.stops: _shown.append([id, stop])
			entry.piece = Raft.build(raft_style, centres, rect.size, _world.terrain, wheels, shores, drive.get("cranks", []))
			if platform.has("pace_cm"): entry.piece.rate = float(platform.pace_cm) / 100.0
			# A set's car on wheels: the signal that sends it shows its link.
			if Sets.row(entry.piece.style).has("lift"):
				for stop: String in entry.stops: _world.control_links.skip("", stop)
			# A wheel the raft's own rope winds onto is that rope's link to every stop (shown_links).
			for index: int in entry.piece.wound:
				for stop: String in entry.stops: _shown.append([wheel_ids[index], stop])
			# On water, its hull foams where it meets the surface (kit/waterline_foam.gd): the world with water says where it stands.
			if _world.has_method("ride_water_under"): _world.ride_water_under(centres[0], entry.piece.set_level)
		_platforms.append(entry)
	_build_drives()
	for swing: Dictionary in _view.get("swings", []):
		var id := str(swing.id)
		_swing_defs[id] = swing
		_swings[id] = Swing.build(_world._piece_style("swing", id), swing, _floor_under(swing.pivot_cm), _height_of(str(swing.lane.surface_id)), _world.terrain)
	for id: String in _swings:
		_tie_brake(_swing_defs[id], _swings[id])
		_world.mark_sound("swing:%s" % id, _swings[id].hanger)
	_face_cranks()
	fog = Fog.build(str(_world.dressing.get("fog", "mist")) if not _world.dressing.is_empty() else "mist", _view, lantern_spots, _world.terrain)
	var lanterns: Dictionary = {}
	for id: String in lantern_spots: lanterns[id] = _world.terrain.to_global(lantern_spots[id])
	cover = FogCover.build(str(_world.dressing.get("look", "")), _view.get("islands", []), lanterns, _world.terrain)

## Every other "crank" pad (a lift's and a swing's turn their own) has its winch turned to face
## the middle of the first crossing its gate wants it held for: its rope, which
## kit/control_links.gd draws, runs off the drum that way. A level whose ropes are its own scenery says where each winch faces
## instead, in the dressing's "crank_aims" {pad id: [x, z] cm}: the point its rope leaves for.
func _face_cranks() -> void:
	var aims: Dictionary = _world.dressing.get("crank_aims", {})
	for id: String in aims:
		var pad: Variant = _world.pad_pieces.get(id)
		if pad == null or pad.style != "crank": continue
		pad.face(Vector3(float(aims[id][0]) / 100.0, pad.at.y, float(aims[id][1]) / 100.0))
		pad.loose = true
	var rects: Dictionary = {}
	for kind: String in ["bridges", "stairs"]:
		for route: Dictionary in _view.get(kind, []): rects[str(route.id)] = _rect(route.rect_cm)
	for gate: Dictionary in _view.get("gates", []):
		var found := {"pads": [], "levers": []}
		_terms(gate.get("when", {}), found, false)
		for id: String in found.pads:
			var pad: Variant = _world.pad_pieces.get(id)
			if pad == null or pad.style != "crank" or pad.faced or not rects.has(str(gate.route_id)): continue
			var middle: Vector2 = (rects[str(gate.route_id)] as Rect2).get_center()
			pad.face(Vector3(middle.x, pad.at.y, middle.y))

## A swing braked by a "crank" pad: the pad's winch turns to face the crane and one
## short rope runs from its drum to a brass eye on the crane's mast, so the one who
## cranks visibly holds the crane's line.
func _tie_brake(swing: Dictionary, piece: RefCounted) -> void:
	var pad: Variant = _world.pad_pieces.get(str(swing.get("brake", {}).get("pad_id", "")))
	if pad == null or pad.style != "crank": return
	var tie: Vector3 = piece.rope_point()
	pad.tie_rope(tie, _world.terrain, pad.ROPE_WIDTH, true)

## The dressing's drive lines (kit/drive_line.gd) this stage has the pad and the wheel for: each
## stands from its pad's lever to the gear on the wheel's hub, and turns with the wheel.
func _build_drives() -> void:
	for data: Dictionary in _world.dressing.get("drives", []):
		var pad: Variant = _world.pad_pieces.get(str(data.get("from", "")))
		var entry: Dictionary = {}
		for platform: Dictionary in _platforms:
			if str(platform.id) == str(data.get("axle", "")): entry = platform
		if pad == null or entry.is_empty() or not entry.lift: continue
		var mount: Dictionary = entry.piece.axle_mount()
		if mount.is_empty(): continue
		var line: RefCounted = DriveLine.build(data, {"pad": pad.at, "pad_half": Pad.board_half(pad.radius), "mount": mount}, _world.terrain, DriveLine.colors_of(ControlLinks.look_of(_world)))
		_drives.append({"line": line, "lift": entry.piece, "ride": entry, "pad": pad, "from": str(data.from), "winder": str(data.get("winder", ""))})
		# The windlass it turns too stands clear of pips: its rope goes up a mast.
		if _world.pad_pieces.has(_drives.back().winder): _world.pad_pieces[_drives.back().winder].masted = true
		# The drive is the pad's link to the wheel: no pipe is drawn for it.
		for stop: String in entry.stops: _shown.append([str(data.from), stop])
	_turn_drives()

## A drive's wheel turns on past its ride's end while the load its windlass winds is still on its way and its pad is held.
func _drive_on(delta: float) -> void:
	for drive: Dictionary in _drives:
		var ride: Dictionary = drive.ride
		drive.lift.turn_on(delta, drive.current.left(drive.hoist) if drive.has("hoist") and drive.pad.held() and float(ride.shown) >= float(ride.heights.max()) else 0.0)

## Each drive's end at a windlass follows the hoist that windlass winds (`current`, kit/pieces/current.gd): it is the
## pad's link to that hoist.
func tie_drives(current: RefCounted) -> void:
	for drive: Dictionary in _drives:
		var hoist: Dictionary = current.join(drive.winder)
		if hoist.is_empty(): continue
		drive.merge({"current": current, "hoist": hoist.spot})
		if drive.line.tie_windlass(_world.pad_pieces[drive.winder], hoist): _shown.append([drive.from, "current:" + str(hoist.spot)])

## Every post of these pieces a letter can hang on (kit/pair_tags.gd post()): a wheel ride's and a crane's.
func letter_posts() -> Array:
	var found: Array = []
	for platform: Dictionary in _platforms:
		if platform.lift: found.append(platform.piece.letter_post(platform.stops, _world.terrain))
	for id: String in _swings: found.append(_swings[id].letter_post(id))
	return found.filter(func(post: Dictionary) -> bool: return not post.is_empty())

## Every drive line turns with the wheel it is geared to.
func _turn_drives() -> void:
	for drive: Dictionary in _drives:
		drive.line.set_turn(drive.lift.rim_turn())
		# The pad's board sinks while it is held: the drive's lever, rod and crank follow it.
		drive.line.set_press((Pad.BOARD_TOP - float(drive.pad.top())) / Pad.BOARD_SINK)


## A cabin on a big wheel ("rim"): the first on each wheel stands the wheel too, tied to every "crank" pad that winds it. A
## pad that winds more than one has its rope to the nearest, and belts take it on from there.
func _hang(entry: Dictionary, platform: Dictionary, stops: Array) -> void:
	var on := _platforms.filter(func(other: Dictionary) -> bool: return other.has("rim") and other.rim == platform.rim.centre_cm)
	var cranks: Array = []
	var belts: Array = []
	for wind: Dictionary in platform.rim.get("winds", []):
		var found := {"pads": [], "levers": []}
		_terms(wind.when, found, false)
		for id: String in found.pads:
			var pad: Variant = _world.pad_pieces.get(id)
			if not on.is_empty() or pad == null or pad.style not in ["crank", "plate_crank"]: continue
			var near: Array = _nearest_wheel(id, pad.at)
			if near[0] == platform.rim.centre_cm: cranks.append(pad)
			else:
				var way := 1 if signi(int(near[1])) == signi(int(wind.turn)) else -1
				var pair := [mini(near[0][0], platform.rim.centre_cm[0]), maxi(near[0][0], platform.rim.centre_cm[0]), way]
				if pair in _belted: continue
				_belted.append(pair)
				belts.append([near[0][0], near[0][1], way])
	entry.rim = platform.rim.centre_cm
	entry.piece = RimWheel.build(_world._piece_style("rim", str(platform.id)), platform, stops, on.size(), _world.terrain, {"wheel": on.is_empty(), "cranks": cranks, "belts": belts})
	entry.piece.reduced_motion = _world.reduced_motion

## [the middle (cm) of the wheel nearest `at` that pad `id` winds, the way it winds it].
func _nearest_wheel(id: String, at: Vector3) -> Array:
	var best: Array = []
	var closest := INF
	for platform: Dictionary in _view.get("platforms", []):
		for wind: Dictionary in platform.get("rim", {}).get("winds", []):
			var found := {"pads": [], "levers": []}
			_terms(wind.when, found, false)
			var off := absf(float(platform.rim.centre_cm[0]) / 100.0 - at.x)
			if id in found.pads and off < closest:
				closest = off
				best = [platform.rim.centre_cm, int(wind.turn)]
	return best

## The water of the dips cart `platform` crosses (kit/cart_track.gd dips()).
func _dig_dips(entry: Dictionary, platform: Dictionary, bridges: Dictionary) -> void:
	for dip: Dictionary in Track.dips(platform, _view.get("controls", []), _view.get("islands", []), bridges):
		var water := Dip.build(dip.rect, _world.terrain)
		entry.piece.wade(water)
		_dips.append({"x": dip.x, "piece": water, "platform": entry, "control": dip.control, "value": dip.value})

## Each snapshot: platforms toward their open stop, ladders hung or rolled,
## the fog cleared round lit lanterns (and let back round the ones put out).
func present(state: Dictionary, immediate: bool) -> void:
	var routes: Dictionary = state.get("bridges", {})
	for entry: Dictionary in _platforms:
		var index: int = entry.stops.find_custom(func(id: String) -> bool: return bool(routes.get(id, false)))
		if index < 0: continue
		if entry.piece.style == "cart":
			# One that is still to roll in starts as its stage's first turn runs; any later moment finds it there.
			if str(state.get("role", "a")) != "a" or (immediate and int(state.get("tick", 0)) > 0): entry.piece.end_roll_in()
			elif int(state.get("tick", 0)) > 0: entry.piece.let_roll()
		var moved: bool = index != int(entry.at)
		if moved or immediate: entry.hurry = false
		entry.at = index
		if entry.lift:
			entry.target = float(entry.heights[index])
			# A lift or mill wheel set off for another stop is a big change.
			if moved and not immediate and not is_equal_approx(float(entry.shown), float(entry.target)):
				_world.note_big_change("lift", absf(float(entry.target) - float(entry.shown)) / LIFT_RATE, str(entry.id), 1 if float(entry.target) > float(entry.shown) else -1, "lift:%s" % entry.piece.style, maxf(entry.half.x, entry.half.y) * 2.0, [_world.terrain.to_global(entry.anchors[index])] if _world.terrain.is_inside_tree() else [])
			if entry.piece.style == "wheel":
				var over := int(state.get("tips", {}).get(entry.id, {}).get("over", 0))
				entry.piece.set_tip(float(over) / float(PiecesRules.wheel_tip_ticks()), immediate)
				entry.piece.set_sway(not _world.reduced_motion)
			if immediate:
				entry.shown = entry.target
				entry.piece.set_height(entry.shown)
				entry.piece.arrive(0.0)
				if entry.piece.style == "wheel": entry.piece.turn_on(INF, 0.0)
		elif entry.has("rim"):
			entry.piece.set_ride(index, state.get("rims", {}).get(entry.id, {}), immediate)
			if bool(state.get("complete", false)) and not _done and not immediate: entry.piece.celebrate()
		else: entry.piece.set_value(index, immediate)
		if entry.piece.style == "cart":
			var people: Array = state.get("players", {}).values().filter(func(player: Variant) -> bool: return player is Dictionary)
			var at_once: bool = immediate or _world.reduced_motion
			entry.piece.set_ridden(people.any(func(player: Dictionary) -> bool: return entry.stops.has(str(player.get("surface_id", "")))), at_once)
			var middles: Array[Vector3] = []
			for player: Dictionary in people: middles.append(Vector3(float(player.x), float(player.get("height", 0)) + PIP_MIDDLE_CM, float(player.z)) / 100.0)
			entry.piece.see_past(middles, at_once)
	_done = bool(state.get("complete", false))
	# A dip's switch always turns, but its water is as the cart on its way across found it, until it is over.
	for dip: Dictionary in _dips:
		var cart: RefCounted = dip.platform.piece
		dip.piece.set_held(cart.floats() if not immediate and cart.crosses(dip.x) else state.get("controls", {}).get(dip.control) == dip.value, immediate)
	_rolling = state.get("rolling", [])
	_open_gates(immediate)
	for id: String in _curtains: _curtains[id].visible = not bool(routes.get(id, false))
	for fill: Dictionary in _fills: fill.node.visible = bool(state.get("levers", {}).get(fill.lever, false))
	for id: String in _ladders:
		var ladder: Dictionary = _ladders[id]
		if ladder.fixed: continue
		var hung := false
		for player: Variant in state.get("players", {}).values():
			if not player is Dictionary: continue
			var at := Vector2(float(player.x), float(player.z)) / 100.0
			var height := float(player.get("height", 0)) / 100.0
			if str(player.get("surface_id", "")) == id or (at.distance_to(ladder.foot) < FOOT_REACH and height < float(ladder.low) + 0.2): hung = true
		ladder.piece.reduced_motion = _world.reduced_motion
		ladder.piece.set_pulled(not hung, immediate)
	_turn_drives()
	if fog != null: fog.present(state.get("levers", {}))
	if cover != null: cover.present(state.get("levers", {}))
	var beats: Dictionary = state.get("swings", {})
	for id: String in _swings:
		if beats.has(id): _swings[id].set_beat(beats[id], immediate)
		_in_lane[id] = {}
		for slot: String in state.get("players", {}):
			var player: Variant = state.players[slot]
			if player is Dictionary and Swings.in_lane(_swing_defs[id], player): _in_lane[id][slot] = true

## Each rail's gate stands open while a deck is at rest at it, drawn there and there by the rules (_rolling).
func _open_gates(immediate: bool) -> void:
	if _rails.is_empty(): return
	var stops: Array = _platforms.filter(func(entry: Dictionary) -> bool: return entry.piece.style == "cart" and entry.piece.arrived() and not _rolling.has(str(entry.id))).map(func(entry: Dictionary) -> String: return entry.stops[int(entry.at)])
	for rail: RefCounted in _rails: rail.set_open(stops, immediate)

## Which stage of the level this is, from 1.
func _stage_number() -> int:
	return 1 + maxi(0, _world.chapter_definition.get("stages", []).find_custom(func(stage: Dictionary) -> bool: return str(stage.id) == str(_view.get("stage_id", ""))))

## The dressing's "front_line" {"stage", "to" [x, z, height] cm}: where the line on the front of the cart's deck is made fast at its furthest place.
func _tie_front(entry: Dictionary) -> void:
	var line: Dictionary = _world.dressing.get("front_line", {})
	if line.is_empty() or str(line.stage) != str(_view.get("stage_id", "")): return
	entry.piece.tie(Vector3(float(line.to[0]), float(line.to[2]), float(line.to[1])) / 100.0)

## Where the carts' track goes down (kit/cart_track.gd plan()), [] without one.
func track_sinks() -> Array:
	return _track.get("sinks", [])

## What lies under the track at `at` (terrain m): the water of a full dip, else its mud; {} away from it.
func soft_ground(at: Vector3) -> Dictionary:
	if _track.is_empty(): return {}
	for dip: Dictionary in _dips:
		if dip.piece.holds(at): return {"y": Dip.FULL}
	return Track.mud(at, _track)

## The tracks of every cart `level` has (kit/cart_track.gd), and the rails along them.
func build_track(level: Dictionary) -> void:
	_track = Track.plan(level)
	if _track.is_empty(): return
	await Track.build(level, _track, _world.terrain, _world._build_step)
	for span: Dictionary in EdgeRail.spans(level):
		_rails.append(EdgeRail.build(span, _world.terrain))
		await _world._build_step()

## Whether `pip` (an actor) stands in swing `id`'s lane.
func stands_in_lane(id: String, pip: Node3D) -> bool:
	for slot: String in _in_lane.get(id, {}):
		if pip != null and _world.actors.get(slot) == pip: return true
	return false

## Whether the stage has a swing.
func has_swings() -> bool:
	return not _swings.is_empty()

## Each frame, after the spirits have moved: `pips` as {"slot", "at": where it
## stands, terrain space}. The swings' buckets are drawn stopped by the pips
## the snapshot has in their lanes (kit/pieces/swing.gd press); returns the
## slots they press on as {slot: {"amount", "away"}} (terrain space x, z).
func press(pips: Array, delta: float) -> Dictionary:
	var out := {}
	for id: String in _swings:
		var entries: Array = []
		for pip: Dictionary in pips: entries.append({"slot": pip.slot, "at": pip.at, "live": _in_lane.get(id, {}).has(pip.slot)})
		var pressed: Dictionary = _swings[id].press(entries, delta)
		for slot: String in pressed:
			if not out.has(slot) or float(pressed[slot].amount) > float(out[slot].amount): out[slot] = pressed[slot]
	return out

## Where a pip at `at` (terrain space) that swing `id` knocked off is shoved
## to (kit/pieces/swing.gd shove), null for no such swing.
func shove(id: String, at: Vector3) -> Variant:
	return _swings[id].shove(at) if _swings.has(id) else null

## Where a pip at `at` (terrain space) that wheel ride car `id` tipped off is
## shoved to: past the car's east end, where it tips, null for no such car.
func tip_shove(id: String, at: Vector3) -> Variant:
	for entry: Dictionary in _platforms:
		if str(entry.id) != id: continue
		return Vector3(entry.anchors[0].x + entry.half.x + 0.5, at.y, at.z)
	return null

## A deck that rocks or tips (a piece's deck_tilt) turns what rides it with it:
## where the point `at` (terrain space, as flat on the deck at its stop, the
## deck's own offset already added) is drawn once the deck has turned about
## its pivot, as [how far that is from `at`, the roll about z in radians];
## [Vector3.ZERO, 0.0] for a deck that stays level or no such deck. The world
## draws a spirit there, tilted by the roll (cooperative_world.gd _carry), and an
## item resting on the deck (journey_world.gd _ride_items) just at the point.
func tilt(surface: String, at: Vector3) -> Array:
	if not _stops.has(surface): return [Vector3.ZERO, 0.0]
	for entry: Dictionary in _platforms:
		if not entry.stops.has(surface): continue
		var turn: Array = entry.piece.deck_tilt()
		if turn.is_empty(): break
		var rel: Vector3 = at - ((entry.piece.root as Node3D).position + (turn[0] as Vector3))
		var roll := float(turn[1])
		return [Basis(Vector3.BACK, roll) * rel - rel, roll]
	return [Vector3.ZERO, 0.0]

func moving() -> bool:
	if _swings.values().any(func(piece: RefCounted) -> bool: return piece.moving()): return true
	if _ladders.values().any(func(ladder: Dictionary) -> bool: return ladder.piece.moving()): return true
	if _rails.any(func(rail: RefCounted) -> bool: return rail.moving()) or _dips.any(func(dip: Dictionary) -> bool: return dip.piece.moving()): return true
	return _platforms.any(func(entry: Dictionary) -> bool: return entry.piece.moving() or (entry.lift and float(entry.shown) != float(entry.target)))

## The one rider rule: the deck under stop `surface` as [its piece's root,
## how far that root stands from its place at the stop], or [] off a platform.
## The simulation moves a platform and all on it to its new stop in one tick
## (core/journey/simulation.gd _move_platforms); its deck eases there. So a pip,
## the live one or a memory, and an item resting on the stop are drawn that
## far from their snapshot place, moved with the root as it goes (the world's
## _carry and _advance_carriers), and an item on a pip's back rides with the pip.
func ride(surface: String, at: Vector3 = Vector3.ZERO) -> Array:
	if not _stops.has(surface): return []
	for entry: Dictionary in _platforms:
		var index: int = entry.stops.find(surface)
		if index < 0: continue
		# A span turns about its post: the offset depends on where `at` (the rider's
		# snapshot place, terrain space) is.
		if entry.span: return [entry.piece.root, entry.piece.shift(at)]
		return [entry.piece.root, (entry.piece.root as Node3D).position - (entry.anchors[index] as Vector3)]
	return []

## Deck `root` as ride() left it, to be handed to carried() a frame later.
static func pose_of(root: Node3D) -> Transform3D:
	return root.transform

## Where a rider drawn at `at` (terrain space) goes when its deck `root` moves on from
## `was` (pose_of): a lift or raft slides it, a swing span turns it about its post.
static func carried(root: Node3D, was: Transform3D, at: Vector3) -> Vector3:
	if root.basis.is_equal_approx(was.basis): return at + root.position - was.origin
	return (root.transform * was.affine_inverse()) * at

## A pip that stepped off the deck `root` (ride's) onto a floor while that deck
## is still on its way here (the simulation's deck got there first, at the
## same pace): it waits on the deck until
## the deck reaches the stop it goes to, and the deck hurries there (HURRY), so
## the pip never hops the rest of the way nor walks through the floor's edge.
## [root, how far the root stands from that stop, the deck's half size (m)],
## or [] once the deck is there.
func ride_off(root: Node3D) -> Array:
	for entry: Dictionary in _platforms:
		if entry.piece.root != root: continue
		# A cabin is drawn where the simulation has it, so whoever steps off is off.
		if entry.has("rim"): return []
		var anchor: Vector3 = entry.anchors[int(entry.at)]
		var away: bool = float(entry.shown) != float(entry.target) if entry.lift else not root.position.is_equal_approx(anchor)
		if not away: return []
		entry.hurry = true
		return [root, root.position - anchor, entry.half]
	return []

func advance(delta: float) -> void:
	for piece: RefCounted in _swings.values():
		if piece.moving(): piece.advance(delta)
	for ladder: Dictionary in _ladders.values():
		if ladder.piece.moving(): ladder.piece.advance(delta)
	for entry: Dictionary in _platforms:
		var pace: float = HURRY if entry.hurry else 1.0
		if not entry.lift:
			if entry.piece.moving(): entry.piece.advance(delta * pace)
			if entry.piece.root.position.is_equal_approx(entry.anchors[int(entry.at)]): entry.hurry = false
		elif float(entry.shown) != float(entry.target):
			var was := float(entry.shown)
			entry.shown = move_toward(was, float(entry.target), maxf(delta, 0.0) * LIFT_RATE * pace)
			entry.piece.set_height(entry.shown)
			entry.piece.work(delta)
			if float(entry.shown) == float(entry.target):
				entry.hurry = false
				entry.piece.arrive(float(entry.target) - was)
		elif entry.piece.moving(): entry.piece.advance(delta)
	for dip: Dictionary in _dips:
		if dip.piece.moving(): dip.piece.advance(delta)
	_open_gates(false)
	for rail: RefCounted in _rails:
		if rail.moving(): rail.advance(delta)
	_drive_on(maxf(delta, 0.0))
	_turn_drives()

## The fog's slow drift at `seconds` on the world's clock (each frame unless
## motion is reduced).
func drift(seconds: float) -> void:
	if fog != null: fog.drift(seconds)
	if cover != null: cover.drift(seconds)
	for entry: Dictionary in _platforms:
		if entry.piece.style == "cart": entry.piece.drift(seconds)

## All the fog faded by `share` (0 whole, 1 gone): an ending clearing the air.
func set_fog_clear(share: float) -> void:
	if fog != null: fog.set_clear(share)
	if cover != null: cover.set_clear(share)

## The cover opened round whoever speaks (id -> global m), nobody any more with {}.
func open_fog_round(spots: Dictionary) -> void:
	if cover != null: cover.open_round(spots)

## The cover's clear pocket round the played pip's spirit (global m), each frame.
func follow(at: Vector3) -> void:
	if cover != null: cover.follow(at)

## The cover opened for good where the stage's pips have been (kit/turn_paths.gd):
## all of it (a new turn, a rebuilt cover), or what the turn just added.
func show_paths(paths: RefCounted) -> void:
	if cover != null: cover.show_paths(paths)

func paths_changed(change: Dictionary) -> void:
	if cover != null: cover.paths_changed(change)

## Each frame (world clock `seconds`): the cover's mask in bounded steps.
func advance_cover(delta: float, seconds: float) -> void:
	if cover != null: cover.advance(delta, seconds)

func set_quality(quality: String) -> void:
	if cover != null: cover.set_quality(quality)
## Everything the lift or raft with stop `id` draws apart from the scenery: its roots, and the wheels and ropes it hangs beside
## them. [] for an id that is no stop.
func whole(id: String) -> Array:
	for entry: Dictionary in _platforms:
		if id not in entry.stops: continue
		var nodes: Array = (entry.piece.roots as Array).duplicate()
		for part: Node3D in entry.piece.moving_parts():
			if not nodes.any(func(node: Node3D) -> bool: return node == part or node.is_ancestor_of(part)): nodes.append(part)
		return nodes
	return []

## Every node that moves or changes after the build, kept whole by the static fold.
## Every platform as built: {"id", "stops", "piece", ...}.
func platforms() -> Array:
	return _platforms

## The drawn model of each lift's and raft's stops, by stop id (its piece's roots),
## for the control links' sockets (island_world link_models).
func models() -> Dictionary:
	var found := {}
	for entry: Dictionary in _platforms:
		for stop: String in entry.stops: found[stop] = (entry.piece.roots as Array).duplicate()
	return found

## The ladders that never move (a stair's that is no pull-up).
func fixed_ladders() -> Array:
	return _ladders.keys().filter(func(id: String) -> bool: return _ladders[id].fixed)

func moving_nodes() -> Array:
	var nodes: Array = []
	for entry: Dictionary in _platforms: nodes.append_array(entry.piece.moving_parts())
	for ladder: Dictionary in _ladders.values(): nodes.append_array(ladder.piece.moving_parts())
	for drive: Dictionary in _drives: nodes.append_array(drive.line.moving_parts())
	if fog != null: nodes.append(fog.node)
	if cover != null: nodes.append(cover.node)
	nodes.append_array(_curtains.values())
	for fill: Dictionary in _fills: nodes.append(fill.node)
	for piece: RefCounted in _swings.values(): nodes.append_array(piece.moving_parts())
	for dip: Dictionary in _dips: nodes.append_array(dip.piece.moving_parts())
	for rail: RefCounted in _rails: nodes.append_array(rail.moving_parts())
	return nodes

## The colour of a swing span's capstan knobs: its tiller's owner's, else cream.
func _knob_of(platform: Dictionary) -> Color:
	for control: Dictionary in _view.get("controls", []):
		if str(control.id) == str(platform.get("tiller", "")): return Parts.owner_color(str(control.get("owner_slot", "")))
	return Parts.owner_color("")

## Whether control `id` is a swing span's tiller (the span draws it).
func is_tiller(id: String) -> bool:
	return _view.get("platforms", []).any(func(platform: Dictionary) -> bool: return platform.has("pivot_cm") and str(platform.get("tiller", "")) == id)

## Which way along x pull `control` (rules 20 "moves") takes the cart it works: 1, -1, or 0 for a control that is none.
func pull_way(control: Dictionary) -> int:
	for platform: Dictionary in _view.get("platforms", []):
		if str(platform.id) != str(control.get("deck", "")) or not platform.has("cart_cm"): continue
		for value: String in control.moves:
			for move: Dictionary in control.moves[value]:
				return signi(int(platform.cart_cm["%s-%s" % [platform.id, move.to]][0]) - int(platform.cart_cm["%s-%s" % [platform.id, value]][0]))
	return 0

## Where the post pull `control` shares with the other way's stands, metres along x from it: halfway to the nearest pull of
## the same cart the other way on the same floor, or 0 when it has none within reach.
func pull_post(control: Dictionary) -> float:
	for other: Dictionary in _view.get("controls", []):
		if str(other.get("deck", "")) != str(control.get("deck", "")) or str(other.surface_id) != str(control.surface_id) or int(other.position_cm[1]) != int(control.position_cm[1]): continue
		var off := int(other.position_cm[0]) - int(control.position_cm[0])
		if off != 0 and absi(off) <= PULL_PAIR_CM and pull_way(other) == -pull_way(control): return float(off) / 200.0
	return 0.0

## The cart's platform that pull `control` works, or "" for a control that is none.
func pulled_by(control: Dictionary) -> String:
	return str(control.deck) if pull_way(control) != 0 else ""

## Whether control `id` is one of the pulls that are all roped to the one cart: each rope runs to the same thing, so a
## letter would pair nothing.
func roped_alone(id: String) -> bool:
	var carts := {}
	var mine := ""
	for control: Dictionary in _view.get("controls", []):
		var cart := pulled_by(control)
		if cart.is_empty(): continue
		carts[cart] = true
		if str(control.id) == id: mine = cart
	return not mine.is_empty() and carts.size() == 1

## A pull the cart can't follow jolts it against what holds it.
func knock(platform: String, way: int) -> void:
	for entry: Dictionary in _platforms:
		if str(entry.id) == platform and entry.piece.style == "cart" and not entry.piece.rolling(): entry.piece.knock(way)

## The values of tiller `id` ordered left to right on screen by the side each one's stop lies
## from the post as seen from `view` (a journey view), so its bubble's pills match the way
## the span swings; [] for a control that is no tiller. A stop's value is the one its gate
## names, else its place among the stops.
func tiller_values(id: String, view: Vector3) -> Array:
	for platform: Dictionary in _view.get("platforms", []):
		if not platform.has("pivot_cm") or str(platform.get("tiller", "")) != id: continue
		var values: Array = []
		for control: Dictionary in _view.get("controls", []):
			if str(control.id) == id: values = Array(control.get("values", []))
		var rects: Dictionary = {}
		for bridge: Dictionary in _view.get("bridges", []): rects[str(bridge.id)] = bridge.rect_cm
		var pivot := Vector2(float(platform.pivot_cm[0]), float(platform.pivot_cm[1])) / 100.0
		var along := {}
		for index in range(platform.stops.size()):
			var value: Variant = _value_of_stop(str(platform.stops[index]), id, values[index] if index < values.size() else "")
			var away := _rect(rects[str(platform.stops[index])]).get_center() - pivot
			along[str(value)] = LabelBubble.plane_point(Vector3(away.x, 0.0, away.y), view).x
		var ordered: Array = values.duplicate()
		ordered.sort_custom(func(a: Variant, b: Variant) -> bool: return float(along.get(str(a), 0.0)) < float(along.get(str(b), 0.0)))
		return ordered
	return []

## The value tiller `id` shows: that of the stop its span has turned to and stands still at, so
## the lit word in its bubble changes as the deck arrives, not at the tap; `chosen` (the control's
## value) for a control that is no tiller.
func landed_value(id: String, chosen: Variant) -> Variant:
	for entry: Dictionary in _platforms:
		if str(entry.tiller) != id or not entry.span: continue
		if not entry.piece.moving(): entry.landed = entry.at
		var values: Array = []
		for control: Dictionary in _view.get("controls", []):
			if str(control.id) == id: values = Array(control.get("values", []))
		var index: int = int(entry.landed)
		return _value_of_stop(str(entry.stops[index]), id, values[index] if index < values.size() else chosen)
	return chosen

## The value of control `id` the gate on crossing `route` names, else `fallback`.
func _value_of_stop(route: String, id: String, fallback: Variant) -> Variant:
	for gate: Dictionary in _view.get("gates", []):
		if str(gate.route_id) != route: continue
		var found: Variant = _names_value(gate.get("when", {}), id)
		if found != null: return found
	return fallback

static func _names_value(when: Variant, id: String) -> Variant:
	if when is Array:
		for part: Variant in when:
			var found: Variant = _names_value(part, id)
			if found != null: return found
		return null
	if not when is Dictionary: return null
	var node: Dictionary = when
	if str(node.get("control_id", "")) == id and node.has("value"): return node.value
	for key: String in ["all", "any"]:
		if node.has(key):
			var found: Variant = _names_value(node[key], id)
			if found != null: return found
	return null

## The height (m) of the floor or crossing `id` (a stair at its middle).
func _height_of(id: String) -> float:
	for surface: Dictionary in _view.get("islands", []) + _view.get("bridges", []):
		if str(surface.id) == id: return float(surface.get("height_cm", 0)) / 100.0
	for stair: Dictionary in _view.get("stairs", []):
		if str(stair.id) == id: return (float(stair.from_height_cm) + float(stair.to_height_cm)) / 200.0
	return 0.0

## The height (m) of the highest floor under point `at` (cm), else the ground.
func _floor_under(at: Array) -> float:
	var height := 0.0
	for island: Dictionary in _view.get("islands", []):
		if _rect(island.rect_cm).has_point(Vector2(float(at[0]), float(at[1])) / 100.0): height = maxf(height, float(island.get("height_cm", 0)) / 100.0)
	return height

## A lift whose rising gate reads a lantern lever (the lantern pump fills the
## pan): water in each pan the same gate reads, shown while that lantern burns.
func _fill_pans(platform: Dictionary, lantern_spots: Dictionary) -> void:
	var high := str(platform.stops[platform.stops.size() - 1])
	for gate: Dictionary in _view.get("gates", []):
		if str(gate.route_id) != high: continue
		var found := {"pads": [], "levers": []}
		_terms(gate.get("when", {}), found, false)
		for lever: String in found.levers:
			if not lantern_spots.has(lever): continue
			for pad: Dictionary in _view.get("pressure_pads", []):
				if str(pad.id) not in found.pads: continue
				var water := MeshInstance3D.new()
				water.name = "PanWater_" + str(pad.id)
				var disc := CylinderMesh.new()
				disc.top_radius = float(pad.radius_cm) / 100.0 * 0.85
				disc.bottom_radius = disc.top_radius
				disc.height = 0.02
				var wet := StandardMaterial3D.new()
				wet.albedo_color = PAN_WATER
				disc.material = wet
				water.mesh = disc
				water.position = _world._at(pad) + Vector3(0, 0.1, 0)
				water.visible = false
				_world.terrain.add_child(water)
				_fills.append({"node": water, "lever": lever})

## A lift's options: its winch rope runs to the first pad a gate that raises it (every
## stop's but the first) wants held (the power spot) that is not a "crank" pad, when it has one; a
## "crank" pad it wants has its own winch and rope to the tower ("cranks").
## A pad under a "not" in that gate (the pan at the top, which sends the cage
## down) has its own winch too ("also"), where the dressing sets "pan_winches". "ids" names every pad the lift's ropes reach.
func _drive(platform: Dictionary) -> Dictionary:
	var raised: Array = platform.stops.slice(1).map(func(id: Variant) -> String: return str(id))
	var options := {"ids": []}
	var cranks: Array = []
	for gate: Dictionary in _view.get("gates", []):
		if str(gate.route_id) not in raised: continue
		var found := {"pads": [], "levers": []}
		_terms(gate.get("when", {}), found, false)
		var against := {"pads": [], "levers": []}
		if bool(_world.dressing.get("pan_winches", false)): _terms({"not": gate.get("when", {})}, against, false)
		for pad: Dictionary in _view.get("pressure_pads", []):
			if str(pad.id) in against.pads and str(pad.id) not in options.ids:
				var piece: Variant = _world.pad_pieces.get(pad.id)
				if piece != null and piece.style != "crank":
					options["also"] = options.get("also", []) + [_world._at(pad)]
					options.ids.append(str(pad.id))
		for pad: Dictionary in _view.get("pressure_pads", []):
			if str(pad.id) not in found.pads or str(pad.id) in options.ids: continue
			var piece: Variant = _world.pad_pieces.get(pad.id)
			if piece != null and piece.style == "crank":
				cranks.append(piece)
				options.ids.append(str(pad.id))
			elif not options.has("drive"):
				options["drive"] = _world._at(pad)
				options.ids.append(str(pad.id))
	if not cranks.is_empty(): options["cranks"] = cranks
	return options

## Every pad that lifts canvas bay `platform` over `rect`: {"pulls": [{"at": the pad, "foot": where its floor's edge is
## nearest the bay}], "ids", "tint": which of the stage's bays this is}. Each has a pole or a rope of its own (kit/pieces/canvas_bay.gd).
func _canvas_pulls(platform: Dictionary, rect: Rect2) -> Dictionary:
	var found := {"pads": [], "levers": []}
	for gate: Dictionary in _view.get("gates", []):
		if str(gate.route_id) == str(platform.stops[platform.stops.size() - 1]): _terms(gate.get("when", {}), found, false)
	var pulls: Array = []
	for pad: Dictionary in _view.get("pressure_pads", []):
		if str(pad.id) not in found.pads: continue
		var at: Vector3 = _world._at(pad)
		for island: Dictionary in _view.get("islands", []):
			if str(island.id) != str(pad.surface_id): continue
			var edge := _rect(island.rect_cm)
			# Straight from the board to the side that faces the bay, so the lines along a floor never cross.
			var foot := Vector3(clampf(at.x, rect.position.x, rect.end.x), at.y, edge.position.y if rect.get_center().y < at.z else edge.end.y)
			if rect.position.x >= edge.end.x - 0.01: foot = Vector3(edge.end.x, at.y, at.z)
			elif rect.end.x <= edge.position.x + 0.01: foot = Vector3(edge.position.x, at.y, at.z)
			pulls.append({"at": at, "foot": foot})
	var bays: Array = _view.get("platforms", []).map(func(other: Dictionary) -> String: return str(other.id))
	return {"pulls": pulls, "ids": found.pads, "tint": bays.find(str(platform.id))}

## Where a space set's lift ties a line to each pad and lever that raises it (kit/pieces/lift_works.gd): "lines", and their
## ids with the rest.
func _tie_lines(platform: Dictionary, options: Dictionary) -> void:
	var found := {"pads": [], "levers": []}
	for gate: Dictionary in _view.get("gates", []):
		if str(gate.route_id) == str(platform.stops[platform.stops.size() - 1]): _terms(gate.get("when", {}), found, false)
	var lines: Array = []
	for pad: Dictionary in _view.get("pressure_pads", []):
		if str(pad.id) not in found.pads or not _world.pad_pieces.has(pad.id): continue
		lines.append({"from": _world.pad_pieces[pad.id].line_point(), "hung": true})
		if str(pad.id) not in options.ids: options.ids.append(str(pad.id))
	for lever: Dictionary in _view.get("levers", []):
		if str(lever.id) not in found.levers: continue
		lines.append({"from": _world._at(lever) + Vector3(0, LEVER_LINE, 0), "hung": false})
		options.ids.append(str(lever.id))
	options["lines"] = lines

## The [control, crossing] pairs a piece already shows a physical link for (a
## lift's own rope to its power spots): kit/control_links.gd draws no pipe for them.
func shown_links() -> Array:
	return _shown.duplicate(true)

## The way (x, z) from `stop` to the floors whose edges it lies against.
func _shore(stop: Dictionary) -> Vector2:
	var at := _rect(stop.rect_cm)
	var way := Vector2.ZERO
	for island: Dictionary in _view.get("islands", []):
		if not str(island.id) in [str(stop.from_surface), str(stop.to_surface)]: continue
		var floor_rect := _rect(island.rect_cm)
		if not at.grow(0.02).intersects(floor_rect): continue
		if absf(at.end.x - floor_rect.position.x) <= 0.02: way.x += 1.0
		elif absf(at.position.x - floor_rect.end.x) <= 0.02: way.x -= 1.0
		elif absf(at.end.y - floor_rect.position.y) <= 0.02: way.y += 1.0
		elif absf(at.position.y - floor_rect.end.y) <= 0.02: way.y -= 1.0
	return way

## Which way along z (-1 or 1) the higher of the two floors crossing `stop` joins
## lies from it (a wheel ride's axle runs to that floor's wall).
func _higher_side(stop: Dictionary) -> float:
	var higher: Dictionary = {}
	for island: Dictionary in _view.get("islands", []):
		if str(island.id) in [str(stop.from_surface), str(stop.to_surface)] and (higher.is_empty() or float(island.get("height_cm", 0)) > float(higher.get("height_cm", 0))): higher = island
	if higher.is_empty(): return -1.0
	return -1.0 if _rect(higher.rect_cm).get_center().y < _rect(stop.rect_cm).get_center().y else 1.0

## The pads a gate wants held and the levers it wants on (not under a "not").
static func _terms(when: Dictionary, found: Dictionary, negated: bool) -> void:
	for key: String in ["all", "any"]:
		for child: Variant in when.get(key, []):
			if child is Dictionary: _terms(child, found, negated)
	if when.get("not") is Dictionary: _terms(when["not"], found, not negated)
	if negated: return
	if when.has("pad_id"): found.pads.append(str(when.pad_id))
	if when.has("lever_id"): found.levers.append(str(when.lever_id))

static func _rect(cm: Array) -> Rect2:
	return Rect2(float(cm[0]) / 100.0, float(cm[1]) / 100.0, float(int(cm[2]) - int(cm[0])) / 100.0, float(int(cm[3]) - int(cm[1])) / 100.0)
