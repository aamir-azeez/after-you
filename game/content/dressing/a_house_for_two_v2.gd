extends RefCounted
## A House for Two at golden hour: wooden stairs and corridor floors, rugs,
## shelves and pictures on the back walls, and plants hanging in the sunroom.
## Wall pieces hang above head height against each room's back wall. The rooms
## are spread out (core/cooperative/a_house_for_two_v2_catalog.gd SHIFT): the
## workshop, loft and hall sit 128 cm east and the sunroom 256, and the props
## that stand in them moved with them.

const DATA := {
	"look": "golden",
	"tag": "painted_tile",
	"barrier": "rope",
	"stairs": "timber",
	# Stone and iron posts where the links meet a doorway (kit/control_links.gd LOOKS).
	"link": "stone",
	"bridges": "timber",
	"cables": "floor",
	# Plain pieces (content/dressing/piece_styles.gd).
	"lever": "plain",
	"selector": "plain",
	"pad": "board",
	"goal": "bell",
	"lift": "plain",
	"deck": "plank",
	"bridge_sound": "rope",
	"raft": "logs",
	"ladder": "rope",
	"fog": "mist",
	"spillway": "trickle",
	"carried_item": "parcel",
	"current": "ripples",
	"pulley": "little_roof",
	"seabed": "sand",
	"item_spot": "none",
	"swing": "crane_bucket",
	"props": {"*": [
		{"kind": "rug", "at": [-520, 0], "surface": "foyer", "width": 80, "depth": 60, "color": "b5654a"},
		{"kind": "shelf", "at": [-520, -240], "surface": "foyer", "y": 120, "wall": true},
		{"kind": "frame", "at": [-300, -248], "surface": "foyer", "y": 125, "wall": true, "color": "e3c27a"},
		{"kind": "rug", "at": [68, -170], "surface": "workshop", "width": 90, "depth": 50, "color": "8f6d4d"},
		{"kind": "shelf", "at": [38, -240], "surface": "workshop", "y": 118, "wall": true, "size": 0.8},
		{"kind": "frame", "at": [578, -248], "surface": "loft", "y": 120, "wall": true, "color": "9cbf7e"},
		{"kind": "shelf", "at": [783, -240], "surface": "loft", "y": 118, "wall": true, "size": 0.7},
		{"kind": "rug", "at": [578, -170], "surface": "lower-hall", "width": 90, "depth": 60, "color": "c98f6a"},
		{"kind": "frame", "at": [768, -248], "surface": "lower-hall", "y": 115, "wall": true, "color": "e9a3a0"},
		{"kind": "rug", "at": [1156, -120], "surface": "sunroom", "width": 120, "depth": 60, "color": "a5845f"},
		{"kind": "basket", "at": [1106, -236], "surface": "sunroom", "y": 140, "wall": true},
		{"kind": "basket", "at": [1316, -236], "surface": "sunroom", "y": 140, "wall": true},
	]},
}
