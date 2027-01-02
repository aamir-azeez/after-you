extends RefCounted
## The wait at the end of a second turn: the live spirit has done its part
## (rung the bell, planted the seed, lit the court) and its friend's memory is
## still playing. Every chapter screen and replay that steps a recorded turn
## feeds its ticks through one of these, so the wait looks and sounds the same
## live, after a retry, in a resumed draft and in every replay.
##
## While the memory plays on, the finished spirit dozes by its goal and the
## camera follows the memory. When the memory ends (the tick the simulation
## completes the stage) the spirit wakes with a start, and only then does the
## goal ring: its cue, the goal's glow and the celebration were held back from
## the press. A seed goes the same way: the spirit dozes still holding it, and
## the seed goes in (the planting beat, its cue) only after the wake. The
## press itself is simulated and recorded as usual.
##
## Presentation only. The simulation is stepped exactly as before; this reads
## its snapshots and changes what the world is shown and when held cues sound.
## A held cue keeps the pitch it got at the press (Soundscape.consume_turn_events
## works out its identity on that tick), so it sounds the same everywhere.

## Goal events that ring. Their cue waits for the friend; other goal events
## (a lens fitted) are placements and sound at once.
const RING_EVENTS := ["bell", "loft_opened", "court_activated", "beacon_lit", "tower_anchored"]
## A seed planted or placed in the relay. The seed stays in the spirit's hands
## through the wait (shown_state), so its cue waits with it.
const SEED_EVENTS := ["garden_bloomed", "relay_filled"]
## Outcome flags that mean the second spirit's part is done, for engines whose
## snapshot has no objective_done (the relay and First Steps).
const OBJECTIVE_OUTCOMES := ["placed_relay", "planted_seed", "reached_loft"]
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
## The live pip's own presses buzz the phone lightly (control_feels.gd).
const ControlFeels = preload("res://presentation/control_feels.gd")
const Abilities = preload("res://core/physical/abilities.gd")
const TICK_RATE := 30.0
## Hold to fast-forward plays up to this many ordinary ticks per physics tick.
const FAST_FORWARD_TICKS := 4
## Sleep: how long a doze lasts (seconds), from the tick it starts. It ends then,
## or on a tap or Skip, whether or not the friend's replay is still playing.
const SLEEP_SECONDS := Abilities.SLEEP_SECONDS
## Fast-forward stops stepping for this frame once this much time is spent
## (a heavy chapter on a slow phone), so the screen keeps drawing. Only how
## fast the wait goes by changes; the ticks are the same.
const STEP_BUDGET_USEC := 8000
## Skip to end may spend this much of one rendered frame stepping the memory.
## Nothing on screen is played then, so it takes more of the frame than
## Fast-forward, yet a frame still ends within one 30 Hz tick on a desktop.
## Physics ticks that catch up after a slow frame share it.
const SKIP_BUDGET_USEC := 16000
## What a fast-forwarded or skipped tick feeds the simulation: no movement and
## no press, as a still player at normal speed would.
const STILL_INPUT := {"move_x": 0.0, "move_z": 0.0, "interact": false}

## The world being shown, the soundscape playing the turn, and how this screen
## shows a state (it may relabel badges first). Set once by the owner.
var world: Node
var soundscape: Node
var present_state: Callable
var reduced_motion := false

