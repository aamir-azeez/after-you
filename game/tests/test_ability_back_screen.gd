extends "res://tests/ability_witness.gd"
## The Squirter, the Fishing rod and the Yo-yo on the screen (presentation/ability_turn.gd): a tap that
## is turned down says why in the one toast, a room whose other app can't play the ability plays without
## it and says so once, a catch shows in the shared hurrah (spirit_visual.gd play_hurrah), the events
## have a cue, and the server's catch pay reads and shows.
const Spirit = preload("res://presentation/spirit_visual.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SoundMap = preload("res://services/chapter_sound_map.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Breakdown = preload("res://presentation/pollen_breakdown.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")

func _suite() -> String:
	return "backscreen"

func _backscreen() -> void:
	_every_id_has_words()
	_refused_taps()
	_waiting_room()
	_room_set()
	_catch_held_up()
	_cues()
	_pay()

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
	_check(PlayerCopy.ABILITY_CATCHES.size() == Abilities.CATCH_COUNT and Fx.CATCH_COLORS.size() == Abilities.CATCH_COUNT, "Every catch has its name and look")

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
	app.ability_turn.request_ability()
	_check(_said(app).is_empty() and app.ability_turn.ability_press == [], "At an edge the tap queues the cast and says nothing")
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
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nvar guest: Variant = null\nfunc snapshot() -> Dictionary: return {\"room_id\": \"r\", \"guest_id\": guest}\nfunc chapter_complete() -> bool: return false\nfunc chapter_pairs() -> Array: return []\n"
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

## A cast shown tick by tick: the float while it is out, then the catch over the pip's head and what it was.
func _catch_held_up() -> void:
	for in_room: bool in [false, true]:
		var sim := _sim(level)
		_wear(sim, Catalog.FISHING_ROD)
		var app := _screen(sim)
		app.world = _stub("extends Node3D\nvar actors := {}\nfunc throw_path_points(path: Dictionary) -> Dictionary:\n\tvar at: Dictionary = path.points[0]\n\tassert(at.has_all([\"holder\", \"spot\", \"surface_id\"]))\n\treturn {\"points\": PackedVector3Array([Vector3(at.x, at.height, at.z) / 100.0])}\n")
		root.add_child(app.world)
		for slot: String in ["p0", "p1"]:
			app.world.actors[slot] = Spirit.new()
			app.world.add_child(app.world.actors[slot])
		if in_room: app.online_session = RefCounted.new()
		var pip: Node3D = app.world.actors.p0
		app.ability_turn.ability_effects(sim.step({Abilities.USE: []}), app.ability_turn.actor_spots())
		_check(app.ability_turn._ability_props.has("cast:p0"), "The float is out while it reels")
		var caught := -1
		for _step in range(Abilities.REEL_TICKS):
			var state: Dictionary = sim.step({})
			for event: String in state.events:
				if event.begins_with("caught:"): caught = int(event.get_slice(":", 2))
			app.ability_turn.ability_effects(state, app.ability_turn.actor_spots())
		_check(caught >= 0 and pip.hurrahing() and is_instance_valid(pip._hurrah_thing) and app.ability_turn._ability_props.is_empty(), "The line is in and the pip holds the catch up")
		if caught >= 0: _check(_said(app) == (PlayerCopy.ABILITY_CAUGHT if in_room else PlayerCopy.ABILITY_CAUGHT_SOLO) % PlayerCopy.ABILITY_CATCHES[caught], "It says what it is, and solo that it never sells (%s)" % _said(app))
		app.online_session = null
		_close(app)

func _cues() -> void:
	var wanted := {"ability:squirter:p0": "seed_thrown", "ability:fishingrod:p0": "seed_thrown", "splashed:p0:1:2:0": "item_lost", "caught:p0:3": "swap_sparkle", "yoyoed:p1": "lifesaver_pop"}
	for event: String in wanted:
		for role: String in ["a", "b"]:
			var heard := SoundMap.cues("relay-isles-v3", {"events": [event], "role": role})
			_check(heard.cues == [wanted[event]] and heard.sources == [event + "|" + event], "%s sounds, named by the event alone" % event)

func _pay() -> void:
	var receipt := {"schema_version": 1.0, "earned": 104.0, "balance": 500.0, "clears": [], "fish": {"earned": 4.0, "left": 0.0},
		"turn": {"kind": "bank", "amount": 100.0, "total": 100.0, "bonus_percent": 0.0, "bonuses": [], "bonus_percents": [], "base": 100.0, "boost": 0.0, "boost_percent": 0.0, "bloom": 1.0, "bloom_extra": 0.0}}
	var kept := PollenWallet.checked_receipt(receipt)
	_check(kept.get("fish", {}) == {"earned": 4, "left": 0}, "The receipt's catches are kept (%s)" % str(kept))
	var rows := Breakdown.rows(kept)
	_check(rows.any(func(row: Dictionary) -> bool: return row.label == PlayerCopy.POLLEN_ROW_CATCHES and row.value == "4") and rows.any(func(row: Dictionary) -> bool: return row.label == PlayerCopy.POLLEN_CATCHES_FULL) and rows.any(func(row: Dictionary) -> bool: return row.kind == "earned" and row.value == "104"), "The card lists them, the day's limit and the sum (%s)" % str(rows))
	receipt.fish = {"earned": "4", "left": 0.0}
	_check(PollenWallet.checked_receipt(receipt).is_empty(), "A malformed part is refused as the others are")
