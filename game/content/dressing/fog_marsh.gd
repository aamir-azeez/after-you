extends RefCounted
## Fog Marsh: boardwalks over a still, reedy marsh under thick blue-green fog
## (the look's cover, kit/fog_cover.gd) that opens for good wherever the pips
## have walked and round every lantern while it is lit. Old landmarks stand half seen out
## of it: a leaning windmill, huts on stilts, sunken boats, dead trees and reed
## beds, with the pipsport bobbing among reeds. Mud on the bed, fireflies in
## the air, and the post office keeps its stamp desk by the door. Odd mossy pipes
## run along the marsh edges into the fog, more of them each stage.

## Hint pipes (kit/hose_run.gd): odd mossy hoses along the marsh edges that lead off into the fog. Each run is plan points in cm
## (the first, then each from it: dx, dz, y above the floor, negative under the water); each stage lists them with its own strength.
const RUN_N0_AT := [-800, -845]
const RUN_N0 := [[0,0,-36],[100,3,-27],[200,6,-2],[320,11,-2],[580,23,-1],[840,37,1],[900,39,-28]]
const RUN_N1_AT := [400, -794]
const RUN_N1 := [[0,0,3],[260,11,4],[520,19,3],[780,22,1],[880,21,-27]]
const RUN_N2_AT := [1340, -774]
const RUN_N2 := [[0,0,-1],[260,-7,-2],[520,-18,-1],[750,-30,1],[840,-34,-28]]
const RUN_N3_AT := [2430, -705]
const RUN_N3 := [[0,0,-27],[90,-1,4],[260,-3,4],[520,-5,3],[780,-6,1],[1040,-6,-1]]
const RUN_N4_AT := [3420, -847]
const RUN_N4 := [[0,0,-1],[200,4,-2],[320,9,1],[380,12,-28]]
const RUN_N5_AT := [4050, -815]
const RUN_N5 := [[0,0,3],[260,12,4],[520,22,3],[800,28,2],[1010,32,-27]]
const RUN_N7_AT := [6780, -755]
const RUN_N7 := [[0,0,-27],[130,-3,3],[470,-6,4],[700,-8,3],[860,-9,-27]]
const RUN_N8_AT := [7860, -843]
const RUN_N8 := [[0,0,-27],[100,-1,2],[250,-3,0],[440,-2,-28]]
const RUN_N9_AT := [8360, -832]
const RUN_N9 := [[0,0,2],[260,13,4],[520,27,4],[780,40,3],[1040,51,0]]
const RUN_N10_AT := [9400, -781]
const RUN_N10 := [[0,0,0],[260,7,-2],[380,8,-27]]
const RUN_N11_AT := [10440, -783]
const RUN_N11 := [[0,0,2],[260,-11,4],[500,-24,4],[560,-27,-27]]
const RUN_N12_AT := [11450, -833]
const RUN_N12 := [[0,0,1],[250,73,3],[450,143,0],[560,173,-36]]
const RUN_S0_AT := [-600, 791]
const RUN_S0 := [[0,0,-36],[100,5,-27],[200,10,-2],[320,17,-1],[580,27,1],[830,32,3],[890,33,-30]]
const RUN_S1_AT := [500, 824]
const RUN_S1 := [[0,0,-36],[100,-1,-22],[360,-7,3],[620,-19,1],[880,-33,-1],[960,-37,-30]]
const RUN_S2_AT := [1540, 777]
const RUN_S2 := [[0,0,-2],[110,-5,-2],[235,-11,-27],[360,-15,-36],[485,-18,-27],[610,-20,2],[780,-21,3],[1040,-17,4]]
const RUN_S3_AT := [2580, 760]
const RUN_S3 := [[0,0,4],[260,10,3],[520,23,1],[750,36,-1],[790,38,-28]]
const RUN_S4_AT := [3620, 805]
const RUN_S4 := [[0,0,-36],[120,6,-19],[380,15,-1],[640,19,1],[700,20,-30]]
const RUN_S5_AT := [4400, 822]
const RUN_S5 := [[0,0,3],[260,-8,4],[520,-20,3],[780,-34,1],[1040,-48,-1]]
const RUN_S6_AT := [5440, 774]
const RUN_S6 := [[0,0,-1],[260,-11,-2],[520,-17,-1],[780,-17,1],[1040,-12,3]]
const RUN_S7_AT := [6480, 762]
const RUN_S7 := [[0,0,3],[260,11,4],[520,25,3],[780,39,1],[1040,51,-1]]
const RUN_S8_AT := [7520, 813]
const RUN_S8 := [[0,0,-1],[260,9,-2],[520,11,-1],[780,7,1],[1040,-2,3]]
const RUN_S9_AT := [8560, 811]
const RUN_S9 := [[0,0,3],[260,-13,4],[520,-27,3],[780,-40,1],[1040,-50,-1]]
const RUN_S10_AT := [9600, 761]
const RUN_S10 := [[0,0,-1],[260,-5,-2],[520,-3,-1],[670,0,-27],[780,4,-36],[930,10,-26]]
const RUN_S11_AT := [10530, 771]
const RUN_S11 := [[0,0,-26],[110,6,-3],[370,20,4],[630,34,3],[890,45,1],[1170,-26,3],[1370,-96,0],[1480,-116,-36]]

