extends RefCounted
## The hat of level-next (Special): it stands in three parts. The arm goes down and up once every STRIDE the pip walks, the
## piece on it staying level, and comes up again as the pip stops. While the pip carries something the arm stays down, so what
## is carried sits on the base. Three meshes, one draw call each
## (assets/models/level_next_hat.glb).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const MODEL := "res://assets/models/level_next_hat.glb"
const COLORS := {"white": Color("e9e0cb"), "white_low": Color("d9ccae"), "blue": Color("3d6688"), "side": Color("d79a36"), "front": Color("e2702a"),
	"dot": Color("26282c"), "deck": Color("dcc9a0"), "band": Color("b9482f"), "band_light": Color("e6d8ba")}
## Where the base meets the head (head space), its turn and its size: it faces the way the pip does,
## a little to the side, so the leaf stands beside it, and set back so its front stays within what the winding board's rope clears.
const AT := Vector3(0.04, Look.HEAD_HALF.y - 0.012, -0.015)
const TURN := -1.35
const SIZE := 0.76
## The arm's bolt on the base, and the top piece's place at its end.
const BOLT := Vector3(0.20, 0.14, 0.0)
const TOP := Vector3(0.0, 0.30, 0.0)
## How far the arm goes down (radians), how much of that the top piece gives back, and the metres walked for one nod.
const DOWN := 0.95
const LEVEL := 0.85
const STRIDE := 1.1
## A standing pip's arm comes up this fast (nods a second).
const REST_RATE := 1.4
## A carried thing sits on the base, this much higher than on a bare head.
const SEED_LIFT := 0.14

static func wear(look: RefCounted) -> void:
	var material := Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	var head: Node3D = look.head()
	look.mesh(head, Models.painted(MODEL, "hat_base", COLORS), material, Transform3D(Basis(Vector3.UP, TURN).scaled(Vector3.ONE * SIZE), AT))
	var arm: MeshInstance3D = look.mesh(head, Models.painted(MODEL, "hat_arm", COLORS), material)
	var top: MeshInstance3D = look.mesh(head, Models.painted(MODEL, "hat_top", COLORS), material)
	look.lift_seed(SEED_LIFT)
	# One nod is one turn of "phase", up at each whole number; "from" is where the feet were.
	var nod := {"phase": 0.0, "from": null, "carrying": false, "shown": -1.0}
	var art: Script = LazyScripts.fetch("res://presentation/pip_wear/level_next_hat.gd")
	art.pose(arm, top, nod)
	look.travel(func(_worn: RefCounted, at: Vector3, delta: float, reduced: bool) -> void:
		var walked := 0.0 if nod.from == null else Vector2(at.x - nod.from.x, at.z - nod.from.z).length()
		nod.from = at
		art.step(nod, walked, delta, reduced)
		art.pose(arm, top, nod))
	look.on_carry(func(_worn: RefCounted, carrying: bool) -> void:
		nod.carrying = carrying
		art.pose(arm, top, nod))
	look.on_reset(func(_worn: RefCounted) -> void:
		nod.phase = 0.0
		nod.from = null
		art.pose(arm, top, nod))

## Walks the nod on by `walked` metres, or, standing, up to the next whole nod.
static func step(nod: Dictionary, walked: float, delta: float, reduced: bool) -> void:
	if reduced: nod.phase = 0.0
	elif walked > 0.0001: nod.phase = fposmod(float(nod.phase) + walked / STRIDE, 1.0)
	elif float(nod.phase) > 0.0:
		# The short way up: back from the first half of a nod, on through the second.
		var phase := float(nod.phase)
		nod.phase = maxf(phase - delta * REST_RATE, 0.0) if phase < 0.5 else fposmod(minf(phase + delta * REST_RATE, 1.0), 1.0)

## How far down the arm is, 0 up to 1 down.
static func bow(nod: Dictionary) -> float:
	return 1.0 if nod.carrying else (1.0 - cos(float(nod.phase) * TAU)) * 0.5

static func pose(arm: Node3D, top: Node3D, nod: Dictionary) -> void:
	var now := bow(nod)
	if is_equal_approx(now, float(nod.shown)): return
	nod.shown = now
	var base := Transform3D(Basis(Vector3.UP, TURN).scaled(Vector3.ONE * SIZE), AT)
	var bent := base * Transform3D(Basis(Vector3.BACK, -DOWN * now), BOLT)
	arm.transform = bent
	top.transform = bent * Transform3D(Basis(Vector3.BACK, DOWN * LEVEL * now), TOP)
