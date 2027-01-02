extends Node3D
## Presentation-only gait. The world supplies rendered displacement, never input
## or recording events, so the same animation works for players and saved ghosts.
## The body and the eye expressions come from spirit_look.gd; the eyes
## are painted on the head (spirit_face.gd).

const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Meshes = preload("res://presentation/spirit_meshes.gd")
const SpiritFace = preload("res://presentation/spirit_face.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const SparkleStar = preload("res://presentation/kit/sparkle_star.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const Outfit = preload("res://services/outfit.gd")
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const Feelings = preload("res://presentation/feelings.gd")
const TalkActions = preload("res://services/talk_actions.gd")

signal stepped
## Set before each `stepped`: true when the contact is a hop coming down (play_hop), false for a stride.
var step_landed := false
signal reunion_started

const STRIDE_LENGTH := 0.82
const WALK_SPEED := 2.4
const FOOT_REST := Look.FOOT_REST
const THROW_DURATION := 0.44
## How high it hops on its way to where it does an action, as a share of the way there.
const GO_HOP := 0.4
const RELEASE_SETTLE_DURATION := 0.38
const REUNION_DURATION := 0.48
const REUNION_NEAR := 1.55
const REUNION_FAR := 2.35
const REUNION_SPARKLE_DURATION := 0.55
const REUNION_SPARKLE_COUNT := 6
const CELEBRATION_DURATION := 2.2
const HEAD_CENTER := Look.HEAD_CENTER
## Half a pip, leaf and all: what it turns about when it goes head over heels ("flip").
const FLIP_MIDDLE := 0.47
## Marks a Label3D that is part of a pose (the doze's z's), not a label: picture mode keeps it.
const POSE_PART := &"pose_part"
## The torso mesh is built at its size; breathing scales it from here.
const TORSO_SCALE := Vector3.ONE
## The leaf's stalk on the head, and its resting lean (roll, radians).
const SPROUT_REST := Look.LEAF_PIVOT
const SPROUT_LEAN := Look.LEAF_LEAN
## The leaf's extra roll on each walking step (times the walk), and its share
## of the release settle's swing (SETTLE_SWING radians at its first peak).
## kit/wear_fit.gd sweeps the leaf's whole roll from these.
const LEAF_STEP_ROLL := 0.05
const LEAF_SETTLE := 0.45
const SETTLE_SWING := 0.065
## Where the eye markers rest in face space, before gaze.
const EYE_REST: Array[Vector3] = [Vector3(-Look.EYE_X,Look.EYE_Y,0.3), Vector3(Look.EYE_X,Look.EYE_Y,0.3)]
## How fast a new pose (set_pose) eases in: about half a second.
const POSE_BLEND_RATE := 6.0
## Starting off: a quick crouch (START_CROUCH seconds), then a small stretch.
## Stopping: the body squashes, wobbles and settles, and the head nods so the
## leaf and any hat swing on after it (kit/motion.gd settle). A stop counts only
## after a real walk (motion_blend past STOP_FROM).
const START_CROUCH := 0.11
const START_STRETCH := 0.14
const STOP_FROM := 0.3
const MOTION_EVENT_END := 1.2
## Turning: the body leans into the turn by TURN_LEAN radians for each radian
## the facing still has to turn (at most TURN_LEAN_MOST), times the walk, so
## the lean dies away as the facing catches up.
const TURN_LEAN := 0.12
const TURN_LEAN_MOST := 0.09
## Dropping down a step, ledge or stair while walking: a descent faster than
## DROP_SPEED m/s that started on a walking frame, at least DROP_FROM deep,
## squashes the body when it ends (LAND_SQUASH per metre, at most LAND_MOST)
## and settles. A lift (no walking) or a ride never lands.
const DROP_SPEED := 0.6
const DROP_FROM := 0.1
const LAND_SQUASH := 0.5
const LAND_MOST := 0.12
## The widest thing the head carry holds at its own size (a Lighthouse
## lens's radius, m): anything wider is drawn smaller (hold_overhead), so it
## never hides the face or the other pip.
const CARRY_RADIUS_MOST := 0.25
## The startled wake (play_wake) and the moment in it when the goal rings:
## just after the hop lands (presentation/memory_wait.gd reads this).
const WAKE_DURATION := SpiritIdle.WAKE_DURATION
const WAKE_RING_AT := 0.42
## Floating z's over a dozing spirit: three, each rising and fading over one
## cycle, a third of a cycle apart.
## How quickly it turns to where it is headed (a second); an action may take longer (services/talk_actions.gd "turn_rate").
const TURN_RATE := 14.0
const DOZE_Z_COUNT := 3
const DOZE_Z_CYCLE := 2.6
const DOZE_Z_BASE := Vector3(0.28,0.82,0.0)
## Each z drifts up, right and back, which reads as up the screen under the
## chapters' high oblique cameras.
const DOZE_Z_RISE := Vector3(0.30,0.45,-0.45)
# How long the Happy face lasts after a reunion and the Home greeting.
const HAPPY_REUNION_DURATION := 1.1
const GREETING_DURATION := 1.2
## The soft ground shadow: a flat quad in the contact shadows' look
## (kit/contact_shadows.gd), SHADOW_RADIUS across, fading out over its outer
## SHADOW_FADE. It writes no depth, so an opaque face at its height shows
## through it in stripes. It lies over the floor's lines, trims, rugs, caps
## and zone strips (up to 2.1 cm) and under the bridge deck trims (2.75 cm),
## pads and plates, 3.25 mm from the nearest. The dressing lint keeps every
## chapter clear of it wherever a spirit stands (test_dressing_lint.gd). The
## floors' baked shade lies at the same height (ContactShadows.SHADE_TOP).
const SHADOW_RADIUS := 0.30
const SHADOW_FADE := 0.18
## How far past it the quad reaches for the pip's sun shadow.
const SUN_REACH := 0.62
const SHADOW_TOP := ContactShadows.SHADE_TOP
## The player ring's height over where the pip stands (m).
## The ground ring's radius (m), outside edge.
const RING_OUTER := 0.365
const RING_TOP := 0.035

var facing := Node3D.new()
var upper_body := Node3D.new()
## Face space: moves and turns with the head. Its children are the two eye
## markers, empty nodes the face paints its eyes at (x, y, and scale.y for a
## blink); they hold no mesh.
var face := Node3D.new()
var torso: MeshInstance3D
var head: MeshInstance3D
var eyes: Array[Node3D] = []
## The head's material and the expression on it (spirit_face.gd).
var face_art: SpiritFace
## The expression asked for by set_expression, shown when nothing else is.
var _held_expression: StringName = Look.NORMAL
## A timed expression (show_expression; show_happy is Happy) and its clock.
var _reaction: StringName = Look.NORMAL
var _reaction_age := 0.0
var _reaction_duration := 0.0
var feet: Array[Node3D] = []
var sprout: MeshInstance3D
var ground_ring: MeshInstance3D
var ground_shadow: MeshInstance3D
var stride_phase := 0.0
var step_phase := 0.0
var motion_blend := 0.0
## Seconds since this spirit last set off and last stopped (kit/motion.gd).
var start_age := MOTION_EVENT_END
var stop_age := MOTION_EVENT_END
## Seconds since the last landing from a drop, its squash, and how far the
## current descent has dropped so far (metres).
var land_age := MOTION_EVENT_END
var _land_amount := 0.0
var _drop := 0.0
var _walking := false
## How far the body is lifted over where it stands, for a hop from one
## stepping stone or log to the next (kit/stone_hops.gd). A world sets it each
## frame from the drawn position; the root, shadow and ring never move, and
## Reduce motion draws none.
var hop_lift := 0.0
## How far over its floor the pip stands, on a pad's top (island_world.gd
## footing_at): its body, ring and shadow all go up with it.
var footing := 0.0
## How deep the pip crouches (0 to 1) on a landing's rim before a hop or after one, and which kind of piece
## it last hopped on; `hop_landed` fires as its feet come back down on one (kit/stone_hops.gd apply()).
var hop_crouch := 0.0
## Whether that crouch is the simulation's squat on a rim (it holds still while it squats).
var hop_squat := false
var hop_kind := ""
signal hop_landed(kind: String)
## A feeling with a sound of its own shows (feelings.gd "sound": a cue), once, however many lines it lasts.
signal feeling_began(cue: String)
## True from a hop's take-off through the frame it comes down (kit/stone_hops.gd sets it each frame): the stride's
## contacts stay silent, so a hop sounds once, as its landing (hop_landed), and never as footsteps.
var hop_busy := false
## A jump in low gravity (kit/low_hops.gd): its height is the pip's real one, so Reduce motion keeps all of it.
var hop_true := false
## How much that jump squashes (over 0) or stretches (under 0) the body, and how far it tips forward (radians).
var hop_give := 0.0
var hop_tip := 0.0
## Its friend stands on its head, or jumps on it or close by it (kit/low_hops.gd): its name is put away.
var topped := false
## A landing squash this young (s) is not cut short by a lighter one.
const SQUASH_HOLD := 0.2
## How much of the hop Reduce motion keeps: a tiny lift, no squash.
const HOP_REDUCED := 0.3
## How high its feet tuck in the air (m); its squat and landing squash are kit/stone_hops.gd FEEL.
const HOP_TUCK := 0.045
var facing_target := 0.0
## The whistle call's shaping (presentation/whistle/whistle_call.gd pose_whistle): a squash (negative stretches)
## laid over the pose, and how much bigger the body swells as it breathes in.
var _whistle_squash := 0.0
var _whistle_swell := 0.0
## Where the world's recorded movement has the spirit now, in its parent's
## space (a world sets it each frame, from the simulation's tick positions,
## before advance_motion; it holds for that frame only), or INF when nothing
## sets it. A frame rate under the 30 Hz tick rate skips ticks, so corners
## cut there differ slightly. Worn items that follow
## the walk (a trail) follow this, not the eased drawing, so a turn draws the
## same at any frame rate.
var travel_target := Vector3.INF
## Whether it carries something over its head, and that thing's half width
## (hold_overhead): a seed, a lens or a carried item, all held the one way.
var carrying_seed := false
var carried_radius := 0.13
## Half its height (m; hold_overhead).
var _carried_half := INF
var throw_age := THROW_DURATION
var release_age := RELEASE_SETTLE_DURATION
var reunion_age := REUNION_DURATION
var reunion_sparkle_age := REUNION_SPARKLE_DURATION
var reunion_sparkles := Node3D.new()
var expression_phase := 0.0
var _expression_role := ""
var _expression_time := 0.0
var _idle_blend := 0.0
var _look := Vector2.ZERO
var _lean_direction := Vector2.ZERO
var _partner_offset := Vector3.ZERO
var _partner_available := false
var _attention_initialized := false
var _reunion_armed := false
var _reduced_motion := false
var celebration_age := CELEBRATION_DURATION
var _celebration_complete := false
## The resting pose layer (spirit_idle.gd): breath, leaf sway and a glance;
## other poses come in through set_pose.
var _pose: StringName = SpiritIdle.REST
var _pose_from: StringName = SpiritIdle.REST
var _pose_blend := 1.0
var _pose_params: Dictionary = {}
var _pose_context: Dictionary = {}
var _pose_frame := SpiritIdle.Frame.new()
var _pose_frame_from := SpiritIdle.Frame.new()
var _pose_frame_to := SpiritIdle.Frame.new()
## The seat it is getting up from (a sit's params), {} when it is not, and for how long it has been.
var _rise_from: Dictionary = {}
var _rise_age := 0.0
## How far it had settled on it (0..1), so the hop starts from where it is seen.
var _rise_settled := 1.0
## How much it is up on a seat (0..1), as last sampled.
var _seated := 0.0
var _rise_frame := SpiritIdle.Frame.new()
var _wake_age := SpiritIdle.WAKE_DURATION
var _wake_frame := SpiritIdle.Frame.new()
## Built on the first doze only, so a spirit that never dozes has no extra nodes.
var _doze_zs: Array[Label3D] = []
## How shut the pose holds the eyes (a doze), as last sampled.
var _eyes_closed := 0.0
## Set while a placement poses the spirit: the face swaps without animating.
var _placing := false
## What the spirit wears (presentation/pip_outfit.gd), or null for the default
## look, which adds nothing at all.
var _wearing: RefCounted = null
## A world it walks in; a picture of a pip says false before dressing it.
var in_world := true
## How much higher the leaf sits while a hat raises it (pip_outfit.gd, read
## every pose: a hat put away for a carried seed lets it down).
var _leaf_lift := Vector3.ZERO
## How much higher a carried seed sits while an item lifts it (pip_outfit.gd lift_seed).
var _seed_lift := 0.0
## A Home keepsake ride carrying the spirit (presentation/keepsakes/): a hop's
## crouch, stretch and landing squash, a seated tuck and a lean, laid over the
## pose. The ride moves the spirit itself; these only shape the body.
var _hop_age := 1.0
var _hop_duration := 1.0
var _hop_contact := 0.8
var _hop_landed := true
var _ride_sit := 0.0
## A tipped or seated ride (set_ride_turn, set_ride_facing): how it stood before
## ([basis, shadow shown, ring shown]), and whether its facing is held.
var _ride_stood: Array = []
## The floor a ride says is under the carried pip (set_ride_ground()), and
## whether its shadow showed before; NAN while no ride says.
var _ride_ground := NAN
var _ride_shadow := true
var _ride_held := false
var _ride_lean := Vector3.ZERO
## The face a ride put on (cleared when the ride lets go).
var _ride_face := false
## Where a ride last carried the spirit, to turn it the way it is carried.
var _carried_from := Vector3.ZERO
var _carried := false
## A bump against a barrier it may not pass (play_bump): seconds since, and
## how long the jolt back and the startled face last.
const BUMP_DURATION := 0.28
const BUMP_FACE := 0.5
var _bump_age := BUMP_DURATION
var _struck := false
## A bonk into the other pip (play_bonk): how long the squash and the tiny hop
## back last, how far back and up it goes (m), its squash, and the face's time.
const BONK_DURATION := 0.36
const BONK_BACK := 0.16
const BONK_UP := 0.12
const BONK_SQUASH := 0.17
const BONK_FACE := 0.7
var _bonk_age := BONK_DURATION
## The way it hops (x, z, in the parent's space), scaled by how hard it was hit.
var _bonk_away := Vector2.ZERO
## What it feels in a talk (feelings.gd), since when (before 0 it has not noticed yet) and for how long.
var _feeling := {}
var _felt := 0.0
var _feel_stays := 0.0
## The action it plays in a talk (services/talk_actions.gd row()), {} for none, since when, and who is told as it lands.
var _doing := {}
var _did := 0.0
var _landed: Callable
## Where it does it (global), and how far its drawing has gone there from its place (feelings.gd "go").
var _aim := Vector3.INF
var _gone := Vector3.ZERO
## Since when its last word in a talk is out (feelings.gd word()).
var _word := INF
## A teeter at a drop it may not walk off (play_teeter): it tips out over the
## edge with a little stretch, rocks side to side with the leaf flailing, then
## pulls back and plops steady. TEETER_TIP seconds to tip out, TEETER_LEAN
## radians at most; TEETER_ROCK radians of rocking TEETER_RATE times a second.
## Laid over whatever else it does: it never turns the pip, and it is gone as
## soon as the pip walks on or is off its feet (set_stick). Reduce motion
## keeps a tiny lean (TEETER_REDUCED of it) and the face.
const TEETER_DURATION := 0.9
const TEETER_FACE := 0.7
const TEETER_TIP := 0.16
const TEETER_LEAN := 0.3
const TEETER_ROCK := 0.2
const TEETER_RATE := 3.2
const TEETER_REDUCED := 0.3
var _teeter_age := TEETER_DURATION
## The way to the drop, in the spirit's parent space (x, z), unit.
var _teeter_toward := Vector2.ZERO
## What is left of a bump's jolt or a teeter: 1, easing to 0 over WOBBLE_LETS_GO
## seconds once the player walks on.
const WOBBLE_LETS_GO := 0.08
var _wobble := 1.0
var _wobble_ends := false
## The way the player's stick points (set_stick), unit; ZERO at rest, and FOLLOWS
## where nobody says: the pip turns the way it is drawn moving. One frame's.
const FOLLOWS := Vector2.INF
var _stick_way := FOLLOWS
## Pressed by something that will not give (set_pressed): a swinging bucket
## leaning on the body until it loses its footing. How hard (0 to 1), the way
## it is pushed (x, z in the parent's space, unit), seconds it has been
## pressed, and whether the strained face is on. PRESS_LEAN radians at most,
## PRESS_ROCK radians of wobble PRESS_RATE times a second, PRESS_SQUASH of
## squash, PRESS_REDUCED of the lean under Reduce motion (no wobble or squash).
const PRESS_LEAN := 0.34
const PRESS_ROCK := 0.1
const PRESS_RATE := 5.0
const PRESS_SQUASH := 0.12
const PRESS_REDUCED := 0.4
const PRESS_FACE_LINGER := 0.15
var _press := 0.0
var _press_dir := Vector2.ZERO
var _press_time := 0.0
var _press_face := false

## The hurrah (play_hurrah): a glad face, a hop and a smaller one after it, and whatever it carries held up close over its head
## or hat. One animation for every "got it": a catch, a stamp, an ending (services/ending_scene.gd "hurrah"). HURRAH_HOPS: when
## each hop leaves the ground, how long it lasts, how high it goes.
const HURRAH_DURATION := 1.6
const HURRAH_RISE := 0.22
const HURRAH_LOWER := 0.25
## How far a thing only the hurrah holds goes on up as it leaves (m).
const HURRAH_AWAY := 0.25
## What is held up shows bigger than it is, this far over the head (m).
const HURRAH_GROW := 1.5
const HURRAH_GAP := 0.32
## The play camera looks down, so a thing is lifted by this much of its depth too (a book lying flat most of all),
## or its near edge would sit on the head.
const HURRAH_TILT := 0.8
const HURRAH_HOPS := [[0.08, 0.38, 0.17], [0.56, 0.26, 0.07]]
const HURRAH_LAND := 0.16
## Seconds into it, -1 for none, and its length; _hurrah_set when a scene's clock has set it for this frame (set_hurrah).
var _hurrah_age := -1.0
var _hurrah_length := HURRAH_DURATION
var _hurrah_set := false
## What only the hurrah holds (a catch, say), gone after it, and its box.
var _hurrah_thing: Node3D
var _hurrah_box := AABB()
var _hurrah_scale := Vector3.ONE
## A lick (play_lick): a boop with the tip of its tongue. It leans in, a tiny round tip pops out under its eyes and touches what
## it faces for a moment LICK_TOUCH of the way in, and at once it is back out of there. One animation for every lick: an ending
## (services/ending_scene.gd "lick"), later a level or the Wardrobe. The tongue is made at the first one and hidden outside it,
## sits on the head, and no hat reaches it.
const LICK_DURATION := 0.7
const LICK_TOUCH := 0.45
const LICK_LEAN := 0.16
const LICK_REACH := 0.12
const LICK_RISE := 0.05
## In the head's own space: the tip in the face, and how far out of it it comes.
const TONGUE_AT := Vector3(0.0, -0.09, 0.24)
const TONGUE_OUT := 0.13
var _lick_age := -1.0
var _lick_length := LICK_DURATION
var _lick_set := false
var _tongue: MeshInstance3D

func _init(color: Color=Look.PEACH) -> void:
	# A hop ends in the same little landing squash a drop does (landing_squash()).
	hop_landed.connect(func(_kind: String) -> void: play_squash(float(StoneHops.FEEL.squash)))
	facing.name="Facing"
	add_child(facing)
	upper_body.name="UpperBody"
	facing.add_child(upper_body)
	torso=_part(Meshes.torso(),_body_material(color),Look.TORSO_CENTER,upper_body)
	torso.name="Torso"
	face_art=SpiritFace.new(color)
	head=_part(Meshes.head(),face_art.material,HEAD_CENTER,upper_body)
	head.name="Head"
	face.name="Face"
	face.position=HEAD_CENTER
	upper_body.add_child(face)
	for index in range(2):
		var marker := Node3D.new()
		marker.name="LeftEye" if index==0 else "RightEye"
		marker.position=EYE_REST[index]
		face.add_child(marker)
		eyes.append(marker)
	# The leaf leans out from the head's corner, clear of a carried seed above.
	sprout=_part(Meshes.leaf(),_body_material(Look.LEAF),SPROUT_REST,upper_body)
	sprout.name="Leaf"
	sprout.rotation.z=SPROUT_LEAN
	for side: float in [-1.0,1.0]:
		var foot := Node3D.new()
		foot.name="LeftFoot" if side<0 else "RightFoot"
		facing.add_child(foot)
		_part(Meshes.foot(),_body_material(color.darkened(Look.FOOT_SHADE)),Vector3.ZERO,foot)
		feet.append(foot)
	# The same soft look as every contact shadow (kit/contact_shadows.gd).
	ground_shadow=MeshInstance3D.new()
	ground_shadow.name="GroundShadow"
	ground_shadow.mesh=ContactShadows.pip_quad(SHADOW_RADIUS+SUN_REACH)
	ground_shadow.material_override=ContactShadows.sunlit(ContactShadows.single_material(Vector2.ONE*(SHADOW_RADIUS-SHADOW_FADE),SHADOW_FADE,1.0))
	ground_shadow.position=Vector3(0,SHADOW_TOP,0)
	ground_shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_shadow)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius=0.315
	ring_mesh.outer_radius=RING_OUTER
	ring_mesh.rings=24
	ring_mesh.ring_segments=8
	ground_ring=_mesh(ring_mesh,color,Vector3(0,RING_TOP,0),self)
	_build_reunion_sparkles()
	reset_motion()