var _role := ""
var _prior_end := 0
## Tick at which the objective was first seen done; -1 before.
var _objective_tick := -1
var _waiting := false
## Set while a tick is stepped without being heard (step_silently): a wake then makes no sound.
var _silent := false
var _tick := 0
## The memory ended after a wait; seconds since, while the ring is pending.
var _arrived := false
var _arrival_age := 0.0
## Goal visuals and cues are being held back.
var _holding := false
var _live_key := ""
var _memory_key := ""
var _last_state: Dictionary = {}
var _feels := ControlFeels.new()
## The seed as the live spirit last carried it (the snapshot's own "seed"),
## shown in its hands while the goal is held; {} in a chapter without a seed.
var _carried_seed: Dictionary = {}
## The hold ends right after this tick is shown (Reduce motion, or a turn
## that ran out before the memory ended).
var _ring_after_present := false
## Set once a wait has happened in this turn (tests and captures read it).
var waited := false
var rings_released := 0
## Open turns: the live pip ended its turn while the memory still played
## (end_early), at `_early_tick`. It waits as a pip early to its goal does.
var _ended_early := false
var _early_tick := -1
## Open turns: the pip dozes from the Sleep ability (sleep) and wakes to play on.
var _sleeping := false
## The tick a doze ends at (sleep): its start plus SLEEP_SECONDS.
var _sleep_end := -1
## Open turns: the live pip only rides a cart's deck along (the snapshot's "riding": it can't step off now) with nothing
## pressed for RIDE_IDLE ticks, and dozes until the deck has stood RIDE_LANDED ticks where it could step off (one, in
## Fast-forward and Skip, which never pass a landing), a touch of the controls (note_input), or the end of the friend's
## replay. Then it plays on.
const RIDE_IDLE := 20
const RIDE_LANDED := 12
var _riding := false
var _idle := 0
var _landed := 0
## Ticks are stepped faster than they play (fast_forward_tick, skip_tick).
var _hurried := false
## Carry-over turns (begin): the friend's replay beside this turn is the rest
## of their turn, and the stage ends the moment both pips are at the lit goal.
## A live pip there first (objective_done: its own part) dozes while the
## replay plays on; if the replay ends with the friend elsewhere it wakes and
## plays on, and if it walks off the goal the wait lets go.
var _carried := false
## Carry-over turns (begin_playback): the friend's turn playing before this
## turn's hand-off, from its start, stepped through its recorded inputs.
var _watching := false
var _frames: Array = []
## A replay of a recorded turn (begin_replay): the preview of your own turn or a
## saved one, stepped through its recorded inputs `_replay_end` of them. The
## doze and its ring work as in the turn itself; Fast-forward and Skip to end
## run the whole replay through the same steppers as a wait.
var _replaying := false
var _replay_end := 0
## Skip to end is under way (see skip_tick).
var skipping := false
## Skip to end has begun, or goes on: what the turn had said and shown goes at once.
signal skipped
## The player's Always skip waits: the screen presses its own Skip to end as
## soon as a live wait is under way (auto_skip_due). Set by the screen.
var auto_skip := false
## This screen's frame budgets for Fast-forward and for Skip (tests vary them).
var step_budget_usec := STEP_BUDGET_USEC
var skip_budget_usec := SKIP_BUDGET_USEC
## The clock those budgets read: microseconds, and the rendered frame. Tests
## drive their own, so a budget check counts ticks exactly.
var clock_usec := Callable(Time, "get_ticks_usec")
var clock_frame := Callable(Engine, "get_process_frames")
## The rendered frame Skip last stepped in, the time it spent there, and
## the frame it last showed the world in (once a frame is enough).
var _skip_frame := -1
var _skip_spent_usec := 0
var _skip_shown_frame := -1

## A recorded turn starts at tick zero. `prior_ticks` is the length of the
## memory being followed; a first turn has none and never waits. `carried`: a
## turn of carry-over turns (OpenTurnStore.carried), whose memory is the rest
## of the friend's turn (OpenTurnStore.replay_ticks).
func begin(role: String, prior_ticks: int, carried: bool = false) -> void:
	# The spirit that dozed in the turn before wakes before its key is cleared:
	# in the next turn it may be the friend, who never dozes while it moves.
	_release_world()
	_role = role
	_prior_end = maxi(0, prior_ticks)
	_carried = carried
	_watching = false
	_frames = []
	_replaying = false
	_replay_end = 0
	_objective_tick = -1
	_waiting = false
	_doze(false)
	_tick = 0
	_arrived = false
	_arrival_age = 0.0
	_holding = false
	_ring_after_present = false
	_live_key = ""
	_memory_key = ""
	_last_state = {}
	_carried_seed = {}
	waited = false
	rings_released = 0
	skipping = false
	_ended_early = false
	_sleeping = false
	_sleep_end = -1
	_riding = false
	_idle = 0
	_landed = 0
	_early_tick = -1
	_feels.reset()
	if is_instance_valid(soundscape) and soundscape.has_method("drop_held_cues"): soundscape.drop_held_cues()

