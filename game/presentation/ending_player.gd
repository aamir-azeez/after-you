extends Node
## Plays an ending scene (services/ending_scene.gd) in a chapter world with
## its real pips, their animations and the world's camera, then hands all of it
## back. While it plays it owns the world: the world's own frame (pips easing
## to the snapshot, its camera, pan and zoom) is paused (its ambient motion, the
## water, steam, fog and fireflies, keeps running: advance_ambient), and every frame here
## puts the pips, camera and props where the timeline says for this moment, so
## the scene is the same at any frame rate. Its placeholder props are built
## when it starts and freed when it ends, so nothing of it exists while a world
## is built, folded or fingerprinted.
##
## A tap anywhere does nothing (taps are held so nothing under the scene is
## pressed); when `skippable`, only the Skip button at the top right skips to the
## end. finished(watched) comes once: true when the scene reached its end (played or
## skipped), false when stop() cut it short. The caller presents its snapshot again
## afterwards.
##
## A scene may stop for the player (EndingScene "hold": the Falls' Jump): the
## scene's clock stands still, a one-button pill sits in Finish's spot with a
## ring draining over its window, a tap plays on and a window that runs out
## plays the scene's own miss, which ends in a `fail` step: the scene stops there and
## failed comes (the flow shows the fell-in-the-water card; its Try again starts the
## scene over). Nothing of it is recorded or sent: it is only this screen's play. When the local player does
## not steer the pip a hold asks of (`asked_of` false for that role) there is no pill and
## the pip simply does it, a moment after the hold begins.
##
## A "talk" step stops it the same way (talk_due) for a whole talk that is somebody else's to show: the clock stands still, the
## world breathes on, whoever talks may turn to each other, and it goes on once the talk is over. Started while a talk's own
## camera is on (a film inside a talk), it glides from there to the world's and back again.
const Badges = preload("res://presentation/kit/badges.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const Index = preload("res://content/chapters/index.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Fade = preload("res://presentation/kit/fade.gd")
const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const Models = preload("res://presentation/kit/models.gd")
const PaperArt = preload("res://presentation/kit/paper_art.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const VoiceBox = preload("res://presentation/kit/voice_box.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Actions = preload("res://presentation/action_buttons.gd")
const TalkCorner = preload("res://presentation/talk/talk_corner.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const SocketKit = preload("res://presentation/kit/pieces/socket.gd")
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const HullOutline = preload("res://presentation/kit/hull_outline.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const SplashBurst = preload("res://presentation/kit/splash_burst.gd")
const EndingCrossings = preload("res://presentation/ending_crossings.gd")
const EndingWay = preload("res://services/ending_way.gd")
const FastForwardBadge = preload("res://presentation/fast_forward_badge.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const Motes = preload("res://presentation/kit/motes.gd")
const StoryBits = preload("res://presentation/kit/story_bits.gd")
const Talker = preload("res://presentation/kit/talker.gd")

## A view smaller than this is a close shot (the world's set_close_up).
const CLOSE_UP := 2.0

## The clock a held scene (Reduce motion) draws its motes at: one still moment of the loop.
const MOTES_REST := 2.3

## Every ending starts by fading the world's own fog to clear over this long
## (seconds on the scene's clock, so a replay and "Watch the ending" match).
const FOG_FADE := 1.2

signal finished(watched: bool)
## A missed prompt's scene has played to its fail step; the scene is already handed back (like stop()).
## `slot` is the world slot of the pip that fell in.
signal failed(slot: String)
## A "say" step: the talk's line for this moment is due.
signal line_due(id: String)
## A "talk" step: play that talk and call `then` once, when it is over or skipped (or at once). Nobody connected: the scene goes on.
signal talk_due(id: String, then: Callable)

var skippable := false
## Per role: false when another player steers the pip a hold asks of, so there is no prompt and it acts by itself.
var asked_of := {"carrier": true, "other": true}
var reduced_motion := false
## A soundscape (services/soundscape.gd) for the scene's fixed cues, or null.
var soundscape: Node
## The caption's font, or the theme's.
var caption_font: Font
var t := 0.0
var compiled: Dictionary = {}
var slots: Dictionary = {}
var playing := false

var _world: Node3D
## A floating model prop's water level (m) and hull foam, by prop id (_float_foam).
var _hull_water: Dictionary = {}
var _hull_foam: Dictionary = {}
var _root: Node3D
var _props: Dictionary = {}
## The props the pips wear (EndingScene "on"): children of their bodies, gone when the scene ends.
var _worn: Array[Node3D] = []
var _materials: Dictionary = {}
var _layer: Control
## The overlay the layer goes back to after a talk (_layer_under).
var _layer_home: Node
var _caption: Label
## The screen layer's letterbox bars and colour wash (EndingScene "bars", "tint").
var _bars: Array[ColorRect] = []
var _tint: ColorRect
## How much of the screen's height each bar covers when fully in.
const BAR_SHARE := 0.1
const BAR_COLOR := Color(0.03, 0.04, 0.05)
var _held: Dictionary = {}
## The scene's prop specs (EndingScene "props").
var compiled_specs: Dictionary = {}
## The hold the scene is stopped at ({} when playing), how long it has waited,
## and the holds already answered (forgotten again when a loop goes back past them).
var _hold: Dictionary = {}
var _waited := 0.0
## The role whose prompt was missed (the pip that falls in), "" until one is.
var _missed := ""
var _released: Dictionary = {}
var _jump: Button
## The dedicated Skip button, where a talk has its own (only when `skippable`); the one way to skip.
var _skip_button: Button
var _ring: Control
var _hint: Label
## The Jump card's gap from the safe area's bottom.
const PROMPT_MARGIN := 16.0
## The prompt slides in over this long, and a pip that is not asked acts after this long (seconds).
const PROMPT_IN := 0.25
## The prompt is one big card low in the safe area, under the pips it asks about (a tap moment must be unmissable), drawn after the Shadow hop board in
## game units: the hopping pip over its ground shadow (the shadow's rim is the timer), "Jump" and its hint under it, both inside
## the card. The card is as wide as its text asks and never wider than PROMPT_MAX_WIDTH of the safe area; the hint wraps inside it.
const PROMPT_ICON := 84.0
const PROMPT_FONT := 34
const PROMPT_HINT_FONT := 16
const PROMPT_PAD := Vector4(17.0, 14.0, 29.0, 14.0)
const PROMPT_GAP := 14.0
const PROMPT_RADIUS := 12
const PROMPT_MAX_WIDTH := 0.9
const PROMPT_FILL := Color("1b4941")
const PROMPT_FILL_HOVER := Color("24574e")
const PROMPT_FILL_PRESSED := Color("2c665b")
const PROMPT_TITLE := preload("res://assets/fonts/fredoka.ttf")
const PROMPT_BODY := preload("res://assets/fonts/nunito.ttf")
const PROMPT_TITLE_WEIGHT := 600.0
const PROMPT_BODY_WEIGHT := 700.0
## The icon's art is 96 wide; the shadow is an ellipse at this centre and these radii in it (the rim 5 wide), and its fill is this dark.
const PROMPT_ART := 96.0
const SHADOW_AT := Vector2(48.0, 80.0)
const SHADOW_RADII := Vector2(37.0, 9.0)
const SHADOW_RIM := 5.0
const SHADOW_FILL := Color(0.0, 0.0, 0.0, 0.22)
## A pip that moves without its walk animation (a hopping walk) turns to where it goes above this speed (m/s).
const AUTO_ACT := 1.6
## Rope props by id: their mesh nodes, and the tube they are drawn as.
var _ropes: Dictionary = {}
## The game's round rope (the mooring post's wound rope, 1.3 times its model radius).
const ROPE_RADIUS := 0.014
const ROPE_SIDES := 8
const ROPE_COLOR := Parts.ROPE_PALE
const ROPE_STEPS := 14
var _faces: Dictionary = {}
## The scene's stepping rocks and logs (EndingScene "hops"): the same hop the game draws over its own.
var _stone_hops := StoneHops.new()
## The role badges ("You", "Waiting") hidden while the scene plays.
var _badges: Array[Node3D] = []
## The world's own carried item, hidden while the scene's stands in for it.
var _hidden_items: Array[Node3D] = []
## The level item the scene plays with one of its own in place of ("cast" "holds"), "" for none.
var _holds := ""
## What the scene flies out of the way, with where it stands, and how (the data's "strikes").
var _struck: Dictionary = {}
var _strikes: Dictionary = {}
## An item prop's kit/fade.gd Fade by prop id.
var _item_fades: Dictionary = {}
## An item prop's kit piece by prop id (its radius and middle place it on a pip's carry point).
var _pieces: Dictionary = {}
## The bursts of drops, foam and rings where something fell into the water (kit/splash_burst.gd), until each is spent.
var _bursts: Array = []
## A floating prop's bob and tilt grow in over this long (seconds), so it starts from rest.
const FLOAT_EASE := 0.6
## A float's foam comes in over this long (seconds) once it is afloat, never at once.
const FOAM_IN := 0.25
## A model prop reaching this far (m, at its size) under its origin stands on piles in the water; cut points this close are one pile; its ring is this much wider than the pile.
const STILT_DEPTH := 0.05
## A model whose base lies up to this far (m, at its size) over its origin still stands on it (it has a contact shadow there).
const STAND_REACH := 0.3
const PILE_JOIN := 0.12
const PILE_RIM := 0.1
## The least time a prop takes to settle from the scene's own path onto its carrier's carry point (seconds): one that goes
## there over a while settles over all of it.
const CARRY_SETTLE := 0.2
## An item prop's carry scale by prop id: what a pip's overhead carry draws it at (1, or less for anything wider than
## the head's carry), which it keeps wherever it is put down, so a placed item is the size it was carried at.
var _carry_factors: Dictionary = {}
## The slack bridges the pips cross (EndingCrossings), pulled taut as the scene begins: their pieces by crossing id,
## and whether each was open before the scene.
var _pulled: Dictionary = {}
var _pulled_was: Dictionary = {}
## A pip's kit/fade.gd Fade by role, for a scene that fades it ("fade" poses).
var _actor_fades: Dictionary = {}
## What the level itself stands and the scene moves, by prop id ("placed").
var _placed: Dictionary = {}
## The characters the scene brought in itself, by prop id, and the names they are known by in the world meanwhile.
var _brought: Dictionary = {}
## What each character was last told to act ("at" of the act), and what it still has to turn back over TURN_BACK (radians).
var _acting: Dictionary = {}
var _turned: Dictionary = {}
var _turned_at := 0.0
const TURN_BACK := 0.35
## The talk the scene waits for ("" none), and those it has had (kept by the flow over a missed jump: `told`).
var _talk := ""
var told: Dictionary = {}
## The scene and what it was compiled from, for a stretch that is left out (_pass_by).
var _data: Dictionary = {}
var _at: Dictionary = {}
## The picture of a talk the scene is drawing: {"id", "until", "then"}, {} for none; and the seconds its talks have taken, on
## which what only looks alive keeps going.
var _drawing := {}
var _talked := 0.0
## The talk's own camera a film started from, how it stood, and the seconds of the glide to the world's still left.
var _lens: Camera3D
var _lens_was: Dictionary = {}
var _glide := 0.0
const GLIDE := 0.7
## The way each pip faced as the scene began, by role.
var _began_facing: Dictionary = {}
## What a film leaves changed only until its talk is over ("stays": "talk"), and how each stood (restore_talk_left).
const TALK_LEFT := "talk_left"
const TALK_REST := "talk_rest"
const TALK_MADE := "talk_made"
## Films inside a talk (content/endings): "perch": {role: rest pose, "" standing} leaves that pip where the film put it until the
## talk is over, "keeps": true leaves the view where the film ended, and "walks": {prop id: [[x, y, z] from the origin, m/s]}
## sends a character off once the film is over, or, with "seen" after the speed, once the talk looks at it (<glance:who>).
## A second spot after the speed is where it marches back to and from, on and on. "runs_off": {prop id: [[x, y, z], m/s]} sends
## one off as the last line of the talk is over, while the view stays (talk_shot.gd stay()). "goes_on": true: while the view of
## a film before it is still kept, nothing of this one is shown but what its characters do from then on (go_on()).
const PERCHED := "talk_perched"
const STILL := "talk_still"
## Where such a node stood before any scene moved it, on the node.
const REST_META := "ending_rest"
## A prop a scene left in the level: its id. The scene played again builds its own.
const LEFT_META := "ending_left"
## A film goes on from where the last scene left things, and gives the ending its own starting places back: node -> that place.
var _film := false
var _kept := {}
## The black a film inside a talk starts and ends behind (presentation/talk/talk_curtain.gd), shut as it starts.
var curtain: Control
var _keeps := false
var _perch := {}
## The seat each pip sits on now, {"at", "radius"} in the world's space ({} for the ground).
var _seated := {}
var _shutting := false

## Starts `data` in `world`, cast from `snapshot` (the final one shown), with
## its tap catcher and caption in `overlay` (a full-screen Control) when given.
## False, changing nothing, when the world has no pips to cast.
func start(world: Node3D, data: Dictionary, snapshot: Dictionary, overlay: Control = null) -> bool:
	if playing or not is_instance_valid(world) or not EndingScene.check(data).is_empty(): return false
	data = EndingScene.whole(data)
	let_go_still(world.get_tree())
	_keeps = bool(data.get("keeps", false))
	_perch = data.get("perch", {})
	slots = EndingScene.cast(data, snapshot)
	var actors: Dictionary = world.get("actors") if world.get("actors") is Dictionary else {}
	if not actors.has(slots.carrier) or not actors.has(slots.other): return false
	_world = world
	var camera: Camera3D = world.get("camera")
	var exploration: Node = world.get("camera_exploration")
	if is_instance_valid(exploration):
		exploration.reset_view()
		_held.manual = exploration.manual
		exploration.manual = true
	_held.processing = world.is_processing()
	world.set_process(false)
	# A world with speech bubbles over its controls puts them away while the scene plays.
	if world.has_method("set_ending_quiet"): world.call("set_ending_quiet", true)
	_badges = Badges.put_away([actors[slots.carrier], actors[slots.other]])
	_holds = str(data.get("cast", {}).get("holds", ""))
	var lies := {}
	if not _holds.is_empty() and world.has_method("item_node"):
		var item: Variant = world.call("item_node", _holds)
		if item is Node3D and (item as Node3D).visible:
			(item as Node3D).visible = false
			_hidden_items.append(item)
			lies[_holds] = _local(item)
	for prop: Node in world.find_children("Prop_*", "Node3D", true, false):
		var dressed: Dictionary = prop.get_meta("dressing_spec", {})
		if (str(dressed.get("anchor", "")) in data.get("hides", []) or data.get("props", {}).has(dressed.get("stands_for"))) and (prop as Node3D).visible:
			(prop as Node3D).visible = false
			_hidden_items.append(prop)
	if world.has_method("ending_hides"):
		for big: Node3D in world.call("ending_hides", data.get("hides", [])):
			big.visible = false
			_hidden_items.append(big)
	var strikes: Dictionary = data.get("strikes", {})
	if not strikes.is_empty() and world.has_method("struck"):
		_strikes = strikes
		for node: Node3D in world.call("struck", strikes.ids): _struck[node] = node.position
	if is_instance_valid(camera):
		_held.camera = {"transform": camera.transform, "size": camera.size, "h_offset": camera.h_offset, "v_offset": camera.v_offset, "keep_aspect": camera.keep_aspect, "projection": camera.projection}
	var at := {"carrier": _local(actors[slots.carrier]), "other": _local(actors[slots.other])}
	at.origin = (at.carrier + at.other) * 0.5
	at.lies = lies
	var origin := str(data.get("origin", "pips"))
	if origin == "level": at.origin = _local(world.terrain)
	elif origin != "pips" and world.has_method("ending_anchor"):
		var anchor: Variant = world.call("ending_anchor", origin)
		if anchor is Vector3: at.origin = anchor
	# The world's own view (a level's lower follow angle), so the film starts and
	# hands back on the frame the player had.
	at.camera = camera.position - _from() + camera.basis.x * camera.h_offset + camera.basis.y * camera.v_offset if is_instance_valid(camera) else at.origin
	at.camera_size = camera.size if is_instance_valid(camera) else 10.0
	at.view = _from()
	_film = bool(data.get("film", false))
	at.unseen = curtain != null
	# A film inside a talk goes by the talk's own view, not the level's.
	var talk_lens := _talk_lens()
	if _film and talk_lens != null:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		at.camera = _world.to_local(talk_lens.now.aim)
		at.camera_size = float(talk_lens.now.tall) / ViewFit.viewport(1.0, _world)
	at.stands = _stands(data.get("props", {}), at.origin)
	at.bodies = _bodies(data.get("props", {}))
	if world.has_method("walk_blocks"):
		at.way = EndingWay.new()
		at.way.blocks = world.walk_blocks()
		at.way.floored = world.has_floor
	# Whom an earlier film of the talk left sitting sits on until a step says otherwise.
	var left: Dictionary = world.get_meta(PERCHED, {}) if _film else {}
	at.rests = {}
	for role: String in EndingScene.ROLES:
		if left.has(slots[role]): at.rests[role] = {"rest": left[slots[role]].rest, "on": left[slots[role]].on}
	for role: String in EndingScene.ROLES: _began_facing[role] = (actors[slots[role]] as Node3D).get("facing").rotation.y
	var view := world.get_viewport().get_visible_rect().size
	if view.y > 0.0: at.aspect = view.x / view.y
	compiled = EndingScene.compile(data, at)
	# A bridge the walk crosses that hangs slack is pulled taut first: the scene waits for it (the lead), then the pips set off.
	var shut := EndingCrossings.shut_on_route(world, compiled)
	if not shut.is_empty():
		at.lead = 0.0 if reduced_motion else EndingCrossings.lead(shut.size())
		compiled = EndingScene.compile(data, at)
		var pieces: Dictionary = world.get("crossing_pieces")
		for id: String in shut:
			_pulled[id] = pieces[id]
			_pulled_was[id] = false
			(pieces[id] as RefCounted).reduced_motion = reduced_motion
			(pieces[id] as RefCounted).call("set_open", true, reduced_motion)
	compiled["origin_point"] = at.origin
	_data = data
	_at = at
	_stone_hops.rows = EndingScene.hop_rows(data, at.origin)
	_build_props(data.get("props", {}))
	for id: String in data.get("props", {}):
		if (data.props[id] as Dictionary).get("on") is String and _props.has(id): _wear(id, data.props[id])
	if overlay != null: _build_layer(overlay)
	t = 0.0
	_talked = 0.0
	playing = true
	_note_turned(EndingScene.state(compiled, 0.0))
	_fire(-1.0, 0.0)
	_apply(EndingScene.state(compiled, 0.0), 0.0, true)
	# Seen as it starts, a pip that is where it was turns from the way it faced instead of being turned.
	for role: String in EndingScene.ROLES:
		var actor: Node3D = actors[slots[role]]
		if curtain == null and _local(actor).distance_to(at[role]) < 0.05: actor.get("facing").rotation.y = _began_facing[role]
	_take_lens()
	return true

## How far the body of each character of the scene reaches who goes on foot: one on the water is in nobody's way.
func _bodies(specs: Dictionary) -> Dictionary:
	var found := {}
	for id: String in specs:
		var character := str(specs[id].get("character", specs[id].get("talker", "")))
		if not character.is_empty() and not specs[id].has("floats"): found[id] = Talker.reach(character)
	return found

## Where the characters and carried items of the scene stand in the level, in the world's space, and the way they face.
func _stands(specs: Dictionary, origin: Vector3) -> Dictionary:
	var stands := {}
	for id: String in specs:
		if str(specs[id].get("shape", "")) != "placed": continue
		var node := _standing(specs[id])
		if node == null or not (specs[id].has("talker") or specs[id].has("item") or node.has_meta(SpiritIdle.SEAT)): continue
		_note_rest(node)
		var rest: Transform3D = (node.get_parent() as Node3D).global_transform * (node.get_meta(REST_META) as Transform3D)
		stands[id] = {"at": _world.to_local(rest.origin), "yaw": (_world.global_basis.inverse() * rest.basis).get_euler().y}
		if node.has_meta(SpiritIdle.SEAT):
			var seat: Dictionary = node.get_meta(SpiritIdle.SEAT)
			stands[id].seat = {"at": _world.to_local(rest * (seat.at as Vector3)), "radius": float(seat.radius) * rest.basis.get_scale().x}
	return stands

## Keeps where a node of the level stands before a scene first moves it; a character as it stands, not as it looks round just now.
func _note_rest(node: Node3D) -> void:
	if node.has_meta(REST_META):
		if not _film or _kept.has(node): return
		_kept[node] = node.get_meta(REST_META)
	var rest := node.transform
	if node.has_method("stands_facing"): rest.basis = Basis(Vector3.UP, node.stands_facing())
	node.set_meta(REST_META, rest)

## A film inside a talk starts where the talk's camera is (presentation/talk/talk_camera.gd).
## The talk's camera, when one is showing the world.
func _talk_lens() -> Camera3D:
	var own: Camera3D = _world.get("camera")
	var lens := _world.get_viewport().get_camera_3d()
	if not is_instance_valid(own) or lens == null or lens == own or not (lens.has_method("of_ortho") and lens.has_method("go")): return null
	return lens

func _take_lens() -> void:
	var own: Camera3D = _world.get("camera")
	var lens := _talk_lens()
	if lens == null: return
	_lens = lens
	_lens_was = (lens.get("now") as Dictionary).duplicate()
	_glide = 0.0 if reduced_motion or curtain != null else GLIDE
	if _glide > 0.0: lens.go(lens.of_ortho(own), GLIDE)
	else: own.current = true

## The film is over: the talk's camera goes on from where it ended (`ended`) to where it was.
func _give_lens(ended: Dictionary) -> void:
	if not is_instance_valid(_lens): return
	var unseen := reduced_motion or curtain != null
	_lens.cut(_lens_was if unseen else ended)
	_lens.current = true
	if not unseen: _lens.go(_lens_was, GLIDE)
	_lens = null

## The view stays as the scene's camera has it now, by a camera of its own: the talk's camera goes on unseen under it.
func _stay_here() -> void:
	var own: Camera3D = _world.get("camera")
	if not is_instance_valid(_lens) or not is_instance_valid(own): return
	var still := Camera3D.new()
	_world.add_child(still)
	still.global_transform = own.global_transform
	still.projection = own.projection
	still.size = own.size
	still.keep_aspect = own.keep_aspect
	still.h_offset = own.h_offset
	still.v_offset = own.v_offset
	still.near = own.near
	still.far = own.far
	still.environment = own.environment
	still.set_meta("lens", _lens)
	still.set_meta("view", TalkCamera.of_ortho(own))
	still.add_to_group(STILL)
	still.current = true
	_lens = null

## Back to the talk's own camera, which goes on from the view that was kept.
static func let_go_still(tree: SceneTree) -> void:
	for still: Camera3D in tree.get_nodes_in_group(STILL):
		still.remove_from_group(STILL)
		var lens: Variant = still.get_meta("lens")
		if still.current and is_instance_valid(lens):
			lens.cut(still.get_meta("view"))
			lens.current = true
		still.queue_free()

## A film that "goes_on" from the one whose view is kept: false when there is none, and it has to be played.
static func go_on(world: Node3D, data: Dictionary) -> bool:
	if not bool(data.get("goes_on", false)) or world.get_tree().get_nodes_in_group(STILL).is_empty(): return false
	var origin: Variant = world.to_local(world.terrain.global_position) if data.origin == "level" else world.call("ending_anchor", str(data.origin))
	if not origin is Vector3: return false
	var sent := {}
	for id: String in data.props: sent[id] = world.talkers.get(str(data.props[id].get("talker", "")))
	_send_off(world, data, origin, sent)
	return true

## The characters `sent` (prop id -> its node) set off as the film `data` has it.
static func _send_off(world: Node3D, data: Dictionary, origin: Vector3, sent: Dictionary) -> void:
	var at := func(spot: Array) -> Vector3: return world.to_global(origin + Vector3(spot[0], spot[1], spot[2]))
	for id: String in sent:
		if not is_instance_valid(sent[id]): continue
		var off: Array = data.get("runs_off", {}).get(id, [])
		if not off.is_empty(): sent[id].will_run_off(at.call(off[0]), float(off[1]))
		var row: Array = data.get("walks", {}).get(id, [])
		if row.is_empty(): continue
		if row.size() > 2 and row[2] is String: sent[id].sets_off = [at.call(row[0]), float(row[1])]
		else: sent[id].walk_to(at.call(row[0]), float(row[1]), Vector3.INF if row.size() < 3 else at.call(row[2]))

## Where the play ends: the scene's stop, else the end of its steps.
func duration() -> float:
	var stop := float(compiled.get("stop", -1.0))
	return stop if stop >= 0.0 else float(compiled.get("duration", 0.0))

func holding() -> bool:
	return not _hold.is_empty()

## Whether this phone asks for the hold the scene is stopped at: the pip it asks of is steered here.
func _asked() -> bool:
	return bool(asked_of.get(str(_hold.get("who", "carrier")), true))

## Answers the hold that is waiting, as a tap on its pill does (and the pip that
## is not asked does by itself). True when one was waiting.
func answer() -> bool:
	if _hold.is_empty(): return false
	_released[_hold.id] = true
	_hold = {}
	_show_prompt(false)
	return true

## A frame moves the scene on by at most this (seconds), so a hitch or the app
## coming back never jumps a must-watch scene to its end unseen.
const LONGEST_FRAME := 0.1
## A character's feet in a scene are this much louder (dB) than a pip's in play, so they come out over the river: they are what is told.
const FEET := 27.0

## The app without focus (the notification shade, another window): the Jump prompt's window does not run.
var _away := false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED: _away = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED: _away = false

func _process(delta: float) -> void:
	if not playing: return
	advance(minf(delta, LONGEST_FRAME))

## Moves the scene on by `delta` seconds (the frame's, or a test's).
func advance(delta: float) -> void:
	if not playing or delta <= 0.0: return
	if _shutting:
		_apply(EndingScene.state(compiled, t), delta, false)
		return
	if _glide > 0.0:
		_glide -= delta
		if _glide <= 0.0 and is_instance_valid(_world.get("camera")): (_world.get("camera") as Camera3D).current = true
		_apply(EndingScene.state(compiled, t), delta, false)
		# Its own view is still the last picture's here.
		if not _drawing.is_empty(): _see(_opens())
		return
	if not _talk.is_empty():
		_talked += delta
		_apply(EndingScene.state(compiled, t), delta, false)
		return
	if not _hold.is_empty():
		_wait(delta)
		return
	var before := t
	var reach := minf(t + delta, float(compiled.duration))
	var stop := float(compiled.get("stop", -1.0))
	var next := {"at": INF}
	if stop >= 0.0 and before < stop and stop <= reach: next = {"kind": "stop", "at": stop}
	for at: float in compiled.get("fails", []):
		if at > before and at <= reach and at < float(next.at): next = {"kind": "fail", "at": at}
	for hold: Dictionary in compiled.get("holds", []):
		if not _released.has(hold.id) and hold.at >= before - 0.0001 and hold.at <= reach and hold.at < float(next.at): next = {"kind": "hold", "at": hold.at, "hold": hold}
	for talk: Dictionary in compiled.get("talks", []):
		if not told.has(talk.id) and talk.at >= before - 0.0001 and talk.at <= reach and talk.at <= float(next.at): next = {"kind": "talk", "at": talk.at, "id": talk.id}
	if not _drawing.is_empty() and float(_drawing.until) <= reach and float(_drawing.until) < float(next.at): next = {"kind": "talk_on", "at": float(_drawing.until)}
	if next.at == INF:
		t = reach
		_fire(before, t)
		_apply(EndingScene.state(compiled, t), delta, false)
		# With a stop, the scene ends there (the steps after it are branches that loop back).
		if stop < 0.0 and t >= float(compiled.duration): _over()
		return
	t = float(next.at)
	_fire(before, t)
	match str(next.kind):
		"stop":
			_apply(EndingScene.state(compiled, t), delta, false)
			_end(true)
		"fail":
			_apply(EndingScene.state(compiled, t), delta, false)
			_end(false, false)
			failed.emit(str(slots.get(_missed, slots.carrier)))
		"hold":
			_hold = next.hold
			_waited = 0.0
			_show_prompt(_asked())
			_apply(EndingScene.state(compiled, t), delta, false)
		"talk":
			_apply(EndingScene.state(compiled, t), delta, false)
			_have_talk(str(next.id))
		"talk_on":
			_apply(EndingScene.state(compiled, t), delta, false)
			_drawn()

## Whether the scene stands still for a talk, no picture of it being drawn.
func stands_still() -> bool:
	return not _talk.is_empty()

## Whether a talk is had, the scene standing still for it or drawing one of its pictures.
func talking() -> bool:
	return not _talk.is_empty() or not _drawing.is_empty()

## Whether the scene has a picture for the talk it stands still for (EndingScene "talk_on").
func draws() -> bool:
	return not _talk.is_empty() and EndingScene.talk_on_after(compiled, t) >= 0.0

## Draws it: the clock runs on until then, and the talk goes on with `then`.
func draw_picture(then: Callable) -> void:
	_drawing = {"id": _talk, "until": EndingScene.talk_on_after(compiled, t), "then": then}
	_goes_on()
	# The view goes straight to where the picture opens, never by way of the last one.
	_see(_opens())
	_take_lens()

## The view a picture opens with.
func _opens() -> Dictionary:
	return EndingScene.state(compiled, t + EndingScene.TALK_GAP).camera

func _drawn() -> void:
	var drawing := _drawing
	_drawing = {}
	_glide = 0.0
	_stand_for(drawing.id)
	if float(drawing.until) in compiled.keeps: _stay_here()
	_give_lens(TalkCamera.of_ortho(_world.get("camera")) if is_instance_valid(_world.get("camera")) else {})
	drawing.then.call()

## How much of the screen's top its bar takes now (a share).
func barred() -> float:
	return _bars[0].anchor_bottom if _bars.size() == 2 and _bars[0].visible else 0.0

## Stops for a talk. Its screen comes up over the bars and the wash, so the scene's layer goes under it meanwhile.
func _have_talk(id: String) -> void:
	told[id] = true
	if talk_due.get_connections().is_empty(): return
	_stand_for(id)
	talk_due.emit(id, _talk_over.bind(id))
	if _talk == id and compiled.talks.any(func(talk: Dictionary) -> bool: return talk.id == id and talk.at in compiled.keeps):
		_lens = _talk_lens()
		_stay_here()

func _stand_for(id: String) -> void:
	_talk = id
	for node: Node3D in _characters(): node.stand()
	_layer_under(true)

func _talk_over(id: String) -> void:
	if not playing or _talk != id: return
	_pass_by()
	_goes_on()

## The stretches drawn only when the talk asks for their picture ("talk_on" with "asked") are left out once the talk is over
## without having asked. All before stays as it was, so the clock goes on from where it stands.
func _pass_by() -> void:
	var next := EndingScene.talk_on_after(compiled, t)
	if next < 0.0: return
	var without := EndingScene.without_asked(_data, compiled.talk_ons.find(next))
	if without.is_empty(): return
	_data = without
	var origin: Vector3 = compiled.origin_point
	compiled = EndingScene.compile(_data, _at)
	compiled["origin_point"] = origin

func _goes_on() -> void:
	_talk = ""
	let_go_still(_world.get_tree())
	_layer_under(false)
	# Whoever turned to somebody in it turns back to where the scene has them.
	var now: Dictionary = EndingScene.state(compiled, t)
	_note_turned(now)
	_acting.clear()

## The characters on the set.
func _characters() -> Array:
	return _placed.values().filter(func(node: Variant) -> bool: return is_instance_valid(node) and node.has_method("act"))

## What each character is turned away from its place in the scene just now: it eases back over TURN_BACK.
func _note_turned(now: Dictionary) -> void:
	_turned.clear()
	_turned_at = 0.0
	for id: String in _placed:
		var node: Node3D = _placed[id]
		if is_instance_valid(node) and node.has_method("act"): _turned[id] = angle_difference((node.get_meta(REST_META) as Transform3D).basis.get_euler().y + float(now.props[id].spin), node.rotation.y)

## The layer lies in the overlay, on top of everything; under a talk it lies beside it, below everything of the talk's own
## screen, whether that is up yet or has been for a while.
func _layer_under(under: bool) -> void:
	if not is_instance_valid(_layer): return
	if under:
		var overlay := _layer.get_parent()
		if overlay == null or overlay.get_parent() == null: return
		_layer_home = overlay
		var beside := overlay.get_parent()
		_layer.reparent(beside, false)
		var place := overlay.get_index()
		for each: Node in beside.get_children():
			if each.is_in_group(TalkCamera.SCREEN): place = mini(place, each.get_index())
		beside.move_child(_layer, place)
	elif is_instance_valid(_layer_home):
		_layer.reparent(_layer_home, false)
		_layer_home = null
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE if under else Control.MOUSE_FILTER_STOP
	if is_instance_valid(_skip_button): _skip_button.visible = not under

## The clock stands still; the pips keep their own idle. A tap answers, the
## window running out is a miss: the scene goes to its miss steps (which fail).
func _wait(delta: float) -> void:
	if not _away: _waited += delta
	var mine := _asked()
	if not mine and _waited >= AUTO_ACT:
		answer()
		return
	if mine and _waited >= float(_hold.window):
		var hold := _hold
		_missed = str(hold.get("who", "carrier"))
		answer()
		t = float(hold.miss_at)
		_fire(t - 0.001, t)
	_apply(EndingScene.state(compiled, t), delta, false)
	_draw_prompt()

## Jumps to the end when the scene may be skipped. True when it did.
func skip() -> bool:
	if not playing or not skippable or not _talk.is_empty(): return false
	if not _drawing.is_empty():
		_glide = 0.0
		t = float(_drawing.until)
		_apply(EndingScene.state(compiled, t), 0.0, true)
		_drawn()
		return true
	_hold = {}
	_glide = 0.0
	_turned.clear()
	_show_prompt(false)
	if curtain != null: _over()
	else: _to_end()
	return true

## At its end at once.
func _to_end() -> void:
	if not playing: return
	t = duration()
	for piece: RefCounted in _pulled.values(): piece.call("set_open", true, true)
	_apply(EndingScene.state(compiled, t), 0.0, true)
	_end(true)

## All of it was played: behind black the world is handed back only once nobody sees it.
func _over() -> void:
	if curtain == null: _end(true)
	elif not _shutting:
		_shutting = true
		curtain.shut(_to_end)

## Ends the scene where it is (Back, the app leaving): not watched.
func stop() -> void:
	if playing: _end(false)

## Leaving the tree mid-scene (the screen closing) hands the world back too,
## quietly: nothing is left to draw a card on.
func _exit_tree() -> void:
	if playing: _end(false, false)

func _local(node: Node3D) -> Vector3:
	return _world.to_local(node.global_position)

## Where the world's camera stands from what it looks at (ViewFit.camera_from).
func _from() -> Vector3:
	return _world.camera_from() if _world.has_method("camera_from") else ViewFit.CAMERA_FROM

## Puts the world's camera at `view` (EndingScene.state "camera").
func _see(view: Dictionary) -> void:
	var camera: Camera3D = _world.get("camera")
	if not is_instance_valid(camera): return
	var center: Vector3 = view.center
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = center + EndingScene.view_from(_from(), float(view.get("orbit", 0.0)), float(view.get("tilt", 0.0)))
	camera.look_at(_world.to_global(center))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = ViewFit.viewport(float(view["size"]), _world)
	if _world.has_method("set_close_up"): _world.set_close_up(float(view["size"]) < CLOSE_UP)
	# A shake sways the view like a big change's, and its settings turn it off.
	var sway: Vector2 = view.get("shake", Vector2.ZERO) * camera.size
	if sway != Vector2.ZERO and not reduced_motion and _world.get("big_change_shake") != false: camera.position += camera.basis.x * sway.x + camera.basis.y * sway.y
	camera.h_offset = 0.0
	camera.v_offset = 0.0

func _fire(from: float, to: float) -> void:
	for event: Dictionary in EndingScene.events_between(compiled, from, to):
		if event.kind == "sound":
			if is_instance_valid(soundscape) and soundscape.has_method("play_fixed_cue"): soundscape.play_fixed_cue(event.cue, event.variant)
			continue
		if event.kind == "footfall":
			if is_instance_valid(soundscape) and soundscape.has_method("play_footstep"): soundscape.play_footstep("", event.ground, FEET)
			continue
		if event.kind == "splash":
			_bursts.append(SplashBurst.start(_root, event.point, float(event.size), reduced_motion))
			continue
		if event.kind == "say":
			line_due.emit(str(event.id))
			continue
		var actor: Node3D = _world.actors[slots[event.who]]
		match str(event.kind):
			"hop": actor.play_hop(float(event.time))
			"wake": actor.play_wake(reduced_motion)
			"bump": actor.play_bump(reduced_motion)
			"cheer": actor.set_celebration(true, false, reduced_motion)
			"sparkle": actor.play_sparkles(reduced_motion)

func _apply(now: Dictionary, delta: float, immediate: bool) -> void:
	var homes: Dictionary = _world.get_meta(PERCHED, {})
	for role: String in EndingScene.ROLES:
		var actor: Node3D = _world.actors[slots[role]]
		var shown: Dictionary = now.actors[role]
		var target: Vector3 = shown.position
		var before := _local(actor)
		actor.global_position = _world.to_global(target)
		actor.visible = not bool(shown.hidden)
		_shade(slots[role], homes)
		_fade_actor(role, actor, float(shown.alpha))
		_stone_hops.apply(actor, Vector2(target.x, target.z))
		if shown.facing != null and not talking(): actor.facing_target = float(shown.facing)
		var face: StringName = shown.face
		if _faces.get(role, &"") != face:
			_faces[role] = face
			actor.set_expression(SpiritLook.NORMAL if face == &"" else face, immediate)
		_seated[role] = shown.seat
		actor.set_pose(shown.rest, _seat_of(role), immediate)
		actor.set_ride_pose(0.0, Vector3.ZERO if reduced_motion else shown.lean)
		if immediate:
			# Set down where it is, facing the way it would have come to face.
			actor.reset_motion(reduced_motion)
			actor.facing_target = float(shown.heading if shown.heading != null else _began_facing.get(role, 0.0))
			actor.facing.rotation.y = actor.facing_target
			actor.set_hurrah(float(shown.hurrah), float(shown.hurrah_for), true)
			actor.set_lick(float(shown.lick), float(shown.lick_for), true)
		elif delta > 0.0:
			var travel := target - before
			actor.set_hurrah(float(shown.hurrah), float(shown.hurrah_for))
			actor.set_lick(float(shown.lick), float(shown.lick_for))
			actor.advance_motion(Vector3.ZERO if shown.carried else travel, delta, reduced_motion)
	if not _struck.is_empty():
		var gone := clampf((t - float(_strikes.at)) / float(_strikes.time), 0.0, 1.0)
		for node: Node3D in _struck:
			if is_instance_valid(node): node.position = _struck[node] + Vector3.UP * float(_strikes.up) * gone * gone
	if _world.has_method("set_fog_clear"): _world.set_fog_clear(1.0 if curtain != null else smoothstep(0.0, 1.0, clampf(t / FOG_FADE, 0.0, 1.0)))
	if _talk.is_empty(): _act_all(now, immediate)
	_turned_at += delta
	# The world's own frame is paused (the simulation and the spirits' easing), but what only looks alive keeps going: water, steam, fog drift,
	# fireflies, and the bridges being pulled taut, all through the world's one ambient step.
	if delta > 0.0 and _world.has_method("advance_ambient"): _world.advance_ambient(delta)
	if _world.has_method("update_spirit_attention"): _world.update_spirit_attention()
	if not _bursts.is_empty():
		_bursts = _bursts.filter(func(burst: RefCounted) -> bool: return burst.advance(delta))
	_see(now.camera)
	# The world's frame is paused, so the space behind it moves on here, on the
	# scene's clock and with the scene's camera (kit/space_backdrop.gd).
	if _world.has_method("advance_backdrop"): _world.advance_backdrop(delta)
	# An item a pip carries rests on that pip's real carry point, as in play (spirit_visual.gd carry_anchor_position), settling onto it from the scene's own path.
	var carried: Dictionary = {}
	for id: String in _pieces:
		var holder_role := str(now.props[id].carried_by)
		if holder_role.is_empty(): continue
		var held: Dictionary = now.props[id]
		var piece: RefCounted = _pieces[id]
		var holder: Node3D = _world.actors[slots[holder_role]]
		var by: Dictionary = held.carried
		var rest_factor := float(_carry_factors.get(id, 1.0))
		var factor: float = holder.hold_overhead(piece.radius, piece.height, piece.overhead())
		var size: float = float(held.scale) * factor
		var yaw := Basis(Vector3.UP, holder.facing.rotation.y)
		var settle := smoothstep(0.0, 1.0, clampf((t - float(by.since)) / maxf(CARRY_SETTLE, float(by.time)), 0.0, 1.0))
		var there: Vector3 = _local(holder) + holder.carry_anchor_position() - yaw * (piece.middle * size)
		var placed: Vector3 = (held.position as Vector3) + (there - (by.hands as Vector3)) * settle
		carried[id] = {"position": placed, "scale": lerpf(float(held.scale) * rest_factor, size, settle), "factor": lerpf(rest_factor, factor, settle), "yaw": holder.facing.rotation.y, "settle": settle, "was": held.position}
	if _talk.is_empty():
		for id: String in _placed:
			_move_placed(id, now.props[id])
			var spec: Dictionary = compiled_specs.get(id, {})
			if not spec.has("floats") or not is_instance_valid(_placed[id]): continue
			_float(_placed[id], spec, float(now.props[id].afloat_age))
			_foam_at(id, _placed[id], float(now.props[id].afloat_age) >= 0.0, float(now.props[id].alpha) * smoothstep(0.0, FOAM_IN, float(now.props[id].afloat_age)))
	for id: String in _props:
		var prop: Dictionary = now.props[id]
		var node: Node3D = _props[id]
		var spec: Dictionary = compiled_specs.get(id, {})
		var kind := str(spec.get("shape", ""))
		node.visible = prop.shown and (float(prop.alpha) > 0.0 or kind in ["ring", "rope"])
		# What a pip wears (stays, with a place "on" it) is on it from the start, to be seen once it shows.
		if spec.has("on") and str(spec.get("stays", "")) in EndingScene.ROLES:
			if node.get_parent() == _root: _put_on(node, spec)
			if kind != "kit": node.scale = Vector3.ONE * float(prop.scale)
			_fade(id, float(prop.alpha))
			continue
		node.position = _at_hand(id, spec.hand, prop.position) if spec.has("hand") else prop.position
		node.rotation.y = float(node.get_meta("yaw", 0.0)) + float(prop.spin)
		if kind in ["item", "model"]:
			# Its own tip again, whatever a body it was held on leant it to a frame ago.
			var tip: Array = spec.get("rot", [0, 0, 0])
			node.rotation = Vector3(deg_to_rad(float(tip[0])), node.rotation.y, deg_to_rad(float(tip[2])))
		if spec.has("floats"): _float(node, spec, float(prop.afloat_age))
		if kind not in ["ring", "rope", "outline"]: node.scale = Vector3.ONE * float(prop.scale) * float(_carry_factors.get(id, 1.0))
		if prop.posed and kind not in ["ring", "rope", "outline", "item"]:
			# A prop that tilts, sways or squashes (and what rides it) is set whole: its turn and lean (its own "rot" in them), then its stretch.
			node.basis = (prop.basis as Basis) * Basis.from_scale((prop.stretch as Vector3) * float(prop.scale))
		if kind == "model" and not is_equal_approx(float(prop.level), 1.0): node.scale.y *= float(prop.level)
		if kind == "motes": _place_motes(node, float(prop.level))
		# What a living one does now (kit/gull.gd), else what it does by itself.
		if kind == "kit" and node.has_meta("alive") and "doing" in node.get_meta("alive"): node.get_meta("alive").doing = str(prop.act.clips[0]) if prop.act != null else str(spec.spec.get("does", ""))
		if kind == "kit" and str(spec.spec.kind) == "ink_steps": LazyScripts.fetch("res://presentation/kit/ink_circle.gd").walk_so_far(node.get_child(0).get_child(0), spec.spec, float(prop.level))
		if carried.has(id):
			var hold: Dictionary = carried[id]
			node.position = hold.position
			node.scale = Vector3.ONE * float(hold.scale)
			node.rotation.y = lerp_angle(node.rotation.y, float(hold.yaw), float(hold.settle))
		elif carried.has(str(spec.get("ride", ""))):
			# What rides a carried item (the print on the pipsport) keeps its place on it, as the item is drawn.
			var base: Dictionary = carried[str(spec.ride)]
			node.position = (base.position as Vector3) + ((prop.position as Vector3) - (base.was as Vector3)) * float(base.factor)
			node.scale = Vector3.ONE * float(prop.scale) * float(base.factor)
		elif _carry_factors.has(str(spec.get("ride", ""))):
			# What rides an item put down keeps its place on it, at the size the item is drawn at.
			var rest_factor := float(_carry_factors[str(spec.ride)])
			var parent: Dictionary = now.props[str(spec.ride)]
			node.position = (parent.position as Vector3) + ((prop.position as Vector3) - (parent.position as Vector3)) * rest_factor
			node.scale = Vector3.ONE * float(prop.scale) * rest_factor
		var top := EndingScene.ride_top(compiled, id)
		var held := EndingScene.held_by(compiled, top, t)
		if not held.is_empty(): _hold_at(node, held, node.position if top == id else now.props[top].position)
		if spec.has("floats"): _foam_at(id, node, float(prop.afloat_age) >= 0.0 and not carried.has(id), float(prop.alpha) * smoothstep(0.0, FOAM_IN, float(prop.afloat_age)))
		if kind == "ring":
			# A spot's ring is lit by its alpha, as a goal's ring is.
			Parts.glow(node as MeshInstance3D, Parts.LIGHT, clampf(float(prop.alpha), 0.0, 1.0))
			continue
		if kind == "outline":
			var material: StandardMaterial3D = node.get_meta(SocketKit.OUTLINE_MATERIAL_META)
			material.albedo_color.a = clampf(float(prop.alpha), 0.0, 1.0)
			continue
		if kind == "rope":
			_draw_rope(node as MeshInstance3D, spec, now)
			continue
		_fade(id, float(prop.alpha))
	for id: String in _placed:
		if _item_fades.has(id): (_item_fades[id] as RefCounted).set_alpha(float(now.props[id].alpha))
	# The world's snapshot, which moves the water's rings in play, is not presented while the scene plays: a pip's rings follow it from here.
	var waters: Variant = _world.get("waters")
	if waters != null and not _hull_foam.is_empty(): waters.follow_rings()
	var screen: Dictionary = now.get("screen", {})
	if is_instance_valid(_tint):
		var wash: Color = screen.get("tint", Color.BLACK)
		_tint.color = Color(wash.r, wash.g, wash.b, clampf(float(screen.get("tint_alpha", 0.0)), 0.0, 1.0))
		_tint.visible = _tint.color.a > 0.001
	var bars := clampf(float(screen.get("bars", 0.0)), 0.0, 1.0) * BAR_SHARE
	if _bars.size() == 2:
		_bars[0].anchor_bottom = bars
		_bars[1].anchor_top = 1.0 - bars
		for bar: ColorRect in _bars: bar.visible = bars > 0.0001
	if is_instance_valid(_caption):
		_caption.text = str(now.caption)
		_caption.visible = not _caption.text.is_empty()

## A pip at `alpha` (1 whole): through its own kit/fade.gd Fade, made when the scene first fades it.
func _fade_actor(role: String, actor: Node3D, alpha: float) -> void:
	if alpha >= 1.0 and not _actor_fades.has(role): return
	if not _actor_fades.has(role): _actor_fades[role] = Fade.new(actor)
	(_actor_fades[role] as RefCounted).set_alpha(alpha)

func _build_props(specs: Dictionary) -> void:
	compiled_specs = specs
	_root = Node3D.new()
	_root.name = "EndingScene"
	# Named and marked, so nothing of it is ever folded into the scenery.
	_root.set_meta("ending_scene", true)
	_world.add_child(_root)
	for id: String in specs:
		var spec: Dictionary = specs[id]
		# The level's own set (kit/ending_set.gd): it stands there before the scene and after it, so none is built here.
		if bool(spec.get("standing", false)): continue
		if str(spec.shape) == "placed":
			var node := _standing(spec)
			if node == null:
				push_error("EndingPlayer: the level has no %s to move" % str(spec))
				continue
			_note_rest(node)
			_placed[id] = node
			continue
		if str(spec.shape) == "actor":
			_bring_in(id, spec)
			continue
		_drop_left(id)
		if str(spec.shape) == "item":
			_build_item(id, spec)
			continue
		if str(spec.shape) == "model":
			_props[id] = _model_prop(id, spec)
			continue
		if str(spec.shape) == "shadow":
			_props[id] = _shadow_prop(id, spec)
			continue
		if str(spec.shape) == "kit":
			_props[id] = _kit_prop(id, spec)
			continue
		if str(spec.shape) == "paper":
			var sheet: Node3D = PaperArt.build(str(spec.part), Color(str(spec.get("color", "ffffff"))), bool(spec.get("across", false)), _root)
			var lean: Array = spec.get("rot", [0, 0, 0])
			sheet.name = id
			sheet.rotation_degrees = Vector3(float(lean[0]), float(lean[1]), float(lean[2]))
			sheet.set_meta("ending_prop", id)
			sheet.set_meta("yaw", sheet.rotation.y)
			_props[id] = sheet
			continue
		if str(spec.shape) == "cloud":
			_props[id] = _cloud_prop(id, spec)
			continue
		if str(spec.shape) == "motes":
			_props[id] = _motes_prop(id, spec)
			continue
		if str(spec.shape) == "ring":
			var ring := Parts.ring(float((spec.size as Array)[0]), Parts.CREAM, Vector3.ZERO, _root)
			ring.name = id
			ring.set_meta("ending_prop", id)
			ring.set_meta("yaw", 0.0)
			_props[id] = ring
			continue
		if str(spec.shape) == "outline":
			var outline := SocketKit.outline(_root, str(spec.style), float(spec.get("lift", 0.0)))
			outline.name = id
			outline.set_meta("ending_prop", id)
			outline.set_meta("yaw", deg_to_rad(float((spec.get("rot", [0, 0, 0]) as Array)[1])))
			_props[id] = outline
			continue
		if str(spec.shape) == "rope":
			var rope := MeshInstance3D.new()
			rope.name = id
			rope.set_meta("ending_prop", id)
			rope.set_meta("yaw", 0.0)
			rope.material_override = Primitives.fresh_material(Color(str(spec.color)) if spec.has("color") else ROPE_COLOR)
			rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_root.add_child(rope)
			_props[id] = rope
			_ropes[id] = spec
			continue
		var size: Array = spec.size
		var mesh: Mesh
		match str(spec.shape):
			"box": mesh = Primitives.box_mesh(Vector3(float(size[0]), float(size[1]), float(size[2])))
			"sphere": mesh = Primitives.sphere_mesh(float(size[0]))
			"cylinder": mesh = Primitives.cylinder_mesh(float(size[0]), float(size[1]))
			"cone": mesh = Primitives.cylinder_mesh(float(size[0]), float(size[1]), 0.0)
		var material := Primitives.fresh_material(Color(str(spec.get("color", "ffffff"))))
		if float(spec.get("glow", 0.0)) > 0.0:
			material.emission_enabled = true
			material.emission = material.albedo_color
			material.emission_energy_multiplier = float(spec.glow)
		if bool(spec.get("flat", false)): material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if _fades(id, spec):
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_materials[id] = material
		var node := Primitives.mesh_node(mesh, material, Vector3.ZERO, _root)
		node.name = id
		node.set_meta("ending_prop", id)
		var turn: Array = spec.get("rot", [0, 0, 0])
		node.rotation_degrees = Vector3(float(turn[0]), float(turn[1]), float(turn[2]))
		node.set_meta("yaw", node.rotation.y)
		_props[id] = node

## A pip's shadow: its own body as it is drawn, copied, in one flat colour, pressed nearly flat.
func _shadow_prop(id: String, spec: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.set_meta("ending_prop", id)
	node.set_meta("yaw", 0.0)
	_root.add_child(node)
	var flat := Node3D.new()
	flat.scale = Vector3(1.0, 1.0, 0.03)
	node.add_child(flat)
	var turn := Node3D.new()
	turn.rotation.y = deg_to_rad(float(spec.get("turn", 0.0)))
	flat.add_child(turn)
	var body: Node3D = (_world.actors[slots[str(spec.of)]].upper_body as Node3D).duplicate(0)
	body.transform = Transform3D.IDENTITY
	# What a call hangs on a pip (whistle/whistle_call.gd) is not its shape; what it wears is.
	for extra: Node in body.find_children("*", "", true, false):
		if extra.has_meta("hung"): extra.free()
	turn.add_child(body)
	var ink := Primitives.fresh_material(Color(str(spec.get("color", "000000"))))
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for piece: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		piece.material_override = ink
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## What a pip has at a "hold" of its own is on its body there, however that leans and hops, as what it wears is, and what rides on
## it goes and turns with it: `about` is where the held thing itself would be without it.
func _hold_at(node: Node3D, held: Dictionary, about: Vector3) -> void:
	var body: Transform3D = _world.global_transform.affine_inverse() * (_world.actors[slots[held.role]].upper_body as Node3D).global_transform
	var there := float(held["in"])
	var size := node.scale
	var turned := node.basis.orthonormalized()
	# The timeline has it turned the way the pip faces already.
	var turn := Basis.IDENTITY.slerp(body.basis.orthonormalized() * Basis(Vector3.UP, -EndingScene.looks(compiled, str(held.role), t)), there)
	node.position = about + (body * (held.hold as Vector3) - (held.hands as Vector3)) * there + turn * (node.position - about)
	node.basis = (turn * turned).scaled_local(size)

func _fade(id: String, alpha: float) -> void:
	if _materials.has(id): (_materials[id] as StandardMaterial3D).albedo_color.a = clampf(alpha, 0.0, 1.0)
	if _item_fades.has(id): (_item_fades[id] as RefCounted).set_alpha(alpha)

## Puts a prop that stays with a pip on it: at the spec's "on" from its feet, facing out of its back.
func _put_on(node: Node3D, spec: Dictionary) -> void:
	var pip: Node3D = _world.actors[slots[str(spec.stays)]]
	var body: Node3D = pip.upper_body
	# One "hung" a way is the pip's, not its body's: it goes where the pip goes and does not swing round as it turns.
	var hung := spec.has("hung")
	node.reparent(pip if hung else body, false)
	node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(spec.get("hung", 0.0))))) * _on_pip(spec)
	_print_on(node, spec, body)

## A print of ink takes the shape of the body it is on (kit/ink_circle.gd stamp()).
func _print_on(node: Node3D, spec: Dictionary, body: Node3D) -> void:
	var Ink: GDScript = LazyScripts.fetch("res://presentation/kit/ink_circle.gd")
	if str(spec.get("spec", {}).get("kind", "")) in Ink.PRINTS: Ink.stamp(node, body)

## Hands the built prop `id` to the pip that wears it: it moves with the body from here, and no step places it. One on a part of a
## character is a part of that character by its id, so an actor step's "parts" shows one that is not "shown".
func _wear(id: String, spec: Dictionary) -> void:
	var node: Node3D = _props[id]
	_props.erase(id)
	var at: Array = spec.get("at", [0, 0, 0])
	var lean: Array = spec.get("rot", [0, 0, 0])
	var turned := Basis.from_euler(Vector3(deg_to_rad(float(lean[0])), deg_to_rad(float(lean[1])), deg_to_rad(float(lean[2]))))
	var placed := Transform3D(turned, Vector3(float(at[0]), float(at[1]), float(at[2])))
	var wearer := str(spec.on)
	if slots.has(wearer): node.reparent(_world.actors[slots[wearer]].upper_body, false)
	else:
		# On a part of a character, "at" from its feet as it stands: it moves with that part from here.
		var character: Node3D = _placed[wearer]
		var part: Node3D = character.find_child(str(spec.part), true, false)
		node.reparent(part, false)
		placed = (character.global_transform.affine_inverse() * part.global_transform).affine_inverse() * placed
	node.transform = placed
	node.name = id
	node.visible = bool(spec.get("shown", true))
	_print_on(node, spec, _world.actors[slots[wearer]].upper_body if slots.has(wearer) else _placed[wearer])
	_worn.append(node)

## A floating prop's hull as `{footprint (x, z m), centre (its middle in the prop's own space)}`: a carried item's is its style's
## (kit/pieces/carried_item.gd FOOTPRINTS), a model's is its mesh's box (its origin may be a corner, never the middle). Empty for no mesh.
func _hull_of(node: Node3D, spec: Dictionary) -> Dictionary:
	if str(spec.shape) == "actor":
		# Its body is the named parts; a list among them is a limb, with a ring of its own (WaterlineFoam.afloat).
		var parts := HullOutline.meshes_of(node, spec.get("hull", []).filter(func(part: Variant) -> bool: return not part is Array))
		if parts.is_empty(): return {}
		var bounds: AABB = (parts[0][1] as Transform3D) * (parts[0][0] as Mesh).get_aabb()
		for entry: Array in parts: bounds = bounds.merge((entry[1] as Transform3D) * (entry[0] as Mesh).get_aabb())
		return {"footprint": Vector2(bounds.size.x, bounds.size.z) * 0.92, "centre": bounds.get_center()}
	if str(spec.shape) == "item":
		return {"footprint": CarriedItemKit.footprint(str(spec.style), CarriedItemKit.DEFAULT_HULL), "centre": Vector3.ZERO}
	var body_mesh := node as MeshInstance3D if node is MeshInstance3D else node.get_child(0) as MeshInstance3D
	if body_mesh == null: return {}
	var box := body_mesh.get_aabb()
	var middle := box.get_center()
	if body_mesh != node: middle = body_mesh.transform * middle
	return {"footprint": Vector2(box.size.x, box.size.z) * 0.92, "centre": middle}

## A floating prop's or character's hull has the shared waterline foam (kit/waterline_foam.gd) where it meets the water,
## made the first time it floats (a character is posed by then): along its real outline there, or of its "hull" parts alone.
func _float_foam(id: String, node: Node3D) -> RefCounted:
	var spec: Dictionary = compiled_specs[id]
	var hull := _hull_of(node, spec)
	if hull.is_empty(): return null
	_hull_water[id] = _water_of(id, spec)
	var centre: Vector3 = hull.centre
	var slice := (_surface_under(id, node) - node.position.y) / maxf(node.scale.y, 0.0001)
	var foam: RefCounted = WaterlineFoam.afloat(node, hull.footprint, 0.2, Vector2(centre.x, centre.z), slice, spec.get("hull", []))
	foam.show_cut(0, 0.0)
	_hull_foam[id] = foam
	return foam

## How far (m) the world's water may stand from where a floating thing's scene sits it, and still be the water it is on.
const SURFACE_SLACK := 0.2

## The water's surface under a floating thing (m): the level the world's water stands at there, so its foam lies on the
## water that is drawn; else (no water near) where its kind sits it (_water_of).
func _surface_under(id: String, node: Node3D) -> float:
	var sits := float(_hull_water[id])
	var waters: Variant = _world.get("waters")
	if waters != null:
		var body := str(waters.body_under(Vector2(node.position.x, node.position.z) * 100.0))
		if not body.is_empty() and waters.bodies.has(body):
			var level := float((waters.bodies[body] as Node3D).get_meta("shown", waters.rest_level(body)))
			if absf(level - sits) <= SURFACE_SLACK: return level
	return sits

## The surface a floating prop sits on (m), by the float rule (kit/floats.gd): its kind's draft up from where it rests once afloat, which
## is where the move in hand when it first floats ends (a prop afloat from the start: where it starts).
func _water_of(id: String, spec: Dictionary) -> float:
	var prop: Dictionary = compiled.props[id]
	var from := -1.0
	for change: Array in prop.afloats:
		if bool(change[1]):
			from = float(change[0])
			break
	var level: float = (prop.start as Vector3).y
	for move: Dictionary in prop.moves:
		if float(move.at) <= from and not move.has("follow"): level = (move.to as Vector3).y
	return level + float(Floats.kind(str(spec.floats)).draft)

## The hull's foam: only while the thing floats on the water (afloat) and no pip carries it, riding the surface however
## it bobs, moves, sinks or is scaled, from its final place this frame.
func _foam_at(id: String, node: Node3D, floating: bool, alpha: float) -> void:
	var foam: Variant = _hull_foam.get(id)
	if foam == null:
		if not floating: return
		foam = _float_foam(id, node)
		if foam == null: return
	var hull := foam as RefCounted
	if not floating:
		hull.show_cut(0, 0.0)
		return
	hull.set_clock(NAN if reduced_motion else t)
	hull.ride((_surface_under(id, node) - node.position.y) / maxf(node.scale.y, 0.0001), alpha)

## A floating prop (EndingScene "floats") sits on the water as its kind does: while afloat it bobs by its kind's heave (or the prop's
## own "bob") and tilts by its "tilt" degrees, from rest over FLOAT_EASE. Reduce motion holds it level.
func _float(node: Node3D, spec: Dictionary, age: float) -> void:
	var spec_kind := Floats.kind(str(spec.floats))
	var grown := smoothstep(0.0, 1.0, clampf(age / FLOAT_EASE, 0.0, 1.0)) if age >= 0.0 and not reduced_motion else 0.0
	var rate := float(spec_kind.rate) if float(spec_kind.rate) > 0.0 else 2.0
	var heave := sin(age * rate) * float(spec.get("bob", spec_kind.bob)) * grown
	var tilt := deg_to_rad(float(spec.get("tilt", 0.0))) * grown
	node.position.y += heave
	node.rotation.x = sin(age * rate * 0.8 + 1.3) * tilt
	node.rotation.z = sin(age * rate * 0.6) * tilt

func _standing(spec: Dictionary) -> Node3D:
	return standing(_world, spec)

## What a "placed" prop names in the level, null when it is not there. tests/test_film_props.gd asks it for every film.
static func standing(world: Node3D, spec: Dictionary) -> Node3D:
	if spec.has("node"): return world.find_child(str(spec.node), true, false) as Node3D
	if spec.has("talker"): return (world.get("talkers") as Dictionary).get(str(spec.talker)) if world.get("talkers") is Dictionary else null
	if spec.has("goal"): return world.goal_pieces[spec.goal].root.get_node_or_null("SetGoalModel") if (world.get("goal_pieces") as Dictionary).has(spec.goal) else null
	if spec.has("ball"): return world.call("ball_node", str(spec.ball)) if world.has_method("ball_node") else null
	var item: Node3D = world.call("item_node", str(spec.item)) if world.has_method("item_node") else null
	# A part of that item, looked for inside it: the sign on a goal stands a second one of the same model.
	if item == null or not spec.has("part"): return item
	return item.find_child(str(spec.part), true, false) as Node3D

## Moves it from where it stands: the way in the world's metres, turns and stretch about its own origin.
func _move_placed(id: String, prop: Dictionary) -> void:
	var node: Node3D = _placed[id]
	if not is_instance_valid(node): return
	var rest: Transform3D = node.get_meta(REST_META)
	var way: Vector3 = prop.position - (compiled.props[id].start as Vector3)
	var at := rest.origin + (node.get_parent() as Node3D).global_basis.inverse() * (_world.global_basis * way)
	var turned: Basis = prop.basis if prop.posed else Basis(Vector3.UP, float(prop.spin))
	if _turned.has(id) and not reduced_motion: turned = Basis(Vector3.UP, float(_turned[id]) * (1.0 - smoothstep(0.0, TURN_BACK, _turned_at))) * turned
	# In one go: a film's handle (kit/film_handle.gd) poses its whole piece at every change of where it is.
	node.transform = Transform3D(rest.basis * turned * Basis.from_scale((prop.stretch if prop.posed else Vector3.ONE) * float(prop.scale)), at)
	if not node.has_method("act"): return
	node.visible = bool(prop.shown) and float(prop.alpha) > 0.0
	if float(prop.alpha) < 1.0 and not _item_fades.has(id): _item_fades[id] = Fade.new(node)

## Where prop `id` is with a character's `hand` round it: wherever that arm is now, as its clip or its talk moves it.
func _at_hand(id: String, hand: Dictionary, stood: Vector3) -> Vector3:
	var held := EndingScene.in_hand(compiled, id, t)
	var holder: Variant = _placed.get(held.get("id", ""))
	if not is_instance_valid(holder): return stood
	var arm: Node3D = (holder as Node3D).find_child(str(hand.part), true, false)
	return stood.lerp(_world.to_local(arm.to_global(_spec_point(hand.at))), float(held.in)) if arm != null else stood

## Every character does what the timeline has it doing now (an act is told once, when it begins or ends).
func _act_all(now: Dictionary, immediate: bool) -> void:
	for id: String in _placed:
		var node: Node3D = _placed[id]
		if not is_instance_valid(node) or not node.has_method("act"): continue
		var prop: Dictionary = now.props[id]
		var act: Variant = prop.act
		var began := float(act.at) if act != null else -1.0
		if immediate or float(_acting.get(id, -1.0)) != began:
			_acting[id] = began
			if act != null: node.act(act.clips, float(act.until) - t, float(act.pace), t - float(act.at) if immediate else -1.0, float(act.get("speed", 0.0)))
			else:
				var does := str(compiled_specs[id].get("does", ""))
				node.act([] if does.is_empty() else [does], 0.0 if does.is_empty() else INF, 1.0, 0.0 if immediate else -1.0)
		if not (prop.parts as Dictionary).is_empty(): node.show_parts(prop.parts)

## A character the level doesn't have in this stage, for as long as the scene lasts. The world knows it by its name meanwhile, so
## it breathes with the others and a talk finds it.
func _bring_in(id: String, spec: Dictionary) -> void:
	var known: Variant = _world.get("talkers")
	var left: Variant = known.get(str(spec.character)) if known is Dictionary else null
	# The one this scene left there before.
	if left != null and left.get_meta(LEFT_META, "") == id:
		known.erase(str(spec.character))
		left.free()
	var node := Talker.new()
	_root.add_child(node)
	node.position = compiled.props[id].start
	node.setup(str(spec.character), float(compiled.props[id].stand_yaw))
	_note_rest(node)
	_placed[id] = node
	if known is Dictionary and not known.has(str(spec.character)):
		known[str(spec.character)] = node
		_brought[id] = str(spec.character)

## Puts back what the films of a talk left changed for as long as it lasted. `walk`: (pip's slot, where it goes home to) walks
## a pip there; without it each is sent straight back.
static func restore_talk_left(tree: SceneTree, walk: Callable = Callable()) -> void:
	let_go_still(tree)
	for world: Node in tree.get_nodes_in_group(PERCHED):
		var homes: Dictionary = world.get_meta(PERCHED)
		for slot: String in homes:
			if walk.is_valid(): walk.call(slot, homes[slot].at)
			else: world.actor_targets[slot] = homes[slot].at
			world.actors[slot].ground_shadow.visible = true
		world.remove_meta(PERCHED)
		world.remove_from_group(PERCHED)
	for node: Node3D in tree.get_nodes_in_group(TALK_LEFT):
		node.transform = node.get_meta(TALK_REST)
		node.remove_meta(TALK_REST)
		node.remove_from_group(TALK_LEFT)
	for node: Node in tree.get_nodes_in_group(TALK_MADE): node.queue_free()
	for node: Node in tree.get_nodes_in_group(Talker.MARCHING): node.end_march(not walk.is_valid())
	for node: Node in tree.get_nodes_in_group(Talker.RUNS_OFF): node.ran_off(not walk.is_valid())

## The sit pose's seat for a pip: the one it sits on now, in the world.
func _seat_of(role: String) -> Dictionary:
	var on: Dictionary = _seated.get(role, {})
	return {} if on.is_empty() else {"seat": _world.to_global(on.at), "seat_radius": on.radius}

## No shadow floats round a pip a film of this talk has left up on something; back down on the ground it has its own again.
func _shade(slot: String, homes: Dictionary) -> void:
	if homes.has(slot): _world.actors[slot].ground_shadow.visible = _world.actors[slot].position.y - (homes[slot].at as Vector3).y < 0.1

## Pips the film leaves somewhere, and characters it sends off.
func _leave_perched(sent: Dictionary) -> void:
	var homes: Dictionary = _world.get_meta(PERCHED, {})
	for role: String in _perch:
		var slot: String = slots[role]
		var actor: Node3D = _world.actors[slot]
		if not homes.has(slot): homes[slot] = {"at": _world.actor_targets[slot]}
		_world.actor_targets[slot] = actor.position
		homes[slot].rest = StringName(str(_perch[role])) if str(_perch[role]) != "" else SpiritIdle.REST
		homes[slot].on = _seated.get(role, {}) if str(_perch[role]) == "sit" else {}
	# Everybody a film of this talk has left somewhere rests as they were left, this one's or an earlier one's.
	for role: String in EndingScene.ROLES:
		if not homes.has(slots[role]): continue
		_shade(slots[role], homes)
		_seated[role] = homes[slots[role]].on
		_world.actors[slots[role]].set_pose(homes[slots[role]].rest, _seat_of(role), true)
	if not homes.is_empty():
		_world.set_meta(PERCHED, homes)
		_world.add_to_group(PERCHED)
	_send_off(_world, _data, compiled.origin_point, sent)

## Where a prop left on a pip sits, from its feet: at "on", facing out of its back, turned by its "rot" from there.
static func _on_pip(spec: Dictionary) -> Transform3D:
	var turn := _spec_point(spec.get("rot", [0, 0, 0]))
	return Transform3D(Basis(Vector3.UP, PI) * Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z))), _spec_point(spec.on))

