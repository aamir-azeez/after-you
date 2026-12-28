extends RefCounted
## A short film (services/ending_scene.gd). Points are the level's own metres.

const HELD := [16.78, 0.26, 4.46]
const OTTER := [17.0, 0.0, 4.3]
const PAPER := {"shape": "box", "size": [0.11, 0.012, 0.09], "color": "d9b98a", "at": HELD, "shown": false}
const PAPER_RED := {"shape": "box", "size": [0.09, 0.012, 0.03], "color": "d9654f", "at": HELD, "shown": false}
const DROP := {"shape": "sphere", "size": [0.014, 0.034], "color": "a9d8e6", "at": [16.86, 0.36, 4.5], "shown": false}
const DROP_BY := {"shape": "sphere", "size": [0.014, 0.034], "color": "a9d8e6", "at": [17.12, 0.34, 4.48], "shown": false}

const DATA := {
	"film": true,
	"origin": "level",
	"cast": {"fallback": "live"},
	"props": {
		"otter": {"shape": "placed", "talker": "otter", "stays": true},
		"book": {"shape": "item", "style": "pipsport", "at": HELD, "rot": [0, -35, 0], "shown": false},
		"bit_1": PAPER, "bit_2": PAPER, "bit_3": PAPER, "bit_4": PAPER, "bit_5": PAPER_RED, "bit_6": PAPER_RED,
		"drop_1": DROP, "drop_2": DROP_BY, "drop_3": DROP, "drop_4": DROP_BY,
	},
	"steps": [
		{"do": "camera", "frame": ["carrier", OTTER], "margin": 0.85, "time": 0.9},
		{"do": "face", "who": "carrier", "toward": OTTER},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "otter", "act": "give", "for": 2.4},
		{"do": "wait", "time": 0.9},
		{"do": "sound", "cue": "ui_letter_unfold"},
		{"do": "prop", "id": "bit_1", "show": true}, {"do": "prop", "id": "bit_2", "show": true}, {"do": "prop", "id": "bit_3", "show": true},
		{"do": "prop", "id": "bit_4", "show": true}, {"do": "prop", "id": "bit_5", "show": true}, {"do": "prop", "id": "bit_6", "show": true},
		{"do": "prop", "id": "book", "show": true},
		{"do": "actor", "id": "otter", "parts": {"Parcel": false}, "together": true},
		{"do": "prop", "id": "bit_1", "to": [16.3, 0.02, 4.3], "time": 0.9, "arc": 0.45, "spin": 420},
		{"do": "prop", "id": "bit_2", "to": [16.55, 0.02, 4.95], "time": 1.0, "arc": 0.55, "spin": -360},
		{"do": "prop", "id": "bit_3", "to": [17.15, 0.02, 4.9], "time": 0.95, "arc": 0.5, "spin": 300},
		{"do": "prop", "id": "bit_4", "to": [16.6, 0.02, 3.95], "time": 1.05, "arc": 0.6, "spin": -420},
		{"do": "prop", "id": "bit_5", "to": [16.2, 0.02, 4.75], "time": 1.1, "arc": 0.6, "spin": 500},
		{"do": "prop", "id": "bit_6", "to": [16.95, 0.02, 5.05], "time": 1.0, "arc": 0.5, "spin": -460},
		{"do": "wait", "time": 0.5},
		{"do": "prop", "id": "drop_1", "show": true}, {"do": "prop", "id": "drop_1", "to": [16.86, 0.0, 4.5], "time": 0.3, "ease": "in"},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "drip"}, {"do": "prop", "id": "drop_1", "show": false},
		{"do": "prop", "id": "drop_2", "show": true}, {"do": "prop", "id": "drop_2", "to": [17.12, 0.0, 4.48], "time": 0.3, "ease": "in"},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "drip"}, {"do": "prop", "id": "drop_2", "show": false},
		{"do": "wait", "time": 0.2},
		{"do": "prop", "id": "book", "follow": "carrier", "time": 1.5, "arc": 0.12},
		{"do": "sound", "cue": "ui_letter_slide"},
		{"do": "pose", "who": "carrier", "face": "wow", "for": 2.0},
		{"do": "wait", "time": 1.9},
		{"do": "hurrah", "who": "carrier", "item": "book", "for": 1.6},
		{"do": "prop", "id": "bit_1", "alpha": 0.0, "time": 0.8}, {"do": "prop", "id": "bit_2", "alpha": 0.0, "time": 0.9},
		{"do": "prop", "id": "bit_3", "alpha": 0.0, "time": 1.0}, {"do": "prop", "id": "bit_4", "alpha": 0.0, "time": 0.8},
		{"do": "prop", "id": "bit_5", "alpha": 0.0, "time": 1.0}, {"do": "prop", "id": "bit_6", "alpha": 0.0, "time": 0.9},
		{"do": "actor", "id": "otter", "clip": "belly_pat", "for": 2.4},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "drop_3", "show": true}, {"do": "prop", "id": "drop_3", "to": [16.86, 0.0, 4.5], "time": 0.3, "ease": "in"},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "drip"}, {"do": "prop", "id": "drop_3", "show": false},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "drop_4", "show": true}, {"do": "prop", "id": "drop_4", "to": [17.12, 0.0, 4.48], "time": 0.3, "ease": "in"},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "drip"}, {"do": "prop", "id": "drop_4", "show": false},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "book", "follow": ""},
		{"do": "prop", "id": "book", "to": [15.84, 0.0, 4.34], "time": 1.0},
		{"do": "actor", "id": "otter", "clip": "paws_up", "for": 2.2},
		{"do": "wait", "time": 1.8},
	],
}