## Dresses the spirit in `outfit` (services/outfit.gd; unknown and unreleased
## ids are dropped), taking off what it wore. The default look, {}, adds no node.
## A resting face ("rest_face", its id the expression's) goes on the face, no
## node either. Presentation only: no recording, simulation or hash reads it.
## It shows from the next advance_motion.
func wear(outfit: Dictionary) -> void:
	var clean := Outfit.from(outfit)
	face_art.set_rest(StringName(str(clean.get("rest_face", ""))))
	if _wearing != null:
		if Outfit.digest(clean) == Outfit.digest(_wearing.outfit): return
		_wearing.undress()
		_wearing = null
	_leaf_lift = Vector3.ZERO
	_seed_lift = 0.0
	if clean.is_empty(): return
	_wearing = PipOutfit.dress(self, clean)
	_wearing.set_carrying(carrying_seed, carried_radius)
	_leaf_lift = Vector3(0, _wearing.leaf_lift, 0)
	_seed_lift = _wearing.seed_lift

## Where a trail follows the walk from (global): the recorded target when a
## world gives one, else where the spirit is drawn.
func _travel_point() -> Vector3:
	if travel_target.is_finite():
		var parent := get_parent() as Node3D
		return parent.global_transform*travel_target if parent!=null and is_inside_tree() else travel_target
	return global_position if is_inside_tree() else position

