extends RefCounted
## The walk of well_film_5 gone on with, faster, and off as the last line is over.
const Before = preload("res://content/endings/well_film_5.gd")
const DATA := {
	"film": true,
	"goes_on": true,
	"origin": Before.DATA.origin,
	"cast": Before.DATA.cast,
	"keeps": true,
	"props": Before.DATA.props,
	"walks": {"crab": [[4.4, 0.045, -0.1], 1.7, [3.4, 0.045, -0.1]]},
	# Down the open soil between the two beds, past the picture's left side.
	"runs_off": {"crab": [[-0.3, 0.045, -1.1], 3.6]},
	"steps": Before.DATA.steps,
}
