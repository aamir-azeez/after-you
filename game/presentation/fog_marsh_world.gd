extends "res://presentation/water_world.gd"
## Fog Marsh's world: the water world (presentation/water_world.gd) with the
## chapter's water and dressing; its scenery is data (content/water/fog_marsh.gd,
## content/dressing/fog_marsh.gd). Everything here is presentation; movement and gates
## come from the snapshot.
const HoseRun = preload("res://presentation/kit/hose_run.gd")
const PipeOddity = preload("res://presentation/kit/pipe_oddity.gd")
## This world's own copies of the hint pipes' looks, which its clock and the stage's gain move.
var _hose_look: ShaderMaterial
var _steam_look: ShaderMaterial
var _fx_look: ShaderMaterial
## The oddities' moving parts (kit/pipe_oddity.gd), posed on the same clock.
var _movers: Array[Node3D] = []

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
	_fx_look.set_shader_parameter(&"clock", clock)
	for mover: Node3D in _movers: PipeOddity.pose(mover, clock)

## The stages in order, the hint pipes' gain on each (they glow, pulse and steam
## more as the pips get on) and how much louder the far hiss sounds.
const STAGES := ["where-the-stream-went", "catch-the-pipsport", "carry-it-home"]
const GAIN := [0.55, 0.78, 1.0]

## Whether a hint pipe or oddity shows on stage `number`: a run from its stage on, an
## oddity or a control's link run on its own stage only.
static func _shows(spec: Dictionary, kind: String, number: int) -> bool:
	var first := int(spec.get("stage", 1))
	return first == number if kind == "pipe_oddity" or bool(spec.get("link", false)) else first <= number

## A pipe or oddity of a later stage is hidden as it is built, so the water's foam
## (which marks the feet of what shows) never rings the feet of what is not there yet.
func _dressed_prop(prop: Node3D) -> void:
	super._dressed_prop(prop)
	var kind: String = prop.get_meta("dressing_kind", "")
	if kind != "hose_run" and kind != "pipe_oddity": return
	prop.visible = _shows(prop.get_meta("dressing_spec") as Dictionary, kind, maxi(STAGES.find(_dressing_stage_id()), 0) + 1)

## Shows the hint pipes this stage has reached (their "stage" is the first one
## that shows them) at this stage's strength. The same after a staged or a direct build.
func show_stage(stage: Dictionary) -> void:
	await super.show_stage(stage)
	var number := maxi(STAGES.find(displayed_stage_id), 0) + 1
	_hose_look = HoseRun.look().duplicate()
	# Steam and glow draw where the props' do (under the fog cover), so the fog lies over them too.
	_steam_look = HoseRun.steam_look(_glow_order()).duplicate()
	_fx_look = HoseRun.fx_look(_glow_order()).duplicate()
	for look: ShaderMaterial in [_hose_look, _steam_look, _fx_look]:
		look.set_shader_parameter(&"gain", float(GAIN[number - 1]))
		# The first frame already shows this world's clock (held under Reduce motion), not the shared look's.
		look.set_shader_parameter(&"clock", HoseRun.REST_CLOCK if reduced_motion else time)
	_movers.clear()
	for node: Node in terrain.find_children("*", "Node3D", true, false):
		var kind: String = node.get_meta("dressing_kind", "")
		if kind != "hose_run" and kind != "pipe_oddity": continue
		(node as Node3D).visible = _shows(node.get_meta("dressing_spec") as Dictionary, kind, number)
		for part: Node in node.get_children():
			if part is MeshInstance3D and part.name in [&"Hose", &"Fx", &"Steam"]: (part as MeshInstance3D).material_override = {"Hose": _hose_look, "Fx": _fx_look}.get(part.name, _steam_look)
		if kind == "pipe_oddity" and (node as Node3D).visible: _movers.append_array(PipeOddity.movers(node))
	for mover: Node3D in _movers: PipeOddity.pose(mover, HoseRun.REST_CLOCK if reduced_motion else time)

## How much louder the marsh's far hiss and rumble (services/sound_cues.gd
## CALLS "marsh_hiss") sound on each stage, so they build with the pipes.
const CALL_LIFT := {"where-the-stream-went": 0.0, "catch-the-pipsport": 4.0, "carry-it-home": 8.0}

## dB the soundscape adds to this world's calls (Soundscape._on_call_due).
var call_lift_db: float:
	get: return float(CALL_LIFT.get(_dressing_stage_id(), 0.0))