## Swaps in the finer head, torso and feet (spirit_meshes.gd) for a big preview, where the
## world's meshes show facets. Previews only (kit/pip_stage.gd).
func use_fine_meshes() -> void:
	head.mesh=Meshes.head_fine()
	torso.mesh=Meshes.torso_fine()
	for foot in feet:
		for part in foot.get_children():
			if part is MeshInstance3D: part.mesh=Meshes.foot_fine()

## What the spirit wears ({} for the default look).
func outfit() -> Dictionary:
	return _wearing.outfit.duplicate() if _wearing != null else {}

## Shows the pip's own leaf under an item that hides it (the Apple hood brings
## its own stem and leaf), as a worn leaf item would show: the hat's fit
## (kit/wear_fit.gd) raises it clear of the cap, and keeps hidden a leaf the
## hat covers. The leaderboard celebration gilds it this way. Wearing another
## outfit decides again.
func show_leaf() -> void:
	if _wearing != null: _wearing.show_leaf()
	else: sprout.visible = true

func reset_motion(reduced_motion: bool = _reduced_motion) -> void:
	# A replay seek or level reset is a placement, not a giant walking step.
	_reduced_motion=reduced_motion
	stride_phase=0.0
	step_phase=0.0
	motion_blend=0.0
	start_age=MOTION_EVENT_END
	stop_age=MOTION_EVENT_END
	land_age=MOTION_EVENT_END
	_drop=0.0
	_walking=false
	hop_lift=0.0
	hop_crouch=0.0
	hop_squat=false
	hop_busy=false
	hop_true=false
	hop_give=0.0
	hop_tip=0.0
	topped=false
	throw_age=THROW_DURATION
	release_age=RELEASE_SETTLE_DURATION
	reunion_age=REUNION_DURATION
	celebration_age=CELEBRATION_DURATION
	_celebration_complete=false
	_bump_age=BUMP_DURATION
	_bonk_age=BONK_DURATION
	_feeling={}
	_doing={}
	_teeter_age=TEETER_DURATION
	_end_hurrah()
	_lick_age=-1.0
	end_ride()
	_clear_reunion_sparkles()
	_clear_reaction()
	_expression_time=0.0
	_idle_blend=0.0
	if _wearing!=null: _wearing.reset()
	_look=Vector2.ZERO
	_lean_direction=Vector2.ZERO
	_partner_available=false
	_attention_initialized=false
	_reunion_armed=false
	# The pose stays; a seek places it at full strength from time zero.
	_pose_from=_pose
	_pose_blend=1.0
	_rise_from={}
	_wake_age=SpiritIdle.WAKE_DURATION
	facing_target=0.0
	facing.rotation=Vector3.ZERO
	_place()

func set_expression_role(role: String) -> void:
	# Stable phases give the two spirits different timing on every device, without
	# drawing from simulation randomness or storing anything in a recording.
	if role==_expression_role: return
	_expression_role=role
	expression_phase=0.0 if role in ["a","p0"] else 1.73

## Switches the resting pose layer (spirit_idle.gd), easing in over about half
## a second, or at once with `immediate`. &"rest" is the default. Calling it
## again with the same pose and params does nothing, so a world may assert it
## every frame. params: pose-specific, e.g. {"toward": a global point} for a
## doze, {"seat": the seat's top as a global point, "seat_radius": metres}
## for a sit.
func set_pose(pose: StringName, params: Dictionary = {}, immediate: bool = false) -> void:
	if not SpiritIdle.has_pose(pose):
		push_warning("Unknown spirit pose %s" % pose)
		return
	if pose==_pose and params==_pose_params:
		if immediate:
			_pose_blend=1.0
			_rise_from={}
		return
	_rise_from={}
	if pose!=_pose:
		_pose_from=_pose
		_pose=pose
		_pose_blend=1.0 if immediate else 0.0
		if _pose_from==SpiritIdle.SIT and _pose_params.has("seat") and not immediate:
			# Off a seat it hops; the rest of the sit is how it stands anyway.
			_rise_from=_pose_params
			_rise_age=0.0
			_pose_from=SpiritIdle.REST
	_pose_params=params.duplicate()
	_pose_context.clear()
	if pose==SpiritIdle.DOZE and _doze_zs.is_empty(): _build_doze_zs()

func pose() -> StringName:
	return _pose

## How this pip stands now (pose, face and turn), for restore_look.
func look_state() -> Dictionary:
	return {"pose": _pose, "params": _pose_params.duplicate(), "face": _held_expression, "turn": facing.rotation.y, "target": facing_target}

## Puts look_state() back at once, ending a greeting played since.
func restore_look(state: Dictionary) -> void:
	end_greeting()
	_hop_age = _hop_duration
	set_pose(state.pose, state.params, true)
	facing.rotation.y = state.turn
	facing_target = state.target
	set_expression(state.face, true)

## Wakes a dozing spirit with a start: back to rest at once, eyes open, and a
## quick hop. Reduce motion opens the eyes without the hop.
func play_wake(reduced: bool) -> void:
	set_pose(SpiritIdle.REST, {}, true)
	_wake_age=SpiritIdle.WAKE_DURATION if reduced else 0.0
	# Awake at once: Normal eyes, widened by the jolt, with no swap.
	_place(motion_blend)

func waking() -> bool:
	return _wake_age<SpiritIdle.WAKE_DURATION

func set_partner_offset(offset: Vector3, available: bool) -> void:
	# The world provides the visible partner in this root's local coordinates.
	_partner_offset=offset
	_partner_available=available and offset.is_finite()

func set_celebration(completed: bool, immediate: bool = false, reduced: bool = false) -> void:
	var newly_completed := completed and not _celebration_complete
	_celebration_complete = completed
	# A seek into a finished state is placement; only a live completion smiles.
	# Reduced Motion keeps the still smile and drops the dance.
	if newly_completed and not immediate:
		show_happy(CELEBRATION_DURATION)
	if not completed or immediate or reduced:
		celebration_age = CELEBRATION_DURATION
	elif newly_completed:
		celebration_age = 0.0
		reunion_age = REUNION_DURATION
		_clear_reunion_sparkles()

## The face's resting expression (spirit_look.gd EXPRESSIONS), kept until
## changed. A timed
## expression (show_expression) and a doze show over it. The eyes close, swap
## and reopen as the spirit advances; `immediate` swaps at once (a placement). Presentation
## only: a caller that wants the same face in a replay derives it from
## recorded state.
func set_expression(expression: StringName, immediate: bool = false) -> void:
	if not Look.has(expression):
		push_warning("Unknown spirit expression %s" % expression)
		return
	_held_expression=expression
	if immediate: _place(motion_blend)
	else: _refresh_expression()

## Shows `expression` for `duration` seconds of the spirit's clock, then the
## face goes back. The same expression again extends it; another replaces it.
func show_expression(expression: StringName, duration: float) -> void:
	if not Look.has(expression):
		push_warning("Unknown spirit expression %s" % expression)
		return
	if _reaction==expression and _reaction_age<_reaction_duration:
		_reaction_duration=maxf(_reaction_duration,_reaction_age+duration)
	else:
		_reaction=expression
		_reaction_age=0.0
		_reaction_duration=maxf(0.0,duration)
	_refresh_expression()

## The expression drawn on the face now (during a swap, the one still shown).
func expression() -> StringName:
	return face_art.shown

## The expression the face is showing or turning to.
func expression_target() -> StringName:
	return _expression_target()

func show_happy(duration: float) -> void:
	show_expression(Look.HAPPY,duration)

func is_happy() -> bool:
	return _reaction==Look.HAPPY and _reaction_age<_reaction_duration

## A timed expression, then a doze's Sleepy, then the held expression.
func _expression_target() -> StringName:
	if _reaction_age<_reaction_duration: return _reaction
	if _eyes_closed>=0.5: return Look.SLEEPY
	return _held_expression

func _refresh_expression() -> void:
	# Reduce motion swaps the face without the close and reopen.
	face_art.request(_expression_target(),_reduced_motion)

func play_greeting(reduced: bool) -> void:
	# Home-only flourish: the reunion hop and sparkles with happy eyes. Reduced
	# Motion keeps only the still expression. Gameplay never calls this.
	show_happy(GREETING_DURATION)
	if reduced: return
	reunion_age=0.0
	reunion_sparkle_age=0.0

## Just the reunion's little sparkles round the spirit, with no hop or face of
## its own (an ending's hop or twirl); Reduce motion shows none.
func play_sparkles(reduced: bool) -> void:
	if reduced: return
	reunion_sparkle_age=0.0

func end_greeting() -> void:
	reunion_age=REUNION_DURATION
	_clear_reunion_sparkles()
	_clear_reaction()
	_place(motion_blend)

## Poses the spirit as a placement: the face takes its expression at once.
func _place(amount: float = 0.0) -> void:
	_placing=true
	_apply_pose(amount)
	_placing=false

func _clear_reaction() -> void:
	_reaction_age=0.0
	_reaction_duration=0.0

## moving, when a world knows it (levels: the tick target is still advancing),
## decides walking for the start and stop events instead of the drawn speed,
## which eases out for a fraction of a second after the target stops. Home and
## replays without it read the drawn speed, as before.
## The walking trail this pip wears (kit/trail_kit.gd Walk), or null: its steps
## drop that instead of footprints (FootprintTrail.step).
func trail_walk() -> RefCounted:
	return _wearing.trail_walk() if _wearing != null else null

