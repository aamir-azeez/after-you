extends RefCounted
## Staging for a talk by the post.
const DATA := {
	"film": true,
	"origin": "rolling_post",
	"cast": {"fallback": "friend"},
	"perch": {"carrier": "sit"},
	"steps": [
		{"do": "move", "who": "carrier", "to": [0, 0.56, 0.02], "time": 0.05, "carried": true},
		{"do": "face", "who": "carrier", "toward": [1, 0, 6]},
		{"do": "pose", "who": "carrier", "rest": "sit", "for": 9},
		{"do": "wait", "time": 0.3},
	],
}
