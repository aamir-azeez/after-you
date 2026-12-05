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
##   - each swing (core/physical/swings.gd) in its "swing" style
##     (kit/pieces/swing.gd): an old crane's bucket over its lane, drawn back
##     and creaking before each beat's sweep, parked while braked;
##   - a chain, rope or rod from each control the descriptor's "linkages" names
##     to the crossings it works nearby (kit/pieces/linkage.gd), which then
##     need no pipe (shown_links);
##   - the fog round lantern levers (kit/fog.gd, the dressing's "fog" pick),
##     and the thick fog over the whole stage when the dressing's look has a
##     cover (kit/fog_cover.gd), thinned round every control and opened for
##     good where the stage's pips have walked (kit/turn_paths.gd).
## The lantern lever, the weight pans, the boards and the rope wheel are ordinary lever, pad
## and selector styles the world builds itself.
## Presentation only: nothing here feeds the simulation.
const HopPath = preload("res://core/physical/hop_path.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Raft = preload("res://presentation/kit/pieces/raft.gd")
const Swings = preload("res://core/physical/swings.gd")
const Lift = preload("res://presentation/kit/pieces/lift.gd")
const RopeLadder = preload("res://presentation/kit/pieces/rope_ladder.gd")
const Ladder = preload("res://presentation/kit/pieces/ladder.gd")
const Fog = preload("res://presentation/kit/fog.gd")
const FogCover = preload("res://presentation/kit/fog_cover.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const FallsCurtain = preload("res://presentation/kit/pieces/falls_curtain.gd")
const Swing = preload("res://presentation/kit/pieces/swing.gd")
const Linkage = preload("res://presentation/kit/pieces/linkage.gd")
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
## The water in a filled pan.
const PAN_WATER := Color("7fa7b0")
## A lift's ride, metres a second, the simulation's own pace for it.
const LIFT_RATE := PiecesRules.LIFT_CM_A_SECOND / 100.0
## How many times faster a platform eases while it carries a pip that has
## already stepped off it (ride_off).
const HURRY := 4.0
## How near a stair's foot (m) a pip lets its ladder down.
const FOOT_REACH := 0.8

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
	if _world._piece_style("deck", id) == "rope": return "rope_walk"
	return _world._piece_style("leap", id)

## Whether this kit lays crossing `definition`'s deck (the world lays plank).
func lays(definition: Dictionary) -> bool:
	return deck_style(str(definition.id)) != "plank"

func lay_deck(definition: Dictionary, deck: Node3D, width: float, depth: float, across_x: bool, low: float, high: float) -> void:
	var style := deck_style(str(definition.id))
	# A stone is built once, down to its water's bed (water_world.gd stone_drop).
	var drop: float = _world.stone_drop(definition) if style == "stones" and _world.has_method("stone_drop") else Deck.STONE_DROP
	if not style.is_empty(): Deck.lay(style, deck, width, depth, across_x, low, high, drop, 0.0, HopPath.seed_of(definition.rect_cm))
	if style == "rope":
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
	else: piece = Ladder.build(rect, foot, head, str(stair.axis) == "x", rising, _world.terrain, Ladder.OVERRUN, false, pulls)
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
		var lift: bool = stops.all(func(stop: Dictionary) -> bool: return stop.rect_cm == stops[0].rect_cm)
		var anchors: Array = []
		for index in range(stops.size()): anchors.append(Vector3(_rect(stops[index].rect_cm).get_center().x, heights[index], _rect(stops[index].rect_cm).get_center().y))
		var entry := {"id": str(platform.id), "stops": Array(platform.stops).map(func(id: Variant) -> String: return str(id)), "heights": heights, "anchors": anchors, "half": _rect(stops[0].rect_cm).size / 2.0, "lift": lift, "shown": heights[0], "target": heights[0], "at": 0, "hurry": false}
		if lift:
			var lift_style: String = _world._piece_style("lift", str(platform.id))
			var drive := _drive(platform)
			drive["toward"] = _higher_side(stops[0])
			entry.piece = Lift.build(lift_style, rect, heights.min(), heights.max(), _world.terrain, drive)
			# Its own rope to those spots shows their link (shown_links).
			if Lift.shows_link(lift_style):
				for id: String in drive.ids:
					for stop: String in entry.stops: _shown.append([id, stop])
			entry.piece.set_height(heights[0])
			_fill_pans(platform, lantern_spots)
		else:
			var centres: Array[Vector3] = []
			centres.assign(anchors)
			entry.piece = Raft.build(_world._piece_style("raft", str(platform.id)), centres, rect.size, _world.terrain)
		_platforms.append(entry)
	for swing: Dictionary in _view.get("swings", []):
		var id := str(swing.id)
		_swing_defs[id] = swing
		_swings[id] = Swing.build(_world._piece_style("swing", id), swing, _floor_under(swing.pivot_cm), _height_of(str(swing.lane.surface_id)), _world.terrain)
	fog = Fog.build(str(_world.dressing.get("fog", "mist")) if not _world.dressing.is_empty() else "mist", _view, lantern_spots, _world.terrain)
	var spots: Array = []
	for field: String in ["levers", "controls", "pressure_pads", "ball_pads"]:
		for spot: Dictionary in _view.get(field, []):
			if not lantern_spots.has(str(spot.get("id", ""))): spots.append([_world.terrain.to_global(_world._at(spot)), float(spot.get("radius_cm", 28)) / 100.0])
	if _view.has("goal") and _view.goal.has("position_cm"): spots.append([_world.terrain.to_global(_world._at(_view.goal)), float(_view.goal.get("radius_cm", 40)) / 100.0])
	var lanterns: Dictionary = {}
	for id: String in lantern_spots: lanterns[id] = _world.terrain.to_global(lantern_spots[id])
	cover = FogCover.build(str(_world.dressing.get("look", "")), _view.get("islands", []), spots, lanterns, _world.terrain)
	_lay_linkages()

## Each snapshot: platforms toward their open stop, ladders hung or rolled,
## the fog cleared round lit lanterns (and let back round the ones put out).
func present(state: Dictionary, immediate: bool) -> void:
	var routes: Dictionary = state.get("bridges", {})
	for entry: Dictionary in _platforms:
		var index: int = entry.stops.find_custom(func(id: String) -> bool: return bool(routes.get(id, false)))
		if index < 0: continue
		var moved: bool = index != int(entry.at)
		if moved or immediate: entry.hurry = false
		entry.at = index
		if entry.lift:
			entry.target = float(entry.heights[index])
			# A lift or mill wheel set off for another stop is a big change.
			if moved and not immediate and not is_equal_approx(float(entry.shown), float(entry.target)):
				_world.note_big_change("lift", absf(float(entry.target) - float(entry.shown)) / LIFT_RATE, str(entry.id), 1 if float(entry.target) > float(entry.shown) else -1, "lift:%s" % entry.piece.style, maxf(entry.half.x, entry.half.y) * 2.0)
			if entry.piece.style == "wheel":
				var over := int(state.get("tips", {}).get(entry.id, {}).get("over", 0))
				entry.piece.set_tip(float(over) / float(PiecesRules.wheel_tip_ticks()), immediate)
				entry.piece.set_sway(not _world.reduced_motion)
			if immediate:
				entry.shown = entry.target
				entry.piece.set_height(entry.shown)
				entry.piece.arrive(0.0)
		else: entry.piece.set_value(index, immediate)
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
		ladder.piece.set_pulled(not hung, immediate)
	if fog != null: fog.present(state.get("levers", {}))
	if cover != null: cover.present(state.get("levers", {}))
	var beats: Dictionary = state.get("swings", {})
	for id: String in _swings:
		if beats.has(id): _swings[id].set_beat(beats[id], immediate)
		_in_lane[id] = {}
		for slot: String in state.get("players", {}):
			var player: Variant = state.players[slot]
			if player is Dictionary and Swings.in_lane(_swing_defs[id], player): _in_lane[id][slot] = true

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
	return _platforms.any(func(entry: Dictionary) -> bool: return entry.piece.moving() or (entry.lift and float(entry.shown) != float(entry.target)))

## The one rider rule: the deck under stop `surface` as [its piece's root,
## how far that root stands from its place at the stop], or [] off a platform.
## The simulation moves a platform and all on it to its new stop in one tick
## (core/journey/simulation.gd _move_platforms); its deck eases there. So a pip,
## the live one or a memory, and an item resting on the stop are drawn that
## far from their snapshot place, moved with the root as it goes (the world's
## _carry and _advance_carriers), and an item on a pip's back rides with the pip.
func ride(surface: String) -> Array:
	if not _stops.has(surface): return []
	for entry: Dictionary in _platforms:
		var index: int = entry.stops.find(surface)
		if index >= 0: return [entry.piece.root, (entry.piece.root as Node3D).position - (entry.anchors[index] as Vector3)]
	return []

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
			if float(entry.shown) == float(entry.target):
				entry.hurry = false
				entry.piece.arrive(float(entry.target) - was)
		elif entry.piece.moving(): entry.piece.advance(delta)

## The fog's slow drift at `seconds` on the world's clock (each frame unless
## motion is reduced).
func drift(seconds: float) -> void:
	if fog != null: fog.drift(seconds)
	if cover != null: cover.drift(seconds)

## All the fog faded by `share` (0 whole, 1 gone): an ending clearing the air.
func set_fog_clear(share: float) -> void:
	if fog != null: fog.set_clear(share)
	if cover != null: cover.set_clear(share)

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
## Every node that moves or changes after the build, kept whole by the static fold.
func moving_nodes() -> Array:
	var nodes: Array = []
	for entry: Dictionary in _platforms: nodes.append_array(entry.piece.moving_parts())
	for ladder: Dictionary in _ladders.values(): nodes.append_array(ladder.piece.moving_parts())
	if fog != null: nodes.append(fog.node)
	if cover != null: nodes.append(cover.node)
	nodes.append_array(_curtains.values())
	for fill: Dictionary in _fills: nodes.append(fill.node)
	for piece: RefCounted in _swings.values(): nodes.append_array(piece.moving_parts())
	return nodes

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

## A lift's options: its winch rope runs to the first pad its rising gate
## wants held (the power spot) that is not a "crank" pad, when it has one; a
## "crank" pad it wants has its own winch and rope to the tower ("cranks").
## "ids" names every pad the lift's ropes reach.
func _drive(platform: Dictionary) -> Dictionary:
	var high := str(platform.stops[platform.stops.size() - 1])
	var options := {"ids": []}
	var cranks: Array = []
	for gate: Dictionary in _view.get("gates", []):
		if str(gate.route_id) != high: continue
		var found := {"pads": [], "levers": []}
		_terms(gate.get("when", {}), found, false)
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

## The runs of the descriptor's "linkages" ({control id: style}): from each such
## control to the nearer end of every crossing its gates name, when the run is
## no longer than Linkage.MAX_RUN. Those pairs are shown (shown_links).
func _lay_linkages() -> void:
	var picks: Variant = _world._descriptor().get("linkages", {})
	if not picks is Dictionary or (picks as Dictionary).is_empty(): return
	for pair: Dictionary in PairTags.pairs_of(_view, []):
		var style := str((picks as Dictionary).get(str(pair.control), ""))
		if not Linkage.is_style(style): continue
		var from: Vector3 = _world.call(&"_pair_control_anchor", pair.entity)
		for route: Dictionary in pair.gates:
			var ends: Array = _world.call(&"_pair_gate_anchors", route)
			var best: Vector3 = ends[0]
			for end: Vector3 in ends:
				if end.distance_to(from) < best.distance_to(from): best = end
			if best.distance_to(from) > Linkage.MAX_RUN: continue
			Linkage.build(style, from, best, _world.terrain)
			_shown.append([str(pair.control), str(route.id)])

## The [control, crossing] pairs a piece already shows a physical link for (a
## lift's own rope to its power spots): kit/control_links.gd draws no pipe for them.
func shown_links() -> Array:
	return _shown.duplicate(true)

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
