extends RefCounted
## Home's two islands, 3 m apart like every Home island (home_isles.gd GAP): where the bridge, plate, landing ring, garden and both
## pips stand when Main builds the Home world (presentation/island_world.gd
## load_level), and the world's opening look (present): the gold pip holds the
## seed by the plate and the teal pip waits unseen. The bridge is a rope bridge
## (keepsakes/home_bridges.gd).
## Coordinates are integer centimetres.
const LEVEL := {
	"id": "home", "index": 0,
	"starts": {"a": [-480, 100], "b": [-290, -120]},
	"plate": [-380, 0], "landing": [380, 0], "goal": [520, 120],
	"bounds": [-610, -290, 610, 290], "gap": [-150, 150],
	"bridge": {"z": 0, "width": 120},
}

static func opening() -> Dictionary:
	var a: Array = LEVEL.starts.a
	var b: Array = LEVEL.starts.b
	return {
		"role": "a", "complete": false,
		"players": {
			"a": {"x": a[0], "z": a[1], "height": 0, "holding": true, "ghost": false},
			"b": {"x": b[0], "z": b[1], "height": 0, "holding": false, "ghost": false},
		},
		"seed": {"x": a[0], "z": a[1], "height": 75, "status": "held_a"},
		"plate_active": false, "bridge_open": false, "gate_open": true, "lift_height": 0, "lift_ready": true,
	}