## The way the player's stick points this frame, `way` (x, z, in the parent's
## space, unit; ZERO at rest), told before each advance_motion by whoever knows it
## (island_world.gd from the turn's input, home_stage.gd from its joystick). The
## pip faces it whatever its feet do: along a wall, held at an edge or in a jump; a
## stick at rest leaves it facing as it was. `on` says the pip walks on or is off its
## feet, which ends a bump's jolt or a teeter at once, as pointing away from the drop does.
func set_stick(way: Vector2, on: bool) -> void:
	_stick_way=way
	if _struck and _bump_age<BUMP_DURATION: return
	if on or (_teeter_age<TEETER_DURATION and way.dot(_teeter_toward)<0.0): _end_wobble()

func _end_wobble() -> void:
	if _wobble_ends or (_bump_age>=BUMP_DURATION and _teeter_age>=TEETER_DURATION): return
	_wobble_ends=true
	if _reaction==Look.SURPRISED and _bonk_age>=BONK_DURATION: _clear_reaction()

func _start_wobble() -> void:
	_struck=false
	_wobble=1.0
	_wobble_ends=false

## How much faster than life `delta` runs (playback_pace.gd), set by the world: what goes with a line's words takes that off again.
var pace := 1.0

## Whether it stands, sits or dozes with nothing going on and nothing held over its head (kit/butterflies.gd).
func calm() -> bool:
	return motion_blend<0.05 and not hop_busy and hop_lift<=0.0 and _hop_age>=_hop_duration and not _carried and not carrying_seed and throw_age>=THROW_DURATION and _bump_age>=BUMP_DURATION and _bonk_age>=BONK_DURATION and _teeter_age>=TEETER_DURATION and _wake_age>=SpiritIdle.WAKE_DURATION and _hurrah_age<0.0 and _doing.is_empty() and reunion_age>=REUNION_DURATION and celebration_age>=CELEBRATION_DURATION and not is_happy()

func advance_motion(displacement: Vector3, delta: float, reduced_motion: bool, moving: Variant = null) -> void:
	if delta<=0.0:
		return
	_reduced_motion=reduced_motion
	var spoken := delta/pace
	_reaction_age=minf(_reaction_duration,_reaction_age+(spoken if not _feeling.is_empty() and _reaction==_feeling.face else delta))
	face_art.advance(delta,reduced_motion)
	if _wearing!=null:
		_wearing.advance(delta,reduced_motion)
		if _wearing.follows_travel(): _wearing.travel_to(_travel_point(),delta,reduced_motion)
	# One frame's: a frame no world sets it (Home moving the spirit itself) follows the drawing.
	travel_target=Vector3.INF
	throw_age=minf(THROW_DURATION,throw_age+delta)
	release_age=minf(RELEASE_SETTLE_DURATION,release_age+delta)
	reunion_age=minf(REUNION_DURATION,reunion_age+delta)
	reunion_sparkle_age=minf(REUNION_SPARKLE_DURATION,reunion_sparkle_age+delta)
	celebration_age=minf(CELEBRATION_DURATION,celebration_age+delta)
	_wake_age=minf(SpiritIdle.WAKE_DURATION,_wake_age+delta)
	_bump_age=minf(BUMP_DURATION,_bump_age+delta)
	_bonk_age=minf(BONK_DURATION,_bonk_age+delta)
	if not _feeling.is_empty(): _advance_feeling(spoken)
	if not _doing.is_empty(): _advance_action(spoken)
	_word+=spoken
	_teeter_age=minf(TEETER_DURATION,_teeter_age+delta)
	if _wobble_ends:
		_wobble=move_toward(_wobble,0.0,delta/WOBBLE_LETS_GO)
		if _wobble==0.0:
			_bump_age=BUMP_DURATION
			_teeter_age=TEETER_DURATION
	_press_time=_press_time+delta if _press>0.0 else 0.0
	if _hurrah_age>=0.0 and not _hurrah_set:
		_hurrah_age+=delta
		if _hurrah_age>=_hurrah_length: _end_hurrah()
	_hurrah_set=false
	if _lick_age>=0.0 and not _lick_set:
		_lick_age+=delta
		if _lick_age>=_lick_length: _lick_age=-1.0
	_lick_set=false
	var landed := false
	if _hop_age<_hop_duration:
		_hop_age=minf(_hop_duration,_hop_age+delta)
		if not _hop_landed and _hop_age>=_hop_duration*_hop_contact:
			_hop_landed=true
			landed=true
	var planar := Vector2(displacement.x,displacement.z)
	var distance := planar.length()
	var speed := distance/delta
	# Spirit meshes face +Z; only their visual pivot turns, not the root.
	if _stick_way==FOLLOWS:
		if speed>0.025: facing_target=atan2(planar.x,planar.y)
	elif _stick_way!=Vector2.ZERO: facing_target=atan2(_stick_way.x,_stick_way.y)
	_stick_way=FOLLOWS
	facing.rotation.y=lerp_angle(facing.rotation.y,facing_target,1.0-exp(-float(_doing.get("turn_rate",TURN_RATE))*delta))
	# One quiet contact per half-stride. Distance, rather than frame count, keeps
	# footsteps in time at every render rate. Lifts and idle poses stay silent.
	var contacts := 0
	if speed>0.025:
		var next_phase := step_phase+distance*TAU/STRIDE_LENGTH
		contacts=floori(next_phase/PI)-floori(step_phase/PI)
		step_phase=fposmod(next_phase,TAU)
	if reduced_motion:
		motion_blend=0.0
		_idle_blend=0.0
		_look=Vector2.ZERO
		_lean_direction=Vector2.ZERO
		reunion_age=REUNION_DURATION
		_clear_reunion_sparkles()
		celebration_age=CELEBRATION_DURATION
		release_age=RELEASE_SETTLE_DURATION
		_attention_initialized=false
		_reunion_armed=false
		_pose_blend=1.0
		_rise_from={}
		land_age=MOTION_EVENT_END
		_drop=0.0
		_apply_pose(0.0)
		_hold_hurrah_thing()
		# Reduced motion changes the pose, not the player's sound preference.
		if (contacts>0 and not hop_busy) or landed:
			step_landed=landed
			stepped.emit()
		return
	start_age=minf(MOTION_EVENT_END,start_age+delta)
	stop_age=minf(MOTION_EVENT_END,stop_age+delta)
	var walking: bool = speed>0.025 if moving==null else bool(moving)
	if walking and not _walking: start_age=0.0
	elif _walking and not walking and motion_blend>=STOP_FROM: stop_age=0.0
	_advance_drop(displacement,delta,walking)
	_walking=walking
	var target_blend := clampf(speed/WALK_SPEED,0.0,1.0) if speed>0.025 else 0.0
	motion_blend=lerpf(motion_blend,target_blend,1.0-exp(-12.0*delta))
	if target_blend==0.0 and motion_blend<0.001:
		motion_blend=0.0
	if speed>0.025:
		stride_phase=step_phase
	_advance_expression(delta)
	_apply_pose(motion_blend)
	_hold_hurrah_thing()
	_apply_reunion_sparkles()
	# A stalled render frame must not release a burst of queued sounds.
	if (contacts>0 and not hop_busy) or landed:
		step_landed=landed
		stepped.emit()

## A descent that started on a walking frame (so not a lift, which never walks)
## lands when it stops falling; a ride's hop has its own landing.
func _advance_drop(displacement: Vector3, delta: float, walking: bool) -> void:
	land_age=minf(MOTION_EVENT_END,land_age+delta)
	var falling := -displacement.y/delta>=DROP_SPEED and _hop_age>=_hop_duration and not _carried
	if falling and (_drop>0.0 or walking):
		_drop-=displacement.y
	elif _drop>0.0:
		if _drop>=DROP_FROM:
			land_age=0.0
			_land_amount=minf(_drop*LAND_SQUASH,LAND_MOST)
		_drop=0.0

## How far the body leans into a turn now (radians, toward facing +X), from
## how far the facing still has to turn: exactly 0 when the pip stands.
func turn_lean() -> float:
	if _reduced_motion or motion_blend==0.0: return 0.0
	return clampf(angle_difference(facing.rotation.y,facing_target)*TURN_LEAN,-TURN_LEAN_MOST,TURN_LEAN_MOST)*motion_blend

## The body gives as a landing does, `amount` deep; a deeper one just begun goes on.
func play_squash(amount: float) -> void:
	if land_age<SQUASH_HOLD and _land_amount>amount: return
	land_age=0.0
	_land_amount=amount

## The landing squash now (0 at rest).
func landing_squash() -> float:
	if _reduced_motion or land_age>=MOTION_EVENT_END: return 0.0
	return Motion.settle(land_age,_land_amount,2.8,7.5)

func _advance_expression(delta: float) -> void:
	_expression_time+=delta
	if not _rise_from.is_empty():
		_rise_age+=delta
		if _reduced_motion or _rise_age>=SpiritIdle.RISE_TIME*SpiritIdle.RISE_LONGEST: _rise_from={}      # reduce motion: down at once
	if _pose_blend<1.0:
		_pose_blend=1.0-(1.0-_pose_blend)*exp(-POSE_BLEND_RATE*delta)
		if _pose_blend>0.999: _pose_blend=1.0
	_idle_blend=lerpf(_idle_blend,1.0-motion_blend,1.0-exp(-3.0*delta))
	var target := Vector2.ZERO
	var lean_target := Vector2.ZERO
	if _partner_available:
		var local := facing.basis.inverse()*_partner_offset
		var distance := _partner_offset.length()
		var planar := Vector2(local.x,local.z)
		if planar.length_squared()>0.0001:
			lean_target=planar.normalized()
		# The eyes stay on the face even when a partner walks behind the spirit.
		target=Vector2(local.x/maxf(0.6,absf(local.z)),local.y/maxf(distance,0.6)).clamp(Vector2(-1,-1),Vector2.ONE)
		if not _attention_initialized:
			_attention_initialized=true
			_reunion_armed=distance>=REUNION_FAR
		elif distance>=REUNION_FAR:
			# Only separating rearms the greeting; staying close never repeats it.
			_reunion_armed=true
		elif distance<=REUNION_NEAR and _reunion_armed:
			_reunion_armed=false
			if throw_age>=THROW_DURATION and celebration_age>=CELEBRATION_DURATION:
				reunion_age=0.0
				reunion_sparkle_age=0.0
				show_happy(HAPPY_REUNION_DURATION)
				reunion_started.emit()
	else:
		_attention_initialized=false
		_reunion_armed=false
	_look=_look.lerp(target,1.0-exp(-5.0*delta))
	_lean_direction=_lean_direction.lerp(lean_target,1.0-exp(-5.0*delta))
	if lean_target==Vector2.ZERO and _lean_direction.length_squared()<0.000001:
		_lean_direction=Vector2.ZERO

