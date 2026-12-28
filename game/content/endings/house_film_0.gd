extends RefCounted
## Staging for a talk in the house.
const DATA := {
	"film": true,
	"origin": "house_chair",
	"cast": {"fallback": "friend"},
	"perch": {"carrier": "sit"},
	"props": {"chair": {"shape": "placed", "node": "StoryChair"}},
	"steps": [
		{"do": "pose", "who": "carrier", "rest": "sit", "on": "chair"},
		{"do": "wait", "time": 0.3},
	],
}
