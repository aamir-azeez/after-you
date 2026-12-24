extends RefCounted
## Open turns: the live pip's worn ability (core/physical/abilities.gd) as the level screen plays it: the level's kept
## ability, the ability button, the Throw's aim, Sleep's doze and what the abilities show.
##
## Host contract (relay_preview.gd): sim, world, settings, controls, mode, running, backgrounded, soundscape,
## memory_wait, journey, online_session, chapter_key, _room_context_lost, _facing_move; calls _toast(), _update_hud(),
## _pairs() and _hard_on().
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Journey = preload("res://services/relay_journey.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const AbilityRules = preload("res://core/physical/abilities.gd")
const AbilityFx = preload("res://presentation/kit/ability_fx.gd")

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
var sleep_due := false

func _init(screen: Node) -> void:
	host = screen

## The live pip's worn ability (services/ability_equip.gd) on its turn's first
## tick, and a use the ability button or the Throw's aim made, on `input`.
func with_ability(input: Dictionary) -> Dictionary:
	if not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return input
	var worn: Dictionary = kept_ability() if Journey.tick_of(host.sim) == 0 else {}
	if worn.is_empty() and ability_press == null: return input
	if not worn.is_empty(): input[AbilityRules.WORN] = worn
	if ability_press != null: input[AbilityRules.USE] = ability_press
	ability_press = null
	return input

## The ability this level keeps (AbilityEquip.in_level), the one the rules, the ability button and the pip's back item all use.
func kept_ability() -> Variant:
	if host.sim == null or not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return null
	var key := _ability_level_key()
	if not _ability_level_seen:
		_ability_level_seen = true
		if _level_unbegun(): AbilityEquip.release_level(key)
	return AbilityEquip.in_level(key)

func kept_ability_id() -> String:
	var kept: Variant = kept_ability()
	return str(kept.get("id", "")) if kept is Dictionary else ""

## The first Record after the worn ability changed from the one this level keeps says so once (a pop-up, PlayerCopy.ABILITY_NEW_GAME_NOTE).
func note_ability_change() -> void:
	if kept_ability() == null or not AbilityEquip.change_note_due(_ability_level_key()): return
	host._toast(PlayerCopy.ABILITY_NEW_GAME_NOTE)

## A level this screen opens that nothing was played or saved in yet, or that is finished, is new: it takes the ability
## worn now. Everything else (a retry, a taken-back turn, the next stage, a resume) keeps the one it started with.
func _level_unbegun() -> bool:
	if host.journey.chapter_complete(): return true
	return host._pairs().is_empty() and (host.online_session != null or not host.journey.has_draft())

## The solo chapter went back to its first stage (Start over): its next ability ask is a new level's.
func ability_level_restarted() -> void:
	_ability_level_seen = false

## The level the worn ability is kept for (AbilityEquip.in_level): this chapter in its room, or its solo
## run (the hard run is its own).
func _ability_level_key() -> String:
	var run := "room-" + str(host.journey.snapshot().get("room_id", "")) if host.online_session != null else ("hard" if host._hard_on() else "solo")
	return host.chapter_key + "|" + run

## The ability button: Sleep dozes through the friend's replay (and a tap
## while dozing wakes), Swap is armed for the hand-over, Throw opens its aim.
## A lifesaver is never tapped.
func request_ability() -> void:
	if not host.running or host.backgrounded or host.mode != "play" or host._room_context_lost: return
	if host.memory_wait.sleeping():
		host.memory_wait.wake_up()
		host._update_hud(host.sim.snapshot())
		return
	if throw_aiming():
		host.controls.throw_aim.cancel()
		return
	if host.memory_wait.waiting() or ability_press != null or not host.sim.has_method("ability_ready") or not host.sim.ability_ready(): return
	if refuse_without_item(): return
	var slot := str(host.sim.get("active_slot"))
	match str(host.sim.ability_view().get(slot, {}).get("id", "")):
		AbilityCatalog.SLEEP:
			ability_press = []
			sleep_due = true
		AbilityCatalog.SWAP:
			ability_press = []
		AbilityCatalog.THROW:
			var actors: Variant = host.world.get("actors")
			if not actors is Dictionary or not actors.has(slot): return
			host.controls.throw_aim.path_of = throw_path.bind(slot)
			host.controls.throw_aim.start(host.world, host.world.camera, actors[slot], _aim_facing(actors[slot]))
			host._update_hud(host.sim.snapshot())

## Whole degrees (0 along +x, 90 along +z) the pip `actor` faces, where its aim's cone
## opens: its own facing (spirit_visual.gd facing_target, a yaw from +z), so each pip's
## cone follows that pip, never the last stick push; the stick's way for an actor without one.
func _aim_facing(actor: Node) -> int:
	var yaw: Variant = actor.get("facing_target")
	if not yaw is float: return int(round(rad_to_deg(host._facing_move.angle())))
	return posmod(int(round(rad_to_deg(atan2(cos(yaw), sin(yaw))))), 360)

## An ability that takes an item, tapped with empty hands: the locked cue, the button's
## item hint and a toast that says why, and nothing else (no aim, no charge, no recorded
## use). True when it did.
func refuse_without_item() -> bool:
	var slot := str(host.sim.get("active_slot"))
	if not AbilityCatalog.needs_item(str(host.sim.ability_view().get(slot, {}).get("id", ""))) or not host.sim.has_method("holds_item") or host.sim.holds_item(slot): return false
	if is_instance_valid(host.soundscape): host.soundscape.play_fixed_cue("control_locked")
	host.controls.hint_item(bool(host.settings.get("reduced_motion", false)))
	host._toast(PlayerCopy.ABILITY_NEEDS_ITEM)
	return true

## The aim's own blips and swish, on this room's soundscape (the thrower hears them; no recording has them).
func throw_aim_sounded(cue: String, lift: int) -> void:
	if is_instance_valid(host.soundscape): host.soundscape.play_fixed_cue(cue, 0, lift)

## The flight `slot`'s throw (power, dir) would make now, for the aim to draw: the
## simulation's own flight (simulation.gd throw_path, the one the throw flies by) where
## this world draws the item on it (journey_world.gd throw_path_points).
func throw_path(power: int, dir: int, slot: String) -> Dictionary:
	return host.world.throw_path_points(host.sim.throw_path(slot, power, dir))

## An aimed throw a tick did not take (the pip dozes or the friend's turn runs fast): it
## never fires later from somewhere else. Sleep's and Swap's presses ([]) keep.
func drop_throw_press() -> void:
	if ability_press is Array and (ability_press as Array).size() == 2: ability_press = null

## The stick's `move` for this tick: none while the pip aims and on the tick it throws, so it
## stands still (no walk, no press) and the throw leaves from where the arc and marker were
## drawn: they are the flight from where the pip stands in the rules. A deck or a shove can
## still carry it while it aims, and the aim, asked again every frame, goes with it.
func throw_still(move: Vector2) -> Vector2:
	return Vector2.ZERO if throw_aiming() or throw_due() else move

## Whether an aimed throw waits for the next tick (its use goes on that tick's input).
func throw_due() -> bool:
	return ability_press is Array and (ability_press as Array).size() == 2

func throw_aimed(power: int, dir: int) -> void:
	if host.running and host.mode == "play" and ability_press == null: ability_press = [power, dir]

## A cancelled aim is the Throw's use with no numbers: the item stays in hand and the
## rest starts as for a throw (core/physical/abilities.gd).
func throw_cancelled() -> void:
	if host.running and host.mode == "play" and ability_press == null: ability_press = []

## Where each pip stands now ({slot: position}), only while the rules wear abilities.
func actor_spots() -> Dictionary:
	var spots := {}
	var actors: Variant = host.world.get("actors") if is_instance_valid(host.world) else null
	if not actors is Dictionary or not host.sim.has_method("wears_abilities") or not host.sim.wears_abilities(): return spots
	for slot: Variant in actors:
		if is_instance_valid(actors[slot]): spots[slot] = (actors[slot] as Node3D).position
	return spots

## The tick's ability moments (kit/ability_fx.gd): the swap's sparkle where each pip
## left and where it arrived, the lifesaver's pop round the pip it saved, the hurrah of a pip that got something. Shown in every
## mode the event happens in (live, a friend's replay, the memory), never part of the rules.
func ability_effects(state: Dictionary, before: Dictionary) -> void:
	if before.is_empty(): return
	var actors: Dictionary = host.world.get("actors")
	var reduced := bool(host.settings.get("reduced_motion", false))
	for event: Variant in state.get("events", []):
		var tag := str(event)
		if tag == "swapped":
			for slot: Variant in before:
				var pip := actors[slot] as Node3D
				for at: Vector3 in [before[slot], pip.position]:
					_ability_bursts.append(AbilityFx.start(AbilityFx.SWAP, pip.get_parent(), at, 0.5, reduced))
		elif tag.begins_with("lifesaved:"):
			var slot := tag.get_slice(":", 1)
			if actors.has(slot) and is_instance_valid(actors[slot]):
				var pip := actors[slot] as Node3D
				_ability_bursts.append(AbilityFx.start(AbilityFx.POP, pip.get_parent(), pip.position, 0.5, reduced))
		elif tag.begins_with("hurrah:"):
			var slot := tag.get_slice(":", 1)
			if actors.has(slot) and is_instance_valid(actors[slot]): actors[slot].play_hurrah(reduced)

	if host.sim.has_method("wears_abilities") and host.sim.wears_abilities() and host.world.has_method("item_node"):
		_ability_bursts.append_array(AbilityFx.throw_bursts(state.get("events", []), _throw_trails, Callable(host.world, "item_node"), reduced))

func advance_ability_bursts(delta: float) -> void:
	for index in range(_ability_bursts.size() - 1, -1, -1):
		if not _ability_bursts[index].advance(delta): _ability_bursts.remove_at(index)
	_advance_throw_rings(delta)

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
	# The controls are built a frame after the scene (_controls_due), so the first frames have none.
	var aiming: bool = is_instance_valid(host.controls) and host.controls.throw_aim.aiming()
	if _throw_rings.is_empty() and _throw_winds.is_empty() and not aiming: return
	var winds := _throw_winds.duplicate()
	if host.running and host.mode == "play" and aiming: winds[str(host.sim.get("active_slot"))] = host.controls.throw_aim.wind()
	if not host.running: winds = {}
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
		host.controls.show_ability({}, false)
		return
	var dozing: bool = host.memory_wait.sleeping()
	var id := str(view.get("id", ""))
	var cancel := throw_aiming()
	var usable: bool = dozing or cancel or (not host.memory_wait.waiting() and ability_press == null and host.sim.ability_ready() and id != AbilityCatalog.LIFESAVER)
	host.controls.show_ability(view, usable, dozing, cancel)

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