func _apply_pose(amount: float) -> void:
	var step := sin(stride_phase)
	# Short spirits travel in little hops. Feet still counter-travel on contact.
	var hop := absf(step)*amount
	var throw_phase := throw_age/THROW_DURATION
	var compression := sin(throw_phase/0.18*PI) if throw_phase<0.18 else 0.0
	var launch := sin((throw_phase-0.18)/0.82*PI) if throw_phase>=0.18 and throw_phase<1.0 else 0.0
	var reunion := sin(reunion_age/REUNION_DURATION*PI) if reunion_age<REUNION_DURATION else 0.0
	var idle := _idle_blend*(1.0-amount)
	var dance_progress := clampf(celebration_age / CELEBRATION_DURATION, 0.0, 1.0)
	var dance := sin(PI * dance_progress) * (1.0 - amount) if celebration_age < CELEBRATION_DURATION and not _reduced_motion and not _doing.get("through",false) else 0.0
	var dance_phase := dance_progress * TAU * 3.0 + (0.0 if expression_phase == 0.0 else PI)
	var sway := sin(dance_phase) * dance
	# Phase changes the strength, never the direction, of attention to a partner.
	var lean := _lean_direction*(0.014+sin(_expression_time*0.72+expression_phase)*0.003)*idle
	if _reduced_motion:
		compression=0.0
		launch=0.0
		reunion=0.0
		lean=Vector2.ZERO
	# The whole pip leaves the ground on a hop (the feet are in the facing pivot too); the shadow stays.
	var cheer := hurrah_pose()
	facing.position=Vector3(0.0,footing+hop_lift*(HOP_REDUCED if _reduced_motion and not hop_true else 1.0)+cheer.y*(1.0-amount),0.0)
	if is_nan(_ride_ground): ground_shadow.position.y=SHADOW_TOP+footing
	ground_ring.position.y=RING_TOP+footing
	upper_body.position=Vector3(sway*0.055,hop*0.072+launch*0.27+reunion*0.11+absf(sin(dance_phase))*dance*0.10,0)
	# Positive X pitch leans +Z; negative Z roll leans +X in the facing pivot.
	upper_body.rotation=Vector3(0.035*amount+lean.y,sway*0.14,cos(stride_phase+expression_phase*0.18)*0.032*amount-lean.x+sway*0.24-turn_lean())
	var squash := compression*0.18-hop*0.035-launch*0.065
	if not _reduced_motion:
		# Down into the take-off (and down from a landing) while moving; an airborne pip stretches a little.
		squash+=hop_crouch*(1.0 if hop_squat else motion_blend)*float(StoneHops.FEEL.crouch)+(hop_give if hop_true else -minf(hop_lift/0.16,1.0)*0.05)
		upper_body.rotation.x+=hop_tip
		squash+=cheer.z*(1.0-amount)
	# A ride's hop: crouch to take off, stretch with the feet tucked, squash to land.
	var ride_tuck := 0.0
	if _hop_age<_hop_duration and not _reduced_motion:
		var phase := _hop_age/_hop_duration
		var air := _hop_contact-0.2
		var crouch := sin(phase/0.2*PI) if phase<0.2 else 0.0
		var stretch := sin((phase-0.2)/air*PI) if phase>=0.2 and phase<_hop_contact else 0.0
		var land := sin((phase-_hop_contact)/(1.0-_hop_contact)*PI) if phase>=_hop_contact else 0.0
		squash+=crouch*0.12-stretch*0.1+land*0.18
		ride_tuck=stretch*0.05
	if not _reduced_motion:
		squash+=_ride_sit*0.08
		upper_body.position.y-=_ride_sit*0.12
		upper_body.rotation+=_ride_lean
	var lick := lick_pose()
	if lick.x!=0.0 and not _reduced_motion:
		upper_body.position+=Vector3(0,LICK_RISE,LICK_REACH)*lick.x
		upper_body.rotation.x+=lick.x*LICK_LEAN
	if _bump_age<BUMP_DURATION and not _reduced_motion:
		# A bump: the body jolts back from what it walked into, squashed.
		var jolt := sin(_bump_age/BUMP_DURATION*PI)*_wobble
		upper_body.position.z-=jolt*0.04
		upper_body.rotation.x-=jolt*0.3
		squash+=jolt*0.1
	if _bonk_age<BONK_DURATION:
		# A bonk: squashed as the two meet, a tiny hop back, a soft plop.
		var jump := sin(clampf(_bonk_age/BONK_DURATION*1.25-0.15,0.0,1.0)*PI)
		var back := facing.basis.inverse()*Vector3(_bonk_away.x,0.0,_bonk_away.y)
		upper_body.position+=back*BONK_BACK*jump+Vector3(0.0,BONK_UP*_bonk_away.length()*jump,0.0)
		squash+=(Motion.kick(_bonk_age,BONK_DURATION*0.4)+Motion.kick(_bonk_age-BONK_DURATION*0.8,BONK_DURATION*0.4)*0.5)*BONK_SQUASH*_bonk_away.length()
	var flail := 0.0
	if _teeter_age<TEETER_DURATION:
		var teeter := teeter_pose()
		# x leans toward the drop, y rocks across it, both in the facing pivot.
		var local := facing.basis.inverse()*Vector3(_teeter_toward.x,0.0,_teeter_toward.y)
		var toward := Vector2(local.x,local.z).normalized()
		var across := Vector2(-toward.y,toward.x)
		var tip := toward*teeter.x+across*teeter.y
		# Positive X pitch leans +Z; negative Z roll leans +X.
		upper_body.rotation.x+=tip.y
		upper_body.rotation.z-=tip.x
		upper_body.position+=Vector3(toward.x,0.0,toward.y)*teeter.x*0.12
		squash+=teeter.z
		flail=teeter.y*2.4
	if _press>0.0:
		# Pressed: it leans away from what pushes, wobbling and squashed, until it gives.
		var local_push := facing.basis.inverse()*Vector3(_press_dir.x,0.0,_press_dir.y)
		var way := Vector2(local_push.x,local_push.z).normalized()
		var press_lean := _press*PRESS_LEAN*(PRESS_REDUCED if _reduced_motion else 1.0)
		var press_rock := 0.0 if _reduced_motion else sin(_press_time*TAU*PRESS_RATE)*PRESS_ROCK*_press
		var push_tip := way*press_lean+Vector2(-way.y,way.x)*press_rock
		upper_body.rotation.x+=push_tip.y
		upper_body.rotation.z-=push_tip.x
		upper_body.position+=Vector3(way.x,0.0,way.y)*press_lean*0.12
		if not _reduced_motion:
			squash+=_press*PRESS_SQUASH
			flail+=press_rock*2.4
	var nod := 0.0
	var felt_tilt := 0.0
	var felt_leaf := 0.0
	var spin := 0.0
	var flip := 0.0
	var gone := Vector3.ZERO
	if not (_feeling.is_empty() and _doing.is_empty()) and not _reduced_motion:
		var felt := Feelings.POSE if _feeling.is_empty() else Feelings.body(_feeling,_felt,_feel_stays)
		if not _doing.is_empty(): felt=Feelings.add(felt,Feelings.act(_doing,_did))
		facing.position.y+=felt.hop
		if felt.go>0.0 and _aim!=Vector3.INF:
			# Off to where it does it: only the drawing goes, its shadow under it.
			var away := global_transform.affine_inverse()*_aim-Vector3(0.0,footing,0.0)
			gone=away*felt.go+Vector3.UP*GO_HOP*away.length()*4.0*felt.go*(1.0-felt.go)
		flip=deg_to_rad(felt.flip)
		upper_body.position.z-=felt.back
		spin=deg_to_rad(felt.spin)
		upper_body.rotation+=Vector3(deg_to_rad(felt.lean),spin,deg_to_rad(felt.roll))
		squash+=1.0-felt.sq
		nod=deg_to_rad(felt.nod)
		felt_tilt=deg_to_rad(felt.tilt)
		felt_leaf=deg_to_rad(felt.leaf)
	# Head over heels, the whole pip about its own middle, so it lands with its head on the floor and its feet on top.
	if flip!=0.0 or facing.rotation.z!=0.0:
		facing.rotation.z=flip
		var turned := Basis(Vector3.UP,facing.rotation.y)*Vector3(FLIP_MIDDLE*sin(flip),0.0,0.0)
		facing.position=Vector3(turned.x,facing.position.y+FLIP_MIDDLE*(1.0-cos(flip)),turned.z)
	if gone!=Vector3.ZERO or _gone!=Vector3.ZERO:
		facing.position+=gone
		for under: Node3D in [ground_shadow,ground_ring]: under.position+=Vector3(gone.x-_gone.x,0.0,gone.z-_gone.z)
		_gone=gone
	if not _reduced_motion:
		squash+=1.0-Feelings.word(_word,Feelings.BOB)
		squash+=Motion.kick(start_age,START_CROUCH)*0.1-Motion.kick(start_age-START_CROUCH,START_STRETCH)*0.06
		# Past MOTION_EVENT_END the wobble is far below a pixel: rest is exact.
		if stop_age<MOTION_EVENT_END:
			squash+=Motion.settle(stop_age,0.09,2.6,7.0)
			nod+=Motion.settle(stop_age,0.14,2.2,5.5)
		squash+=landing_squash()
	squash+=_whistle_squash
	upper_body.scale=Vector3(1.0+squash*0.45,1.0-squash,1.0+squash*0.45)*(1.0+_whistle_swell)
	var settle := 0.0
	if release_age>=0.0 and release_age<RELEASE_SETTLE_DURATION and not _reduced_motion:
		var phase := release_age/RELEASE_SETTLE_DURATION
		settle=sin(phase*TAU*1.5)*SETTLE_SWING*pow(1.0-phase,2.0)
	var tilt := (_look.x*0.06+sin(_expression_time*0.91+expression_phase)*0.018*idle)*(1.0-amount*0.65)+settle-sway*0.08
	if _reduced_motion: tilt=0.0
	tilt+=felt_tilt
	var rest := _sample_pose(idle)
	# No ring floats round one that sits up on something.
	ground_ring.scale=Vector3.ONE*maxf(1.0-_seated,0.001)
	_eyes_closed=rest.eyes_closed
	face_art.request(_expression_target(),_reduced_motion or _placing)
	# Only a pose other than rest moves the body that carried props hang from.
	if rest.body_lean!=Vector3.ZERO: upper_body.rotation+=rest.body_lean
	if rest.body_drop!=0.0: upper_body.position.y-=rest.body_drop
	if rest.body_shift!=Vector3.ZERO: upper_body.position+=rest.body_shift
	torso.scale=TORSO_SCALE*rest.torso_scale
	# Face and sprout are the head's siblings: they lift and turn with it.
	var rise := Vector3(0,rest.head_lift,0)
	# A hat makes way for a carried seed or lens, and for what a hurrah holds up; the leaf follows the hat's fit.
	if _wearing!=null:
		_wearing.set_carrying(carrying_seed or is_instance_valid(_hurrah_thing),carried_radius)
		_leaf_lift.y=_wearing.leaf_lift
	head.position=HEAD_CENTER+rise
	face.position=HEAD_CENTER+rise
	head.rotation=Vector3(nod,rest.head_yaw,tilt)
	face.rotation=Vector3(nod,rest.head_yaw,tilt)
	sprout.position=HEAD_CENTER+rise+Basis(Vector3.UP,rest.head_yaw)*Basis(Vector3.RIGHT,nod)*Basis(Vector3.BACK,tilt)*(SPROUT_REST+_leaf_lift-HEAD_CENTER)
	# The leaf swings on past the head's nod: it lags, then catches up.
	sprout.rotation=Vector3(nod*1.6-(Motion.settle(stop_age-0.08,0.1,2.2,5.0) if stop_age<MOTION_EVENT_END and not _reduced_motion else 0.0),rest.head_yaw,SPROUT_LEAN+tilt+step*LEAF_STEP_ROLL*amount+settle*LEAF_SETTLE+rest.sprout_roll+flail+felt_leaf)
	# A glance adds to the eyes' attention, up to the reach that attention has:
	# glancing toward a partner off to one side turns the head, not the eyes.
	var look := (_look+rest.look).clamp(-Vector2.ONE,Vector2.ONE)
	# Each eye's blink: the resting face's own way while it rests, else today's.
	var blink := Vector2.ONE
	if not _reduced_motion and _expression_time>0.0 and Look.is_open(face_art.shown):
		blink=Look.blink(face_art.drawn() if face_art.shown==Look.NORMAL else Look.NORMAL,_expression_time,expression_phase)
	# An expression change closes and reopens the eyes (face_art); a wake
	# widens them for a moment.
	var open := face_art.openness()*(1.0+rest.eyes_wide)
	for index in range(eyes.size()):
		eyes[index].position=EYE_REST[index]+Vector3(look.x*0.018,look.y*0.009,0)
		eyes[index].scale.y=open*blink[index]
	face_art.place_eyes(eyes,look)
	for index in range(2):
		var side := -1.0 if index==0 else 1.0
		var foot_phase := fposmod(stride_phase+(PI if index==1 else 0.0),TAU)
		var swinging := foot_phase<PI
		# During contact, travel backwards by precisely the distance the body
		# advances. The planted foot no longer skates across the island.
		var reach := STRIDE_LENGTH/4.0
		var along := -cos(foot_phase)*reach if swinging else reach-(foot_phase-PI)/PI*reach*2.0
		var lift := sin(foot_phase)*0.075 if swinging else 0.0
		feet[index].position=FOOT_REST+Vector3(side*Look.FOOT_SPREAD,lift*amount+launch*0.23+reunion*0.095,along*amount)
		var tap := maxf(0.0, sin(dance_phase + (PI if index == 1 else 0.0))) * dance
		feet[index].position += Vector3(side*tap*0.075,tap*0.11,tap*0.075)
		feet[index].rotation.x=sin(foot_phase)*0.22*amount if swinging else 0.0
		feet[index].rotation.x -= tap*0.22
		if rest.body_shift!=Vector3.ZERO or rest.feet_forward!=0.0: feet[index].position+=rest.body_shift+Vector3(-side*rest.feet_in,rest.feet_lift,rest.feet_forward)
		if hop_lift>0.0 and not _reduced_motion: feet[index].position.y+=minf(hop_lift/0.08,1.0)*HOP_TUCK
		if cheer.y>0.0: feet[index].position.y+=minf(cheer.y/0.08,1.0)*HOP_TUCK*(1.0-amount)
		# They turn under the body as it spins.
		feet[index].rotation.y=spin
		if spin!=0.0: feet[index].position=feet[index].position.rotated(Vector3.UP,spin)
		if (ride_tuck!=0.0 or _ride_sit!=0.0) and not _reduced_motion: feet[index].position+=Vector3(0,ride_tuck+_ride_sit*0.04,_ride_sit*0.18)
	if lick.y>0.0 or _tongue!=null: _apply_tongue(lick.y)
	if not _doze_zs.is_empty(): _apply_doze_zs(idle)

