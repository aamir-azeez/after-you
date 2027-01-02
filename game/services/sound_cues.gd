extends RefCounted
## Every sound the game plays, as data: cues, footsteps, the meetup greeting,
## loops, calls and beds, with their levels, pitch spans and haptics. Each sound is
## one entry here plus its asset; the synthesised assets come from
## scripts/generate_cues.py. Which simulation event plays which cue is
## services/chapter_sound_map.gd. The soundscape (services/soundscape.gd)
## holds only players and the rules that pick a pitch.

const Index = preload("res://content/chapters/index.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
## A place with no bed: shared and never written.
const NO_BEDS := []
## Where each music track may start, in seconds, keyed by the track file's base
## name. A track plays through once, rests, then starts at the next of these.
## No entry means the whole track from 0.
const MUSIC_SECTIONS := {"home": [0.0, 25.0, 65.0, 105.0, 130.0], "first-steps": [0.0, 20.0, 55.0, 85.0], "relay-isles": [0.0, 20.0, 55.0, 85.0], "high-and-low": [0.0, 20.0, 55.0, 85.0], "rolling-home": [0.0, 20.0, 55.0, 85.0], "a-house-for-two": [0.0, 20.0, 55.0, 85.0], "conservatory": [0.0, 20.0, 55.0, 85.0], "the-wishing-well": [0.0, 20.0, 55.0, 85.0], "long-way-home": [0.0, 20.0, 55.0, 85.0], "turn-of-the-tide": [0.0, 20.0, 55.0, 85.0], "the-falls": [0.0, 20.0, 55.0, 85.0], "fog-marsh": [0.0, 20.0, 55.0, 85.0], "pip-school": [0.02, 20.45, 40.87, 61.3, 81.73]}
const MUSIC_DEFAULT_SECTIONS := [0.0]
## The rest between two plays of a track, in seconds (nature sounds only).
const MUSIC_GAP_MIN := 30.0
const MUSIC_GAP_MAX := 90.0

const BRIDGE := preload("res://assets/audio/bridge.wav")
const BRIDGE_TAUT := preload("res://assets/audio/bridge-taut.wav")
const BRIDGE_SLACK := preload("res://assets/audio/bridge-slack.wav")
const BRIDGE_TAUT_WATER := preload("res://assets/audio/bridge-taut-water.wav")
const BRIDGE_SLACK_WATER := preload("res://assets/audio/bridge-slack-water.wav")
const READY := preload("res://assets/audio/ready.wav")
const THROW := preload("res://assets/audio/throw.wav")
const LAND := preload("res://assets/audio/land.wav")
const MISS := preload("res://assets/audio/miss.wav")
const CATCH := preload("res://assets/audio/catch.wav")
const BLOOM := preload("res://assets/audio/bloom.wav")
const BELL := preload("res://assets/audio/bell.wav")
const WELL_PLUNK := preload("res://assets/audio/well-plunk.wav")
const WATER_SURGE := preload("res://assets/audio/water-surge.wav")
const PURCHASE := preload("res://assets/audio/purchase.wav")
const LIFTOFF := preload("res://assets/audio/liftoff.wav")
const REEL := preload("res://assets/audio/reel.wav")
const SPOUT := preload("res://assets/audio/spout.wav")
const WATER_LAP := preload("res://assets/audio/water-lap.wav")
## One quiet background layer per level (ElevenLabs sound effects, assets/audio/layers/), the
## level's own idea under both its tracks.
const LAYER_FIRST_STEPS := preload("res://assets/audio/layers/first-steps.wav")
const LAYER_RELAY_ISLES := preload("res://assets/audio/layers/relay-isles.wav")
const LAYER_HIGH_AND_LOW := preload("res://assets/audio/layers/high-and-low.wav")
const LAYER_A_HOUSE_FOR_TWO := preload("res://assets/audio/layers/a-house-for-two.wav")
const LAYER_THE_FALLS := preload("res://assets/audio/layers/the-falls.wav")
const LAYER_FOG_MARSH := preload("res://assets/audio/layers/fog-marsh.wav")
const LAYER_ROLLING_HOME := preload("res://assets/audio/layers/rolling-home.wav")
const LAYER_LONG_WAY_HOME := preload("res://assets/audio/layers/long-way-home.wav")
const BIRDS_1 := preload("res://assets/audio/birds-1.wav")
const BIRDS_2 := preload("res://assets/audio/birds-2.wav")
const BIRDS_3 := preload("res://assets/audio/birds-3.wav")
const BIRDS_FAR := preload("res://assets/audio/birds-far.wav")
const AMBIENCE := preload("res://assets/audio/ambience.wav")
const FOOTSTEP_1 := preload("res://assets/audio/footstep-1.wav")
const STEP_WOOD_1 := preload("res://assets/audio/step-wood-1.wav")
const STEP_WOOD_2 := preload("res://assets/audio/step-wood-2.wav")
const STEP_WOOD_3 := preload("res://assets/audio/step-wood-3.wav")
const STEP_WOOD_4 := preload("res://assets/audio/step-wood-4.wav")
const STEP_STONE_1 := preload("res://assets/audio/step-stone-1.wav")
const STEP_STONE_2 := preload("res://assets/audio/step-stone-2.wav")
const STEP_STONE_3 := preload("res://assets/audio/step-stone-3.wav")
const STEP_STONE_4 := preload("res://assets/audio/step-stone-4.wav")
const STEP_GRASS_1 := preload("res://assets/audio/step-grass-1.wav")
const STEP_GRASS_2 := preload("res://assets/audio/step-grass-2.wav")
const STEP_GRASS_3 := preload("res://assets/audio/step-grass-3.wav")
const STEP_GRASS_4 := preload("res://assets/audio/step-grass-4.wav")
const STEP_SAND_1 := preload("res://assets/audio/step-sand-1.wav")
const STEP_SAND_2 := preload("res://assets/audio/step-sand-2.wav")
const STEP_SAND_3 := preload("res://assets/audio/step-sand-3.wav")
const STEP_SAND_4 := preload("res://assets/audio/step-sand-4.wav")
const HOP_STONE_1 := preload("res://assets/audio/hop-stone-1.wav")
const HOP_STONE_2 := preload("res://assets/audio/hop-stone-2.wav")
const HOP_LOG_1 := preload("res://assets/audio/hop-log-1.wav")
const HOP_LOG_2 := preload("res://assets/audio/hop-log-2.wav")
const HOP_WOOD_1 := preload("res://assets/audio/hop-wood-1.wav")
const HOP_WOOD_2 := preload("res://assets/audio/hop-wood-2.wav")
const HOP_GRASS_1 := preload("res://assets/audio/hop-grass-1.wav")
const HOP_GRASS_2 := preload("res://assets/audio/hop-grass-2.wav")
const HOP_SAND_1 := preload("res://assets/audio/hop-sand-1.wav")
const HOP_SAND_2 := preload("res://assets/audio/hop-sand-2.wav")
const GREETING := preload("res://assets/audio/reunion.wav")
const POP := preload("res://assets/audio/pop.wav")
const WINCH := preload("res://assets/audio/winch.wav")
const BOLT := preload("res://assets/audio/bolt.wav")
const VALVE := preload("res://assets/audio/valve.wav")
const DRIP := preload("res://assets/audio/drip.wav")
const WELL_DRIP := preload("res://assets/audio/well-drip.wav")
const SLOSH := preload("res://assets/audio/slosh.wav")
const SHORE_WASH := preload("res://assets/audio/shore-wash.wav")
const TICK := preload("res://assets/audio/tick.wav")
const CANE_TAP := preload("res://assets/audio/cane-tap.wav")
const SPARKLE := preload("res://assets/audio/sparkle.wav")
## Placeholders the owner may swap by replacing the file alone.
const PAD_DOWN := preload("res://assets/audio/pad-down.wav")
const PAD_UP := preload("res://assets/audio/pad-up.wav")
const PICKUP := preload("res://assets/audio/pickup.wav")
const PUTDOWN := preload("res://assets/audio/putdown.wav")
const PLACED := preload("res://assets/audio/placed.wav")
# Item pick-up and put-down foley (ElevenLabs, 2026-12-12): two takes a material and direction (item_up_<material>_<n>,
# item_down_<material>_<n>), chosen by chapter_sound_map.gd from the item's material (prop_styles.gd).
const ITEM_UP_WOOD_1 := preload("res://assets/audio/item-up-wood-1.wav")
const ITEM_UP_WOOD_2 := preload("res://assets/audio/item-up-wood-2.wav")
const ITEM_DOWN_WOOD_1 := preload("res://assets/audio/item-down-wood-1.wav")
const ITEM_DOWN_WOOD_2 := preload("res://assets/audio/item-down-wood-2.wav")
const ITEM_UP_STONE_1 := preload("res://assets/audio/item-up-stone-1.wav")
const ITEM_UP_STONE_2 := preload("res://assets/audio/item-up-stone-2.wav")
const ITEM_DOWN_STONE_1 := preload("res://assets/audio/item-down-stone-1.wav")
const ITEM_DOWN_STONE_2 := preload("res://assets/audio/item-down-stone-2.wav")
const ITEM_UP_METAL_1 := preload("res://assets/audio/item-up-metal-1.wav")
const ITEM_UP_METAL_2 := preload("res://assets/audio/item-up-metal-2.wav")
const ITEM_DOWN_METAL_1 := preload("res://assets/audio/item-down-metal-1.wav")
const ITEM_DOWN_METAL_2 := preload("res://assets/audio/item-down-metal-2.wav")
const ITEM_UP_GLASS_1 := preload("res://assets/audio/item-up-glass-1.wav")
const ITEM_UP_GLASS_2 := preload("res://assets/audio/item-up-glass-2.wav")
const ITEM_DOWN_GLASS_1 := preload("res://assets/audio/item-down-glass-1.wav")
const ITEM_DOWN_GLASS_2 := preload("res://assets/audio/item-down-glass-2.wav")
const ITEM_UP_CLOTH_1 := preload("res://assets/audio/item-up-cloth-1.wav")
const ITEM_UP_CLOTH_2 := preload("res://assets/audio/item-up-cloth-2.wav")
const ITEM_DOWN_CLOTH_1 := preload("res://assets/audio/item-down-cloth-1.wav")
const ITEM_DOWN_CLOTH_2 := preload("res://assets/audio/item-down-cloth-2.wav")
const ITEM_UP_FRUIT_SEED_1 := preload("res://assets/audio/item-up-fruit-seed-1.wav")
const ITEM_UP_FRUIT_SEED_2 := preload("res://assets/audio/item-up-fruit-seed-2.wav")
const ITEM_DOWN_FRUIT_SEED_1 := preload("res://assets/audio/item-down-fruit-seed-1.wav")
const ITEM_DOWN_FRUIT_SEED_2 := preload("res://assets/audio/item-down-fruit-seed-2.wav")
const ITEM_UP_SHELL_1 := preload("res://assets/audio/item-up-shell-1.wav")
const ITEM_UP_SHELL_2 := preload("res://assets/audio/item-up-shell-2.wav")
const ITEM_DOWN_SHELL_1 := preload("res://assets/audio/item-down-shell-1.wav")
const ITEM_DOWN_SHELL_2 := preload("res://assets/audio/item-down-shell-2.wav")
const ITEM_UP_PAPER_1 := preload("res://assets/audio/item-up-paper-1.wav")
const ITEM_UP_PAPER_2 := preload("res://assets/audio/item-up-paper-2.wav")
const ITEM_DOWN_PAPER_1 := preload("res://assets/audio/item-down-paper-1.wav")
const ITEM_DOWN_PAPER_2 := preload("res://assets/audio/item-down-paper-2.wav")
const ITEM_UP_TECH_1 := preload("res://assets/audio/item-up-tech-1.wav")
const ITEM_UP_TECH_2 := preload("res://assets/audio/item-up-tech-2.wav")
const ITEM_DOWN_TECH_1 := preload("res://assets/audio/item-down-tech-1.wav")
const ITEM_DOWN_TECH_2 := preload("res://assets/audio/item-down-tech-2.wav")
const ITEM_UP_CRYSTAL_1 := preload("res://assets/audio/item-up-crystal-1.wav")
const ITEM_UP_CRYSTAL_2 := preload("res://assets/audio/item-up-crystal-2.wav")
const ITEM_DOWN_CRYSTAL_1 := preload("res://assets/audio/item-down-crystal-1.wav")
const ITEM_DOWN_CRYSTAL_2 := preload("res://assets/audio/item-down-crystal-2.wav")
const GOAL_LIT := preload("res://assets/audio/goal-lit.wav")
const LIFT := preload("res://assets/audio/lift.wav")
const SINK := preload("res://assets/audio/sink.wav")
const BONK := preload("res://assets/audio/bonk.wav")
const WAKE := preload("res://assets/audio/wake.wav")
const LEVER := preload("res://assets/audio/lever.wav")
const SWITCH := preload("res://assets/audio/switch.wav")
const SPLASH := preload("res://assets/audio/splash.wav")
const STAMP := preload("res://assets/audio/stamp.wav")
const HATCH := preload("res://assets/audio/hatch.wav")
const IGNITE := preload("res://assets/audio/ignite.wav")
const FIZZ := preload("res://assets/audio/fizz.wav")
const ROPE_TWANG := preload("res://assets/audio/rope-twang.wav")
const ROPE_CREAK := preload("res://assets/audio/rope-creak.wav")
const GATE_RATTLE := preload("res://assets/audio/gate-rattle.wav")
const LOCKED := preload("res://assets/audio/locked.wav")
const TEETER := preload("res://assets/audio/teeter.wav")
## The abilities' sounds (scripts/generate_cues.py): Sleep, Swap, Throw, Lifesaver, the wardrobe.
const ABILITY_DOZE := preload("res://assets/audio/ability-doze.wav")
const SWAP_SPARKLE := preload("res://assets/audio/swap-sparkle.wav")
const THROW_CHARGE := preload("res://assets/audio/throw-charge.wav")
const THROW_AIM := preload("res://assets/audio/throw-aim.wav")
const LIFESAVER_POP := preload("res://assets/audio/lifesaver-pop.wav")
const FUEL_GLUG := preload("res://assets/audio/fuel-glug.wav")
const FUEL_PUFF := preload("res://assets/audio/fuel-puff.wav")
const ABILITY_EQUIP := preload("res://assets/audio/ability-equip.wav")
## The chapter letter opening (presentation/letter/letter_view.gd): ElevenLabs sound effects, each as long as its tween step.
const ENVELOPE_FLIP := preload("res://assets/audio/envelope-flip.wav")
const ENVELOPE_SEAL := preload("res://assets/audio/envelope-seal.wav")
const ENVELOPE_FLAP := preload("res://assets/audio/envelope-flap.wav")
const ENVELOPE_SLIDE := preload("res://assets/audio/envelope-slide.wav")
const ENVELOPE_UNFOLD := preload("res://assets/audio/envelope-unfold.wav")
const AWARD_JINGLE := preload("res://assets/audio/award-jingle.wav")
const ABILITY_UP_2 := preload("res://assets/audio/ability-up-2.wav")
const ABILITY_UP_3 := preload("res://assets/audio/ability-up-3.wav")
const LEVEL_UP := preload("res://assets/audio/level-up.wav")
## The Bell Arch keepsake's fruit landing back in its bowl (scripts/generate_cues.py).
const BOWL_PLOP := preload("res://assets/audio/bowl-plop.wav")
const SMALL_CHIME := preload("res://assets/audio/small-chime.wav")
## A big piece reaching its end (light and heavy), the ball in its cradle, a jump's landing in low gravity (three takes),
## a landing on the friend's head, and the mad and startled feelings.
const END_SOFT := preload("res://assets/audio/end-soft.wav")
const END_HEAVY := preload("res://assets/audio/end-heavy.wav")
const BALL_CRADLE := preload("res://assets/audio/ball-cradle.wav")
const HOP_SPACE_1 := preload("res://assets/audio/hop-space-1.wav")
const HOP_SPACE_2 := preload("res://assets/audio/hop-space-2.wav")
const HOP_SPACE_3 := preload("res://assets/audio/hop-space-3.wav")
const HEAD_BOING := preload("res://assets/audio/head-boing.wav")
const FEEL_MAD := preload("res://assets/audio/feel-mad.wav")
const FEEL_STARTLED := preload("res://assets/audio/feel-startled.wav")
const WHISTLE_TOOT := preload("res://assets/audio/whistle-toot.wav")
const FLOURISH_STAGE := preload("res://assets/audio/flourish-stage.wav")
const FLOURISH_KEEPSAKE := preload("res://assets/audio/flourish-keepsake.wav")
const FLOURISH_CHAPTER := preload("res://assets/audio/flourish-chapter.wav")

## The key of each music track, by the file's base name (a place's second track "-2"
## shares it): the pitch class (0 C, 1 C sharp ... 11 B) of the tonic of the major
## pentatonic its music sits in. A minor track names its relative major (Wishing Well
## D minor is F, Fog Marsh E dorian is G), whose five notes are
## the same. Cues read it through soundscape music_key(); agent-docs/AUDIO.md, Key.
const MUSIC_KEYS := {
	"home": 7, "first-steps": 7, "relay-isles": 5, "high-and-low": 9, "rolling-home": 0, "a-house-for-two": 3,
	"conservatory": 4, "the-wishing-well": 5, "long-way-home": 10, "turn-of-the-tide": 7,
	"the-falls": 2, "fog-marsh": 7, "pip-school": 8,
	"autumn_leaves": 0, "firefly_garden": 4, "lantern_walk": 9, "little_boat": 2, "low_tide": 5, "morning_kettle": 7,
	"night_porch": 3, "picnic_hill": 0, "rain_on_the_roof": 2, "sleepy_train": 5, "snow_day": 10, "stargazing": 1,
}
## Scale degrees (semitones above the key's tonic) a single chime may land on, and the
## degrees a major-chord arpeggio may be rooted on (the key's I, IV and V).
const PENTATONIC := [0, 2, 4, 7, 9]
const CHORD_ROOTS := [0, 5, 7]
## The pitched cues that snap to the key (soundscape _keyed). `root` is the clip's own
## tonic as a MIDI note (measured; a fraction is the clip's tuning), `chord` is true for
## a major arpeggio built on it. Footsteps, hops, thuds and noise cues are not here.
const TONE_READY := {"root": 69.24}
const TONE_CATCH := {"root": 64.86}
const TONE_BLOOM := {"root": 60.0, "chord": true}
const TONE_BELL := {"root": 72.0}
const TONE_PICKUP := {"root": 83.0}
const TONE_PLACED := {"root": 84.0}
const TONE_GOAL := {"root": 89.14}
const TONE_SPARKLE := {"root": 84.0, "chord": true}
const TONE_WHISTLE := {"root": 76.0}
const TONES := {
	"garden_opened": TONE_READY, "lift_ready": TONE_READY, "ball_home": TONE_READY, "receivers_joined": TONE_READY,
	"waypoint": TONE_READY, "seed_caught": TONE_CATCH, "item_given": TONE_CATCH, "island_bloomed": TONE_BLOOM,
	"bell_rung": TONE_BELL, "tower_bell": TONE_BELL, "school_bell": TONE_BELL, "ending_bell": TONE_BELL, "item_taken": TONE_PICKUP, "item_placed": TONE_PLACED,
	"goal_lit": TONE_GOAL, "swap_sparkle": TONE_SPARKLE, "ending_clear": TONE_SPARKLE,
	"whistle_toot": TONE_WHISTLE,
}
## The reunion slide (REUNION) is tonal too: its tonic as a MIDI note.
const TONE_REUNION := {"root": 71.82}
## The flourishes are written in C; a key plays them this many semitones up or down.
static func flourish_shift(key_pc: int) -> float:
	return float(posmod(key_pc + 6, 12) - 6)

## The level every cue plays at (dB), and how far its gain wanders unless its
## entry sets "gain".
const CUE_DB := -8.0
const CUE_GAIN := Vector2(-1.0, 1.0)
const DEFAULT_PRIORITY := 1

## One-shot cues of a recorded turn. Each event's pitch slides inside `range`
## (semitones) from the event's identity, so it sounds the same live, as the
## memory, on a retry and in a replay.
##   db:        level against the shared cue level (soundscape CUE_DB), default 0
##   gain:      dB span the event's gain wanders in, default CUE_GAIN
##   voice:     "long" for a ringing tail that a burst of short cues must not
##              cut; everything else shares the short-cue voices
##   haptic_ms: a live press vibrates the phone this long
##   with:      a second cue that sounds under it, as one with it
##   fixed:     true for a cue only soundscape play_fixed_cue plays (a Home
##              keepsake's water, a screen's confirmation), at one pitch from
##              its name; no engine event may share its name
##   reach:     a PLACE range for where it is heard, over its anchor's (PLACE.reach)
##   from, for: seconds, when only a stretch of its clip sounds
##   clear:     true for a cue that is never placed: the goal and refusals
##   priority:  which cues a tick with more cues than voices keeps first
##              (soundscape choose_cues): 3 the water and a stage's big
##              moments, 2 a spirit's own action, default 1 (DEFAULT_PRIORITY)
##              what follows from them (bridges, crossings, landings)
## Tonal cues sit around the C-major ambience bed and favour upward shifts that
## small phone speakers still reproduce. A miss never rises above its source
## pitch, and a catch never falls below it.
const CUES := {
	# A crossing pulled taut and let go (BRIDGE_CUES): a rope's creak and a soft
	# tug, then the same creak easing off and the planks settling. With water
	# under the crossing the same pair carries a wash on the taut and a light
	# splash and drip on the slack.
	"bridge_opened": {"clip": BRIDGE_TAUT, "range": Vector2(0.0, 5.0)},
	"bridge_closed": {"clip": BRIDGE_SLACK, "range": Vector2(-2.0, 2.0)},
	"bridge_opened_water": {"clip": BRIDGE_TAUT_WATER, "range": Vector2(0.0, 5.0)},
	"bridge_closed_water": {"clip": BRIDGE_SLACK_WATER, "range": Vector2(-2.0, 2.0)},
	"garden_opened": {"clip": READY, "range": Vector2(-3.0, 2.0)},
	"lift_ready": {"clip": READY, "range": Vector2(-3.0, 2.0)},
	"seed_thrown": {"clip": THROW, "range": Vector2(-2.0, 4.0), "priority": 2},
	"seed_landed": {"clip": LAND, "range": Vector2(0.0, 7.0)},
	# A miss is never louder than its source.
	"seed_missed": {"clip": MISS, "range": Vector2(-3.0, 0.0), "gain": Vector2(-1.0, 0.0)},
	"seed_caught": {"clip": CATCH, "range": Vector2(0.0, 5.0), "haptic_ms": 35, "priority": 2},
	"island_bloomed": {"clip": BLOOM, "range": Vector2(0.0, 7.0), "haptic_ms": 85, "priority": 3, "clear": true},
	"bell_rung": {"clip": BELL, "range": Vector2(0.0, 4.0), "voice": "long", "priority": 3, "clear": true},
	"lever_pulled": {"clip": LEVER, "range": Vector2(-1.0, 1.0), "priority": 2},
	"switch_set": {"clip": SWITCH, "range": Vector2(-1.0, 1.0), "priority": 2},
	"handoff_offered": {"clip": THROW, "range": Vector2(-2.0, 2.0), "priority": 2},
	# The stamp keeper: one stamp, the handle in the ink, the big one, for films. A clip that is a path is loaded the first time it sounds (clip()).
	"keeper_thump": {"clip": "res://assets/audio/keeper-thump.wav", "db": 5.0, "range": Vector2(-1.0, 1.0), "fixed": true},
	"keeper_dip": {"clip": "res://assets/audio/keeper-dip.wav", "db": 4.0, "range": Vector2(-1.0, 1.0), "fixed": true},
	"keeper_smash": {"clip": "res://assets/audio/keeper-smash.wav", "range": Vector2(-1.0, 1.0), "fixed": true, "priority": 3},
	# Stretches of existing clips.
	"keeper_hum": {"clip": "res://assets/audio/stamp-keeper-work.wav", "from": 4.6, "for": 3.5, "db": 2.0, "range": Vector2(0.0, 0.0), "fixed": true},
	"snooze": {"clip": ABILITY_DOZE, "db": 2.0, "range": Vector2(-1.0, 0.0), "fixed": true},
	# The same bell, a fourth or so lower.
	"tower_bell": {"clip": BELL, "range": Vector2(-5.0, -3.0), "voice": "long", "priority": 3, "clear": true},
	"ball_home": {"clip": READY, "range": Vector2(0.0, 3.0), "with": "ball_cradle"},
	"ball_cradle": {"clip": BALL_CRADLE, "range": Vector2(0.0, 0.0), "db": 0.0, "fixed": true},
	"receivers_joined": {"clip": READY, "range": Vector2(5.0, 9.0), "db": -2.0},
	"waypoint": {"clip": READY, "range": Vector2(-5.0, -1.0), "db": -10.0},
	"well_plunk": {"clip": WELL_PLUNK, "range": Vector2(-1.0, 1.0), "reach": "stage"},
	"water_rise": {"clip": WATER_SURGE, "range": Vector2(0.0, 2.0), "db": -4.0, "priority": 3, "reach": "stage"},
	"water_fall": {"clip": WATER_SURGE, "range": Vector2(-5.0, -3.0), "db": -5.0, "priority": 3, "reach": "stage"},
	"spirit_drowned": {"clip": WELL_PLUNK, "range": Vector2(-7.0, -3.0), "priority": 3, "reach": "stage"},
	# A pip falling away into the sky: a soft, high pop as it puffs out of view.
	"spirit_fell_away": {"clip": POP, "range": Vector2(3.0, 7.0), "db": -5.0, "priority": 3},
	# Controls drawn as machines (LOOK_CUES): a winch's pawl ticking as the chain
	# winds, lower as it pays out; a bolt sliding home into its catch, lower as it
	# draws back; a valve wheel's iron creak to its value.
	"winch_wound": {"clip": WINCH, "range": Vector2(-1.5, 1.5), "priority": 2},
	"winch_unwound": {"clip": WINCH, "range": Vector2(-4.5, -2.5), "priority": 2},
	"bolt_shot": {"clip": BOLT, "range": Vector2(-1.0, 1.5), "priority": 2},
	"bolt_drawn": {"clip": BOLT, "range": Vector2(-4.0, -2.0), "priority": 2},
	"valve_turned": {"clip": VALVE, "range": Vector2(-1.5, 1.5), "db": -1.0, "priority": 2, "reach": "stage"},
	"page_turned": {"clip": ENVELOPE_FLIP, "range": Vector2(-3.0, 0.0), "db": -2.0, "priority": 2, "reach": "stage"},
	# The fog lantern's pump (rules 20): a slosh as it is lit and its pump
	# starts, lower as it is put out.
	"lantern_lit": {"clip": SLOSH, "range": Vector2(-0.5, 1.5), "db": -2.0, "priority": 2, "reach": "stage"},
	"lantern_out": {"clip": SLOSH, "range": Vector2(-4.0, -2.0), "db": -3.0, "priority": 2, "reach": "stage"},
	# A pip pushing into a barrier it may not pass (presentation/barrier_refusals.gd):
	# the gate's soft rattle, quiet; and a control it may not work: a dull clunk.
	"barrier_rattle": {"clip": GATE_RATTLE, "range": Vector2(-1.0, 1.0), "db": -9.0, "clear": true},
	"control_locked": {"clip": LOCKED, "range": Vector2(-1.0, 1.0), "db": -5.0, "clear": true},
	# A pip teetering at a drop (water, a gap, the edge): a quiet little "whoa".
	"spirit_teeter": {"clip": TEETER, "range": Vector2(-1.0, 1.0), "db": -9.0, "clear": true},
	# World moments (chapter_sound_map.gd), none louder than the lever's click: a
	# pressure pad pressed and let go, an item taken, put down, set on a goal's
	# pedestal or handed over, the goal lit, a platform setting off with a rider,
	# a stone going under, a swing's knock, and a pip waking from its doze.
	"pad_pressed": {"clip": PAD_DOWN, "range": Vector2(-1.5, 1.5), "db": -3.0, "priority": 2},
	"pad_released": {"clip": PAD_UP, "range": Vector2(-1.5, 1.5), "db": -5.0},
	"item_taken": {"clip": PICKUP, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_put": {"clip": PUTDOWN, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_placed": {"clip": PLACED, "range": Vector2(0.0, 3.0), "db": -2.0, "priority": 2},
	# An item taken or put down sounds by what it is made of (ITEM_SOUNDS, item_cue): two takes each, one pitch range.
	"item_up_wood_1": {"clip": ITEM_UP_WOOD_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_wood_2": {"clip": ITEM_UP_WOOD_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_wood_1": {"clip": ITEM_DOWN_WOOD_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_wood_2": {"clip": ITEM_DOWN_WOOD_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_stone_1": {"clip": ITEM_UP_STONE_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_stone_2": {"clip": ITEM_UP_STONE_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_stone_1": {"clip": ITEM_DOWN_STONE_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_stone_2": {"clip": ITEM_DOWN_STONE_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_metal_1": {"clip": ITEM_UP_METAL_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_metal_2": {"clip": ITEM_UP_METAL_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_metal_1": {"clip": ITEM_DOWN_METAL_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_metal_2": {"clip": ITEM_DOWN_METAL_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_glass_1": {"clip": ITEM_UP_GLASS_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_glass_2": {"clip": ITEM_UP_GLASS_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_glass_1": {"clip": ITEM_DOWN_GLASS_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_glass_2": {"clip": ITEM_DOWN_GLASS_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_cloth_1": {"clip": ITEM_UP_CLOTH_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_cloth_2": {"clip": ITEM_UP_CLOTH_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_cloth_1": {"clip": ITEM_DOWN_CLOTH_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_cloth_2": {"clip": ITEM_DOWN_CLOTH_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	# Stand-ins, as the cart_ cues are.
	"item_up_puff_1": {"clip": "res://assets/audio/raspberry-1.wav", "range": Vector2(3.0, 5.0), "db": -4.0, "priority": 2},
	"item_up_puff_2": {"clip": "res://assets/audio/raspberry-2.wav", "range": Vector2(3.0, 5.0), "db": -4.0, "priority": 2},
	"item_down_puff_1": {"clip": "res://assets/audio/raspberry-1.wav", "range": Vector2(-1.0, 1.0), "db": -2.0, "priority": 2},
	"item_down_puff_2": {"clip": "res://assets/audio/raspberry-2.wav", "range": Vector2(-1.0, 1.0), "db": -2.0, "priority": 2},
	"item_up_fruit_seed_1": {"clip": ITEM_UP_FRUIT_SEED_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_fruit_seed_2": {"clip": ITEM_UP_FRUIT_SEED_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_fruit_seed_1": {"clip": ITEM_DOWN_FRUIT_SEED_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_fruit_seed_2": {"clip": ITEM_DOWN_FRUIT_SEED_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_shell_1": {"clip": ITEM_UP_SHELL_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_shell_2": {"clip": ITEM_UP_SHELL_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_shell_1": {"clip": ITEM_DOWN_SHELL_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_shell_2": {"clip": ITEM_DOWN_SHELL_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_paper_1": {"clip": ITEM_UP_PAPER_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_paper_2": {"clip": ITEM_UP_PAPER_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_paper_1": {"clip": ITEM_DOWN_PAPER_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_paper_2": {"clip": ITEM_DOWN_PAPER_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_tech_1": {"clip": ITEM_UP_TECH_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_tech_2": {"clip": ITEM_UP_TECH_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_tech_1": {"clip": ITEM_DOWN_TECH_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_tech_2": {"clip": ITEM_DOWN_TECH_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_up_crystal_1": {"clip": ITEM_UP_CRYSTAL_1, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_up_crystal_2": {"clip": ITEM_UP_CRYSTAL_2, "range": Vector2(0.0, 3.0), "db": -3.0, "priority": 2},
	"item_down_crystal_1": {"clip": ITEM_DOWN_CRYSTAL_1, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_down_crystal_2": {"clip": ITEM_DOWN_CRYSTAL_2, "range": Vector2(-2.0, 1.0), "db": -3.0, "priority": 2},
	"item_given": {"clip": CATCH, "range": Vector2(-1.0, 2.0), "db": -3.0, "priority": 2},
	"goal_lit": {"clip": GOAL_LIT, "range": Vector2(0.0, 2.0), "db": -2.0, "priority": 3, "clear": true},
	# The noise goals (content/dressing/goal_styles.gd): both pips' big one, then the small one a pip gets alone.
	# Heard from where the goal stands. Synthesised (scripts/generate_cues.py); "db" levels them to one another.
	# A "whole" cue plays to its end before a flourish that meets it (soundscape _voice_cue).
	"noise_bike_horn": {"clip": "res://assets/audio/noise-bike-horn.wav", "range": Vector2(-0.6, 0.6), "db": -3.5, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_bike_horn_one": {"clip": "res://assets/audio/noise-bike-horn-one.wav", "range": Vector2(-0.6, 0.6), "db": -5.0, "priority": 2, "reach": "room"},
	"noise_trampoline": {"clip": "res://assets/audio/noise-trampoline.wav", "range": Vector2(-0.6, 0.6), "db": 0.0, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_trampoline_one": {"clip": "res://assets/audio/noise-trampoline-one.wav", "range": Vector2(-0.6, 0.6), "db": -3.0, "priority": 2, "reach": "room"},
	"noise_boat_hooter": {"clip": "res://assets/audio/noise-boat-hooter.wav", "range": Vector2(-0.6, 0.6), "db": -1.5, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_boat_hooter_one": {"clip": "res://assets/audio/noise-boat-hooter-one.wav", "range": Vector2(-0.6, 0.6), "db": 0.0, "priority": 2, "reach": "room"},
	"noise_wheelbarrow": {"clip": "res://assets/audio/noise-wheelbarrow.wav", "range": Vector2(-0.6, 0.6), "db": -6.0, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_wheelbarrow_one": {"clip": "res://assets/audio/noise-wheelbarrow-one.wav", "range": Vector2(-0.6, 0.6), "db": -5.0, "priority": 2, "reach": "room"},
	"noise_stack_of_pans": {"clip": "res://assets/audio/noise-stack-of-pans.wav", "range": Vector2(-0.6, 0.6), "db": 3.0, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_stack_of_pans_one": {"clip": "res://assets/audio/noise-stack-of-pans-one.wav", "range": Vector2(-0.6, 0.6), "db": 0.0, "priority": 2, "reach": "room"},
	"noise_hand_pump": {"clip": "res://assets/audio/noise-hand-pump.wav", "range": Vector2(-0.6, 0.6), "db": -1.5, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_hand_pump_one": {"clip": "res://assets/audio/noise-hand-pump-one.wav", "range": Vector2(-0.6, 0.6), "db": -2.0, "priority": 2, "reach": "room"},
	"noise_loo": {"clip": "res://assets/audio/noise-loo.wav", "range": Vector2(-0.6, 0.6), "db": 0.0, "voice": "long", "whole": true, "priority": 3, "reach": "stage"},
	"noise_loo_one": {"clip": "res://assets/audio/noise-loo-one.wav", "range": Vector2(-0.6, 0.6), "db": -3.0, "priority": 2, "reach": "room"},
	"platform_rode": {"clip": LIFT, "range": Vector2(-1.0, 1.0), "db": -4.0},
	"stone_sank": {"clip": SINK, "range": Vector2(-1.0, 1.0), "db": -3.0, "priority": 3},
	"spirit_knocked": {"clip": BONK, "range": Vector2(0.0, 3.0), "db": -2.0, "priority": 3},
	# Two pips bumping into each other: the knock's bonk, higher and softer, with a light tap.
	"pips_bonk": {"clip": BONK, "range": Vector2(4.0, 7.0), "db": -6.0, "haptic_ms": 18, "priority": 2},
	# A pip landing on its friend's head in low gravity, in place of the jump's landing (HOPS "space").
	"head_boing": {"clip": HEAD_BOING, "range": Vector2(-1.0, 1.0), "db": 0.0, "priority": 2},
	# What the world asks for as it happens on screen (soundscape play_at): a big piece reaching its end with the thud or
	# the slam (kit/impacts.gd), and a pip's feeling starting (presentation/feelings.gd "sound").
	"end_soft": {"clip": END_SOFT, "range": Vector2(-1.0, 1.0), "db": 0.0, "reach": "stage", "fixed": true},
	"end_heavy": {"clip": END_HEAVY, "range": Vector2(-1.0, 1.0), "db": 0.0, "reach": "stage", "fixed": true},
	"feel_mad": {"clip": FEEL_MAD, "range": Vector2(0.0, 0.0), "db": 0.0, "fixed": true},
	"feel_startled": {"clip": FEEL_STARTLED, "range": Vector2(0.0, 0.0), "db": 0.0, "fixed": true},
	# Abilities (core/physical/abilities.gd events): a pip dozing off by Sleep (waking is
	# spirit_woke), a Swap's leave and arrive in one sparkle, a Lifesaver's pop-back, and a
	# thrown item lost in water or off the world (the shared splash; its landing is seed_landed).
	"ability_sleep": {"clip": ABILITY_DOZE, "range": Vector2(-1.0, 1.0), "db": -4.0, "priority": 2},
	"swap_sparkle": {"clip": SWAP_SPARKLE, "range": Vector2(-1.0, 2.0), "db": -4.0, "priority": 3},
	"lifesaver_pop": {"clip": LIFESAVER_POP, "range": Vector2(-1.0, 2.0), "db": -3.0, "priority": 3},
	"item_lost": {"clip": SPLASH, "range": Vector2(-1.0, 1.0), "db": -3.0, "priority": 3},
	# Fixed cues (soundscape play_fixed_cue): one pitch from the cue's name and
	# a variant, never an engine event's, so a keepsake or a screen sounds the
	# same every time and no turn's pitches move. No engine event has these names.
	# Water a Home keepsake pours, drips or rocks: small drops and a soft slosh.
	"drip": {"clip": DRIP, "range": Vector2(-2.0, 5.0), "db": -6.0, "fixed": true},
	"slosh": {"clip": SLOSH, "range": Vector2(-2.0, 1.0), "db": -5.0, "fixed": true},
	# The Bell Arch's fruit dropping back into its bowl: a soft round plop.
	"bowl_plop": {"clip": BOWL_PLOP, "range": Vector2(-1.0, 1.0), "db": -6.0, "fixed": true},
	# A small bell on the Bell Arch's top tier: a soft high chime, a step higher for each bell after the first.
	"small_chime": {"clip": SMALL_CHIME, "range": Vector2(0.0, 4.0), "db": -8.0, "fixed": true},
	# The whistle that calls Elder Cane: a soft two-note toot (presentation/whistle/whistle_call.gd).
	"whistle_toot": {"clip": WHISTLE_TOOT, "range": Vector2(0.0, 0.0), "db": 2.0, "gain": Vector2(0.0, 0.0), "fixed": true, "priority": 2},
	# Quiet confirmations on screens, each at one exact pitch (a zero-width span):
	# a pressed button, an item worn or taken off, a purchase the server
	# confirmed, Pollen arriving, and a leaderboard top 10 by tier.
	# Every button's press (presentation/button_ticks.gd): under the quietest footstep.
	"ui_tap": {"clip": TICK, "range": Vector2(0.0, 0.0), "db": -18.0, "fixed": true},
	"ui_worn": {"clip": READY, "range": Vector2(5.0, 5.0), "db": -6.0, "fixed": true},
	"ui_taken_off": {"clip": READY, "range": Vector2(0.0, 0.0), "db": -9.0, "fixed": true},
	"ui_bought": {"clip": PURCHASE, "range": Vector2(0.0, 0.0), "db": -6.0, "fixed": true},
	"ui_pollen": {"clip": SPARKLE, "range": Vector2(0.0, 0.0), "db": -8.0, "fixed": true},
	"ui_top_ten": {"clip": READY, "range": Vector2(2.0, 2.0), "db": -5.0, "fixed": true},
	"ui_third": {"clip": CATCH, "range": Vector2(0.0, 0.0), "db": -4.0, "fixed": true},
	"ui_second": {"clip": BLOOM, "range": Vector2(2.0, 2.0), "db": -4.0, "fixed": true},
	"ui_first": {"clip": BELL, "range": Vector2(0.0, 0.0), "db": -3.0, "voice": "long", "fixed": true},
	# Ending scenes (services/ending_scene.gd): a pip's splash into a pool
	# and a stamp's thunk on a desk. A scene's
	# repeats of one cue walk its span (each repeat is the next variant), so a
	# run of splashes never sounds the same twice and a rewatch sounds the same.
	"ending_splash": {"clip": SPLASH, "range": Vector2(-1.0, 1.0), "db": -1.0, "fixed": true},
	# The schoolhouse's bell, rung for show (its ending and its Home keepsake).
	"school_bell": {"clip": BELL, "range": Vector2(-2.0, 0.0), "db": 14.0, "voice": "long", "priority": 3, "fixed": true},
	# A light touch on a bell.
	"bell_touch": {"clip": "res://assets/audio/bell-touch.wav", "range": Vector2(0.0, 0.0), "db": 10.0, "priority": 2, "fixed": true},
	"ending_lift": {"clip": PICKUP, "range": Vector2(0.0, 2.0), "db": -3.0, "fixed": true},
	"ending_set": {"clip": PLACED, "range": Vector2(0.0, 2.0), "db": -2.0, "fixed": true},
	"ending_stamp": {"clip": STAMP, "range": Vector2(-1.0, 1.0), "db": -2.0, "fixed": true},
	# The Fog Marsh ending's rocket: the fog lifting (a soft sparkle), the hatch
	# opening and shutting (its own creak, then a bolt), the engine catching
	# (its own puff and hiss, with a fuse fizz under it that builds into liftoff) and the liftoff
	# (puffs over a low rumble, a warm whoosh gliding up with the climb and rolling off into the
	# distance, and a light crackle along the trail).
	"ending_clear": {"clip": SPARKLE, "range": Vector2(0.0, 2.0), "db": -10.0, "fixed": true},
	"ending_bell": {"clip": BELL, "range": Vector2(-4.0, -4.0), "db": 13.0, "voice": "long", "priority": 3, "fixed": true},
	"ending_hatch": {"clip": HATCH, "range": Vector2(-1.0, 1.0), "db": -6.0, "fixed": true},
	"ending_latch": {"clip": BOLT, "range": Vector2(0.0, 2.0), "db": -4.0, "fixed": true},
	"ending_lid": {"clip": "res://assets/audio/basket-lid.wav", "range": Vector2(0.0, 0.0), "db": 0.0, "fixed": true},
	"ending_dong": {"clip": "res://assets/audio/dong.wav", "range": Vector2(0.0, 0.0), "db": 0.0, "fixed": true},
	"ending_ignite": {"clip": IGNITE, "range": Vector2(-1.0, 1.0), "db": -3.0, "fixed": true},
	# Fog Marsh's rocket: the same clips as ending_ignite and ending_liftoff, loud enough to carry its launch.
	"ending_rocket_ignite": {"clip": IGNITE, "range": Vector2(-1.0, 1.0), "db": 3.0, "fixed": true},
	"ending_fizz": {"clip": FIZZ, "range": Vector2(-1.0, 1.0), "db": -6.0, "fixed": true},
	# The Fog Marsh rocket's fuelling: the tank's soft burble, a tiny puff off its lid, and the happy burp when it is full (a soft bubble pop).
	"ending_glug": {"clip": FUEL_GLUG, "range": Vector2(-1.0, 1.0), "db": -7.0, "fixed": true},
	"ending_puff": {"clip": FUEL_PUFF, "range": Vector2(-1.0, 2.0), "db": -8.0, "fixed": true},
	"ending_burp": {"clip": POP, "range": Vector2(-3.0, -1.0), "db": -6.0, "fixed": true},
	"ending_liftoff": {"clip": LIFTOFF, "range": Vector2(-1.0, 1.0), "db": -1.0, "fixed": true},
	"ending_rocket_liftoff": {"clip": LIFTOFF, "range": Vector2(-1.0, 1.0), "db": 6.0, "fixed": true},
	# A rope that runs out: its creak as it pays out, and its twang when it snaps taut.
	"rope_creak": {"clip": ROPE_CREAK, "range": Vector2(-1.0, 1.0), "db": -8.0, "fixed": true},
	"rope_twang": {"clip": ROPE_TWANG, "range": Vector2(-1.0, 1.0), "db": -4.0, "fixed": true},
	# A pip waking from its doze by the goal (presentation/memory_wait.gd).
	"spirit_woke": {"clip": WAKE, "range": Vector2(0.0, 0.0), "db": -8.0, "fixed": true},
	# The Throw's aim (presentation/throw_aim.gd), heard only by the thrower: a tiny blip at
	# each eighth of the power sweep (play_fixed_cue's `lift`, higher as the power
	# climbs) and a very soft swish each time the aim marker turns round.
	"throw_charge": {"clip": THROW_CHARGE, "range": Vector2(0.0, 0.0), "db": -16.0, "fixed": true},
	"throw_aim": {"clip": THROW_AIM, "range": Vector2(0.0, 0.0), "db": -20.0, "fixed": true},
	# The wardrobe's abilities: one put on, and a level 2 or 3 bought (a level 1 buy is ui_bought).
	"ui_ability_equip": {"clip": ABILITY_EQUIP, "range": Vector2(0.0, 0.0), "db": -6.0, "fixed": true},
	"ui_ability_up_2": {"clip": ABILITY_UP_2, "range": Vector2(0.0, 0.0), "db": -5.0, "fixed": true},
	"ui_ability_up_3": {"clip": ABILITY_UP_3, "range": Vector2(0.0, 0.0), "db": -4.0, "fixed": true},
	# A player level reached (the end card's XP beat, presentation/xp_line.gd): one low chime.
	"ui_level_up": {"clip": LEVEL_UP, "range": Vector2(0.0, 0.0), "db": -5.0, "fixed": true},
	# The chapter letter opening, one fixed pitch each, timed to its tween step: turned over, the seal pops,
	# the flap lifts, the letter slides out; one soft unfold when reduced motion shows it at once.
	"ui_letter_flip": {"clip": ENVELOPE_FLIP, "range": Vector2(0.0, 0.0), "db": -7.0, "fixed": true},
	"ui_letter_seal": {"clip": ENVELOPE_SEAL, "range": Vector2(0.0, 0.0), "db": -6.0, "fixed": true},
	"ui_letter_flap": {"clip": ENVELOPE_FLAP, "range": Vector2(0.0, 0.0), "db": -8.0, "fixed": true},
	"ui_letter_slide": {"clip": ENVELOPE_SLIDE, "range": Vector2(0.0, 0.0), "db": -8.0, "fixed": true},
	"ui_letter_unfold": {"clip": ENVELOPE_UNFOLD, "range": Vector2(0.0, 0.0), "db": -7.0, "fixed": true},
	"ui_award": {"clip": AWARD_JINGLE, "range": Vector2(0.0, 0.0), "db": -6.0, "fixed": true},
	# Elder Cane's cane, on each tap as he thinks (assets/characters/elder.json "taps").
	"cane_tap": {"clip": CANE_TAP, "range": Vector2(0.0, 0.0), "db": 5.0, "fixed": true},
	"think_tap": {"clip": "res://assets/audio/think-tap.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"talk_crunch": {"clip": "res://assets/audio/biscuit-crunch.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	# What a talk sounds besides voices (an action's "sound", services/talk_actions.gd).
	"crab_click": {"clip": "res://assets/audio/crab-claw-click.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"cow_moo": {"clip": "res://assets/audio/moo.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"egg_cluck": {"clip": "res://assets/audio/cluck.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"knock": {"clip": "res://assets/audio/knock.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"wardrobe_crash": {"clip": "res://assets/audio/wardrobe-crash.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"whistle": {"clip": "res://assets/audio/whistle.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"raspberry_1": {"clip": "res://assets/audio/raspberry-1.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	"raspberry_2": {"clip": "res://assets/audio/raspberry-2.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	# The rolling deck's films (content/endings/next_film_1.gd, _2.gd). Stand-ins until they have clips of their own.
	"cart_far": {"clip": "res://assets/audio/noise-boat-hooter.wav", "range": Vector2(-5.0, -5.0), "db": -3.0, "voice": "long", "fixed": true},
	"cart_call": {"clip": "res://assets/audio/noise-bike-horn.wav", "range": Vector2(-4.0, -4.0), "db": 3.0, "voice": "long", "priority": 3, "fixed": true},
	"cart_puff": {"clip": "res://assets/audio/raspberry-1.wav", "range": Vector2(0.0, 0.0), "db": -2.0, "fixed": true},
	"cart_squeak": {"clip": "res://assets/audio/noise-wheelbarrow.wav", "range": Vector2(0.0, 0.0), "db": -3.0, "fixed": true},
	"bell_ting": {"clip": "res://assets/audio/bell-ting.wav", "range": Vector2(0.0, 0.0), "fixed": true},
	# The musical moments (scripts/generate_cues.py, agent-docs/AUDIO.md Motif): each opens
	# with the After You motif and is played in the level's key (flourish). A stage finished
	# is the engine's "stage_complete"; the keepsake and level finish are screen moments.
	"flourish_stage": {"clip": FLOURISH_STAGE, "range": Vector2(0.0, 0.0), "db": 0.0, "voice": "long", "gain": Vector2(0.0, 0.0), "priority": 3, "flourish": true, "clear": true},
	"flourish_keepsake": {"clip": FLOURISH_KEEPSAKE, "range": Vector2(0.0, 0.0), "db": 0.0, "voice": "long", "gain": Vector2(0.0, 0.0), "fixed": true, "flourish": true},
	"flourish_chapter": {"clip": FLOURISH_CHAPTER, "range": Vector2(0.0, 0.0), "db": 0.0, "voice": "long", "gain": Vector2(0.0, 0.0), "fixed": true, "flourish": true},
}

## A lever or selector style that is a machine (presentation/kit/pieces/
## lever.gd, selector.gd; content/dressing/piece_styles.gd picks it) -> its
## cues: [pulled or set, let go]. Any other style plays the shared cue.
## Any control with that look sounds like it; a control with no look keeps the
## shared lever and switch cues.
const LOOK_CUES := {
	"winch": ["winch_wound", "winch_unwound"],
	"bolt": ["bolt_shot", "bolt_drawn"],
	"valve": ["valve_turned", "valve_turned"],
	"ribbon_reel": ["page_turned", "page_turned"],
	"lantern": ["lantern_lit", "lantern_out"],
}

## A crossing's sound set (the "bridge_sound" slot of content/dressing/
## prop_styles.gd, picked by content/dressing/piece_styles.gd like any piece's
## look) -> its cues: [pulled taut, let go]. Every crossing of every level is
## heard through bridge_cue(), so a new set is one line here.
const BRIDGE_CUES := {
	"rope": ["bridge_opened", "bridge_closed"],
	"water": ["bridge_opened_water", "bridge_closed_water"],
}

## A spirit's foot contacts: one clip for every foot on no known ground (a ground's own set is in
## STEP_SURFACES); the step's identity picks a detune in `detune` (semitones) at least `min_move` from the
## spirit's last one, and a gain in `gain` around `db`.
const FOOTSTEPS := {"clips": [FOOTSTEP_1], "db": -23.0, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-1.0, 1.0), "min_move": 0.3}
## Footsteps by what the ground is made of (kit/surfaces.gd STEP_OF names each style's): four takes a
## surface, taken round-robin, in the loudness of FOOTSTEPS (same detune and gain). `db` evens each
## surface's weight above 300 Hz (what a phone or laptop speaker plays) with the original footstep's
## and the stone's, measured with ffmpeg highpass 300 plus volumedetect; tests/test_grass_steps.gd guards it. Grass and sand
## sit about 2 dB under wood and stone on purpose: they are dark and soft, and read loud at the same weight.
const STEP_SURFACES := {
	"wood": {"clips": [STEP_WOOD_1, STEP_WOOD_2, STEP_WOOD_3, STEP_WOOD_4], "db": -26.3},
	"stone": {"clips": [STEP_STONE_1, STEP_STONE_2, STEP_STONE_3, STEP_STONE_4], "db": -27.5},
	"grass": {"clips": [STEP_GRASS_1, STEP_GRASS_2, STEP_GRASS_3, STEP_GRASS_4], "db": -28.6},
	"sand": {"clips": [STEP_SAND_1, STEP_SAND_2, STEP_SAND_3, STEP_SAND_4], "db": -28.0},
}
## A pip landing after a hop (soundscape play_hop), by the piece or ground it lands on: a stepping stone or
## log (kit/hop_row.gd kinds), or a hop onto a floor (a keepsake ride, an ending) by the floor's material.
## Two takes a kind, the pitch and gain from the hop's identity like a footstep's. `db` puts each kind's weight
## above 300 Hz (what a small speaker plays) about 2.5 dB over the footsteps' (-52 to -53), measured with ffmpeg
## highpass 300 plus volumedetect; tests/test_grass_steps.gd guards it. Grass and sand hops sit about 2.5 dB under the
## wood hops, a little over their own steps.
const HOPS := {
	"stone": {"clips": [HOP_STONE_1, HOP_STONE_2], "db": -22.3, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-2.0, 2.0), "min_move": 0.6},
	"log": {"clips": [HOP_LOG_1, HOP_LOG_2], "db": -22.7, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-2.0, 2.0), "min_move": 0.6},
	"wood": {"clips": [HOP_WOOD_1, HOP_WOOD_2], "db": -22.2, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-2.0, 2.0), "min_move": 0.6},
	"grass": {"clips": [HOP_GRASS_1, HOP_GRASS_2], "db": -24.9, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-2.0, 2.0), "min_move": 0.6},
	"sand": {"clips": [HOP_SAND_1, HOP_SAND_2], "db": -24.2, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-2.0, 2.0), "min_move": 0.6},
	# A jump coming down in low gravity (kit/low_hops.gd). Its loudness is in the files, so it plays at the cues' level.
	"space": {"clips": [HOP_SPACE_1, HOP_SPACE_2, HOP_SPACE_3], "db": CUE_DB, "gain": Vector2(-1.5, 1.5), "detune": Vector2(-2.0, 2.0), "min_move": 0.6},
}
## Two spirits meeting: one greeting, each meetup at least `min_move`
## semitones from the last inside `range` (random on Home, fixed in a turn).
const REUNION := {"clip": GREETING, "db": -8.0, "gain": Vector2(-0.75, 0.75), "range": Vector2(-2.0, 7.0), "min_move": 1.5}

## An end-of-run reaction (presentation/end_reactions.gd): a soft pop whose
## pitch (`range`, semitones) and gain come from the reaction alone, so the
## same reaction sounds the same picked, on the friend's card and in a rewatch.
const REACTION := {"clip": POP, "db": -4.0, "gain": Vector2(-0.75, 0.75), "range": Vector2(-2.0, 5.0)}

## Where a sound with a place is heard (services/soundscape.gd _place, the maths in
## services/sound_falloff.gd). It pans by where it is on the listened camera's screen:
## `pan` at either edge and no further, in `pan_steps` even steps (services/audio_mix.gd
## gives each step a bus). Its loudness and muffling go by its distance in metres, across
## the ground, from the ears: the pip the view follows (else where the camera looks).
## That pip's own sounds are never placed, nor are cues marked "clear", ambience beds,
## calls, the meetup greeting, ending and screen cues.
##
## `ranges`, what a sound picks by name: no change within `near`, `db` at `far`; past it
## the level holds (`tail` 0) or fades to silence over `tail` metres; muffled (low-passed
## at `dull_hz`) past `dull`. Anything a player needs picks a range that holds:
##   room      a pip's own small doings and controls
##   stage     big things that matter across a stage: bridges, water, moving machines
##   landmark  a big thing heard from far off that fades away
## `reach`: the range of a cue by what it sounds from, unless its CUES entry names one.
## `voices`: how many place sounds (EMITTERS) loop at once, the loudest ones.
const PLACE := {"pan": 0.6, "pan_steps": 5, "dull_hz": 4500.0, "voices": 3,
	"ranges": {
		"room": {"near": 4.0, "far": 16.0, "db": -6.0, "tail": 0.0, "dull": 13.0},
		"stage": {"near": 8.0, "far": 28.0, "db": -6.0, "tail": 0.0, "dull": 22.0},
		"landmark": {"near": 8.0, "far": 28.0, "db": -16.0, "tail": 10.0, "dull": 18.0},
	},
	"reach": {"spirit": "room", "control": "room", "pad": "room", "mirror": "room", "bridge": "stage", "swing": "stage", "goal": "stage"},
}

## Sounds that loop at a place in a level: `clip`, `db` beside it and `reach` (a PLACE
## range, required); they follow the Sound slider. A dressing prop sounds one by naming
## it ("sound": name), and "stages": [stage ids] keeps it to those stages. No level code.
## A character sounds one while it rests (a "talkers" spot's "sound"). "stamp_keeper" is his hum with
## the three thumps in its gaps, on the clock he works to (presentation/kit/talker.gd rest()).
const EMITTERS := {
	"stamp_keeper": {"clip": "res://assets/audio/stamp-keeper-work.wav", "db": -16.0, "reach": "landmark"},
}

## The mix every sound plays through (services/audio_mix.gd). Times are seconds,
## levels dB, cutoffs Hz.
##   master:  a gentle compressor then a soft limiter, so stacked cues never
##            clip on a phone speaker; one cue alone stays under `threshold_db`.
##   muffle:  a card, menu or letter over a level: the world buses (Music,
##            Ambience, Sfx) ease to a low-pass at `hz` and `db` down.
##   doze:    the player's pip dozes (the wait with Skip and Fast-forward): a
##            gentler low-pass and dip, in slowly, out fast on waking.
##   duck:    Music (and Ambience by `ambience_db`) dips under a reward or UI
##            moment, fast in, held `hold` (or the caller's seconds), slow out.
##   hush:    the big finish starts (an ending scene): Music and Ambience dip
##            for `hold`, then the ending swells back in over `release`.
##   card:    how long a turn's end card, the chapter end card or the letter ducks.
##   slider:  a volume slider's 0 to 1 is squared, so half is about -12 dB.
const MIX := {
	"master": {"threshold_db": -6.0, "ratio": 2.0, "attack_us": 20000.0, "release_ms": 250.0, "ceiling_db": -1.0},
	"muffle": {"hz": 600.0, "db": -4.0, "in": 0.25, "out": 0.25},
	"doze": {"hz": 1600.0, "db": -2.5, "in": 0.6, "out": 0.12},
	"quiet": {"in": 1.6, "out": 1.2},
	"duck": {"music_db": -6.0, "ambience_db": -2.5, "attack": 0.06, "hold": 0.4, "release": 0.8},
	"hush": {"db": -12.0, "attack": 0.15, "hold": 1.0, "release": 1.2},
	"card": 0.6,
	"open_hz": 20000.0,
}

## Screen cues that duck the music while they play (soundscape play_fixed_cue):
## cue -> seconds held. Rankings hold as long as their celebration shows.
const DUCKS := {
	"ui_bought": 0.6, "ui_pollen": 0.5, "ui_worn": 0.3,
	"ui_top_ten": 1.0, "ui_third": 1.6, "ui_second": 2.1, "ui_first": 2.8,
	"ui_ability_equip": 0.4, "ui_ability_up_2": 0.6, "ui_ability_up_3": 0.8,
	"ui_level_up": 0.8,
}

## A place's echo: a chapter descriptor's "reverb" names one (content/chapters/
## index.gd), "" for none. A soft reverb on the Sfx bus (cues and steps only),
## mostly dry: `wet` stays low so it reads as a room, never a hall.
const REVERBS := {
	"room": {"room_size": 0.3, "damping": 0.6, "spread": 0.6, "hipass": 0.25, "predelay_ms": 12.0, "wet": 0.07},
	"well": {"room_size": 0.5, "damping": 0.45, "spread": 0.7, "hipass": 0.3, "predelay_ms": 25.0, "wet": 0.1},
}

## Loops started and stopped by what the world shows. `db` is the player's
## own level (not relative), `pitch` a fixed shift; no loop varies its pitch.
const LOOPS := {
	# The calm breeze and C-major bed under every screen while sound is on: `db` while music sounds,
	# `rest_db` while it rests or is off, rising there over `rise` seconds (down again as the music fades in).
	"ambience": {"clip": AMBIENCE, "db": -26.0, "rest_db": -20.0, "rise": 5.0},
	"reel": {"clip": REEL, "db": -20.0},
	"spout": {"clip": SPOUT, "db": -24.0},
	"water_near": {"clip": WATER_LAP, "db": -30.0},
	"water_far": {"clip": WATER_LAP, "db": -36.0},
	# Level layers: each clip sits at its level's music loudness, so `db` is the music's -22 dB
	# (Soundscape.MUSIC_DB) less the layer's step under it, plus the clip's own headroom.
	"layer_first_steps": {"clip": LAYER_FIRST_STEPS, "db": -43.1},  # 24 dB under the level's music
	"layer_relay_isles": {"clip": LAYER_RELAY_ISLES, "db": -41.3},  # 24 dB under the level's music
	"layer_high_and_low": {"clip": LAYER_HIGH_AND_LOW, "db": -37.6},  # 24 dB under the level's music
	"layer_a_house_for_two": {"clip": LAYER_A_HOUSE_FOR_TWO, "db": -35.7},  # 27 dB under the level's music
	"layer_the_falls": {"clip": LAYER_THE_FALLS, "db": -37.7},  # 27 dB under the level's music
	"layer_fog_marsh": {"clip": LAYER_FOG_MARSH, "db": -41.6},  # 27 dB under the level's music
	"layer_rolling_home": {"clip": LAYER_ROLLING_HOME, "db": -36.4},  # 24 dB under the level's music
	"layer_long_way_home": {"clip": LAYER_LONG_WAY_HOME, "db": -35.8},  # 27 dB under the level's music
}

## Sparse calls over a place's bed: one-shots on the one call voice, never a
## loop. Each call is a variant other than the last, pitched inside `pitch`
## (semitones, plus the variant's own "pitch") at least `min_move` from the
## last call, at `db` plus the variant's "db" plus a gain inside `gain`. The
## next call waits for this one to end and then a gap inside `gap` (seconds);
## the first waits inside `first` once the place shows. Calls are ambience,
## not recorded events, so they draw on the soundscape's private random
## generator and never touch a turn's cue identities.
const CALLS := {
	# The garden songbird the owner chose (03a): its three phrases and the far
	# bird's tsip. -39 dB keeps each call about 10 dB under the old loop and
	# the calm bed; the pitch span lowers it into a softer register.
	"birds": {
		"variants": [
			{"clip": BIRDS_1}, {"clip": BIRDS_2}, {"clip": BIRDS_3},
			{"clip": BIRDS_FAR, "db": -12.0, "pitch": -2.0},
		],
		"db": -39.0, "gain": Vector2(-2.0, 0.0), "pitch": Vector2(-4.0, -2.0), "min_move": 0.75,
		"gap": Vector2(6.0, 14.0), "first": Vector2(2.0, 8.0),
	},
	# Drops falling down the Wishing Well's shaft, each with its echoes: sparse
	# and low, under the reel of the bucket.
	"well_drips": {
		"variants": [
			{"clip": WELL_DRIP}, {"clip": WELL_DRIP, "pitch": 3.0, "db": -2.0},
			{"clip": WELL_DRIP, "pitch": -2.0, "db": -1.0},
		],
		"db": -27.0, "gain": Vector2(-3.0, 0.0), "pitch": Vector2(-1.5, 1.5), "min_move": 0.75,
		"gap": Vector2(2.5, 7.0), "first": Vector2(1.0, 4.0),
	},
	# Fog Marsh's far hiss and low rumble out in the fog (a valve's hiss and a
	# surge of water, pitched down), very faint; the world lifts it stage by
	# stage (fog_marsh_world.gd call_lift_db).
	"marsh_hiss": {
		"variants": [{"clip": VALVE, "pitch": -5.0}, {"clip": WATER_SURGE, "pitch": -11.0, "db": 1.0}, {"clip": VALVE, "pitch": -8.0, "db": -1.0}],
		"db": -42.0, "gain": Vector2(-2.0, 0.0), "pitch": Vector2(-1.5, 1.5), "min_move": 0.75,
		"gap": Vector2(7.0, 16.0), "first": Vector2(3.0, 9.0),
	},
	# Small waves running up a shore and drawing back, over a place's wash.
	"shore": {
		"variants": [{"clip": SHORE_WASH}, {"clip": SHORE_WASH, "pitch": -1.5, "db": -1.5}],
		"db": -33.0, "gain": Vector2(-3.0, 0.0), "pitch": Vector2(-1.0, 1.0), "min_move": 0.4,
		"gap": Vector2(2.0, 6.0), "first": Vector2(0.5, 3.0),
	},
}

## A world mechanism that moves (island_world.gd mechanism_moving) -> its
## loop and pitch in semitones; `rise` is added while it moves up or out.
## One shared reel serves every winch, so a new one is one line here.
## A move sounds for at most `max_seconds` (default MOTION_MAX_SECONDS, well
## over any real move); one still reported moving after that is hushed until
## it stops or turns. 0 is for running water, which sounds while it pours.
const MOTION_MAX_SECONDS := 4.0
const MOTION := {
	"bucket": {"loop": "reel", "pitch": 0.0, "rise": 2.0, "reach": "stage"},
	"ladder": {"loop": "reel", "pitch": 4.0, "rise": 2.0, "reach": "stage"},
	"fold": {"loop": "reel", "pitch": 7.0, "rise": 2.0, "reach": "stage"},
	"lift": {"loop": "reel", "pitch": -3.0, "rise": 0.0, "reach": "stage"},
	"drawbridge": {"loop": "reel", "pitch": 2.0, "rise": 2.0, "reach": "stage"},
	"spout": {"loop": "spout", "pitch": 0.0, "rise": 0.0, "max_seconds": 0.0, "reach": "stage"},
}

## Background layers under the shared ambience (a LOOPS or a CALLS name), per
## place that is not a registered chapter: "home" for the Home island. A
## registered chapter's are its descriptor's "beds" (content/chapters/index.gd).
## They play only while that world is on screen.
const BEDS := {
	"home": ["birds"],
}

## True for a cue only keepsakes and screens play (CUES "fixed").
static func is_fixed(key: String) -> bool:
	return bool(CUES.get(key, {}).get("fixed", false))

## Which cues a crowded tick keeps first (CUES "priority").
static func priority(key: String) -> int:
	return int(CUES[key].get("priority", DEFAULT_PRIORITY)) if CUES.has(key) else DEFAULT_PRIORITY

## The cue of a control drawn as `look` (LOOK_CUES), else `fallback`.
## `released`: a lever let go rather than pulled.
static func look_cue(look: String, fallback: String, released: bool = false) -> String:
	if not LOOK_CUES.has(look): return fallback
	return str(LOOK_CUES[look][1 if released else 0])

## The materials an item sounds as (item_cue): each has two takes of a pick-up and of a put-down. A
## style's "material" (content/dressing/prop_styles.gd) picks one; "sound" overrides it with another set
## named here. ITEM_DEFAULT_SOUND plays for a style with neither.
const ITEM_SOUNDS := ["wood", "stone", "metal", "glass", "cloth", "fruit_seed", "shell", "paper", "tech", "crystal", "puff"]
const ITEM_TAKES := 2
const ITEM_DEFAULT_SOUND := "wood"

## The cue of an item sounding as `sound` taken (`up`) or put down; `take` rotates through its takes.
static func item_cue(sound: String, up: bool, take: int) -> String:
	if not ITEM_SOUNDS.has(sound): sound = ITEM_DEFAULT_SOUND
	return "item_%s_%s_%d" % ["up" if up else "down", sound, 1 + posmod(take, ITEM_TAKES)]

## The cue of a crossing of sound set `set` (BRIDGE_CUES); `slack`: let go.
static func bridge_cue(set: String, slack: bool = false) -> String:
	return str(BRIDGE_CUES.get(set, BRIDGE_CUES.rope)[1 if slack else 0])

## True for a name a bed may list: a loop, or a set of calls.
static func is_bed(name: String) -> bool:
	return LOOPS.has(name) or CALLS.has(name)

## The bed layers of a place: a chapter key or "home".
static func beds(place: String) -> Array:
	var chapter := Index.data(place)
	return chapter.beds if not chapter.is_empty() else BEDS.get(place, NO_BEDS)

## The sound of a cue or a place sound: its "clip", loaded now when that is a path.
static func clip(entry: Dictionary) -> AudioStream:
	var own: Variant = entry.get("clip")
	return LazyScripts.fetch(own) if own is String else own

## Problems with the tables, for the soundscape test.
static func problems() -> Array[String]:
	var found: Array[String] = []
	for key: String in CUES:
		var cue: Dictionary = CUES[key]
		if not (clip(cue) is AudioStream): found.append("Cue %s has no clip" % key)
		if not (cue.get("range") is Vector2) or cue.range.x > cue.range.y: found.append("Cue %s has no pitch range" % key)
		if cue.has("voice") and cue.voice != "long": found.append("Cue %s names an unknown voice" % key)
		if cue.has("gain") and not (cue.gain is Vector2): found.append("Cue %s has a bad gain span" % key)
		if cue.has("priority") and not (cue.priority is int and cue.priority >= DEFAULT_PRIORITY): found.append("Cue %s has a bad priority" % key)
		if cue.has("fixed") and not (cue.fixed is bool): found.append("Cue %s has a bad fixed flag" % key)
	for look: String in LOOK_CUES:
		var pair: Variant = LOOK_CUES[look]
		if not (pair is Array and pair.size() == 2 and CUES.has(pair[0]) and CUES.has(pair[1])): found.append("Look %s needs a pulled and a let-go cue" % look)
	if not (REACTION.clip is AudioStream) or REACTION.range.x > REACTION.range.y or REACTION.gain.x > REACTION.gain.y: found.append("The reaction pop has a bad clip or span")
	for key: String in LOOPS:
		if not (LOOPS[key].get("clip") is AudioStreamWAV): found.append("Loop %s has no WAV clip" % key)
	for key: String in CALLS:
		found.append_array(call_problems(key, CALLS[key]))
	for set: String in BRIDGE_CUES:
		var pair: Variant = BRIDGE_CUES[set]
		if not (pair is Array and pair.size() == 2 and CUES.has(pair[0]) and CUES.has(pair[1])): found.append("Bridge set %s needs a taut and a slack cue" % set)
	for kind: String in MOTION:
		if not LOOPS.has(MOTION[kind].get("loop", "")): found.append("Motion %s names an unknown loop" % kind)
	for key: String in CALLS:
		if LOOPS.has(key): found.append("%s is both a loop and a set of calls" % key)
	for place: String in BEDS:
		for problem: String in bed_problems(BEDS[place]): found.append("Bed %s: %s" % [place, problem])
	for key: String in DUCKS:
		if not is_fixed(key) or not (DUCKS[key] is float) or DUCKS[key] <= 0.0: found.append("Duck %s needs a screen cue and its seconds" % key)
	return found

## The echo a place has (REVERBS name, "" for none): its chapter's "reverb".
static func reverb(place: String) -> String:
	return str(Index.data(place).get("reverb", ""))

## Problems with one place's bed list (BEDS or a chapter descriptor's "beds"):
## every name a loop or calls, and at most one set of calls for the one call voice.
static func bed_problems(beds: Array) -> Array[String]:
	var found: Array[String] = []
	var calls := 0
	for bed: Variant in beds:
		if not is_bed(str(bed)): found.append("%s is not a loop or calls" % bed)
		if CALLS.has(str(bed)): calls += 1
	if calls > 1: found.append("more than one set of calls")
	return found

static func call_problems(key: String, spec: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var variants: Variant = spec.get("variants")
	if not (variants is Array) or variants.size() < 2: found.append("Calls %s need two variants or more" % key)
	else:
		for variant: Variant in variants:
			if not (variant is Dictionary and variant.get("clip") is AudioStreamWAV): found.append("Calls %s have a variant with no WAV clip" % key)
	for span: String in ["gain", "pitch", "gap", "first"]:
		if not (spec.get(span) is Vector2) or spec[span].x > spec[span].y: found.append("Calls %s have a bad %s span" % [key, span])
	if spec.get("gap") is Vector2 and spec.gap.x <= 0.0: found.append("Calls %s need a gap between calls" % key)
	if not (spec.get("db") is float): found.append("Calls %s have no level" % key)
	if not (spec.get("min_move") is float) or spec.min_move < 0.0: found.append("Calls %s have no pitch move" % key)
	return found
