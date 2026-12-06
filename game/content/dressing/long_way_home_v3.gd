extends RefCounted
## Long Way Home at golden hour: grass banks and courts, a raised plank lane on
## posts, a timber house, lamps lit along the way and fireflies in the garden.
## Version 3's layout (core/journey/long_way_home_v3_catalog.gd): the partner
## bank, the service landing and the house moved out and the garden walk is
## wider and longer, so the props that stand on them moved with them. Versions
## 1 and 2 keep long_way_home.gd.

const DATA := {
	"look": "golden",
	"ground": {"*": "grass", "upper-lane": "deck", "service-landing": "deck", "home-room": "timber", "near-porch": "sandstone"},
	"stairs": "timber",
	"bridges": "timber",
	"fireflies": 14,
	# Every goal is a window of the house (content/dressing/piece_styles.gd).
	"goal": "window",
	# The garden's pulley post: a crook with a leafy lantern.
	"pulley": "lantern_hook",
	"props": {"*": [
		# Source court: trees and a lamp behind, a hedge to the west.
		{"kind": "bank", "rect": [-660, -440, -256, -352], "surface": "source-court", "height": 12},
		{"kind": "bank", "rect": [-730, -352, -640, 160], "surface": "source-court", "height": 12},
		{"kind": "tree", "at": [-580, -412], "surface": "source-court", "y": 12, "size": 0.9},
		{"kind": "lamp_post", "at": [-470, -392], "surface": "source-court", "y": 12},
		{"kind": "bush", "at": [-390, -398], "surface": "source-court", "y": 12, "size": 0.8},
		{"kind": "tree", "at": [-310, -404], "surface": "source-court", "y": 12, "size": 0.75, "variant": 1},
		{"kind": "hedge", "from": [-688, -320], "to": [-688, 130], "surface": "source-court", "y": 12},
		# Partner bank: a grass strip, a lamp and a bench on its west edge below the bank span's rest
		# pose (which lies over the water west of its post), flowers along its front and its north edge.
		{"kind": "bank", "rect": [-452, 800, -352, 960], "surface": "partner-bank", "height": 12},
		{"kind": "lamp_post", "at": [-410, 828], "surface": "partner-bank", "y": 12},
		{"kind": "bench", "at": [-404, 904], "surface": "partner-bank", "y": 12, "rot": 90},
		{"kind": "bank", "rect": [-352, 960, -96, 990], "surface": "partner-bank", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-310, 975], "to": [-130, 975], "count": 4, "surface": "partner-bank", "y": 6, "vary": true},
		# East of the bank span's steps.
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-230, 664], "to": [-110, 664], "count": 3, "surface": "partner-bank", "vary": true},
		# The raised lane: a rail along its back and posts under it.
		{"kind": "fence", "from": [-58, -366], "to": [474, -366], "surface": "upper-lane"},
		{"kind": "post", "at": [-40, -335], "y": -40, "height": 180},
		{"kind": "post", "at": [230, -335], "y": -40, "height": 180},
		{"kind": "post", "at": [440, -335], "y": -40, "height": 180},
		# The service landing on its posts.
		{"kind": "post", "at": [948, -112], "y": -30, "height": 104},
		{"kind": "post", "at": [1068, -112], "y": -30, "height": 104},
		# Garden and the walk home: flowers along the front edges, clear of the
		# walk gate.
		{"kind": "bank", "rect": [384, 320, 700, 350], "surface": "garden", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [410, 335], "to": [680, 335], "count": 4, "surface": "garden", "y": 6, "vary": true},
		{"kind": "bank", "rect": [900, 736, 1344, 766], "surface": "garden-walk", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [930, 751], "to": [1300, 751], "count": 5, "surface": "garden-walk", "y": 6, "vary": true},
		# Home: a planted bank on the east side and a rug inside.
		{"kind": "bank", "rect": [1664, -100, 1750, 330], "surface": "home-room", "height": 12},
		{"kind": "hedge", "from": [1708, -70], "to": [1708, 300], "surface": "home-room", "y": 12},
		{"kind": "rug", "at": [1460, 240], "surface": "home-room", "width": 80, "depth": 50, "color": "b5654a"},
	]},
}