## Carry-over turns: the friend's turn plays before this turn's hand-off,
## `ticks` of it from its start, stepped through `frames`, its recorded inputs
## (playback_input). Nobody dozes: the turn shown is the friend's, so the
## camera follows them. Fast-forward and Skip to end run as in a wait; the
## playback is over (watching() true, waiting() false) at its last tick or
## when the turn shown ends, and the screen hands off with a fresh begin.
func begin_playback(ticks: int, frames: Array) -> void:
	begin("", ticks)
	_frames = frames
	_watching = true
	_waiting = _prior_end > 0

## A recorded turn replays (after begin): `frames` are its inputs from tick
## zero. Unlike begin_playback the live pip still dozes by the goal as it did
## in the turn; the replay is over (replaying() false) at its last tick or
## when its turn ends.
func begin_replay(frames: Array) -> void:
	_frames = frames
	_replay_end = frames.size()
	_replaying = _replay_end > 0

## True while a replay (begin_replay) has ticks left.
func replaying() -> bool:
	return _replaying

## How much of the replay is still ahead (1 to 0).
func replay_ratio() -> float:
	return clampf(float(_replay_end - _tick) / float(maxi(1, _replay_end)), 0.0, 1.0) if _replaying else 0.0

## Whether a Fast-forward or Skip has ticks to play: a wait, or a replay.
func has_ticks() -> bool:
	return _waiting or _replaying

## Whether this turn is the friend's playback before the hand-off.
func watching() -> bool:
	return _watching

## The input a playback steps next (its recorded one); still otherwise.
func playback_input() -> Dictionary:
	return _frames[_tick] if (_watching or _replaying) and _tick < _frames.size() else STILL_INPUT

## The recorded inputs a playback or replay steps (all of them, for the Throw's wind-up to read ahead); [] otherwise.
func playback_frames() -> Array:
	return _frames if _watching or _replaying else []

## The prior recording's length, read the same way on every screen.
static func prior_ticks(prior: Variant) -> int:
	return int(prior.get("duration_ticks", 0)) if prior is Dictionary else 0

## The player's Always skip waits setting ("skip_waits"), read the same way
## on every screen. Anything but a saved true is off.
static func skip_waits(settings: Dictionary) -> bool:
	var value: Variant = settings.get("skip_waits", false)
	return value is bool and value

## True when Always skip waits should press Skip to end now: a wait is
## under way and no skip is. Still true after a pause or a resumed draft.
func auto_skip_due() -> bool:
	return auto_skip and _waiting and not skipping and not _sleeping

## Open turns: the live pip ended its turn at `state` while the memory still
## plays. It dozes where it stands and the wait runs (Fast-forward, Skip to
## end) as for a pip early to its goal, until the memory is over.
func end_early(state: Dictionary) -> void:
	if _role != "b" or _waiting or state.is_empty(): return
	_tick = int(state.get("tick", _tick))
	_last_state = state
	_find_keys(state)
	if _tick >= _prior_end or bool(state.get("finished", false)): return
	_ended_early = true
	_early_tick = _tick
	waited = true
	_waiting = true
	_apply_wait()

## Open turns: whether this turn was ended early (end_early); set until the next begin.
func ended_early() -> bool:
	return _ended_early

## Open turns, the Sleep ability: the live pip dozes at `state` where it
## stands, at any moment of its turn (a friend's replay beside it or not), and
## the wait runs as for an early end, but the turn goes on: the pip wakes
## SLEEP_SECONDS later or on wake_up, whatever the friend's replay does, and
## plays on.
func sleep(state: Dictionary) -> void:
	if _waiting and not _riding or state.is_empty(): return
	_tick = int(state.get("tick", _tick))
	_last_state = state
	_find_keys(state)
	if bool(state.get("finished", false)) or bool(state.get("complete", false)): return
	_riding = false
	_sleeping = true
	_sleep_end = _tick + int(SLEEP_SECONDS * TICK_RATE)
	_early_tick = _tick
	_waiting = true
	_apply_wait()

