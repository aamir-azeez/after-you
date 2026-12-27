extends RefCounted
## What every Home keepsake builder does (presentation/keepsakes/*.gd extend
## this). A chapter names its builder in its descriptor's home_keepsake
## (content/chapters/index.gd); the layer (presentation/home_keepsake_layer.gd)
## places, folds, plays and resets it, so a builder is geometry and timing only.
##
## - build(root, state) adds plain geometry under root (no scripts) and returns
##   its moving parts by name (and any plain values play() needs). Everything
##   else is still and folds into Home's shared batches, so a still node is
##   never returned. A moving part may be a container: its own still pieces
##   fold into a batch under it, so a cutaway, a row of bells or a set of
##   windows moves, fades or lights as one part. Parts made for a tap go under
##   anim.fx, in root's frame. `state` holds the earned upgrades: "together",
##   "hard", "top" (bools). An empty state is the base look. Each keepsake puts its upgrades
##   where its board draws them; a Hard plinth is a node named "Footing".
## - beats(state) is the tap's timeline: the base beat, then one per earned
##   upgrade, each {"beat", "time"}. The base takes at most BASE_MAX seconds and
##   each upgrade at most UPGRADE_MAX. The layer then eases every part back to
##   its rest pose over SETTLE seconds, except what the beats anim.keep() (or
##   anim.spin()): that stays as the tap left it while Home shows, until the
##   keepsake is pressed again. press_again() says what that press does:
##   REPLAY puts it back to rest and plays it from the start; SWITCH plays its
##   "off" beat (off_time() long, at most UPGRADE_MAX), after which everything
##   goes back to rest.
## - play(beat, anim, parts, state) adds one beat to the tap through anim
##   (presentation/keepsakes/keepsake_anim.gd), times from the beat's start.
##   When the pip set it off in Explore, anim.rider is the pip and play() may
##   carry it (anim.carry); a tap from the menu has no rider.
## - materials() lists every look it draws, the tap's and the stay's included,
##   for the GL warm-up's coverage (services/gl_warmup.gd).
## - footprint() is the ground it covers with every upgrade (x and z in its own
##   frame), for taps, naming it in Explore and the layout checks.
##
## How the pip sets it off in Explore, all in its own frame and metres. The
## layer checks these only on a step the pip takes, never at rest:
## - trigger(): {"area": Rect2} plays it when the pip walks in (once, until it
##   has walked out again); {"line": [Vector2, Vector2]} plays it when a step
##   crosses that segment (an arch walked through); {} for none (the Explore
##   action and a tap still play it).
## - stay(): a Rect2 the pip can be inside of (a house, a path);
##   arrive(), follow() and depart() run as it walks in, along and out.
##   Rect2() for none. floor() is the height the pip stands at in there.
## - gates(parts, state, at): solids a moving part stands as only while shut
##   (a door), read live on each step; a push into one sets the keepsake off.
## - seats(state): where a pip can sit (home_keepsake_layer.gd seat_near()).
## - solids(state): what the pip may not walk into; walkways(): extra ground
##   off the islands (a jetty).
## - ride_start(state, from): where the pip must stand to ride, when the
##   Explore action sets it off from somewhere it cannot (null: anywhere);
##   ride_overhead(state): ground under low parts that the hops round to
##   there, and every Explore walk, keep off.
const Parts = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Anim = preload("res://presentation/keepsakes/keepsake_anim.gd")
const BASE_MAX := 4.45
const UPGRADE_MAX := 0.8
## The layer's ease back to rest after the last beat.
const SETTLE := 0.3
const UPGRADES := ["together", "hard", "top"]
## What pressing a keepsake that holds its end state does (press_again()).
const REPLAY := "replay"
const SWITCH := "switch"

func build(root: Node3D, state: Dictionary) -> Dictionary:
	return {}

## The base beat's length, and each upgrade beat's.
func base_time() -> float:
	return 2.2

func upgrade_time(_beat: String) -> float:
	return 0.7

func beats(state: Dictionary) -> Array:
	var result: Array = [{"beat": "base", "time": base_time()}]
	for beat: String in UPGRADES:
		if state.get(beat, false): result.append({"beat": beat, "time": upgrade_time(beat)})
	return result

func play(_beat: String, _anim: RefCounted, _parts: Dictionary, _state: Dictionary) -> void:
	pass

func press_again() -> String:
	return REPLAY

## The "off" beat's length, for a keepsake that SWITCHes.
func off_time() -> float:
	return 0.0

## Every upgrade on, for the warm-up and the budget checks.
func full_state() -> Dictionary:
	return {"together": true, "hard": true, "top": true}

## Every look the keepsake draws with every upgrade on, at rest, through a
## whole tap with a rider and through a stay: built and played once, unseen,
## without a Tween.
func materials() -> Array[Material]:
	var state := full_state()
	var root := Node3D.new()
	var parts := build(root, state)
	var anim := Anim.new()
	anim.fx = Node3D.new()
	root.add_child(anim.fx)
	anim.rider = Node3D.new()
	root.add_child(anim.rider)
	for beat: Dictionary in beats(state): play(str(beat.beat), anim, parts, state)
	if press_again() == SWITCH: play("off", anim, parts, state)
	var result: Array[Material] = []
	if stay().has_area():
		var visit := Node3D.new()
		root.add_child(visit)
		arrive(visit, parts, state)
		follow(visit, parts, state, stay().get_center())
	for found: Node in root.find_children("*", "MeshInstance3D", true, false):
		var look := (found as MeshInstance3D).material_override
		if look != null and not result.has(look): result.append(look)
	for look: Material in anim.looks:
		if not result.has(look): result.append(look)
	root.free()
	return result