## The pose layer's offsets this frame, faded by `idle` (none while walking).
## Reduce motion gives each pose's still frame: nothing at all for rest.
func _sample_pose(idle: float) -> SpiritIdle.Frame:
	_read_params(_pose_params)
	if _pose_blend>=1.0 or _pose_from==_pose:
		SpiritIdle.sample(_pose,_expression_time,expression_phase,_reduced_motion,_pose_context,_pose_frame)
	else:
		SpiritIdle.sample(_pose_from,_expression_time,expression_phase,_reduced_motion,_pose_context,_pose_frame_from)
		SpiritIdle.sample(_pose,_expression_time,expression_phase,_reduced_motion,_pose_context,_pose_frame_to)
		_pose_frame.blend(_pose_frame_from,_pose_frame_to,_pose_blend)
	if not _reduced_motion: _pose_frame.scale_by(idle)
	_seated=smoothstep(0.0,0.3,_pose_blend) if _pose==SpiritIdle.SIT and _pose_params.has("seat") else 0.0
	if _rise_from.is_empty(): _rise_settled=1.0 if _reduced_motion else idle
	else:
		_read_params(_rise_from)
		_seated=smoothstep(0.0,0.4,SpiritIdle.rise(_rise_age,_pose_context,_rise_frame))
		_rise_frame.scale_by(_rise_settled)
		_pose_context.clear()
		_pose_frame.add(_rise_frame)
	if _wake_age<SpiritIdle.WAKE_DURATION:
		SpiritIdle.wake(_wake_age,_reduced_motion,_wake_frame)
		_pose_frame.add(_wake_frame)
	return _pose_frame

## A pose's params as the pose reads them: a point ("toward", "seat") is global, and it is told in the facing pivot's space.
func _read_params(params: Dictionary) -> void:
	for key: Variant in params:
		var value: Variant=params[key]
		if value is Vector3:
			var local: Vector3=to_local(value) if is_inside_tree() else value-position
			_pose_context[key]=facing.basis.inverse()*local
		else: _pose_context[key]=value

## How much of the doze shows (0..1), through any blend into or out of it.
func _doze_weight() -> float:
	if _pose==SpiritIdle.DOZE: return _pose_blend
	if _pose_from==SpiritIdle.DOZE: return 1.0-_pose_blend
	return 0.0

## How much of the doze shows (0..1), for what a pip wears that goes to sleep with it
## (pip_wear/ability_back.gd).
func doze_weight() -> float:
	return _doze_weight()

## The z's rise and fade on their own cycle of the spirit clock; Reduce motion
## holds them still, part way up.
func _apply_doze_zs(idle: float) -> void:
	var weight := _doze_weight()*(1.0 if _reduced_motion else idle)
	for index in range(_doze_zs.size()):
		var z := _doze_zs[index]
		z.visible=weight>0.01
		if not z.visible: continue
		var u := float(index+1)/float(DOZE_Z_COUNT+1) if _reduced_motion else fposmod(_expression_time/DOZE_Z_CYCLE+float(index)/float(DOZE_Z_COUNT)+expression_phase*0.1,1.0)
		var drift := 0.0 if _reduced_motion else sin(u*TAU)*0.035
		z.position=DOZE_Z_BASE+DOZE_Z_RISE*u+Vector3(drift,0.0,0.0)
		z.scale=Vector3.ONE*(0.95+0.6*u)
		var alpha := (0.85 if _reduced_motion else sin(u*PI))*weight
		z.modulate.a=alpha
		z.outline_modulate.a=alpha*0.8

## The z's are the kit's small glyphs over a spirit (kit/badges.gd), kept
## over the bell's frame and the badge the way the badge is.
func _build_doze_zs() -> void:
	for index in range(DOZE_Z_COUNT):
		var z := Badges.glyph(self, "z", DOZE_Z_BASE, Badges.CREAM, Badges.OUTLINE)
		z.name="DozeZ%d" % index
		z.set_meta(POSE_PART, true)
		z.no_depth_test=true
		z.outline_render_priority=1
		z.render_priority=2
		z.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		z.visible=false
		_doze_zs.append(z)

func play_throw() -> void:
	# Called only for an observed held -> flying transition, never from a button.
	throw_age=0.0
	release_age=-THROW_DURATION
	reunion_age=REUNION_DURATION

func play_carry_release() -> void:
	# A Lighthouse offer is a successful release, not an invented throw arc.
	release_age=0.0

## One hop of a ride, `duration` seconds, its feet touching down at `contact`
## of it: a crouch to take off, a stretch in the air with the feet tucked, then
## a footstep (the footstep cue) and a squash on the ground.
func play_hop(duration: float, contact: float = 0.8) -> void:
	_hop_duration=maxf(duration,0.05)
	_hop_contact=clampf(contact,0.3,0.95)
	_hop_age=0.0
	_hop_landed=false

## Shows `feeling` (feelings.gd) with a line it says for `seconds`, or with one it only hears (`aloud` false): its face, and
## a small move of the body that Reduce motion leaves out. Walking on ends the move.
func feel(feeling: String, seconds: float, aloud: bool, reduced: bool) -> void:
	var asked := Feelings.entry(feeling)
	# The next page of the same line goes on with it.
	if asked==_feeling and _felt>=0.0:
		_feel_stays=_felt+Feelings.stay(seconds)
		_show_feeling()
		return
	_feeling=asked
	_feel_stays=Feelings.stay(seconds)
	_felt=0.0 if aloud or reduced else -Feelings.REACT
	if _felt>=0.0: _begin_feeling()

func _begin_feeling() -> void:
	_show_feeling()
	if _feeling.has("sound"): feeling_began.emit(str(_feeling.sound))

func _show_feeling() -> void:
	if _feeling.face!=Look.NORMAL: show_expression(_feeling.face,_feel_stays)

func _advance_feeling(delta: float) -> void:
	var unseen := _felt<0.0
	_felt+=delta
	if unseen and _felt>=0.0: _begin_feeling()
	if _felt>=_feel_stays or motion_blend>0.5: _feeling={}

