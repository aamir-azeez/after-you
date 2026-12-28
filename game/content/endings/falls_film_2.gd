extends RefCounted
## A short film (services/ending_scene.gd). Points are the level's own metres.

## Where the pip stands, where the otter comes from and to, and the way she holds a thing out (her feet the origin, z ahead).
const PIP := [15.3, 0.0, 3.6]
const OTTER := [17.0, 0.0, 4.3]
const NEAR := [16.6, 0.0, 3.55]
const HELD := [0.0, 0.18, 0.32]
const OUT := [0.0, 0.16, 0.43]
## Low in front of the pip, clear of its face. It steps up to where the thing lies from then on and sets it down before it.
const MINE := [0.0, 0.24, 0.5]
const STEPS_TO := [15.55, 0.0, 3.94]
const DOWN := [15.84, 0.0, 4.34]
## What was round it, on the floor where he stood.
const PAPER := {"shape": "box", "size": [0.12, 0.024, 0.09], "color": "d9b98a", "at": [17.28, 0.0, 4.62]}
const PAPER_RED := {"shape": "box", "size": [0.1, 0.022, 0.03], "color": "d9654f", "at": [17.12, 0.0, 4.72], "rot": [0, 35, 0]}

## Heads, for the view.
const OVER_PIP := [15.3, 1.3, 3.6]
const OVER_OTTER := [16.6, 1.1, 3.55]
## They look at each other a little to our side, so both faces show.
const PIP_LOOKS := [16.2, 0.0, 4.2]
const OTTER_LOOKS := [15.7, 0.0, 4.15]

const DATA := {
	"film": true,
	"origin": "level",
	"cast": {"fallback": "live"},
	"props": {
		"otter": {"shape": "placed", "talker": "otter", "stays": true},
		"book": {"shape": "item", "style": "pipsport", "at": OTTER, "rot": [0, 0, 0]},
		"bit_1": PAPER, "bit_2": {"shape": "box", "size": [0.09, 0.024, 0.11], "color": "d9b98a", "at": [17.42, 0.0, 4.42], "rot": [0, 50, 0]}, "bit_3": PAPER_RED,
	},
	"touches": [["otter", "book"]],
	"steps": [
		{"do": "actor", "id": "otter", "parts": {"Parcel": false}, "together": true},
		{"do": "prop", "id": "book", "follow": "otter", "hold": HELD},
		{"do": "camera", "tilt": 8, "orbit": -22, "frame": [PIP, OTTER, OVER_PIP, OVER_OTTER], "margin": 0.35, "time": 0.9},
		{"do": "walk", "who": "carrier", "to": PIP},
		{"do": "face", "who": "carrier", "toward": PIP_LOOKS},
		{"do": "actor", "id": "otter", "to": NEAR, "gait": "walk", "speed": 0.55, "steps": "stone", "toward": OTTER_LOOKS},
		{"do": "wait", "time": 0.3},
		{"do": "actor", "id": "otter", "clip": "give", "for": 3.2, "together": true},
		{"do": "wait", "time": 0.35},
		{"do": "prop", "id": "book", "follow": "otter", "hold": OUT, "time": 0.6},
		{"do": "wait", "time": 1.3},
		{"do": "sound", "cue": "ui_letter_slide"},
		{"do": "prop", "id": "book", "follow": "carrier", "hold": MINE, "time": 1.1, "arc": 0.06},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "carrier", "face": "wow", "for": 1.2},
		{"do": "wait", "time": 1.2},
		{"do": "hurrah", "who": "carrier", "for": 1.6},
		{"do": "wait", "time": 1.8},
		{"do": "walk", "who": "carrier", "to": STEPS_TO, "speed": 1.0},
		{"do": "face", "who": "carrier", "toward": DOWN},
		{"do": "wait", "time": 0.35},
		{"do": "prop", "id": "book", "to": DOWN, "turn": -36, "time": 0.7},
		{"do": "wait", "time": 1.1},
		{"do": "walk", "who": "carrier", "to": "home"},
	],
}
