extends RefCounted
## A short film of Sleeping Lighthouse (services/ending_scene.gd): the level's opening. Points are metres from the keep's foot (the dressing's "lighthouse_foot" anchor).
const DUSK := "0c1636"

const DATA := {
	"film": true,
	"origin": "lighthouse_foot",
	"cast": {"fallback": "p0"},
	"touches": [["elder", "story_bit"]],
	"steps": [
		{"do": "camera", "at": [0.0, 2.1, 0.2], "size": 5.6, "time": 0.0},
		{"do": "tint", "color": DUSK, "alpha": 0.42, "time": 0.0},
		{"do": "wait", "time": 3.2},
		{"do": "tint", "color": DUSK, "alpha": 0.0, "time": 0.2},
	],
}