## Lights a gold piece's gold parts brightly from `at`; the rest pose puts
## them back.
func brighten(anim: RefCounted, piece: Node3D, at: float) -> void:
	for found: Node in piece.get_children():
		if found is MeshInstance3D and (found as MeshInstance3D).material_override == Parts.gold(): anim.set_at(found, "material_override", Parts.gold(true), at)

## The ground it covers, every upgrade on.
func footprint() -> Rect2:
	return Rect2(-0.5, -0.5, 1.0, 1.0)

# --- in Explore ---------------------------------------------------------------------

func trigger() -> Dictionary:
	return {}

func stay() -> Rect2:
	return Rect2()

## Where the pip must stand for its ride when the Explore action sets it off
## from `from` (this frame), or null when it rides from where it stands. The
## layer hops the pip round the solids to there first (ride_approach.gd), and
## plays it as a tap, without the pip, when there is no way round.
func ride_start(_state: Dictionary, _from: Vector3) -> Variant:
	return null

## The ground under parts that hang too low for the pip to pass beneath (the
## Rolling Rail's dip), in every look: the hops round to ride_start() keep off
## it, and so does an Explore walk (home_keepsake_layer.gd), which a pip
## standing under it when it appears leaves by any way out.
func ride_overhead(_state: Dictionary) -> Array[Rect2]:
	return []

## A ride_start() for a ride that boards from `area`: null when `from` stands
## in it, else its middle on the grass.
static func start_in(area: Rect2, from: Vector3) -> Variant:
	if area.has_point(Vector2(from.x, from.z)): return null
	return Vector3(area.get_center().x, 0, area.get_center().y)

## The pip walked into the stay: make what it shows under `visit` (freed when
## the pip leaves) and change any part it needs (put back in depart()).
## Returns a cue to play now ("" for none; `state` holds its "sounds").
func arrive(_visit: Node3D, _parts: Dictionary, _state: Dictionary) -> String:
	return ""

## The pip took a step inside the stay, now at `at`. Returns a cue, as arrive().
func follow(_visit: Node3D, _parts: Dictionary, _state: Dictionary, _at: Vector2) -> String:
	return ""

## The pip walked out (or Explore ended): put back what arrive() changed.
func depart(_parts: Dictionary, _state: Dictionary) -> void:
	pass

## A tap is over, however it ended, and every part is back at rest (or kept):
## put back what the layer cannot (a shader's or a multimesh's own values).
func rest(_parts: Dictionary) -> void:
	pass

## The height the pip stands at, at `at` inside the stay.
func floor(_state: Dictionary, _at: Vector2) -> float:
	return 0.0

func solids(_state: Dictionary) -> Array[Rect2]:
	var result: Array[Rect2] = [footprint()]
	return result

func walkways() -> Array[Rect2]:
	return []

## Solids a moving part stands as only while it is drawn shut (the house's
## door), read from `parts` as drawn now on every Explore step, in its own
## frame. `at` is where the pip stands, so a pip already behind one is never
## shut in. `parts` is empty for an outline, which never opens.
func gates(_parts: Dictionary, _state: Dictionary, _at: Vector2) -> Array[Rect2]:
	return []

## Seats a spirit can sit on, in the keepsake's own frame, each {"at": where the
## sitting body goes (on the seat's top, its back to the backrest), "radius":
## metres its feet hang forward of that, "zone": how near a still pip must stand,
## "face": the way it looks (a yaw, 0 toward +z), "inside": true for one that
## exists only while a pip is in the stay, "path": waypoints (x and z) from open
## ground to the seat, the last at the seat's own spot (inside, through the door;
## clear of solids), "rock": the name of a moving part (parts of build()) that
## rocks while the seat is taken}. An explorer that stops in a seat's zone sits on
## it, and the friend's wandering pip walks a free outside seat's path now and then,
## sits, and walks the path back out.
func seats(_state: Dictionary) -> Array:
	return []

## A round piece's solid: three rects whose corners lie on its circle, so the
## pip walks round it as drawn, with no square corners standing out past it.
static func round_solid(middle: Vector2, radius: float) -> Array[Rect2]:
	var wide := radius * 0.924
	var narrow := radius * 0.383
	var square := radius * 0.707
	return [Rect2(middle.x - wide, middle.y - narrow, wide * 2.0, narrow * 2.0), Rect2(middle.x - narrow, middle.y - wide, narrow * 2.0, wide * 2.0),
		Rect2(middle.x - square, middle.y - square, square * 2.0, square * 2.0)]

## How large a chapter's corner draws its first look (island_world.gd).
func landmark_scale() -> float:
	var size := footprint().size
	return minf(0.62, 1.1 / maxf(0.01, maxf(size.x, size.y)))
