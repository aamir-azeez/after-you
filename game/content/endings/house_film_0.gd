extends RefCounted
## Staging for a talk in the house.
const DATA := {
	"film": true,
	"origin": "house_chair",
	"cast": {"fallback": "friend"},
	"perch": {"carrier": "sit"},
	"steps": [
		{"do": "move", "who": "carrier", "to": [0, 0.32, 0.016], "time": 0.05, "carried": true},
		{"do": "face", "who": "carrier", "toward": [1, 0, 6]},
		{"do": "pose", "who": "carrier", "rest": "sit", "for": 9},
		{"do": "wait", "time": 0.3},
	],
}