## Remote levers' links (kit/hose_run.gd "laid"): a low pipe from each lever's foot, under the deck and across the water,
## to the post at the crossing it lowers; it passes under whatever lies in the way and shows on its own stage only.
const LINK_EAST_AT := [400, 190]
const LINK_EAST := [[0,0,3],[5,45,-25],[50,65,-8],[500,60,-6],[1100,60,-6],[1650,72,-6],[1685,140,-6],[1700,162,3],[1727,174,3]]
const LINK_WEST_AT := [2010, 588]
const LINK_WEST := [[0,0,3],[-20,0,-25],[-80,-13,-35],[-130,-48,-8],[-510,-158,-6],[-910,-218,-6],[-1160,-238,-6],[-1410,-263,-6],[-1470,-318,-35],[-1495,-438,-35],[-1505,-548,-35],[-1515,-628,-12],[-1540,-678,-6],[-1550,-681,-6]]
const LINK_HIGH_AT := [2200, -245]
const LINK_HIGH := [[0,0,3],[-5,-40,-25],[-30,-75,-8],[-700,-105,-6],[-1300,-105,-6],[-1680,-165,-6],[-1738,-207,-6]]
const LINK_STAIR_AT := [5500, -300]
const LINK_STAIR := [[0,0,3],[30,10,-25],[100,30,-35],[400,50,-35],[490,50,-10],[700,50,-6],[1140,50,-6],[1200,50,-35],[1300,50,-35],[1360,50,-6],[1520,50,-6],[1590,0,-6],[1595,-80,-6],[1562,-109,-6]]
const LINK_BOARDS_AT := [7775, -380]
const LINK_BOARDS := [[0,0,3],[-45,50,-25],[-125,90,-35],[-235,100,-30],[-295,130,-8],[-425,190,-6],[-625,195,-6],[-915,190,-6],[-975,190,-35],[-1115,190,-35],[-1175,190,-6],[-1475,190,-6],[-1735,180,-6],[-1775,130,-35],[-1785,80,-8],[-1800,0,-6],[-1813,-30,-6]]

## The oddities' spots (cm): clear of every floor, crossing and control, and of the pipes.
const ODDITY_1 := [1100, 470]
const ODDITY_2 := [4850, -225]
const ODDITY_3 := [10500, -275]

