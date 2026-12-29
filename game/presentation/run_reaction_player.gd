extends RefCounted
## Reactions made during a run, recorded and shown over a chapter world. Every
## screen that steps a turn holds one: the chapter screen (relay_preview.gd),
## live, on retry and in its replays, and the shared replay view. It records the
## live turn's own reactions and plays recorded tracks back on their spirits, at
## the tick each was made, so the friend's memory, a retry and a replay make
## the same face, bubble and sound. Home holds one too (presentation/home_stage.gd)
## for the player's own pip on Home's own clock, so its React pill keeps a
## turn's cooldown and cap. Presentation only: it reads ticks and never
## touches the simulation, its recording, timers or goal credit.
##
## A reaction shows as the spirit's face for FACE_SECONDS (SpiritVisual's timed
## expression, which a doze gives way to), a bubble just above its name for
## BUBBLE_SECONDS, and the reaction's pop (Soundscape.play_run_reaction, pitched
## from the track alone). Rules and tracks: services/run_reaction_track.gd.
##
## The screen sets world, hud, soundscape and settings, then per turn:
##   begin(live_slot)                 a live turn on tick zero (or "" for none)
##   play(recording, track, caption, from)  a recorded turn stepped alongside it
##   step(tick)                       after each shown tick
##   react(tick, face)                the player's own reaction now
##   show_pill(pill, tick)            the React pill's cooldown on that tick
const Track = preload("res://services/run_reaction_track.gd")
const Catalog = preload("res://services/reaction_catalog.gd")
const Look = preload("res://presentation/spirit_look.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
## The bubble's tail points this far above the spirit's feet: just over its name.
const BUBBLE_HEIGHT := 2.0

var world: Node
var hud: Control
var soundscape: Node
var settings: Dictionary = {}
## Callable() -> Array of Rect2 in the HUD's space a bubble stays clear of (the screen's buttons).
var avoid: Callable
## The live turn's own track, and the slot of the spirit it belongs to.
var live := Track.new()
var live_slot := ""
## A world that keys its pips by role (Home's island: "a", "b") maps each slot
## to its key in world.actors; a chapter world keys them by slot.
var actor_keys: Dictionary = {}
## Recorded turns being played: {slot, track, cursor, caption, from}.
var _runs: Array = []
## The bubble over each pip: a new one takes its place.
var _shown: Dictionary = {}

## A turn starts on tick zero: what was recorded or played before is dropped. A bubble still up stays over a hand-off;
## clear() takes it down.
## `slot` is the live spirit's ("p0" or "p1"), or "" when nothing is played live.
func begin(slot: String = "") -> void:
	live = Track.new()
	live_slot = slot
	_runs.clear()

## No bubble is left up: the replay was skipped or closed, or another turn starts. `slot`: only that pip's.
func clear(slot: String = "") -> void:
	for key: String in (_shown.keys() if slot.is_empty() else [slot]):
		var bubble: Variant = _shown.get(key)
		if is_instance_valid(bubble): (bubble as Node).queue_free()
		_shown.erase(key)

## A recorded turn (its `player_slot` names its spirit) plays `track` back as the
## turn is stepped. `caption` goes over each bubble (a friend's turn). `from`:
## the tick of the recorded turn the stepped one starts at. A carry-over turn
## takes over the friend's turn at its hand-off tick (core/physical/open_turns.gd),
## so the friend's reactions go on from there, each on its own tick, and the
## ones up to it were shown before the hand-off; 0 for a turn stepped from its start.
func play(recording: Dictionary, track: Array, caption: String = "", from: int = 0) -> void:
	var slot := str(recording.get("player_slot", ""))
	if track.is_empty() or not Look.SLOT_COLOR_NAMES.has(slot): return
	var cursor := Track.Cursor.new(track)
	if from > 0: cursor.due(from)
	_runs.append({"slot": slot, "track": track, "cursor": cursor, "caption": caption, "from": maxi(0, from)})

## After each tick that is shown: every recorded reaction that falls on it,
## each on its own turn's clock.
func step(tick: int) -> void:
	for run: Dictionary in _runs:
		for index: int in run.cursor.due(tick + int(run.from)): show_reaction(run.slot, run.track, index, run.caption)

## The player's own reaction on `tick`: recorded in the live track and shown.
## False when the rules refuse it (the cooldown, the cap, no live spirit).
func react(tick: int, face: String) -> bool:
	if live_slot.is_empty(): return false
	var index := live.add(tick, face)
	if index < 0: return false
	show_reaction(live_slot, live.entries, index)
	if is_instance_valid(soundscape) and soundscape.has_method("tap_haptic"): soundscape.tap_haptic()
	return true

## The React pill (presentation/run_reactions.gd) on `tick`: the cooldown still
## ahead, and greyed once the live track is full.
func show_pill(pill: Control, tick: int) -> void:
	if is_instance_valid(pill): pill.show_cooldown(live.cooldown(tick), live.full())

## Shows the reaction at `index` of `track` on the spirit in `slot`.
func show_reaction(slot: String, track: Array, index: int, caption: String = "") -> void:
	var face := str(track[index].get("id", ""))
	if not Catalog.is_face(face) or not is_instance_valid(world): return
	var actors: Variant = world.get("actors")
	clear(slot)
	_shown[slot] = show_on(actors.get(actor_keys.get(slot, slot)) if actors is Dictionary else null, world.get("camera"), hud, face, str(Look.SLOT_COLOR_NAMES.get(slot, "peach")), settings, caption, world, avoid)
	if is_instance_valid(soundscape) and soundscape.has_method("play_run_reaction"): soundscape.play_run_reaction(slot, track, index)

## A reaction on one spirit: its face for FACE_SECONDS and the bubble just above
## its name, following it, at the pace of `world`'s replay and clear of `avoid`.
static func show_on(actor: Variant, camera: Variant, hud: Control, face: String, color: String, settings: Dictionary, caption: String = "", world: Node = null, avoid: Callable = Callable()) -> Control:
	if not Catalog.is_face(face) or not is_instance_valid(actor) or not actor is Node3D: return null
	if actor.has_method("show_expression"): actor.show_expression(Catalog.spirit_expression(face), Track.FACE_SECONDS)
	if not is_instance_valid(camera) or not camera is Camera3D or not is_instance_valid(hud): return null
	var at: Variant = EndReactions.point_above(camera, actor, hud, BUBBLE_HEIGHT)
	if not at is Vector2: return null
	var refs := [weakref(camera), weakref(actor), weakref(hud)]
	var follow := func() -> Variant: return EndReactions.point_above(refs[0], refs[1], refs[2], BUBBLE_HEIGHT)
	return EndReactions.pop(hud, at, face, color, settings, Track.BUBBLE_SECONDS, follow, caption, world, avoid)