## Plays the action `row` (services/talk_actions.gd) once: poses of its own whole body, for a pip has no hands, or a move it has
## already. `aim`: whoever it does it to (m), Vector3.INF for nobody. `landed` is called at each of its hits. Only the drawing
## moves, walking on ends it, and with Reduce motion nothing does.
func do_action(row: Dictionary, aim: Vector3, landed: Callable, reduced: bool, over := false) -> void:
	if reduced and row.has("face"):
		# Nothing moves; the face alone is there for as long.
		_doing={"face":row.face,"act":[[TalkActions.length(row.act),{}]]}
		_did=0.0
		show_expression(StringName(row.face), TalkActions.length(row.act))
		return
	if reduced or (over and not row.has("hold_at")): return
	_aim=aim
	if str(row.get("play","")) == "bonk":
		var away := Vector2(global_position.x-aim.x,global_position.z-aim.z) if aim!=Vector3.INF else -Vector2(sin(facing.rotation.y),cos(facing.rotation.y))
		play_bonk(away.normalized(), false)
		return
	if str(row.get("play",""))=="lick":
		play_lick()
		return
	_doing=row
	_did=float(row.hold_at) if over else 0.0
	_landed=landed
	if row.has("mood"): show_expression(StringName(row.get("face", Feelings.entry(row.mood).face)), TalkActions.length(row.act))

## It says a word of its line in a talk: a small bob, with Reduce motion none.
func say_word() -> void:
	_word=0.0

func end_action() -> void:
	# One with "hold_at" stays as it is at that second until it is let go, and only then comes out of it.
	if _doing.has("hold_at") and _did<=float(_doing.hold_at):
		_doing=_doing.merged({"held":false},true)
		return
	# A face of its own goes with it.
	if _doing.has("face") and _reaction==StringName(_doing.face): _clear_reaction()
	_doing={}

## Ends `row` if it is still what it plays (do_action), never an action since.
func stop_action(row: Dictionary) -> void:
	if is_same(_doing,row): _doing={}

## A pip holds no pose past its line.
func let_go() -> void:
	pass

func acting() -> bool:
	return not _doing.is_empty()

func landing() -> bool:
	return TalkActions.busy(_doing,_did)

func _advance_action(delta: float) -> void:
	var was := _did
	_did+=delta
	if _doing.has("hold_at") and _doing.get("held",true): _did=minf(_did,float(_doing.hold_at))
	for _hit in TalkActions.hits(_doing,was,_did):
		if _landed.is_valid(): _landed.call()
	if _did>=TalkActions.length(_doing.act) or (motion_blend>0.5 and not _doing.get("through",false)): _doing={}

## A small bump against a barrier it may not pass (a shut gate, a rope, a
## stair's chain): the body jolts back and squashes, and the face starts.
## Called for a refusal found from recorded input, so a replay bumps alike.
## Reduce motion keeps only the face. `struck`: something hit the pip (a soaking), so
## the jolt plays out even while it walks on.
func play_bump(reduced: bool, struck: bool = false) -> void:
	show_expression(Look.SURPRISED, BUMP_FACE)
	_start_wobble()
	_struck=struck
	if not reduced: _bump_age = 0.0

## A bonk into the other pip, which stands the other way from `away` (x, z, in
## the parent's space; its length, up to 1, is how hard): a quick squash, a tiny
## hop back and a startled face. Called for the simulation's own bonk, so a
## replay bonks alike. Only the drawing moves. Reduce motion keeps only the face.
func play_bonk(away: Vector2, reduced: bool) -> void:
	show_expression(Look.SURPRISED, BONK_FACE)
	if reduced: return
	_bonk_away = away.limit_length(1.0)
	_bonk_age = 0.0

## A wobble at a drop it may not walk off (water, a gap, the map's edge),
## `toward` it (x, z, in the parent's space): it tips out over the drop, rocks
## and steadies, startled, facing as it did (Reduce motion: a small lean). Called for a step cut at a drop
## found from recorded input (barrier_refusals.gd), so a replay teeters alike.
## Only the body leans: it never turns the pip, and walking on ends it (set_stick).
func play_teeter(toward: Vector2, reduced: bool) -> void:
	show_expression(Look.SURPRISED, TEETER_FACE)
	if toward.is_zero_approx(): toward = Vector2(sin(facing.rotation.y), cos(facing.rotation.y))
	_teeter_toward = toward.normalized()
	_start_wobble()
	_teeter_age = 0.0

## The teeter now: x the lean out toward the drop and y the rock across it
## (radians), z its squash (negative stretches). All 0 once it ends. Reduce
## motion keeps only a small lean.
func teeter_pose() -> Vector3:
	if _teeter_age>=TEETER_DURATION: return Vector3.ZERO
	var age := _teeter_age
	var fade := 1.0-smoothstep(TEETER_DURATION*0.4,TEETER_DURATION,age)
	var out := sin(minf(age/TEETER_TIP,1.0)*PI*0.5)*fade
	if _reduced_motion: return Vector3(out*TEETER_LEAN*TEETER_REDUCED,0.0,0.0)*_wobble
	# Pulling back from the edge it overshoots a little before it steadies.
	var lean := out*TEETER_LEAN-Motion.kick(age-TEETER_DURATION*0.5,TEETER_DURATION*0.4)*TEETER_LEAN*0.3
	var rock := sin((age-TEETER_TIP)*TAU*TEETER_RATE)*TEETER_ROCK*smoothstep(0.0,TEETER_TIP,age-TEETER_TIP*0.5)*pow(1.0-age/TEETER_DURATION,1.5)
	# A "whoa": a stretch up as it tips, and a little plop as it steadies.
	var squash := -Motion.kick(age,TEETER_TIP*1.4)*0.09+Motion.kick(age-TEETER_DURATION*0.62,TEETER_DURATION*0.3)*0.07
	return Vector3(lean,rock,squash)*_wobble

## Something that will not give presses on the spirit: `amount` 0 (nothing) to
## 1 (as hard as it goes) and the way it pushes, `away` (x, z, in the parent's
## space). It leans that way, wobbles and squashes, and the face strains; 0
## lets go (the strained face lingers a moment). Called every frame by the
## piece doing the pressing (kit/pieces/swing.gd), from the drawing alone.
func set_pressed(amount: float, away: Vector2 = Vector2.ZERO) -> void:
	_press=clampf(amount,0.0,1.0)
	if _press>0.0 and not away.is_zero_approx(): _press_dir=away.normalized()
	if _press>0.0 and not _press_face:
		_press_face=true
		show_expression(Look.SQUEEZE,600.0)
	elif _press<=0.0 and _press_face:
		_press_face=false
		if _reaction==Look.SQUEEZE and _reaction_age<_reaction_duration: _reaction_duration=_reaction_age+PRESS_FACE_LINGER

## Holds up what it carries, nothing, or `thing` (not yet in the tree; the pip's from now on and gone after it), and is
## pleased about it, with sparkles. Played from an event of the rules ("hurrah:<slot>"), so a replay cheers alike. `reduced`
## (Reduce motion) keeps the thing and the face, and drops the hops and the sparkles.
func play_hurrah(reduced: bool, thing: Node3D = null) -> void:
	_end_hurrah()
	show_expression(Look.YAY,HURRAH_DURATION)
	_hurrah_age=0.0
	_hurrah_length=HURRAH_DURATION
	if not reduced: reunion_sparkle_age=0.0
	if thing==null: return
	_hurrah_thing=thing
	_hurrah_box=Primitives.bounds(thing)
	_hurrah_scale=thing.scale
	add_child(thing)
	_hold_hurrah_thing()

## The hurrah `age` seconds in (-1 for none) on somebody else's clock: an ending's, a still picture's. Set every frame it lasts,
## before advance_motion; `immediate` poses it now.
func set_hurrah(age: float, length: float = HURRAH_DURATION, immediate: bool = false) -> void:
	var on := age>=0.0 and age<length
	if on and _hurrah_age<0.0 and age<REUNION_SPARKLE_DURATION and not immediate: reunion_sparkle_age=age
	_hurrah_age=age if on else -1.0
	_hurrah_length=length
	_hurrah_set=true
	if immediate: _place(motion_blend)

func _end_hurrah() -> void:
	_hurrah_age=-1.0
	if is_instance_valid(_hurrah_thing): _hurrah_thing.queue_free()
	_hurrah_thing=null

## Clearly over its head from the first frame to the last, never on the way through it (pips have no arms): it grows where
## it is held, HURRAH_GROW times its size, its middle over the pip's and turned the way the pip faces, then goes on up as it
## shrinks away.
func _hold_hurrah_thing() -> void:
	if not is_instance_valid(_hurrah_thing): return
	var size := 1.0-pow(1.0-hurrah_pose().x,2.0)
	_hurrah_thing.visible=size>0.0
	if size<=0.0: return
	var away := 1.0-size if _hurrah_age>_hurrah_length*0.5 else 0.0
	# The half height is added outside the body, so a squash at a landing never dips the thing towards the head.
	var half := _hurrah_box.size.y+_hurrah_box.size.z*HURRAH_TILT
	var middle := facing.transform*(upper_body.transform*Vector3(0.0,_hurrah_height(0.0),0.0))+Vector3(0.0,half*0.5*HURRAH_GROW+HURRAH_AWAY*away,0.0)
	_hurrah_thing.scale=_hurrah_scale*size*HURRAH_GROW
	_hurrah_thing.rotation.y=facing.rotation.y
	_hurrah_thing.position=middle-_hurrah_thing.basis*_hurrah_box.get_center()

## How high the middle of a thing sits held up, `half` its height (m): its underside HURRAH_GAP over where a carried thing's
## would be, clear of the head or the hat on it.
func _hurrah_height(half: float) -> float:
	return carry_height(0.0)+_seed_lift+HURRAH_GAP+half

## The top (m) of what it holds up in a hurrah, over its feet; 0 with nothing held up.
func held_up_top() -> float:
	if not is_instance_valid(_hurrah_thing) or not _hurrah_thing.visible: return 0.0
	return (_hurrah_thing.transform*_hurrah_box).end.y

func hurrahing() -> bool:
	return _hurrah_age>=0.0

## The hurrah now: x how far up what it holds is (0 to 1), y the height of its hop (m), z its squash (negative stretches).
func hurrah_pose() -> Vector3:
	if _hurrah_age<0.0: return Vector3.ZERO
	if _reduced_motion: return Vector3(1.0,0.0,0.0)
	var up := smoothstep(0.0,HURRAH_RISE,_hurrah_age)*(1.0-smoothstep(_hurrah_length-HURRAH_LOWER,_hurrah_length,_hurrah_age))
	var high := 0.0
	var squash := 0.0
	for hop: Array in HURRAH_HOPS:
		# A hop with no time left to land in is not begun.
		if float(hop[0])+float(hop[1])+HURRAH_LAND>_hurrah_length: break
		var air := Motion.kick(_hurrah_age-float(hop[0]),float(hop[1]))
		var share := float(hop[2])/float(HURRAH_HOPS[0][2])
		high+=air*float(hop[2])
		squash+=(Motion.kick(_hurrah_age-float(hop[0])+0.08,0.1)*0.1-air*0.05+Motion.kick(_hurrah_age-float(hop[0])-float(hop[1]),HURRAH_LAND)*0.12)*share
	return Vector3(up,high,squash)