## The scene is over: put back, or left as it is when it "stays".
func _leave_placed() -> void:
	for id: String in _placed:
		var node: Node3D = _placed[id]
		if not is_instance_valid(node): continue
		var stays: Variant = compiled_specs[id].get("stays", false)
		if str(stays) == "talk":
			if not node.has_meta(TALK_REST):
				node.set_meta(TALK_REST, node.get_meta(REST_META))
				node.add_to_group(TALK_LEFT)
		elif not bool(stays):
			node.transform = node.get_meta(REST_META)
			if node.has_method("act"): node.visible = true
		elif node.has_method("stand"):
			node.call("stand")
			# One left floating goes on bobbing in the world, which keeps its foam going from here.
			if _hull_foam.has(id): node.keep_foam(_hull_foam[id], (_surface_under(id, node) - node.position.y) / maxf(node.scale.y, 0.0001), t)
	for id: String in _props:
		var stays: Variant = compiled_specs[id].get("stays", false)
		if str(stays) == "false": continue
		if str(stays) == "talk": _props[id].add_to_group(TALK_MADE)
		# What is on a pip already goes along with it from here on.
		if str(stays) not in EndingScene.ROLES: _props[id].reparent(_world.terrain)
		_props[id].set_meta(LEFT_META, id)
	for id: String in _brought:
		if _world.talkers.get(_brought[id]) != _placed.get(id): continue
		if bool(compiled_specs[id].get("stays", false)):
			_placed[id].reparent(_world.terrain)
			_placed[id].set_meta(LEFT_META, id)
			_placed[id].rest(str(compiled_specs[id].get("does", "idle")), false)
		else: _world.talkers.erase(_brought[id])
	for node: Variant in _kept:
		if is_instance_valid(node): node.set_meta(REST_META, _kept[node])
	if _world.has_method("show_wrapped"): _world.show_wrapped()
	_kept.clear()
	_brought.clear()
	_placed.clear()
	_acting.clear()
	_turned.clear()
	_talk = ""
	_drawing = {}

