extends RefCounted
## A House for Two, version 2, at golden hour: version 1's look
## (content/dressing/house.gd) with the rooms spread out
## (core/cooperative/a_house_for_two_v2_catalog.gd SHIFT): the workshop, loft
## and hall moved 128 cm east and the sunroom 256, so the props that stand in
## them moved with them. Version 1 keeps house.gd.

const V1 = preload("res://content/dressing/house.gd")

const DATA := {
	"look": V1.DATA.look,
	"tag": V1.DATA.tag,
	"barrier": V1.DATA.barrier,
	"stairs": V1.DATA.stairs,
	"bridges": V1.DATA.bridges,
	"cables": V1.DATA.cables,
	"lever": V1.DATA.lever,
	"selector": V1.DATA.selector,
	"pad": V1.DATA.pad,
	"goal": V1.DATA.goal,
	"lift": V1.DATA.lift,
	"deck": V1.DATA.deck,
	"raft": V1.DATA.raft,
	"ladder": V1.DATA.ladder,
	"fog": V1.DATA.fog,
	"spillway": V1.DATA.spillway,
	"carried_item": V1.DATA.carried_item,
	"current": V1.DATA.current,
	"pulley": V1.DATA.pulley,
	"seabed": V1.DATA.seabed,
	"item_spot": V1.DATA.item_spot,
	"swing": V1.DATA.swing,
	"link": V1.DATA.link,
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
