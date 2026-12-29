extends RefCounted
## World kit: how a moment lands. One short list of named impacts (FEELS), each with its shake, dust,
## squash and buzz, and one call to play one: `play(feel, spots, strength, extra)`. Every world has one
## (island_world `impacts`), so nothing shakes, puffs or buzzes for an impact beside it.
##
## Most of it asks for itself: EVENTS says which of the simulation's events land and how, big pieces come
## through island_world note_big_change (kit/big_change.gd says which, and how heavy), and the worlds play
## a splash and the goal. A level writes nothing. A new event is one row in EVENTS.
##
## Everything is presentation: it reads the shown snapshot, never the engines. How much of an impact is
## left: its strength, less the farther it is from the middle of the view (share), and MEMORY of it when
## a memory or the friend's played back turn did it. Reduce motion takes the shake and the squash and
## stills the dust; Haptics off takes the shake (as for every big change) and the buzz. The view's own cap
## (BigChange.SHAKE.most) holds however many land at once. Nothing is due, nothing runs: moving() is false.
const AbilityFx = preload("res://presentation/kit/ability_fx.gd")
const BigChange = preload("res://presentation/kit/big_change.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")

## shake: strength of the kick (1 is BigChange.SHAKE.size); seconds: how long it settles; dust: the puff's
## size (m, 0 none); squash: how far a body gives (Motion.squash); ms and amplitude: the buzz (0 ms none);
## far: the share left for one far off screen.
const FEELS := {
	&"soft": {"shake": 1.4, "seconds": 0.25, "dust": 0.6, "squash": 0.08, "ms": 10, "amplitude": 0.2, "far": 0.0},
	&"thud": {"shake": 2.8, "seconds": 0.35, "dust": 0.85, "squash": 0.13, "ms": 18, "amplitude": 0.35, "far": 0.2},
	&"slam": {"shake": 3.4, "seconds": 0.45, "dust": 1.2, "squash": 0.16, "ms": 28, "amplitude": 0.5, "far": 0.4},
	&"rumble": {"shake": 2.0, "seconds": 0.9, "dust": 0.0, "squash": 0.0, "ms": 40, "amplitude": 0.2, "far": 0.5},
	&"cheer": {"shake": 2.6, "seconds": 0.4, "dust": 0.8, "squash": 0.0, "ms": 35, "amplitude": 0.4, "far": 1.0},
}
## The simulation's events that land (their part before the ":"), where ("item" its item, "pip" the pip it
## names, "live" the pip playing) and how strong. "buzz" false: the press or the cue buzzes already.
const EVENTS := {
	"item_landed": {"feel": &"soft", "at": "item", "strength": 0.8},
	"item_bonked": {"feel": &"thud", "at": "item", "strength": 0.7},
	"item_caught": {"feel": &"soft", "at": "item", "strength": 0.6, "dust": false, "buzz": false},
	"dropped": {"feel": &"soft", "at": "pip", "strength": 0.8},
	"drop": {"feel": &"thud", "at": "live", "strength": 0.6},
	"knocked": {"feel": &"thud", "at": "victim", "strength": 1.0, "dust": false},
	"tipped": {"feel": &"thud", "at": "victim", "strength": 1.0, "dust": false},
	"landed": {"feel": &"soft", "at": "pip", "strength": 0.6},
	"jump": {"feel": &"soft", "at": "pip", "strength": 0.5, "shake": false, "squash": false, "buzz": false},
	"on_head": {"feel": &"thud", "at": "friend", "strength": 0.6, "dust": false},
	"boosted": {"feel": &"thud", "at": "friend", "strength": 0.8, "dust": false},
}
## A jump that comes down less than this (m) only puffs and squashes; farther, it is a thud, whole at HARD_FALL.
const EASY_FALL := 1.6
const HARD_FALL := 3.0
## What is left of an impact a memory made.
const MEMORY := 0.5
## A piece moves within this many ticks of the live pip's own press or step: it moved it (a crossing holds
## on for runtime.gd CLOSING_GRACE_TICKS after its pad is let go).
const OWN_TICKS := 30
## A tick (s): what lands sooner lands in the one just shown.
const TICK := 1.0 / 30.0
## How far from the middle of the view (in view heights) an impact is whole, and where only its "far" is left.
const NEAR := 0.7
const FAR := 1.8
## The far share of a big piece setting off.
const START_FAR := 0.4
## Below this share nothing shows and below this strength nothing buzzes.
const LEAST := 0.05
## Impacts waiting at once, and puffs drawn at once (a phone's cap; the oldest gives way).
const WAITING := 8
const PUFFS := 4
## A thing's squash: how long, how many times a second and how quickly it settles.
const SQUASH_SECONDS := 0.5
const SQUASH_RATE := 3.0
const SQUASH_FADE := 8.0

