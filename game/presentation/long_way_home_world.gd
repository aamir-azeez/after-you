extends "res://presentation/journey_world.gd"
## A visible return route ending in an open-front house. Choice pads prepare
## one greeting window; the partner lights the complementary second window. The hall
## lamp's post, the walk's gate arch and the porch shutter are their selectors' pinned
## styles (kit/pieces/selector.gd); the garden arch B walks through is this world's own.
const WindowVisual = preload("res://presentation/house_window.gd")
const Chapters = preload("res://content/chapters/index.gd")
const HOME_TIMBER := Parts.HOME_TIMBER
const HOME_FRAME := Parts.HOME_FRAME
const HOME_PLASTER := Parts.HOME_PLASTER
const POST := Parts.POST
## Where the house's west wall first stood (cm); the hand placed window, light and garden bed stand relative to it.
const HOME_WEST_CM := 1120
var _greeting_window: Dictionary = {}
var _greeting_light: OmniLight3D
var _doorway_lanterns: Array[MeshInstance3D] = []
## With the story on: what the first stage's goal window shows, and the lamp's colour over each pip.
var _shadows: Array[Node3D] = []
var _washes: Dictionary = {}
var _washed: Dictionary = {}
## Where the hall lamp stands in the shown stage, Vector3.INF in one without it.
var _lamp := Vector3.INF
## The stage being built (the doorways stand in the second stage only).
var _building := ""

func show_stage(stage: Dictionary) -> void:
	if str(stage.get("id","")) == displayed_stage_id: return
	_greeting_window.clear()
	_doorway_lanterns.clear()
	_shadows.clear()
	_building = str(stage.id)
	_lamp = Vector3.INF
	for control: Dictionary in stage.get("controls", []):
		if control.id == "hall-lamp": _lamp = point(control.position_cm)
	await super.show_stage(stage)
	terrain.name = "LongWayHome"
	if stage.id == "a-place-beside-you" and is_instance_valid(keepsake_landmark):
		# The second pair starts in the garden, so its keepsake belongs along
		# the visible homeward route rather than back at the first court.
		keepsake_landmark.position = Vector3(14.40+_home_along(),0,-0.35)
	if stage.id == "a-place-beside-you":
		_front_planter()
		_doorways()
	elif Chapters.story_on():
		_window_shadows()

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

## A level with a "front-bed" obstacle has a low soil bed let into the front of the
## deck: the obstacle less the 22 cm a pip is drawn past its collision circle, this
## deep from its far side. long-way-home@3 has none and keeps its planter off the deck.
const BED_MARGIN_CM := 22
const BED_DEPTH := 0.66
const OFF_DECK_BED := Vector3(13.65, 0, 4.00)

## The front bed's rect (m) from the level's obstacle; empty without one.
func _front_bed() -> Rect2:
	for obstacle: Dictionary in chapter_definition.get("obstacles", []):
		if obstacle.id != "front-bed": continue
		var r: Array = obstacle.rect_cm
		return Rect2(float(r[0]+BED_MARGIN_CM)/100.0, float(r[1]+BED_MARGIN_CM)/100.0, float(r[2]-r[0]-2*BED_MARGIN_CM)/100.0, BED_DEPTH)
	return Rect2()

func _bed_centre() -> Vector3:
	var bed := _front_bed()
	if bed.has_area(): return Vector3(bed.get_center().x, 0, bed.get_center().y)
	return OFF_DECK_BED+Vector3(_home_along(),0,0)

## The completion garden grows in that bed, not indoors. The bed is not an island, so give
## the garden bed its walls: plants keep a margin inside it (the bed point margin is 0.48 m).
func _find_garden_bounds() -> void:
	super._find_garden_bounds()
	var centre := _bed_centre()
	_garden_bed_bounds = Rect2(centre.x-1.53,centre.z-0.73,3.06,1.46)
	_garden_has_bounds = true

func _completion_garden_position(_goal: Dictionary) -> Vector3:
	return _bed_centre()

## How far the house stands east of HOME_WEST_CM (m), for the
## things this world places by hand, since the floors are spread out.
func _home_along() -> float:
	for island: Dictionary in chapter_definition.islands:
		if island.id == "home-room": return float(island.rect_cm[0]-HOME_WEST_CM)/100.0
	return 0.0

func _completion_garden_scale_vector() -> Vector3:
	return Vector3(0.80,0.75,0.21 if _front_bed().has_area() else 0.26)

## The front planter is the completion garden's bed.
func _completion_bed() -> void:
	if not _front_bed().has_area(): super._completion_bed()

