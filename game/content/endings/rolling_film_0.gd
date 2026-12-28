extends RefCounted
## Staging for a talk by the post.
const DATA := {
	"film": true,
	"origin": "rolling_post",
	"cast": {"fallback": "friend"},
	"perch": {"carrier": "sit"},
	"props": {"post": {"shape": "placed", "node": "GatePost"}},
	"steps": [
		{"do": "pose", "who": "carrier", "rest": "sit", "on": "post"},
		{"do": "wait", "time": 0.3},
	],
}