## Whether the pip dozes from Sleep (sleep) now.
func sleeping() -> bool:
	return _sleeping

## The live pip's input this tick, before it is stepped: a touch of the controls ends a doze on a ride.
func note_input(input: Dictionary) -> void:
	var still := is_zero_approx(float(input.get("move_x", 0.0))) and is_zero_approx(float(input.get("move_z", 0.0))) and not bool(input.get("interact", false))
	_idle = _idle + 1 if still else 0
	if not still and _riding: wake_up()

## Whether the pip dozes on a ride now.
func riding() -> bool:
	return _riding

## Ends a doze (Sleep's, or a ride's) before the memory is over: the pip wakes and plays on.
func wake_up() -> void:
	if not _sleeping and not _riding: return
	_sleeping = false
	_riding = false
	_waiting = false
	skipping = false
	_wake()
	_release_world()

## A doze is over by itself (its time, the ride, or the stage closed under it): the pip wakes and plays on.
func _end_sleep() -> void:
	_sleeping = false
	_riding = false
	_wake()
	if not _holding: _release_world()

## True while the live spirit is done and the memory still plays.
func waiting() -> bool:
	return _waiting

## Seconds of memory left, and how much of the wait is still ahead (1 to 0).
func remaining_seconds() -> float:
	return maxf(0.0, float(_wait_end() - _tick)) / TICK_RATE if _waiting else 0.0

func remaining_ratio() -> float:
	if not _waiting: return 0.0
	var span := _wait_end() - (_early_tick if _ended_early or _sleeping or _riding else _objective_tick)
	return clampf(float(_wait_end() - _tick) / float(maxi(1, span)), 0.0, 1.0)

## The tick the wait ends at: a doze's own end (sleep), else the memory's.
func _wait_end() -> int:
	return _sleep_end if _sleeping else _prior_end

## The last tick before the wait ends; a skip steps silently up to here.
func last_waiting_tick() -> int:
	return _replay_end - 1 if _replaying else _wait_end() - 1

## The pip dozes or wakes: the world sounds gently dull while it sleeps
## (Soundscape.set_dozing; stand-in soundscapes in tests may have none).
func _doze(on: bool) -> void:
	if is_instance_valid(soundscape) and soundscape.has_method("set_dozing"): soundscape.set_dozing(on)

func ring_pending() -> bool:
	return _arrived and _holding

## One simulated tick, shown and heard. `sounds` is {cues, sources} from the
## chapter's sound map. Returns the state as the world should show it. A live
## tick shown as it happens buzzes for the live pip's own presses, once the
## world shows it (control_feels.gd); what lands in the tick is the world's
## (island_world note_impacts).
func step(state: Dictionary, sounds: Dictionary, live_play: bool, immediate: bool = false) -> Dictionary:
	var hold := _observe(state, sounds)
	if is_instance_valid(soundscape):
		# Stand-in soundscapes in tests take the plain three arguments.
		if hold.is_empty(): soundscape.consume_turn_events(sounds.get("cues", []), sounds.get("sources", []), live_play)
		else: soundscape.consume_turn_events(sounds.get("cues", []), sounds.get("sources", []), live_play, hold)
	var shown := shown_state(state)
	_show(shown, immediate)
	var buzz := _feels.tick(state, world, sounds, live_play and not immediate and not _watching)
	if is_instance_valid(world) and world.has_method("note_impacts") and not immediate:
		world.note_impacts(shown, _feels.owns(state), _watching, not buzz.is_empty() or ControlFeels.cue_buzzes(sounds))
	if not buzz.is_empty() and is_instance_valid(soundscape) and soundscape.has_method("haptic"): soundscape.haptic(int(buzz.ms), float(buzz.amplitude))
	return shown

## One tick stepped without being shown (a resumed draft, a skip): cue
## identities still advance, and a press made in the wait is still held.
func step_silently(state: Dictionary, sounds: Dictionary) -> void:
	_silent = true
	var hold := _observe(state, sounds)
	_silent = false
	_feels.tick(state, world, sounds, false)
	if not is_instance_valid(soundscape): return
	if hold.is_empty(): soundscape.note_turn_events(sounds.get("cues", []), sounds.get("sources", []))
	else: soundscape.note_turn_events(sounds.get("cues", []), sounds.get("sources", []), hold)