var _world: Node3D
var _due: Array[Dictionary] = []
var _puffs: Array[RefCounted] = []
var _next_puff := 0
## Things giving under an impact: {"node", "scale", "age", "amount"}. Pips squash themselves.
var _giving: Array[Dictionary] = []
## The last tick's: the memory's slot, whether the turn shown is the friend's played back.
var _memory := ""
var _watching := false
## An immediate present (a reset, a seek, a skip's end) places things; nothing lands until time moves again.
var _placing := false
## Slot -> what it carried last tick, and the top (cm) of the jump it is in; item -> who threw it.
var _carried: Dictionary = {}
var _tops: Dictionary = {}
var _threw: Dictionary = {}

func _init(world: Node3D) -> void:
	_world = world

func clear() -> void:
	_due.clear()
	for entry: Dictionary in _giving: _rest(entry)
	_giving.clear()
	_tops.clear()
	_threw.clear()

## Start of every present.
func begin(immediate: bool) -> void:
	_placing = immediate
	if immediate:
		clear()
		# What landed before the jump is over, its dust and its shake too.
		for puff: RefCounted in _puffs: puff.end()
		if is_instance_valid(_world.camera_exploration): _world.camera_exploration.settle()

## Plays `feel` at `spots` (a global point, an Array of them, or null for all round) `strength` strong.
## `extra`: "after" (s until it lands), "body" (what gives: pips or things, an Array), "slot" (the pip whose
## it is; left out, a piece's, which note() settles), "both" (true: it is everyone's, never a memory's),
## "under" (a pip: it lands wherever that is by then), "seed" (which way it leans), "seconds" and "far" (instead of the feel's), "shake", "dust", "buzz" (false for none).
func play(feel: StringName, spots: Variant = null, strength: float = 1.0, extra: Dictionary = {}) -> void:
	if _placing or strength <= 0.0 or not FEELS.has(feel): return
	var points: Array = spots if spots is Array else [] if spots == null else [spots]
	var left := maxf(float(extra.get("after", 0.0)), 0.0)
	# Several waters rising on one control are one rumble.
	if points.is_empty():
		for entry: Dictionary in _due:
			if entry.feel == feel and entry.points.is_empty() and is_equal_approx(entry.left, left):
				entry.strength = maxf(entry.strength, strength)
				return
	if _due.size() >= WAITING: _due.pop_front()
	_due.append({"feel": feel, "points": points, "strength": strength, "left": left, "extra": extra, "settled": extra.has("slot") or extra.has("both")})

## A big piece (kit/big_change.gd) `gain` heavy sets off and gets there in `seconds`: a soft start, and a
## slam or a thud at the end, by its weight. One with no end to hit (water) rumbles as it goes.
func big_change(kind: String, id: String, direction: int, gain: float, seconds: float, spots: Array) -> void:
	var seed := BigChange.seed_of(kind, id, direction)
	var last := 0.0 if _world.reduced_motion else clampf(seconds, 0.0, BigChange.END_MOST)
	if kind in BigChange.RUMBLES:
		play(&"rumble", null, gain, {"seed": seed, "seconds": clampf(last, 0.5, BigChange.SHAKE.max_seconds)})
		return
	# A light piece (0.3) still moves the view a pixel or two; the weights' order stays.
	var felt := sqrt(clampf(gain, 0.0, 1.0))
	# Felt wherever the piece is, off screen too.
	play(&"soft", spots, felt, {"seed": seed, "dust": false, "buzz": false, "far": START_FAR})
	# Its weight picks the end's shake and its sound together.
	var heavy := gain >= BigChange.SLAM_HEFT
	play(&"slam" if heavy else &"thud", spots, felt, {"seed": seed ^ 0x5bd1, "after": last, "dust": direction > 0, "cue": "end_heavy" if heavy else "end_soft"})

