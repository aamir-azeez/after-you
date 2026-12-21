extends RefCounted
## The 2D sticker pip's shapes and anchor points, in canvas units (the canvas is
## CANVAS units wide and tall; a sticker is drawn at any px-per-unit from them).
## The proportions are the owner's pick (dialog board f-drawn-b4 take 7, measured
## from the in-game pip): a wide rounded head, a smaller torso tucked under the
## chin, no arms and no feet.
##
## Anchors are where item art attaches. Art is authored with its origin on the
## anchor; "scale" sizes it to the head there (art for the forehead is drawn for
## a head 150 units to each side, the forehead anchor scales it to this head). Every
## item attaches through the same anchors, so art lines up the same for every pip.
const CANVAS := Vector2(800, 780)

## Shapes: a superellipse block with rounded corners (w, h; corner radii rx*, ry* at the top and bottom; n the
## corner's squareness; taper and bulge change the width down the shape).
const HEAD := {"w": 410.0, "h": 315.0, "rxt": 150.0, "ryt": 120.0, "rxb": 165.0, "ryb": 125.0, "n": 2.6, "taper": 0.0, "bulge": 0.0}
const TORSO := {"w": 268.0, "h": 160.0, "rxt": 95.0, "ryt": 70.0, "rxb": 105.0, "ryb": 90.0, "n": 2.1, "taper": 0.04, "bulge": 0.03}
## How far the torso's top tucks up under the chin.
const TUCK := 34.0

const HEAD_TOP := Vector2(400, 250)
const TORSO_TOP := Vector2(400, 250 + 315 - 34)
## The eyes: the line they sit on, their height and half spacing (the owner's pip: 53% down the head, .31 and .22 of its width).
const EYE_Y := 250 + 315 * 0.53
const EYE_HEIGHT := 410 * 0.31
const EYE_SPACING := 410 * 0.22

## name: {"at": canvas position, "scale": art units to canvas units}
const ANCHORS := {
	"head_top": {"at": Vector2(400, 250), "scale": 1.0},
	"forehead": {"at": Vector2(400, 306), "scale": 1.358},
	"face": {"at": Vector2(400, 250 + 315 * 0.53), "scale": 1.0},
	"eye_l": {"at": Vector2(400 - 410 * 0.22, 250 + 315 * 0.53), "scale": 1.0},
	"eye_r": {"at": Vector2(400 + 410 * 0.22, 250 + 315 * 0.53), "scale": 1.0},
	"neck": {"at": Vector2(400, 548), "scale": 1.0},
	"torso_top": {"at": Vector2(400, 250 + 315 - 34), "scale": 1.0},
	"torso": {"at": Vector2(400, 611), "scale": 1.0},
	"back": {"at": Vector2(400, 611), "scale": 1.0},
	"leaf": {"at": Vector2(330, 262), "scale": 1.0},
}

static func anchor(name: String) -> Dictionary:
	return ANCHORS.get(name, {})

## Half the shape's width `y` units down it.
static func half_width(spec: Dictionary, y: float) -> float:
	var w: float = spec.w
	var h: float = spec.h
	var n: float = spec.n
	var yc := clampf(y, 0.0, h)
	var half := w / 2.0 * (1.0 + float(spec.taper) * yc / h) * (1.0 + float(spec.bulge) * sin(PI * yc / h))
	if yc < float(spec.ryt):
		var t := (float(spec.ryt) - yc) / float(spec.ryt)
		half -= float(spec.rxt) * (1.0 - pow(1.0 - pow(t, n), 1.0 / n))
	elif yc > h - float(spec.ryb):
		var t2 := (yc - (h - float(spec.ryb))) / float(spec.ryb)
		half -= float(spec.rxb) * (1.0 - pow(1.0 - pow(t2, n), 1.0 / n))
	return half

static var _paths := {}

## The shape's outline as an SVG path in its own units: x centred on 0, y from 0 at its top.
static func path(spec: Dictionary, shift: Vector2 = Vector2.ZERO) -> String:
	var key := "%d|%s" % [spec.hash(), str(shift)]
	if _paths.has(key): return _paths[key]
	var h: float = spec.h
	var steps := 90
	var ys: Array[float] = []
	for i in steps + 1: ys.append(h * (1.0 - cos(PI * i / steps)) / 2.0)
	var parts := PackedStringArray()
	for y in ys: parts.append("%.1f,%.1f" % [half_width(spec, y) + shift.x, y + shift.y])
	for i in range(ys.size() - 1, -1, -1): parts.append("%.1f,%.1f" % [-half_width(spec, ys[i]) + shift.x, ys[i] + shift.y])
	var d := "M" + " L".join(parts) + "Z"
	_paths[key] = d
	return d

## The head's outline in canvas units.
static func head_path() -> String:
	return path(HEAD, HEAD_TOP)

## The torso's outline in canvas units.
static func torso_path() -> String:
	return path(TORSO, TORSO_TOP)
