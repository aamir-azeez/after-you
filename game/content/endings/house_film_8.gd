extends RefCounted
## A small prop move on the table.
const DATA := {
	"film": true,
	"origin": "house_model",
	"cast": {"fallback": "p0"},
	"props": {"ball": {"shape": "placed", "node": "ModelBall", "stays": "talk"}},
	"steps": [
		{"do": "camera", "at": [-0.1, 0.5, 0.15], "size": 0.75, "time": 0.9},
		{"do": "wait", "time": 1.0},
		# Off the top step and down one at a time, then round the front and in under the top one, where it comes to rest.
		{"do": "prop", "id": "ball", "to": [0.016, 0, 0], "tilt": [0, -19], "time": 0.4, "ease": "in"},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "ball", "to": [0.085, -0.05, 0], "arc": 0.035, "tilt": [0, -97], "time": 0.26, "ease": "linear"},
		{"do": "wait", "time": 0.26},
		{"do": "prop", "id": "ball", "to": [0.153, -0.101, 0], "arc": 0.035, "tilt": [0, -175], "time": 0.26, "ease": "linear"},
		{"do": "wait", "time": 0.26},
		{"do": "prop", "id": "ball", "to": [0.222, -0.151, 0], "arc": 0.035, "tilt": [0, -254], "time": 0.26, "ease": "linear"},
		{"do": "wait", "time": 0.26},
		{"do": "prop", "id": "ball", "to": [0.25, -0.151, 0.13], "tilt": [0, -316], "time": 0.45, "ease": "linear"},
		{"do": "wait", "time": 0.45},
		{"do": "prop", "id": "ball", "to": [0.02, -0.151, 0.13], "tilt": [0, -54], "time": 0.55, "ease": "linear"},
		{"do": "wait", "time": 0.55},
		{"do": "prop", "id": "ball", "to": [0.005, -0.151, 0], "tilt": [0, 0], "time": 0.45, "ease": "out"},
		{"do": "wait", "time": 1.5},
	],
}