## A tick as the world shows it: its events land, and the pieces that moved in it are settled as the live
## pip's (`own`) or the memory's. `watching`: the friend's turn is played back. `buzzed`: the tick's press
## or cue buzzes already, so what lands now does not.
func note(state: Dictionary, own: bool, watching: bool = false, buzzed: bool = false) -> void:
	_watching = watching
	_memory = ""
	var players: Dictionary = state.get("players", {})
	for slot: String in players:
		if bool(players[slot].get("ghost", false)): _memory = slot
	for entry: Dictionary in _due:
		if not entry.settled:
			entry.settled = true
			if not own: entry.strength *= MEMORY
		# A second buzz would cut the first one off (the goal's bloom, a press).
		if buzzed and entry.left < TICK: entry.quiet = true
	var events: Array = state.get("events", [])
	if not events.is_empty() and not _placing: _land(state, players, events, buzzed)
	for slot: String in players:
		var player: Dictionary = players[slot]
		_carried[slot] = player.get("carrying", "")
		# In low gravity (its snapshot says where it would come down) a jump's top is how hard it lands.
		if player.has("under"):
			_tops[slot] = maxi(int(_tops.get(slot, -100000)), int(player.get("height", 0))) if not (player.get("air", []) as Array).is_empty() else int(player.get("height", 0))

func _land(state: Dictionary, players: Dictionary, events: Array, buzzed: bool) -> void:
	for event: Variant in events:
		var tag := str(event)
		var id := tag.get_slice(":", 1) if tag.contains(":") else ""
		var head := tag.get_slice(":", 0)
		if head == "item_thrown":
			for slot: String in _carried:
				if _carried[slot] == id: _threw[id] = slot
			continue
		if not EVENTS.has(head): continue
		var row: Dictionary = EVENTS[head]
		var feel: StringName = row.feel
		var strength := float(row.strength)
		var extra := {"dust": row.get("dust", true), "buzz": not buzzed and row.get("buzz", true), "seed": tag.hash()}
		var slot := id
		var body: Node3D
		match str(row.at):
			"item":
				body = _world.item_node(id) if _world.has_method("item_node") else null
				slot = str(_threw.get(id, ""))
				if head == "item_caught":
					for holder: String in players:
						if str(players[holder].get("carrying", "")) == id: slot = holder
					# The pip that caught it gives; the thing sits on its head.
					body = _world.actors.get(slot)
			"live": slot = str(state.get("active_slot", ""))
			"victim": slot = str(state.get("drowned", {}).get("slot", ""))
			"friend": body = _world.actors.get("p1" if id == "p0" else "p0")
		if body == null and str(row.at) != "item": body = _world.actors.get(slot)
		if body == null or not body.is_inside_tree(): continue
		if head == "landed":
			# On the friend's head the friend feels it, not the floor.
			if events.has("on_head:" + id): extra.dust = false
			var fall := float(int(_tops.get(id, 0)) - int(players[id].get("height", 0))) / 100.0 if _tops.has(id) else 0.0
			if fall < EASY_FALL: extra.merge({"shake": false, "buzz": false}, true)
			else:
				feel = &"thud"
				strength = clampf(fall / HARD_FALL, 0.5, 1.0)
			# The pip is drawn a tick behind: it puffs under its feet, as they come down.
			extra.merge({"after": TICK, "under": body})
		if not row.get("shake", true): extra.shake = false
		extra.slot = slot
		extra.body = [body] if row.get("squash", true) else []
		play(feel, body.global_position, strength, extra)

func moving() -> bool:
	if _placing or not _due.is_empty() or not _giving.is_empty(): return true
	for puff: RefCounted in _puffs:
		if puff.busy: return true
	return false

## Each frame while moving(): what is due lands, the puffs and the squashes go on.
func advance(delta: float) -> void:
	_placing = false
	var step := maxf(delta, 0.0)
	for puff: RefCounted in _puffs:
		if puff.busy: puff.advance(step)
	for index in range(_giving.size() - 1, -1, -1):
		if not _give(_giving[index], step): _giving.remove_at(index)
	var buzz := 0.0
	var felt := {}
	var end := {}
	for index in range(_due.size() - 1, -1, -1):
		var entry := _due[index]
		entry.left -= step
		if entry.left > 0.0: continue
		_due.remove_at(index)
		var strength := _hit(entry)
		var feel: Dictionary = FEELS[entry.feel]
		# Heard whether or not it shakes (Haptics off, Reduce motion, far off screen).
		if entry.extra.has("cue") and (end.is_empty() or entry.extra.cue == "end_heavy"): end = entry
		if not entry.has("quiet") and entry.extra.get("buzz", true) and strength * float(feel.amplitude) > buzz:
			buzz = strength * float(feel.amplitude)
			felt = feel
	# One end's sound a frame, the heaviest.
	if not end.is_empty(): _world.sounded.emit(end.extra.cue, int(end.extra.seed) & 3, null if end.points.is_empty() else end.points[0])
	# One buzz a frame, the strongest.
	if buzz >= LEAST and _world.big_change_haptic.is_valid(): _world.big_change_haptic.call(int(felt.ms), minf(buzz, 1.0))