## The real carried item's look (kit/pieces/carried_item.gd) as prop `id`.
func _build_item(id: String, spec: Dictionary) -> void:
	var piece: RefCounted = CarriedItemKit.build(str(spec.style), Vector3.ZERO, _root, {"id": id, "bare": bool(spec.get("bare", false))})
	var node: Node3D = piece.root
	node.name = id
	_pieces[id] = piece
	_carry_factors[id] = minf(piece.radius, piece.overhead()) / piece.radius if piece.radius > 0.0 else 1.0
	node.set_meta("ending_prop", id)
	# A scene's item moves through the air: no shadow stuck down under it.
	ContactShadows.set_off(node, true)
	var turn: Array = spec.get("rot", [0, 0, 0])
	node.rotation_degrees = Vector3(float(turn[0]), float(turn[1]), float(turn[2]))
	node.set_meta("yaw", node.rotation.y)
	_props[id] = node
	if _fades(id, spec): _item_fades[id] = Fade.new(node)

## One soft round sprite shared by every cloud: white, fading to nothing at its rim.
static var _soft: GradientTexture2D

static func _soft_texture() -> GradientTexture2D:
	if _soft == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = gradient
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 256
		_soft.height = 256
	return _soft

## A cloud prop (EndingScene: shape "cloud"): `count` soft puffs of the prop's
## radius, scattered over its spread by a fixed pattern (no randomness), each a
## little different in size, all facing the camera and sharing one material, so
## the whole cloud fades and grows as one prop.
func _cloud_prop(id: String, spec: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.set_meta("ending_prop", id)
	node.set_meta("yaw", 0.0)
	_root.add_child(node)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = _soft_texture()
	material.albedo_color = Color(str(spec.get("color", "ffffff")))
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	if float(spec.get("glow", 0.0)) > 0.0:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = material.albedo_color * float(spec.glow)
	_materials[id] = material
	var radius := float((spec.size as Array)[0])
	var spread: Array = spec.get("spread", [0, 0, 0])
	var count := int(spec.get("count", 1))
	for index in range(count):
		# A golden-angle scatter: even, never lined up, the same every time.
		var turn := float(index) * 2.399963
		var reach := sqrt((float(index) + 0.5) / float(count))
		var quad := QuadMesh.new()
		var puff := MeshInstance3D.new()
		puff.mesh = quad
		quad.size = Vector2.ONE * radius * 2.0 * (0.75 + 0.5 * fposmod(float(index) * 0.618034, 1.0))
		puff.material_override = material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.position = Vector3(cos(turn) * reach * float(spread[0]), (fposmod(float(index) * 0.381966, 1.0) * 2.0 - 1.0) * float(spread[1]), sin(turn) * reach * float(spread[2]))
		node.add_child(puff)
	return node

## A motes prop (EndingScene: shape "motes", kit/motes.gd): `count` camera-facing sprites on one shared material (so the prop's alpha is
## the whole gate), each placed every frame from the scene's clock alone.
func _motes_prop(id: String, spec: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.set_meta("ending_prop", id)
	node.set_meta("yaw", deg_to_rad(float((spec.get("rot", [0, 0, 0]) as Array)[1])))
	var prepared := Motes.prepare(spec)
	node.set_meta("motes", prepared)
	_root.add_child(node)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = _soft_texture()
	material.albedo_color = Color(str(spec.get("color", "ffffff")))
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	if float(spec.get("glow", 0.0)) > 0.0:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = material.albedo_color * float(spec.glow)
	_materials[id] = material
	var quad := QuadMesh.new()
	for index in range(int(prepared.count)):
		var sprite := MeshInstance3D.new()
		sprite.mesh = quad
		sprite.material_override = material
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(sprite)
	return node

## Every sprite of a motes prop where the clock puts it (a still moment of the loop under Reduce motion).
func _place_motes(node: Node3D, level: float) -> void:
	var prepared: Dictionary = node.get_meta("motes")
	var clock := MOTES_REST if reduced_motion else t + _talked
	var index := 0
	for sprite: Node3D in node.get_children():
		var mote := Motes.place(prepared, index, clock, level)
		sprite.position = mote.offset
		sprite.scale = Vector3.ONE * float(mote.size)
		sprite.visible = float(mote.size) > 0.001
		index += 1

## Takes away the prop `id` that this scene left before, in the level or on a pip.
func _drop_left(id: String) -> void:
	var homes: Array = [_world.terrain]
	for actor: Node3D in _world.actors.values(): homes.append(actor)
	for home: Node in homes:
		for left: Node in home.get_children() if home == _world.terrain else home.find_children("*", "Node3D", true, false):
			if is_instance_valid(left) and left.get_meta(LEFT_META, "") == id: left.free()

## A dressing prop (EndingScene: shape "kit"), built as a level builds it.
func _kit_prop(id: String, spec: Dictionary) -> Node3D:
	var holder := Node3D.new()
	holder.name = id
	holder.set_meta("ending_prop", id)
	_root.add_child(holder)
	LazyScripts.fetch("res://presentation/kit/props.gd").build(spec.spec, holder, 0.0, false)
	var turn: Array = spec.get("rot", [0, 0, 0])
	holder.rotation_degrees = Vector3(float(turn[0]), float(turn[1]), float(turn[2]))
	holder.set_meta("yaw", holder.rotation.y)
	if holder.get_child(0).has_meta("alive"): holder.set_meta("alive", holder.get_child(0).get_meta("alive"))
	if "pip_life" in _world: _world.pip_life.enliven(holder)
	if _fades(id, spec): _item_fades[id] = Fade.new(holder)
	return holder

## A model prop (EndingScene: shape "model"): the part as one painted mesh,
## a glowing one in a see-through copy of the palette look when it fades. Any other fades the shared way and is solid while
## it is whole, so its near side hides its far side.
func _model_prop(id: String, spec: Dictionary) -> Node3D:
	# The shared set of small props has colours of its own, a prop's go over them.
	var colors: Dictionary = StoryBits.COLORS.duplicate() if str(spec.model) == StoryBits.MODEL else {}
	for slot: String in spec.get("colors", {}): colors[slot] = Color(spec.colors[slot])
	# A plain container carries the prop (its place, turn and size), so its contact shadow can be marked on it.
	var holder := Node3D.new()
	holder.name = id
	holder.set_meta("ending_prop", id)
	_root.add_child(holder)
	var node := Models.moving(str(spec.model), str(spec.part), colors, holder, false)
	var glows := float(spec.get("glow", 0.0)) > 0.0
	if _fades(id, spec) and not glows: _item_fades[id] = Fade.new(holder)
	if glows:
		var material := (node.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		material.remove_meta(Primitives.SHARED_META)
		material.emission_enabled = true
		material.emission = Color(str(spec.get("glow_color", "ffffff")))
		material.emission_energy_multiplier = float(spec.glow)
		if _fades(id, spec):
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_materials[id] = material
		node.material_override = material
	var turn: Array = spec.get("rot", [0, 0, 0])
	holder.rotation_degrees = Vector3(float(turn[0]), float(turn[1]), float(turn[2]))
	holder.set_meta("yaw", holder.rotation.y)
	_ground_prop(holder, node, spec)
	if spec.has("voice"):
		var voice := VoiceBox.new()
		holder.add_child(voice)
		voice.setup(str(spec.voice), node, Vector3(spec.mouth[0], spec.mouth[1], spec.mouth[2]))
	return holder

## What a model prop gets where it meets what it stands on, by what it is (the same two looks as the level's pieces): a prop that
## stands on its own base casts the shared soft contact shadow (kit/contact_shadows.gd, a live one: it moves, scales and lifts off,
## fading as it rises); one standing on piles down into water has the shared waterline foam (kit/waterline_foam.gd) round each pile
## and no shadow (nothing under it to fall on). What rides a carried thing, glows or floats has neither here; what rides another model
## prop (a rocket's fins) is part of it standing there, so its own base casts too. A part that sits on its parent well above the ground
## (a tank's lid and valve) says "shadow": false.
func _ground_prop(holder: Node3D, mesh: MeshInstance3D, spec: Dictionary) -> void:
	var rides_carried := spec.has("ride") and str((compiled_specs.get(str(spec.ride), {}) as Dictionary).get("shape", "")) != "model"
	if rides_carried or spec.has("floats") or float(spec.get("glow", 0.0)) > 0.0 or not bool(spec.get("shadow", true)): return
	var low := mesh.get_aabb().position.y * float(spec.get("scale", 1.0))
	if low < -STILT_DEPTH:
		_pile_foam(holder, mesh, spec)
	elif low <= STAND_REACH:
		# A model resting on its own base a little over its origin (the rocket on its pad) stands there all the same.
		ContactShadows.mark(holder, true, low > ContactShadows.GROUND_REACH)
		var moves: Array = compiled.props[str(holder.get_meta("ending_prop"))].moves
		if moves.any(func(move: Dictionary) -> bool: return float(move.get("arc", 0.0)) > 0.0): ContactShadows.flies(holder)

## The shared foam round every pile of `mesh` standing in the water where the prop is put: the mesh cut at the water's level, one
## ring a pile (cut points within PILE_JOIN of each other are one pile), on the surface.
func _pile_foam(holder: Node3D, mesh: MeshInstance3D, spec: Dictionary) -> void:
	var waters: Variant = _world.get("waters")
	if waters == null: return
	var at: Array = spec.get("at", [0, 0, 0])
	var origin: Vector3 = compiled.get("origin_point", Vector3.ZERO)
	var body := str(waters.body_under(Vector2(origin.x + float(at[0]), origin.z + float(at[2])) * 100.0))
	if body.is_empty(): return
	var level := (float(waters.rest_level(body)) - origin.y - float(at[1])) / float(spec.get("scale", 1.0))
	var rings := _waterline_cuts(mesh.mesh, level)
	if rings.is_empty(): return
	var foam: RefCounted = WaterlineFoam.build(holder, "Waterline")
	for box: Rect2 in rings:
		foam.ring(Vector3(box.get_center().x, level + WaterlineFoam.FOAM_LIFT, box.get_center().y), box.size + Vector2.ONE * PILE_RIM, 1.0, 1.0)
	foam.commit()

## The boxes (x, z of the mesh's space) where its triangles cross height `level`, the crossings of one standing thing together.
static func _waterline_cuts(mesh: Mesh, level: float) -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty(): index = PackedInt32Array(range(verts.size()))
		for tri in range(0, index.size() - 2, 3):
			for edge in range(3):
				var a := verts[index[tri + edge]]
				var b := verts[index[tri + (edge + 1) % 3]]
				if (a.y - level) * (b.y - level) >= 0.0: continue
				var cut := a.lerp(b, (level - a.y) / (b.y - a.y))
				var point := Vector2(cut.x, cut.z)
				var joined := -1
				for found in range(boxes.size() - 1, -1, -1):
					if not boxes[found].grow(PILE_JOIN).has_point(point): continue
					if joined < 0:
						boxes[found] = boxes[found].expand(point)
						joined = found
					else:
						boxes[joined] = boxes[joined].merge(boxes[found])
						boxes.remove_at(found)
				if joined < 0: boxes.append(Rect2(point, Vector2.ZERO))
	return boxes

## A rope from its top (a point, or a place on a prop that takes it along) to a tie on another prop (EndingScene "rope"): a
## little tube through points that sag while the rope is longer than the gap
## and are straight when it is not; after the scene's mark named by "twang"
## it hums for a moment while taut. Rebuilt every frame (a few dozen faces).
func _draw_rope(node: MeshInstance3D, spec: Dictionary, now: Dictionary) -> void:
	var origin: Vector3 = compiled.get("origin_point", Vector3.ZERO)
	var from := _spec_point(spec.get("hangs", [0, 0, 0]))
	if spec.from is not String: from = _spec_point(spec.from) + origin
	elif _placed.has(spec.from): from = _world.to_local((_placed[spec.from] as Node3D).to_global(from))
	else: from = (_props[spec.from] as Node3D).transform * from
	var raft: Node3D = _props.get(str(spec.to))
	var tie := _spec_point(spec.get("tie", [0, 0, 0]))
	var to: Vector3 = raft.position + Basis(Vector3.UP, raft.rotation.y) * tie
	var length := float(spec.length)
	var gap := from.distance_to(to)
	var sag := 0.0 if gap >= length else minf(0.9, 0.5 * sqrt(length * length - gap * gap))
	var hum := 0.0
	var mark := str(spec.get("twang", ""))
	if sag == 0.0 and not mark.is_empty() and compiled.marks.has(mark) and not reduced_motion:
		var age := t - float(compiled.marks[mark])
		if age >= 0.0 and age < 1.2: hum = 0.16 * exp(-3.2 * age) * sin(age * 34.0)
	var points := PackedVector3Array()
	for index in range(ROPE_STEPS + 1):
		var u := float(index) / ROPE_STEPS
		var line := from.lerp(to, u)
		points.append(line + Vector3.DOWN * (sag * 4.0 * u * (1.0 - u)) + Vector3.UP * (hum * sin(PI * u)))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for index in range(points.size()):
		var ahead: Vector3 = points[mini(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]
		var along := ahead.normalized() if ahead.length() > 0.0001 else Vector3.RIGHT
		var side := along.cross(Vector3.UP)
		if side.length() < 0.01: side = along.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(along).normalized()
		var ring: Array = []
		for corner in range(ROPE_SIDES):
			var angle := TAU * corner / ROPE_SIDES
			ring.append(points[index] + (side * cos(angle) + up * sin(angle)) * ROPE_RADIUS)
		rings.append(ring)
	for index in range(rings.size() - 1):
		for corner in range(ROPE_SIDES):
			var next := (corner + 1) % ROPE_SIDES
			var a: Vector3 = rings[index][corner]
			var b: Vector3 = rings[index][next]
			var c: Vector3 = rings[index + 1][corner]
			var d: Vector3 = rings[index + 1][next]
			for vertex: Vector3 in [a, c, b, b, c, d]:
				tool.add_vertex(vertex)
	tool.generate_normals()
	node.mesh = tool.commit()
	node.position = Vector3.ZERO
	node.rotation = Vector3.ZERO

static func _spec_point(value: Variant) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

## Whether prop `id` ever draws see-through. Only then does it take a
## see-through look (the alpha pass, drawn over the water); a solid prop stays
## opaque, so the water tints what stands under it as it does in the level. A
## restore branch gives every prop a segment that holds its alpha, so a segment
## counts only when it leaves whole.
func _fades(id: String, spec: Dictionary) -> bool:
	if float(spec.get("alpha", 1.0)) < 1.0 or str(spec.shape) in ["cloud", "motes"]: return true
	return (compiled.props[id].alphas as Array).any(func(segment: Dictionary) -> bool: return not is_equal_approx(float(segment.to), 1.0))

func _build_layer(overlay: Control) -> void:
	_layer = Control.new()
	_layer.name = "EndingScene"
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(_layer)
	overlay.visible = true
	# Under the caption: the colour wash, then the bars over it.
	_tint = ColorRect.new()
	_tint.name = "Tint"
	_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.visible = false
	_layer.add_child(_tint)
	SafeArea.bleed(_tint)
	# The bars sit in a host bled to the whole visible screen (the layer sits inside the safe inset, so bars anchored to it stop short
	# of a camera cutout); they stay anchored to the host.
	var bar_host := Control.new()
	bar_host.name = "Bars"
	bar_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(bar_host)
	SafeArea.bleed(bar_host)
	for edge: String in ["Top", "Bottom"]:
		var bar := ColorRect.new()
		bar.name = edge + "Bar"
		bar.color = BAR_COLOR
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_left = 0.0
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if edge == "Top" else 1.0
		bar.anchor_bottom = 0.0 if edge == "Top" else 1.0
		bar.visible = false
		bar_host.add_child(bar)
		_bars.append(bar)
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -120.0
	_caption.offset_bottom = -48.0
	_caption.add_theme_font_size_override("font_size", 44)
	if caption_font != null: _caption.add_theme_font_override("font", caption_font)
	_caption.add_theme_color_override("font_color", ControlTheme.CREAM)
	_caption.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.12, 0.85))
	_caption.add_theme_constant_override("outline_size", 10)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.visible = false
	_layer.add_child(_caption)
	_build_prompt(_layer)
	if skippable:
		_skip_button = TalkCorner.skip(skip)
		_skip_button.name = "Skip"
		_skip_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		_skip_button.mouse_filter = Control.MOUSE_FILTER_STOP
		_skip_button.tooltip_text = "Skip the ending."
		TalkCorner.stand(_layer, null, _skip_button)

## The Jump card: the shared "jump" action (action_buttons.gd) grown into one big card low in the safe area, breathing as
## the fast-forward badge does. The button is the tap target; the icon, the shadow rim and the two lines of text sit inside it.
func _build_prompt(overlay_layer: Control) -> void:
	_jump = Actions.create("jump", answer)
	_jump.name = "Jump"
	_jump.visible = false
	_jump.mouse_filter = Control.MOUSE_FILTER_STOP
	_jump.text = ""
	_jump.icon = null
	var states := {"normal": PROMPT_FILL, "hover": PROMPT_FILL_HOVER, "pressed": PROMPT_FILL_PRESSED, "hover_pressed": PROMPT_FILL_PRESSED, "disabled": PROMPT_FILL}
	for state: String in states:
		var style := ControlTheme.rounded(states[state], PROMPT_RADIUS, UiTokens.SECONDARY_BORDER)
		style.set_border_width_all(2)
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
		style.shadow_size = 6
		style.shadow_offset = Vector2(0.0, 3.0)
		_jump.add_theme_stylebox_override(state, style)
	_jump.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.size = Vector2.ONE * PROMPT_ICON
	_ring.draw.connect(_paint_ring)
	_jump.add_child(_ring)
	var title := Label.new()
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.text = Actions.DEFINITIONS.jump.label
	title.add_theme_font_override("font", _weighted(PROMPT_TITLE, PROMPT_TITLE_WEIGHT))
	title.add_theme_font_size_override("font_size", PROMPT_FONT)
	title.add_theme_color_override("font_color", ControlTheme.CREAM)
	_jump.add_child(title)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.clip_text = true  # its size is set by hand from the measured lines, so the wrap never asks for more
	_hint.add_theme_font_override("font", _weighted(PROMPT_BODY, PROMPT_BODY_WEIGHT))
	_hint.add_theme_font_size_override("font_size", PROMPT_HINT_FONT)
	_hint.add_theme_color_override("font_color", UiTokens.HINT)
	_jump.add_child(_hint)
	overlay_layer.add_child(_jump)

## The game's variable fonts at the board's weights (the file's default weight is the light one).
func _weighted(base: Font, weight: float) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = base
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return font

func _show_prompt(shown: bool) -> void:
	if is_instance_valid(_jump): _jump.visible = shown
	if shown: _draw_prompt()

## Puts the card at the safe area's bottom, centred (above the Skip button where a wide card would reach it; by position from the top left, never by anchors, which a later layout would undo), sizes it
## to its text (the hint wraps to the room left, so it never spills), pops it in, breathes it, and drains the shadow's rim.
func _draw_prompt() -> void:
	if not is_instance_valid(_jump) or _hold.is_empty(): return
	var view := _world.get_viewport()
	var safe := SafeArea.rect(view)
	var title: Label = _jump.get_node("Title")
	var title_size := title.get_minimum_size()
	var hint_font := _hint.get_theme_font("font")
	_hint.text = _jump.tooltip_text
	var hint_line := hint_font.get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, PROMPT_HINT_FONT).x
	var chrome := PROMPT_PAD.x + PROMPT_PAD.z + PROMPT_ICON + PROMPT_GAP
	var room := maxf(safe.size.x * PROMPT_MAX_WIDTH - chrome, title_size.x)
	var text_width := ceilf(clampf(maxf(hint_line, title_size.x), title_size.x, room))
	var hint_height := hint_font.get_multiline_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, text_width, PROMPT_HINT_FONT).y
	_hint.size = Vector2(text_width, hint_height)
	var column := title_size.y + hint_height
	var height := maxf(PROMPT_ICON, column) + PROMPT_PAD.y + PROMPT_PAD.w
	_jump.size = Vector2(chrome + text_width, height)
	_jump.pivot_offset = _jump.size * 0.5
	var bottom := safe.end.y - PROMPT_MARGIN
	_jump.position = _layer_point(Vector2(safe.get_center().x, bottom - height * 0.5)) - _jump.size * 0.5
	# The icon sits centred on the left, the two lines centred beside it.
	_ring.position = Vector2(PROMPT_PAD.x, (height - PROMPT_ICON) * 0.5)
	var text_left := PROMPT_PAD.x + PROMPT_ICON + PROMPT_GAP
	title.position = Vector2(text_left, (height - column) * 0.5)
	_hint.position = Vector2(text_left, (height - column) * 0.5 + title_size.y)
	var pop := Motion.ease("back", clampf(_waited / PROMPT_IN, 0.0, 1.0))
	var breath := 1.0 if reduced_motion else 1.0 + (FastForwardBadge.PULSE_SCALE - 1.0) * 0.5 * (1.0 - cos(TAU * _waited / FastForwardBadge.PULSE))
	_jump.scale = Vector2.ONE * lerpf(0.4, 1.0, pop) * breath
	_ring.queue_redraw()

