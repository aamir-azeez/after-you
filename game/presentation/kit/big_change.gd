extends RefCounted
## A big change: a piece whose move players should notice wherever it is,
## even off screen. The view gets a small soft kick as it starts and a bigger
## thump as it ends (the camera kit, presentation/camera_exploration.gd kick();
## strength from the piece's HEFT, see gain()) with dust and, in the player's
## own turn, a buzz: both are the shared impacts (kit/impacts.gd big_change).
## The Haptics setting turns off the shake and the buzz, Reduce motion the shake. Its sound is the shared sound map's
## (services/chapter_sound_map.gd), never this file's: a cue's pitch must
## follow the recorded tick, and a world only sees the ticks it shows.
##
## A world reports a piece that starts to move with note_big_change(kind, id,
## seconds) (presentation/island_world.gd). KINDS says which kinds are on; a
## chapter's descriptor "big_change" block ({kind: bool}, content/chapters/
## index.gd) turns a kind on or off for that chapter alone.
const Index = preload("res://content/chapters/index.gd")
const NO_BLOCK := {}
const KINDS := {
	# The classic island drawbridge (island_world present, the classic level
	# loader's bridge).
	"drawbridge": true,
	# A winch's ramp over moving water (kit/ramp_rules.gd, tide_world).
	"ramp": true,
	# The kit crossings that rise, sink, swing or unroll with a held plate
	# (kit/pieces/taut_bridge.gd).
	"crossing": true,
	# A lift or mill wheel starting to carry (kit/new_pieces.gd).
	"lift": true,
	# The sea gates' leaves swinging (tide_world).
	"gate": true,
	# A water level rising or falling (kit/water_bodies.gd).
	"water_level": true,
}
## Kinds with no end to hit: they rumble as they move.
const RUMBLES := ["water_level"]
## How heavy a piece looks, 0 to 1: the share of the shake's size it gets (a
## style's entry, "slot:style", else its kind's). A piece with no entry here
## (a lever, a pad, an item, a stone) is never a big change however it moves,
## and anything under MIN_HEFT is left out. A new heavy piece opts in with a
## line here, never with code in a level.
const HEFT := {
	"drawbridge": 1.0, "ramp": 0.8, "crossing": 0.5, "gate": 0.7, "lift": 0.5, "water_level": 0.6,
	"lift:plain": 0.35, "lift:rope_tower": 0.6, "lift:wheel": 0.85,
}
const MIN_HEFT := 0.2
## A piece at least this heavy ends in a slam, a lighter one in a thud.
const SLAM_HEFT := 0.65
## The size (m, its longest side) a piece's heft is for: a longer or shorter
## piece scales it by size / REF_SIZE, kept between SIZE_SHARE's two ends.
const REF_SIZE := 3.0
const SIZE_SHARE := Vector2(0.6, 1.4)
## The kick: how fast the view sways and how it eases in.
const KICK := {"hz": 9.0, "ease_in": 0.04}
## The most a thump waits after its start (s), so a very long move still ends
## in one the player can tie to it.
const END_MOST := 3.0
## Kicks the camera can hold at once.
const SLOTS := 6
## The shake: its size as a share of the view's height (so it is the same on
## any screen and zoom; what a kick of strength 1 reaches), the most all kicks
## together sway the view (one full slam's peak), how many times a second an ending's sways, and the most
## an ending's lasts. It eases in and
## fades out, mostly up and down like something heavy settling.
const SHAKE := {"size": 0.0035, "most": 0.0096, "hz": 11.0, "max_seconds": 1.5, "ease_in": 0.06}
## A move with no length of its own (a drawbridge that eases into place).
const SECONDS := 0.4

## Whether pieces of `kind` are a big change in chapter `chapter_key` (a
## place with no descriptor, like Home, keeps KINDS).
static func is_big(kind: String, chapter_key: String = "") -> bool:
	var chapter: Dictionary = Index.data(chapter_key).get("big_change", NO_BLOCK) if not chapter_key.is_empty() else NO_BLOCK
	return bool(chapter.get(kind, KINDS.get(kind, false)))

## The shake's offset in the camera's plane (x across, y up), as shares of
## the view's height, `age` seconds into a shake `seconds` long. Zero outside it.
## `hold` (0 to under 1) is the share of the time it stays at full strength before fading (0 fades all the way, as a big change's does).
static func offset(age: float, seconds: float, hold: float = 0.0) -> Vector2:
	if seconds <= 0.0 or age < 0.0 or age >= seconds: return Vector2.ZERO
	var envelope := smoothstep(0.0, float(SHAKE.ease_in), age) * (1.0 - clampf((age / seconds - hold) / (1.0 - hold), 0.0, 1.0))
	var phase := age * float(SHAKE.hz) * TAU
	return Vector2(sin(phase * 1.37 + 1.1) * 0.4, sin(phase)) * float(SHAKE.size) * envelope

## How strong a kick for a piece of `kind` (and `style` as "slot:style", or "")
## is, 0 to 1: its heft, scaled by `size` (m; 0 when unknown). 0 means none.
static func gain(kind: String, style: String = "", size: float = 0.0) -> float:
	var heft := float(HEFT.get(style, HEFT.get(kind, 0.0)))
	if heft < MIN_HEFT: return 0.0
	var share := 1.0 if size <= 0.0 else clampf(size / REF_SIZE, SIZE_SHARE.x, SIZE_SHARE.y)
	return clampf(heft * share, 0.0, 1.0)

## The seed of one move, from what it is and which way it goes, never from
## time: the same move kicks the same way live, in a replay, in a memory and
## on a retry.
static func seed_of(kind: String, id: String, direction: int) -> int:
	return ("%s:%s:%d" % [kind, id, direction]).hash()

## One kick's offset in the camera's plane (x across, y up), as shares of the
## view's height, `age` seconds into a kick `seconds` long of strength `gain`
## (1 a full one). `seed` picks which way it leans first and its sideways phase.
## Pure, so any frame rate gives the same sway; zero outside the kick.
static func kick(age: float, seconds: float, gain: float, seed: int) -> Vector2:
	if gain <= 0.0 or age < 0.0 or age >= seconds: return Vector2.ZERO
	var settle := 1.0 - age / seconds
	var envelope := smoothstep(0.0, float(KICK.ease_in), age) * settle * settle
	var phase := age * float(KICK.hz) * TAU
	var lean := 1.0 if seed & 1 == 0 else -1.0
	var side := float((seed >> 1) & 7) / 7.0 * TAU
	return Vector2(sin(phase * 1.37 + side) * 0.35, lean * sin(phase)) * float(SHAKE.size) * gain * envelope
