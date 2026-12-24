extends RefCounted
## Pip School's water (presentation/kit/water_bodies.gd): one still, clear pond
## round every bank and out to the far shore, where the school waits on its
## hill (content/dressing/pip_school.gd). Nothing in the level moves it.
## Visual only. Plan positions in cm, heights in metres.

const DATA := {
	"seabed": -0.95,
	"rate": 0.8,
	"wall_top": 0.0,
	"inset": 3,
	"bounds": [-2600, -2600, 6200, 1700],
	"bodies": [
		{"id": "pond", "node": "PondWater", "selector": "", "rest": "still",
			"rects": [[-2600, -2600, 6200, 1700]],
			"levels": {"still": -0.34}, "color": Color(0.42, 0.68, 0.70, 0.80)},
	],
	"marks": {"still": Color("6f8f7a")},
	"stone": Color("a99a7d"),
	"coping": Color("d8ccae"),
	"pit_floor": Color("8f8767"),
	"plinth": Color("a59a7c"),
	"fender": Color("7a6248"),
	"piers": [],
}
