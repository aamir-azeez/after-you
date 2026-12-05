extends SceneTree
## core/solid_footprint.gd: a solid entity keeps pips out of its footprint and
## lets them reach it from its edge; an entity without one stays a plain spot.
const Solid = preload("res://core/solid_footprint.gd")
const Nooks = preload("res://core/journey/sleeping_lighthouse_v3_nooks.gd")
const Lighthouse = preload("res://core/journey/sleeping_lighthouse_v3_catalog.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const Props = preload("res://presentation/kit/props.gd")
const BODY := 12
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	var plain := {"id": "seed-pedestal", "position_cm": [230, -90], "radius_cm": 36}
	var solid := plain.duplicate(true)
	solid["solid"] = {"radius_cm": 28, "reach_cm": 20}
	_check(Solid.of(plain).is_empty() and Solid.of({"solid": "yes"}).is_empty(), "An entity without a solid footprint has none")
	_check(not Solid.blocked([plain], Vector2i(230, -90), BODY), "A plain spot never blocks, even at its centre")
	_check(Solid.within_reach(plain, Vector2i(230 + 36, -90), BODY) and not Solid.within_reach(plain, Vector2i(230 + 37, -90), BODY), "A plain spot is reached inside its own radius only")
	_check(Solid.blocked([plain, solid], Vector2i(230, -90), BODY), "A solid footprint blocks its centre")
	_check(Solid.blocked([solid], Vector2i(230 + 39, -90), BODY) and not Solid.blocked([solid], Vector2i(230 + 40, -90), BODY), "A pip's centre keeps its own body radius off the footprint's edge")
	_check(Solid.within_reach(solid, Vector2i(230, -90 - 60), BODY) and not Solid.within_reach(solid, Vector2i(230, -90 - 61), BODY), "A solid entity is reached from within reach_cm of its edge, from any side")
	_check(Solid.within_reach(solid, Vector2i(230 + 40, -90), BODY), "The closest a pip can stand reaches the solid entity")
	_check(Solid.blocks_step([solid], Vector2i(230 + 50, -90), Vector2i(230 + 38, -90), BODY) and Solid.blocks_step([solid], Vector2i(230 + 20, -90), Vector2i(230 + 12, -90), BODY), "A step into a footprint, or deeper in, is blocked")
	_check(not Solid.blocks_step([solid], Vector2i(230 + 12, -90), Vector2i(230 + 20, -90), BODY) and not Solid.blocks_step([plain], Vector2i(230, -90), Vector2i(231, -90), BODY), "A pip left inside a footprint may step out of it")
	_scenery()
	print("SOLID FOOTPRINT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Solid scenery: a dressing prop's "solid" circles become the stage's entities, and the Lighthouse's
## big props are solid exactly where the dressing lays them on each stage (none dropped, none extra).
func _scenery() -> void:
	var made := Solid.scenery([{"kind": "boat", "at": [100, 50], "surface": "tower", "solid": [[-10, 0, 30], [10, 5, 20]]}, {"kind": "shells", "at": [0, 0], "surface": "tower"}])
	_check(made.size() == 2 and made[0].position_cm == [90, 50] and made[1].position_cm == [110, 55] and made[1].radius_cm == 20, "A prop's solid circles become entities about its spot, and a prop without one gives none")
	_check(Solid.blocked(made, Vector2i(90 + 41, 50), BODY) and not Solid.blocked(made, Vector2i(90 + 42, 50 - 40), BODY) and Solid.of(made[0]) == {"radius_cm": 30, "reach_cm": 0}, "Scenery keeps a pip's centre off its circle by the body radius")
	var level := Lighthouse.definition()
	var key := "sleeping-lighthouse@3"
	for stage: Dictionary in level.stages:
		var laid: Array = Props.expand(Dressing.stage_props(Dressing.for_key(key), str(stage.id))).filter(func(spec: Dictionary) -> bool: return spec.get("solid") is Array)
		var wanted: Array = (Nooks.EVERY + Nooks.extra(str(stage.id))).filter(func(spec: Dictionary) -> bool: return spec.get("solid") is Array)
		_check(stage.scenery == Nooks.scenery(str(stage.id)) and stage.scenery.size() >= wanted.size(), "%s: the definition's scenery is the nooks list" % stage.id)
		# The placer may settle a prop a few cm; none may be dropped or added, or a pip would walk round nothing.
		_check(laid.size() == wanted.size(), "%s: the dressing lays every solid nook prop (%d of %d)" % [stage.id, laid.size(), wanted.size()])
		for spec: Dictionary in wanted:
			var found := laid.any(func(item: Dictionary) -> bool: return item.kind == spec.kind and item.surface == spec.surface and Vector2(item.at[0], item.at[1]).distance_to(Vector2(spec.at[0], spec.at[1])) <= 4.0)
			_check(found, "%s: the %s at %s is laid within 4 cm" % [stage.id, spec.kind, spec.at])
