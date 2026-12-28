extends RefCounted
## A short film of The Falls (services/ending_scene.gd). Points are
## the level's own metres.

const PAST := [16.7, 1.2, -2.1]
const TURN := [19.6, 1.2, -1.9]
const LADDER_TOP := [20.21, 1.2, -0.78]
const LADDER_OVER := [20.21, 1.2, -0.64]
const LADDER_FOOT := [20.21, 0.0, 0.72]
const ISLE := [19.5, 0.0, 2.2]
## The spot on the island and the way it stands there from then on, face to the wall (content/story/the_falls.gd).
const STOP := [17.0, 0.0, 4.3]
const WALL := [17.0, 0.0, -0.1]
const RUN := 2.3
const DOWN := 1.7
## How long each of those takes.
const ALONG := (1.7 + 2.91 + 1.28) / RUN
const CLIMB := (0.14 + 1.81) / DOWN
const OVER := (1.64 + 3.27) / RUN

const DATA := {
	"film": true,
	"origin": "level",
	"cast": {"fallback": "p0"},
	"props": {"otter": {"shape": "placed", "talker": "otter", "stays": true}},
	# On the ladder, and over the edge it hangs from.
	"touches": [["otter", "~/wood"], ["otter", "~/wood_light"], ["otter", "Deck_ledge/ledgeFloor"], ["otter", "Deck_ledge/~"]],
	"steps": [
		{"do": "camera", "at": [15.7, 1.6, -2.7], "size": 3.4, "time": 0.7},
		{"do": "wait", "time": 0.8},
		{"do": "actor", "id": "otter", "path": [PAST, TURN, LADDER_TOP], "gait": "run", "speed": RUN, "steps": "stone", "together": true},
		{"do": "camera", "at": [20.0, 1.3, -0.9], "size": 3.4, "time": ALONG, "ease": "linear"},
		{"do": "wait", "time": ALONG},
		{"do": "actor", "id": "otter", "path": [LADDER_OVER, LADDER_FOOT], "gait": "climb", "speed": DOWN, "steps": "wood", "together": true},
		{"do": "camera", "at": [19.9, 0.7, 1.0], "size": 3.4, "time": CLIMB, "ease": "linear"},
		{"do": "wait", "time": CLIMB},
		{"do": "actor", "id": "otter", "path": [ISLE, STOP], "gait": "run", "speed": RUN, "steps": "stone", "together": true},
		{"do": "camera", "at": [17.0, 0.6, 4.1], "size": 3.0, "time": OVER, "ease": "out"},
		{"do": "wait", "time": OVER},
		{"do": "actor", "id": "otter", "toward": WALL, "clip": "tail_hug", "for": 1.2},
		{"do": "wait", "time": 1.2},
		{"do": "face", "who": "other", "toward": STOP},
		{"do": "camera", "who": "other", "size": 3.0, "time": 0.8},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "other", "face": "yay", "for": 4.6, "hop": 0.45, "wobble": {"amp": 0.3, "rate": 2.2, "for": 4.2}},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "other", "hop": 0.45},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "other", "hop": 0.45},
		{"do": "actor", "id": "otter", "toward": WALL, "clip": "shake_head", "for": 2.6, "together": true},
		{"do": "camera", "at": [17.0, 0.6, 4.1], "size": 2.6, "time": 0.8},
		{"do": "wait", "time": 2.4},
	],
}