## One physics tick of a turn watched with Skip to end and Hold to fast-forward:
## the Skip under way (or Always skip waits, when `allow_auto`), the held
## Fast-forward, or one ordinary tick, all through the screen's own `advance`.
## Returns the state a skip reached while it goes on, else {}. One path for the
## friend's turn before the hand-off and for a replay.
func playback_tick(sim: RefCounted, sounds: Callable, advance: Callable, held: bool, playing: Callable, allow_auto: bool = true) -> Dictionary:
	if allow_auto and auto_skip_due(): skipping = true
	if skipping: return skip_tick(sim, sounds, advance)
	if held: fast_forward_tick(advance, playing)
	else: advance.call(STILL_INPUT)
	return {}

## One physics tick of Hold to fast-forward: the same ticks through the
## screen's own `advance` (which shows and sounds each one), up to
## FAST_FORWARD_TICKS of them, at least one. `playing` says the turn still runs.
func fast_forward_tick(advance: Callable, playing: Callable) -> void:
	var started: int = clock_usec.call()
	var pace: RefCounted = world.pace if is_instance_valid(world) and "pace" in world else null
	if pace != null: pace.shown(FAST_FORWARD_TICKS)
	var shown := 0
	_hurried = true
	while shown < FAST_FORWARD_TICKS and has_ticks() and playing.call() and (shown == 0 or clock_usec.call() - started <= step_budget_usec):
		advance.call(STILL_INPUT)
		shown += 1
	_hurried = false
	# As many as there was time for.
	if pace != null: pace.shown(shown)

## One physics tick of Skip to end: steps the memory silently (cue identities
## still advance) until this rendered frame has spent skip_budget_usec on it,
## at least one tick, showing where it got to, and once only the last tick is
## left, places the world there and plays the friend's arrival through
## `advance` as usual. Returns the state reached while the skip goes on, or
## {} when it is over.
func skip_tick(sim: RefCounted, sounds: Callable, advance: Callable) -> Dictionary:
	var started: int = clock_usec.call()
	var frame: int = clock_frame.call()
	if frame != _skip_frame:
		_skip_frame = frame
		_skip_spent_usec = 0
	if skipping: skipped.emit()
	var rode := _riding
	_hurried = true
	var last := last_waiting_tick()
	var state: Dictionary = {}
	while skipping and has_ticks() and _tick < last and not bool(sim.get("finished")) and str(sim.get("error")).is_empty():
		state = sim.step(playback_input())
		step_silently(state, sounds.call(state))
		if _skip_spent_usec + clock_usec.call() - started > skip_budget_usec:
			# A tick catching up in a frame already shown leaves the redraw to the next frame.
			if _skip_shown_frame != frame:
				_skip_shown_frame = frame
				show(state, false)
			_skip_spent_usec += clock_usec.call() - started
			_hurried = false
			return state
	_hurried = false
	var arriving := skipping and has_ticks()
	skipping = false
	# A ride ends where the pip can step off, with the friend's replay still going.
	if rode and not arriving and not state.is_empty(): show(state, true)
	if not arriving: return {}
	show(sim.snapshot(), true)
	advance.call(STILL_INPUT)
	return {}

## Shows a state outside the tick path (a draft resumed, a replay restarted).
func show(state: Dictionary, immediate: bool) -> void:
	_show(shown_state(state), immediate)

## Each rendered frame while the world runs: the ring waits for the wake.
func advance(delta: float) -> void:
	if not _arrived or not _holding: return
	_arrival_age += maxf(0.0, delta)
	if _arrival_age >= ring_at(): _ring()

## Seconds from the friend's arrival to the ring.
func ring_at() -> float:
	return 0.0 if reduced_motion else SpiritVisual.WAKE_RING_AT

