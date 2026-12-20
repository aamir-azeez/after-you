extends Node
## The Look card a new install starts on, and the one that wears "For this phone".
##
## Strict on purpose: Battery is suggested only when the phone clearly fails
## every signal at once. If any one passes or cannot be read, the suggestion is
## Balanced, and Pretty is never suggested. It runs on a brand new install only,
## once, and never changes a choice the player has made since (settle()).
##
## Signals, all four needed:
## - memory: the phone's RAM is known and at most LOW_RAM_MB;
## - cores: the processor count is known and at most FEW_CORES;
## - graphics chip: its name is on WEAK_GPUS (an explicit list, not a guess);
## - Home: its first seconds ran slower than the frame rate Home asked for
##   (see home_slow). Measured only when the three above already fail, so an
##   ordinary phone never spends a frame on it.
## Presentation only: nothing here reads or changes a level, a recording or a
## replay.
const KEY := "graphics_suggested"
const BATTERY := "battery"
const BALANCED := "balanced"
const LOW_RAM_MB := 2048
const FEW_CORES := 4
## Chips that struggle with even Balanced: old 3D hardware and the weakest
## entry chips. A name matches when it contains one of these.
const WEAK_GPUS := [
	"Mali-400", "Mali-450", "Mali-T720", "Mali-T820", "Mali-T830", "Mali-G31",
	"Adreno (TM) 304", "Adreno (TM) 305", "Adreno (TM) 306", "Adreno (TM) 308",
	"Adreno (TM) 320", "Adreno (TM) 330", "Adreno (TM) 405",
	"PowerVR SGX", "VideoCore",
]
## Home is measured for PROBE_SECONDS after SETTLE_SECONDS of start-up work.
const SETTLE_SECONDS := 1.0
const PROBE_SECONDS := 4.0
const MIN_FRAMES := 20
## Slow: the average frame took longer than this and longer than 1.25 times
## the frame time Home asked for (menus run capped at 30).
const SLOW_MS := 40.0
const SLOWER_THAN_ASKED := 1.25

## The suggestion is settled: "battery" or "balanced".
signal settled(id: String)

var _seen := 0.0
var _sum := 0.0
var _frames := 0
var _running := false
var _profile: Dictionary = {}

## What this phone reports. -1 and 0 and "" are "cannot be read".
static func read_profile() -> Dictionary:
	var memory := OS.get_memory_info()
	var physical := int(memory.get("physical", -1))
	return {
		"ram_mb": int(physical / 1048576.0) if physical > 0 else -1,
		"cores": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"home_slow": null,
	}

static func weak_gpu(name: String) -> bool:
	for weak: String in WEAK_GPUS:
		if name.contains(weak): return true
	return false

## The three signals that need no running game.
static func hardware_weak(profile: Dictionary) -> bool:
	var ram := int(profile.get("ram_mb", -1))
	var cores := int(profile.get("cores", 0))
	return ram > 0 and ram <= LOW_RAM_MB and cores > 0 and cores <= FEW_CORES and weak_gpu(str(profile.get("gpu", "")))

## The suggestion for a phone profile. home_slow: true when Home's first
## seconds were slow, false when not, null when not measured.
static func decide(profile: Dictionary) -> String:
	return BATTERY if hardware_weak(profile) and profile.get("home_slow") == true else BALANCED

## Slow by the average frame time (ms) against the frame rate Home asked for
## (0 is no cap); null when too few frames were seen to say.
static func home_slow(average_ms: float, frames: int, asked_fps: int) -> Variant:
	if frames < MIN_FRAMES or average_ms <= 0.0: return null
	var asked_ms := 1000.0 / asked_fps if asked_fps > 0 else 0.0
	return average_ms > maxf(SLOW_MS, asked_ms * SLOWER_THAN_ASKED)

## The suggestion saved with the settings, Balanced when there is none.
static func saved(settings: Dictionary) -> String:
	return BATTERY if str(settings.get(KEY)) == BATTERY else BALANCED

## Whether the settings are still the untouched defaults of a new install.
static func untouched(settings: Dictionary) -> bool:
	return settings.get("graphics_quality", "balanced") == "balanced" and str(settings.get("frame_rate", "60")) == "60" and not settings.has("graphics_custom")

## The settings after the suggestion settles: it is remembered, and Battery
## is also chosen when the player has not chosen anything since the install.
static func settle(settings: Dictionary, id: String) -> Dictionary:
	var next := settings.duplicate(true)
	next[KEY] = id
	if id == BATTERY and untouched(settings):
		next.graphics_quality = "low"
		next.frame_rate = "30"
		next.unlimited_frame_rate = false
	return next

## Runs once. Settles at once on a phone that is not clearly weak; otherwise
## measures Home for a few seconds first.
func start(profile: Dictionary = {}) -> void:
	_profile = profile if not profile.is_empty() else read_profile()
	if not hardware_weak(_profile):
		settled.emit.call_deferred(BALANCED)
		return
	_running = true
	set_process(true)

func _ready() -> void:
	set_process(false)

func _process(delta: float) -> void:
	if not _running: return
	_seen += delta
	if _seen < SETTLE_SECONDS: return
	# A frame that took over a second was a pause (the app left the screen), not Home.
	if delta < 1.0:
		_sum += delta * 1000.0
		_frames += 1
	if _seen < SETTLE_SECONDS + PROBE_SECONDS: return
	_running = false
	set_process(false)
	var profile := _profile.duplicate()
	profile.home_slow = home_slow(_sum / maxf(1.0, float(_frames)), _frames, Engine.max_fps)
	settled.emit(decide(profile))
