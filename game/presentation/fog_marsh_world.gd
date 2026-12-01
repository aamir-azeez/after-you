extends "res://presentation/water_world.gd"
## Fog Marsh's world: the water world (presentation/water_world.gd) with the
## chapter's water and dressing; its scenery is data (content/water/fog_marsh.gd,
## content/dressing/fog_marsh.gd). Everything here is presentation; movement and gates
## come from the snapshot.
const HoseRun = preload("res://presentation/kit/hose_run.gd")
## This world's own copies of the hint pipes' looks, which its clock and the stage's gain move.
var _hose_look: ShaderMaterial
var _steam_look: ShaderMaterial

## Fog Marsh is a long strip along x (about 115 m, its floors within z +-6.3 m), longer
## than the journey family's fixed camera band, so the camera scrolls over all
## of its floors.
func _follow_limits() -> Array[Vector2]:
	return _floors_follow_limits()


## The hint pipes' pulse, bubbles and steam (kit/hose_run.gd) run on the world's
## clock; a held world (Reduce motion) shows them at rest.
func _advance_water(delta: float) -> void:
	super._advance_water(delta)
	if _hose_look == null: return
	var clock := HoseRun.REST_CLOCK if reduced_motion else time
	_hose_look.set_shader_parameter(&"clock", clock)
	_steam_look.set_shader_parameter(&"clock", clock)

## The stages in order, the hint pipes' gain on each (they glow, pulse and steam
## more as the pips get on) and how much louder the far hiss sounds.
const STAGES := ["where-the-stream-went", "catch-the-pipsport", "carry-it-home"]
const GAIN := [0.35, 0.7, 1.0]

## Shows the hint pipes this stage has reached (their "stage" is the first one
## that shows them) at this stage's strength. The same after a staged or a direct build.
func show_stage(stage: Dictionary) -> void:
	await super.show_stage(stage)
	var number := maxi(STAGES.find(displayed_stage_id), 0) + 1
	_hose_look = HoseRun.look().duplicate()
	_steam_look = HoseRun.steam_look().duplicate()
	_hose_look.set_shader_parameter(&"gain", float(GAIN[number - 1]))
	_steam_look.set_shader_parameter(&"gain", float(GAIN[number - 1]))
	for node: Node in terrain.find_children("*", "Node3D", true, false):
		if node.get_meta("dressing_kind", "") != "hose_run": continue
		(node as Node3D).visible = int((node.get_meta("dressing_spec") as Dictionary).get("stage", 1)) <= number
		for part: Node in node.get_children():
			if part is MeshInstance3D: (part as MeshInstance3D).material_override = _hose_look if part.name == "Hose" else _steam_look

## How much louder the marsh's far hiss and rumble (services/sound_cues.gd
## CALLS "marsh_hiss") sound on each stage, so they build with the pipes.
const CALL_LIFT := {"where-the-stream-went": 0.0, "catch-the-pipsport": 4.0, "carry-it-home": 8.0}

## dB the soundscape adds to this world's calls (Soundscape._on_call_due).
var call_lift_db: float:
	get: return float(CALL_LIFT.get(_dressing_stage_id(), 0.0))
