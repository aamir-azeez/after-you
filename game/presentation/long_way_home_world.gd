extends "res://presentation/journey_world.gd"
## A visible return route ending in an open-front house. Choice pads prepare
## one greeting window; the partner lights the complementary second window.
const WindowVisual = preload("res://presentation/house_window.gd")
const HOME_TIMBER := Parts.HOME_TIMBER
const HOME_FRAME := Parts.HOME_FRAME
const HOME_PLASTER := Parts.HOME_PLASTER
const POST := Parts.POST
## Where version 1 put the house's west wall (cm); the hand placed window, light and garden bed stand relative to it.
const HOME_WEST_CM := 1120
var _greeting_window: Dictionary = {}
var _greeting_light: OmniLight3D

func show_stage(stage: Dictionary) -> void:
	if str(stage.get("id","")) == displayed_stage_id: return
	_greeting_window.clear()
	await super.show_stage(stage)
	terrain.name = "LongWayHome"
	if stage.id == "a-place-beside-you" and is_instance_valid(keepsake_landmark):
		# The second pair starts in the garden, so its keepsake belongs along
		# the visible homeward route rather than back at the first court.
		keepsake_landmark.position = Vector3(14.40+_home_along(),0,-0.35)
	if stage.id == "a-place-beside-you": _front_planter()

func _has_completion_garden(stage_id: String) -> bool:
	return stage_id == "a-place-beside-you"


func _shore(island: Dictionary, color: Color) -> void:
	super._shore(island,HOME_TIMBER if island.id == "home-room" else Color("739982") if island.id in ["garden","garden-walk"] else color)

func _surface_built(island: Dictionary, surface: Node3D) -> void:
	surface.name = "Homeward_"+str(island.id)
	if island.id != "home-room": return
	# The room's walls stand at its floor's drawn edges (drawn_rect).
	var r := drawn_rect(island)
	var width := float(r[2]-r[0])/100.0
	var depth := float(r[3]-r[1])/100.0
	var middle := point([(r[0]+r[2])*0.5,(r[1]+r[3])*0.5])
	# A dressed floor style already draws these board lines; drawing both
	# stacks two seams on one spot, and they flicker.
	if _ground_style(str(island.id)).is_empty():
		for x in range(int(r[0])+36,int(r[2]),36):
			box(Vector3(0.012,0.008,depth),HOME_FRAME,Vector3(float(x)/100,0.006,middle.z),surface)
	# Low sides never imply blocking a porch or garden doorway. Only the
	# back has a taller open frame, leaving both entrances and pads visible.
	# Back wall and side sills reach just past the floor's edges, so none of
	# their faces lies on the floor trim's (kit/surfaces.gd, 1 to 5 cm in).
	box(Vector3(width+0.01,0.44,0.09),HOME_PLASTER,Vector3(middle.x,0.22,float(r[1])/100),surface)
	for side: int in [-1,1]:
		box(Vector3(0.045,0.10,depth+0.01),HOME_FRAME,middle+Vector3(side*width/2,0.05,0),surface)
	var peak := Vector3(middle.x,2.05,float(r[1])/100)
	_bar_between(Vector3(float(r[0])/100,1.32,float(r[1])/100),peak,0.065,HOME_FRAME,surface)
	_bar_between(peak,Vector3(float(r[2])/100,1.32,float(r[1])/100),0.065,HOME_FRAME,surface)
	var along := float(island.rect_cm[0]-HOME_WEST_CM)/100.0
	_greeting_window = WindowVisual.build(surface,Vector3(12.00+along,0,-0.64),0.88,HOME_FRAME,Parts.GLASS,CREAM)
	_greeting_window.pane.name = "GreetingWindow"
	_greeting_light = OmniLight3D.new()
	_greeting_light.position = Vector3(12.00+along,0.82,-0.30)
	_greeting_light.light_color = GOLD
	_greeting_light.light_energy = 0.0
	_greeting_light.omni_range = 3.0
	surface.add_child(_greeting_light)

## The completion garden grows in a front planter outside the house, not
## indoors. The planter is not an island, so give the garden bed its walls: plants keep
## a margin inside the box (the bed point margin is 0.48 m).
func _find_garden_bounds() -> void:
	super._find_garden_bounds()
	_garden_bed_bounds = Rect2(13.65+_home_along()-1.53,4.00-0.73,3.06,1.46)
	_garden_has_bounds = true

func _completion_garden_position(_goal: Dictionary) -> Vector3:
	return Vector3(13.65+_home_along(),0,4.00)

## How far the house stands east of where version 1 put it (m), for the
## things this world places by hand; version 3 spreads the floors out.
func _home_along() -> float:
	for island: Dictionary in chapter_definition.islands:
		if island.id == "home-room": return float(island.rect_cm[0]-HOME_WEST_CM)/100.0
	return 0.0

func _completion_garden_scale_vector() -> Vector3:
	return Vector3(0.80,0.75,0.26)

func _front_planter() -> void:
	var at := Vector3(13.65+_home_along(),0,4.00)
	box(Vector3(2.62,0.36,1.02),Color("6b5134"),at+Vector3(0,-0.18,0),terrain)
	for z: float in [-0.48,0.48]: box(Vector3(2.62,0.10,0.07),POST,at+Vector3(0,0.05,z),terrain)
	for x: float in [-1.28,1.28]: box(Vector3(0.07,0.10,1.02),POST,at+Vector3(x,0.05,0),terrain)

## The tail of a pad's name bubble lands on the pad's centre.
const PAD_TOP := Vector3(0,0.06,0)

func _build_physical_pad(pad: Dictionary, heavy: bool) -> void:
	super._build_physical_pad(pad,heavy)
	if pad.id not in ["near-window","garden-window"]: return
	var at := _at(pad)
	_world_label("PORCH" if pad.id == "near-window" else "GARDEN",at+PAD_TOP,terrain)
	# Both pads visibly feed the same first window. They select a route, not
	# extra windows or another completion objective.
	var end := Vector3(12.00+_home_along(),0.02,-0.30)
	var elbow := Vector3(11.50+_home_along(),0.02,at.z)
	_bar_between(at+Vector3(0,0.02,0),elbow,0.016,TEAL.darkened(0.2),terrain)
	_bar_between(elbow,Vector3(elbow.x,0.02,end.z),0.016,TEAL.darkened(0.2),terrain)
	_bar_between(Vector3(elbow.x,0.02,end.z),end,0.016,TEAL.darkened(0.2),terrain)

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state,immediate)
	if _greeting_window.is_empty(): return
	var lit: bool = bool(state.get("hold_pads",{}).get("near-window",false)) or bool(state.get("hold_pads",{}).get("garden-window",false))
	WindowVisual.present(_greeting_window,lit,GOLD)
	_greeting_light.light_energy = Look.lamp_energy(0.65) if lit else 0.0
	_greeting_window.pane.set_meta("lit",lit)
