extends RefCounted
## World kit: the one place a chapter world's lighting is set. Presets give the
## sky, ambient light, sun, bounce light and the space backdrop's star tint and
## edge accent (kit/space_backdrop.gd: "petals", "fireflies", "dust" or none,
## in "accent_color"); apply() writes them to the nodes island_world creates in
## _ready.

## The sun draws no shadow pass at any quality. In gl_compatibility that pass
## added the sun's light on top of the base pass, which lit scenes brighter
## than one pass does; these gains keep the old brightness. Presets keep their
## original values.
const SpaceBackdrop = preload("res://presentation/kit/space_backdrop.gd")

const SUN_GAIN := 2.2
const AMBIENT_GAIN := 2.0
## Lamps (OmniLight3D) now add to that brighter base, so their pools need more
## energy to show as before. Every lamp's energy goes through lamp_energy().
const LAMP_GAIN := 2.5
## Without the bounce light (GraphicsPolicy.fill_light, off on Low) the ambient
## light gains this share of the bounce's energy, so shaded sides keep their
## fill. Tuned against Balanced captures.
const FILL_TO_AMBIENT := 0.25

## A preset's optional "glints": how warm the water's glints turn near lamps
## (presentation/kit/water_look.gd); 0 when it names none.
const PRESETS := {
	# The meadow day of Home, First Steps and the Relay Isles.
	"day": {"sky": Color("123a3d"), "ambient": Color("c4e0d1"), "ambient_energy": 0.26, "sun": Color("fff0cb"), "sun_energy": 0.65, "bounce": Color("8ebbb2"), "bounce_energy": 0.24, "stars": Color("c1ddbd"), "accent": "petals", "accent_color": Color("f3c6cf")},
	# The night every physical chapter inherited.
	"night": {"sky": Color("111e32"), "ambient": Color("b0c9df"), "ambient_energy": 0.42, "sun": Color("c4d9ef"), "sun_energy": 0.72, "bounce": Color("859cba"), "bounce_energy": 0.28, "stars": Color("8aabc0"), "accent": "fireflies", "accent_color": Color("ffe9a8"), "glints": 1.0},
	# The Wishing Well dusk.
	"dusk": {"sky": Color("2b2945"), "ambient": Color("aeb3cf"), "ambient_energy": 0.42, "sun": Color("f4d9bf"), "sun_energy": 0.72, "bounce": Color("8e95c6"), "bounce_energy": 0.3, "stars": Color("e7c48e"), "accent": "fireflies", "accent_color": Color("ffe9a8"), "glints": 1.0},
	# A sunny meadow for the physical chapters: the day family, a touch warmer
	# and brighter so grass, timber and tile read warm rather than grey.
	"meadow": {"sky": Color("1c4744"), "ambient": Color("e3e2c8"), "ambient_energy": 0.34, "sun": Color("fff0cb"), "sun_energy": 0.72, "bounce": Color("a6c4b0"), "bounce_energy": 0.24, "stars": Color("efe2b0"), "accent": "petals", "accent_color": Color("f6cdd3")},
	# Golden hour: lamps and windows glow, the sky is a warm plum dusk.
	"golden": {"sky": Color("2f2a40"), "ambient": Color("d8ccc0"), "ambient_energy": 0.40, "sun": Color("f7ddc2"), "sun_energy": 0.68, "bounce": Color("9b97c6"), "bounce_energy": 0.28, "stars": Color("f2c98e"), "accent": "dust", "accent_color": Color("f4dcae"), "glints": 1.0},
	# Space levels (low gravity): warm sunlight on small green worlds under a deep violet sky.
	"orbit": {"sky": Color("201d44"), "ambient": Color("cfc9ea"), "ambient_energy": 0.38, "sun": Color("fff0d2"), "sun_energy": 0.74, "bounce": Color("9a8fd0"), "bounce_energy": 0.32, "stars": Color("f3e3c0"), "accent": "dust", "accent_color": Color("cfc0ff")},
	# The Falls: a cool green day in the spray, deep green behind the cliffs.
	# Its accent is pale spray drifting up past the edges.
	"spray": {"sky": Color("1f3a33"), "ambient": Color("d4e3d4"), "ambient_energy": 0.36, "sun": Color("fff3d6"), "sun_energy": 0.70, "bounce": Color("9fc2b8"), "bounce_energy": 0.26, "stars": Color("e8f2ee"), "accent": "dust", "accent_color": Color("e8f2ee")},
	# Fog Marsh: soft and pale under the fog, a low sun and a high ambient.
	# Its "cover" is the thick fog over the whole stage (kit/fog_cover.gd):
	# the colour of its lit tops and of its deeper body (a soft blue-green),
	# how thick it lies and how much it thickens at the edges. Its sky is the
	# fog's own pale blue-grey, so no dark shows past the marsh. Lamp light on
	# the ground draws under the cover ("glow_order", kit/soft_mist.gd).
	"fog": {"cover": {"color": Color("f2f6f4"), "deep": Color("c4d4d1"), "density": 0.95, "edge": 0.6}, "glow_order": -2, "sky": Color("c3d4d2"), "ambient": Color("dfe7e3"), "ambient_energy": 0.46, "sun": Color("f2eedc"), "sun_energy": 0.54, "bounce": Color("b0c6c2"), "bounce_energy": 0.30, "stars": Color("eef4ec"), "accent": "dust", "accent_color": Color("eef4ec")},
	# A plain day by the sea: the meadow's own light under a pale sky (content/dressing/skies.gd).
	"sea_day": {"vista": "sea_day", "sky": Color("bcdde8"), "ambient": Color("e3e2c8"), "ambient_energy": 0.34, "sun": Color("fff0cb"), "sun_energy": 0.72, "bounce": Color("a6c4b0"), "bounce_energy": 0.24, "stars": Color("ffffff")},
	# The space levels. "vista" names their sky (content/dressing/skies.gd): its own shader and far things stand in for the
	# space backdrop's islands; "sky" is only what stands behind before it is drawn.
	"moon_dawn": {"vista": "moon_dawn", "sky": Color("d9a5bd"), "ambient": Color("f0d9e2"), "ambient_energy": 0.38, "sun": Color("fff0d6"), "sun_energy": 0.68, "bounce": Color("c9a4cf"), "bounce_energy": 0.26, "stars": Color("fff6e4")},
	"ringed_giant": {"vista": "ringed_giant", "sky": Color("35539a"), "ambient": Color("c3cdec"), "ambient_energy": 0.40, "sun": Color("fff0d6"), "sun_energy": 0.70, "bounce": Color("8f98dc"), "bounce_energy": 0.30, "stars": Color("fff1cf")},
	"aurora": {"vista": "aurora", "sky": Color("1d5f66"), "ambient": Color("c4e8dc"), "ambient_energy": 0.40, "sun": Color("eefbe0"), "sun_energy": 0.66, "bounce": Color("7fc4c0"), "bounce_energy": 0.32, "stars": Color("e9fff0")},
	"sunset_dust": {"vista": "sunset_dust", "sky": Color("c76f77"), "ambient": Color("f2d0c4"), "ambient_energy": 0.38, "sun": Color("ffe0b0"), "sun_energy": 0.72, "bounce": Color("c98aa8"), "bounce_energy": 0.28, "stars": Color("fff0c8")},
	"glow_shell": {"vista": "glow_shell", "sky": Color("a87a94"), "ambient": Color("f3dcd0"), "ambient_energy": 0.40, "sun": Color("ffe9cc"), "sun_energy": 0.66, "bounce": Color("d3a0b4"), "bounce_energy": 0.30, "stars": Color("fff6da")},
	"lantern_night": {"vista": "lantern_night", "sky": Color("57428c"), "ambient": Color("cfc0e6"), "ambient_energy": 0.40, "sun": Color("ffe8c8"), "sun_energy": 0.68, "bounce": Color("a58ad6"), "bounce_energy": 0.32, "stars": Color("fff2cf")},
	"mint_paper": {"vista": "mint_paper", "sky": Color("bfe8d6"), "ambient": Color("eaf5ec"), "ambient_energy": 0.36, "sun": Color("fff3dc"), "sun_energy": 0.56, "bounce": Color("b4dccb"), "bounce_energy": 0.24, "stars": Color("ffffff")},
	"bubble_bath": {"vista": "bubble_bath", "sky": Color("b8dfea"), "ambient": Color("eaf1f4"), "ambient_energy": 0.40, "sun": Color("fff3e0"), "sun_energy": 0.70, "bounce": Color("f0c4d0"), "bounce_energy": 0.26, "stars": Color("ffffff")},
	"golden_sun": {"vista": "golden_sun", "sky": Color("f1d7a4"), "ambient": Color("f7ead2"), "ambient_energy": 0.40, "sun": Color("fff0c4"), "sun_energy": 0.72, "bounce": Color("e6c49a"), "bounce_energy": 0.24, "stars": Color("ffffff")},
}

static func preset(name: String) -> Dictionary:
	return PRESETS.get(name, PRESETS.day)

## A lamp's energy, from the value it was tuned at with the shadow pass.
static func lamp_energy(energy: float) -> float:
	return energy * LAMP_GAIN

## Lights the world's environment, sun and bounce light and colours its space
## backdrop.
## fill false hides the bounce light and lets the ambient light carry its fill.
static func apply(world: Node3D, name: String, fill: bool = true) -> void:
	var look := preset(name)
	var sun: DirectionalLight3D = world.get("sun")
	for child: Node in world.get_children():
		if child is WorldEnvironment:
			SpaceBackdrop.apply_look(child.environment, look)
			child.environment.ambient_light_color = look.ambient
			child.environment.ambient_light_energy = look.ambient_energy * AMBIENT_GAIN + (0.0 if fill else look.bounce_energy * FILL_TO_AMBIENT)
		elif child == sun:
			sun.light_color = look.sun
			sun.light_energy = look.sun_energy * SUN_GAIN
			sun.shadow_enabled = false
		elif child is DirectionalLight3D:
			child.light_color = look.bounce
			child.light_energy = look.bounce_energy
			child.visible = fill
