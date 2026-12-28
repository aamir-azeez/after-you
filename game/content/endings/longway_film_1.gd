extends RefCounted
## A short film of Long Way Home (services/ending_scene.gd): a picture inside the last talk. It is a set of its own high over the
## level, so nothing of the level is in it.
const UP := 30.0
const NIGHT := "0a0e22"
const WALL := "17152b"
const FRAME := "4a3326"
const GLASS := "ffd27a"
const SHADE := "3a2417"
## The shutters of the level's windows (presentation/house_window.gd).
const SHUTTER := "628c7a"
const SLAT := "e9edd6"
## Two places along x (m).
const BIG := 0.75
const GULP := -0.85

const DATA := {
	"film": true,
	"cast": {"fallback": "me"},
	"props": {
		"night": {"shape": "box", "flat": true, "size": [40.0, 30.0, 0.1], "color": NIGHT, "at": [0, UP, -2.0]},
		"wall": {"shape": "box", "flat": true, "size": [20.0, 4.6, 0.1], "color": WALL, "at": [0, UP, -1.6]},
		"glass": {"shape": "box", "flat": true, "size": [4.2, 2.8, 0.05], "color": GLASS, "at": [0, UP, -1.4]},
		"head": {"shape": "box", "flat": true, "size": [4.6, 0.2, 0.1], "color": FRAME, "at": [0, UP + 1.5, 1.6]},
		"sill": {"shape": "box", "flat": true, "size": [4.9, 0.26, 0.1], "color": FRAME, "at": [0, UP - 1.52, 1.6]},
		"jamb_left": {"shape": "box", "flat": true, "size": [0.2, 3.2, 0.1], "color": FRAME, "at": [-2.2, UP, 1.55]},
		"jamb_right": {"shape": "box", "flat": true, "size": [0.2, 3.2, 0.1], "color": FRAME, "at": [2.2, UP, 1.55]},
		"bar": {"shape": "box", "flat": true, "size": [0.1, 2.9, 0.05], "color": FRAME, "at": [0, UP, 1.5]},
		"shutter_left": {"shape": "box", "flat": true, "size": [1.3, 3.0, 0.08], "color": SHUTTER, "at": [-2.95, UP, 1.5]},
		"shutter_right": {"shape": "box", "flat": true, "size": [1.3, 3.0, 0.08], "color": SHUTTER, "at": [2.95, UP, 1.5]},
		"slat_left_low": {"shape": "box", "flat": true, "size": [1.1, 0.12, 0.08], "color": SLAT, "at": [-2.95, UP - 0.85, 1.6]},
		"slat_left_high": {"shape": "box", "flat": true, "size": [1.1, 0.12, 0.08], "color": SLAT, "at": [-2.95, UP + 0.85, 1.6]},
		"slat_right_low": {"shape": "box", "flat": true, "size": [1.1, 0.12, 0.08], "color": SLAT, "at": [2.95, UP - 0.85, 1.6]},
		"slat_right_high": {"shape": "box", "flat": true, "size": [1.1, 0.12, 0.08], "color": SLAT, "at": [2.95, UP + 0.85, 1.6]},
		"big": {"shape": "shadow", "of": "other", "color": SHADE, "turn": -55, "scale": 2.45, "at": [BIG, UP - 1.45, -0.2]},
		"mouth": {"shape": "cone", "flat": true, "size": [0.62, 1.15], "color": GLASS, "at": [0.12, UP - 0.08, 0.6], "rot": [0, 0, -90], "scale": 0.01, "shown": false},
		"little": {"shape": "shadow", "of": "carrier", "color": SHADE, "turn": 55, "scale": 0.72, "at": [-1.45, UP - 1.42, 1.3]},
	},
	"steps": [
		{"do": "camera", "at": [0.0, UP, 0.0], "size": 4.3, "tilt": 51.2, "orbit": -16.7, "time": 0.0},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "prop", "id": "mouth", "show": true, "scale": 1.0, "time": 0.55, "ease": "back"},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "big", "to": [GULP, UP - 1.45, -0.2], "time": 0.7, "ease": "in"},
		{"do": "prop", "id": "mouth", "to": [GULP - 0.63, UP - 0.08, 0.6], "time": 0.7, "ease": "in"},
		{"do": "wait", "time": 0.75},
		{"do": "prop", "id": "mouth", "scale": 0.01, "time": 0.14},
		{"do": "prop", "id": "little", "show": false},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "shake", "amount": 0.3, "for": 0.3},
		{"do": "wait", "time": 0.16},
		{"do": "prop", "id": "mouth", "show": false},
		{"do": "prop", "id": "big", "squash": 0.93, "time": 0.2},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "big", "squash": 1.04, "time": 0.2},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "big", "squash": 1.0, "time": 0.2},
		{"do": "wait", "time": 0.8},
	],
}