## Licks what it faces once. Reduce motion keeps the tongue and drops the lean.
func play_lick() -> void:
	_lick_age=0.0
	_lick_length=LICK_DURATION
	# A scene's clock may have had the last word on it.
	_lick_set=false

## The lick `age` seconds in (-1 for none) on somebody else's clock, as set_hurrah() is.
func set_lick(age: float, length: float = LICK_DURATION, immediate: bool = false) -> void:
	_lick_age=age if age>=0.0 and age<length else -1.0
	_lick_length=length
	_lick_set=true
	if immediate: _place(motion_blend)

## The lick now: x how far it leans in (0 to 1, below 0 as it starts back from it), y how far the tongue is out (0 to 1).
func lick_pose() -> Vector2:
	if _lick_age<0.0: return Vector2.ZERO
	# A longer one is as quick there and back, and stays on what it touches for the rest.
	var held := maxf(_lick_length-LICK_DURATION,0.0)
	var on := (LICK_TOUCH+0.12)*LICK_DURATION
	var u := (_lick_age-clampf(_lick_age-on,0.0,held))/(_lick_length-held)
	return Vector2(smoothstep(0.0,LICK_TOUCH,u)-1.35*smoothstep(LICK_TOUCH+0.12,0.78,u)+0.35*smoothstep(0.78,1.0,u),smoothstep(0.12,LICK_TOUCH-0.05,u)*(1.0-smoothstep(LICK_TOUCH+0.15,0.8,u)))

func _apply_tongue(out: float) -> void:
	if _tongue==null:
		_tongue=_part(Meshes.tongue(),_body_material(Look.TONGUE),TONGUE_AT,head)
		_tongue.name="Tongue"
	_tongue.visible=out>0.01 and head.visible
	_tongue.position.z=TONGUE_AT.z+TONGUE_OUT*out

## A ride's seated tuck (`sit` 0 to 1: the body drops and the feet come
## forward) and its lean (radians, in the facing pivot: +x leans forward).
func set_ride_pose(sit: float, lean: Vector3) -> void:
	_ride_sit=clampf(sit,0.0,1.0)
	_ride_lean=lean

## A ride tips the whole spirit by `turn` (in its parent's space) from how it
## stood, over to head down and back; its ground shadow and ring, which belong
## on the floor, are not drawn meanwhile. end_ride() stands it up again.
func set_ride_turn(turn: Basis) -> void:
	if _ride_stood.is_empty(): _ride_stood=[basis,ground_shadow.visible,ground_ring.visible]
	basis=turn*(_ride_stood[0] as Basis)
	ground_shadow.visible=false
	ground_ring.visible=false

## A ride carries the pip over a floor `height` high (its parent's space): the
## shadow stays on that floor, slid along the sun as far as the pip is above
## it, however the pip is tipped. INF for none (it sits in something that
## casts its own). end_ride() puts it back under its feet.
func set_ride_ground(height: float) -> void:
	if is_nan(_ride_ground): _ride_shadow=ground_shadow.visible if _ride_stood.is_empty() else bool(_ride_stood[1])
	_ride_ground=height
	ground_shadow.visible=_ride_shadow and is_finite(height)
	if not is_finite(height): return
	var above := position.y-height
	var at := ContactShadows.pip_slide()*maxf(above,0.0)+Vector3(0,SHADOW_TOP-above,0)
	var back := basis.inverse()
	ground_shadow.transform=Transform3D(back,back*at)

## A seated rider looks `toward` (its parent's space, before any tip) and holds
## that way: being carried does not turn it.
func set_ride_facing(toward: Vector3) -> void:
	var own: Vector3=(_ride_stood[0] as Basis).inverse()*toward if not _ride_stood.is_empty() else toward
	facing_target=atan2(own.x,own.z)
	facing.rotation.y=facing_target
	_ride_held=true

## Which way it looks now, in its parent's space before any tip.
func ride_heading() -> Vector3:
	var own := Vector3(sin(facing.rotation.y),0,cos(facing.rotation.y))
	return (_ride_stood[0] as Basis)*own if not _ride_stood.is_empty() else own

## A ride's face (the existing expressions, spirit_look.gd), held until the
## ride lets go.
func set_ride_face(face: StringName) -> void:
	show_expression(face,600.0)
	_ride_face=true

## The ride let go: no hop, no tuck, no lean, and its face goes: at once, or
## after `linger` seconds (a ride that landed keeps it through its bounce).
func end_ride(linger: float = 0.0) -> void:
	if _ride_face:
		_ride_face=false
		if linger>0.0 and _reaction_age<_reaction_duration: _reaction_duration=_reaction_age+linger
		else:
			_clear_reaction()
			_refresh_expression()
	_hop_age=_hop_duration
	_hop_landed=true
	_ride_sit=0.0
	_ride_lean=Vector3.ZERO
	_carried=false
	_ride_held=false
	if not _ride_stood.is_empty():
		basis=_ride_stood[0]
		ground_shadow.visible=_ride_stood[1]
		ground_ring.visible=_ride_stood[2]
		_ride_stood=[]
	if not is_nan(_ride_ground):
		_ride_ground=NAN
		ground_shadow.transform=Transform3D(Basis(),Vector3(0,SHADOW_TOP+footing,0))
		ground_shadow.visible=_ride_shadow

## A frame of being carried by a ride (which moves the spirit itself): the
## spirit turns toward where it has been carried since the last frame, and its
## feet do not walk.
func advance_carried(delta: float, reduced_motion: bool) -> void:
	var planar := Vector2(position.x-_carried_from.x,position.z-_carried_from.z)
	if _carried and not _ride_held and delta>0.0 and planar.length()/delta>0.025: facing_target=atan2(planar.x,planar.y)
	_carried_from=position
	_carried=true
	advance_motion(Vector3.ZERO,delta,reduced_motion)

## A frame of blowing the whistle, while the world stands still: turned to `yaw`, shaped by `squash` and
## `swell`, the face running on. All zero and the old yaw puts it back exactly. Presentation only.
func pose_whistle(yaw: float, squash: float, swell: float, delta: float) -> void:
	facing.rotation.y=yaw
	facing_target=yaw
	_whistle_squash=squash
	_whistle_swell=swell
	motion_blend=move_toward(motion_blend,0.0,delta*8.0)
	_advance_expression(delta)
	_apply_pose(motion_blend)

## Carries something `radius` m across (half its widest side) over the head
## from now on: a seed, a lens or any carried item (kit/pieces/carried_item.gd),
## until the world sets carrying_seed false. Returns the scale to draw it at:
## 1, or less for anything wider than `most`, and more while a hurrah holds it up (HURRAH_GROW). `height`: how tall it is, when that is less than across (a hurrah
## holds it that much closer).
func hold_overhead(radius: float, height: float = INF, most: float = CARRY_RADIUS_MOST) -> float:
	carrying_seed=true
	carried_radius=minf(radius,most)
	var size := carried_radius/radius if radius>0.0 else 1.0
	_carried_half=height*0.5*size
	return size*lerpf(1.0,HURRAH_GROW,hurrah_pose().x)

## Where the middle of what it carries over its head sits now, in its
## parent's space (the one place every world holds a carried thing).
func carry_point() -> Vector3:
	return position+carry_anchor_position()

func carry_anchor_position() -> Vector3:
	var seed_hop := absf(sin(stride_phase))*0.08*motion_blend if not _reduced_motion else 0.0
	var wobble := Vector3.ZERO
	if carrying_seed and not _reduced_motion:
		wobble=Vector3(sin(stride_phase+expression_phase)*0.022*motion_blend+sin(_expression_time*1.8+expression_phase)*0.004*_idle_blend,0,cos(stride_phase+expression_phase)*0.012*motion_blend)
	return facing.transform*(upper_body.transform*(Vector3(0,lerpf(carry_height(carried_radius)+_seed_lift,_hurrah_height(minf(_carried_half,carried_radius)*HURRAH_GROW),hurrah_pose().x),0)+wobble))+Vector3(0,seed_hop,0)

## How high a carried seed or lens of `radius` sits over the upper body's
## origin. The wider Lighthouse lens also clears the sprout beside the head.
## A cap may lift it (pip_outfit.gd lift_seed).
static func carry_height(radius: float) -> float:
	return 0.925+radius+maxf(0.0,radius-0.13)*0.5

func photo_anchor_height() -> float:
	# Clear the sprout, carried seed and the highest point of the throw hop.
	return carry_anchor_position().y+carried_radius+0.08 if carrying_seed else upper_body.position.y+upper_body.scale.y*1.10

func _build_reunion_sparkles() -> void:
	reunion_sparkles.name="ReunionSparkles"
	add_child(reunion_sparkles)
	# The game's four-pointed sparkle (kit/sparkle_star.gd), shared by every spirit.
	var shape := SparkleStar.star()
	var material := SparkleStar.look(Color("fff0bc"))
	for index in range(REUNION_SPARKLE_COUNT):
		var sparkle := MeshInstance3D.new()
		sparkle.name="Sparkle%d" % index
		sparkle.mesh=shape
		sparkle.material_override=material
		sparkle.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		reunion_sparkles.add_child(sparkle)

func _clear_reunion_sparkles() -> void:
	reunion_sparkle_age=REUNION_SPARKLE_DURATION
	reunion_sparkles.hide()

func _apply_reunion_sparkles() -> void:
	# Advance with the character clock, so pause and replay placement need no timers.
	if reunion_sparkle_age>=REUNION_SPARKLE_DURATION or _reduced_motion:
		reunion_sparkles.hide()
		return
	reunion_sparkles.show()
	var progress := reunion_sparkle_age/REUNION_SPARKLE_DURATION
	var spread := 0.22+0.30*(1.0-pow(1.0-progress,2.0))
	var size := 0.055*minf(1.0,0.2+progress*10.0)*pow(1.0-progress,0.7)
	for index in range(REUNION_SPARKLE_COUNT):
		var sparkle: MeshInstance3D=reunion_sparkles.get_child(index)
		var angle := float(index)*TAU/REUNION_SPARKLE_COUNT+expression_phase*0.31
		sparkle.position=Vector3(cos(angle)*spread,0.43+float(index%3)*0.13+progress*0.30,sin(angle)*spread)
		sparkle.scale=Vector3.ONE*size

## A body part: a shared mesh (spirit_meshes.gd) with a material.
func _part(shape: Mesh, material: Material, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(shape, material, at, parent)

## The kit's shared matte material for a body colour: every spirit of that
## colour uses the same one (anything that changes it takes a copy first).
static func _body_material(color: Color) -> StandardMaterial3D:
	return Primitives.shared_material(color, 0.9)

func _mesh(shape: Mesh, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh=shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=0.9
	if color.a<1.0:
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material_override=mat
	mesh.position=at
	parent.add_child(mesh)
	return mesh
