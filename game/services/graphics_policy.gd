extends RefCounted
## Device presentation only. Never changes simulation ticks, input or recordings.
const DEFAULT_QUALITY := "balanced"
const QUALITIES := ["low", "balanced", "high"]
## The saved choice when the player set each knob themselves (Look: Custom).
const CUSTOM := "custom"

## The Look row's cards. Each sits on one saved quality, so no save changes
## meaning, and sets the frame rate with it; Unlimited is never part of one.
const PRESETS := [
	{"id": "battery", "quality": "low", "fps": "30"},
	{"id": "balanced", "quality": "balanced", "fps": "60"},
	{"id": "pretty", "quality": "high", "fps": "60"},
]
const PRESET_CUSTOM := "custom"

## The knobs Custom shows, by id, with what each preset sets them to.
## full_size: the 3D picture at the screen's own size (else capped at
## FULL_LINES). edges: 2x smooth edges. shadows: the sun's soft shadows and the
## worn grass's detail. bounce: the second light that fills the shaded sides.
## lamps: every lamp's pool of light (lanterns, goals, the beacon). water: the
## second ripple layer. rings: 8 spots of rings instead of 4. fog: the fog's
## second layer. trails: motion trails. footprints: the longer footprint rows.
## fireflies: the drifting lights. animals: butterflies, chicks and gulls. tufts: rows of tufts. far_sky: the sky's far
## islands, edge lights and half its faint stars. Every cut is presentation only.
const KNOB_IDS := ["full_size", "edges", "shadows", "bounce", "lamps", "water", "rings", "fog", "trails", "footprints", "fireflies", "animals", "tufts", "far_sky"]
const KNOBS := {
	"low": {"full_size": false, "edges": false, "shadows": false, "bounce": false, "lamps": false, "water": false, "rings": false, "fog": false, "trails": false, "footprints": false, "fireflies": false, "animals": false, "tufts": false, "far_sky": false},
	"balanced": {"full_size": false, "edges": true, "shadows": true, "bounce": true, "lamps": true, "water": true, "rings": true, "fog": true, "trails": true, "footprints": true, "fireflies": true, "animals": true, "tufts": true, "far_sky": true},
	"high": {"full_size": true, "edges": true, "shadows": true, "bounce": true, "lamps": true, "water": true, "rings": true, "fog": true, "trails": true, "footprints": true, "fireflies": true, "animals": true, "tufts": true, "far_sky": true},
}
## Knobs that grew out of an older one start on what the older one was saved as,
## so a Custom look saved before keeps drawing as it did.
const KNOB_PARENT := {"bounce": "shadows", "lamps": "shadows", "rings": "water", "fog": "water", "footprints": "trails", "fireflies": "lights", "animals": "lights", "tufts": "lights", "far_sky": "lights"}
## Where Custom's own knobs are kept in the settings.
const CUSTOM_KEY := "graphics_custom"

## The knobs of the Custom choice, read from the settings by sync() before any
## world asks. One value for the whole run, like the settings it comes from.
static var _custom: Dictionary = KNOBS.balanced.duplicate()

static func normalize(value: Variant) -> String:
	return value if value is String and (value in QUALITIES or value == CUSTOM) else DEFAULT_QUALITY

## The saved knobs, each a bool (anything else is Balanced's value).
static func custom_knobs(settings: Dictionary) -> Dictionary:
	var saved: Variant = settings.get(CUSTOM_KEY)
	var result: Dictionary = KNOBS.balanced.duplicate()
	if saved is Dictionary:
		for id: String in KNOB_IDS:
			if saved.get(id) is bool: result[id] = saved[id]
			elif saved.get(KNOB_PARENT.get(id, "")) is bool: result[id] = saved[KNOB_PARENT[id]]
	return result

## Takes the settings' Custom knobs in, and returns the quality they ask for.
## Every place that reads the saved quality goes through here.
static func sync(settings: Dictionary) -> String:
	_custom = custom_knobs(settings)
	return normalize(settings.get("graphics_quality"))

## The knobs a quality draws with.
static func knobs(quality: Variant) -> Dictionary:
	var key := normalize(quality)
	return _custom if key == CUSTOM else KNOBS[key]

## A name that changes whenever what the quality draws changes, for caches.
static func signature(quality: Variant) -> String:
	var key := normalize(quality)
	if key != CUSTOM: return key
	var bits := ""
	for id: String in KNOB_IDS: bits += "1" if _custom[id] else "0"
	return "custom:" + bits

## The Look card a saved quality is on (Custom for the player's own).
static func preset_of(quality: Variant) -> String:
	var key := normalize(quality)
	if key == CUSTOM: return PRESET_CUSTOM
	for preset: Dictionary in PRESETS:
		if preset.quality == key: return preset.id
	return PRESET_CUSTOM

static func preset(id: String) -> Dictionary:
	for entry: Dictionary in PRESETS:
		if entry.id == id: return entry
	return {}

## The 3D picture is drawn at most this many lines tall (the screen's short
## side) and scaled up: a 1440p phone would otherwise shade nearly twice the
## pixels of a 1080p one for a difference nobody sees at arm's length. The
## full size knob keeps the screen's own resolution. Battery draws at
## Balanced's size: a smaller picture stretched back up cost a fast GPU more
## than it saved, so Battery only leaves effects out (below).
const FULL_LINES := 1080