## The sprout stays in that bed, on its soil, instead of being pulled back onto the floor.
func _garden_on_floor(at: Vector3, scale: Vector3, goal: Dictionary) -> Vector3:
	if not _front_bed().has_area(): return super._garden_on_floor(at, scale, goal)
	return at + Vector3(0,0.05,0)

## The front bed is drawn wherever the level makes it solid, on every stage.
func _build_obstacle(obstacle: Dictionary) -> void:
	if obstacle.id != "front-bed":
		super._build_obstacle(obstacle)
		return
	# The shared raised bed, only a lip high.
	var bed := _front_bed()
	Props.planter_box(terrain, _bed_centre(), bed.size.x, bed.size.y, 0.07)

## long-way-home@3's planter off the deck.
func _front_planter() -> void:
	if _front_bed().has_area(): return
	var at := _bed_centre()
	box(Vector3(2.62,0.36,1.02),Color("6b5134"),at+Vector3(0,-0.18,0),terrain)
	for z: float in [-0.48,0.48]: box(Vector3(2.62,0.10,0.07),POST,at+Vector3(0,0.05,z),terrain)
	for x: float in [-1.28,1.28]: box(Vector3(0.07,0.10,1.02),POST,at+Vector3(x,0.05,0),terrain)

## The tail of a pad's name bubble lands on the pad's centre.
const PAD_TOP := Vector3(0,0.06,0)
const PORCH_PILL_SHIFT := 0.9

func _build_physical_pad(pad: Dictionary, heavy: bool) -> void:
	super._build_physical_pad(pad,heavy)
	if pad.id not in ["near-window","garden-window"]: return
	var at := _at(pad)
	# The porch plate stands in the garden where the pips arrive: its pill floats off to the east
	# so the spirits' "You" and "Waiting" tags never touch it (the tail stays on the plate).
	_label_bubble(["PORCH" if pad.id == "near-window" else "GARDEN"],at+PAD_TOP,terrain,PORCH_PILL_SHIFT if pad.id == "near-window" else 0.0)

## Each switch's prop (the lamp's globe, the gate's lantern, the shutter's board)
## stands just right of it; the bubble floats left of it so the prop stays in view.
const BUBBLE_SHIFTS := {"hall-lamp": -1.3, "walk-gate": -1.1, "porch-shutter": -1.0, "bank-swing": -1.4}

func _selector_bubble_shift(control: Dictionary) -> float:
	return float(BUBBLE_SHIFTS.get(str(control.id), 0.0))

## The garden arch and the garden door each carry the hall lamp's colour on a lantern
## of their own, so the lamp can be read from the garden side and at the door beside the
## walk gate; the pair needs no drawn link (shown_links). The door's arch is the walk
## gate's own (_lever_options): the gate's lever stands at its foot and its lantern hangs
## from the arch's post.
const DOORWAYS := ["garden-arch", "garden-door"]
const GATE_ARCH := {"garden-door": "walk-gate"}
## Half the opening between a doorway's posts (m).
const DOORWAY_HALF := 0.28

## Where a doorway's arch stands on the walk's edge, either side of the crossing's opening:
## its middle across, its far end along (m); Vector3.INF when `id` is no crossing here.
func _doorway_middle(id: String) -> Vector3:
	for route: Dictionary in chapter_definition.bridges:
		if route.id == id: return Vector3(float(route.rect_cm[0] + route.rect_cm[2]) / 200.0, 0, float(route.rect_cm[3]) / 100.0 + 0.04)
	return Vector3.INF

## The doorways hang no pulley: the lamp at the garden arch's foot and the gate's own arch at the
## door's show what opens each.
func _hangs_pulley(definition: Dictionary) -> bool:
	return super._hangs_pulley(definition) and not (_building == "a-place-beside-you" and str(definition.get("id","")) in DOORWAYS)

## The walk gate's arch is the garden door's own.
func _lever_options(lever: Dictionary) -> Dictionary:
	for id: String in GATE_ARCH:
		if GATE_ARCH[id] != str(lever.id): continue
		var middle := _doorway_middle(id)
		var at := _at(lever)
		if middle != Vector3.INF: return {"arch": {"at": Vector2(middle.x - at.x, middle.z - at.z), "axis": "x", "half": DOORWAY_HALF}}
	return {}