## The icon and its timer: the hopping pip, over a flat ground shadow whose rim drains from the left, clockwise, as the window
## runs out. Everything is drawn in the icon's own 96 wide art space, so the shadow lines up with the pip however big the icon is.
func _paint_ring() -> void:
	var window := float(_hold.get("window", 1.0)) if not _hold.is_empty() else 1.0
	var left := clampf(1.0 - _waited / window, 0.0, 1.0)
	var art := _ring.size.x / PROMPT_ART
	var rim: PackedVector2Array = []
	for step in 97:
		var angle := PI + TAU * float(step) / 96.0
		rim.append((SHADOW_AT + Vector2(cos(angle), sin(angle)) * SHADOW_RADII) * art)
	_ring.draw_colored_polygon(rim.slice(0, 96), SHADOW_FILL)
	_ring.draw_polyline(rim, Color(ControlTheme.CREAM, 0.24), SHADOW_RIM * art, true)
	_ring.draw_texture_rect(Actions.ICONS.jump, Rect2(Vector2.ZERO, _ring.size), false)
	if left <= 0.0: return
	var shown := _along(rim, left)
	if shown.size() > 1: _ring.draw_polyline(shown, ControlTheme.CREAM, SHADOW_RIM * art, true)

## The first `fraction` of a path by its length (so the rim drains evenly, not faster at the ends of the squashed ellipse).
func _along(path: PackedVector2Array, fraction: float) -> PackedVector2Array:
	var want := 0.0
	for i in range(1, path.size()): want += path[i].distance_to(path[i - 1])
	want *= fraction
	var out: PackedVector2Array = [path[0]]
	for i in range(1, path.size()):
		var seg := path[i].distance_to(path[i - 1])
		if seg >= want:
			out.append(path[i - 1].lerp(path[i], want / maxf(seg, 0.0001)))
			break
		out.append(path[i])
		want -= seg
	return out