## short_side: the screen's shorter side in pixels; 0 is no limit.
static func render_scale(quality: Variant, short_side: int = 0) -> float:
	var lines := 0 if knobs(quality).full_size else FULL_LINES
	return float(lines) / short_side if lines > 0 and short_side > FULL_LINES else 1.0

static func antialiasing(quality: Variant) -> Viewport.MSAA:
	return Viewport.MSAA_2X if knobs(quality).edges else Viewport.MSAA_DISABLED

## What the lighter looks leave out. Every cut is presentation only, and the
## worlds ask here instead of naming a quality themselves.
## The space backdrop's far islands, edge lights and half its faint stars
## (presentation/kit/space_backdrop.gd).
static func backdrop_detail(quality: Variant) -> bool:
	return knobs(quality).far_sky

## Motion blur behind a rolling ball or anything thrown.
static func motion_trails(quality: Variant) -> bool:
	return knobs(quality).trails

## Footprints and walking trails keep fewer, wider apart marks (kit/trail_kit.gd,
## kit/footprint_trail.gd) while trails are off.
static func short_trails(quality: Variant) -> bool:
	return not knobs(quality).footprints

## The drifting lights near the planting on dusk looks.
static func fireflies(quality: Variant) -> bool:
	return knobs(quality).fireflies

## The small animals that fly and walk about (kit/pip_life.gd, kit/butterflies.gd).
static func animals(quality: Variant) -> bool:
	return knobs(quality).animals

## Dressing marked "detail" (rows of tufts), read once as the dressing is built.
static func detail_dressing(quality: Variant) -> bool:
	return knobs(quality).tufts

## The bounce light that fills the shaded sides. Without it the ambient light
## carries that fill (kit/look.gd).
static func fill_light(quality: Variant) -> bool:
	return knobs(quality).bounce

## The water's second ripple layer and its wider edge read
## (presentation/kit/water_look.gd) and the seabed's small pebbles; without
## them one layer, the seabed's bigger pebbles and the glints.
static func water_detail(quality: Variant) -> bool:
	return knobs(quality).water

## Grounding (kit/contact_shadows.gd): every quality keeps the soft shade
## where things meet the floor, a little lighter without soft shadows, which
## also drop the worn grass's detail and the sun's baked shadows.
static func contact_shadow_strength(quality: Variant) -> float:
	return 0.55 if knobs(quality).shadows else 0.42

static func ground_detail(quality: Variant) -> bool:
	return knobs(quality).shadows

static func cast_shadows(quality: Variant) -> bool:
	return knobs(quality).shadows

## The fog's second layer (kit/fog_cover.gd); without it one layer.
static func fog_detail(quality: Variant) -> bool:
	return knobs(quality).fog

## Every lamp's pool of light: the lanterns, the goal's glow and the beacon
## (their glowing parts stay). Hidden lamps cost nothing.
static func lamp_pools(quality: Variant) -> bool:
	return knobs(quality).lamps

## How many spots on screen spread rings on the water at once.
static func water_rings(quality: Variant) -> int:
	return 8 if knobs(quality).rings else 4

static func apply_viewport(viewport: Viewport, quality: Variant) -> void:
	# Scale only the 3D buffer; UI and touch coordinates retain their full size.
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = render_scale(quality, _short_side(viewport))
	viewport.msaa_3d = antialiasing(quality)

static func _short_side(viewport: Viewport) -> int:
	var size := Vector2i.ZERO
	if viewport is Window: size = (viewport as Window).size
	elif viewport is SubViewport: size = (viewport as SubViewport).size
	return mini(size.x, size.y)

## The player's frame rate for play (services/frame_policy.gd): "30", "60" or
## "unlimited" (the screen's full refresh rate). Menus keep their own cap.
const FRAME_RATES := ["30", "60", "unlimited"]
const DEFAULT_FRAME_RATE := "60"

## The saved frame rate, or 60 for anything else.
static func frame_rate(settings: Dictionary) -> String:
	var value: Variant = settings.get("frame_rate")
	return value if value is String and value in FRAME_RATES else DEFAULT_FRAME_RATE

## Frames a second for play at a frame rate; 0 is no cap.
static func play_fps(rate: String) -> int:
	return 30 if rate == "30" else 0 if rate == "unlimited" else 60

## The frame rate a loaded save means. Builds before the choice saved only
## `unlimited_frame_rate`, and they keep writing it next to `frame_rate`, so
## where the two disagree the older build changed it last: its switch on means
## Unlimited, and its switch off ends an Unlimited choice (back to 60).
static func loaded_frame_rate(settings: Dictionary) -> String:
	var rate := frame_rate(settings)
	var unlimited: Variant = settings.get("unlimited_frame_rate")
	if not unlimited is bool: return rate
	if unlimited: return "unlimited"
	return DEFAULT_FRAME_RATE if rate == "unlimited" else rate

static func apply(world: Node3D, settings: Dictionary) -> void:
	if not is_instance_valid(world) or not world.is_node_ready(): return
	var frames := world.get_tree().root.get_node_or_null("FramePolicy")
	if frames != null: frames.play_fps = play_fps(frame_rate(settings))
	var quality := sync(settings)
	apply_viewport(world.get_viewport(), quality)
	if world.has_method("apply_graphics_quality"):
		world.apply_graphics_quality(quality)
