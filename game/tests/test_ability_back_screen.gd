extends "res://tests/ability_witness.gd"
## The Squirter, the Fishing rod and the Yo-yo on the screen (presentation/ability_turn.gd): a tap that
## is turned down says why in the one toast, a room whose other app can't play the ability plays without
## it and says so once, a catch shows in the shared hurrah (spirit_visual.gd play_hurrah), the events
## have a cue, and a catch shows what it sells for over the live pip, once, up to the limits (services/fish_pay.gd).
const Spirit = preload("res://presentation/spirit_visual.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SoundMap = preload("res://services/chapter_sound_map.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const FishPay = preload("res://services/fish_pay.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")
const FishingCast = preload("res://presentation/kit/fishing_cast.gd")
const OpenEdge = preload("res://presentation/kit/open_edge.gd")
const SquirtShot = preload("res://presentation/kit/squirt_shot.gd")
const AbilityTurn = preload("res://presentation/ability_turn.gd")
const Outfit = preload("res://services/outfit.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

func _suite() -> String:
	return "backscreen"

func _backscreen() -> void:
	_every_id_has_words()
	_refused_taps()
	_edges()
	_waiting_room()
	_room_set()
	_catch_held_up()
	_tool_in_use()
	_shots()
	_cues()
	_sold()

func _stub(source: String) -> Node:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script.new()

func _screen(sim: RefCounted) -> Node:
	var app := Preview.new()
	app.sim = sim
	app.running = true
	app.mode = "play"
	app.controls = _stub("extends CanvasLayer\nvar throw_aim: Control\nfunc hint_item(_reduced: bool) -> void: pass\n")
	app.soundscape = _stub("extends Node\nvar cues := []\nfunc play_fixed_cue(key: String, _variant: int = 0, _lift: int = 0) -> void: cues.append(key)\n")
	return app

## A world with the pips of `sim` standing in it, and the land and the water (its face, NAN for none) a line is kept off or goes into.
func _place(app: Node, grounds: Array = [], solids: Array = [], face: float = NAN) -> void:
	app.world = _stub("extends Node3D\nvar actors := {}\nvar blocks := {}\nvar face := NAN\nfunc line_blocks() -> Dictionary: return blocks.duplicate()\nfunc water_face(_at: Vector3) -> float: return face\nfunc throw_path_points(path: Dictionary) -> Dictionary:\n\tvar at: Dictionary = path.points[0]\n\tassert(at.has_all([\"holder\", \"spot\", \"surface_id\"]))\n\treturn {\"points\": PackedVector3Array([Vector3(at.x, at.height, at.z) / 100.0])}\n")
	app.world.blocks = {"grounds": grounds, "solids": solids, "water": not is_nan(face)}
	app.world.face = face
	root.add_child(app.world)
	for slot: String in ["p0", "p1"]:
		var at: Dictionary = app.sim._players[slot]
		app.world.actors[slot] = Spirit.new()
		app.world.add_child(app.world.actors[slot])
		app.world.actors[slot].position = Vector3(at.x, at.height, at.z) / 100.0

func _said(app: Node) -> String:
	var toast: Variant = app.get("_toast_line")
	return str((toast as Node).get("_current").get("text", "")) if toast is Node and is_instance_valid(toast) else ""

func _close(app: Node) -> void:
	for each: Variant in [app.controls, app.soundscape, app.world]:
		if is_instance_valid(each): (each as Node).free()
	app.free()

func _every_id_has_words() -> void:
	for id: String in Catalog.ids():
		_check(PlayerCopy.ABILITY_NAMES.has(id) and Catalog.automatic(id) == PlayerCopy.ABILITY_AUTOMATIC.has(id), "%s has its name, and its words if it works by itself" % id)
		var pack := AbilityBack.make(id, 3)
		_check(not pack.is_empty(), "%s has a pack to wear" % id)
		if not pack.is_empty(): (pack.holder as Node).free()
	_check(Abilities.catches().size() == 8 and FishingCast.CATCH_LOOKS.size() == 8, "Eight things to catch")
	for index in range(Abilities.catches().size()):
		var thing := FishingCast.catch_model(index)
		var drawn := thing.get_child(0) as MeshInstance3D
		_check(FishingCast.CATCH_LOOKS.has(thing.name) and drawn.mesh.get_surface_count() == 1 and Primitives.bounds(thing).size.length() > 0.1 and not str(Abilities.catches()[index].said).is_empty(), "%s has its words, its look and its model" % thing.name)
		thing.free()

## Each reason a tap is turned down, tapped: one toast and the locked cue, and no use queued.
func _refused_taps() -> void:
	var cases := [
		[Catalog.YOYO, false, false, PlayerCopy.ABILITY_AUTOMATIC.yoyo],
		[Catalog.LIFESAVER, false, false, PlayerCopy.ABILITY_AUTOMATIC.lifesaver],
		[Catalog.THROW, false, false, PlayerCopy.ABILITY_NEEDS_ITEM],
		[Catalog.FISHING_ROD, true, false, PlayerCopy.ABILITY_HANDS_FULL],
		[Catalog.FISHING_ROD, false, true, PlayerCopy.ABILITY_RESTING % "Fishing rod"],
		[Catalog.SWAP, false, true, PlayerCopy.ABILITY_ARMED],
	]
	for line: Array in cases:
		var sim := _sim(level)
		_wear(sim, str(line[0]))
		if line[1]: _fetch(sim)
		if line[2]: _check(_use(sim), "%s is used once" % line[0])
		var app := _screen(sim)
		app.ability_turn.request_ability()
		_check(_said(app) == line[3] and app.soundscape.cues == ["control_locked"] and app.ability_turn.ability_press == null, "%s tapped says \"%s\" (%s)" % [line[0], line[3], _said(app)])
		_close(app)
	var wide := level.duplicate(true)
	wide.islands[0].rect_cm = [-700, -400, -100, 118]
	wide.starts.p0.position_cm = [-400, -140]
	var inland := _sim(wide)
	_wear(inland, Catalog.FISHING_ROD)
	var app := _screen(inland)
	app.ability_turn.request_ability()
	_check(_said(app) == PlayerCopy.ABILITY_NO_EDGE, "With no edge near, the rod says so (%s)" % _said(app))
	_close(app)
	var ready := _sim(level)
	_wear(ready, Catalog.FISHING_ROD)
	app = _screen(ready)
	_place(app, [{"rect": Rect2(-20.0, -20.0, 40.0, 40.0), "top": 2.0}])
	app.ability_turn.request_ability()
	_check(_said(app) == PlayerCopy.ABILITY_NO_EDGE and app.ability_turn.ability_press == null, "Nor where the land is drawn on past the floor's edge (%s)" % _said(app))
	_close(app)
	app = _screen(ready)
	_place(app)
	app.ability_turn.request_ability()
	_check(_said(app).is_empty() and app.ability_turn.ability_press == [], "At an edge the tap queues the cast and says nothing")
	_close(app)

## Where a line goes in (kit/open_edge.gd): past the drawn land, the way the pip looks first, never through what stands there, and
## away from the camera only into water.
func _edges() -> void:
	var land := [{"rect": Rect2(-3.0, -3.0, 4.0, 4.0), "top": 0.0}]
	var app := _screen(_sim(level))
	_place(app, land)
	var line := func(yaw: float, feet: Vector3 = Vector3.ZERO) -> Vector3: return OpenEdge.line(app.world, feet, yaw)
	var right: Vector3 = line.call(PI / 2.0)
	_check(right.x > 1.0 + OpenEdge.CLEAR - 0.01 and is_zero_approx(right.z) and is_equal_approx(right.y, -OpenEdge.LOW), "It goes in past the edge the pip looks at, a little under its feet (%s)" % right)
	_check((line.call(0.0) as Vector3).z > 1.1, "or the other one")
	_check(line.call(0.0, Vector3(-1.0, 0.0, -1.0)) == Vector3.INF, "In the middle of the land it goes in nowhere")
	_check(line.call(PI, Vector3(-1.0, 0.0, -2.8)) == Vector3.INF, "Nor behind, where a level's wall or backdrop is")
	app.world.face = -0.5
	app.world.blocks.water = true
	var behind: Vector3 = line.call(PI, Vector3(-1.0, 0.0, -2.8))
	_check(behind.z < -3.1 and is_equal_approx(behind.y, -0.5), "but into water it does, and floats on its face (%s)" % behind)
	app.world.face = NAN
	_check(line.call(0.0) == Vector3.INF, "A level with water takes a line nowhere dry")
	app.world.blocks = {"grounds": land, "solids": [{"rect": Rect2(0.8, -3.0, 0.2, 6.0), "low": 0.0, "high": 0.6}], "water": false}
	_check(is_zero_approx((line.call(PI / 2.0) as Vector3).x), "A hedge at the edge turns it to the next way")
	_close(app)

## A room both apps don't read plays without the second set; the first set always plays.
func _waiting_room() -> void:
	var sim := _sim(level)
	_check(sim.ability_set == Catalog.BACK_ITEMS_SET, "Solo plays every ability")
	var app := _screen(sim)
	_check(not app.ability_turn.held_out({"id": Catalog.YOYO, "level": 1}), "So none is held out")
	sim.ability_set = Catalog.FIRST_SET
	for id: String in Catalog.ids():
		_check(app.ability_turn.held_out({"id": id, "level": 1}) == (id in Catalog.BACK_ITEMS), "%s in a room with an older app" % id)
	_check(not app.ability_turn.held_out(null) and not app.ability_turn.held_out({}), "Nothing worn is nothing held out")
	# Record says why: no friend is here yet, then that the friend's app is older; each once.
	app.journey = _stub_room()
	app.online_session = app.journey
	AbilityEquip.use_source(func() -> Dictionary: return {"id": Catalog.YOYO, "level": 1})
	app.ability_turn.note_ability_change()
	_check(app.ability_turn._held_out_said == PlayerCopy.ABILITY_NO_FRIEND_YET and _said(app) == PlayerCopy.ABILITY_NO_FRIEND_YET % "Yo-yo", "Alone in the room it waits for a friend (%s)" % _said(app))
	app.journey.guest = "GGGGGGGGGGGGGGGGGGGGGG"
	app.ability_turn.note_ability_change()
	_check(app.ability_turn._held_out_said == PlayerCopy.ABILITY_ROOM_TOO_OLD, "With a friend on an older app it says that")
	sim.ability_set = Catalog.BACK_ITEMS_SET
	_check(app.ability_turn.kept_ability_id() == Catalog.YOYO, "Once both read it, the level plays with it")
	AbilityEquip.use_source(Callable())
	_close(app)

func _stub_room() -> RefCounted:
	return _stub_ref("extends RefCounted\nvar guest: Variant = null\nfunc snapshot() -> Dictionary: return {\"room_id\": \"r\", \"guest_id\": guest}\nfunc chapter_complete() -> bool: return false\nfunc chapter_pairs() -> Array: return []\nfunc prior_recording() -> Dictionary: return {}\nfunc draft() -> Dictionary: return {}\n")

func _stub_ref(source: String) -> RefCounted:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script.new()

## What the room says beside a reply is the set its next turn plays with, whatever the server's flags say: only a build that
## reads the set asks, so a room that plays them keeps going after the flag turns off.
func _room_set() -> void:
	var none := func(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> Dictionary: return {}
	var room := Coordinator.new(none, none, none, none)
	_check(room._ability_set == Catalog.FIRST_SET, "A room starts with the first set")
	room.note_first_read({"ok": true})
	_check(room._ability_set == Catalog.FIRST_SET, "A room that says nothing keeps the first set")
	room.note_first_read({"ok": true, "ability_set": 2.0})
	_check(room._ability_set == Catalog.BACK_ITEMS_SET, "A room both apps read plays them all")
	# The room keeps the word: a turn started after a restart, before the first read, still has it.
	var disk := {}
	var load_store := func(scope: String) -> Dictionary: return {"ok": true, "found": disk.has(scope), "value": disk.get(scope)}
	var save_store := func(scope: String, value: Dictionary) -> Dictionary:
		disk[scope] = value.duplicate(true)
		return {"ok": true}
	var owner := func() -> Dictionary: return {"ready": true, "player_id": "P".repeat(22), "epoch": 1}
	var kept := Coordinator.new(none, load_store, save_store, owner)
	_check(kept.bind_room("R".repeat(22)), "A new room binds")
	kept.note_first_read({"ok": true, "ability_set": 2.0})
	var restarted := Coordinator.new(none, load_store, save_store, owner)
	_check(restarted.bind_room("R".repeat(22)) and restarted._ability_set == Catalog.BACK_ITEMS_SET, "A restart still plays them all")
	_check(restarted.bind_room("S".repeat(22)) and restarted._ability_set == Catalog.FIRST_SET, "Another room starts with the first set")

## While it is used, a pack's "tool" part is off the back and in front of the pip towards the thing, clear of its head, its far end
## the end that points there; the rest stays on, a rod's line and float leave it, and then all is back where it was.
func _tool_in_use() -> void:
	var app := _screen(_sim(level))
	app.world = _stub("extends Node3D\nvar actors := {}\n")
	root.add_child(app.world)
	app.mode = "watch"  # No aim to read: a replay shows the tool alike.
	var pip: Node3D = Spirit.new()
	app.world.add_child(pip)
	app.world.actors["p0"] = pip
	for id: String in Catalog.BACK_ITEMS:
		for at_level in range(1, Catalog.MAX_LEVEL + 1):
			var back := Outfit.back_of(id, at_level)
			pip.wear({Outfit.BACK: back})
			var pack: Node3D = pip.upper_body.get_node(AbilityBack.NODE_NAME)
			var tool := pack.get_node_or_null(AbilityBack.TOOL) as MeshInstance3D
			if tool == null:
				_check(back == "squirter:1", "%s has a part to use" % back)
				continue
			var rest := tool.transform
			for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(-1.0, 0.0, -1.0).normalized()]:
				AbilityBack.use(pip, true, way)
				var near := INF
				for corner in tool.mesh.get_faces(): near = minf(near, way.dot(tool.global_transform * corner))
				_check(near > 0.34 and near < 0.4, "%s floats just in front towards %s (%.2f m out)" % [back, way, near])
				var tip := AbilityBack.tip(pip, way)
				_check(way.dot(tip) >= near and absf(tip.dot(way.cross(Vector3.UP))) < 0.25 and Vector2(tip.x, tip.z).length() > 0.36, "%s points at it (%s)" % [back, tip])
			var line := pack.get_node_or_null("line") as Node3D
			_check((line != null) == (id == Catalog.FISHING_ROD) and (line == null or not line.visible and not (pack.get_node(AbilityBack.FLOAT) as Node3D).visible), "%s: what is in the water is off the pack" % back)
			_check((pack.get_node("straps") as Node3D).visible, "%s: the straps stay on" % back)
			AbilityBack.use(pip, false)
			_check(tool.transform.is_equal_approx(rest) and (line == null or line.visible), "%s is back on the pack" % back)
	# The line goes from the rod's tip to the float, whichever way the water is.
	pip.wear({Outfit.BACK: "fishingrod:2"})
	var cast := FishingCast.new(Catalog.FISHING_ROD, 2)
	app.world.add_child(cast)
	cast.show_at(Vector3(1.1, -0.2, 0.0), 0, Abilities.REEL_TICKS)
	app.ability_turn._ability_props["cast:p0"] = cast
	app.ability_turn.advance_ability_bursts(0.016)
	var tip := AbilityBack.tip(pip, Vector3.RIGHT)
	_check(tip.x > 0.5 and absf(tip.z) < 0.2 and (cast._line.global_transform * Vector3(0.0, 0.0, 0.5)).distance_to(tip) + (cast._line.global_transform * Vector3(0.0, 0.0, -0.5)).distance_to(cast.global_position) < 0.02 \
		or (cast._line.global_transform * Vector3(0.0, 0.0, -0.5)).distance_to(tip) + (cast._line.global_transform * Vector3(0.0, 0.0, 0.5)).distance_to(cast.global_position) < 0.02, "The line runs from the rod's tip to the float (%s)" % tip)
	app.ability_turn.clear_props()
	_close(app)

## The water's three looks: a balloon, a balloon and a jet; each ends where the rules land it and leaves from the item's own end.
func _shots() -> void:
	for at_level in range(1, Catalog.MAX_LEVEL + 1):
		var shot := SquirtShot.new(at_level)
		root.add_child(shot)
		for step in range(1, 11): shot.show_at(Vector3(0.15 * step, 0.5, 0.0))
		shot.tie(Vector3(0.1, 0.5, 0.0))
		var box := Primitives.bounds(shot)
		_check((shot._balloon == null) == (at_level == SquirtShot.JET_LEVEL), "Level %d throws %s" % [at_level, "a jet" if at_level == SquirtShot.JET_LEVEL else "a balloon"])
		_check(box.size.x > (1.3 if at_level == SquirtShot.JET_LEVEL else 0.5) and box.end.x < 0.2, "Level %d: its water is behind where it is now (%s)" % [at_level, box])
		shot.free()
	_check(AbilityTurn._from_tip(Vector3.ONE, Vector3.ZERO, 1.0) == Vector3.ONE and AbilityTurn._from_tip(Vector3.ONE, Vector3.ZERO, 0.0) == Vector3.ZERO, "Drawn from the item's end to where the rules land it")

## A cast shown tick by tick: the float while it is out, then the catch over the pip's head and what it was.
func _catch_held_up() -> void:
	for in_room: bool in [false, true]:
		var sim := _sim(level)
		_wear(sim, Catalog.FISHING_ROD)
		var app := _screen(sim)
		_place(app)
		if in_room: app.online_session = RefCounted.new()
		var pip: Node3D = app.world.actors.p0
		app.ability_turn.ability_effects(sim.step({Abilities.USE: []}), app.ability_turn.actor_spots())
		_check(app.ability_turn._ability_props.has("cast:p0"), "The float is out while it reels")
		var caught := -1
		var on_line := ""
		for _step in range(Abilities.REEL_TICKS):
			var state: Dictionary = sim.step({})
			for event: String in state.events:
				if event.begins_with("caught:"): caught = int(event.get_slice(":", 2))
			app.ability_turn.ability_effects(state, app.ability_turn.actor_spots())
			var cast := app.ability_turn._ability_props.get("cast:p0") as FishingCast
			if cast != null and cast._catch != null: on_line = str(cast._catch.name)
		_check(caught >= 0 and pip.hurrahing() and is_instance_valid(pip._hurrah_thing) and app.ability_turn._ability_props.is_empty(), "The line is in and the pip holds the catch up")
		if caught >= 0: _check(_said(app) == PlayerCopy.ABILITY_CAUGHT % Abilities.catches()[caught].said, "It says what it is, with no word of a sale nobody told the phone of (%s)" % _said(app))
		_check(caught >= 0 and on_line == str(Abilities.catches()[caught].id) and str(pip._hurrah_thing.name) == on_line, "What rose on the line is what is held up (%s)" % on_line)
		app.online_session = null
		_close(app)

func _cues() -> void:
	var wanted := {"ability:squirter:p0": "seed_thrown", "ability:fishingrod:p0": "seed_thrown", "splashed:p0:1:2:0": "item_lost", "caught:p0:3": "swap_sparkle", "yoyoed:p1": "lifesaver_pop"}
	for event: String in wanted:
		for role: String in ["a", "b"]:
			var heard := SoundMap.cues("relay-isles-v3", {"events": [event], "role": role})
			_check(heard.cues == [wanted[event]] and heard.sources == [event + "|" + event], "%s sounds, named by the event alone" % event)

## The live pip's catch shows "+N" with no request, a friend's shown beside it or watched never does, a stage already paid or
## full says why once, and the number is the one the server's rules give for the record so far.
func _sold() -> void:
	var server := "https://fish.example.test"
	var me := "aaaaaaaaaaaaaaaaaaaaaa"
	var path := "user://test-back-screen-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	var wallet: RefCounted = PollenWallet.new(path)
	PollenWallet.use_shared(wallet)
	wallet.set_enabled(server, me, true)
	wallet.set_solo_repeat(server, me, true)
	wallet.note_fish_pay(server, me, {"prices": [1, 1, 2, 2, 3, 3, 4, 5], "stage": 20, "game": 50, "day": 200})
	var sim := _sim(level)
	_wear(sim, Catalog.FISHING_ROD, 3)
	var app := _screen(sim)
	app.pollen_scope = func() -> Dictionary: return {"server": server, "owner": me}
	app.journey = _stub_ref("extends RefCounted\nvar prior := {}\nfunc memory_chain() -> Array: return []\nfunc prior_recording() -> Dictionary: return prior\nfunc pairs() -> Array: return []\n")
	app.hud = Control.new()
	root.add_child(app.hud)
	app.world = _stub("extends Node3D\nvar actors := {}\nvar camera: Camera3D\n")
	root.add_child(app.world)
	var pip := Spirit.new()
	app.world.add_child(pip)
	_check(_use(sim), "The rod casts")
	# The line is in on the last of the reel's ticks, the cast's own the first (test_ability_back_items.gd _rod).
	for _step in range(Abilities.REEL_TICKS - 1): sim.step({})
	var tick := int(sim.snapshot().tick)
	var cast := tick - Abilities.REEL_TICKS
	var caught := Abilities.catch_of(str(sim._checkpoint.checkpoint_hash), "p0", cast)
	var price := int(wallet.fish_pay(server, me).prices[caught])
	app.ability_turn._sell(caught, pip, false)
	var rise: Node = app.hud.get_child(0) if app.hud.get_child_count() == 1 else null
	_check(rise != null and (rise.get_child(0).get_child(0) as Label).text == "+%d" % price and is_equal_approx(rise.delay, pip.HURRAH_DURATION), "Solo it shows its price once the hurrah is over")
	_check(FishPay.worth([_export(sim)], wallet.fish_pay(server, me)) == price, "The same as the kept record comes to")
	# The stage is nearly full from an earlier turn, then full.
	app.journey.set("prior", {"checkpoint_hash": "0".repeat(64), "player_slot": "p1", "recording_hash": "e".repeat(64), "duration_ticks": 18000, "ability": {"code": 7, "level": 3, "uses": ",".join(range(20).map(func(index: int) -> String: return str(index * 900)))}})
	app.ability_turn.reset_turn()
	for time: int in range(2):
		app._toast_line.free()
		app.ability_turn._sell(caught, pip, false)
		_check(app.hud.get_child_count() == 1 and _said(app) == (PlayerCopy.ABILITY_CAUGHT_UNSOLD.stage if time == 0 else PlayerCopy.ABILITY_CAUGHT) % Abilities.catches()[caught].said, "Past the stage's limit there is no \"+N\", and it says why once (%s)" % _said(app))
	# In a room only this player's own turns count, and a stage already paid sells nothing.
	app.online_session = _stub_ref("extends RefCounted\nfunc nickname_scope() -> Dictionary: return {\"server\": \"%s\", \"owner\": \"%s\"}\n" % [server, me])
	var room := _stub_ref("extends RefCounted\nvar prior := {}\nfunc memory_chain() -> Array: return []\nfunc prior_recording() -> Dictionary: return prior\nfunc draft() -> Dictionary: return {}\nfunc snapshot() -> Dictionary: return {\"room_id\": \"RRRRRRRRRRRRRRRRRRRRRR\", \"stage_index\": 0}\n")
	room.set("prior", app.journey.prior)
	app.journey = room
	app.ability_turn.reset_turn()
	_check(app.ability_turn._fish_sale() == {"amount": price, "why": ""}, "The friend's catches never use up yours")
	wallet.note_receipt(server, me, "RRRRRRRRRRRRRRRRRRRRRR", "1".repeat(64), {"schema_version": 1, "earned": 100, "balance": 100, "clears": [], "turn": {"kind": "bank", "stage": true, "amount": 100, "total": 100, "bonus_percent": 0, "bonuses": [], "bonus_percents": [], "base": 100, "boost": 0, "boost_percent": 0, "bloom": 1, "bloom_extra": 0}})
	app.ability_turn.reset_turn()
	_check(app.ability_turn._fish_sale() == {"amount": 0, "why": FishPay.PAID}, "A stage the room paid already sells nothing")
	app.online_session = null
	app.hud.free()
	_close(app)
	PollenWallet.use_shared(null)
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
