extends Node3D
## The snail (kit/props.gd "snail", and the washed pipsport's rider, kit/pieces/carried_item.gd): its body and shell keep still and its
## two eye stalks sway a little, each in its own time; now and then one of them pulls in and comes out again.
## Decoration only, a function of the world's time like kit/gull.gd: the world that shows it calls pose_at while it is on screen
## (island_world.gd enliven), and rest() under Reduce motion.
const Models = preload("res://presentation/kit/models.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const StoryBits = preload("res://presentation/kit/story_bits.gd")
const STALKS := ["snail_eye_l", "snail_eye_r"]
## How far a stalk leans (radians), how far it pulls in (a share of its height), how long that takes and how often it may (s).
const LEAN := 0.13
const PULL := 0.42
const PULL_SECONDS := 1.1
const BEAT := 3.7

var _stalks: Array[Node3D] = []

func build(colors: Dictionary) -> void:
	name = "SnailRig"
	Models.moving(StoryBits.MODEL, "snail", colors, self)
	for part: String in STALKS: _stalks.append(Models.moving(StoryBits.MODEL, part, colors, self))

func rest() -> void:
	for stalk: Node3D in _stalks: stalk.basis = Basis.IDENTITY

func pose_at(time: float) -> void:
	for index: int in _stalks.size():
		var t := time + float(index) * 1.63
		var lean := LEAN * (0.7 * sin(t * 1.05) + 0.3 * sin(t * 0.43 + 1.0))
		var nod := LEAN * 0.6 * sin(t * 0.71 + 2.0)
		var beat := int(t / BEAT) * 2 + index
		var pulled := PULL * Motion.kick(fposmod(t, BEAT) - 1.2, PULL_SECONDS) if (beat * 7 + 3) % 5 < 2 else 0.0
		_stalks[index].basis = Basis.from_euler(Vector3(nod, 0.0, lean)) * Basis.from_scale(Vector3(1.0, 1.0 - pulled, 1.0))