## The state the world is shown: while the ring is held, the goal looks
## untouched and the stage unsolved, so its glow and celebration wait, and a
## seed is still in the spirit's hands.
func shown_state(state: Dictionary) -> Dictionary:
	if not _holding or state.is_empty(): return state
	var shown := state.duplicate()
	shown["ring_held"] = true
	if not _carried_seed.is_empty() and state.has("seed"): shown["seed"] = _carried_seed
	if shown.has("objective_done"): shown["objective_done"] = false
	if shown.get("complete", false): shown["complete"] = false
	var beacon: Variant = shown.get("beacon")
	if beacon is bool: shown["beacon"] = false
	elif beacon is Dictionary and bool(beacon.get("lit", false)):
		var unlit: Dictionary = beacon.duplicate()
		unlit["lit"] = false
		shown["beacon"] = unlit
	return shown

## Which cues of this tick to hold, and the wait's state after it.
func _observe(state: Dictionary, sounds: Dictionary) -> PackedInt32Array:
	var hold := PackedInt32Array()
	if state.is_empty(): return hold
	_tick = int(state.get("tick", _tick))
	_last_state = state
	# Every tick, shown or stepped silently, for a world that keeps where the pips walked.
	if is_instance_valid(world) and world.has_method("note_tick"): world.note_tick(state)
	var seed: Variant = state.get("seed")
	if seed is Dictionary and str(seed.get("status", "")) == "held" and str(seed.get("owner", "")) == str(state.get("active_slot", "")):
		_carried_seed = seed
	_find_keys(state)
	if _replaying: _replaying = _tick < _replay_end and not bool(state.get("finished", false))
	if _watching:
		_waiting = _tick < _prior_end and not bool(state.get("finished", false))
		return hold
	if _role != "b" or _prior_end <= 0:
		# No memory to follow (a first turn, or nothing left of it): a doze runs its own time.
		if _sleeping:
			_waiting = _tick < _sleep_end and not bool(state.get("complete", false)) and not bool(state.get("finished", false))
			if _waiting: _apply_wait()
			else: _end_sleep()
		return hold
	var done := objective_done(state)
	var complete := bool(state.get("complete", false))
	if done and _objective_tick < 0:
		_objective_tick = _tick
		if not complete and _tick < _prior_end:
			# The press, made before the memory ends: its ring waits.
			waited = true
			_holding = true
			hold.append_array(_ring_indices(sounds))
	var was_waiting := _waiting
	_landed = 0 if bool(state.get("riding", false)) else _landed + 1
	if not _waiting and not done and not _ended_early and _idle >= RIDE_IDLE and bool(state.get("riding", false)) and _tick < _prior_end and not complete and not bool(state.get("finished", false)):
		_riding = true
		_early_tick = _tick
	var resting := _sleeping and _tick < _sleep_end or _riding and _landed < (1 if _hurried else RIDE_LANDED) and _tick < _prior_end
	_waiting = ((done or _ended_early) and _tick < _prior_end or resting) and not complete and not bool(state.get("finished", false))
	if (_sleeping or _riding) and not _waiting:
		# Its time is up (or the stage closed under the doze); the pip wakes and plays on.
		_end_sleep()
	if (_holding or _ended_early) and complete and not _arrived:
		# The memory ended: the spirit wakes, and this tick's cues (the bloom)
		# follow the ring rather than sounding over the startle.
		_arrived = true
		_arrival_age = 0.0
		if _holding:
			for index in range(sounds.get("cues", []).size()): hold.append(index)
		_wake()
		# An early end with nothing held: the camera goes back once awake.
		if not _holding: _release_world()
		if reduced_motion: _ring_after_present = true
	elif _holding and not complete and bool(state.get("finished", false)):
		# The turn ran out with the memory still playing: nothing to wait for.
		_ring_after_present = true
	elif _ended_early and was_waiting and not _waiting and not _arrived and not bool(state.get("finished", false)):
		# The memory is over and the stage still open: the pip wakes and the turn passes.
		_arrived = true
		_wake()
		if _holding: _ring()
		else: _release_world()
	elif _carried and _holding and not complete and not bool(state.get("finished", false)) and (not done or (was_waiting and not _waiting)):
		# Carry-over turns: the pip left the goal, or the friend's replay ended
		# elsewhere (the pip wakes and plays on). Arriving again waits again.
		if done: _wake()
		_objective_tick = -1
		_ring()
	# Arrival hands over to the wake; the world lets go after the ring.
	if _waiting or (was_waiting and not _arrived): _apply_wait()
	return hold