## Lands `entry`: its shake, dust and squash. Returns how strong it was felt.
func _hit(entry: Dictionary) -> float:
	var rig: Node = _world.camera_exploration
	if not is_instance_valid(rig) or not rig.takes_kicks(): return 0.0
	var feel: Dictionary = FEELS[entry.feel]
	var extra: Dictionary = entry.extra
	var strength: float = entry.strength
	if is_instance_valid(extra.get("under")) and extra.under.is_inside_tree(): entry.points = [extra.under.global_position]
	if _watching or (extra.has("slot") and extra.slot == _memory and not _memory.is_empty()): strength *= MEMORY
	var near := 1.0
	if not entry.points.is_empty():
		var away := INF
		for point: Vector3 in entry.points: away = minf(away, distance(rig, point))
		near = share(away, float(extra.get("far", feel.far)))
	strength *= near
	if near < LEAST: return 0.0
	if extra.get("shake", true) and _world.big_change_shake and not _world.reduced_motion:
		# A turn that goes quicker shakes as strongly at most, and settles that much sooner; the sway itself keeps its beat.
		rig.kick(strength * float(feel.shake), int(extra.get("seed", 0)), float(extra.get("seconds", feel.seconds)) / maxf(PlaybackPace.of(_world), 1.0))
	if extra.get("dust", true) and float(feel.dust) > 0.0:
		for point: Vector3 in entry.points: _puff(point, float(feel.dust) * lerpf(0.6, 1.0, minf(strength, 1.0)))
	if not _world.reduced_motion:
		for body: Variant in extra.get("body", []):
			if is_instance_valid(body): _squash(body, float(feel.squash) * minf(strength, 1.0))
	return strength

## How far `point` (global) is from the middle of the view `rig` moves, in view heights, wherever the
## player has moved it to.
static func distance(rig: Node, point: Vector3) -> float:
	var camera: Camera3D = rig.camera
	var local := camera.global_transform.affine_inverse() * point
	return (Vector2(local.x, local.y) / maxf(camera.size, 0.01) - rig.pan).length() / rig.zoom_ratio

## What is left of an impact `away` view heights off, down to `far` of it.
static func share(away: float, far: float) -> float:
	return lerpf(1.0, far, smoothstep(NEAR, FAR, away))

## Dust from the kit's few puffs, made the first time one is needed and played again after.
func _puff(at: Vector3, size: float) -> void:
	var parent: Node3D = _world.terrain
	if not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var spot := parent.to_local(at)
	# A stage built anew took its puffs with it.
	for index in range(_puffs.size() - 1, -1, -1):
		var puff := _puffs[index]
		if is_instance_valid(puff.root) and puff.root.get_parent() == parent and puff.reduced() == _world.reduced_motion: continue
		if is_instance_valid(puff.root): puff.root.queue_free()
		_puffs.remove_at(index)
	if _puffs.size() < PUFFS and not _puffs.any(func(puff: RefCounted) -> bool: return not puff.busy):
		_puffs.append(AbilityFx.kept_dust(parent, spot, size, _world.reduced_motion))
		return
	var free := _puffs.find_custom(func(puff: RefCounted) -> bool: return not puff.busy)
	if free < 0:
		_next_puff = (_next_puff + 1) % _puffs.size()
		free = _next_puff
	_puffs[free].again(spot, size)

func _squash(body: Node3D, amount: float) -> void:
	if body.has_method("play_squash"):
		body.play_squash(amount)
		return
	for entry: Dictionary in _giving:
		if entry.node == body:
			entry.age = 0.0
			entry.amount = amount
			return
	_giving.append({"node": body, "scale": body.scale, "drawn": body.scale, "age": 0.0, "amount": amount})

## One frame of a thing's squash. False once it is over (or taken up again: its holder sizes it then).
func _give(entry: Dictionary, step: float) -> bool:
	if not is_instance_valid(entry.node) or not (entry.node.scale.is_equal_approx(entry.drawn) or entry.node.scale.is_equal_approx(entry.scale)): return false
	entry.age += step
	if entry.age >= SQUASH_SECONDS:
		_rest(entry)
		return false
	entry.node.scale = (entry.scale as Vector3) * Motion.squash(Motion.settle(entry.age, entry.amount, SQUASH_RATE, SQUASH_FADE))
	entry.drawn = entry.node.scale
	return true

func _rest(entry: Dictionary) -> void:
	if is_instance_valid(entry.node): entry.node.scale = entry.scale