const DATA := {
	"theme": "harbour",
	# The water gate lets the stream through: no drawn link (water_world _build_gate_links).
	"water_driven": ["water-gate"],
	"look": "fog",
	"seabed": "mud",
	# The close follow camera (island_world._follow_data).
	"camera": {"follow": {"size": 5.8, "axes": "xz", "lift": 1.0, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7], "from": [6.0, 12.0, 20.0]}},
	"fireflies": 30,
	"ground": {"*": "boardwalk", "path": "reed_bank", "reeds": "reed_bank", "bank": "reed_bank", "office": "timber"},
	"picks": {"lamp": "lantern", "shrub": "green", "bank": "moss", "fence": "picket", "trim": "flowers", "clutter": "barrel"},
	"tag": "wooden_plaque",
	# Every control also keeps its letter tile at its foot, as its crossing does at its end.
	"foot_tiles": true,
	# The cover is the whole fog; no low banks (kit/fog.gd) over it.
	"fog": "none",
	# A pipe only where most of its way runs under the water (kit/control_links.gd LOOKS "marsh"); every other link is a glow.
	"link": "marsh",
	# The pan at the top of the lift gets its own winch and rope (kit/new_pieces.gd _drive).
	"pan_winches": true,
	"carried_item": "pipsport",
	"lift": "rope_tower",
	"current": "chevrons",
	"props": {"*": [
		# Reeds standing thick in the marsh along the backs and sides of the
		# low boardwalks, never in front where they would hide a pip; the
		# placer leaves out any clump that would hide a floor or a crossing.
		{"slot": "shrub", "style": "reeds", "floor": "path", "edge": "left", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "path", "edge": "back", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "middle", "edge": "back", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "middle", "edge": "right", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "boat-steps", "edge": "right", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "jetty", "edge": "back", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "jetty", "edge": "right", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "dock", "edge": "back", "spacing": 50, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "north", "edge": "back", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "bend", "edge": "left", "spacing": 40, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "bend", "edge": "right", "spacing": 40, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "landing", "edge": "back", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "reeds", "edge": "back", "spacing": 40, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "reeds", "edge": "right", "spacing": 40, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "bank", "edge": "left", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "bank", "edge": "right", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "landing-3", "edge": "back", "spacing": 45, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "office", "edge": "right", "spacing": 45, "y": -106},
		# Reeds filling the channels: a second row further out in the water,
		# off the crossings, the raft's way and the current's.
		{"slot": "shrub", "style": "reeds", "floor": "path", "edge": "left", "spacing": 32, "out": 70, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "middle", "edge": "back", "spacing": 32, "out": 75, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "jetty", "edge": "left", "spacing": 34, "out": 48, "y": -10, "span": [0.0, 0.74]},
		{"slot": "shrub", "style": "reeds", "floor": "jetty", "edge": "left", "spacing": 34, "out": 85, "y": -10, "span": [0.0, 0.74]},
		{"slot": "shrub", "style": "reeds", "floor": "jetty", "edge": "right", "spacing": 34, "out": 80, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "dock", "edge": "left", "spacing": 34, "out": 48, "y": -10, "span": [0.0, 0.42]},
		{"slot": "shrub", "style": "reeds", "floor": "dock", "edge": "back", "spacing": 34, "out": 56, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "north", "edge": "left", "spacing": 32, "out": 48, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "landing", "edge": "left", "spacing": 32, "out": 48, "y": -10, "span": [0.0, 0.6]},
		{"slot": "shrub", "style": "reeds", "floor": "landing", "edge": "right", "spacing": 34, "out": 48, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "landing-3", "edge": "right", "spacing": 34, "out": 50, "y": -10, "span": [0.0, 0.4]},
		{"slot": "shrub", "style": "reeds", "floor": "reeds", "edge": "right", "spacing": 34, "out": 80, "y": -10},
		{"slot": "shrub", "style": "reeds", "floor": "office", "edge": "right", "spacing": 34, "out": 80, "y": -106},
		{"slot": "shrub", "style": "reeds", "floor": "jetty-3", "edge": "right", "spacing": 34, "out": 50, "y": -106},
		# Tall lanterns on posts by the boardwalks' backs, glowing through the
		# fog, each throwing a warm pool on the boards in front of it.
		{"slot": "lamp", "floor": "path", "edge": "back", "along": 0.7, "size": 2.0},
		{"kind": "light_pool", "floor": "path", "edge": "back", "along": 0.7, "out": -62, "radius": 70},
		{"slot": "lamp", "floor": "jetty", "edge": "back", "along": 0.12, "size": 2.0},
		{"kind": "light_pool", "floor": "jetty", "edge": "back", "along": 0.12, "out": -55, "radius": 52},
		{"slot": "lamp", "floor": "dock", "edge": "back", "along": 0.5, "size": 2.0},
		{"kind": "light_pool", "floor": "dock", "edge": "back", "along": 0.5, "out": -62, "radius": 70},
		{"slot": "lamp", "floor": "landing", "edge": "back", "along": 0.6, "size": 2.0},
		{"kind": "light_pool", "floor": "landing", "edge": "back", "along": 0.45, "out": -60, "radius": 58},
		{"slot": "lamp", "floor": "jetty-3", "edge": "back", "along": 0.3, "size": 2.0},
		{"kind": "light_pool", "floor": "jetty-3", "edge": "back", "along": 0.3, "out": -55, "radius": 52},
		{"slot": "lamp", "floor": "office", "edge": "left", "along": 0.25, "size": 1.7},
		{"kind": "light_pool", "floor": "office", "edge": "left", "along": 0.25, "out": -55, "radius": 52},
		# The post office's stamp desk, on the floor where the desk item spot
		# counts a put down (the catalog's _desk).
		{"kind": "stamp_desk", "at": [11160, 540], "surface": "office", "y": 0, "rot": 90, "anchor": "stamp_desk"},
		{"slot": "clutter", "floor": "dock", "edge": "left", "spacing": 150},
		# Lived in: a little boat tied up off the dock, someone's fishing rod
		# out over the water off the jetty, coils of rope left on the landings.
		{"kind": "boat", "floor": "dock", "edge": "left", "along": 0.82, "out": 55, "y": -20, "rot": 90, "size": 0.9},
		{"slot": "bank", "floor": "jetty", "edge": "left", "depth": 75, "height": 4, "gap": 8, "span": [0.78, 0.98]},
		{"kind": "fishing_rod", "floor": "jetty", "edge": "left", "along": 0.95, "out": 62, "rot": 90},
		{"kind": "rope_coil", "floor": "jetty", "edge": "left", "along": 0.8, "out": 40},
		{"kind": "rope_coil", "floor": "office", "edge": "left", "along": 0.55, "out": 40},
		# Landmarks out in the open water, behind and before the boardwalks, tall
		# enough to stand up out of the fog: the leaning windmill, two huts on
		# stilts, two sunken boats, dead trees and reed beds; two beds round the
		# channel where the pipsport bobs at the start of Catch the Pipsport.
		{"kind": "windmill", "at": [3000, -1150], "y": -60, "rot": 18, "size": 2.0},
		{"kind": "stilt_hut", "at": [5700, -1050], "y": -10, "rot": -12, "size": 1.5},
		{"kind": "stilt_hut", "at": [10400, 950], "y": -10, "rot": 160, "size": 1.5},
		{"kind": "sunken_boat", "at": [1900, 860], "y": -10, "rot": 20, "size": 1.4},
		{"kind": "sunken_boat", "at": [6200, -900], "y": -10, "rot": -150, "size": 1.4},
		{"kind": "dead_tree", "at": [600, -950], "y": -10, "variant": 0, "rot": 30, "size": 1.8},
		{"kind": "dead_tree", "at": [1300, 1400], "y": -10, "variant": 1, "rot": 200, "size": 1.8},
		{"kind": "dead_tree", "at": [4100, -980], "y": -10, "variant": 1, "rot": 75, "size": 1.8},
		{"kind": "dead_tree", "at": [5100, 1500], "y": -10, "variant": 0, "rot": 140, "size": 1.8},
		{"kind": "dead_tree", "at": [7300, -950], "y": -10, "variant": 1, "rot": 10, "size": 1.8},
		{"kind": "dead_tree", "at": [8300, -1020], "y": -10, "variant": 0, "rot": 250, "size": 1.8},
		{"kind": "dead_tree", "at": [9500, -960], "y": -10, "variant": 1, "rot": 300, "size": 1.8},
		{"kind": "dead_tree", "at": [11300, -900], "y": -10, "variant": 0, "rot": 95, "size": 1.8},
		{"kind": "reed_bed", "at": [400, 740], "y": -10, "rot": 0},
		{"kind": "reed_bed", "at": [2300, -820], "y": -10, "rot": 70},
		{"kind": "reed_bed", "at": [3500, 800], "y": -10, "rot": 140},
		{"kind": "reed_bed", "at": [5200, -800], "y": -10, "rot": 210},
		{"kind": "reed_bed", "at": [6230, -110], "y": -10, "rot": 30},
		{"kind": "reed_bed", "at": [6150, 30], "y": -10, "rot": 260},
		{"kind": "reed_bed", "at": [8000, 1000], "y": -10, "rot": 100},
		{"kind": "reed_bed", "at": [8700, 1000], "y": -10, "rot": 320},
		{"kind": "reed_bed", "at": [9100, 1060], "y": -10, "rot": 180},
		{"kind": "reed_bed", "at": [9900, -800], "y": -10, "rot": 45},
	
		# Hint pipes (kit/hose_run.gd): "stage" is the first stage that shows the run; the world
		# (fog_marsh_world.gd) raises their glow and steam each stage.
		# One focal oddity a stage, in the open water near the boardwalks (kit/pipe_oddity.gd): a
		# valve wheel that turns by itself, a gauge whose needle twitches, a junction box that
		# rattles and hisses. Each shows on its own stage only.
		{"slot": "landmark", "style": "valve", "stage": 1, "at": ODDITY_1},
		{"slot": "landmark", "style": "gauge", "stage": 2, "at": ODDITY_2},
		{"slot": "landmark", "style": "junction", "stage": 3, "at": ODDITY_3, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": RUN_N0_AT, "pts": RUN_N0, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": RUN_N1_AT, "pts": RUN_N1, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": RUN_N2_AT, "pts": RUN_N2, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": RUN_N3_AT, "pts": RUN_N3, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": RUN_N4_AT, "pts": RUN_N4, "glow": 1.0, "vents": [{"at": 0.55, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_N5_AT, "pts": RUN_N5, "glow": 1.0, "vents": [{"at": 0.5, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_N7_AT, "pts": RUN_N7, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_N8_AT, "pts": RUN_N8, "glow": 1.0, "vents": [{"at": 0.5, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_N9_AT, "pts": RUN_N9, "glow": 1.0, "vents": [{"at": 0.6, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_N10_AT, "pts": RUN_N10, "glow": 1.0, "vents": [{"at": 0.6, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_N11_AT, "pts": RUN_N11, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_N12_AT, "pts": RUN_N12, "glow": 1.0, "vents": [{"at": 0.5, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_S0_AT, "pts": RUN_S0, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_S1_AT, "pts": RUN_S1, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_S2_AT, "pts": RUN_S2, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_S3_AT, "pts": RUN_S3, "glow": 1.0, "vents": [{"at": 0.5, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S4_AT, "pts": RUN_S4, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": LINK_EAST_AT, "pts": LINK_EAST, "radius": 7, "laid": true, "link": true, "windows": false, "glow": 0.9},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": LINK_WEST_AT, "pts": LINK_WEST, "radius": 7, "laid": true, "link": true, "windows": false, "glow": 0.9},
		{"slot": "landmark", "style": "hose", "stage": 1, "at": LINK_HIGH_AT, "pts": LINK_HIGH, "radius": 7, "laid": true, "link": true, "windows": false, "glow": 0.9},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": LINK_STAIR_AT, "pts": LINK_STAIR, "radius": 7, "laid": true, "link": true, "windows": false, "glow": 0.9},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": LINK_BOARDS_AT, "pts": LINK_BOARDS, "radius": 7, "laid": true, "link": true, "windows": false, "glow": 0.9},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S5_AT, "pts": RUN_S5, "glow": 1.0, "vents": [{"at": 0.5, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S6_AT, "pts": RUN_S6, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S7_AT, "pts": RUN_S7, "glow": 1.0, "vents": [{"at": 0.4, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S8_AT, "pts": RUN_S8, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S9_AT, "pts": RUN_S9, "glow": 1.0, "vents": [{"at": 0.4, "height": 85, "steam": 1.0}]},
		{"slot": "landmark", "style": "hose", "stage": 2, "at": RUN_S10_AT, "pts": RUN_S10, "glow": 1.0},
		{"slot": "landmark", "style": "hose", "stage": 3, "at": RUN_S11_AT, "pts": RUN_S11, "glow": 1.0, "vents": [{"at": 0.5, "height": 85, "steam": 1.0}]},
	]},}
