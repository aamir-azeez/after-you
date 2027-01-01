extends "res://tests/chapter_world_suite.gd"
## fog-marsh@1 played through its solo scene and world; see chapter_world_suite.gd.
const Witness = preload("res://tests/fog_marsh_witness.gd")
const FogCover = preload("res://presentation/kit/fog_cover.gd")

## What may draw over the fog, by node name in its path: the cover itself, and what tells the
## players something (tags, bubbles, signs, the trail of steps, the link glows and beads, which the marsh link look
## draws over the cover so their rings keep their colour; where the fog has opened anyway), and
## the island's keepsake, whose own mist (presentation/keepsakes/fog_marsh.gd) is the fog's look.
const OVER_FOG := ["FogCover", "PairTags", "LabelBubble", "HandsSign", "FootprintTrail", "ControlLinks", "IslandKeepsake"]

## The fog lies over everything else of the marsh (FogCover.lies_over): its scenery, the pipes and
## oddities, and every shadow, as over the piers.
func _turn_played(screen: Node, _stage: Dictionary, _role: String) -> void:
	var over: Array[String] = []
	for node: Node in screen.world.find_children("*", "GeometryInstance3D", true, false):
		var path := str(screen.world.get_path_to(node))
		if OVER_FOG.any(func(name: String) -> bool: return path.contains(name)): continue
		var thing := node as GeometryInstance3D
		var looks: Array[Material] = [thing.material_override]
		if thing is MeshInstance3D and (thing as MeshInstance3D).mesh != null:
			for index in range((thing as MeshInstance3D).mesh.get_surface_count()): looks.append((thing as MeshInstance3D).get_active_material(index))
		for look: Material in looks:
			if look != null and not FogCover.lies_over(look) and not path in over: over.append(path)
	_check(over.is_empty(), "The fog lies over every mesh and shadow of the marsh: %s" % [over])
	var world: Node3D = screen.world
	_check(world._goal_piece.is_lit() == world._goal_spot.has("goal"), "The fog is open round the goal on the very present that lights it")