func _show(shown: Dictionary, immediate: bool) -> void:
	if present_state.is_valid(): present_state.call(shown, immediate)
	elif is_instance_valid(world): world.present(shown, immediate)
	# A placement resets spirit motion; the doze is put back straight away.
	if _waiting and immediate: _apply_wait(true)
	if _ring_after_present:
		_ring_after_present = false
		_ring()

## Ends the hold: the held cues sound in order and the world sees the truth.
func _ring() -> void:
	if not _holding: return
	_holding = false
	rings_released += 1
	if is_instance_valid(soundscape) and soundscape.has_method("release_held_cues"): soundscape.release_held_cues()
	if not _last_state.is_empty():
		if present_state.is_valid(): present_state.call(_last_state, false)
		elif is_instance_valid(world): world.present(_last_state, false)
	_release_world()

static func objective_done(state: Dictionary) -> bool:
	if state.has("objective_done"): return bool(state.objective_done)
	var outcome: Variant = state.get("outcome", {})
	if outcome is Dictionary:
		for key: String in OBJECTIVE_OUTCOMES:
			if bool(outcome.get(key, false)): return true
	return false

static func _ring_indices(sounds: Dictionary) -> PackedInt32Array:
	var indices := PackedInt32Array()
	var sources: Array = sounds.get("sources", [])
	for index in range(sounds.get("cues", []).size()):
		var source := str(sources[index]) if index < sources.size() else ""
		var kind := source.get_slice("|", 1) if source.contains("|") else source
		if kind in RING_EVENTS or kind in SEED_EVENTS: indices.append(index)
	return indices

func _find_keys(state: Dictionary) -> void:
	var players: Variant = state.get("players", {})
	if not players is Dictionary: return
	_memory_key = ""
	for key: Variant in players:
		if players[key] is Dictionary and bool(players[key].get("ghost", false)): _memory_key = str(key)
	_live_key = str(state.get("active_slot", ""))
	if not players.has(_live_key) or _live_key == _memory_key:
		_live_key = ""
		for key: Variant in players:
			if str(key) != _memory_key: _live_key = str(key)
	# The island worlds name their spirits by role, not slot.
	if is_instance_valid(world) and world.get("actors") is Dictionary:
		var actors: Dictionary = world.actors
		if not actors.has(_live_key) and actors.has("b"): _live_key = "b"
		if not actors.has(_memory_key) and actors.has("a"): _memory_key = "a"
	# A sound caused by role a or b is heard from that role's pip.
	if is_instance_valid(world) and world.has_method("note_live_spirit"): world.note_live_spirit(str(state.get("role", _role)), _live_key)

## Doze by the goal and let the camera follow the memory. A playback before
## the hand-off has no wait: the pip it shows live is the friend, moving.
func _apply_wait(immediate: bool = false) -> void:
	_doze(_waiting and not _watching)
	if not is_instance_valid(world) or not world.has_method("show_memory_wait"): return
	# On a ride the camera stays with the rider.
	if _waiting and not _watching: world.show_memory_wait(_live_key, "" if _riding else _memory_key, immediate)
	else: world.end_memory_wait(_live_key)

## The pip wakes from its doze (any wake, a skip's included, but never one
## stepped silently): its quiet fixed cue, then the world's start.
func _wake() -> void:
	_doze(false)
	if not _silent and is_instance_valid(soundscape) and soundscape.has_method("play_fixed_cue"): soundscape.play_fixed_cue("spirit_woke")
	if is_instance_valid(world) and world.has_method("wake_from_memory_wait"): world.wake_from_memory_wait(_live_key, reduced_motion)

func _release_world() -> void:
	_doze(false)
	if is_instance_valid(world) and world.has_method("end_memory_wait"): world.end_memory_wait(_live_key)