func _doorways() -> void:
	for id: String in DOORWAYS:
		var middle := _doorway_middle(id)
		if middle == Vector3.INF: continue
		# A doorway with a gate of its own is framed by the gate's arch.
		if not GATE_ARCH.has(id):
			for side: float in [-DOORWAY_HALF, DOORWAY_HALF]:
				box(Vector3(0.08,1.34,0.08),POST,Vector3(middle.x+side,0.67,middle.z),terrain)
			box(Vector3(0.70,0.08,0.12),POST,Vector3(middle.x,1.36,middle.z),terrain)
		box(Vector3(0.02,0.16,0.02),POST,Vector3(middle.x,1.24,middle.z),terrain)
		var lantern := sphere(0.15,SelectorPiece.LAMP_DARK,Vector3(middle.x,1.06,middle.z),terrain)
		lantern.name = "DoorLantern_"+id
		_doorway_lanterns.append(lantern)

## The pairs the doorway lanterns show: the lamp to the arch and the door it lights.
func shown_links() -> Array:
	return DOORWAYS.map(func(id: String) -> Array: return ["hall-lamp", id])

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state,immediate)
	if not _greeting_window.is_empty():
		var lit: bool = bool(state.get("hold_pads",{}).get("near-window",false)) or bool(state.get("hold_pads",{}).get("garden-window",false))
		# With the story on the house stays lit once the level is done.
		lit = lit or Chapters.story_on() and bool(state.get("complete",false))
		WindowVisual.present(_greeting_window,lit,GOLD)
		_greeting_light.light_energy = Look.lamp_energy(0.65) if lit else 0.0
		_greeting_window.pane.set_meta("lit",lit)
	var controls: Dictionary = state.get("controls",{})
	for id: String in _journey_switches:
		# A chosen colour shows on its own plate rather than the usual gold.
		var value := str(controls.get(id,"off"))
		if _lever_pieces[id].lamp() != null and value in ["rose","moss"]:
			var label: Label3D = _journey_switches[id].labels[_journey_switches[id].values.find(value)]
			(label.get_meta("backing").material_override as StandardMaterial3D).albedo_color = SelectorPiece.LAMP_COLORS[value]
	for lantern: MeshInstance3D in _doorway_lanterns:
		if is_instance_valid(lantern): SelectorPiece.light_lamp(lantern,str(controls.get("hall-lamp","off")))
	for shadow: Node3D in _shadows:
		if is_instance_valid(shadow): shadow.visible = GoalPiece.lit(state)
	if Chapters.story_on(): _wash_pips(str(controls.get("hall-lamp","off")))

## One figure in each half of the lit goal window.
const SHADE := Color("7a5326")
func _window_shadows() -> void:
	for piece: RefCounted in goal_pieces.values():
		if piece.window.is_empty(): continue
		var pane: MeshInstance3D = piece.window.pane
		var ink := Primitives.fresh_material(SHADE)
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for side: int in [-1, 1]:
			var shadow := Node3D.new()
			shadow.name = "WindowShadow"
			shadow.position = pane.position + Vector3(side * 0.17, -0.07, 0.018)
			shadow.scale.z = 0.02
			shadow.visible = false
			pane.get_parent().add_child(shadow)
			for part: Array in [[Vector3(0, 0.07, 0), Vector2(0.075, 0.14), 0.0], [Vector3(0, 0.21, 0), Vector2(0.115, 0.19), 0.0], [Vector3(side * 0.03, 0.335, 0), Vector2(0.035, 0.09), side * -0.7]]:
				var blob := sphere(1.0, SHADE, part[0], shadow)
				blob.scale = Vector3(part[1].x, part[1].y * 0.5, part[1].x)
				blob.rotation.z = part[2]
				blob.material_override = ink
			_shadows.append(shadow)

## The porch lamp's colour lies over whoever stands near it: a thin film of it over the pip, no light of its own.
const WASH_REACH := 2.2
const WASH_ALPHA := 0.6
func _wash_pips(value: String) -> void:
	for slot: String in actors:
		var actor: Node3D = actors[slot]
		var near: bool = value in ["rose", "moss"] and _lamp != Vector3.INF and Vector2(actor.position.x - _lamp.x, actor.position.z - _lamp.z).length() < WASH_REACH
		var wash := value if near else ""
		if str(_washed.get(slot, "")) == wash: continue
		_washed[slot] = wash
		if near and not _washes.has(value):
			var material := Primitives.fresh_material(Color(SelectorPiece.LAMP_COLORS[value], WASH_ALPHA))
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_washes[value] = material
		for part: GeometryInstance3D in actor.upper_body.find_children("*", "GeometryInstance3D", true, false):
			part.material_overlay = _washes.get(wash)
