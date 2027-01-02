extends RefCounted
## Open turns: the live pip's worn ability (core/physical/abilities.gd) as the level screen plays it: the level's kept
## ability, the ability button, the Throw's aim, Sleep's doze and what the abilities show.
##
## Host contract (relay_preview.gd): sim, world, settings, controls, mode, running, backgrounded, soundscape,
## memory_wait, journey, online_session, chapter_key, _room_context_lost, _facing_move; calls _toast(), _update_hud(),
## _pairs(), _hard_on() and _pollen_scope().
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Journey = preload("res://services/relay_journey.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const AbilityRules = preload("res://core/physical/abilities.gd")
const AbilityFx = preload("res://presentation/kit/ability_fx.gd")
const FishingCast = preload("res://presentation/kit/fishing_cast.gd")
const OpenEdge = preload("res://presentation/kit/open_edge.gd")
const SquirtShot = preload("res://presentation/kit/squirt_shot.gd")
const YoyoPull = preload("res://presentation/kit/yoyo_pull.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")
const YOYO_OUT := 1.0
## An item a yo-yo brought back was this far (m) off at least.
const YOYO_FAR := 0.3
## Where (m, up and ahead of the pip) an item that slipped from its hands comes back from.
const YOYO_SLIP := Vector3(0.0, -0.45, 0.8)
const SplashBurst = preload("res://presentation/kit/splash_burst.gd")
const PollenRise = preload("res://presentation/kit/pollen_rise.gd")
const FishPay = preload("res://services/fish_pay.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")

var host: Node
## Open turns: an ability use for the next live tick (with_ability), null for
## none; a Sleep taken this tick dozes once the rules took it (begin_sleep).
var ability_press: Variant = null
## Whether this screen has asked yet whether its level is new (kept_ability).
var _ability_level_seen := false
## The ability bursts (kit/ability_fx.gd) still showing, advanced each frame.
var _ability_bursts: Array = []
## The Throw's trails in flight (item id to trail), ended by the item's landing or loss.
var _throw_trails: Dictionary = {}
## The Throw's ground cues (kit/throw_ring.gd), slot to cue, and the recorded wind-ups the last tick showed, slot to wind.
var _throw_rings: Dictionary = {}
var _throw_winds: Dictionary = {}
## The slots whose pip dozes from a recorded Sleep right now (note_sleep), by slot.
var _recorded_dozes: Dictionary = {}
## The Squirter's water in the air and the Fishing rod's line, "shot:<slot>" or "cast:<slot>" to its node (_place_ability_props),
## and the balloon an aim has ready, "ready:<slot>" (_ready_balloon).
var _ability_props: Dictionary = {}
## Slot to where its line in the water went in (_line_spot).
var _lines: Dictionary = {}
## Slot to the way (its pip's own space) its item in use points, and to the ability it wears ({id, level}).
var _toward: Dictionary = {}
var _worn: Dictionary = {}
## Where the items were drawn before this tick, while somebody wears a yo-yo (actor_spots).
var _item_places: Dictionary = {}
## Slot to the seconds its yo-yo is still out after bringing something back.
var _yoyo_out: Dictionary = {}
## Why this room plays without the level's ability (held_out), as this screen last said it.
var _held_out_said := ""
## What this game's catches sold before this turn (_fish_game), worked out once a turn; {} until then.
var _fish: Dictionary = {}
## The reasons a catch sold for nothing that this screen has said, each once ("stage" once a stage).
var _unsold_said: Dictionary = {}
var sleep_due := false

func _init(screen: Node) -> void:
	host = screen

## The live pip's worn ability (services/ability_equip.gd) on its turn's first
## tick, and a use the ability button or the Throw's aim made, on `input`.
func with_ability(input: Dictionary) -> Dictionary:
	if not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return input
	var worn: Dictionary = kept_ability() if Journey.tick_of(host.sim) == 0 else {}
	# Read now, before the pip moves, rather than as the catch comes up.
	if worn.get("id") == AbilityCatalog.FISHING_ROD: _fish_game()
	if worn.is_empty() and ability_press == null: return input
	if not worn.is_empty(): input[AbilityRules.WORN] = worn
	if ability_press != null: input[AbilityRules.USE] = ability_press
	ability_press = null
	return input

## The ability this level plays with, the one the rules, the ability button and the pip's back item all use: the one it
## keeps, or none ({}) in a room whose other app can't play it yet.
func kept_ability() -> Variant:
	var kept: Variant = _level_ability()
	return {} if held_out(kept) else kept

## Whether `kept` is an ability this room can't play: a friend's older app would refuse the whole turn (services/rooms_api.gd).
func held_out(kept: Variant) -> bool:
	return kept is Dictionary and "ability_set" in host.sim and AbilityCatalog.set_of(str(kept.get("id", ""))) > int(host.sim.ability_set)

## The ability this level keeps (AbilityEquip.in_level).
func _level_ability() -> Variant:
	if host.sim == null or not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return null
	var key := _ability_level_key()
	if not _ability_level_seen:
		_ability_level_seen = true
		if _level_unbegun(): AbilityEquip.release_level(key)
	return AbilityEquip.in_level(key)

func kept_ability_id() -> String:
	var kept: Variant = kept_ability()
	return str(kept.get("id", "")) if kept is Dictionary else ""

## The first Play in a room that can't play the level's ability yet says why, once a screen for each reason (no friend here, or an older app); the first after the worn ability changed from the one this level keeps says so once (a pop-up, PlayerCopy.ABILITY_NEW_GAME_NOTE).
func note_ability_change() -> void:
	var kept: Variant = _level_ability()
	if held_out(kept):
		var why := PlayerCopy.ABILITY_NO_FRIEND_YET if host.journey.snapshot().get("guest_id") == null else PlayerCopy.ABILITY_ROOM_TOO_OLD
		if why != _held_out_said: host._toast(why % _named(str(kept.id)))
		_held_out_said = why
	if kept_ability() == null or not AbilityEquip.change_note_due(_ability_level_key()): return
	host._toast(PlayerCopy.ABILITY_NEW_GAME_NOTE)

## A level this screen opens that nothing was played or saved in yet, or that is finished, is new: it takes the ability
## worn now. Everything else (a retry, a taken-back turn, the next stage, a resume) keeps the one it started with.
func _level_unbegun() -> bool:
	if host.journey.chapter_complete(): return true
	if not host._pairs().is_empty(): return false
	# A room's first stage is begun once it holds an accepted turn (the next turn's memory) or this phone's draft.
	if host.online_session != null: return host.journey.prior_recording().is_empty() and host.journey.draft().is_empty()
	return not host.journey.has_draft()

## The solo chapter went back to its first stage (Start over): its next ability ask is a new level's.
func ability_level_restarted() -> void:
	_ability_level_seen = false

## The level the worn ability is kept for (AbilityEquip.in_level): this chapter in its room, or its solo
## run (the hard run is its own).
func _ability_level_key() -> String:
	var run := "room-" + str(host.journey.snapshot().get("room_id", "")) if host.online_session != null else ("hard" if host._hard_on() else "solo")
	return host.chapter_key + "|" + run

## The ability button: Sleep dozes through the friend's replay (and a tap
## while dozing wakes), Swap is armed for the hand-over, Throw and Squirter open
## their aim, and the Fishing rod casts. A tap it turns down says why (refused).
func request_ability() -> void:
	if not host.running or host.backgrounded or host.mode != "play" or host._room_context_lost: return
	if host.memory_wait.sleeping():
		host.memory_wait.wake_up()
		host._update_hud(host.sim.snapshot())
		return
	if throw_aiming():
		host.controls.throw_aim.cancel()
		return
	if ability_press != null or not host.sim.has_method("ability_refusal") or refused() or not host.sim.ability_ready(): return
	var slot := str(host.sim.get("active_slot"))
	match str(host.sim.ability_view().get(slot, {}).get("id", "")):
		AbilityCatalog.SLEEP:
			ability_press = []
			sleep_due = true
		AbilityCatalog.SWAP, AbilityCatalog.FISHING_ROD:
			ability_press = []
		AbilityCatalog.THROW, AbilityCatalog.SQUIRTER:
			var actors: Variant = host.world.get("actors")
			if not actors is Dictionary or not actors.has(slot): return
			host.controls.throw_aim.path_of = aim_path.bind(slot)
			host.controls.throw_aim.start(host.world, host.world.camera, actors[slot], _aim_facing(actors[slot]))
			host._update_hud(host.sim.snapshot())

## Whole degrees (0 along +x, 90 along +z) the pip `actor` faces, where its aim's cone
## opens: its own facing (spirit_visual.gd facing_target, a yaw from +z), so each pip's
## cone follows that pip, never the last stick push; the stick's way for an actor without one.
func _aim_facing(actor: Node) -> int:
	var yaw: Variant = actor.get("facing_target")
	if not yaw is float: return int(round(rad_to_deg(host._facing_move.angle())))
	return posmod(int(round(rad_to_deg(atan2(cos(yaw), sin(yaw))))), 360)

## A tap the ability can't take now (runtime.gd ability_refusal, or the pip waits for its friend): the locked cue and a
## toast that says why, with the button's item hint when it wants an item, and nothing else (no aim, no charge, no
## recorded use). True when it did.
func refused() -> bool:
	var why: StringName = host.sim.ability_refusal()
	var words := PlayerCopy.ABILITY_WAITING if is_instance_valid(host.memory_wait) and host.memory_wait.waiting() else ""
	var id := str(host.sim.ability_view().get(str(host.sim.get("active_slot")), {}).get("id", ""))
	if why.is_empty() and id == AbilityCatalog.FISHING_ROD and _line_spot(host.world.actors[str(host.sim.get("active_slot"))]) == Vector3.INF: why = AbilityRules.NO_EDGE
	match why if words.is_empty() else &"":
		AbilityRules.RESTING: words = (PlayerCopy.ABILITY_RESTING if AbilityCatalog.cooldown_unit(id) == AbilityCatalog.UNIT_SECONDS else PlayerCopy.ABILITY_RESTING_TURNS) % _named(id)
		AbilityRules.ARMED: words = PlayerCopy.ABILITY_ARMED
		AbilityRules.AUTOMATIC: words = str(PlayerCopy.ABILITY_AUTOMATIC.get(id, ""))
		AbilityRules.HANDS_EMPTY:
			words = PlayerCopy.ABILITY_NEEDS_ITEM
			host.controls.hint_item(bool(host.settings.get("reduced_motion", false)))
		AbilityRules.HANDS_FULL: words = PlayerCopy.ABILITY_HANDS_FULL
		AbilityRules.NO_EDGE: words = PlayerCopy.ABILITY_NO_EDGE
	if words.is_empty(): return false
	if is_instance_valid(host.soundscape): host.soundscape.play_fixed_cue("control_locked")
	host._toast(words)
	return true

func _named(id: String) -> String:
	return str(PlayerCopy.ABILITY_NAMES.get(id, id.capitalize()))

## The aim's own blips and swish, on this room's soundscape (the thrower hears them; no recording has them).
func throw_aim_sounded(cue: String, lift: int) -> void:
	if is_instance_valid(host.soundscape): host.soundscape.play_fixed_cue(cue, 0, lift)

## The flight `slot`'s throw or squirt (power, dir) would make now, for the aim to draw: the
## simulation's own flight (simulation.gd throw_path and squirt_path, the ones they fly by) where
## this world draws it (cooperative_world.gd throw_path_points).
func aim_path(power: int, dir: int, slot: String) -> Dictionary:
	if str(host.sim.ability_view().get(slot, {}).get("id", "")) != AbilityCatalog.SQUIRTER: return host.world.throw_path_points(host.sim.throw_path(slot, power, dir))
	var path: Dictionary = host.world.throw_path_points(host.sim.squirt_path(slot, power, dir))
	var actors: Variant = host.world.get("actors")
	var pip := actors.get(slot) as Node3D if actors is Dictionary else null
	if pip == null: return path
	var tip := AbilityBack.tip(pip, _way_of(pip, Vector2.from_angle(deg_to_rad(dir))))
	var last: int = path.points.size() - 1
	for index in range(last): path.points[index] = _from_tip(path.points[index], tip, float(index) / float(last))
	return path

## The rules' way `way` (x and z) in `pip`'s own space.
func _way_of(pip: Node3D, way: Vector2) -> Vector3:
	return pip.global_basis.inverse() * ((host.world as Node3D).global_basis * Vector3(way.x, 0.0, way.y))

## The rules' water leaves from over the pip's head; it is drawn leaving from `tip`, the item's own end, and lands where the
## rules have it: `at` after `share` (0 to 1) of its flight (both global).
static func _from_tip(at: Vector3, tip: Vector3, share: float) -> Vector3:
	return at.lerp(tip, (1.0 - share) * (1.0 - share))

## An aimed throw a tick did not take (the pip dozes or the friend's turn runs fast): it
## never fires later from somewhere else. Sleep's and Swap's presses ([]) keep.
func drop_throw_press() -> void:
	if ability_press is Array and (ability_press as Array).size() == 2: ability_press = null

## The stick's `move` for this tick: none while the pip aims and on the tick it throws, so it
## stands still (no walk, no press) and the throw leaves from where the arc and marker were
## drawn: they are the flight from where the pip stands in the rules. A deck or a shove can
## still carry it while it aims, and the aim, asked again every frame, goes with it.
func throw_still(move: Vector2) -> Vector2:
	return Vector2.ZERO if throw_aiming() or throw_due() or _cast_due() or _casting() else move

## Whether the live pip's line is out: it stands and reels (kit/fishing_cast.gd draws the line from where it stands).
func _casting() -> bool:
	return host.mode == "play" and is_instance_valid(_ability_props.get("cast:" + str(host.sim.get("active_slot"))))

## Whether a cast waits for the next tick: the pip stands still for it, so the edge it was checked at is the one it casts from.
func _cast_due() -> bool:
	return ability_press != null and kept_ability_id() == AbilityCatalog.FISHING_ROD

## Whether an aimed throw waits for the next tick (its use goes on that tick's input).
func throw_due() -> bool:
	return ability_press is Array and (ability_press as Array).size() == 2

func throw_aimed(power: int, dir: int) -> void:
	if host.running and host.mode == "play" and ability_press == null: ability_press = [power, dir]

## A cancelled aim is the Throw's use with no numbers: the item stays in hand and the
## rest starts as for a throw (core/physical/abilities.gd).
func throw_cancelled() -> void:
	if host.running and host.mode == "play" and ability_press == null: ability_press = []

## Where each pip stands now ({slot: position}), only while the rules wear abilities; a yo-yo's pip wants the items' places too.
func actor_spots() -> Dictionary:
	var spots := {}
	_item_places = host.world.item_places() if _worn.values().any(func(worn: Dictionary) -> bool: return worn.id == AbilityCatalog.YOYO) and host.world.has_method("item_places") else {}
	var actors: Variant = host.world.get("actors") if is_instance_valid(host.world) else null
	if not actors is Dictionary or not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return spots
	for slot: Variant in actors:
		if is_instance_valid(actors[slot]): spots[slot] = (actors[slot] as Node3D).position
	return spots

## The tick's ability moments (kit/ability_fx.gd): the swap's sparkle where each pip
## left and where it arrived, the lifesaver's and yo-yo's pop round the pip they saved, a squirt's splash and the pip it
## wets, and a catch held up in the hurrah. Shown in every
## mode the event happens in (live, a friend's replay, the memory), never part of the rules.
func ability_effects(state: Dictionary, before: Dictionary) -> void:
	if before.is_empty(): return
	var actors: Dictionary = host.world.get("actors")
	var reduced := bool(host.settings.get("reduced_motion", false))
	var caught: Dictionary = {}
	_place_ability_props(state, actors)
	for event: Variant in state.get("events", []):
		var tag := str(event)
		if tag == "swapped":
			for slot: Variant in before:
				var pip := actors[slot] as Node3D
				for at: Vector3 in [before[slot], pip.position]:
					_ability_bursts.append(AbilityFx.start(AbilityFx.SWAP, pip.get_parent(), at, 0.5, reduced))
		elif tag.begins_with("splashed:"):
			var spot := tag.split(":")
			var near := actors.get(spot[1]) as Node3D
			if near != null: _ability_bursts.append(SplashBurst.start(near.get_parent(), _world_spot(near, {"x": int(spot[2]), "z": int(spot[3]), "height": int(spot[4])}), 0.35, reduced))
		elif tag.begins_with("soaked:"):
			if actors.has(tag.get_slice(":", 1)): actors[tag.get_slice(":", 1)].play_bump(reduced, true)
		elif tag.begins_with("caught:"):
			caught[tag.get_slice(":", 1)] = int(tag.get_slice(":", 2))
			if host.mode == "play" and tag.get_slice(":", 1) == str(state.get("active_slot", "")): _sell(int(tag.get_slice(":", 2)), actors.get(tag.get_slice(":", 1)), reduced)
		elif tag.begins_with("hurrah:"):
			var glad := tag.get_slice(":", 1)
			if actors.has(glad) and is_instance_valid(actors[glad]): actors[glad].play_hurrah(reduced, FishingCast.catch_model(int(caught[glad])) if caught.has(glad) else null)
		elif tag.begins_with("lifesaved:") or tag.begins_with("yoyoed:"):
			var slot := tag.get_slice(":", 1)
			if actors.has(slot) and is_instance_valid(actors[slot]):
				var pip := actors[slot] as Node3D
				if tag.begins_with("yoyoed:"): _pull_back(slot, pip, str(state.players[slot].get("carrying", "")), reduced)
				_ability_bursts.append(AbilityFx.start(AbilityFx.POP, pip.get_parent(), pip.position, 0.5, reduced))

	if host.sim.has_method("wears_abilities") and host.sim.wears_abilities() and host.world.has_method("item_node"):
		_ability_bursts.append_array(AbilityFx.throw_bursts(state.get("events", []), _throw_trails, Callable(host.world, "item_node"), reduced))

## Where a rules' spot {x, z, height} (cm) is in `near`'s own parent's space.
func _world_spot(near: Node3D, at: Dictionary) -> Vector3:
	var shown: PackedVector3Array = host.world.throw_path_points({"points": [at.merged({"holder": "", "spot": "", "surface_id": ""})]}).points
	return (near.get_parent() as Node3D).to_local(shown[0])

## The yo-yo of `slot` is out for a moment and the item that jumped on this tick comes back on its string; one the pip has in
## its hands again (`carrying`) had slipped down ahead of it.
func _pull_back(slot: String, pip: Node3D, carrying: String, reduced: bool) -> void:
	_yoyo_out[slot] = YOYO_OUT
	if reduced or _item_places.is_empty(): return
	var now: Dictionary = host.world.item_places()
	var far := YOYO_FAR
	var found := ""
	for id: String in _item_places:
		if not now.has(id) or (now[id] as Vector3).distance_to(_item_places[id]) <= far: continue
		far = (now[id] as Vector3).distance_to(_item_places[id])
		found = id
	var from: Vector3 = _item_places.get(found, Vector3.ZERO)
	if found.is_empty():
		if not _item_places.has(carrying): return
		found = carrying
		from = _item_places[carrying] + pip.global_basis * ((pip.get("facing") as Node3D).basis.z * YOYO_SLIP.z + Vector3.UP * YOYO_SLIP.y)
	_use_tool(slot, pip, pip.global_basis.inverse() * (from - pip.global_position))
	var seen: WeakRef = weakref(pip)
	_ability_bursts.append(YoyoPull.start(host.world, found, from, func() -> Vector3: return AbilityBack.tip(seen.get_ref(), _toward.get(slot, Vector3.BACK)) if seen.get_ref() != null else Vector3.ZERO))

## `slot`'s item is in use towards `toward` (its pip's own space; flat zero: as it last pointed).
func _use_tool(slot: String, pip: Node3D, toward: Vector3) -> void:
	if not Vector3(toward.x, 0.0, toward.z).is_zero_approx(): _toward[slot] = Vector3(toward.x, 0.0, toward.z).normalized()
	elif not _toward.has(slot): _toward[slot] = (pip.get("facing") as Node3D).basis.z
	AbilityBack.use(pip, true, _toward[slot])

## The Squirter's water and the Fishing rod's line while the snapshot has them ("shot" and "cast" in its abilities view).
func _place_ability_props(state: Dictionary, actors: Dictionary) -> void:
	var now: Dictionary = {}
	_worn = state.get("abilities", {})
	var view: Dictionary = {} if state.get("finished", false) else _worn
	for slot: String in view:
		var pip := actors.get(slot) as Node3D
		if pip == null: continue
		var level := int(view[slot].level)
		if view[slot].has("shot"):
			var at: Dictionary = view[slot].shot
			_use_tool(slot, pip, _way_of(pip, Vector2(at.way[0], at.way[1])))
			var shot := _prop("shot:" + slot, pip, now, func() -> Node3D: return SquirtShot.new(level)) as SquirtShot
			var over := (pip.get_parent() as Node3D).to_global(_world_spot(pip, at))
			shot.show_at((pip.get_parent() as Node3D).to_local(_from_tip(over, AbilityBack.tip(pip, _toward[slot]), float(at.flown) / 1000.0)))
		if view[slot].has("cast"):
			var at: Dictionary = view[slot].cast
			# The line stays where it went in, and the pip turns to it.
			if not is_instance_valid(_ability_props.get("cast:" + slot)): _lines[slot] = _line_spot(pip)
			var spot: Vector3 = _lines[slot] if _lines[slot] != Vector3.INF else _world_spot(pip, {"x": at.x, "z": at.z, "height": int(pip.position.y * 100.0) - roundi(OpenEdge.LOW * 100.0)})
			pip.set("facing_target", atan2(spot.x - pip.position.x, spot.z - pip.position.z))
			(_prop("cast:" + slot, pip, now, func() -> Node3D: return FishingCast.new(AbilityCatalog.FISHING_ROD, level)) as FishingCast).show_at(spot, int(at.catch), int(at.left))
	clear_props(now, ["shot", "cast"])

## Where `pip`'s line would go in as the level is drawn (kit/open_edge.gd), Vector3.INF for nowhere.
func _line_spot(pip: Node3D) -> Vector3:
	return OpenEdge.line(host.world, pip.position, float(pip.get("facing_target")))

## The prop kept as `key` beside `pip`, made the first time, and noted in `now`.
func _prop(key: String, pip: Node3D, now: Dictionary, make: Callable) -> Node3D:
	now[key] = true
	if not is_instance_valid(_ability_props.get(key)):
		_ability_props[key] = make.call()
		pip.get_parent().add_child(_ability_props[key])
	return _ability_props[key]

## A turn starts, or starts again: nothing in the air, and its game's catches are read again.
func reset_turn() -> void:
	clear_props()
	_yoyo_out = {}
	_toward = {}
	_worn = {}
	_fish = {}

## Lets go of the props not in `kept`, those of `kinds` alone when it names any.
func clear_props(kept: Dictionary = {}, kinds: Array = []) -> void:
	for key: String in _ability_props.keys():
		if kept.has(key) or not (kinds.is_empty() or key.get_slice(":", 0) in kinds): continue
		if is_instance_valid(_ability_props[key]): (_ability_props[key] as Node).queue_free()
		_ability_props.erase(key)

## The player's own catch came up: what it is, and "+N" over the pip once it puts the catch away. What it sells for comes from
## the record so far (services/fish_pay.gd), the same number the server pays with the stage or the solo finish, with no request.
## A catch that sells for nothing says why, once for each reason.
func _sell(index: int, pip: Variant, reduced: bool) -> void:
	var sale := _fish_sale()
	var said: String = str(sale.why) + (str(_fish.get("stage", "")) if sale.why in [FishPay.STAGE, FishPay.PAID] else "")
	var words := PlayerCopy.ABILITY_CAUGHT
	if not str(sale.why).is_empty() and not _unsold_said.has(said):
		_unsold_said[said] = true
		words = str(PlayerCopy.ABILITY_CAUGHT_UNSOLD[sale.why])
	host._toast(words % AbilityRules.catches()[index].said)
	if int(sale.amount) <= 0 or not pip is Node3D or not is_instance_valid(host.hud): return
	var refs := [weakref(host.world.get("camera")), weakref(pip), weakref(host.hud)]
	var sound := func() -> void: if is_instance_valid(host.soundscape): host.soundscape.play_fixed_cue("ui_pollen")
	PollenRise.start(host.hud, int(sale.amount), func() -> Variant: return PollenRise.above_badge(refs[0], refs[1], refs[2]), pip.HURRAH_DURATION, reduced, sound)

## What the catch that just came up sells for: {amount, why} (fish_pay.gd sale), {0, ""} where catches don't sell.
func _fish_sale() -> Dictionary:
	var game := _fish_game()
	if not game.has("rules"): return {"amount": 0, "why": ""}
	if game.done: return {"amount": 0, "why": FishPay.PAID}
	var turn: Dictionary = {"checkpoint_hash": str(host.sim._checkpoint.checkpoint_hash), "player_slot": str(host.sim.active_slot), "duration_ticks": Journey.tick_of(host.sim)}.merged(host.sim.ability_record())
	var now := FishPay.worth([turn], game.rules)
	turn.duration_ticks -= 1
	var before := FishPay.worth([turn], game.rules)
	return FishPay.sale(game.rules, game, int(game.sold) + before, now - before)

## This game's catches before this turn, as fish_pay.gd sale takes them, with `rules`, `stage` (its index), `sold` (this stage's
## earlier turns that sell for this player) and `done` (this stage paid already: a room's pays once). No rules where catches don't sell.
func _fish_game() -> Dictionary:
	if not _fish.is_empty(): return _fish
	_fish = {"stage": ""}
	var scope: Dictionary = host._pollen_scope()
	if scope.is_empty() or host.journey == null or not PollenSurfaces.shared().earning_visible(): return _fish
	var wallet: RefCounted = PollenWallet.shared()
	var server := str(scope.server)
	var owner := str(scope.owner)
	var rules: Dictionary = wallet.fish_pay(server, owner)
	# Solo they are sold with the finish's own claim, which only a server that counts finishes takes.
	if rules.is_empty() or (host.online_session == null and not wallet.solo_repeat(server, owner)): return _fish
	var turns: Array = (host.journey.memory_chain() + [host.journey.prior_recording()]).filter(func(turn: Dictionary) -> bool: return not turn.is_empty())
	_fish = {"rules": rules, "day": wallet.fish_day_left(server, owner), "done": false}
	if host.online_session != null:
		var room: Dictionary = host.journey.snapshot()
		var room_id := str(room.get("room_id", ""))
		var index := int(room.get("stage_index", 0))
		var paid: int = wallet.fish_paid(server, owner, room_id)
		_fish.merge({"stage": index, "closed": paid, "paid": paid, "done": wallet.stages_paid(server, owner, room_id) > index}, true)
		turns = turns.filter(func(turn: Dictionary) -> bool: return turn.player_slot == str(host.sim.active_slot))
	else:
		var pairs: Array = host.journey.pairs()
		var opened: Dictionary = OpenTurns.pair_turns(pairs[0])[0] if not pairs.is_empty() else turns[0] if not turns.is_empty() else {}
		_fish.merge({"stage": pairs.size(), "closed": FishPay.stages_worth(pairs, rules), "paid": wallet.fish_paid(server, owner, FishPay.solo_game(opened)) if not opened.is_empty() else 0})
	_fish["sold"] = FishPay.worth(turns, rules)
	return _fish

## A finished solo run's catches for its finish claim (fish_pay.gd solo_claim), or {}.
func solo_catches() -> Dictionary:
	var scope: Dictionary = host._pollen_scope()
	var rules: Dictionary = PollenWallet.shared().fish_pay(str(scope.server), str(scope.owner)) if not scope.is_empty() else {}
	return FishPay.solo_claim(host.journey.pairs(), rules) if not rules.is_empty() else {}

func advance_ability_bursts(delta: float) -> void:
	for index in range(_ability_bursts.size() - 1, -1, -1):
		if not _ability_bursts[index].advance(delta): _ability_bursts.remove_at(index)
	_advance_throw_rings(delta)
	_show_tools(delta)

## The Throw's wind-ups showing now, with the live pip's own aim.
func _shown_winds() -> Dictionary:
	if not host.running: return {}
	var winds := _throw_winds.duplicate()
	# The controls are built a frame after the scene (_controls_due), so the first frames have none.
	if host.mode == "play" and is_instance_valid(host.controls) and host.controls.throw_aim.aiming(): winds[str(host.sim.get("active_slot"))] = host.controls.throw_aim.wind()
	return winds

## Which pips have their back item in use this frame, and each tool put there (pip_wear/ability_back.gd use): while a
## throw or squirt is wound up, while its water or line is out, and for a moment after a yo-yo brought something back.
func _show_tools(delta: float) -> void:
	var actors: Variant = host.world.get("actors") if is_instance_valid(host.world) else null
	if not actors is Dictionary or actors.is_empty(): return
	var winds := _shown_winds()
	var ready: Dictionary = {}
	for slot: String in actors:
		var pip := actors[slot] as Node3D
		if pip == null or not is_instance_valid(pip) or not pip.is_inside_tree(): continue
		var shot := _ability_props.get("shot:" + slot) as SquirtShot
		var cast := _ability_props.get("cast:" + slot) as FishingCast
		var using := shot != null or cast != null
		var way := Vector3.ZERO
		if _yoyo_out.has(slot):
			_yoyo_out[slot] = float(_yoyo_out[slot]) - delta
			if float(_yoyo_out[slot]) > 0.0: using = true
			else: _yoyo_out.erase(slot)
		# An aim let go waits for the next tick with its item still out.
		if throw_due() and slot == str(host.sim.get("active_slot")): using = true
		if winds.has(slot):
			using = true
			way = _way_of(pip, Vector2.from_angle(deg_to_rad(float(winds[slot].get("dir", 0)))))
		elif cast != null: way = pip.global_basis.inverse() * (cast.global_position - pip.global_position)
		if not using:
			_toward.erase(slot)
			AbilityBack.use(pip, false)
			continue
		_use_tool(slot, pip, way)
		if winds.has(slot) and shot == null: _ready_balloon(slot, pip, ready)
		if shot != null: shot.tie(AbilityBack.tip(pip, _toward[slot]))
		if cast != null: cast.tie(AbilityBack.tip(pip, _toward[slot]))
	clear_props(ready, ["ready"])

## The water balloon a Squirter's aim has ready, where its throw will leave from; the water gun has none.
func _ready_balloon(slot: String, pip: Node3D, ready: Dictionary) -> void:
	var worn: Dictionary = _worn.get(slot, {})
	if worn.get("id") != AbilityCatalog.SQUIRTER or int(worn.level) >= SquirtShot.JET_LEVEL: return
	var balloon := _prop("ready:" + slot, pip, ready, func() -> Node3D: return SquirtShot.new(int(worn.level))) as SquirtShot
	balloon.wait_at((pip.get_parent() as Node3D).to_local(AbilityBack.tip(pip, _toward[slot])))

## The Throw's wind-up the tick `state` reached, by slot (Abilities.wind_at): a pip playing
## a recording (a friend's turn watched, a replay) from its recorded frames, and the friend's
## pip beside a live turn from the simulation. The live pip's own aim joins it each frame.
func note_throw_wind(state: Dictionary) -> void:
	_throw_winds = {}
	if not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return
	if host.mode in ["watch", "replay"]:
		var own: Dictionary = AbilityRules.wind_at(host.memory_wait.playback_frames(), int(state.get("tick", 0)))
		if not own.is_empty(): _throw_winds[str(state.get("active_slot", ""))] = own
	if host.sim.has_method("friend_wind") and not state.get("finished", false):
		var friend: Dictionary = host.sim.friend_wind()
		if not friend.is_empty(): _throw_winds[str(host.sim.get("memory_slot"))] = friend

## The Sleep doze of a pip playing a recording, read from its recorded frames
## (Abilities.dozing_at): a pip playing a recording (a friend's turn watched, a replay) and the
## friend's pip beside a live turn doze as the live pip does (the doze pose with its Zzz, and the
## mask and earplugs on the face, which follow the pose), and wake with the same start and cue.
## The live pip's own doze is memory_wait.gd's.
func note_sleep(state: Dictionary) -> void:
	var now: Dictionary = {}
	if host.sim.has_method("wears_abilities") and host.sim.wears_abilities() and not state.get("finished", false) and not state.get("complete", false):
		if host.mode in ["watch", "replay"]:
			now[str(state.get("active_slot", ""))] = AbilityRules.dozing_at(host.memory_wait.playback_frames(), int(state.get("tick", 0)))
		elif host.sim.has_method("friend_dozing"):
			now[str(host.sim.get("memory_slot"))] = host.sim.friend_dozing()
	var actors: Variant = host.world.get("actors") if is_instance_valid(host.world) else null
	if not actors is Dictionary: return
	var reduced := bool(host.settings.get("reduced_motion", false))
	for slot: String in _recorded_dozes.keys() + now.keys():
		var actor: Variant = actors.get(slot)
		var asleep: bool = bool(now.get(slot, false))
		if asleep:
			_recorded_dozes[slot] = true
			if is_instance_valid(actor) and actor.has_method("set_pose") and actor.pose() != &"doze": actor.set_pose(&"doze")
		elif _recorded_dozes.has(slot):
			_recorded_dozes.erase(slot)
			if is_instance_valid(actor) and actor.has_method("play_wake") and actor.pose() == &"doze":
				actor.play_wake(reduced)
				if is_instance_valid(host.soundscape) and not host.memory_wait.skipping: host.soundscape.play_fixed_cue("spirit_woke")

func _advance_throw_rings(delta: float) -> void:
	var winds := _shown_winds()
	if _throw_rings.is_empty() and winds.is_empty(): return
	var actors: Variant = host.world.get("actors") if is_instance_valid(host.world) else null
	if not actors is Dictionary: return
	var reduced := bool(host.settings.get("reduced_motion", false))
	AbilityFx.throw_rings(_throw_rings, winds, actors, (host.world as Node3D).global_basis, reduced)
	AbilityFx.advance_rings(_throw_rings, delta)

## The tick that took a Sleep: the pip dozes once the rules took it.
func begin_sleep() -> void:
	sleep_due = false
	var state: Dictionary = host.sim.snapshot()
	if not ("ability:%s:%s" % [AbilityCatalog.SLEEP, str(state.get("active_slot", ""))]) in state.get("events", []): return
	host.memory_wait.sleep(state)
	host._update_hud(state)

## The ability button for `state`: the live pip's worn ability while it plays.
func show_ability(state: Dictionary) -> void:
	if not host.controls.has_method("show_ability"): return
	var view: Dictionary = state.get("abilities", {}).get(str(state.get("active_slot", "")), {}) if host.mode == "play" and host.running else {}
	if view.is_empty():
		# A pause keeps an open aim for the resume; a turn that is over ends it.
		if host.mode != "paused": close_throw_aim()
		host.controls.show_ability({})
		return
	var dozing: bool = host.memory_wait.sleeping()
	host.controls.show_ability(view, dozing, throw_aiming())

## The action button (Put down and the rest) and Finish grey out through their shared
## state (context_action "enabled", and can_commit, can_pass and can_end_early) for the
## whole of a throw's aim, and come back once it is thrown.
func hold_action_while_aiming(display: Dictionary) -> Dictionary:
	if not throw_aiming(): return display
	var held := display.duplicate()
	var action: Variant = display.get("context_action")
	if action is Dictionary:
		held.context_action = (action as Dictionary).duplicate()
		held.context_action.enabled = false
	for finish: String in ["can_commit", "can_pass", "can_end_early"]: held[finish] = false
	return held

func throw_aiming() -> bool:
	if not is_instance_valid(host.controls): return false
	var aim: Variant = host.controls.get("throw_aim")
	return is_instance_valid(aim) and (aim as Object).has_method("aiming") and bool(aim.aiming())

## A turn that is over or begins again ends an open aim with no throw (never the player's choice).
func close_throw_aim() -> void:
	if throw_aiming(): host.controls.throw_aim.close()