## A viewport point in the scene layer's own space. The layer sits inside the safe inset (a cutout side moves its origin), so a point from
## SafeArea.rect is never read against the visible rect's corner.
func _layer_point(point: Vector2) -> Vector2:
	return _layer.get_global_transform().affine_inverse() * point

## The picture between the bars, in the screen's own points: what is said over a scene stays in it.
func between_bars() -> Rect2:
	var whole := _layer.get_global_rect()
	return whole.intersection(Rect2(whole.position.x, _bars[0].get_global_rect().end.y, whole.size.x, _bars[1].get_global_rect().position.y - _bars[0].get_global_rect().end.y))

## Whether what the scene plays in the place of the level's own item is gone at its end: then so is the item, for the story's talk after.
func _lost_its_item() -> bool:
	if _holds.is_empty() or not _world.has_method("lose_item"): return false
	for id: String in _props:
		if str(compiled_specs.get(id, {}).get("shape", "")) == "item" and is_instance_valid(_props[id]) and not (_props[id] as Node3D).visible: return true
	return false

func _end(watched: bool, tell: bool = true) -> void:
	playing = false
	for role: String in EndingScene.ROLES:
		var actor: Node3D = _world.actors.get(slots[role])
		if not is_instance_valid(actor): continue
		actor.visible = true
		actor.end_ride()
		actor.hop_lift = 0.0
		actor.hop_crouch = 0.0
		actor.set_hurrah(-1.0)
		actor.set_lick(-1.0)
		actor.set_expression(SpiritLook.NORMAL, true)
		actor.set_pose(SpiritIdle.REST, {}, true)
	for fade: RefCounted in _actor_fades.values(): fade.restore()
	_actor_fades.clear()
	# The bridges the scene pulled taut go back as the world had them (its snapshot is presented again after).
	for id: String in _pulled:
		var deck: Variant = (_pulled[id] as RefCounted).get("deck")
		if is_instance_valid(deck): (_pulled[id] as RefCounted).call("set_open", bool(_pulled_was[id]), true)
	_pulled.clear()
	_pulled_was.clear()
	var camera: Camera3D = _world.get("camera")
	var ended := TalkCamera.of_ortho(camera) if is_instance_valid(camera) else {}
	if not _film and watched: _world.set_meta(TalkCamera.FROM_META, {"frame": Engine.get_process_frames(), "view": ended})
	if _keeps and watched: _stay_here()
	if is_instance_valid(camera) and _held.has("camera"):
		var kept: Dictionary = _held.camera
		camera.projection = kept.projection
		camera.transform = kept.transform
		camera.size = kept.size
		camera.h_offset = kept.h_offset
		camera.v_offset = kept.v_offset
		camera.keep_aspect = kept.keep_aspect
	_give_lens(ended)
	_glide = 0.0
	var exploration: Node = _world.get("camera_exploration")
	if is_instance_valid(exploration) and _held.has("manual"): exploration.manual = _held.manual
	if _world.has_method("set_fog_clear"): _world.set_fog_clear(0.0)
	if _world.has_method("set_close_up"): _world.set_close_up(false)
	_world.set_process(bool(_held.get("processing", true)))
	if _world.has_method("set_ending_quiet"): _world.call("set_ending_quiet", false)
	Badges.bring_back(_badges)
	for item: Node3D in _hidden_items:
		# One whose double stays behind leaves its place to it.
		if is_instance_valid(item): item.visible = str(compiled_specs.get(str(item.get_meta("dressing_spec", {}).get("stands_for", "")), {}).get("stays", false)) != "true"
	_hidden_items.clear()
	if watched and not _film and Index.story_on() and _lost_its_item(): _world.lose_item(_holds)
	for node: Node3D in _struck:
		if is_instance_valid(node): node.position = _struck[node]
	_struck.clear()
	for fade: RefCounted in _item_fades.values(): fade.restore()
	_item_fades.clear()
	var sent := {}
	for id: String in _data.get("walks", {}).keys() + _data.get("runs_off", {}).keys(): sent[id] = _placed.get(id)
	_leave_placed()
	_leave_perched(sent)
	if is_instance_valid(_root): _root.queue_free()
	for node: Node3D in _worn:
		if is_instance_valid(node): node.queue_free()
	_worn.clear()
	if is_instance_valid(_layer): _layer.queue_free()
	_props.clear()
	_hull_water.clear()
	_hull_foam.clear()
	_bursts.clear()
	_pieces.clear()
	_carry_factors.clear()
	_ropes.clear()
	_hold = {}
	_released.clear()
	_materials.clear()
	_held.clear()
	_faces.clear()
	if tell: finished.emit(watched)
